-- =====================================================================
-- Stock (Office -> Assets -> Stock): each branch's own.
--   * office_stock_items: what a branch keeps, how many, and what those cost
--     (value; the average cost of one is value / quantity).
--   * office_stock_moves: every change, never changed or removed: opening,
--     received from a purchase, bought without an order, sold at the counter,
--     a sale voided, used, damaged, counted, sent back.
--   * It moves by itself: a counter sale of a price-list item that is linked
--     (sales_item_id) takes it out, a voided one puts it back; a purchase's
--     received voucher puts in, its return takes out.
--   * Cost of goods sold: what was bought for stock counts in the expenses
--     when it is sold, used or lost, not when it is bought (gym_stock_costs;
--     worked out when read, as depreciation is).
-- The counter never refuses a sale for want of stock: the count goes below 0
-- until it is put right. Safe to re-run.
-- =====================================================================

create table if not exists public.office_stock_items (
  id              uuid primary key default gen_random_uuid(),
  organisation_id uuid not null references public.organisations (id) on delete cascade,
  venue_id        uuid not null references public.venues (id) on delete cascade,
  name            text not null check (char_length(name) between 2 and 100),
  unit            text not null default 'piece' check (char_length(unit) between 1 and 20),
  low_at          int check (low_at between 0 and 100000), -- running low at this many
  quantity        int not null default 0,
  value           bigint not null default 0, -- what those held cost, Ngultrum
  last_cost       int not null default 0 check (last_cost >= 0), -- one, when last bought
  sales_item_id   uuid unique constraint office_stock_items_sales_item_fkey references public.sales_items (id) on delete set null,
  is_active       boolean not null default true,
  created_at      timestamptz not null default now()
);
create unique index if not exists office_stock_items_name on public.office_stock_items (venue_id, lower(name));

create table if not exists public.office_stock_moves (
  id             uuid primary key default gen_random_uuid(),
  item_id        uuid not null references public.office_stock_items (id) on delete cascade,
  venue_id       uuid not null references public.venues (id) on delete cascade,
  on_day         date not null, -- the day it counts on (a voided sale: the sale's)
  kind           text not null check (kind in ('opening', 'purchase', 'returned', 'bought', 'bought_undone',
                                               'sale', 'sale_void', 'used', 'damaged', 'count')),
  change         int not null,
  value          bigint not null, -- what it added to (or took off) what the stock cost
  quantity_after int not null,
  note           text check (char_length(note) <= 300),
  sale_id        uuid references public.sales (id) on delete set null,
  order_id       uuid references public.office_purchase_orders (id) on delete set null,
  voucher_id     uuid, -- the received voucher or return
  undone         boolean not null default false,
  created_by     uuid constraint office_stock_moves_created_by_fkey references public.profiles (id) on delete set null,
  created_at     timestamptz not null default clock_timestamp()
);
create index if not exists office_stock_moves_item on public.office_stock_moves (item_id, created_at desc);
create index if not exists office_stock_moves_sale on public.office_stock_moves (sale_id) where sale_id is not null;
create index if not exists office_stock_moves_order on public.office_stock_moves (order_id) where order_id is not null;
create index if not exists office_stock_moves_venue on public.office_stock_moves (venue_id, on_day);

alter table public.office_stock_items enable row level security;
alter table public.office_stock_moves enable row level security;
revoke all on public.office_stock_items, public.office_stock_moves from anon, authenticated;

-- How many are left, for the counter; null when no stock is kept of it.
alter table public.sales_items add column if not exists in_stock int;

alter table public.office_purchase_lines add column if not exists to_stock boolean not null default false;
alter table public.office_purchase_lines add column if not exists stock_item_id uuid
  constraint office_purchase_lines_stock_item_fkey references public.office_stock_items (id) on delete set null;

alter table public.gym_expenses drop constraint if exists gym_expenses_source_check;
alter table public.gym_expenses add constraint gym_expenses_source_check
  check (source in ('payroll', 'maintenance', 'asset', 'bank', 'health_pro', 'purchase', 'stock'));

create or replace function public.gym_expense_kept_by(source text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case source
    when 'payroll' then 'This salary was paid in Office → Payroll: undo the payment there to change it.'
    when 'bank' then 'This came from the bank book: change or remove the entry there.'
    when 'health_pro' then 'This is what was paid to Health Pro for the plan: it goes only if Health Pro voids the payment.'
    when 'purchase' then 'This is a supplier''s invoice: change it in Office → Purchases.'
    when 'stock' then 'This was bought for stock: undo it on the item in Office → Stock.'
  end
$$;

-- ---------------------------------------------------------------------
-- 1. Moving stock
-- ---------------------------------------------------------------------

-- Changes [item] by [change], and what it cost by [val] (null: at the average
-- cost). Every change goes through here. The move's id ([move_id] when given).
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
           '/office/' || i.venue_id || '/assets/stock'
    from public.venue_staff s
    where s.venue_id = i.venue_id and public.user_has_venue_permission(s.user_id, i.venue_id, 'office.assets');
  end if;
  return v_id;
end;
$$;

-- A counter sale takes out what is linked, in the items' order (two sales at
-- once never wait for each other in a ring).
create or replace function public.office_stock_on_sale()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
begin
  for r in select s.id, l.sale_id, sum(l.quantity)::int as n, (min(x.created_at) at time zone 'Asia/Thimphu')::date as on_day, min(x.receipt_no) as no
           from added l
           join public.sales x on x.id = l.sale_id
           join public.office_stock_items s on s.sales_item_id = l.item_id and s.is_active
           group by s.id, l.sale_id order by s.id loop
    perform public.office_stock_move(r.id, 'sale', -r.n, null, r.on_day, 'Receipt ' || r.no, r.sale_id);
  end loop;
  return null;
end;
$$;
drop trigger if exists office_stock_on_sale on public.sale_lines;
create trigger office_stock_on_sale after insert on public.sale_lines
  referencing new table as added for each statement execute function public.office_stock_on_sale();

create or replace function public.office_stock_on_void()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  m record;
begin
  for m in select * from public.office_stock_moves x where x.sale_id = new.id and x.kind = 'sale' order by x.item_id loop
    perform public.office_stock_move(m.item_id, 'sale_void', -m.change, -m.value, m.on_day, 'Voided: ' || new.void_reason, new.id);
  end loop;
  return null;
end;
$$;
drop trigger if exists office_stock_on_void on public.sales;
create trigger office_stock_on_void after update of status on public.sales
  for each row when (new.status = 'voided' and old.status <> 'voided') execute function public.office_stock_on_void();

-- A purchase's vouchers: received puts in at its price (into the branch's
-- item of that name, or a new one), a return takes out, and a received
-- voucher removed takes its own out again.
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
        insert into public.office_stock_items (organisation_id, venue_id, name) values (v_order.organisation_id, v_order.venue_id, v_line.name)
        on conflict (venue_id, lower(name)) do update set is_active = true
        returning id into v_line.stock_item_id;
        update public.office_purchase_lines l set stock_item_id = v_line.stock_item_id where l.id = v_line.id;
      end if;
      perform public.office_stock_move(v_line.stock_item_id, 'purchase', n, n * (x ->> 'unit_price')::bigint, new.on_day,
        'PO-' || lpad(v_order.order_no::text, 4, '0') || ', GRN-' || lpad(new.voucher_no::text, 4, '0'), null, v_order.id, new.id);
    end if;
  end loop;
  return null;
end;
$$;
drop trigger if exists office_stock_on_voucher on public.office_purchase_vouchers;
create trigger office_stock_on_voucher after insert or delete or update of lines on public.office_purchase_vouchers
  for each row execute function public.office_stock_on_voucher();

-- The supplier's price put right after some were received.
create or replace function public.office_stock_on_price()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.office_stock_move(new.stock_item_id, 'purchase', 0, new.received::bigint * (new.agreed_price - old.agreed_price),
                                   public.bhutan_today(), 'The supplier''s price changed', null, new.order_id);
  return null;
end;
$$;
drop trigger if exists office_stock_on_price on public.office_purchase_lines;
create trigger office_stock_on_price after update of agreed_price on public.office_purchase_lines
  for each row when (new.stock_item_id is not null and new.received > 0 and new.agreed_price <> old.agreed_price)
  execute function public.office_stock_on_price();

revoke all on function public.office_stock_move(uuid, text, int, bigint, date, text, uuid, uuid, uuid, uuid), public.office_stock_on_sale(),
  public.office_stock_on_void(), public.office_stock_on_voucher(), public.office_stock_on_price() from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 2. What the office does
-- ---------------------------------------------------------------------

-- As in 20261231000010, with each line's to_stock (Supplies only).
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
    insert into public.office_purchase_lines (order_id, position, name, to_stock, asset_category, depreciation_rate, quantity, unit_price)
    values (v_id, v_at, trim(v_line ->> 'name'), v_category = 'supplies' and coalesce((v_line ->> 'to_stock')::boolean, false),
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

-- An item of a branch's stock ([item_id] null: a new one). [details]:
-- branch_id, name, unit, low_at, is_active; sales_item_id, the price-list
-- item that sells it, or selling_price to put it on the price list; for a new
-- one, opening_quantity and opening_cost (of one). Its id.
create or replace function public.office_save_stock_item(venue_id uuid, item_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(office_save_stock_item.details, '{}');
  v_org uuid := public.office_check(office_save_stock_item.venue_id, 'office.assets');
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
    if v_old.id is null then
      raise exception 'This item isn''t there any more.';
    end if;
    v_branch := v_old.venue_id;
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

-- What happened to an item: kind (used, damaged, count, bought), quantity
-- (count: how many there are), on_day, note; bought also amount (all of it),
-- paid_to, method and credit, and goes into Expenses. The move's id.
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
  if i.id is null or not public.office_can(i.organisation_id, 'office.assets') then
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
    return public.office_stock_move(i.id, 'bought', v_n, v_amount, v_on, v_note, null, null, null, v_id);
  end if;
  if v_n > i.quantity then
    raise exception 'Only % of % are in stock. Count it first if that is wrong.', greatest(i.quantity, 0), i.name;
  end if;
  return public.office_stock_move(i.id, v_kind, -v_n, null, v_on, v_note);
end;
$$;

-- Takes out something bought without an order that was typed wrong, with its
-- expense: not once its credit is paid.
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
  if m.id is null or not public.office_can((select s.organisation_id from public.office_stock_items s where s.id = m.item_id), 'office.assets') then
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

-- ---------------------------------------------------------------------
-- 3. Reading it
-- ---------------------------------------------------------------------

-- Every branch's stock, each item with this month's sales (sold, their
-- takings before discounts and GST, and what they cost), and the price lists.
create or replace function public.office_stock(venue_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_org uuid := public.office_check(office_stock.venue_id, 'office.assets');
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
      where i.organisation_id = v_org), '[]'::jsonb),
    'price_list', coalesce((
      select jsonb_agg(jsonb_build_object('id', p.id, 'venue_id', p.venue_id, 'name', p.name, 'price', p.price) order by lower(p.name))
      from public.sales_items p join public.venues v on v.id = p.venue_id
      where v.organisation_id = v_org and not exists (select 1 from public.office_stock_items i where i.sales_item_id = p.id)), '[]'::jsonb));
end;
$$;

-- What happened to an item, the latest 500.
create or replace function public.office_stock_moves_of(item_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
begin
  if not public.office_can((select i.organisation_id from public.office_stock_items i where i.id = office_stock_moves_of.item_id), 'office.assets') then
    raise exception 'This item isn''t there any more.';
  end if;
  return coalesce((
    select jsonb_agg(to_jsonb(x) order by x.created_at desc)
    from (select m.id, m.on_day, m.kind, m.change, m.value, m.quantity_after, m.note, m.undone, m.created_at,
                 (select nullif(trim(p.full_name), '') from public.profiles p where p.id = m.created_by) as by
          from public.office_stock_moves m where m.item_id = office_stock_moves_of.item_id order by m.created_at desc limit 500) x), '[]'::jsonb);
end;
$$;

-- Bought for stock (or an asset with a rate), and not received yet.
create or replace function public.office_purchase_on_the_way(order_id uuid)
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(sum((l.agreed_quantity - l.received)::bigint * l.agreed_price), 0)::bigint
  from public.office_purchase_lines l
  where l.order_id = $1 and l.agreed_quantity > l.received and (l.to_stock or l.depreciation_rate is not null);
$$;

-- What of a purchase's cost isn't an expense when it is invoiced: its assets
-- with a rate, its stock, and either still on the way.
create or replace function public.office_purchase_spread(order_id uuid)
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select sum(a.unit_cost::bigint * a.quantity) from public.office_assets a
                   join public.office_purchase_lines l on l.id = a.purchase_line_id
                   where l.order_id = $1 and a.depreciation_rate is not null and a.bought_on is not null), 0)::bigint
       + coalesce((select sum(m.value) from public.office_stock_moves m where m.order_id = $1), 0)::bigint
       + public.office_purchase_on_the_way($1);
$$;

create or replace function public.gym_depreciation(venue_id uuid, since date)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_venue uuid := gym_depreciation.venue_id;
  v_this date := date_trunc('month', public.bhutan_today())::date;
  v_since date := date_trunc('month', gym_depreciation.since)::date;
begin
  if not public.has_venue_permission(v_venue, 'venue.income') then
    raise exception 'Your role here doesn''t include payments and income.';
  end if;
  return jsonb_build_object(
    'months', coalesce((
      with assets as (
        select a.id, a.name, a.quantity, a.depreciation_rate as rate, a.unit_cost::bigint * a.quantity as cost,
               date_trunc('month', a.bought_on)::date as first,
               -- The month it went: when it was last marked lost or written off without coming back.
               case when a.status in ('lost', 'disposed') then
                 greatest(date_trunc('month', a.bought_on), date_trunc('month', (
                   select min(e.happened_on) from public.office_asset_events e
                   where e.asset_id = a.id and e.status_after in ('lost', 'disposed')
                     and not exists (select 1 from public.office_asset_events x
                                     where x.asset_id = a.id and x.created_at > e.created_at
                                       and x.status_after not in ('lost', 'disposed')))))::date
               end as gone,
               (select coalesce(sum(e.amount), 0) from public.office_asset_events e
                where e.asset_id = a.id and e.kind = 'disposed') as recovered
        from public.office_assets a
        where a.venue_id = v_venue and a.depreciation_rate is not null and a.bought_on is not null and a.unit_cost > 0
      ), charged as (
        select s.*, m.month::date as month,
               ((extract(year from m.month) - extract(year from s.first)) * 12
                 + extract(month from m.month) - extract(month from s.first))::int as before
        from assets s
        cross join lateral generate_series(greatest(s.first, v_since)::timestamp, least(v_this, coalesce(s.gone, v_this))::timestamp,
                                           interval '1 month') as m(month)
      ), amounts as (
        select c.*,
               case when c.month = c.gone
                 then greatest(c.cost - public.office_depreciated(c.cost, c.rate, c.before) - c.recovered, 0)
                 else public.office_depreciated(c.cost, c.rate, c.before + 1) - public.office_depreciated(c.cost, c.rate, c.before)
               end as amount
        from charged c
      )
      select jsonb_agg(jsonb_build_object('month', x.month, 'asset', x.name, 'quantity', x.quantity, 'rate', x.rate,
                                          'amount', x.amount, 'gone', x.month is not distinct from x.gone)
                       order by x.month desc, x.amount desc, x.name)
      from amounts x where x.amount > 0), '[]'::jsonb),
    'bought', coalesce((
      select jsonb_agg(e.id)
      from public.gym_expenses e
      where e.venue_id = v_venue and e.source = 'asset'
        and exists (select 1 from public.office_assets a
                    where a.id = e.source_id and a.depreciation_rate is not null and a.bought_on is not null)), '[]'::jsonb),
    'purchases', coalesce((
      -- Only what its assets with a rate, and its stock, cost is spread, taken
      -- from the invoice's lines in turn.
      select jsonb_agg(jsonb_build_object('id', x.id, 'amount', least(x.net, x.spread - x.before)))
      from (
        select e.id, e.amount - e.returned as net, public.office_purchase_spread(e.source_id) as spread,
               coalesce(sum(e.amount - e.returned) over (partition by e.source_id order by e.voucher_no
                                                         rows between unbounded preceding and 1 preceding), 0) as before
        from public.gym_expenses e
        where e.venue_id = v_venue and e.source = 'purchase'
      ) x where least(x.net, x.spread - x.before) > 0), '[]'::jsonb));
end;
$$;

-- What a branch's stock cost it, month by month from [since]: months
-- [{month, item, kind (sold, used, lost, discount), quantity, amount}], and
-- bought: the expenses that are stock bought without an order. A discount
-- bigger than what of an invoice counts at once comes off here.
create or replace function public.gym_stock_costs(venue_id uuid, since date)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_venue uuid := gym_stock_costs.venue_id;
  v_since date := date_trunc('month', gym_stock_costs.since)::date;
begin
  if not public.has_venue_permission(v_venue, 'venue.income') then
    raise exception 'Your role here doesn''t include payments and income.';
  end if;
  return jsonb_build_object(
    'months', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.month desc, x.amount desc, x.item)
      from (
        select date_trunc('month', m.on_day)::date as month, i.name as item,
               case when m.kind in ('sale', 'sale_void') then 'sold' when m.kind = 'used' then 'used' else 'lost' end as kind,
               -sum(m.change)::int as quantity, -sum(m.value)::bigint as amount
        from public.office_stock_moves m join public.office_stock_items i on i.id = m.item_id
        where m.venue_id = v_venue and m.on_day >= v_since and m.kind in ('sale', 'sale_void', 'used', 'damaged', 'count')
        group by 1, i.id, 3
        union all
        select date_trunc('month', o.invoiced_on)::date, 'PO-' || lpad(o.order_no::text, 4, '0'), 'discount', 1, n.net - public.office_purchase_spread(o.id)
        from public.office_purchase_orders o
        cross join lateral (select coalesce(sum(e.amount - e.returned), 0)::bigint as net from public.gym_expenses e
                            where e.source = 'purchase' and e.source_id = o.id) n
        where o.venue_id = v_venue and o.invoiced_on >= v_since and n.net < public.office_purchase_spread(o.id)
      ) x where x.amount <> 0), '[]'::jsonb),
    'bought', coalesce((select jsonb_agg(e.id) from public.gym_expenses e where e.venue_id = v_venue and e.source = 'stock'), '[]'::jsonb));
end;
$$;

revoke all on function public.office_purchase_spread(uuid), public.office_purchase_on_the_way(uuid) from public, anon, authenticated;
revoke all on function public.office_save_stock_item(uuid, uuid, jsonb), public.office_record_stock(uuid, jsonb), public.office_undo_stock_bought(uuid),
  public.office_stock(uuid), public.office_stock_moves_of(uuid), public.gym_stock_costs(uuid, date) from public, anon;
grant execute on function public.office_save_stock_item(uuid, uuid, jsonb), public.office_record_stock(uuid, jsonb), public.office_undo_stock_bought(uuid),
  public.office_stock(uuid), public.office_stock_moves_of(uuid), public.gym_stock_costs(uuid, date) to authenticated;
