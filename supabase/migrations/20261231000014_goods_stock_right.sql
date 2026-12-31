-- =====================================================================
-- Goods stock (sales.stock): a right of its own for the stock of what is sold
-- (Sales & counter -> Stock), at the branches it is given for. Managers have
-- it by default. office.assets still covers all stock, everywhere, with the
-- assets and purchases; sales.stock never opens those, nor the supplies.
-- Functions are otherwise as in 20261231000011, 12 and 13. Safe to re-run.
-- =====================================================================

do $$
declare
  v_new boolean;
begin
  insert into public.permissions (key, scope, module_key, name, description, sort_order)
  values ('sales.stock', 'venue', 'sales_counter', 'Goods stock',
          'The stock of what is sold at the counter: add, buy and count it, and see what it cost and earned', 320)
  on conflict (key) do update set name = excluded.name, description = excluded.description, sort_order = excluded.sort_order
  returning (xmax = 0) into v_new;
  if v_new then
    insert into public.role_permissions (role_id, permission_key)
    select r.id, 'sales.stock' from public.roles r where r.key in ('owner', 'manager') and r.organisation_id is null
    on conflict do nothing;
  end if;
end;
$$;

-- The signed-in person may see and change this stock item.
create or replace function public.office_stock_can(item public.office_stock_items)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select item.id is not null and (public.office_can(item.organisation_id, 'office.assets')
    or (item.sales_item_id is not null and public.has_venue_permission(item.venue_id, 'sales.stock')));
$$;
revoke all on function public.office_stock_can(public.office_stock_items) from public, anon, authenticated;

create or replace function public.office_stock_move(item uuid, kind text, change int, val bigint, on_day date, note text default null,
                                                    sale uuid default null, ord uuid default null, voucher uuid default null,
                                                    move_id uuid default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_variable
declare
  i public.office_stock_items;
  v_n int := abs(change);
  v_value bigint := val;
  v_id uuid := coalesce(move_id, gen_random_uuid());
  v_left bigint;
begin
  select s.* into i from public.office_stock_items s where s.id = item for update;
  if i.id is null then
    return null;
  end if;
  if v_value is null then
    v_value := case
      when change >= 0 then v_n::bigint * case when i.quantity > 0 then round(i.value::numeric / i.quantity)::bigint else i.last_cost end
      when i.quantity > v_n then -round(i.value::numeric * v_n / i.quantity)::bigint
      when i.quantity = v_n then -i.value
      when i.quantity > 0 then -(i.value + (v_n - i.quantity)::bigint * i.last_cost)
      else -(v_n::bigint * i.last_cost)
    end;
  end if;
  update public.office_stock_items s
     set quantity = i.quantity + change, value = i.value + v_value,
         last_cost = case when kind in ('opening', 'purchase', 'bought') and change > 0 then round(v_value::numeric / change)::int else s.last_cost end
   where s.id = i.id;
  insert into public.office_stock_moves (id, item_id, venue_id, on_day, kind, change, value, quantity_after, note, sale_id, order_id, voucher_id, created_by)
  values (v_id, i.id, i.venue_id, on_day, kind, change, v_value, i.quantity + change, left(note, 300), sale, ord, voucher, (select auth.uid()));
  -- None left, or sold before they were received: what those sold really cost
  -- is known now, so the rest is put right (what is left keeps its own cost).
  v_left := case
    when i.quantity + change = 0 then 0
    when i.quantity < 0 and i.quantity + change > 0 then round((i.quantity + change)::numeric * v_value / v_n)::bigint
    else i.value + v_value end;
  if v_left <> i.value + v_value then
    update public.office_stock_items s set value = v_left where s.id = i.id;
    insert into public.office_stock_moves (item_id, venue_id, on_day, kind, change, value, quantity_after, note, created_by)
    values (i.id, i.venue_id, on_day, 'count', 0, v_left - (i.value + v_value), i.quantity + change, 'What those sold really cost', (select auth.uid()));
  end if;
  update public.sales_items p set in_stock = i.quantity + change where p.id = i.sales_item_id and i.is_active;
  if i.low_at is not null and change < 0 and i.quantity > i.low_at and i.quantity + change <= i.low_at then
    insert into public.notifications (user_id, module_key, title, body, link)
    select distinct s.user_id, 'office', 'Running low: ' || i.name,
           (i.quantity + change) || ' left at ' || (select v.name from public.venues v where v.id = i.venue_id) || '.',
           case when i.sales_item_id is null then '/office/' || i.venue_id || '/assets/stock' else '/sales/' || i.venue_id || '/stock' end
    from public.venue_staff s
    where s.venue_id = i.venue_id and (public.user_has_venue_permission(s.user_id, i.venue_id, 'office.assets')
           or (i.sales_item_id is not null and public.user_has_venue_permission(s.user_id, i.venue_id, 'sales.stock')));
  end if;
  return v_id;
end;
$$;

create or replace function public.office_save_stock_item(venue_id uuid, item_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(office_save_stock_item.details, '{}');
  v_all boolean := public.has_permission_in_organisation(office_save_stock_item.venue_id, 'office.assets');
  v_org uuid := case when not v_all and public.has_venue_permission(office_save_stock_item.venue_id, 'sales.stock')
    then (select v.organisation_id from public.venues v where v.id = office_save_stock_item.venue_id)
    else public.office_check(office_save_stock_item.venue_id, 'office.assets') end;
  v_branch uuid := public.office_branch(v_org, coalesce(nullif(d ->> 'branch_id', ''), office_save_stock_item.venue_id::text));
  v_name text := trim(regexp_replace(coalesce(d ->> 'name', ''), '\s+', ' ', 'g'));
  v_unit text := coalesce(nullif(trim(coalesce(d ->> 'unit', '')), ''), 'piece');
  v_low int := case when nullif(d ->> 'low_at', '') is not null then public.office_purchase_number(d ->> 'low_at', 0, 100000, 'Running low at') end;
  v_active boolean := coalesce((d ->> 'is_active')::boolean, true);
  v_sells uuid := nullif(d ->> 'sales_item_id', '')::uuid;
  v_quantity int;
  v_id uuid := office_save_stock_item.item_id;
  v_old public.office_stock_items;
begin
  if char_length(v_name) not between 2 and 100 then
    raise exception 'Give it a name (2 to 100 characters).';
  end if;
  if char_length(v_unit) > 20 then
    raise exception 'Keep the unit under 20 characters.';
  end if;
  if v_id is not null then
    select * into v_old from public.office_stock_items s where s.id = v_id and s.organisation_id = v_org for update;
    if v_old.id is null or not public.office_stock_can(v_old) then
      raise exception 'This item isn''t there any more.';
    end if;
    v_branch := v_old.venue_id;
  end if;
  if not v_all then
    if not public.has_venue_permission(v_branch, 'sales.stock') then
      raise exception 'Your role at that branch doesn''t include its stock.';
    end if;
    if v_sells is null and nullif(d ->> 'selling_price', '') is null then
      raise exception 'Choose the item it is sold as.';
    end if;
    if exists (select 1 from public.office_stock_items s where s.venue_id = v_branch and lower(s.name) = lower(v_name)
               and s.id is distinct from v_id and s.sales_item_id is null) then
      raise exception '% is in this branch''s supplies stock: ask the owner to move it here.', v_name;
    end if;
  end if;
  if exists (select 1 from public.office_stock_items s where s.venue_id = v_branch and lower(s.name) = lower(v_name) and s.id is distinct from v_id) then
    raise exception '% is already in this branch''s stock.', v_name;
  end if;
  if nullif(d ->> 'selling_price', '') is not null then
    v_sells := public.sales_save_item(v_branch, null, jsonb_build_object('name', v_name, 'price', d ->> 'selling_price'));
  end if;
  if v_sells is not null then
    if not exists (select 1 from public.sales_items p where p.id = v_sells and p.venue_id = v_branch) then
      raise exception 'Choose an item of this branch''s price list.';
    end if;
    if exists (select 1 from public.office_stock_items s where s.sales_item_id = v_sells and s.id is distinct from v_id) then
      raise exception 'This price-list item already takes from another stock item.';
    end if;
  end if;
  if v_id is null then
    insert into public.office_stock_items (organisation_id, venue_id, name, unit) values (v_org, v_branch, v_name, v_unit) returning id into v_id;
  end if;
  update public.sales_items p set in_stock = null where p.id = v_old.sales_item_id and v_old.sales_item_id is distinct from v_sells;
  update public.office_stock_items s
     set name = v_name, unit = v_unit, low_at = v_low, sales_item_id = v_sells, is_active = v_active where s.id = v_id;
  if v_old.id is null then
    v_quantity := public.office_purchase_number(coalesce(nullif(d ->> 'opening_quantity', ''), '0'), 0, 100000, 'How many there are');
    if v_quantity > 0 then
      perform public.office_stock_move(v_id, 'opening', v_quantity, v_quantity::bigint
        * public.office_purchase_number(coalesce(nullif(d ->> 'opening_cost', ''), '0'), 0, 1000000, 'What one cost'), public.bhutan_today(), 'What there was');
    end if;
  end if;
  update public.sales_items p set in_stock = case when v_active then s.quantity end from public.office_stock_items s where s.id = v_id and p.id = v_sells;
  return v_id;
end;
$$;

create or replace function public.office_record_stock(item_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(office_record_stock.details, '{}');
  i public.office_stock_items;
  v_kind text := d ->> 'kind';
  v_on date := public.office_purchase_day(d ->> 'on_day', 'it happened');
  v_note text := nullif(trim(coalesce(d ->> 'note', '')), '');
  v_n int;
  v_amount int;
  v_id uuid := gen_random_uuid();
begin
  select * into i from public.office_stock_items s where s.id = office_record_stock.item_id for update;
  if i.id is null or not public.office_stock_can(i) then
    raise exception 'This item isn''t there any more.';
  end if;
  if v_kind is null or v_kind not in ('used', 'damaged', 'count', 'bought') then
    raise exception 'Choose what happened.';
  end if;
  v_n := public.office_purchase_number(d ->> 'quantity', case when v_kind = 'count' then 0 else 1 end, 100000, 'How many');
  if v_kind = 'count' then
    return public.office_stock_move(i.id, 'count', v_n - i.quantity, null, v_on, coalesce(v_note, 'Counted ' || v_n));
  end if;
  if v_kind = 'bought' then
    v_amount := public.office_purchase_number(d ->> 'amount', 1, 10000000, 'What they cost in all');
    if coalesce(d ->> 'method', '') not in ('cash', 'bank', 'other', 'credit', 'split') then
      raise exception 'Choose how it was paid.';
    end if;
    perform public.expense_add(i.venue_id, v_on, 'supplies', v_amount, d ->> 'method', nullif(left(trim(coalesce(d ->> 'paid_to', '')), 100), ''),
      left('For stock: ' || v_n || ' × ' || i.name || coalesce(' · ' || v_note, ''), 380), d -> 'credit', 'stock', v_id);
    perform public.office_take_from_drawer('stock', v_id, d ->> 'drawer_id');
    return public.office_stock_move(i.id, 'bought', v_n, v_amount, v_on, v_note, null, null, null, v_id);
  end if;
  if v_n > i.quantity then
    raise exception 'Only % of % are in stock. Count it first if that is wrong.', greatest(i.quantity, 0), i.name;
  end if;
  return public.office_stock_move(i.id, v_kind, -v_n, null, v_on, v_note);
end;
$$;

create or replace function public.office_undo_stock_bought(move_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  m public.office_stock_moves;
begin
  select * into m from public.office_stock_moves x where x.id = office_undo_stock_bought.move_id and x.kind = 'bought' for update;
  if m.id is null or not coalesce((select public.office_stock_can(s) from public.office_stock_items s where s.id = m.item_id), false) then
    raise exception 'This isn''t there any more.';
  end if;
  if m.undone then
    raise exception 'This was already undone.';
  end if;
  if exists (select 1 from public.gym_expenses e where e.source = 'stock' and e.source_id = m.id and e.credit_paid_at is not null) then
    raise exception 'It was on credit and is paid: it can''t be undone. Count the stock instead.';
  end if;
  delete from public.gym_expenses e where e.source = 'stock' and e.source_id = m.id;
  update public.office_stock_moves x set undone = true where x.id = m.id;
  perform public.office_stock_move(m.item_id, 'bought_undone', -m.change, -m.value, m.on_day, 'Typed wrong');
end;
$$;

-- With sales.stock only: the goods, and the price lists, of the branches it is given for.
create or replace function public.office_stock(venue_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_all boolean := public.has_permission_in_organisation(office_stock.venue_id, 'office.assets');
  v_org uuid := case when not v_all and public.has_venue_permission(office_stock.venue_id, 'sales.stock')
    then (select v.organisation_id from public.venues v where v.id = office_stock.venue_id)
    else public.office_check(office_stock.venue_id, 'office.assets') end;
  v_month date := date_trunc('month', public.bhutan_today())::date;
begin
  return jsonb_build_object(
    'items', coalesce((
      select jsonb_agg(to_jsonb(i) || jsonb_build_object('price', p.price, 'sold', coalesce(s.sold, 0), 'cost_sold', coalesce(s.cost, 0),
                                                         'takings', coalesce(t.takings, 0)) order by lower(i.name))
      from public.office_stock_items i
      left join public.sales_items p on p.id = i.sales_item_id
      left join lateral (select -sum(m.change) as sold, -sum(m.value) as cost from public.office_stock_moves m
                         where m.item_id = i.id and m.kind in ('sale', 'sale_void') and m.on_day >= v_month) s on true
      left join lateral (select sum(l.line_total) as takings
                         from (select distinct m.sale_id from public.office_stock_moves m
                               where m.item_id = i.id and m.kind = 'sale' and m.on_day >= v_month) m
                         join public.sales x on x.id = m.sale_id and x.status = 'completed'
                         join public.sale_lines l on l.sale_id = x.id and l.item_id = i.sales_item_id) t on true
      where i.organisation_id = v_org
        and (v_all or (i.sales_item_id is not null and public.has_venue_permission(i.venue_id, 'sales.stock')))), '[]'::jsonb),
    'price_list', coalesce((
      select jsonb_agg(jsonb_build_object('id', p.id, 'venue_id', p.venue_id, 'name', p.name, 'price', p.price) order by lower(p.name))
      from public.sales_items p join public.venues v on v.id = p.venue_id
      where v.organisation_id = v_org and (v_all or public.has_venue_permission(v.id, 'sales.stock'))
        and not exists (select 1 from public.office_stock_items i where i.sales_item_id = p.id)), '[]'::jsonb));
end;
$$;

create or replace function public.office_stock_moves_of(item_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
begin
  if not coalesce((select public.office_stock_can(i) from public.office_stock_items i where i.id = office_stock_moves_of.item_id), false) then
    raise exception 'This item isn''t there any more.';
  end if;
  return coalesce((
    select jsonb_agg(to_jsonb(x) order by x.created_at desc)
    from (select m.id, m.on_day, m.kind, m.change, m.value, m.quantity_after, m.note, m.undone, m.created_at,
                 (select nullif(trim(p.full_name), '') from public.profiles p where p.id = m.created_by) as by
          from public.office_stock_moves m where m.item_id = office_stock_moves_of.item_id order by m.created_at desc limit 500) x), '[]'::jsonb);
end;
$$;

-- Stock bought in cash may come out of a drawer: with sales.stock only, one of its own branches'.
create or replace function public.office_open_drawers(venue_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_org uuid;
  v_all boolean;
begin
  select v.organisation_id into v_org from public.venues v where v.id = office_open_drawers.venue_id;
  v_all := public.office_can(v_org, 'office.bank') or public.office_can(v_org, 'office.assets');
  if v_org is null or not (v_all or public.has_venue_permission(office_open_drawers.venue_id, 'sales.stock')) then
    raise exception 'Only the owner, or someone given the bank book, can do this.';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', s.id, 'venue_id', s.venue_id, 'cash', public.sales_expected_cash(s.id), 'opened_at', s.opened_at,
                                        'opener', (select nullif(trim(p.full_name), '') from public.profiles p where p.id = s.opened_by))
                     order by s.opened_at)
    from public.sales_shifts s join public.venues v on v.id = s.venue_id
    where v.organisation_id = v_org and s.closed_at is null
      and (v_all or public.has_venue_permission(s.venue_id, 'sales.stock'))), '[]'::jsonb);
end;
$$;
