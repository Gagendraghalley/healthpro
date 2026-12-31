-- =====================================================================
-- Purchases (Office -> Assets): the full cycle of buying from a supplier.
--   1. Purchase order (ours, PO-0001).
--   2. The supplier's sales order: what they agree to supply, at what price.
--   3. The supplier's purchase invoice, on credit (or paid, or split): one
--      line in Expenses (source 'purchase'), so in Payables until paid.
--   4. Received vouchers (GRN-0001): the supplier's delivery voucher and
--      ours, all at once or in parts. Assets go into the register.
--   5. Purchase return (PR-0001): goods sent back.
--   6. The supplier's sales return (credit note): comes off what is owed;
--      what was already paid comes back as a refund (by bank: into the bank
--      book). gym_expenses.returned is what came back of a paid line.
-- Everything is the organisation's, for whoever keeps the assets
-- (office.assets); paying an invoice is settle_expense_credit (venue.income).
--
-- The connected-supplier test (inventory_suppliers, the Suppliers right
-- 'gym.inventory', the supplier-catalog function) is removed. The old stock
-- tables stay, as before. Safe to re-run.
-- =====================================================================

drop table if exists public.inventory_suppliers;
delete from public.permissions where key = 'gym.inventory';

-- ---------------------------------------------------------------------
-- 1. Tables
-- ---------------------------------------------------------------------

create table if not exists public.office_suppliers (
  id              uuid primary key default gen_random_uuid(),
  organisation_id uuid not null references public.organisations (id) on delete cascade,
  name            text not null check (char_length(name) between 2 and 100),
  contact         text check (char_length(contact) <= 100), -- who to ask for
  phone           text check (char_length(phone) <= 20),
  address         text check (char_length(address) <= 200),
  tpn             text check (char_length(tpn) <= 20), -- taxpayer number
  created_by      uuid constraint office_suppliers_created_by_fkey references public.profiles (id) on delete set null,
  created_at      timestamptz not null default now()
);
create unique index if not exists office_suppliers_name on public.office_suppliers (organisation_id, lower(name));

create table if not exists public.office_purchase_orders (
  id              uuid primary key default gen_random_uuid(),
  organisation_id uuid not null references public.organisations (id) on delete cascade,
  venue_id        uuid not null references public.venues (id) on delete cascade, -- the branch it is for
  order_no        int not null check (order_no >= 1), -- 1, 2, 3... per organisation
  supplier_id     uuid not null references public.office_suppliers (id),
  category        text not null check (category in ('equipment', 'supplies', 'maintenance', 'other')), -- its expense's; equipment: assets
  ordered_on      date not null,
  expected_on     date,
  note            text check (char_length(note) <= 500),
  cancelled_at    timestamptz,
  -- The supplier's sales order
  confirmed_on    date,
  sales_order_no  text check (char_length(sales_order_no) <= 60),
  -- The supplier's invoice
  invoiced_on     date,
  invoice_no      text check (char_length(invoice_no) <= 60),
  extra           int not null default 0 check (extra between 0 and 10000000), -- transport, tax
  discount        int not null default 0 check (discount between 0 and 10000000),
  invoice_total   int check (invoice_total between 1 and 10000000),
  created_by      uuid constraint office_purchase_orders_created_by_fkey references public.profiles (id) on delete set null,
  created_at      timestamptz not null default now(),
  unique (organisation_id, order_no),
  check ((invoiced_on is null) = (invoice_total is null))
);

create table if not exists public.office_purchase_lines (
  id                uuid primary key default gen_random_uuid(),
  order_id          uuid not null references public.office_purchase_orders (id) on delete cascade,
  position          int not null,
  name              text not null check (char_length(name) between 2 and 100),
  asset_category    text check (asset_category in ('equipment', 'machine', 'furniture', 'electronics', 'vehicle', 'building', 'other')),
  depreciation_rate numeric(5, 2) check (depreciation_rate > 0 and depreciation_rate <= 100),
  quantity          int not null check (quantity between 1 and 100000),        -- as ordered
  unit_price        int not null check (unit_price between 0 and 10000000),    -- Ngultrum, each
  agreed_quantity   int check (agreed_quantity between 0 and 100000),          -- as the supplier agreed
  agreed_price      int check (agreed_price between 0 and 10000000),
  received          int not null default 0 check (received >= 0),
  returned          int not null default 0 check (returned >= 0 and returned <= received)
);
create index if not exists office_purchase_lines_order on public.office_purchase_lines (order_id, position);

-- Received vouchers and purchase returns.
create table if not exists public.office_purchase_vouchers (
  id               uuid primary key default gen_random_uuid(),
  organisation_id  uuid not null references public.organisations (id) on delete cascade,
  order_id         uuid not null references public.office_purchase_orders (id) on delete cascade,
  kind             text not null check (kind in ('received', 'returned')),
  voucher_no       int not null check (voucher_no >= 1), -- per organisation and kind
  on_day           date not null,
  person           text not null check (char_length(person) between 2 and 100), -- who received, or sent back
  supplier_ref     text check (char_length(supplier_ref) <= 60), -- the supplier's delivery voucher; their sales return (credit note)
  note             text check (char_length(note) <= 500),
  lines            jsonb not null, -- [{line_id, name, quantity, unit_price}]
  -- A return the supplier has taken back
  credited_on      date,
  credited         int check (credited >= 0),
  refunded         int check (refunded >= 0), -- the part of it paid back, not taken off what is owed
  refund_method    text check (refund_method in ('cash', 'bank', 'other')),
  refund_reference text check (char_length(refund_reference) <= 60),
  created_by       uuid constraint office_purchase_vouchers_created_by_fkey references public.profiles (id) on delete set null,
  created_at       timestamptz not null default now(),
  unique (organisation_id, kind, voucher_no),
  check ((credited_on is null) = (credited is null))
);
create index if not exists office_purchase_vouchers_order on public.office_purchase_vouchers (order_id);

alter table public.office_suppliers         enable row level security;
alter table public.office_purchase_orders   enable row level security;
alter table public.office_purchase_lines    enable row level security;
alter table public.office_purchase_vouchers enable row level security;
revoke all on public.office_suppliers, public.office_purchase_orders, public.office_purchase_lines,
  public.office_purchase_vouchers from anon, authenticated;

-- The purchase an asset came with.
alter table public.office_assets add column if not exists purchase_line_id uuid
  constraint office_assets_purchase_line_fkey references public.office_purchase_lines (id) on delete set null;
alter table public.office_assets add column if not exists purchase_voucher_id uuid
  constraint office_assets_purchase_voucher_fkey references public.office_purchase_vouchers (id) on delete set null;
create index if not exists office_assets_purchase_line on public.office_assets (purchase_line_id) where purchase_line_id is not null;

alter table public.gym_expenses drop constraint if exists gym_expenses_source_check;
alter table public.gym_expenses add constraint gym_expenses_source_check
  check (source in ('payroll', 'maintenance', 'asset', 'bank', 'health_pro', 'purchase'));
-- What came back of a line already paid (goods returned): it cost [amount] - [returned].
alter table public.gym_expenses add column if not exists returned int not null default 0
  constraint gym_expenses_returned_check check (returned between 0 and amount);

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
  end
$$;

-- Part of a set split off keeps the set's rate, and the purchase it came with.
create or replace function public.office_assets_split_rate()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.split_from is not null then
    select coalesce(new.depreciation_rate, a.depreciation_rate), a.purchase_line_id, a.purchase_voucher_id
      into new.depreciation_rate, new.purchase_line_id, new.purchase_voucher_id
    from public.office_assets a where a.id = new.split_from;
  end if;
  return new;
end;
$$;
revoke execute on function public.office_assets_split_rate() from public, anon, authenticated;

-- As in 20261231000009; the cost of an asset that came with a purchase is
-- in its supplier's invoice, never added a second time.
create or replace function public.office_save_asset_rated(venue_id uuid, asset_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_rate numeric := public.office_rate_of(office_save_asset_rated.details ->> 'depreciation_rate');
  v_id uuid;
begin
  if v_rate is not null and nullif(office_save_asset_rated.details ->> 'bought_on', '') is null then
    raise exception 'Give the day it was bought: depreciation starts then.';
  end if;
  if coalesce((office_save_asset_rated.details ->> 'record_expense')::boolean, false)
     and exists (select 1 from public.office_assets a
                 where a.id = office_save_asset_rated.asset_id and a.purchase_line_id is not null) then
    raise exception 'It came with a purchase: its cost goes into Expenses with the supplier''s invoice.';
  end if;
  v_id := public.office_save_asset(office_save_asset_rated.venue_id, office_save_asset_rated.asset_id, office_save_asset_rated.details);
  update public.office_assets a set depreciation_rate = v_rate where a.id = v_id and a.depreciation_rate is distinct from v_rate;
  return v_id;
end;
$$;
revoke all on function public.office_save_asset_rated(uuid, uuid, jsonb) from public, anon;
grant execute on function public.office_save_asset_rated(uuid, uuid, jsonb) to authenticated;

-- ---------------------------------------------------------------------
-- 2. Suppliers and orders
-- ---------------------------------------------------------------------

-- The purchase [order_id], locked, once the caller is known to keep the assets.
create or replace function public.office_purchase_for(order_id uuid)
returns public.office_purchase_orders
language plpgsql
security definer
set search_path = ''
as $$
declare
  v public.office_purchase_orders;
begin
  select * into v from public.office_purchase_orders o where o.id = office_purchase_for.order_id for update;
  if v.id is null or not public.office_can(v.organisation_id, 'office.assets') then
    raise exception 'This purchase isn''t there any more.';
  end if;
  if v.cancelled_at is not null then
    raise exception 'This purchase order was cancelled.';
  end if;
  return v;
end;
$$;

-- [value] as a day not after today; [what] names it when it is missing.
create or replace function public.office_purchase_day(value text, what text)
returns date
language plpgsql
stable
set search_path = ''
as $$
declare
  v date := nullif(value, '')::date;
begin
  if v is null or v > public.bhutan_today() or v < date '2000-01-01' then
    raise exception 'Choose the day %, today or before.', what;
  end if;
  return v;
end;
$$;

-- A whole number from [low] to [high], or refused as [what].
create or replace function public.office_purchase_number(value text, low int, high int, what text)
returns int
language plpgsql
immutable
set search_path = ''
as $$
begin
  if coalesce(value, '') !~ '^[0-9]{1,8}$' or value::int not between low and high then
    raise exception '%: a whole number from % to %.', what, low, high;
  end if;
  return value::int;
end;
$$;

create or replace function public.office_save_supplier(venue_id uuid, supplier_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(office_save_supplier.details, '{}');
  v_org uuid := public.office_check(office_save_supplier.venue_id, 'office.assets');
  v_name text := trim(regexp_replace(coalesce(d ->> 'name', ''), '\s+', ' ', 'g'));
  v_id uuid := office_save_supplier.supplier_id;
begin
  if char_length(v_name) not between 2 and 100 then
    raise exception 'Give the supplier''s name (2 to 100 characters).';
  end if;
  if exists (select 1 from public.office_suppliers s
             where s.organisation_id = v_org and lower(s.name) = lower(v_name) and s.id is distinct from v_id) then
    raise exception '% is already one of your suppliers.', v_name;
  end if;
  if v_id is null then
    insert into public.office_suppliers (organisation_id, name, created_by) values (v_org, v_name, (select auth.uid())) returning id into v_id;
  end if;
  update public.office_suppliers s
     set name = v_name, contact = nullif(trim(d ->> 'contact'), ''), phone = nullif(trim(d ->> 'phone'), ''),
         address = nullif(trim(d ->> 'address'), ''), tpn = nullif(trim(d ->> 'tpn'), '')
   where s.id = v_id and s.organisation_id = v_org;
  if not found then
    raise exception 'This supplier isn''t there any more.';
  end if;
  return v_id;
end;
$$;

-- A new purchase order ([order_id] null) or changes to one the supplier has
-- not confirmed. [details]: branch_id, supplier_id, category, ordered_on,
-- expected_on, note, lines [{name, asset_category, depreciation_rate,
-- quantity, unit_price}].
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
    insert into public.office_purchase_lines (order_id, position, name, asset_category, depreciation_rate, quantity, unit_price)
    values (v_id, v_at, trim(v_line ->> 'name'), case when v_category = 'equipment' then v_line ->> 'asset_category' end,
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

create or replace function public.office_cancel_purchase(order_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v public.office_purchase_orders := public.office_purchase_for(office_cancel_purchase.order_id);
begin
  if v.invoiced_on is not null
     or exists (select 1 from public.office_purchase_lines l where l.order_id = v.id and l.received > 0) then
    raise exception 'Something was already received or invoiced: record a purchase return instead.';
  end if;
  update public.office_purchase_orders o set cancelled_at = now() where o.id = v.id;
end;
$$;

-- The supplier's sales order: confirmed_on, sales_order_no, expected_on,
-- lines [{line_id, quantity, unit_price}] (every line; 0: they can't supply
-- it). It can be put right until their invoice is in; assets already
-- received take the price.
create or replace function public.office_confirm_purchase(order_id uuid, details jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(office_confirm_purchase.details, '{}');
  v public.office_purchase_orders := public.office_purchase_for(office_confirm_purchase.order_id);
  v_on date := public.office_purchase_day(d ->> 'confirmed_on', 'the supplier confirmed it');
  v_line public.office_purchase_lines;
  v_given jsonb;
  v_quantity int;
  v_price int;
  v_total bigint := 0;
begin
  if v.invoiced_on is not null then
    raise exception 'The supplier''s invoice is already in: remove it first to change what was agreed.';
  end if;
  if v_on < v.ordered_on then
    raise exception 'The supplier confirmed it on the day it was ordered, or after.';
  end if;
  for v_line in select * from public.office_purchase_lines l where l.order_id = v.id order by l.position loop
    select x into v_given from jsonb_array_elements(coalesce(d -> 'lines', '[]')) x where x ->> 'line_id' = v_line.id::text;
    if v_given is null then
      raise exception 'Say how many % the supplier agrees to.', v_line.name;
    end if;
    v_quantity := public.office_purchase_number(v_given ->> 'quantity', 0, 100000, 'How many');
    v_price := public.office_purchase_number(v_given ->> 'unit_price', 0, 10000000, 'The price of one');
    if v_quantity < v_line.received then
      raise exception '% of % were already received.', v_line.received, v_line.name;
    end if;
    update public.office_purchase_lines l set agreed_quantity = v_quantity, agreed_price = v_price where l.id = v_line.id;
    update public.office_assets a set unit_cost = v_price where a.purchase_line_id = v_line.id and a.unit_cost <> v_price;
    v_total := v_total + v_quantity::bigint * v_price;
  end loop;
  if v_total < 1 or v_total > 10000000 then
    raise exception 'What the supplier agrees to comes to Nu. 1 to Nu. 10,000,000. If they can''t supply anything, cancel the order.';
  end if;
  update public.office_purchase_orders o
     set confirmed_on = v_on, sales_order_no = nullif(trim(d ->> 'sales_order_no'), ''),
         expected_on = coalesce(nullif(d ->> 'expected_on', '')::date, o.expected_on)
   where o.id = v.id;
end;
$$;

-- ---------------------------------------------------------------------
-- 3. The invoice
-- ---------------------------------------------------------------------

-- The supplier's invoice for all that was agreed: invoiced_on, invoice_no,
-- extra (transport, tax), discount, method and credit as payment_terms takes
-- them (on credit when not said). Goes into Expenses at the order's branch.
create or replace function public.office_invoice_purchase(order_id uuid, details jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(office_invoice_purchase.details, '{}');
  v public.office_purchase_orders := public.office_purchase_for(office_invoice_purchase.order_id);
  v_on date := public.office_purchase_day(d ->> 'invoiced_on', 'on the invoice');
  v_no text := nullif(trim(coalesce(d ->> 'invoice_no', '')), '');
  v_extra int := public.office_purchase_number(coalesce(nullif(d ->> 'extra', ''), '0'), 0, 10000000, 'Transport, tax and other charges');
  v_discount int := public.office_purchase_number(coalesce(nullif(d ->> 'discount', ''), '0'), 0, 10000000, 'The discount');
  v_method text := coalesce(nullif(d ->> 'method', ''), 'credit');
  v_total bigint;
  v_supplier text;
  v_items text;
begin
  if v.confirmed_on is null then
    raise exception 'Record the supplier''s sales order first.';
  end if;
  if v.invoiced_on is not null then
    raise exception 'The supplier''s invoice is already in.';
  end if;
  if v_no is null then
    raise exception 'Give the invoice number.';
  end if;
  if exists (select 1 from public.office_purchase_orders o
             where o.supplier_id = v.supplier_id and lower(o.invoice_no) = lower(v_no) and o.id <> v.id) then
    raise exception 'Invoice % of this supplier is already recorded.', v_no;
  end if;
  if v_method not in ('cash', 'bank', 'other', 'credit', 'split') then
    raise exception 'Choose how it is paid.';
  end if;
  select sum(l.agreed_quantity::bigint * l.agreed_price), string_agg(l.agreed_quantity || ' × ' || l.name, ', ' order by l.position)
    into v_total, v_items
  from public.office_purchase_lines l where l.order_id = v.id and l.agreed_quantity > 0;
  v_total := v_total + v_extra - v_discount;
  if v_total < 1 or v_total > 10000000 then
    raise exception 'The invoice comes to Nu. 1 to Nu. 10,000,000.';
  end if;
  select s.name into v_supplier from public.office_suppliers s where s.id = v.supplier_id;
  perform public.expense_add(v.venue_id, v_on, v.category, v_total::int, v_method, v_supplier,
    left('PO-' || lpad(v.order_no::text, 4, '0') || ', invoice ' || v_no || ': ' || v_items, 380), d -> 'credit', 'purchase', v.id);
  update public.office_purchase_orders o
     set invoiced_on = v_on, invoice_no = v_no, extra = v_extra, discount = v_discount, invoice_total = v_total::int
   where o.id = v.id;
end;
$$;

-- Takes a wrong invoice out again, with its expense: not once what was on
-- credit is paid, or goods went back.
create or replace function public.office_remove_purchase_invoice(order_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v public.office_purchase_orders := public.office_purchase_for(office_remove_purchase_invoice.order_id);
begin
  if v.invoiced_on is null then
    raise exception 'There is no invoice yet.';
  end if;
  if exists (select 1 from public.gym_expenses e where e.source = 'purchase' and e.source_id = v.id and e.credit_paid_at is not null) then
    raise exception 'This invoice was on credit and is paid: it can''t be removed.';
  end if;
  if exists (select 1 from public.office_purchase_vouchers p where p.order_id = v.id and p.kind = 'returned') then
    raise exception 'Goods on this invoice were sent back: it can''t be removed.';
  end if;
  delete from public.gym_expenses e where e.source = 'purchase' and e.source_id = v.id;
  update public.office_purchase_orders o
     set invoiced_on = null, invoice_no = null, extra = 0, discount = 0, invoice_total = null
   where o.id = v.id;
end;
$$;

-- ---------------------------------------------------------------------
-- 4. Received, and sent back
-- ---------------------------------------------------------------------

-- A received voucher: on_day, person (who received it), supplier_ref (the
-- supplier's delivery voucher), note, lines [{line_id, quantity}]. Assets go
-- into the register at the order's branch. Its id.
create or replace function public.office_receive_purchase(order_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(office_receive_purchase.details, '{}');
  v public.office_purchase_orders := public.office_purchase_for(office_receive_purchase.order_id);
  v_on date := public.office_purchase_day(d ->> 'on_day', 'it was received');
  v_person text := trim(coalesce(d ->> 'person', ''));
  v_line public.office_purchase_lines;
  v_given jsonb;
  v_quantity int;
  v_lines jsonb := '[]';
  v_id uuid;
begin
  if v.confirmed_on is null then
    raise exception 'Record the supplier''s sales order first.';
  end if;
  if char_length(v_person) not between 2 and 100 then
    raise exception 'Say who received it.';
  end if;
  perform 1 from public.organisations o where o.id = v.organisation_id for update;
  insert into public.office_purchase_vouchers (organisation_id, order_id, kind, voucher_no, on_day, person, supplier_ref, note, lines, created_by)
  values (v.organisation_id, v.id, 'received',
          (select coalesce(max(p.voucher_no), 0) + 1 from public.office_purchase_vouchers p
           where p.organisation_id = v.organisation_id and p.kind = 'received'),
          v_on, v_person, nullif(trim(d ->> 'supplier_ref'), ''), nullif(trim(d ->> 'note'), ''), '[]', (select auth.uid()))
  returning id into v_id;
  for v_line in select * from public.office_purchase_lines l where l.order_id = v.id order by l.position loop
    select x into v_given from jsonb_array_elements(coalesce(d -> 'lines', '[]')) x where x ->> 'line_id' = v_line.id::text;
    continue when v_given is null;
    v_quantity := public.office_purchase_number(v_given ->> 'quantity', 0, 100000, 'How many');
    continue when v_quantity = 0;
    if v_quantity > v_line.agreed_quantity - v_line.received then
      raise exception 'Only % of % are still to come.', v_line.agreed_quantity - v_line.received, v_line.name;
    end if;
    update public.office_purchase_lines l set received = l.received + v_quantity where l.id = v_line.id;
    v_lines := v_lines || jsonb_build_object('line_id', v_line.id, 'name', v_line.name, 'quantity', v_quantity, 'unit_price', v_line.agreed_price);
    if v.category = 'equipment' then
      insert into public.office_assets (organisation_id, venue_id, name, category, quantity, unit_cost, bought_on, supplier,
                                        depreciation_rate, purchase_line_id, purchase_voucher_id, created_by, updated_by)
      values (v.organisation_id, v.venue_id, v_line.name, v_line.asset_category, v_quantity, v_line.agreed_price, v_on,
              (select s.name from public.office_suppliers s where s.id = v.supplier_id), v_line.depreciation_rate, v_line.id, v_id,
              (select auth.uid()), (select auth.uid()));
    end if;
  end loop;
  if jsonb_array_length(v_lines) = 0 then
    raise exception 'Enter how many were received.';
  end if;
  update public.office_purchase_vouchers p set lines = v_lines where p.id = v_id;
  return v_id;
end;
$$;

-- Takes a wrong received voucher out, with the assets it put in the
-- register: not once something was sent back or happened to them.
create or replace function public.office_remove_purchase_receipt(voucher_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_voucher public.office_purchase_vouchers;
  v public.office_purchase_orders;
begin
  select * into v_voucher from public.office_purchase_vouchers p where p.id = office_remove_purchase_receipt.voucher_id and p.kind = 'received';
  if v_voucher.id is null then
    raise exception 'This voucher isn''t there any more.';
  end if;
  v := public.office_purchase_for(v_voucher.order_id);
  if exists (select 1 from public.office_purchase_vouchers p where p.order_id = v.id and p.kind = 'returned') then
    raise exception 'Goods of this purchase were sent back: the voucher can''t be removed.';
  end if;
  if exists (select 1 from public.office_assets a join public.office_asset_events e on e.asset_id = a.id
             where a.purchase_voucher_id = v_voucher.id) then
    raise exception 'Something was already recorded for these assets: the voucher can''t be removed.';
  end if;
  delete from public.office_assets a where a.purchase_voucher_id = v_voucher.id;
  update public.office_purchase_lines l
     set received = l.received - (x ->> 'quantity')::int
    from jsonb_array_elements(v_voucher.lines) x
   where l.id = (x ->> 'line_id')::uuid;
  delete from public.office_purchase_vouchers p where p.id = v_voucher.id;
end;
$$;

-- A purchase return: on_day, person (who sent it back), note (why), lines
-- [{line_id, quantity}]. Assets are written off the register, without
-- depreciation: they are paid for only as far as the supplier doesn't credit
-- them. The money waits for the supplier's sales return. Its id.
create or replace function public.office_return_purchase(order_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(office_return_purchase.details, '{}');
  v public.office_purchase_orders := public.office_purchase_for(office_return_purchase.order_id);
  v_on date := public.office_purchase_day(d ->> 'on_day', 'it was sent back');
  v_person text := trim(coalesce(d ->> 'person', ''));
  v_note text := nullif(trim(coalesce(d ->> 'note', '')), '');
  v_line public.office_purchase_lines;
  v_asset record;
  v_given jsonb;
  v_quantity int;
  v_left int;
  v_take int;
  v_event uuid;
  v_lines jsonb := '[]';
  v_no int;
  v_id uuid;
begin
  if v.invoiced_on is null then
    raise exception 'Record the supplier''s invoice first: what is sent back comes off it.';
  end if;
  if char_length(v_person) not between 2 and 100 then
    raise exception 'Say who sent it back.';
  end if;
  if v_note is null then
    raise exception 'Say why it is sent back.';
  end if;
  perform 1 from public.organisations o where o.id = v.organisation_id for update;
  select coalesce(max(p.voucher_no), 0) + 1 into v_no from public.office_purchase_vouchers p
  where p.organisation_id = v.organisation_id and p.kind = 'returned';
  for v_line in select * from public.office_purchase_lines l where l.order_id = v.id order by l.position loop
    select x into v_given from jsonb_array_elements(coalesce(d -> 'lines', '[]')) x where x ->> 'line_id' = v_line.id::text;
    continue when v_given is null;
    v_quantity := public.office_purchase_number(v_given ->> 'quantity', 0, 100000, 'How many');
    continue when v_quantity = 0;
    if v_quantity > v_line.received - v_line.returned then
      raise exception 'Only % of % can be sent back.', v_line.received - v_line.returned, v_line.name;
    end if;
    update public.office_purchase_lines l set returned = l.returned + v_quantity where l.id = v_line.id;
    v_lines := v_lines || jsonb_build_object('line_id', v_line.id, 'name', v_line.name, 'quantity', v_quantity, 'unit_price', v_line.agreed_price);
    if v.category = 'equipment' then
      v_left := v_quantity;
      -- The damaged ones first.
      for v_asset in select a.id, a.quantity from public.office_assets a
                     where a.purchase_line_id = v_line.id and a.status not in ('lost', 'disposed')
                     order by (a.status = 'damaged') desc, a.created_at, a.id loop
        exit when v_left = 0;
        v_take := least(v_left, v_asset.quantity);
        v_event := public.office_record_asset_event(v_asset.id, jsonb_build_object('kind', 'disposed', 'happened_on', v_on,
          'quantity', v_take, 'amount', least(v_take::bigint * v_line.agreed_price, 100000000), 'done_by', v_person,
          'note', left('Returned to the supplier (PR-' || lpad(v_no::text, 4, '0') || '): ' || v_note, 500)));
        update public.office_assets a set depreciation_rate = null
        where a.id = (select e.asset_id from public.office_asset_events e where e.id = v_event);
        v_left := v_left - v_take;
      end loop;
      if v_left > 0 then
        raise exception 'Only % of % are still in the asset register.', v_quantity - v_left, v_line.name;
      end if;
    end if;
  end loop;
  if jsonb_array_length(v_lines) = 0 then
    raise exception 'Enter how many are sent back.';
  end if;
  insert into public.office_purchase_vouchers (organisation_id, order_id, kind, voucher_no, on_day, person, note, lines, created_by)
  values (v.organisation_id, v.id, 'returned', v_no, v_on, v_person, v_note, v_lines, (select auth.uid()))
  returning id into v_id;
  return v_id;
end;
$$;

-- The supplier's sales return for purchase return [voucher_id]: credited_on,
-- supplier_ref (their credit note), amount, refund_method, refund_reference.
-- It comes off what is still owed first; the rest was already paid, so the
-- supplier pays it back.
create or replace function public.office_credit_purchase_return(voucher_id uuid, details jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(office_credit_purchase_return.details, '{}');
  v_voucher public.office_purchase_vouchers;
  v public.office_purchase_orders;
  v_on date := public.office_purchase_day(d ->> 'credited_on', 'on the supplier''s sales return');
  v_amount int;
  v_left int;
  v_take int;
  v_refund int;
  v_how text := nullif(d ->> 'refund_method', '');
  v_ref text := nullif(left(trim(coalesce(d ->> 'refund_reference', '')), 60), '');
  v_account uuid;
  e public.gym_expenses;
begin
  select * into v_voucher from public.office_purchase_vouchers p
  where p.id = office_credit_purchase_return.voucher_id and p.kind = 'returned';
  if v_voucher.id is null then
    raise exception 'This return isn''t there any more.';
  end if;
  v := public.office_purchase_for(v_voucher.order_id);
  -- Read again under the order's lock: not twice.
  select * into v_voucher from public.office_purchase_vouchers p where p.id = v_voucher.id;
  if v_voucher.credited_on is not null then
    raise exception 'The supplier''s sales return is already recorded.';
  end if;
  if v_on < v_voucher.on_day then
    raise exception 'The supplier took it back on the day it was sent, or after.';
  end if;
  v_amount := public.office_purchase_number(d ->> 'amount', 0, 10000000, 'What the supplier credits');
  if v_amount > (select coalesce(sum(x.amount - x.returned), 0) from public.gym_expenses x where x.source = 'purchase' and x.source_id = v.id) then
    raise exception 'That is more than what is left of the invoice.';
  end if;
  v_left := v_amount;
  for e in select * from public.gym_expenses x where x.source = 'purchase' and x.source_id = v.id
             and x.method = 'credit' and x.credit_paid_at is null for update loop
    v_take := least(v_left, e.amount);
    if v_take = e.amount then
      delete from public.gym_expenses x where x.id = e.id;
    elsif v_take > 0 then
      update public.gym_expenses x set amount = x.amount - v_take, updated_by = (select auth.uid()) where x.id = e.id;
    end if;
    v_left := v_left - v_take;
  end loop;
  v_refund := v_left;
  if v_refund > 0 then
    if v_how is null or v_how not in ('cash', 'bank', 'other') then
      raise exception 'Nu. % was already paid: choose how the supplier pays it back.', v_refund;
    end if;
    for e in select * from public.gym_expenses x where x.source = 'purchase' and x.source_id = v.id and x.amount > x.returned
             order by x.amount desc, x.id for update loop
      exit when v_left = 0;
      v_take := least(v_left, e.amount - e.returned);
      update public.gym_expenses x set returned = x.returned + v_take, updated_by = (select auth.uid()) where x.id = e.id;
      v_left := v_left - v_take;
    end loop;
    if v_how = 'bank' then
      v_account := coalesce(public.office_business_account(v.organisation_id, 'expense'), public.office_route_account(v.organisation_id, 'bank'));
      if v_account is not null then
        insert into public.office_bank_entries (organisation_id, account_id, entry_on, kind, amount, reference, description, created_by)
        values (v.organisation_id, v_account, v_on, 'money_in', v_refund, v_ref,
                left('Refund from ' || (select s.name from public.office_suppliers s where s.id = v.supplier_id)
                     || ' · PO-' || lpad(v.order_no::text, 4, '0') || ' · PR-' || lpad(v_voucher.voucher_no::text, 4, '0'), 200),
                (select auth.uid()));
      end if;
    end if;
  end if;
  update public.office_purchase_vouchers p
     set credited_on = v_on, credited = v_amount, supplier_ref = nullif(trim(d ->> 'supplier_ref'), ''), refunded = v_refund,
         refund_method = case when v_refund > 0 then v_how end, refund_reference = case when v_refund > 0 then v_ref end
   where p.id = v_voucher.id;
end;
$$;

-- ---------------------------------------------------------------------
-- 5. Reading them
-- ---------------------------------------------------------------------

-- The organisation's suppliers and purchases (newest first), each with its
-- lines, vouchers, and its invoice's lines in Expenses (payments).
create or replace function public.office_purchases(venue_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_org uuid := public.office_check(office_purchases.venue_id, 'office.assets');
begin
  return jsonb_build_object(
    'suppliers', coalesce((select jsonb_agg(to_jsonb(s) - 'created_by' - 'created_at' order by lower(s.name))
                           from public.office_suppliers s where s.organisation_id = v_org), '[]'::jsonb),
    'orders', coalesce((
      select jsonb_agg(to_jsonb(o) - 'created_by' || jsonb_build_object(
               'ordered_by', (select nullif(trim(p.full_name), '') from public.profiles p where p.id = o.created_by),
               'lines', coalesce((select jsonb_agg(to_jsonb(l) order by l.position)
                                  from public.office_purchase_lines l where l.order_id = o.id), '[]'::jsonb),
               'vouchers', coalesce((select jsonb_agg(to_jsonb(p) - 'created_by' order by p.on_day, p.created_at)
                                     from public.office_purchase_vouchers p where p.order_id = o.id), '[]'::jsonb),
               'payments', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'voucher_no', e.voucher_no, 'amount', e.amount,
                                       'returned', e.returned, 'method', e.method, 'spent_on', e.spent_on, 'due_on', e.due_on,
                                       'paid_at', e.credit_paid_at, 'paid_method', e.credit_paid_method,
                                       'paid_reference', e.credit_paid_reference) order by e.voucher_no)
                                     from public.gym_expenses e where e.source = 'purchase' and e.source_id = o.id), '[]'::jsonb))
             order by o.order_no desc)
      from public.office_purchase_orders o where o.organisation_id = v_org), '[]'::jsonb));
end;
$$;

revoke all on function public.office_purchase_for(uuid), public.office_purchase_day(text, text),
  public.office_purchase_number(text, int, int, text) from public, anon, authenticated;
revoke all on function public.office_save_supplier(uuid, uuid, jsonb), public.office_save_purchase_order(uuid, uuid, jsonb),
  public.office_cancel_purchase(uuid), public.office_confirm_purchase(uuid, jsonb), public.office_invoice_purchase(uuid, jsonb),
  public.office_remove_purchase_invoice(uuid), public.office_receive_purchase(uuid, jsonb), public.office_remove_purchase_receipt(uuid),
  public.office_return_purchase(uuid, jsonb), public.office_credit_purchase_return(uuid, jsonb), public.office_purchases(uuid) from public, anon;
grant execute on function public.office_save_supplier(uuid, uuid, jsonb), public.office_save_purchase_order(uuid, uuid, jsonb),
  public.office_cancel_purchase(uuid), public.office_confirm_purchase(uuid, jsonb), public.office_invoice_purchase(uuid, jsonb),
  public.office_remove_purchase_invoice(uuid), public.office_receive_purchase(uuid, jsonb), public.office_remove_purchase_receipt(uuid),
  public.office_return_purchase(uuid, jsonb), public.office_credit_purchase_return(uuid, jsonb), public.office_purchases(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- 6. Depreciation: what of an invoice is spread over its assets' months
-- ---------------------------------------------------------------------

-- As in 20261231000009, with 'purchases': [{id, amount}], the part of each
-- invoice line in Expenses that is spread.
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
      -- An invoice may be for several assets, some with a rate, and transport:
      -- only what those with a rate cost is spread, taken from its lines in turn.
      select jsonb_agg(jsonb_build_object('id', x.id, 'amount', least(x.net, x.spread - x.before)))
      from (
        select e.id, e.amount - e.returned as net, r.spread,
               coalesce(sum(e.amount - e.returned) over (partition by e.source_id order by e.voucher_no
                                                         rows between unbounded preceding and 1 preceding), 0) as before
        from public.gym_expenses e
        join (select l.order_id, sum(a.unit_cost::bigint * a.quantity) as spread
              from public.office_assets a join public.office_purchase_lines l on l.id = a.purchase_line_id
              where a.venue_id = v_venue and a.depreciation_rate is not null and a.bought_on is not null
              group by l.order_id) r on r.order_id = e.source_id
        where e.venue_id = v_venue and e.source = 'purchase'
      ) x where least(x.net, x.spread - x.before) > 0), '[]'::jsonb));
end;
$$;
revoke all on function public.gym_depreciation(uuid, date) from public, anon;
grant execute on function public.gym_depreciation(uuid, date) to authenticated;
