-- Items & prices and Stock are one page, Items & stock: one form for an item's
-- price and its stock.
-- * sales_save_item, for an item that is there: track_stock true starts or goes
--   on tracking it (unit, low_at; how many is changed by what is recorded), false
--   stops it, its movements kept. Without track_stock its stock is left alone,
--   but for its name, which follows the item's.
-- * sales_import_items: a row with an item_id is an item that is there, to start
--   tracking.

create or replace function public.sales_save_item(venue_id uuid, item_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(sales_save_item.details, '{}');
  v_venue uuid := sales_save_item.venue_id;
  v_name text := regexp_replace(trim(coalesce(d ->> 'name', '')), '\s+', ' ', 'g');
  v_category text := nullif(regexp_replace(trim(coalesce(d ->> 'category', '')), '\s+', ' ', 'g'), '');
  v_price_text text := nullif(trim(coalesce(d ->> 'price', '')), '');
  v_price int;
  v_active boolean := coalesce((d ->> 'is_active')::boolean, true);
  v_exempt boolean := case when d ? 'gst_exempt' then d ->> 'gst_exempt' = 'true' end;
  v_track boolean := coalesce(d ->> 'track_stock', '') = 'true';
  v_id uuid;
  v_stock public.office_stock_items;
begin
  if not public.has_venue_permission(v_venue, 'sales.manage') then
    raise exception 'Only those with Sales management can change the price list.';
  end if;
  if sales_save_item.item_id is not null
     and not exists (select 1 from public.sales_items i where i.id = sales_save_item.item_id and i.venue_id = v_venue) then
    raise exception 'This item isn''t there any more.';
  end if;
  if char_length(v_name) not between 2 and 80 then
    raise exception 'Give the item a name (2 to 80 characters).';
  end if;
  if char_length(v_category) > 40 then
    raise exception 'Keep the category under 40 characters.';
  end if;
  if v_price_text is null or v_price_text !~ '^\d{1,8}$' then
    raise exception 'Enter the price in whole Ngultrum.';
  end if;
  v_price := v_price_text::int;
  if v_price not between 1 and 10000000 then
    raise exception 'Enter a price from Nu. 1.';
  end if;
  if exists (select 1 from public.sales_items i
             where i.venue_id = v_venue and lower(i.name) = lower(v_name)
               and i.id is distinct from sales_save_item.item_id) then
    raise exception 'There is already an item called %.', v_name;
  end if;

  if sales_save_item.item_id is null then
    insert into public.sales_items (venue_id, name, category, price, is_active, gst_exempt, created_by, updated_by)
    values (v_venue, v_name, v_category, v_price, v_active, coalesce(v_exempt, false), (select auth.uid()), (select auth.uid()))
    returning id into v_id;
  else
    update public.sales_items i
       set name = v_name, category = v_category, price = v_price, is_active = v_active,
           gst_exempt = coalesce(v_exempt, i.gst_exempt), updated_by = (select auth.uid())
     where i.id = sales_save_item.item_id;
    v_id := sales_save_item.item_id;
  end if;

  select s.* into v_stock from public.office_stock_items s where s.sales_item_id = v_id;
  if v_stock.id is null and v_track then
    if exists (select 1 from public.office_stock_items s where s.venue_id = v_venue and lower(s.name) = lower(v_name) and s.sales_item_id is null) then
      raise exception '% is already in Office → Supplies stock. To sell it from there, open it, then Change item, Sold at the counter.', v_name;
    end if;
    perform public.office_save_stock_item(v_venue, null, jsonb_build_object('branch_id', v_venue, 'name', v_name, 'sales_item_id', v_id,
      'unit', d ->> 'unit', 'low_at', d ->> 'low_at',
      'opening_quantity', d ->> 'opening_quantity', 'opening_cost', d ->> 'opening_cost'));
  elsif v_stock.id is not null and d ? 'track_stock' then
    perform public.office_save_stock_item(v_venue, v_stock.id, jsonb_build_object('name', v_name, 'sales_item_id', v_id, 'is_active', v_track,
      'unit', coalesce(nullif(trim(coalesce(d ->> 'unit', '')), ''), v_stock.unit),
      'low_at', case when d ? 'low_at' then d ->> 'low_at' else v_stock.low_at::text end));
  elsif v_stock.id is not null and v_stock.name <> v_name
        and not exists (select 1 from public.office_stock_items s where s.venue_id = v_venue and lower(s.name) = lower(v_name) and s.id <> v_stock.id) then
    update public.office_stock_items s set name = v_name where s.id = v_stock.id;
  end if;
  return v_id;
end;
$$;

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
      perform public.sales_save_item(sales_import_items.venue_id, nullif(v_item ->> 'item_id', '')::uuid, v_item);
    exception when raise_exception then
      raise exception 'Row %: %', coalesce(v_item ->> 'row', '?'), sqlerrm;
    end;
  end loop;
  return jsonb_array_length(v_items);
end;
$$;
