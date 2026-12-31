-- =====================================================================
-- A purchase's supplies are each bought to use or to sell. To sell
-- (to_sell): received, they go into Sales & counter -> Stock, linked to the
-- price-list item of that name, which is made at sell_price when there is
-- none. What a branch sells already goes there either way. Both functions are
-- otherwise as in 20261231000011. Safe to re-run.
-- =====================================================================

alter table public.office_purchase_lines add column if not exists to_sell boolean not null default false;
alter table public.office_purchase_lines add column if not exists sell_price int check (sell_price between 1 and 10000000);

create or replace function public.office_save_purchase_order(venue_id uuid, order_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(office_save_purchase_order.details, '{}');
  v_org uuid := public.office_check(office_save_purchase_order.venue_id, 'office.assets');
  v_branch uuid := public.office_branch(v_org, coalesce(nullif(d ->> 'branch_id', ''), office_save_purchase_order.venue_id::text));
  v_id uuid := office_save_purchase_order.order_id;
  v_old public.office_purchase_orders;
  v_supplier uuid;
  v_category text := d ->> 'category';
  v_on date := public.office_purchase_day(d ->> 'ordered_on', 'it was ordered');
  v_expected date := nullif(d ->> 'expected_on', '')::date;
  v_line jsonb;
  v_at int := 0;
  v_total bigint := 0;
  v_name text;
  v_sell boolean;
  v_sell_price int;
begin
  select s.id into v_supplier from public.office_suppliers s where s.id::text = d ->> 'supplier_id' and s.organisation_id = v_org;
  if v_supplier is null then
    raise exception 'Choose the supplier.';
  end if;
  if v_category is null or v_category not in ('equipment', 'supplies', 'maintenance', 'other') then
    raise exception 'Choose what is being bought.';
  end if;
  if v_expected < v_on then
    raise exception 'It is expected on the day it is ordered, or after.';
  end if;
  if jsonb_typeof(d -> 'lines') is distinct from 'array' or jsonb_array_length(d -> 'lines') not between 1 and 50 then
    raise exception 'Add what is being bought (1 to 50 items).';
  end if;
  if v_id is null then
    perform 1 from public.organisations o where o.id = v_org for update; -- one number at a time
    insert into public.office_purchase_orders (organisation_id, venue_id, order_no, supplier_id, category, ordered_on, expected_on, note, created_by)
    values (v_org, v_branch, (select coalesce(max(o.order_no), 0) + 1 from public.office_purchase_orders o where o.organisation_id = v_org),
            v_supplier, v_category, v_on, v_expected, nullif(trim(d ->> 'note'), ''), (select auth.uid()))
    returning id into v_id;
  else
    v_old := public.office_purchase_for(v_id);
    if v_old.organisation_id <> v_org then
      raise exception 'This purchase isn''t there any more.';
    end if;
    if v_old.confirmed_on is not null then
      raise exception 'The supplier has confirmed this order: change their sales order instead.';
    end if;
    update public.office_purchase_orders o
       set venue_id = v_branch, supplier_id = v_supplier, category = v_category, ordered_on = v_on, expected_on = v_expected,
           note = nullif(trim(d ->> 'note'), '')
     where o.id = v_id;
    delete from public.office_purchase_lines l where l.order_id = v_id;
  end if;
  for v_line in select * from jsonb_array_elements(d -> 'lines') loop
    v_at := v_at + 1;
    if char_length(trim(coalesce(v_line ->> 'name', ''))) not between 2 and 100 then
      raise exception 'Name every item (2 to 100 characters).';
    end if;
    if v_category = 'equipment' and coalesce(v_line ->> 'asset_category', '')
         not in ('equipment', 'machine', 'furniture', 'electronics', 'vehicle', 'building', 'other') then
      raise exception 'Choose what kind of asset % is.', trim(v_line ->> 'name');
    end if;
    v_name := trim(v_line ->> 'name');
    v_sell := v_category = 'supplies' and coalesce((v_line ->> 'to_stock')::boolean, false) and coalesce((v_line ->> 'to_sell')::boolean, false);
    v_sell_price := null;
    if v_sell and not exists (select 1 from public.sales_items p where p.venue_id = v_branch and lower(p.name) = lower(v_name))
       and not exists (select 1 from public.office_stock_items s where s.venue_id = v_branch and lower(s.name) = lower(v_name) and s.sales_item_id is not null) then
      if not public.has_venue_permission(v_branch, 'sales.manage') then
        raise exception '% isn''t in Items & prices yet: ask someone with Sales management to add it first.', v_name;
      end if;
      if char_length(v_name) > 80 then
        raise exception 'Keep the name of what you sell under 80 characters.';
      end if;
      v_sell_price := public.office_purchase_number(v_line ->> 'sell_price', 1, 10000000, 'What ' || v_name || ' sells for');
    end if;
    insert into public.office_purchase_lines (order_id, position, name, to_sell, sell_price, to_stock, asset_category, depreciation_rate, quantity, unit_price)
    values (v_id, v_at, v_name, v_sell, v_sell_price, v_category = 'supplies' and coalesce((v_line ->> 'to_stock')::boolean, false),
            case when v_category = 'equipment' then v_line ->> 'asset_category' end,
            case when v_category = 'equipment' then public.office_rate_of(v_line ->> 'depreciation_rate') end,
            public.office_purchase_number(v_line ->> 'quantity', 1, 100000, 'How many'),
            public.office_purchase_number(v_line ->> 'unit_price', 0, 10000000, 'The price of one'));
    v_total := v_total + (v_line ->> 'quantity')::bigint * (v_line ->> 'unit_price')::bigint;
  end loop;
  if v_total > 10000000 then
    raise exception 'One purchase order takes up to Nu. 10,000,000: make another for the rest.';
  end if;
  return v_id;
end;
$$;

create or replace function public.office_stock_on_voucher()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order public.office_purchase_orders;
  v_line public.office_purchase_lines;
  v_item public.office_stock_items;
  m record;
  x jsonb;
  n int;
  v_sells uuid;
begin
  if tg_op = 'DELETE' then
    if exists (select 1 from public.office_purchase_orders o where o.id = old.order_id) then
      for m in select * from public.office_stock_moves s where s.voucher_id = old.id order by s.item_id loop
        perform public.office_stock_move(m.item_id, m.kind, -m.change, -m.value, m.on_day, 'Voucher removed', null, m.order_id);
      end loop;
    end if;
    return null;
  end if;
  if new.lines = '[]'::jsonb or (tg_op = 'UPDATE' and old.lines <> '[]'::jsonb) then
    return null; -- nothing in it yet, or counted already
  end if;
  select * into v_order from public.office_purchase_orders o where o.id = new.order_id;
  for x in select * from jsonb_array_elements(new.lines) loop
    select * into v_line from public.office_purchase_lines l where l.id = (x ->> 'line_id')::uuid;
    continue when not v_line.to_stock;
    n := (x ->> 'quantity')::int;
    if new.kind = 'returned' then
      select * into v_item from public.office_stock_items s where s.id = v_line.stock_item_id for update;
      if v_item.id is null or v_item.quantity < n then
        raise exception 'Only % of % are still in stock.', greatest(coalesce(v_item.quantity, 0), 0), v_line.name;
      end if;
      perform public.office_stock_move(v_item.id, 'returned', -n, null, new.on_day, 'Sent back: PR-' || lpad(new.voucher_no::text, 4, '0'),
                                       null, v_order.id, new.id);
    else
      if v_line.stock_item_id is null then
        -- What is sold under that name already, else the item of that name or a new one.
        select s.id into v_line.stock_item_id
        from public.office_stock_items s left join public.sales_items p on p.id = s.sales_item_id
        where s.venue_id = v_order.venue_id and s.sales_item_id is not null
          and (lower(s.name) = lower(v_line.name) or (v_line.to_sell and lower(p.name) = lower(v_line.name)))
        order by lower(s.name) = lower(v_line.name) desc limit 1;
        if v_line.stock_item_id is not null then
          update public.office_stock_items s set is_active = true where s.id = v_line.stock_item_id;
        else
          insert into public.office_stock_items (organisation_id, venue_id, name) values (v_order.organisation_id, v_order.venue_id, v_line.name)
          on conflict (venue_id, lower(name)) do update set is_active = true
          returning id into v_line.stock_item_id;
          if v_line.to_sell then
            if v_line.sell_price is not null then
              insert into public.sales_items (venue_id, name, price, created_by, updated_by)
              values (v_order.venue_id, v_line.name, v_line.sell_price, (select auth.uid()), (select auth.uid()))
              on conflict (venue_id, lower(name)) do nothing;
            end if;
            -- Gone from the price list since it was ordered: it stays with the supplies.
            select p.id into v_sells from public.sales_items p where p.venue_id = v_order.venue_id and lower(p.name) = lower(v_line.name);
            update public.office_stock_items s set sales_item_id = v_sells where s.id = v_line.stock_item_id;
          end if;
        end if;
        update public.office_purchase_lines l set stock_item_id = v_line.stock_item_id where l.id = v_line.id;
      end if;
      perform public.office_stock_move(v_line.stock_item_id, 'purchase', n, n * (x ->> 'unit_price')::bigint, new.on_day,
        'PO-' || lpad(v_order.order_no::text, 4, '0') || ', GRN-' || lpad(new.voucher_no::text, 4, '0'), null, v_order.id, new.id);
    end if;
  end loop;
  return null;
end;
$$;
