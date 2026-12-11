-- =====================================================================
-- Sales & counter: a module every organisation has, whatever its type (a
-- gym, a pool, a wellness centre...). Its staff sell items and services at
-- the counter (water, a shake, a day pass, a towel, a physio session) from
-- the organisation's own price list, in cash shifts: each person opens their
-- shift with the cash in the drawer and closes it with what they count, so
-- the owner sees any cash short or over. Every sale is a payment (module
-- 'sales_counter') with the venue's next receipt number. A sale is never
-- deleted: an owner or manager voids it, with a reason, and its payment is
-- marked refunded. No stock is kept.
--
--   sales.counter  sell at the counter; open and close their own shift
--   sales.manage   the price list, every sale and shift, voids, reports
--
-- Defaults: Owner (always everything) and Manager both; Front desk the
-- counter. Safe to re-run.
-- =====================================================================

insert into public.app_modules (key, name, is_enabled, sort_order)
values ('sales_counter', 'Sales & counter', true, 30)
on conflict (key) do nothing;

do $$
declare
  v_new_permissions text[];
begin
  with saved as (
    insert into public.permissions (key, scope, module_key, name, description, sort_order) values
      ('sales.counter', 'venue', 'sales_counter', 'Sales counter',
       'Sell items and services at the counter, and open and close their own cash drawer', 300),
      ('sales.manage',  'venue', 'sales_counter', 'Sales management',
       'The price list, every sale and cash drawer, voiding sales, and sales reports', 310)
    on conflict (key) do update
      set scope = excluded.scope, module_key = excluded.module_key, name = excluded.name,
          description = excluded.description, sort_order = excluded.sort_order
    returning key, (xmax = 0) as inserted
  )
  select coalesce(array_agg(key) filter (where inserted), '{}') into v_new_permissions from saved;

  insert into public.role_permissions (role_id, permission_key)
  select r.id, d.permission_key
  from (values
    ('owner', 'sales.counter'), ('owner', 'sales.manage'),
    ('manager', 'sales.counter'), ('manager', 'sales.manage'),
    ('staff', 'sales.counter')
  ) d (role_key, permission_key)
  join public.roles r on r.key = d.role_key and r.organisation_id is null
  where d.permission_key = any (v_new_permissions)
  on conflict do nothing;
end;
$$;

-- ---------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------

-- The organisation's price list: what the counter sells.
create table if not exists public.sales_items (
  id         uuid primary key default gen_random_uuid(),
  venue_id   uuid not null references public.venues (id) on delete cascade,
  name       text not null check (char_length(name) between 2 and 80),
  category   text check (char_length(category) <= 40),
  price      int not null check (price between 1 and 10000000), -- Ngultrum
  is_active  boolean not null default true,
  created_by uuid constraint sales_items_created_by_fkey references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_by uuid constraint sales_items_updated_by_fkey references public.profiles (id) on delete set null,
  updated_at timestamptz not null default now()
);
create unique index if not exists sales_items_venue_name on public.sales_items (venue_id, lower(name));

drop trigger if exists sales_items_updated_at on public.sales_items;
create trigger sales_items_updated_at before update on public.sales_items
  for each row execute function public.set_updated_at();

-- One person's time at the counter: the cash they started with, and when
-- closed, the cash expected (start + cash sales) and what they counted.
create table if not exists public.sales_shifts (
  id            uuid primary key default gen_random_uuid(),
  venue_id      uuid not null references public.venues (id) on delete cascade,
  opened_by     uuid constraint sales_shifts_opened_by_fkey references public.profiles (id) on delete set null,
  opened_at     timestamptz not null default now(),
  opening_cash  int not null check (opening_cash between 0 and 10000000),
  closed_by     uuid constraint sales_shifts_closed_by_fkey references public.profiles (id) on delete set null,
  closed_at     timestamptz,
  expected_cash int check (expected_cash >= 0),
  counted_cash  int check (counted_cash between 0 and 10000000),
  note          text check (char_length(note) <= 500),
  constraint sales_shifts_closed_whole check (
    (closed_at is null and counted_cash is null and expected_cash is null)
    or (closed_at is not null and counted_cash is not null and expected_cash is not null))
);
create unique index if not exists sales_shifts_one_open on public.sales_shifts (venue_id, opened_by) where closed_at is null;
create index if not exists sales_shifts_venue on public.sales_shifts (venue_id, opened_at desc);

-- A sale at the counter. Its total is its payment's amount.
create table if not exists public.sales (
  id            uuid primary key default gen_random_uuid(),
  venue_id      uuid not null references public.venues (id) on delete cascade,
  shift_id      uuid not null references public.sales_shifts (id) on delete restrict,
  payment_id    uuid references public.payments (id) on delete set null,
  receipt_no    int, -- the payment's, for those who can't read payments
  customer_name text check (char_length(customer_name) <= 100),
  subtotal      int not null check (subtotal >= 1),
  discount      int not null default 0 check (discount >= 0),
  total         int not null check (total between 1 and 10000000),
  method        text not null check (method in ('cash', 'mbob', 'bank', 'other')),
  reference     text check (char_length(reference) <= 100),
  status        text not null default 'completed' check (status in ('completed', 'voided')),
  void_reason   text check (char_length(void_reason) <= 300),
  voided_by     uuid constraint sales_voided_by_fkey references public.profiles (id) on delete set null,
  voided_at     timestamptz,
  sold_by       uuid constraint sales_sold_by_fkey references public.profiles (id) on delete set null,
  created_at    timestamptz not null default now(),
  constraint sales_total_adds_up check (total = subtotal - discount)
);
create index if not exists sales_venue on public.sales (venue_id, created_at desc);
create index if not exists sales_shift on public.sales (shift_id);

-- What was sold: the item's name and price copied, so later changes to the
-- price list don't touch it.
create table if not exists public.sale_lines (
  id         uuid primary key default gen_random_uuid(),
  sale_id    uuid not null references public.sales (id) on delete cascade,
  item_id    uuid references public.sales_items (id) on delete set null,
  name       text not null check (char_length(name) between 1 and 80),
  unit_price int not null check (unit_price between 1 and 10000000),
  quantity   int not null check (quantity between 1 and 1000),
  line_total int not null,
  constraint sale_lines_total_adds_up check (line_total = unit_price * quantity)
);
create index if not exists sale_lines_sale on public.sale_lines (sale_id);
create index if not exists sale_lines_item on public.sale_lines (item_id);

-- ---------------------------------------------------------------------
-- Who reads what: the price list, whoever sells or manages; shifts and
-- sales, their own at the counter, every one with sales.manage.
-- ---------------------------------------------------------------------

alter table public.sales_items  enable row level security;
alter table public.sales_shifts enable row level security;
alter table public.sales        enable row level security;
alter table public.sale_lines   enable row level security;
revoke all on public.sales_items, public.sales_shifts, public.sales, public.sale_lines from anon, authenticated;
grant select on public.sales_items, public.sales_shifts, public.sales, public.sale_lines to authenticated;

drop policy if exists "sales_items: who sells or manages" on public.sales_items;
create policy "sales_items: who sells or manages" on public.sales_items for select to authenticated
  using (public.has_venue_permission(venue_id, 'sales.counter') or public.has_venue_permission(venue_id, 'sales.manage'));

drop policy if exists "sales_shifts: own, or who manages" on public.sales_shifts;
create policy "sales_shifts: own, or who manages" on public.sales_shifts for select to authenticated
  using (public.has_venue_permission(venue_id, 'sales.manage')
         or (opened_by = (select auth.uid()) and public.has_venue_permission(venue_id, 'sales.counter')));

drop policy if exists "sales: own, or who manages" on public.sales;
create policy "sales: own, or who manages" on public.sales for select to authenticated
  using (public.has_venue_permission(venue_id, 'sales.manage')
         or (sold_by = (select auth.uid()) and public.has_venue_permission(venue_id, 'sales.counter')));

drop policy if exists "sale_lines: with their sale" on public.sale_lines;
create policy "sale_lines: with their sale" on public.sale_lines for select to authenticated
  using (exists (select 1 from public.sales s where s.id = sale_lines.sale_id));

-- ---------------------------------------------------------------------
-- The price list
-- ---------------------------------------------------------------------

-- A new item at [venue_id] ([item_id] null) or changes to one, from
-- [details]: name, category, price, is_active. Its id.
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
  v_id uuid;
begin
  if not public.has_venue_permission(v_venue, 'sales.manage') then
    raise exception 'Only the owner and managers can change the price list.';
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
    insert into public.sales_items (venue_id, name, category, price, is_active, created_by, updated_by)
    values (v_venue, v_name, v_category, v_price, v_active, (select auth.uid()), (select auth.uid()))
    returning id into v_id;
    return v_id;
  end if;
  update public.sales_items i
     set name = v_name, category = v_category, price = v_price, is_active = v_active, updated_by = (select auth.uid())
   where i.id = sales_save_item.item_id;
  return sales_save_item.item_id;
end;
$$;

-- Removes an item from the price list. Sales keep its name and price.
create or replace function public.sales_delete_item(item_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_venue uuid;
begin
  select i.venue_id into v_venue from public.sales_items i where i.id = sales_delete_item.item_id;
  if v_venue is null or not public.has_venue_permission(v_venue, 'sales.manage') then
    raise exception 'This item isn''t there any more.';
  end if;
  delete from public.sales_items i where i.id = sales_delete_item.item_id;
end;
$$;

-- ---------------------------------------------------------------------
-- Cash shifts
-- ---------------------------------------------------------------------

-- The caller opens their shift at [venue_id] with [opening_cash] in the
-- drawer. Its id.
create or replace function public.sales_open_shift(venue_id uuid, opening_cash int)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  if not public.has_venue_permission(sales_open_shift.venue_id, 'sales.counter') then
    raise exception 'Your role here doesn''t include the sales counter.';
  end if;
  if sales_open_shift.opening_cash is null or sales_open_shift.opening_cash not between 0 and 10000000 then
    raise exception 'Enter the cash in the drawer (0 or more).';
  end if;
  if exists (select 1 from public.sales_shifts s
             where s.venue_id = sales_open_shift.venue_id and s.opened_by = (select auth.uid()) and s.closed_at is null) then
    raise exception 'Your cash drawer is already open.';
  end if;
  insert into public.sales_shifts (venue_id, opened_by, opening_cash)
  values (sales_open_shift.venue_id, (select auth.uid()), sales_open_shift.opening_cash)
  returning id into v_id;
  return v_id;
end;
$$;

-- The cash a shift should have: what it started with and its cash sales
-- (voided ones gave the money back).
create or replace function public.sales_expected_cash(shift_id uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select s.opening_cash + coalesce((select sum(x.total) from public.sales x
                                    where x.shift_id = s.id and x.method = 'cash' and x.status = 'completed'), 0)::int
  from public.sales_shifts s where s.id = sales_expected_cash.shift_id
$$;
revoke execute on function public.sales_expected_cash(uuid) from public, anon, authenticated;

-- Closes [shift_id] with the cash counted: its opener, or the owner or a
-- manager (someone who left without closing). Counted less expected: 0 when
-- it matches, below 0 when cash is short.
create or replace function public.sales_close_shift(shift_id uuid, counted_cash int, note text default null)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_shift public.sales_shifts;
  v_expected int;
  v_note text := nullif(trim(coalesce(sales_close_shift.note, '')), '');
begin
  select * into v_shift from public.sales_shifts s where s.id = sales_close_shift.shift_id for update;
  if v_shift.id is null
     or not (public.has_venue_permission(v_shift.venue_id, 'sales.manage')
             or (v_shift.opened_by = (select auth.uid()) and public.has_venue_permission(v_shift.venue_id, 'sales.counter'))) then
    raise exception 'This cash drawer isn''t there any more.';
  end if;
  if v_shift.closed_at is not null then
    raise exception 'This cash drawer is already closed.';
  end if;
  if sales_close_shift.counted_cash is null or sales_close_shift.counted_cash not between 0 and 10000000 then
    raise exception 'Enter the cash you counted (0 or more).';
  end if;
  if char_length(v_note) > 500 then
    raise exception 'Keep the note under 500 characters.';
  end if;
  v_expected := public.sales_expected_cash(v_shift.id);
  update public.sales_shifts s
     set closed_at = now(), closed_by = (select auth.uid()), expected_cash = v_expected,
         counted_cash = sales_close_shift.counted_cash, note = v_note
   where s.id = v_shift.id;
  return sales_close_shift.counted_cash - v_expected;
end;
$$;

-- ---------------------------------------------------------------------
-- Selling
-- ---------------------------------------------------------------------

-- A sale at [venue_id] in the caller's open shift, from [details]:
--   lines          [{item_id, quantity}] from the price list (its price), or
--                  [{name, price, quantity}] for something not on it
--   discount       Ngultrum off the whole sale (0 for none)
--   method         cash, mbob, bank or other
--   reference      e.g. the mBoB journal number
--   customer_name  who bought it, if given
-- Records its payment (the venue's next receipt number). The sale's id.
create or replace function public.sales_record_sale(venue_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(sales_record_sale.details, '{}');
  v_venue uuid := sales_record_sale.venue_id;
  v_me uuid := (select auth.uid());
  v_shift uuid;
  v_lines jsonb := d -> 'lines';
  v_line jsonb;
  v_item public.sales_items;
  v_name text;
  v_price int;
  v_qty int;
  v_subtotal bigint := 0;
  v_discount_text text := nullif(trim(coalesce(d ->> 'discount', '')), '');
  v_discount int := 0;
  v_method text := coalesce(nullif(d ->> 'method', ''), 'cash');
  v_reference text := nullif(trim(coalesce(d ->> 'reference', '')), '');
  v_customer text := nullif(regexp_replace(trim(coalesce(d ->> 'customer_name', '')), '\s+', ' ', 'g'), '');
  v_sale uuid := gen_random_uuid();
  v_payment uuid;
  v_receipt int;
  v_rows jsonb := '[]';
begin
  if not public.has_venue_permission(v_venue, 'sales.counter') then
    raise exception 'Your role here doesn''t include the sales counter.';
  end if;
  select s.id into v_shift from public.sales_shifts s
   where s.venue_id = v_venue and s.opened_by = v_me and s.closed_at is null;
  if v_shift is null then
    raise exception 'Open your cash drawer first.';
  end if;
  if v_lines is null or jsonb_typeof(v_lines) <> 'array' or jsonb_array_length(v_lines) = 0 then
    raise exception 'Add something to the sale.';
  end if;
  if jsonb_array_length(v_lines) > 50 then
    raise exception 'One sale takes up to 50 lines.';
  end if;

  for v_line in select * from jsonb_array_elements(v_lines) loop
    if coalesce(v_line ->> 'quantity', '') !~ '^\d{1,4}$' or (v_line ->> 'quantity')::int not between 1 and 1000 then
      raise exception 'Each line needs a quantity from 1 to 1000.';
    end if;
    v_qty := (v_line ->> 'quantity')::int;
    if nullif(v_line ->> 'item_id', '') is not null then
      select * into v_item from public.sales_items i
       where i.id = (v_line ->> 'item_id')::uuid and i.venue_id = v_venue and i.is_active;
      if v_item.id is null then
        raise exception 'An item in the sale is no longer on the price list.';
      end if;
      v_name := v_item.name;
      v_price := v_item.price;
    else
      v_name := regexp_replace(trim(coalesce(v_line ->> 'name', '')), '\s+', ' ', 'g');
      if char_length(v_name) not between 1 and 80 then
        raise exception 'Name what is being sold (up to 80 characters).';
      end if;
      if coalesce(v_line ->> 'price', '') !~ '^\d{1,8}$' or (v_line ->> 'price')::int not between 1 and 10000000 then
        raise exception 'Enter a price from Nu. 1 for %.', v_name;
      end if;
      v_price := (v_line ->> 'price')::int;
    end if;
    v_subtotal := v_subtotal + v_price::bigint * v_qty;
    v_rows := v_rows || jsonb_build_object('item_id', v_line ->> 'item_id', 'name', v_name, 'price', v_price, 'quantity', v_qty);
  end loop;

  if v_discount_text is not null then
    if v_discount_text !~ '^\d{1,8}$' then
      raise exception 'Enter the discount in whole Ngultrum.';
    end if;
    v_discount := v_discount_text::int;
  end if;
  if v_discount >= v_subtotal then
    raise exception 'A discount can''t take the whole price.';
  end if;
  if v_subtotal - v_discount > 10000000 then
    raise exception 'That is more than one sale can take (Nu. 1,00,00,000).';
  end if;
  if v_method not in ('cash', 'mbob', 'bank', 'other') then
    raise exception 'Choose how they paid.';
  end if;
  if char_length(v_reference) > 100 then
    raise exception 'Keep the reference under 100 characters.';
  end if;
  if char_length(v_customer) > 100 then
    raise exception 'Keep the customer''s name under 100 characters.';
  end if;

  insert into public.payments (venue_id, module_key, reference_id, amount, method, reference, recorded_by, payer_name)
  values (v_venue, 'sales_counter', v_sale, (v_subtotal - v_discount)::int, v_method, v_reference, v_me, v_customer)
  returning id, receipt_no into v_payment, v_receipt;

  insert into public.sales (id, venue_id, shift_id, payment_id, receipt_no, customer_name, subtotal, discount, total,
                            method, reference, sold_by)
  values (v_sale, v_venue, v_shift, v_payment, v_receipt, v_customer, v_subtotal::int, v_discount,
          (v_subtotal - v_discount)::int, v_method, v_reference, v_me);

  insert into public.sale_lines (sale_id, item_id, name, unit_price, quantity, line_total)
  select v_sale, nullif(r ->> 'item_id', '')::uuid, r ->> 'name', (r ->> 'price')::int, (r ->> 'quantity')::int,
         (r ->> 'price')::int * (r ->> 'quantity')::int
  from jsonb_array_elements(v_rows) r;

  return v_sale;
end;
$$;

-- Voids [sale_id] (the owner or a manager), with [reason]: it stays in the
-- history, its payment marked refunded, and it leaves the totals.
create or replace function public.sales_void_sale(sale_id uuid, reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_sale public.sales;
  v_reason text := nullif(regexp_replace(trim(coalesce(sales_void_sale.reason, '')), '\s+', ' ', 'g'), '');
begin
  select * into v_sale from public.sales s where s.id = sales_void_sale.sale_id for update;
  if v_sale.id is null or not public.has_venue_permission(v_sale.venue_id, 'sales.manage') then
    raise exception 'Only the owner and managers can void a sale.';
  end if;
  if v_sale.status = 'voided' then
    raise exception 'This sale is already voided.';
  end if;
  if char_length(v_reason) not between 3 and 300 then
    raise exception 'Say why it is voided (3 to 300 characters).';
  end if;
  update public.sales s
     set status = 'voided', void_reason = v_reason, voided_by = (select auth.uid()), voided_at = now()
   where s.id = v_sale.id;
  update public.payments p set status = 'refunded' where p.id = v_sale.payment_id;
end;
$$;

revoke execute on function public.sales_save_item(uuid, uuid, jsonb), public.sales_delete_item(uuid),
  public.sales_open_shift(uuid, int), public.sales_close_shift(uuid, int, text),
  public.sales_record_sale(uuid, jsonb), public.sales_void_sale(uuid, text) from public, anon;
grant execute on function public.sales_save_item(uuid, uuid, jsonb), public.sales_delete_item(uuid),
  public.sales_open_shift(uuid, int), public.sales_close_shift(uuid, int, text),
  public.sales_record_sale(uuid, jsonb), public.sales_void_sale(uuid, text) to authenticated;
