-- New assets from the Excel template into the asset register. All of them or
-- none. Each row goes through the same function as the form, with the
-- caller's own rights, so the rules are the same; what is wrong names its row.
-- What they cost never goes into Expenses from here: a file is what the
-- organisation already owns. The form can still add it, an asset at a time.

create or replace function public.office_import_assets(venue_id uuid, items jsonb)
returns int
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_items jsonb := office_import_assets.items;
  v_item jsonb;
begin
  if jsonb_typeof(v_items) is distinct from 'array' or jsonb_array_length(v_items) not between 1 and 500 then
    raise exception 'Import 1 to 500 assets at a time.';
  end if;
  for v_item in select x from jsonb_array_elements(v_items) x loop
    begin
      perform public.office_save_asset_rated(office_import_assets.venue_id, null, v_item - 'record_expense');
    exception when raise_exception then
      raise exception 'Row %: %', coalesce(v_item ->> 'row', '?'), sqlerrm;
    end;
  end loop;
  return jsonb_array_length(v_items);
end;
$$;

revoke all on function public.office_import_assets(uuid, jsonb) from public, anon;
grant execute on function public.office_import_assets(uuid, jsonb) to authenticated;
