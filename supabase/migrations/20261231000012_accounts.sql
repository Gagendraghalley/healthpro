-- =====================================================================
-- The cash book and the accounts (Office -> Cash book, Office -> Accounts).
--   * office_journal(org): every transaction as a debit to one account and a
--     credit to another, worked out when read from what is already recorded
--     (payments, sales, expenses, purchases, stock, assets, the bank books,
--     the cash book). Nothing is stored twice, so the accounts can't differ
--     from the pages, and every entry balances.
--   * The cash book is the journal's Cash account, a branch at a time.
--   * office_cash_settings: the cash a branch had on the day its book starts.
--   * office_cash_entries: cash that is no sale, payment or expense.
--   * office_journal_entries: the accountant's own entries.
--   * gym_expenses.drawer_id: an expense paid out of an open cash drawer; the
--     drawer then expects that much less.
-- Safe to re-run.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. The right to see the accounts: the owner's only, unless given
-- ---------------------------------------------------------------------
do $$
declare
  v_new boolean;
begin
  insert into public.permissions (key, scope, module_key, name, description, sort_order)
  values ('office.accounts', 'venue', 'office', 'Accounts',
          'Profit & loss, balance sheet, trial balance and the ledger, and entries in them', 440)
  on conflict (key) do update set name = excluded.name, description = excluded.description, sort_order = excluded.sort_order
  returning (xmax = 0) into v_new;
  if v_new then
    insert into public.role_permissions (role_id, permission_key)
    select r.id, 'office.accounts' from public.roles r where r.key = 'owner' and r.organisation_id is null
    on conflict do nothing;
  end if;
end;
$$;

create or replace function public.office_check(venue uuid, perm text)
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_org uuid;
begin
  select v.organisation_id into v_org from public.venues v where v.id = venue;
  if v_org is null or not public.has_permission_in_organisation(venue, perm) then
    raise exception '%', case perm
      when 'office.bank' then 'Only the owner, or someone given the bank book, can do this.'
      when 'office.assets' then 'Only the owner, or someone given the assets, can do this.'
      when 'office.attendance' then 'Only the owner, or someone given staff attendance, can do this.'
      when 'office.accounts' then 'Only the owner, or someone given the accounts, can do this.'
      else 'Only the owner, or someone given payroll, can do this.'
    end;
  end if;
  return v_org;
end;
$$;

-- ---------------------------------------------------------------------
-- 2. Tables
-- ---------------------------------------------------------------------
create table if not exists public.office_cash_settings (
  venue_id     uuid primary key references public.venues (id) on delete cascade,
  opening_on   date not null,
  opening_cash bigint not null check (opening_cash between 0 and 100000000),
  updated_by   uuid constraint office_cash_settings_updated_by_fkey references public.profiles (id) on delete set null,
  updated_at   timestamptz not null default now()
);

create table if not exists public.office_cash_entries (
  id              uuid primary key default gen_random_uuid(),
  organisation_id uuid not null references public.organisations (id) on delete cascade,
  venue_id        uuid not null references public.venues (id) on delete cascade,
  on_day          date not null,
  kind            text not null check (kind in ('owner_in', 'owner_out', 'loan_in', 'loan_out', 'withheld_out', 'gst_out',
                                                'asset_sale_in', 'other_in', 'branch_out', 'over', 'short')),
  amount          int not null check (amount between 1 and 100000000),
  to_venue_id     uuid references public.venues (id) on delete cascade, -- branch_out: the branch it went to
  note            text check (char_length(note) <= 200),
  created_by      uuid constraint office_cash_entries_created_by_fkey references public.profiles (id) on delete set null,
  created_at      timestamptz not null default now(),
  check ((kind = 'branch_out') = (to_venue_id is not null) and to_venue_id is distinct from venue_id)
);
create index if not exists office_cash_entries_org on public.office_cash_entries (organisation_id, on_day);

create table if not exists public.office_journal_entries (
  id              uuid primary key default gen_random_uuid(),
  organisation_id uuid not null references public.organisations (id) on delete cascade,
  entry_no        int not null,
  on_day          date not null,
  debit           text not null,
  credit          text not null check (credit <> debit),
  amount          bigint not null check (amount between 1 and 1000000000),
  note            text not null check (char_length(note) between 3 and 300),
  created_by      uuid constraint office_journal_entries_created_by_fkey references public.profiles (id) on delete set null,
  created_at      timestamptz not null default now(),
  unique (organisation_id, entry_no)
);

alter table public.office_cash_settings enable row level security;
alter table public.office_cash_entries enable row level security;
alter table public.office_journal_entries enable row level security;
revoke all on public.office_cash_settings, public.office_cash_entries, public.office_journal_entries from anon, authenticated;

-- What money in or out of a bank was for (null: to be sorted), and whose cash
-- a deposit or withdrawal moved (null: the main branch's).
alter table public.office_bank_entries add column if not exists against text;
alter table public.office_bank_entries add column if not exists cash_venue_id uuid
  constraint office_bank_entries_cash_venue_fkey references public.venues (id) on delete set null;
alter table public.gym_expenses add column if not exists drawer_id uuid
  constraint gym_expenses_drawer_fkey references public.sales_shifts (id) on delete set null;
create index if not exists gym_expenses_drawer on public.gym_expenses (drawer_id) where drawer_id is not null;

-- ---------------------------------------------------------------------
-- 3. Cash paid out of a drawer
-- ---------------------------------------------------------------------
create or replace function public.sales_drawer_paid(shift_id uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(sum(e.amount), 0)::int from public.gym_expenses e
  where e.drawer_id = $1 and case when e.method = 'credit' then e.credit_paid_method else e.method end = 'cash';
$$;

-- As in 20261231000003, less what was paid out of the drawer.
create or replace function public.sales_expected_cash(shift_id uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select greatest(0, s.opening_cash
         + coalesce((select sum(x.total) from public.sales x
                     where x.shift_id = s.id and x.method = 'cash' and x.paid_parts = '[]' and x.status = 'completed'), 0)::int
         + coalesce((select sum((part ->> 'amount')::int)
                     from public.sales x cross join lateral jsonb_array_elements(x.paid_parts) part
                     where x.shift_id = s.id and part ->> 'method' = 'cash' and x.status = 'completed'), 0)::int
         + coalesce((select sum(x.total - x.paid_now) from public.sales x
                     where x.credit_paid_shift_id = s.id and x.credit_paid_method = 'cash'
                       and x.status = 'completed'), 0)::int
         - public.sales_drawer_paid(s.id))
  from public.sales_shifts s where s.id = sales_expected_cash.shift_id
$$;
-- For the counter: what was paid out of a drawer (null to anyone else).
create or replace function public.cash_paid_out(shift public.sales_shifts)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select case when public.has_venue_permission(shift.venue_id, 'sales.counter') or public.has_venue_permission(shift.venue_id, 'sales.manage')
              then public.sales_drawer_paid(shift.id) end;
$$;

-- The drawers open now, with the cash each should hold.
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
begin
  select v.organisation_id into v_org from public.venues v where v.id = office_open_drawers.venue_id;
  if v_org is null or not (public.office_can(v_org, 'office.bank') or public.office_can(v_org, 'office.assets')) then
    raise exception 'Only the owner, or someone given the bank book, can do this.';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', s.id, 'venue_id', s.venue_id, 'cash', public.sales_expected_cash(s.id), 'opened_at', s.opened_at,
                                        'opener', (select nullif(trim(p.full_name), '') from public.profiles p where p.id = s.opened_by))
                     order by s.opened_at)
    from public.sales_shifts s join public.venues v on v.id = s.venue_id
    where v.organisation_id = v_org and s.closed_at is null), '[]'::jsonb);
end;
$$;

-- [expense] was paid out of [drawer]: cash, the same branch, a drawer that is
-- still open and holds that much.
create or replace function public.office_link_drawer(expense uuid, drawer uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  e public.gym_expenses;
  s public.sales_shifts;
begin
  select * into e from public.gym_expenses x where x.id = expense for update;
  if (case when e.method = 'credit' then e.credit_paid_method else e.method end) is distinct from 'cash' then
    raise exception 'Only what was paid in cash comes out of a drawer.';
  end if;
  if exists (select 1 from public.sales_shifts x where x.id = e.drawer_id and x.closed_at is not null) then
    raise exception 'The drawer it came out of is closed and counted.';
  end if;
  update public.gym_expenses x set drawer_id = null where x.id = e.id;
  if drawer is null then
    return;
  end if;
  select * into s from public.sales_shifts x where x.id = drawer for update;
  if s.id is null or s.venue_id <> e.venue_id or s.closed_at is not null then
    raise exception 'Choose a cash drawer that is open at this branch.';
  end if;
  if public.sales_expected_cash(s.id) < e.amount then
    raise exception 'That drawer holds Nu. %: not enough.', public.sales_expected_cash(s.id);
  end if;
  update public.gym_expenses x set drawer_id = s.id where x.id = e.id;
end;
$$;

-- The cash part of what was just paid for [source_id], out of [drawer] (if given).
create or replace function public.office_take_from_drawer(source text, source_id uuid, drawer text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  if nullif(drawer, '') is null then
    return;
  end if;
  select e.id into v_id from public.gym_expenses e
  where e.source = $1 and e.source_id = $2 and e.method = 'cash' limit 1;
  if v_id is null then
    raise exception 'Only what was paid in cash comes out of a drawer.';
  end if;
  perform public.office_link_drawer(v_id, drawer::uuid);
end;
$$;

-- From the cash book: which drawer an expense came out of (null: none).
create or replace function public.office_pay_from_drawer(expense_id uuid, drawer_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.office_can((select v.organisation_id from public.gym_expenses e join public.venues v on v.id = e.venue_id
                            where e.id = office_pay_from_drawer.expense_id), 'office.bank') then
    raise exception 'This expense isn''t there any more.';
  end if;
  perform public.office_link_drawer(office_pay_from_drawer.expense_id, office_pay_from_drawer.drawer_id);
end;
$$;

-- A payable paid now, in cash out of a drawer when one is given.
create or replace function public.office_pay_expense(expense_id uuid, method text, reference text, drawer_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.settle_expense_credit(office_pay_expense.expense_id, office_pay_expense.method, office_pay_expense.reference);
  if office_pay_expense.drawer_id is not null then
    perform public.office_link_drawer(office_pay_expense.expense_id, office_pay_expense.drawer_id);
  end if;
end;
$$;

-- As in 20261231000010 and 20261231000011, with drawer_id.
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
  perform public.office_take_from_drawer('purchase', v.id, d ->> 'drawer_id');
  update public.office_purchase_orders o
     set invoiced_on = v_on, invoice_no = v_no, extra = v_extra, discount = v_discount, invoice_total = v_total::int
   where o.id = v.id;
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
    perform public.office_take_from_drawer('stock', v_id, d ->> 'drawer_id');
    return public.office_stock_move(i.id, 'bought', v_n, v_amount, v_on, v_note, null, null, null, v_id);
  end if;
  if v_n > i.quantity then
    raise exception 'Only % of % are in stock. Count it first if that is wrong.', greatest(i.quantity, 0), i.name;
  end if;
  return public.office_stock_move(i.id, v_kind, -v_n, null, v_on, v_note);
end;
$$;
-- As in 20261231000010, its line in the bank book known as a supplier's refund.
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
        insert into public.office_bank_entries (organisation_id, account_id, entry_on, kind, amount, reference, description, against, created_by)
        values (v.organisation_id, v_account, v_on, 'money_in', v_refund, v_ref,
                left('Refund from ' || (select s.name from public.office_suppliers s where s.id = v.supplier_id)
                     || ' · PO-' || lpad(v.order_no::text, 4, '0') || ' · PR-' || lpad(v_voucher.voucher_no::text, 4, '0'), 200), 'purchase_refund',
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
-- As in 20261228000001, with against and cash_branch_id.
create or replace function public.office_save_bank_entry(account_id uuid, entry_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(office_save_bank_entry.details, '{}');
  v_acc public.office_bank_accounts;
  v_to public.office_bank_accounts;
  v_old public.office_bank_entries;
  v_on date := nullif(d ->> 'entry_on', '')::date;
  v_kind text := nullif(d ->> 'kind', '');
  v_amount int := nullif(d ->> 'amount', '')::int;
  v_ref text := nullif(trim(coalesce(d ->> 'reference', '')), '');
  v_text text := nullif(trim(coalesce(d ->> 'description', '')), '');
  v_to_id uuid := nullif(d ->> 'to_account_id', '')::uuid;
  v_transfer uuid;
  v_against text;
  v_id uuid := office_save_bank_entry.entry_id;
begin
  select * into v_acc from public.office_bank_accounts a where a.id = office_save_bank_entry.account_id;
  if v_acc.id is null or not public.office_can(v_acc.organisation_id, 'office.bank') then
    raise exception 'This bank account isn''t there any more.';
  end if;
  if v_id is not null then
    select * into v_old from public.office_bank_entries x where x.id = v_id and x.organisation_id = v_acc.organisation_id;
    if v_old.id is null then
      raise exception 'This entry isn''t there any more.';
    end if;
  end if;
  if v_on is null or v_on > public.bhutan_today() or v_on < v_acc.opening_on then
    raise exception 'Choose a day from the opening balance (%) to today.', to_char(v_acc.opening_on, 'FMDD Mon YYYY');
  end if;
  if v_amount is null or v_amount < 1 or v_amount > 100000000 then
    raise exception 'Give the amount (Nu. 1 or more).';
  end if;
  -- A transfer is changed as the pair: its own kind stays.
  if v_old.transfer_id is not null then
    v_kind := v_old.kind;
  end if;
  if v_kind is null or v_kind not in ('deposit', 'withdrawal', 'charges', 'interest', 'transfer_out', 'money_in', 'money_out')
     and not (v_old.transfer_id is not null and v_kind = 'transfer_in') then
    raise exception 'Choose what it was.';
  end if;

  if v_old.transfer_id is not null then
    update public.office_bank_entries x set entry_on = v_on, amount = v_amount, reference = v_ref,
           description = case when x.id = v_id then coalesce(v_text, x.description) else x.description end
    where x.transfer_id = v_old.transfer_id;
    return v_id;
  end if;

  if v_kind = 'transfer_out' then
    select * into v_to from public.office_bank_accounts a
    where a.id = v_to_id and a.organisation_id = v_acc.organisation_id and a.is_active and a.id <> v_acc.id;
    if v_to.id is null then
      raise exception 'Choose the account it went to.';
    end if;
    if v_id is not null then
      delete from public.gym_expenses e where e.source = 'bank' and e.source_id = v_id;
      delete from public.office_bank_entries x where x.id = v_id;
    end if;
    v_transfer := gen_random_uuid();
    insert into public.office_bank_entries (organisation_id, account_id, entry_on, kind, amount, reference, description,
                                            transfer_id, created_by)
    values (v_acc.organisation_id, v_acc.id, v_on, 'transfer_out', v_amount, v_ref,
            coalesce(v_text, 'Transfer to ' || v_to.account_name || ' ' || right(v_to.account_number, 4)),
            v_transfer, (select auth.uid()))
    returning id into v_id;
    insert into public.office_bank_entries (organisation_id, account_id, entry_on, kind, amount, reference, description,
                                            transfer_id, created_by)
    values (v_acc.organisation_id, v_to.id, v_on, 'transfer_in', v_amount, v_ref,
            'Transfer from ' || v_acc.account_name || ' ' || right(v_acc.account_number, 4), v_transfer, (select auth.uid()));
    return v_id;
  end if;

  if v_id is null then
    insert into public.office_bank_entries (organisation_id, account_id, entry_on, kind, amount, reference, description, created_by)
    values (v_acc.organisation_id, v_acc.id, v_on, v_kind, v_amount, v_ref, v_text, (select auth.uid()))
    returning id into v_id;
  else
    update public.office_bank_entries x set entry_on = v_on, kind = v_kind, amount = v_amount, reference = v_ref, description = v_text
    where x.id = v_id;
  end if;
  -- What it was for, for the accounts; and which branch's cash it moved.
  v_against := case when v_kind in ('money_in', 'money_out') and nullif(d ->> 'expense_category', '') is null
                    then coalesce(nullif(d ->> 'against', ''), v_old.against) end;
  if v_against not in ('owner', 'loan', 'withheld', 'gst', 'asset_sale', 'other_income', 'purchase_refund') then
    raise exception 'Choose what it was for.';
  end if;
  update public.office_bank_entries x
     set against = v_against,
         cash_venue_id = case when v_kind in ('deposit', 'withdrawal') and nullif(d ->> 'cash_branch_id', '') is not null
                              then public.office_branch(v_acc.organisation_id, d ->> 'cash_branch_id')
                              when v_kind in ('deposit', 'withdrawal') then v_old.cash_venue_id end
   where x.id = v_id;
  perform public.office_entry_expense(v_id, d ->> 'expense_category');
  return v_id;
end;
$$;
create or replace function public.office_bank_book(account_id uuid, from_on date, to_on date)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_acc public.office_bank_accounts;
  v_from date;
  v_opening bigint;
begin
  select * into v_acc from public.office_bank_accounts a where a.id = office_bank_book.account_id;
  if v_acc.id is null or not public.office_can(v_acc.organisation_id, 'office.bank') then
    raise exception 'This bank account isn''t there any more.';
  end if;
  if from_on is null or to_on is null or to_on < from_on then
    raise exception 'Choose the days to show.';
  end if;
  v_from := greatest(from_on, v_acc.opening_on);
  select v_acc.opening_balance + coalesce(sum(l.money_in - l.money_out), 0) into v_opening
  from public.office_bank_lines(v_acc.id) l
  where l.on_day >= v_acc.opening_on and l.on_day < v_from;
  return jsonb_build_object(
    'opening', v_opening,
    'lines', coalesce((select jsonb_agg(to_jsonb(l) || jsonb_build_object('expense_category',
                                          case when l.source = 'entry'
                                               then (select e.category from public.gym_expenses e
                                                     where e.source = 'bank' and e.source_id = l.id limit 1) end,
                                          'against', (select b.against from public.office_bank_entries b where b.id = l.id),
                                          'cash_branch_id', (select b.cash_venue_id from public.office_bank_entries b where b.id = l.id))
                                        order by l.on_day, l.at, l.id)
                       from public.office_bank_lines(v_acc.id) l
                       where l.on_day >= v_from and l.on_day <= to_on), '[]'::jsonb));
end;
$$;
-- ---------------------------------------------------------------------
-- 4. What assets lose, for Expenses & profit and the accounts alike
-- ---------------------------------------------------------------------
create or replace function public.office_wear(venue uuid, since date)
returns table (asset_id uuid, name text, quantity int, rate numeric, month date, gone date, cost bigint, recovered bigint, before bigint, amount bigint)
language sql
stable
security definer
set search_path = ''
as $$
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
    where a.venue_id = venue and a.depreciation_rate is not null and a.bought_on is not null and a.unit_cost > 0
  ), charged as (
    select s.*, m.month::date as month,
           ((extract(year from m.month) - extract(year from s.first)) * 12
             + extract(month from m.month) - extract(month from s.first))::int as before
    from assets s
    cross join lateral generate_series(greatest(s.first, since)::timestamp, least(date_trunc('month', public.bhutan_today())::date, coalesce(s.gone, date_trunc('month', public.bhutan_today())::date))::timestamp,
                                       interval '1 month') as m(month)
  ), amounts as (
    select c.*,
           case when c.month = c.gone
             then greatest(c.cost - public.office_depreciated(c.cost, c.rate, c.before) - c.recovered, 0)
             else public.office_depreciated(c.cost, c.rate, c.before + 1) - public.office_depreciated(c.cost, c.rate, c.before)
           end as amount
    from charged c
  )
  select x.id, x.name, x.quantity, x.rate, x.month, x.gone, x.cost, x.recovered, public.office_depreciated(x.cost, x.rate, x.before), x.amount from amounts x;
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
  v_since date := date_trunc('month', gym_depreciation.since)::date;
begin
  if not public.has_venue_permission(v_venue, 'venue.income') then
    raise exception 'Your role here doesn''t include payments and income.';
  end if;
  return jsonb_build_object(
    'months', coalesce((
      select jsonb_agg(jsonb_build_object('month', x.month, 'asset', x.name, 'quantity', x.quantity, 'rate', x.rate,
                                          'amount', x.amount, 'gone', x.month is not distinct from x.gone)
                       order by x.month desc, x.amount desc, x.name)
      from public.office_wear(v_venue, v_since) x where x.amount > 0), '[]'::jsonb),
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
-- ---------------------------------------------------------------------
-- 5. The journal
-- ---------------------------------------------------------------------

-- The account money paid by [method] is in; Capital before that book starts.
create or replace function public.office_money_code(method text, account uuid, starts date, on_day date)
returns text
language sql
immutable
set search_path = ''
as $$
  select case when on_day < starts then '3000'
              when method = 'cash' then '1000'
              when method in ('bank', 'mbob') then coalesce('1010:' || account, '1015')
              else '1020' end;
$$;

-- An expense category's account.
create or replace function public.office_category_code(category text)
returns text
language sql
immutable
set search_path = ''
as $$
  select (5100 + 10 * array_position(array['rent', 'salaries', 'equipment', 'maintenance', 'utilities', 'supplies', 'marketing',
                                           'bank_charges', 'fees', 'other'], category))::text;
$$;

-- The organisation's accounts: code, name, and kind (asset, liability,
-- equity, income, expense).
create or replace function public.office_chart(org uuid)
returns table (code text, name text, kind text)
language sql
stable
security definer
set search_path = ''
as $$
  select x.code, x.name, x.kind from (values
    ('1000', 'Cash', 'asset'), ('1015', 'Bank transfers not in an account', 'asset'), ('1020', 'Paid in other ways', 'asset'),
    ('1030', 'Money moving between accounts', 'asset'), ('1100', 'Owed by customers', 'asset'), ('1200', 'Stock', 'asset'),
    ('1300', 'Refunds and asset sales to come in', 'asset'), ('1500', 'Equipment and assets', 'asset'),
    ('1590', 'Less: depreciation so far', 'asset'),
    ('2000', 'Owed to suppliers and others', 'liability'), ('2050', 'Goods received before their invoice (or on the way)', 'liability'),
    ('2100', 'GST to pay', 'liability'), ('2200', 'Withheld from pay, to pay over', 'liability'), ('2300', 'Loans', 'liability'),
    ('3000', 'Capital: what there was at the start', 'equity'), ('3100', 'Owner''s money in and out', 'equity'),
    ('3900', 'To be sorted', 'equity'),
    ('4000', 'Memberships', 'income'), ('4010', 'Counter sales', 'income'), ('4020', 'Other income', 'income'),
    ('5000', 'Cost of goods sold and used', 'expense'), ('5900', 'Depreciation', 'expense'), ('5960', 'Cash short or over', 'expense')
  ) x (code, name, kind)
  union all
  select '1010:' || a.id, a.account_name || ' · ' || right(a.account_number, 4), 'asset'
  from public.office_bank_accounts a where a.organisation_id = org
  union all
  select public.office_category_code(c), upper(left(public.gym_expense_label(c), 1)) || substr(public.gym_expense_label(c), 2), 'expense'
  from unnest(array['rent', 'salaries', 'equipment', 'maintenance', 'utilities', 'supplies', 'marketing', 'bank_charges', 'fees', 'other']) c;
$$;

create or replace function public.office_cash_label(kind text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case kind when 'owner_in' then 'Owner put cash in' when 'owner_out' then 'Owner took cash' when 'loan_in' then 'Loan received'
    when 'loan_out' then 'Loan paid back' when 'withheld_out' then 'Withheld pay paid over' when 'gst_out' then 'GST paid'
    when 'asset_sale_in' then 'Asset sold' when 'other_in' then 'Other income' when 'branch_out' then 'Cash to another branch'
    when 'over' then 'Counted: more than the book' else 'Counted: less than the book' end;
$$;

-- Every transaction of [org]: [amount] is debited to [debit] and credited to
-- [credit] (never below 1: a negative one is turned round).
create or replace function public.office_journal(org uuid)
returns table (source text, source_id uuid, venue_id uuid, on_day date, at timestamptz, details text, debit text, credit text, amount bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with branches as (
    select v.id, c.opening_on as cash_from, c.opening_cash
    from public.venues v left join public.office_cash_settings c on c.venue_id = v.id where v.organisation_id = org
  ), main as (
    select public.organisation_main_branch(org) as id
  ), paid as (
    select p.*, b.cash_from, a.opening_on as bank_from,
           (p.created_at at time zone 'Asia/Thimphu')::date as made_on, (p.credit_paid_at at time zone 'Asia/Thimphu')::date as settled_on,
           case p.module_key when 'gym_membership' then '4000' when 'sales_counter' then '4010' else '4020' end as income,
           concat_ws(' · ', case p.module_key when 'gym_membership' then 'Membership payment' when 'sales_counter' then 'Counter sale' else 'Payment' end,
                     coalesce(nullif(trim(p.payer_name), ''),
                              (select g.full_name from public.gym_subscriptions s join public.gym_members g on g.id = s.gym_member_id
                               where p.module_key = 'gym_membership' and s.id = p.reference_id)), 'receipt ' || p.receipt_no) as words
    from public.payments p join branches b on b.id = p.venue_id left join public.office_bank_accounts a on a.id = p.bank_account_id
    where p.status = 'completed'
  ), spent as (
    select e.*, b.cash_from, a.opening_on as bank_from, (e.credit_paid_at at time zone 'Asia/Thimphu')::date as settled_on,
           concat_ws(' · ', upper(left(public.gym_expense_label(e.category), 1)) || substr(public.gym_expense_label(e.category), 2),
                     nullif(trim(e.paid_to), ''), nullif(trim(e.note), '')) as words,
           case when e.source = 'stock' then '1200'
                when e.source = 'purchase' then '2050'
                when e.source = 'asset' and exists (select 1 from public.office_assets x where x.id = e.source_id and x.depreciation_rate is not null
                                                      and x.bought_on is not null) then '1500'
                else public.office_category_code(e.category) end as spent_as,
           (e.source = 'payroll' and exists (select 1 from public.office_payslips s
                                             where s.id = e.source_id and s.expense_id is distinct from e.id)) as withheld
    from public.gym_expenses e join branches b on b.id = e.venue_id left join public.office_bank_accounts a on a.id = e.bank_account_id
  ), assets as (
    select x.*, x.unit_cost::bigint * x.quantity as cost from public.office_assets x
    where x.organisation_id = org and x.depreciation_rate is not null and x.bought_on is not null and x.unit_cost > 0
  ), wear as (
    select w.*, b.id as venue_id, least((w.month + interval '1 month')::date - 1, public.bhutan_today()) as on_day
    from branches b cross join lateral public.office_wear(b.id, '1900-01-01') w
  ), entries as (
    select x.*, coalesce(x.cash_venue_id, m.id) as cash_branch, a.opening_on as bank_from,
           public.office_money_code('bank', x.account_id, a.opening_on, x.entry_on) as bank,
           coalesce(nullif(trim(x.description), ''), public.office_entry_label(x.kind)) as words,
           case x.against when 'owner' then '3100' when 'loan' then '2300' when 'withheld' then '2200' when 'gst' then '2100'
                          when 'asset_sale' then '1300' when 'purchase_refund' then '1300' when 'other_income' then '4020' else '3900' end as sorted
    from public.office_bank_entries x join public.office_bank_accounts a on a.id = x.account_id cross join main m
    where x.organisation_id = org
  ), posted (source, source_id, venue_id, on_day, at, details, debit, credit, amount) as (
    -- What there was at the start.
    select 'opening', a.id, m.id, a.opening_on, a.created_at, 'Opening balance', '1010:' || a.id, '3000', a.opening_balance
    from public.office_bank_accounts a cross join main m where a.organisation_id = org
    union all
    select 'opening', b.id, b.id, b.cash_from, '-infinity', 'Cash at the start', '1000', '3000', b.opening_cash from branches b where b.cash_from is not null
    -- Money in: income the day it was sold; on credit, owed until paid.
    union all
    select 'payment', p.id, p.venue_id, p.made_on, p.created_at, p.words,
           case when p.method = 'credit' then '1100'
                else public.office_money_code(p.method, p.bank_account_id, case when p.method = 'cash' then p.cash_from else p.bank_from end, p.made_on) end,
           p.income, p.amount::bigint
    from paid p
    union all
    select 'payment', p.id, p.venue_id, p.settled_on, p.credit_paid_at, p.words || ' · credit paid',
           public.office_money_code(p.credit_paid_method, p.bank_account_id,
                                    case when p.credit_paid_method = 'cash' then p.cash_from else p.bank_from end, p.settled_on), '1100', p.amount
    from paid p where p.method = 'credit' and p.settled_on is not null
    union all
    select 'gst', x.id, x.venue_id, (x.created_at at time zone 'Asia/Thimphu')::date, x.created_at, 'GST on receipt ' || x.receipt_no, '4010', '2100', x.gst
    from public.sales x join branches b on b.id = x.venue_id where x.status = 'completed'
    -- Money out, the same way.
    union all
    select 'expense', e.id, e.venue_id, e.spent_on, e.created_at, e.words, e.spent_as,
           case when e.method = 'credit' then '2000' when e.withheld then '2200'
                else public.office_money_code(e.method, e.bank_account_id, case when e.method = 'cash' then e.cash_from else e.bank_from end, e.spent_on) end,
           e.amount
    from spent e
    union all
    select 'expense', e.id, e.venue_id, e.settled_on, e.credit_paid_at, e.words || ' · credit paid', '2000',
           public.office_money_code(e.credit_paid_method, e.bank_account_id,
                                    case when e.credit_paid_method = 'cash' then e.cash_from else e.bank_from end, e.settled_on), e.amount
    from spent e where e.method = 'credit' and e.settled_on is not null
    -- A purchase: what of its invoice is no stock and no asset with a rate; a
    -- discount bigger than that comes off the cost of goods.
    union all
    select 'purchase', o.id, o.venue_id, o.invoiced_on, o.created_at, 'PO-' || lpad(o.order_no::text, 4, '0') || ', invoice ' || o.invoice_no,
           case when n.rest >= 0 then public.office_category_code(o.category) else '5000' end, '2050', n.rest
    from public.office_purchase_orders o
    cross join lateral (select coalesce((select sum(e.amount - e.returned) from public.gym_expenses e where e.source = 'purchase' and e.source_id = o.id), 0)::bigint
                               - public.office_purchase_spread(o.id) as rest) n
    where o.organisation_id = org and o.invoiced_on is not null
    union all
    select 'purchase', o.id, o.venue_id, r.credited_on, r.created_at, 'Refund from the supplier · PO-' || lpad(o.order_no::text, 4, '0'),
           case when r.refund_method = 'bank' then '1300'
                else public.office_money_code(r.refund_method, null, case when r.refund_method = 'cash' then b.cash_from end, r.credited_on) end,
           '2050', r.refunded
    from public.office_purchase_vouchers r join public.office_purchase_orders o on o.id = r.order_id join branches b on b.id = o.venue_id
    where r.credited_on is not null and r.refunded > 0
    -- Stock. (Bought without an order: its expense.)
    union all
    select 'stock', m.id, m.venue_id, m.on_day, m.created_at, i.name || coalesce(' · ' || m.note, ''), '1200',
           case when m.kind = 'opening' then '3000' when m.kind in ('purchase', 'returned') then '2050' else '5000' end, m.value
    from public.office_stock_moves m join public.office_stock_items i on i.id = m.item_id
    where i.organisation_id = org and m.kind not in ('bought', 'bought_undone')
    -- Assets with a rate: from a purchase, or what one cost less its expense.
    union all
    select 'asset', x.id, x.venue_id, x.bought_on, x.created_at, x.name, '1500', case when x.purchase_line_id is null then '3000' else '2050' end,
           x.cost - case when x.purchase_line_id is null
                         then (select coalesce(sum(e.amount), 0) from public.gym_expenses e where e.source = 'asset' and e.source_id = x.id) else 0 end
    from assets x
    union all
    select 'depreciation', w.asset_id, w.venue_id, w.on_day, null, 'Depreciation · ' || w.name, '5900', '1590', w.amount from wear w
    -- One gone (lost, sold, written off) leaves with all it had lost.
    union all
    select 'asset', w.asset_id, w.venue_id, w.on_day, null, 'Gone · ' || w.name, '1590', '1500', w.cost from wear w where w.month = w.gone
    union all
    select 'asset', w.asset_id, w.venue_id, w.on_day, null, 'Got for ' || w.name, '1300', '1590', w.recovered from wear w where w.month = w.gone
    union all
    select 'asset', w.asset_id, w.venue_id, w.on_day, null, 'Got more than it was worth · ' || w.name, '1590', '4020',
           greatest(w.before + w.recovered - w.cost, 0) from wear w where w.month = w.gone
    -- The bank book's own entries (one with an expense is that expense).
    union all
    select 'bank', x.id, case when x.kind in ('deposit', 'withdrawal') then x.cash_branch else m.id end, x.entry_on, x.created_at, x.words, x.bank,
           case x.kind when 'interest' then '4020' when 'transfer_in' then '1030' when 'transfer_out' then '1030'
                       when 'deposit' then public.office_money_code('cash', null, b.cash_from, x.entry_on)
                       when 'withdrawal' then public.office_money_code('cash', null, b.cash_from, x.entry_on) else x.sorted end,
           case when x.kind in ('deposit', 'interest', 'transfer_in', 'money_in') then x.amount::bigint else -x.amount::bigint end
    from entries x cross join main m left join branches b on b.id = x.cash_branch
    where not exists (select 1 from public.gym_expenses e where e.source = 'bank' and e.source_id = x.id)
    -- The cash book's own entries.
    union all
    select 'cash', c.id, c.venue_id, c.on_day, c.created_at,
           concat_ws(' · ', public.office_cash_label(c.kind), (select v.name from public.venues v where v.id = c.to_venue_id), c.note),
           public.office_money_code('cash', null, b.cash_from, c.on_day),
           case c.kind when 'owner_in' then '3100' when 'owner_out' then '3100' when 'loan_in' then '2300' when 'loan_out' then '2300'
                       when 'withheld_out' then '2200' when 'gst_out' then '2100' when 'asset_sale_in' then '1300' when 'other_in' then '4020'
                       when 'branch_out' then '1030' else '5960' end,
           case when c.kind in ('owner_in', 'loan_in', 'asset_sale_in', 'other_in', 'over') then c.amount::bigint else -c.amount::bigint end
    from public.office_cash_entries c join branches b on b.id = c.venue_id
    union all
    select 'cash', c.id, c.to_venue_id, c.on_day, c.created_at,
           concat_ws(' · ', 'Cash from another branch', (select v.name from public.venues v where v.id = c.venue_id), c.note),
           public.office_money_code('cash', null, b.cash_from, c.on_day), '1030', c.amount
    from public.office_cash_entries c join branches b on b.id = c.to_venue_id
    -- A drawer that didn't hold what it should when it was closed.
    union all
    select 'drawer', s.id, s.venue_id, d.on_day, s.closed_at,
           concat_ws(' · ', case when s.counted_cash < s.expected_cash then 'Drawer short' else 'Drawer over' end,
                     (select nullif(trim(p.full_name), '') from public.profiles p where p.id = s.opened_by)),
           public.office_money_code('cash', null, b.cash_from, d.on_day), '5960', (s.counted_cash - s.expected_cash)::bigint
    from public.sales_shifts s join branches b on b.id = s.venue_id
    cross join lateral (select (s.closed_at at time zone 'Asia/Thimphu')::date as on_day) d
    where s.closed_at is not null
    -- The accountant's own.
    union all
    select 'journal', j.id, m.id, j.on_day, j.created_at, 'Entry ' || j.entry_no || ' · ' || j.note, j.debit, j.credit, j.amount
    from public.office_journal_entries j cross join main m where j.organisation_id = org
  )
  select p.source, p.source_id, p.venue_id, p.on_day, coalesce(p.at, p.on_day::timestamptz), p.details,
         case when p.amount > 0 then p.debit else p.credit end, case when p.amount > 0 then p.credit else p.debit end, abs(p.amount)
  from posted p where p.amount <> 0 and p.debit <> p.credit;
$$;

-- ---------------------------------------------------------------------
-- 6. The cash book
-- ---------------------------------------------------------------------

-- One branch's cash ([branch_id] null: every branch's), from day to day: the
-- balance before, every line, and each branch's start and cash now.
create or replace function public.office_cash_book(venue_id uuid, branch_id uuid, from_on date, to_on date)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_org uuid := public.office_check(office_cash_book.venue_id, 'office.bank');
  v_from date := office_cash_book.from_on;
  v_to date := office_cash_book.to_on;
  v_branch uuid := office_cash_book.branch_id;
begin
  if v_from is null or v_to is null or v_to < v_from then
    raise exception 'Choose the days to show.';
  end if;
  return (
    with lines as materialized (
      select j.source, j.source_id, j.venue_id, j.on_day, j.at, j.details,
             case when j.debit = '1000' then j.amount else 0 end as money_in, case when j.credit = '1000' then j.amount else 0 end as money_out
      from public.office_journal(v_org) j where '1000' in (j.debit, j.credit)
    )
    select jsonb_build_object(
      'opening', (select coalesce(sum(l.money_in - l.money_out), 0) from lines l where l.on_day < v_from and (v_branch is null or l.venue_id = v_branch)),
      'lines', coalesce((
        select jsonb_agg(jsonb_build_object('source', l.source, 'id', l.source_id, 'venue_id', l.venue_id, 'on_day', l.on_day, 'details', l.details,
                                            'money_in', l.money_in, 'money_out', l.money_out,
                                            'drawer_id', e.drawer_id, 'drawer_open', s.id is not null and s.closed_at is null,
                                            'entry', case when c.id is not null then to_jsonb(c) end)
                         order by l.on_day, l.source <> 'opening', l.at, l.source_id)
        from lines l
        left join public.gym_expenses e on l.source = 'expense' and e.id = l.source_id
        left join public.sales_shifts s on s.id = e.drawer_id
        left join public.office_cash_entries c on l.source = 'cash' and c.id = l.source_id
        where l.on_day between v_from and v_to and (v_branch is null or l.venue_id = v_branch)), '[]'::jsonb),
      'branches', (
        select jsonb_agg(jsonb_build_object('id', v.id, 'name', v.name, 'opening_on', c.opening_on, 'opening_cash', c.opening_cash,
                                            'balance', (select coalesce(sum(l.money_in - l.money_out), 0) from lines l where l.venue_id = v.id),
                                            'in_drawers', (select coalesce(sum(public.sales_expected_cash(s.id)), 0) from public.sales_shifts s
                                                           where s.venue_id = v.id and s.closed_at is null))
                         order by v.created_at, v.id)
        from public.venues v left join public.office_cash_settings c on c.venue_id = v.id where v.organisation_id = v_org)));
end;
$$;

-- The day a branch's cash book starts, and the cash there was that morning.
create or replace function public.office_save_cash_opening(venue_id uuid, branch_id uuid, opening_on date, opening_cash bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_org uuid := public.office_check(office_save_cash_opening.venue_id, 'office.bank');
  v_branch uuid := public.office_branch(v_org, office_save_cash_opening.branch_id::text);
begin
  if office_save_cash_opening.opening_on is null or office_save_cash_opening.opening_on > public.bhutan_today() then
    raise exception 'Choose the day it starts, today or before.';
  end if;
  if office_save_cash_opening.opening_cash is null or office_save_cash_opening.opening_cash not between 0 and 100000000 then
    raise exception 'Enter the cash there was that morning (0 or more).';
  end if;
  insert into public.office_cash_settings (venue_id, opening_on, opening_cash, updated_by)
  values (v_branch, office_save_cash_opening.opening_on, office_save_cash_opening.opening_cash, (select auth.uid()))
  on conflict (venue_id) do update set opening_on = excluded.opening_on, opening_cash = excluded.opening_cash,
    updated_by = excluded.updated_by, updated_at = now();
end;
$$;

-- An entry in the cash book: branch_id, on_day, kind, amount, to_branch_id,
-- note; or kind 'count' with amount, the cash there is now: what differs from
-- the book is entered (null when nothing does). Its id.
create or replace function public.office_save_cash_entry(venue_id uuid, entry_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(office_save_cash_entry.details, '{}');
  v_org uuid := public.office_check(office_save_cash_entry.venue_id, 'office.bank');
  v_branch uuid := public.office_branch(v_org, d ->> 'branch_id');
  v_on date := public.office_purchase_day(d ->> 'on_day', 'it happened');
  v_kind text := d ->> 'kind';
  v_count boolean := v_kind = 'count';
  v_amount bigint := public.office_purchase_number(d ->> 'amount', case when v_count then 0 else 1 end, 99999999, 'The amount');
  v_note text := nullif(left(trim(coalesce(d ->> 'note', '')), 200), '');
  v_to uuid := case when v_kind = 'branch_out' then public.office_branch(v_org, d ->> 'to_branch_id') end;
  v_id uuid := office_save_cash_entry.entry_id;
begin
  if v_count then
    -- Two counting at once: one after the other.
    perform 1 from public.venues v where v.id = v_branch for update;
    v_on := public.bhutan_today();
    select v_amount - coalesce(sum(case when j.debit = '1000' then j.amount else -j.amount end), 0) into v_amount
    from public.office_journal(v_org) j where '1000' in (j.debit, j.credit) and j.venue_id = v_branch;
    if v_amount = 0 then
      return null;
    end if;
    v_kind := case when v_amount > 0 then 'over' else 'short' end;
    v_amount := abs(v_amount);
    v_id := null;
  elsif v_kind is null or v_kind not in ('owner_in', 'owner_out', 'loan_in', 'loan_out', 'withheld_out', 'gst_out', 'asset_sale_in', 'other_in', 'branch_out') then
    raise exception 'Choose what it was.';
  end if;
  if v_to = v_branch then
    raise exception 'Choose the other branch it went to.';
  end if;
  if v_on < (select min(c.opening_on) from public.office_cash_settings c where c.venue_id in (v_branch, v_to)) then
    raise exception 'That is before the cash book starts.';
  end if;
  if v_id is null then
    insert into public.office_cash_entries (organisation_id, venue_id, on_day, kind, amount, to_venue_id, note, created_by)
    values (v_org, v_branch, v_on, v_kind, v_amount, v_to, v_note, (select auth.uid())) returning id into v_id;
  else
    update public.office_cash_entries c set venue_id = v_branch, on_day = v_on, kind = v_kind, amount = v_amount, to_venue_id = v_to, note = v_note
    where c.id = v_id and c.organisation_id = v_org;
    if not found then
      raise exception 'This entry isn''t there any more.';
    end if;
  end if;
  return v_id;
end;
$$;

create or replace function public.office_delete_cash_entry(entry_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.office_can((select c.organisation_id from public.office_cash_entries c where c.id = office_delete_cash_entry.entry_id), 'office.bank') then
    raise exception 'This entry isn''t there any more.';
  end if;
  delete from public.office_cash_entries c where c.id = office_delete_cash_entry.entry_id;
end;
$$;

-- ---------------------------------------------------------------------
-- 7. The accounts
-- ---------------------------------------------------------------------

-- Every account: what was in it before [from_on] (debit less credit), and what
-- was debited and credited from then to [to_on].
create or replace function public.office_accounts(venue_id uuid, from_on date, to_on date)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_org uuid := public.office_check(office_accounts.venue_id, 'office.accounts');
begin
  if from_on is null or to_on is null or to_on < from_on then
    raise exception 'Choose the days to show.';
  end if;
  return (
    with j as materialized (select * from public.office_journal(v_org) x where x.on_day <= office_accounts.to_on),
    sides as (
      select j.debit as code, j.on_day, j.amount as dr, 0::bigint as cr from j
      union all
      select j.credit, j.on_day, 0, j.amount from j
    ), sums as (
      select s.code, coalesce(sum(s.dr - s.cr) filter (where s.on_day < office_accounts.from_on), 0) as opening,
             coalesce(sum(s.dr) filter (where s.on_day >= office_accounts.from_on), 0) as debit,
             coalesce(sum(s.cr) filter (where s.on_day >= office_accounts.from_on), 0) as credit
      from sides s group by s.code
    )
    select coalesce(jsonb_agg(jsonb_build_object('code', c.code, 'name', c.name, 'kind', c.kind, 'opening', coalesce(s.opening, 0),
                                                 'debit', coalesce(s.debit, 0), 'credit', coalesce(s.credit, 0)) order by c.code), '[]'::jsonb)
    from public.office_chart(v_org) c left join sums s on s.code = c.code);
end;
$$;

-- The journal from day to day; with [code], only that account's (its ledger).
create or replace function public.office_ledger(venue_id uuid, code text, from_on date, to_on date)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_org uuid := public.office_check(office_ledger.venue_id, 'office.accounts');
begin
  if from_on is null or to_on is null or to_on < from_on then
    raise exception 'Choose the days to show.';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('source', j.source, 'id', j.source_id, 'branch', v.name, 'on_day', j.on_day, 'details', j.details,
                                        'debit', j.debit, 'credit', j.credit, 'amount', j.amount) order by j.on_day, j.at, j.source_id, j.debit)
    from public.office_journal(v_org) j left join public.venues v on v.id = j.venue_id
    where j.on_day between office_ledger.from_on and office_ledger.to_on
      and (office_ledger.code is null or office_ledger.code in (j.debit, j.credit))), '[]'::jsonb);
end;
$$;

-- An entry of the accountant's own: on_day, debit, credit, amount, note. Not
-- in cash, a bank or stock: those have their own books. Its id.
create or replace function public.office_save_journal_entry(venue_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(office_save_journal_entry.details, '{}');
  v_org uuid := public.office_check(office_save_journal_entry.venue_id, 'office.accounts');
  v_on date := public.office_purchase_day(d ->> 'on_day', 'it counts on');
  v_amount int := public.office_purchase_number(d ->> 'amount', 1, 99999999, 'The amount');
  v_note text := trim(coalesce(d ->> 'note', ''));
  v_code text;
  v_id uuid;
begin
  foreach v_code in array array[coalesce(d ->> 'debit', ''), coalesce(d ->> 'credit', '')] loop
    if not exists (select 1 from public.office_chart(v_org) c where c.code = v_code) then
      raise exception 'Choose the account to debit and the one to credit.';
    end if;
    if v_code in ('1000', '1200') or v_code like '1010:%' then
      raise exception 'Cash, bank and stock are changed in the Cash book, Bank book and Stock.';
    end if;
  end loop;
  if d ->> 'debit' = d ->> 'credit' then
    raise exception 'Choose two different accounts.';
  end if;
  if char_length(v_note) not between 3 and 300 then
    raise exception 'Say what it is for (3 to 300 characters).';
  end if;
  perform 1 from public.organisations o where o.id = v_org for update;
  insert into public.office_journal_entries (organisation_id, entry_no, on_day, debit, credit, amount, note, created_by)
  values (v_org, (select coalesce(max(j.entry_no), 0) + 1 from public.office_journal_entries j where j.organisation_id = v_org),
          v_on, d ->> 'debit', d ->> 'credit', v_amount, v_note, (select auth.uid()))
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.office_delete_journal_entry(entry_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.office_can((select j.organisation_id from public.office_journal_entries j where j.id = office_delete_journal_entry.entry_id), 'office.accounts') then
    raise exception 'This entry isn''t there any more.';
  end if;
  delete from public.office_journal_entries j where j.id = office_delete_journal_entry.entry_id;
end;
$$;

-- ---------------------------------------------------------------------
-- 8. Who may call what
-- ---------------------------------------------------------------------
revoke all on function public.sales_drawer_paid(uuid), public.office_link_drawer(uuid, uuid), public.office_take_from_drawer(text, uuid, text),
  public.office_wear(uuid, date), public.office_money_code(text, uuid, date, date), public.office_category_code(text), public.office_chart(uuid),
  public.office_journal(uuid), public.office_cash_label(text) from public, anon, authenticated;
revoke all on function public.cash_paid_out(public.sales_shifts), public.office_open_drawers(uuid), public.office_pay_from_drawer(uuid, uuid),
  public.office_pay_expense(uuid, text, text, uuid), public.office_cash_book(uuid, uuid, date, date),
  public.office_save_cash_opening(uuid, uuid, date, bigint), public.office_save_cash_entry(uuid, uuid, jsonb), public.office_delete_cash_entry(uuid),
  public.office_accounts(uuid, date, date), public.office_ledger(uuid, text, date, date), public.office_save_journal_entry(uuid, jsonb),
  public.office_delete_journal_entry(uuid) from public, anon;
grant execute on function public.cash_paid_out(public.sales_shifts), public.office_open_drawers(uuid), public.office_pay_from_drawer(uuid, uuid),
  public.office_pay_expense(uuid, text, text, uuid), public.office_cash_book(uuid, uuid, date, date),
  public.office_save_cash_opening(uuid, uuid, date, bigint), public.office_save_cash_entry(uuid, uuid, jsonb), public.office_delete_cash_entry(uuid),
  public.office_accounts(uuid, date, date), public.office_ledger(uuid, text, date, date), public.office_save_journal_entry(uuid, jsonb),
  public.office_delete_journal_entry(uuid) to authenticated;
