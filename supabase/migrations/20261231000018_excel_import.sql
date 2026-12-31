-- New items from the Excel template: the price list (Items & prices) and a
-- branch's stock. All of them or none. Each row goes through the same function
-- as the form, with the caller's own rights, so the rules are the same; what
-- is wrong names its row.

create or replace function public.sales_import_items(venue_id uuid, items jsonb)
returns int
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_items jsonb := sales_import_items.items;
  v_item jsonb;
begin
  if jsonb_typeof(v_items) is distinct from 'array' or jsonb_array_length(v_items) not between 1 and 500 then
    raise exception 'Import 1 to 500 items at a time.';
  end if;
  for v_item in select x from jsonb_array_elements(v_items) x loop
    begin
      perform public.sales_save_item(sales_import_items.venue_id, null, v_item);
    exception when raise_exception then
      raise exception 'Row %: %', coalesce(v_item ->> 'row', '?'), sqlerrm;
    end;
  end loop;
  return jsonb_array_length(v_items);
end;
$$;

create or replace function public.office_import_stock(venue_id uuid, items jsonb)
returns int
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_items jsonb := office_import_stock.items;
  v_item jsonb;
begin
  if jsonb_typeof(v_items) is distinct from 'array' or jsonb_array_length(v_items) not between 1 and 500 then
    raise exception 'Import 1 to 500 items at a time.';
  end if;
  for v_item in select x from jsonb_array_elements(v_items) x loop
    begin
      perform public.office_save_stock_item(office_import_stock.venue_id, null, v_item);
    exception when raise_exception then
      raise exception 'Row %: %', coalesce(v_item ->> 'row', '?'), sqlerrm;
    end;
  end loop;
  return jsonb_array_length(v_items);
end;
$$;

revoke all on function public.sales_import_items(uuid, jsonb), public.office_import_stock(uuid, jsonb) from public, anon;
grant execute on function public.sales_import_items(uuid, jsonb), public.office_import_stock(uuid, jsonb) to authenticated;
