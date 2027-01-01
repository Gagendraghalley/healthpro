-- A new item in Items & prices can start its stock in the same save
-- (track_stock, with opening_quantity and opening_cost): a stock item of its
-- name at the branch, linked to it, by office_save_stock_item's own rules
-- (Goods stock or the Office's right to stock). Without track_stock, and for an
-- item that is there already, sales_save_item is as in 20261222000001.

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
    if v_track then
      if exists (select 1 from public.office_stock_items s where s.venue_id = v_venue and lower(s.name) = lower(v_name)) then
        raise exception '% is already in this branch''s stock. Add it here with Track stock off, then link it: open it in Stock, Change item, In Items & prices.', v_name;
      end if;
      perform public.office_save_stock_item(v_venue, null, jsonb_build_object('branch_id', v_venue, 'name', v_name, 'sales_item_id', v_id,
        'opening_quantity', d ->> 'opening_quantity', 'opening_cost', d ->> 'opening_cost'));
    end if;
    return v_id;
  end if;
  update public.sales_items i
     set name = v_name, category = v_category, price = v_price, is_active = v_active,
         gst_exempt = coalesce(v_exempt, i.gst_exempt), updated_by = (select auth.uid())
   where i.id = sales_save_item.item_id;
  return sales_save_item.item_id;
end;
$$;
