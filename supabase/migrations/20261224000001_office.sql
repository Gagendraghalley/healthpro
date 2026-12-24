-- =====================================================================
-- Office: an organisation's back office, beside the module that runs it
-- (every type: a gym, a pool, a wellness centre...). Three parts:
--
-- 1. Bank book. The organisation's bank accounts (Bank of Bhutan, BNB,
--    T Bank, Druk PNB, BDBL, DK Bank...) each with an opening balance. Money
--    files itself: every mBoB or bank payment (membership, counter sale, a
--    credit paid later) and every expense paid by mBoB or bank goes into the
--    account marked to receive that kind (mBoB: the BoB account), when the
--    organisation has one; the owner can move any line to another account.
--    The owner adds what the bank alone knows: cash deposited, withdrawals,
--    charges, interest, transfers between accounts. Each account's book has a
--    running balance (office_bank_book).
-- 2. Assets. The organisation's equipment, machines, furniture... at each
--    branch, with what happens to them: maintenance, repairs (their cost can
--    go into Expenses), damage, loss, write-off. Part of a set (2 of 20
--    dumbbells lost) splits off into its own line.
-- 3. Staff and payroll. Every employee (an app account or not), their pay
--    (basic, allowances, deductions, provident fund %), a daily attendance
--    register, and each month's payslips worked out from it: absent days and
--    half days unpaid, days before joining or after leaving unpaid. Paying a
--    payslip records the salary in Expenses (and so in the bank book).
--
--   office.bank        bank accounts and each bank's book
--   office.assets      the asset register: maintenance, damage and loss
--   office.attendance  the staff list and the daily attendance register
--   office.payroll     salaries, payslips and paying them
--
-- Defaults: the Owner (always everything); an organisation can give them
-- to its managers under Roles & permissions. Safe to re-run.
-- =====================================================================

insert into public.app_modules (key, name, is_enabled, sort_order)
values ('office', 'Office', true, 40)
on conflict (key) do nothing;

-- The Owner role lists them (owners pass every check anyway); given only
-- when new, so one taken away stays away when this runs again.
do $$
declare
  v_new_permissions text[];
begin
  with saved as (
    insert into public.permissions (key, scope, module_key, name, description, sort_order) values
      ('office.bank',       'venue', 'office', 'Bank book',
       'The organisation''s bank accounts and each bank''s book: deposits, withdrawals and balances', 400),
      ('office.assets',     'venue', 'office', 'Assets',
       'The asset register: equipment, maintenance, damage and loss', 410),
      ('office.attendance', 'venue', 'office', 'Staff attendance',
       'The staff list and the daily attendance register', 420),
      ('office.payroll',    'venue', 'office', 'Payroll',
       'Staff salaries, payslips and paying them', 430)
    on conflict (key) do update
      set scope = excluded.scope, module_key = excluded.module_key, name = excluded.name,
          description = excluded.description, sort_order = excluded.sort_order
    returning key, (xmax = 0) as inserted
  )
  select coalesce(array_agg(key) filter (where inserted), '{}') into v_new_permissions from saved;

  insert into public.role_permissions (role_id, permission_key)
  select r.id, k.key
  from unnest(v_new_permissions) k (key)
  join public.roles r on r.key = 'owner' and r.organisation_id is null
  on conflict do nothing;
end;
$$;

-- ---------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------

-- The caller has [perm] at a branch of organisation [org].
create or replace function public.office_can(org uuid, perm text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.venues v where v.organisation_id = org and public.has_venue_permission(v.id, perm));
$$;

-- [venue]'s organisation, once the caller is known to have [perm] there (or
-- at another of its branches); refused otherwise.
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
      else 'Only the owner, or someone given payroll, can do this.'
    end;
  end if;
  return v_org;
end;
$$;

-- [branch] (a venue id from the app) when it is one of [org]'s branches.
create or replace function public.office_branch(org uuid, branch text)
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  select v.id into v_id from public.venues v where v.id::text = branch and v.organisation_id = org;
  if v_id is null then
    raise exception 'Choose one of the organisation''s branches.';
  end if;
  return v_id;
end;
$$;

-- ---------------------------------------------------------------------
-- 1. Bank book: tables
-- ---------------------------------------------------------------------

create table if not exists public.office_bank_accounts (
  id                 uuid primary key default gen_random_uuid(),
  organisation_id    uuid not null references public.organisations (id) on delete cascade,
  -- Bank of Bhutan, Bhutan National Bank, T Bank, Druk PNB, BDBL, DK Bank, or another.
  bank               text not null check (bank in ('bob', 'bnb', 'tbank', 'dpnb', 'bdbl', 'dkbank', 'other')),
  bank_name          text check (char_length(bank_name) <= 60), -- another bank's name
  account_name       text not null check (char_length(account_name) between 2 and 100),
  account_number     text not null check (account_number ~ '^[0-9A-Za-z-]{4,30}$'),
  branch             text check (char_length(branch) <= 60), -- the bank's branch
  opening_balance    bigint not null default 0 check (opening_balance between -1000000000 and 10000000000),
  opening_on         date not null, -- the balance at the start of this day
  receives_mbob      boolean not null default false,
  receives_transfers boolean not null default false,
  is_active          boolean not null default true,
  note               text check (char_length(note) <= 300),
  created_by         uuid constraint office_bank_accounts_created_by_fkey references public.profiles (id) on delete set null,
  created_at         timestamptz not null default now(),
  updated_by         uuid constraint office_bank_accounts_updated_by_fkey references public.profiles (id) on delete set null,
  updated_at         timestamptz not null default now(),
  constraint office_bank_accounts_other_named check (bank <> 'other' or char_length(trim(coalesce(bank_name, ''))) >= 2)
);
create unique index if not exists office_bank_accounts_number on public.office_bank_accounts (organisation_id, account_number);
-- One account takes the mBoB payments, one the bank transfers.
create unique index if not exists office_bank_accounts_mbob on public.office_bank_accounts (organisation_id)
  where receives_mbob and is_active;
create unique index if not exists office_bank_accounts_transfers on public.office_bank_accounts (organisation_id)
  where receives_transfers and is_active;

drop trigger if exists office_bank_accounts_updated_at on public.office_bank_accounts;
create trigger office_bank_accounts_updated_at before update on public.office_bank_accounts
  for each row execute function public.set_updated_at();

-- What the bank alone knows: cash deposited, withdrawals, charges, interest,
-- transfers between the organisation's accounts (two lines, one transfer_id).
create table if not exists public.office_bank_entries (
  id              uuid primary key default gen_random_uuid(),
  organisation_id uuid not null references public.organisations (id) on delete cascade,
  account_id      uuid not null references public.office_bank_accounts (id) on delete cascade,
  entry_on        date not null,
  kind            text not null check (kind in ('deposit', 'withdrawal', 'charges', 'interest', 'transfer_in', 'transfer_out',
                                                'money_in', 'money_out')),
  amount          int not null check (amount between 1 and 100000000), -- Ngultrum
  reference       text check (char_length(reference) <= 60), -- cheque or journal number
  description     text check (char_length(description) <= 200),
  transfer_id     uuid,
  created_by      uuid constraint office_bank_entries_created_by_fkey references public.profiles (id) on delete set null,
  created_at      timestamptz not null default now()
);
create index if not exists office_bank_entries_account on public.office_bank_entries (account_id, entry_on);
create index if not exists office_bank_entries_transfer on public.office_bank_entries (transfer_id) where transfer_id is not null;

-- Which account a payment or an expense went through (mBoB or bank).
alter table public.payments add column if not exists bank_account_id uuid
  constraint payments_bank_account_id_fkey references public.office_bank_accounts (id) on delete set null;
create index if not exists payments_bank_account on public.payments (bank_account_id) where bank_account_id is not null;
alter table public.gym_expenses add column if not exists bank_account_id uuid
  constraint gym_expenses_bank_account_id_fkey references public.office_bank_accounts (id) on delete set null;
create index if not exists gym_expenses_bank_account on public.gym_expenses (bank_account_id) where bank_account_id is not null;

-- ---------------------------------------------------------------------
-- 1. Bank book: money files itself
-- ---------------------------------------------------------------------

-- The account [how] money ('mbob' or 'bank') of organisation [org] goes
-- into: the active one marked for it; else, for mBoB, its only active Bank of
-- Bhutan account; for a transfer, its only active account. Null when it
-- can't tell (the owner files it).
create or replace function public.office_route_account(org uuid, how text)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select a.id from public.office_bank_accounts a
     where a.organisation_id = org and a.is_active
       and case how when 'mbob' then a.receives_mbob when 'bank' then a.receives_transfers else false end
     limit 1),
    (select (array_agg(a.id))[1] from public.office_bank_accounts a
     where how in ('mbob', 'bank') and a.organisation_id = org and a.is_active and (how = 'bank' or a.bank = 'bob')
     having count(*) = 1));
$$;

-- Before a payment or an expense is saved: money in or out by mBoB or bank
-- (a credit, once paid that way) takes its account: one already chosen (of
-- the organisation), else the routed one. Cash and the rest take none.
create or replace function public.office_tag_bank_account()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_new jsonb := to_jsonb(new);
  v_how text := case when v_new ->> 'method' = 'credit' then v_new ->> 'credit_paid_method' else v_new ->> 'method' end;
  v_old jsonb;
  v_keep boolean := true;
  v_org uuid;
begin
  if v_how is null or v_how not in ('mbob', 'bank') then
    new.bank_account_id := null;
    return new;
  end if;
  select v.organisation_id into v_org from public.venues v where v.id = new.venue_id;
  if tg_op = 'UPDATE' then
    -- Paid another way now: routed afresh, unless an account was chosen with it.
    v_old := to_jsonb(old);
    v_keep := (case when v_old ->> 'method' = 'credit' then v_old ->> 'credit_paid_method' else v_old ->> 'method' end)
                is not distinct from v_how
              or (v_new ->> 'bank_account_id') is distinct from (v_old ->> 'bank_account_id');
  end if;
  if new.bank_account_id is not null and v_keep
     and exists (select 1 from public.office_bank_accounts a where a.id = new.bank_account_id and a.organisation_id = v_org) then
    return new;
  end if;
  new.bank_account_id := public.office_route_account(v_org, v_how);
  return new;
end;
$$;
revoke execute on function public.office_tag_bank_account() from public, anon, authenticated;

drop trigger if exists payments_bank_account on public.payments;
create trigger payments_bank_account before insert or update on public.payments
  for each row execute function public.office_tag_bank_account();
drop trigger if exists gym_expenses_bank_account on public.gym_expenses;
create trigger gym_expenses_bank_account before insert or update on public.gym_expenses
  for each row execute function public.office_tag_bank_account();

-- Files [org]'s mBoB and bank money that is in no account yet into the
-- account it now routes to (after an account is added or marked).
create or replace function public.office_file_unfiled(org uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_how text;
  v_account uuid;
begin
  foreach v_how in array array['mbob', 'bank'] loop
    v_account := public.office_route_account(org, v_how);
    continue when v_account is null;
    update public.payments p set bank_account_id = v_account
    where p.bank_account_id is null
      and p.venue_id in (select v.id from public.venues v where v.organisation_id = org)
      and (case when p.method = 'credit' then p.credit_paid_method else p.method end) = v_how;
    update public.gym_expenses e set bank_account_id = v_account
    where e.bank_account_id is null and e.method = v_how
      and e.venue_id in (select v.id from public.venues v where v.organisation_id = org);
  end loop;
end;
$$;
revoke execute on function public.office_file_unfiled(uuid) from public, anon, authenticated;

-- 'Cash deposited', 'Bank charges'...: an entry's kind in words.
create or replace function public.office_entry_label(kind text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case kind
    when 'deposit' then 'Cash deposited'
    when 'withdrawal' then 'Cash withdrawn'
    when 'charges' then 'Bank charges'
    when 'interest' then 'Interest'
    when 'transfer_in' then 'Transfer in'
    when 'transfer_out' then 'Transfer out'
    when 'money_in' then 'Money in'
    else 'Money out'
  end;
$$;

-- Every line of [account]'s book, on any day: payments in (by the Bhutan day
-- the money came: a credit's when it was paid), expenses out, and the
-- owner's own entries. Refunded payments and unpaid credit are left out.
create or replace function public.office_bank_lines(account uuid)
returns table (id uuid, source text, kind text, on_day date, at timestamptz, details text, ref text, receipt_no int,
               branch text, money_in bigint, money_out bigint, transfer_id uuid)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, 'payment',
         case p.module_key when 'sales_counter' then 'sale' when 'gym_membership' then 'membership' else 'payment' end,
         ((case when p.method = 'credit' then p.credit_paid_at else p.created_at end) at time zone 'Asia/Thimphu')::date,
         case when p.method = 'credit' then p.credit_paid_at else p.created_at end,
         concat_ws(' · ',
                   case p.module_key when 'sales_counter' then 'Counter sale' when 'gym_membership' then 'Membership payment'
                                     else 'Payment' end,
                   coalesce(nullif(trim(p.payer_name), ''),
                            (select g.full_name from public.gym_subscriptions s join public.gym_members g on g.id = s.gym_member_id
                             where p.module_key = 'gym_membership' and s.id = p.reference_id),
                            (select nullif(trim(x.customer_name), '') from public.sales x where x.payment_id = p.id),
                            pr.full_name),
                   case when p.method = 'credit' then 'credit paid' end),
         case when p.method = 'credit' then p.credit_paid_reference else p.reference end,
         p.receipt_no, v.name, p.amount::bigint, 0::bigint, null::uuid
  from public.payments p
  join public.venues v on v.id = p.venue_id
  left join public.profiles pr on pr.id = p.user_id
  where p.bank_account_id = account and p.status = 'completed' and (p.method <> 'credit' or p.credit_paid_at is not null)
  union all
  select e.id, 'expense', e.category, e.spent_on, e.created_at,
         concat_ws(' · ', upper(left(public.gym_expense_label(e.category), 1)) || substr(public.gym_expense_label(e.category), 2),
                   nullif(trim(e.paid_to), ''), nullif(trim(e.note), '')),
         null, null, v.name, 0::bigint, e.amount::bigint, null::uuid
  from public.gym_expenses e
  join public.venues v on v.id = e.venue_id
  where e.bank_account_id = account
  union all
  select x.id, 'entry', x.kind, x.entry_on, x.created_at,
         coalesce(nullif(trim(x.description), ''), public.office_entry_label(x.kind)), x.reference, null, null,
         case when x.kind in ('deposit', 'interest', 'transfer_in', 'money_in') then x.amount::bigint else 0::bigint end,
         case when x.kind in ('withdrawal', 'charges', 'transfer_out', 'money_out') then x.amount::bigint else 0::bigint end,
         x.transfer_id
  from public.office_bank_entries x
  where x.account_id = account;
$$;
revoke execute on function public.office_bank_lines(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 1. Bank book: who reads what, and the functions
-- ---------------------------------------------------------------------

alter table public.office_bank_accounts enable row level security;
alter table public.office_bank_entries  enable row level security;
revoke all on public.office_bank_accounts, public.office_bank_entries from anon, authenticated;
grant select on public.office_bank_accounts, public.office_bank_entries to authenticated;
drop policy if exists "office_bank_accounts: who keeps the bank book" on public.office_bank_accounts;
create policy "office_bank_accounts: who keeps the bank book" on public.office_bank_accounts for select to authenticated
  using (public.office_can(organisation_id, 'office.bank'));
drop policy if exists "office_bank_entries: who keeps the bank book" on public.office_bank_entries;
create policy "office_bank_entries: who keeps the bank book" on public.office_bank_entries for select to authenticated
  using (public.office_can(organisation_id, 'office.bank'));

-- A new account of [venue_id]'s organisation ([account_id] null) or changes
-- to one, from [details]: bank, bank_name (another bank), account_name,
-- account_number, branch, opening_balance, opening_on, receives_mbob,
-- receives_transfers, is_active, note. Marking it to receive mBoB (or
-- transfers) takes that from any other. Money not yet in an account is filed.
-- Its id.
create or replace function public.office_save_bank_account(venue_id uuid, account_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(office_save_bank_account.details, '{}');
  v_org uuid := public.office_check(office_save_bank_account.venue_id, 'office.bank');
  v_id uuid := office_save_bank_account.account_id;
  v_bank text := nullif(d ->> 'bank', '');
  v_bank_name text := nullif(trim(coalesce(d ->> 'bank_name', '')), '');
  v_name text := trim(coalesce(d ->> 'account_name', ''));
  v_number text := upper(regexp_replace(coalesce(d ->> 'account_number', ''), '\s', '', 'g'));
  v_branch text := nullif(trim(coalesce(d ->> 'branch', '')), '');
  v_opening bigint := coalesce(nullif(d ->> 'opening_balance', '')::bigint, 0);
  v_opening_on date := coalesce(nullif(d ->> 'opening_on', '')::date, public.bhutan_today());
  v_mbob boolean := coalesce((d ->> 'receives_mbob')::boolean, false);
  v_transfers boolean := coalesce((d ->> 'receives_transfers')::boolean, false);
  v_active boolean := coalesce((d ->> 'is_active')::boolean, true);
  v_note text := nullif(trim(coalesce(d ->> 'note', '')), '');
begin
  if v_id is not null and not exists (select 1 from public.office_bank_accounts a where a.id = v_id and a.organisation_id = v_org) then
    raise exception 'This bank account isn''t there any more.';
  end if;
  if v_bank is null or v_bank not in ('bob', 'bnb', 'tbank', 'dpnb', 'bdbl', 'dkbank', 'other') then
    raise exception 'Choose the bank.';
  end if;
  if v_bank = 'other' and char_length(coalesce(v_bank_name, '')) < 2 then
    raise exception 'Give the bank''s name.';
  end if;
  if char_length(v_name) < 2 then
    raise exception 'Give the name the account is in.';
  end if;
  if v_number !~ '^[0-9A-Z-]{4,30}$' then
    raise exception 'Give the account number (4 to 30 digits).';
  end if;
  if exists (select 1 from public.office_bank_accounts a
             where a.organisation_id = v_org and a.account_number = v_number and a.id is distinct from v_id) then
    raise exception 'Account % is already in the bank book.', v_number;
  end if;
  if v_opening_on > public.bhutan_today() then
    raise exception 'The opening balance is for today or a day before.';
  end if;
  if not v_active then
    v_mbob := false;
    v_transfers := false;
  end if;
  if v_mbob then
    update public.office_bank_accounts a set receives_mbob = false, updated_by = (select auth.uid())
    where a.organisation_id = v_org and a.receives_mbob and a.id is distinct from v_id;
  end if;
  if v_transfers then
    update public.office_bank_accounts a set receives_transfers = false, updated_by = (select auth.uid())
    where a.organisation_id = v_org and a.receives_transfers and a.id is distinct from v_id;
  end if;
  if v_id is null then
    insert into public.office_bank_accounts (organisation_id, bank, bank_name, account_name, account_number, branch,
                                             opening_balance, opening_on, receives_mbob, receives_transfers, is_active, note,
                                             created_by, updated_by)
    values (v_org, v_bank, case when v_bank = 'other' then v_bank_name end, v_name, v_number, v_branch, v_opening, v_opening_on,
            v_mbob, v_transfers, v_active, v_note, (select auth.uid()), (select auth.uid()))
    returning id into v_id;
  else
    update public.office_bank_accounts a
    set bank = v_bank, bank_name = case when v_bank = 'other' then v_bank_name end, account_name = v_name,
        account_number = v_number, branch = v_branch, opening_balance = v_opening, opening_on = v_opening_on,
        receives_mbob = v_mbob, receives_transfers = v_transfers, is_active = v_active, note = v_note,
        updated_by = (select auth.uid())
    where a.id = v_id;
  end if;
  perform public.office_file_unfiled(v_org);
  return v_id;
end;
$$;

-- Removes [account_id] when nothing has gone through it; one with lines is
-- turned off instead (its book stays).
create or replace function public.office_delete_bank_account(account_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_acc public.office_bank_accounts;
begin
  select * into v_acc from public.office_bank_accounts a where a.id = office_delete_bank_account.account_id;
  if v_acc.id is null or not public.office_can(v_acc.organisation_id, 'office.bank') then
    raise exception 'This bank account isn''t there any more.';
  end if;
  if exists (select 1 from public.payments p where p.bank_account_id = v_acc.id)
     or exists (select 1 from public.gym_expenses e where e.bank_account_id = v_acc.id)
     or exists (select 1 from public.office_bank_entries x where x.account_id = v_acc.id) then
    raise exception 'Money has gone through this account, so it stays in the bank book. Turn it off instead.';
  end if;
  delete from public.office_bank_accounts a where a.id = v_acc.id;
end;
$$;

-- Every account of [venue_id]'s organisation (open ones first): the account,
-- its balance now, this month's money in and out, and its last day with a
-- line; and how many mBoB or bank lines are in no account ('unfiled').
create or replace function public.office_bank_balances(venue_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_org uuid := public.office_check(office_bank_balances.venue_id, 'office.bank');
  v_month date := date_trunc('month', public.bhutan_today())::date;
begin
  return jsonb_build_object(
    'accounts', coalesce((
      select jsonb_agg(jsonb_build_object('account', to_jsonb(a), 'balance', a.opening_balance + coalesce(s.net, 0),
                                          'month_in', coalesce(s.month_in, 0), 'month_out', coalesce(s.month_out, 0),
                                          'last_on', s.last_on)
                       order by a.is_active desc, a.bank, a.account_name)
      from public.office_bank_accounts a
      left join lateral (
        select sum(l.money_in - l.money_out) as net,
               sum(l.money_in) filter (where l.on_day >= v_month) as month_in,
               sum(l.money_out) filter (where l.on_day >= v_month) as month_out,
               max(l.on_day) as last_on
        from public.office_bank_lines(a.id) l
        where l.on_day >= a.opening_on
      ) s on true
      where a.organisation_id = v_org), '[]'::jsonb),
    'unfiled', (select count(*) from public.payments p
                where p.bank_account_id is null and p.status = 'completed'
                  and p.venue_id in (select v.id from public.venues v where v.organisation_id = v_org)
                  and (case when p.method = 'credit' then p.credit_paid_method else p.method end) in ('mbob', 'bank'))
             + (select count(*) from public.gym_expenses e
                where e.bank_account_id is null and e.method in ('mbob', 'bank')
                  and e.venue_id in (select v.id from public.venues v where v.organisation_id = v_org)));
end;
$$;

-- [account_id]'s book from [from_on] to [to_on] (Bhutan days): the balance
-- brought forward ('opening') and every line between, oldest first.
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
    'lines', coalesce((select jsonb_agg(to_jsonb(l) order by l.on_day, l.at, l.id)
                       from public.office_bank_lines(v_acc.id) l
                       where l.on_day >= v_from and l.on_day <= to_on), '[]'::jsonb));
end;
$$;

-- The mBoB and bank lines of [venue_id]'s organisation that are in no
-- account (before any account was marked for them), newest first, to file.
create or replace function public.office_unfiled_bank_lines(venue_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_org uuid := public.office_check(office_unfiled_bank_lines.venue_id, 'office.bank');
begin
  return coalesce((
    select jsonb_agg(to_jsonb(u) order by u.on_day desc, u.at desc)
    from (
      select p.id, 'payment' as source,
             ((case when p.method = 'credit' then p.credit_paid_at else p.created_at end) at time zone 'Asia/Thimphu')::date as on_day,
             case when p.method = 'credit' then p.credit_paid_at else p.created_at end as at,
             (case when p.method = 'credit' then p.credit_paid_method else p.method end) as method,
             concat_ws(' · ', case p.module_key when 'sales_counter' then 'Counter sale' when 'gym_membership' then 'Membership payment'
                                                else 'Payment' end, nullif(trim(p.payer_name), '')) as details,
             case when p.method = 'credit' then p.credit_paid_reference else p.reference end as ref,
             p.receipt_no, v.name as branch, p.amount::bigint as money_in, 0::bigint as money_out
      from public.payments p
      join public.venues v on v.id = p.venue_id
      where v.organisation_id = v_org and p.bank_account_id is null and p.status = 'completed'
        and (case when p.method = 'credit' then p.credit_paid_method else p.method end) in ('mbob', 'bank')
      union all
      select e.id, 'expense', e.spent_on, e.created_at, e.method,
             concat_ws(' · ', upper(left(public.gym_expense_label(e.category), 1)) || substr(public.gym_expense_label(e.category), 2),
                       nullif(trim(e.paid_to), '')),
             null, null, v.name, 0::bigint, e.amount::bigint
      from public.gym_expenses e
      join public.venues v on v.id = e.venue_id
      where v.organisation_id = v_org and e.bank_account_id is null and e.method in ('mbob', 'bank')
      order by 3 desc
      limit 500
    ) u), '[]'::jsonb);
end;
$$;

-- Puts a payment or an expense ([source] 'payment' or 'expense', [line_id])
-- of [venue_id]'s organisation into [account_id], one of its open accounts.
create or replace function public.office_move_bank_line(venue_id uuid, source text, line_id uuid, account_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_org uuid := public.office_check(office_move_bank_line.venue_id, 'office.bank');
  v_found int;
begin
  if not exists (select 1 from public.office_bank_accounts a
                 where a.id = office_move_bank_line.account_id and a.organisation_id = v_org and a.is_active) then
    raise exception 'Choose one of the organisation''s open bank accounts.';
  end if;
  if source = 'payment' then
    update public.payments p set bank_account_id = office_move_bank_line.account_id
    where p.id = line_id and p.venue_id in (select v.id from public.venues v where v.organisation_id = v_org)
      and (case when p.method = 'credit' then p.credit_paid_method else p.method end) in ('mbob', 'bank');
  elsif source = 'expense' then
    update public.gym_expenses e set bank_account_id = office_move_bank_line.account_id
    where e.id = line_id and e.venue_id in (select v.id from public.venues v where v.organisation_id = v_org)
      and e.method in ('mbob', 'bank');
  else
    raise exception 'Only payments and expenses move between accounts; change an entry instead.';
  end if;
  get diagnostics v_found = row_count;
  if v_found = 0 then
    raise exception 'This line isn''t there any more, or it wasn''t by mBoB or bank.';
  end if;
end;
$$;

-- An entry in [account_id]'s book ([entry_id] null) or changes to one, from
-- [details]: entry_on, kind, amount, reference, description. A transfer
-- ('transfer_out' with to_account_id) writes both sides; changing one changes
-- both. Its id.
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
  return v_id;
end;
$$;

-- Removes an entry (both sides of a transfer).
create or replace function public.office_delete_bank_entry(entry_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old public.office_bank_entries;
begin
  select * into v_old from public.office_bank_entries x where x.id = office_delete_bank_entry.entry_id;
  if v_old.id is null or not public.office_can(v_old.organisation_id, 'office.bank') then
    raise exception 'This entry isn''t there any more.';
  end if;
  if v_old.transfer_id is not null then
    delete from public.office_bank_entries x where x.transfer_id = v_old.transfer_id;
  else
    delete from public.office_bank_entries x where x.id = v_old.id;
  end if;
end;
$$;

-- ---------------------------------------------------------------------
-- 2. Assets
-- ---------------------------------------------------------------------

create table if not exists public.office_assets (
  id              uuid primary key default gen_random_uuid(),
  organisation_id uuid not null references public.organisations (id) on delete cascade,
  venue_id        uuid not null references public.venues (id) on delete cascade, -- the branch it is at
  name            text not null check (char_length(name) between 2 and 100),
  category        text not null check (category in ('equipment', 'machine', 'furniture', 'electronics', 'vehicle', 'building',
                                                    'other')),
  asset_code      text check (char_length(asset_code) <= 40), -- the tag on it
  serial_no       text check (char_length(serial_no) <= 60),
  quantity        int not null default 1 check (quantity between 1 and 100000),
  unit_cost       int not null default 0 check (unit_cost between 0 and 100000000), -- Ngultrum, each
  bought_on       date,
  supplier        text check (char_length(supplier) <= 100),
  warranty_until  date,
  status          text not null default 'in_use' check (status in ('in_use', 'under_maintenance', 'damaged', 'lost', 'disposed')),
  next_service_on date,
  note            text check (char_length(note) <= 500),
  split_from      uuid references public.office_assets (id) on delete set null, -- part of a set, split off
  created_by      uuid constraint office_assets_created_by_fkey references public.profiles (id) on delete set null,
  created_at      timestamptz not null default now(),
  updated_by      uuid constraint office_assets_updated_by_fkey references public.profiles (id) on delete set null,
  updated_at      timestamptz not null default now()
);
create index if not exists office_assets_org on public.office_assets (organisation_id, status);

drop trigger if exists office_assets_updated_at on public.office_assets;
create trigger office_assets_updated_at before update on public.office_assets
  for each row execute function public.set_updated_at();

-- What happened to an asset. [amount]: the cost of maintenance or a repair,
-- the value lost (damaged, lost), what it fetched (disposed).
create table if not exists public.office_asset_events (
  id              uuid primary key default gen_random_uuid(),
  asset_id        uuid not null references public.office_assets (id) on delete cascade,
  organisation_id uuid not null references public.organisations (id) on delete cascade,
  venue_id        uuid not null references public.venues (id) on delete cascade,
  happened_on     date not null,
  kind            text not null check (kind in ('maintenance', 'repair', 'damaged', 'lost', 'disposed', 'back_in_use')),
  quantity        int not null check (quantity >= 1),
  amount          int not null default 0 check (amount between 0 and 100000000),
  done_by         text check (char_length(done_by) <= 100),
  note            text check (char_length(note) <= 500),
  status_after    text not null check (status_after in ('in_use', 'under_maintenance', 'damaged', 'lost', 'disposed')),
  expense_id      uuid references public.gym_expenses (id) on delete set null,
  created_by      uuid constraint office_asset_events_created_by_fkey references public.profiles (id) on delete set null,
  created_at      timestamptz not null default now()
);
create index if not exists office_asset_events_asset on public.office_asset_events (asset_id, happened_on desc);
create index if not exists office_asset_events_org on public.office_asset_events (organisation_id, happened_on desc);

alter table public.office_assets       enable row level security;
alter table public.office_asset_events enable row level security;
revoke all on public.office_assets, public.office_asset_events from anon, authenticated;
grant select on public.office_assets, public.office_asset_events to authenticated;
drop policy if exists "office_assets: who keeps the assets" on public.office_assets;
create policy "office_assets: who keeps the assets" on public.office_assets for select to authenticated
  using (public.office_can(organisation_id, 'office.assets'));
drop policy if exists "office_asset_events: who keeps the assets" on public.office_asset_events;
create policy "office_asset_events: who keeps the assets" on public.office_asset_events for select to authenticated
  using (public.office_can(organisation_id, 'office.assets'));

-- A new asset of [venue_id]'s organisation ([asset_id] null) or changes to
-- one, from [details]: branch_id (one of its branches; [venue_id] if none),
-- name, category, asset_code, serial_no, quantity, unit_cost, bought_on,
-- supplier, warranty_until, next_service_on, note. Its condition changes only
-- by what happens to it (office_record_asset_event). Its id.
create or replace function public.office_save_asset(venue_id uuid, asset_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(office_save_asset.details, '{}');
  v_org uuid := public.office_check(office_save_asset.venue_id, 'office.assets');
  v_id uuid := office_save_asset.asset_id;
  v_branch uuid;
  v_name text := trim(coalesce(d ->> 'name', ''));
  v_category text := nullif(d ->> 'category', '');
  v_quantity int := coalesce(nullif(d ->> 'quantity', '')::int, 1);
  v_cost int := coalesce(nullif(d ->> 'unit_cost', '')::int, 0);
  v_bought date := nullif(d ->> 'bought_on', '')::date;
begin
  v_branch := public.office_branch(v_org, coalesce(nullif(d ->> 'branch_id', ''), office_save_asset.venue_id::text));
  if v_id is not null and not exists (select 1 from public.office_assets a where a.id = v_id and a.organisation_id = v_org) then
    raise exception 'This asset isn''t there any more.';
  end if;
  if char_length(v_name) < 2 then
    raise exception 'Give it a name (2 characters or more).';
  end if;
  if v_category is null or v_category not in ('equipment', 'machine', 'furniture', 'electronics', 'vehicle', 'building', 'other') then
    raise exception 'Choose what kind of asset it is.';
  end if;
  if v_quantity < 1 or v_quantity > 100000 then
    raise exception 'How many: 1 or more.';
  end if;
  if v_cost < 0 or v_cost > 100000000 then
    raise exception 'The cost of one: Nu. 0 to Nu. 10,00,00,000.';
  end if;
  if v_bought > public.bhutan_today() then
    raise exception 'The day it was bought is today or before.';
  end if;
  if v_id is null then
    insert into public.office_assets (organisation_id, venue_id, name, category, asset_code, serial_no, quantity, unit_cost,
                                      bought_on, supplier, warranty_until, next_service_on, note, created_by, updated_by)
    values (v_org, v_branch, v_name, v_category, nullif(trim(coalesce(d ->> 'asset_code', '')), ''),
            nullif(trim(coalesce(d ->> 'serial_no', '')), ''), v_quantity, v_cost, v_bought,
            nullif(trim(coalesce(d ->> 'supplier', '')), ''), nullif(d ->> 'warranty_until', '')::date,
            nullif(d ->> 'next_service_on', '')::date, nullif(trim(coalesce(d ->> 'note', '')), ''),
            (select auth.uid()), (select auth.uid()))
    returning id into v_id;
  else
    update public.office_assets a
    set venue_id = v_branch, name = v_name, category = v_category,
        asset_code = nullif(trim(coalesce(d ->> 'asset_code', '')), ''), serial_no = nullif(trim(coalesce(d ->> 'serial_no', '')), ''),
        quantity = v_quantity, unit_cost = v_cost, bought_on = v_bought, supplier = nullif(trim(coalesce(d ->> 'supplier', '')), ''),
        warranty_until = nullif(d ->> 'warranty_until', '')::date, next_service_on = nullif(d ->> 'next_service_on', '')::date,
        note = nullif(trim(coalesce(d ->> 'note', '')), ''), updated_by = (select auth.uid())
    where a.id = v_id;
  end if;
  return v_id;
end;
$$;

-- Removes [asset_id] and its history (an expense it went into stays).
create or replace function public.office_delete_asset(asset_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_org uuid;
begin
  select a.organisation_id into v_org from public.office_assets a where a.id = office_delete_asset.asset_id;
  if v_org is null or not public.office_can(v_org, 'office.assets') then
    raise exception 'This asset isn''t there any more.';
  end if;
  delete from public.office_assets a where a.id = office_delete_asset.asset_id;
end;
$$;

-- What happened to [asset_id], from [details]:
--   kind             maintenance, repair, damaged, lost, disposed, back_in_use
--   happened_on      the day (today or before)
--   quantity         how many (damaged, lost, disposed; all if not given):
--                    part of a set splits off into its own asset
--   amount           cost (maintenance, repair); value lost (damaged, lost:
--                    their cost if not given); what it fetched (disposed)
--   done_by, note
--   working          after maintenance or a repair: back in use (true, the
--                    default) or still with the repairer
--   next_service_on  after maintenance
--   record_expense, method   the cost of maintenance or a repair also goes
--                    into Expenses (maintenance), paid by method
-- The asset's condition follows. The event's id.
create or replace function public.office_record_asset_event(asset_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(office_record_asset_event.details, '{}');
  v_asset public.office_assets;
  v_kind text := nullif(d ->> 'kind', '');
  v_on date := coalesce(nullif(d ->> 'happened_on', '')::date, public.bhutan_today());
  v_quantity int := nullif(d ->> 'quantity', '')::int;
  v_amount int := nullif(d ->> 'amount', '')::int;
  v_done_by text := nullif(trim(coalesce(d ->> 'done_by', '')), '');
  v_note text := nullif(trim(coalesce(d ->> 'note', '')), '');
  v_working boolean := coalesce((d ->> 'working')::boolean, true);
  v_method text := coalesce(nullif(d ->> 'method', ''), 'cash');
  v_after text;
  v_target uuid;
  v_expense uuid;
  v_id uuid;
begin
  select * into v_asset from public.office_assets a where a.id = office_record_asset_event.asset_id for update;
  if v_asset.id is null or not public.office_can(v_asset.organisation_id, 'office.assets') then
    raise exception 'This asset isn''t there any more.';
  end if;
  if v_kind is null or v_kind not in ('maintenance', 'repair', 'damaged', 'lost', 'disposed', 'back_in_use') then
    raise exception 'Choose what happened.';
  end if;
  if v_on > public.bhutan_today() then
    raise exception 'Choose the day it happened (today or before).';
  end if;
  if v_asset.status = 'disposed' then
    raise exception '% was written off; nothing more can happen to it.', v_asset.name;
  end if;
  if v_kind = 'maintenance' and v_asset.status not in ('in_use', 'under_maintenance') then
    raise exception '% is %: record a repair, or that it is back in use.', v_asset.name,
      case v_asset.status when 'damaged' then 'damaged' else 'lost' end;
  end if;
  if v_kind = 'repair' and v_asset.status = 'lost' then
    raise exception '% is lost: record that it was found (back in use) first.', v_asset.name;
  end if;
  if v_kind = 'back_in_use' and v_asset.status = 'in_use' then
    raise exception '% is already in use.', v_asset.name;
  end if;
  if v_kind = v_asset.status then
    raise exception '% is already marked %.', v_asset.name, v_kind;
  end if;
  if v_kind in ('damaged', 'lost', 'disposed') then
    v_quantity := coalesce(v_quantity, v_asset.quantity);
    if v_quantity < 1 or v_quantity > v_asset.quantity then
      raise exception 'How many: 1 to %.', v_asset.quantity;
    end if;
  else
    v_quantity := v_asset.quantity;
  end if;
  if v_amount is null then
    v_amount := case when v_kind in ('damaged', 'lost') then v_asset.unit_cost * v_quantity else 0 end;
  end if;
  if v_amount < 0 or v_amount > 100000000 then
    raise exception 'The amount: Nu. 0 or more.';
  end if;
  v_after := case v_kind
    when 'maintenance' then case when v_working then 'in_use' else 'under_maintenance' end
    when 'repair' then case when v_working then 'in_use' else 'under_maintenance' end
    when 'back_in_use' then 'in_use'
    else v_kind
  end;

  v_target := v_asset.id;
  if v_quantity < v_asset.quantity then
    -- Part of a set: those split off into their own asset, the rest stay.
    update public.office_assets a set quantity = a.quantity - v_quantity, updated_by = (select auth.uid()) where a.id = v_asset.id;
    insert into public.office_assets (organisation_id, venue_id, name, category, asset_code, serial_no, quantity, unit_cost,
                                      bought_on, supplier, warranty_until, status, next_service_on, note, split_from,
                                      created_by, updated_by)
    values (v_asset.organisation_id, v_asset.venue_id, v_asset.name, v_asset.category, v_asset.asset_code, v_asset.serial_no,
            v_quantity, v_asset.unit_cost, v_asset.bought_on, v_asset.supplier, v_asset.warranty_until, v_after,
            v_asset.next_service_on, v_asset.note, v_asset.id, (select auth.uid()), (select auth.uid()))
    returning id into v_target;
  else
    update public.office_assets a
    set status = v_after,
        next_service_on = case when v_kind = 'maintenance' and d ? 'next_service_on'
                               then nullif(d ->> 'next_service_on', '')::date else a.next_service_on end,
        updated_by = (select auth.uid())
    where a.id = v_asset.id;
  end if;

  if v_kind in ('maintenance', 'repair') and v_amount > 0 and coalesce((d ->> 'record_expense')::boolean, false) then
    if v_method not in ('cash', 'mbob', 'bank', 'other') then
      raise exception 'Choose how it was paid.';
    end if;
    insert into public.gym_expenses (venue_id, spent_on, category, amount, method, paid_to, note, created_by, updated_by)
    values (v_asset.venue_id, v_on, 'maintenance', v_amount, v_method, v_done_by,
            left(concat_ws(': ', case v_kind when 'repair' then 'Repair of ' else 'Maintenance of ' end || v_asset.name, v_note), 500),
            (select auth.uid()), (select auth.uid()))
    returning id into v_expense;
  end if;

  insert into public.office_asset_events (asset_id, organisation_id, venue_id, happened_on, kind, quantity, amount, done_by, note,
                                          status_after, expense_id, created_by)
  values (v_target, v_asset.organisation_id, v_asset.venue_id, v_on, v_kind, v_quantity, v_amount, v_done_by, v_note,
          v_after, v_expense, (select auth.uid()))
  returning id into v_id;
  return v_id;
end;
$$;

-- ---------------------------------------------------------------------
-- 3. Staff, attendance and payroll
-- ---------------------------------------------------------------------

-- Everyone who works for the organisation, with an app account or not.
create table if not exists public.office_employees (
  id              uuid primary key default gen_random_uuid(),
  organisation_id uuid not null references public.organisations (id) on delete cascade,
  venue_id        uuid not null references public.venues (id) on delete cascade, -- the branch they work at
  full_name       text not null check (char_length(full_name) between 2 and 100),
  position        text check (char_length(position) <= 60),
  phone           text check (char_length(phone) <= 20),
  cid             text check (cid ~ '^[0-9]{11}$'),
  email           text check (char_length(email) <= 120),
  joined_on       date not null,
  left_on         date,
  note            text check (char_length(note) <= 300),
  created_by      uuid constraint office_employees_created_by_fkey references public.profiles (id) on delete set null,
  created_at      timestamptz not null default now(),
  updated_by      uuid constraint office_employees_updated_by_fkey references public.profiles (id) on delete set null,
  updated_at      timestamptz not null default now(),
  constraint office_employees_dates check (left_on is null or left_on >= joined_on)
);
create index if not exists office_employees_org on public.office_employees (organisation_id, full_name);

drop trigger if exists office_employees_updated_at on public.office_employees;
create trigger office_employees_updated_at before update on public.office_employees
  for each row execute function public.set_updated_at();

-- What each is paid a month; only payroll sees it. [allowances] and
-- [deductions]: [{name, amount}] every month; [pf_percent] of the basic
-- earned goes to the provident fund.
create table if not exists public.office_employee_pay (
  employee_id     uuid primary key references public.office_employees (id) on delete cascade,
  organisation_id uuid not null references public.organisations (id) on delete cascade,
  basic_pay       int not null default 0 check (basic_pay between 0 and 10000000),
  allowances      jsonb not null default '[]' check (jsonb_typeof(allowances) = 'array'),
  deductions      jsonb not null default '[]' check (jsonb_typeof(deductions) = 'array'),
  pf_percent      numeric(5, 2) not null default 0 check (pf_percent between 0 and 50),
  bank            text check (char_length(bank) <= 60),
  bank_account    text check (char_length(bank_account) <= 30),
  updated_by      uuid constraint office_employee_pay_updated_by_fkey references public.profiles (id) on delete set null,
  updated_at      timestamptz not null default now()
);

-- The attendance register: one mark a day each. A day not marked is paid.
create table if not exists public.office_attendance (
  employee_id     uuid not null references public.office_employees (id) on delete cascade,
  organisation_id uuid not null references public.organisations (id) on delete cascade,
  day             date not null,
  status          text not null check (status in ('present', 'absent', 'half_day', 'leave', 'off')),
  note            text check (char_length(note) <= 200),
  marked_by       uuid constraint office_attendance_marked_by_fkey references public.profiles (id) on delete set null,
  marked_at       timestamptz not null default now(),
  primary key (employee_id, day)
);
create index if not exists office_attendance_org_day on public.office_attendance (organisation_id, day);

-- A month's pay for one employee: drafted from their pay and the register,
-- then paid. Its figures are copied, so later changes don't touch it.
create table if not exists public.office_payslips (
  id               uuid primary key default gen_random_uuid(),
  organisation_id  uuid not null references public.organisations (id) on delete cascade,
  venue_id         uuid not null references public.venues (id) on delete cascade,
  employee_id      uuid not null references public.office_employees (id) on delete restrict,
  month            date not null check (extract(day from month) = 1),
  full_name        text not null,
  position         text,
  days_in_month    int not null,
  employed_days    int not null,
  present          int not null default 0,
  absent           int not null default 0,
  half_days        int not null default 0,
  leave            int not null default 0,
  off              int not null default 0,
  unmarked         int not null default 0,
  paid_days        numeric(5, 1) not null,
  basic_pay        int not null,  -- the month's full basic
  earned_basic     int not null,  -- for the days paid
  allowances       jsonb not null default '[]', -- [{name, amount}] for the days paid
  deductions       jsonb not null default '[]', -- [{name, amount}], the provident fund among them
  extras           jsonb not null default '[]', -- this month only: [{name, amount, kind: earning|deduction}]
  gross            int not null,
  total_deductions int not null,
  net              int not null,
  status           text not null default 'draft' check (status in ('draft', 'paid')),
  paid_on          date,
  method           text check (method in ('cash', 'mbob', 'bank', 'other')),
  reference        text check (char_length(reference) <= 60),
  expense_id       uuid references public.gym_expenses (id) on delete set null,
  note             text check (char_length(note) <= 300),
  created_by       uuid constraint office_payslips_created_by_fkey references public.profiles (id) on delete set null,
  created_at       timestamptz not null default now(),
  updated_by       uuid constraint office_payslips_updated_by_fkey references public.profiles (id) on delete set null,
  updated_at       timestamptz not null default now(),
  constraint office_payslips_one_a_month unique (employee_id, month),
  constraint office_payslips_paid_whole check ((status = 'paid') = (paid_on is not null and method is not null))
);
create index if not exists office_payslips_org_month on public.office_payslips (organisation_id, month);

drop trigger if exists office_payslips_updated_at on public.office_payslips;
create trigger office_payslips_updated_at before update on public.office_payslips
  for each row execute function public.set_updated_at();

alter table public.office_employees    enable row level security;
alter table public.office_employee_pay enable row level security;
alter table public.office_attendance   enable row level security;
alter table public.office_payslips     enable row level security;
revoke all on public.office_employees, public.office_employee_pay, public.office_attendance, public.office_payslips
  from anon, authenticated;
grant select on public.office_employees, public.office_employee_pay, public.office_attendance, public.office_payslips
  to authenticated;
drop policy if exists "office_employees: attendance or payroll" on public.office_employees;
create policy "office_employees: attendance or payroll" on public.office_employees for select to authenticated
  using (public.office_can(organisation_id, 'office.attendance') or public.office_can(organisation_id, 'office.payroll'));
drop policy if exists "office_employee_pay: payroll" on public.office_employee_pay;
create policy "office_employee_pay: payroll" on public.office_employee_pay for select to authenticated
  using (public.office_can(organisation_id, 'office.payroll'));
drop policy if exists "office_attendance: attendance or payroll" on public.office_attendance;
create policy "office_attendance: attendance or payroll" on public.office_attendance for select to authenticated
  using (public.office_can(organisation_id, 'office.attendance') or public.office_can(organisation_id, 'office.payroll'));
drop policy if exists "office_payslips: payroll" on public.office_payslips;
create policy "office_payslips: payroll" on public.office_payslips for select to authenticated
  using (public.office_can(organisation_id, 'office.payroll'));

-- [{name, amount}] tidied: names given, whole amounts from 1, at most 12.
create or replace function public.office_pay_lines(lines jsonb, what text)
returns jsonb
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_line jsonb;
  v_out jsonb := '[]';
  v_name text;
  v_amount int;
begin
  if lines is null or jsonb_typeof(lines) <> 'array' then
    return '[]';
  end if;
  if jsonb_array_length(lines) > 12 then
    raise exception 'At most 12 %.', what;
  end if;
  for v_line in select * from jsonb_array_elements(lines) loop
    v_name := trim(coalesce(v_line ->> 'name', ''));
    v_amount := coalesce(nullif(v_line ->> 'amount', '')::int, 0);
    continue when v_name = '' and v_amount = 0;
    if char_length(v_name) < 2 or char_length(v_name) > 40 then
      raise exception 'Give each of the % a name (2 to 40 characters).', what;
    end if;
    if v_amount < 1 or v_amount > 10000000 then
      raise exception 'Give % an amount (Nu. 1 or more).', v_name;
    end if;
    v_out := v_out || jsonb_build_array(
      case when v_line ? 'kind' then jsonb_build_object('name', v_name, 'amount', v_amount, 'kind', v_line ->> 'kind')
           else jsonb_build_object('name', v_name, 'amount', v_amount) end);
  end loop;
  return v_out;
end;
$$;

-- A new employee of [venue_id]'s organisation ([employee_id] null) or
-- changes to one, from [details]: branch_id, full_name, position, phone,
-- cid, email, joined_on, left_on, note; and, for those with payroll, 'pay':
-- {basic_pay, allowances, deductions, pf_percent, bank, bank_account}. Its id.
create or replace function public.office_save_employee(venue_id uuid, employee_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(office_save_employee.details, '{}');
  v_pay jsonb := d -> 'pay';
  v_org uuid;
  v_id uuid := office_save_employee.employee_id;
  v_branch uuid;
  v_name text := trim(coalesce(d ->> 'full_name', ''));
  v_cid text := nullif(regexp_replace(coalesce(d ->> 'cid', ''), '\s', '', 'g'), '');
  v_joined date := nullif(d ->> 'joined_on', '')::date;
  v_left date := nullif(d ->> 'left_on', '')::date;
  v_pf numeric;
  v_basic int;
begin
  select v.organisation_id into v_org from public.venues v where v.id = office_save_employee.venue_id;
  if v_org is null or not (public.has_permission_in_organisation(office_save_employee.venue_id, 'office.attendance')
                           or public.has_permission_in_organisation(office_save_employee.venue_id, 'office.payroll')) then
    raise exception 'Only the owner, or someone given staff attendance or payroll, can do this.';
  end if;
  v_branch := public.office_branch(v_org, coalesce(nullif(d ->> 'branch_id', ''), office_save_employee.venue_id::text));
  if v_id is not null and not exists (select 1 from public.office_employees e where e.id = v_id and e.organisation_id = v_org) then
    raise exception 'This employee isn''t there any more.';
  end if;
  if char_length(v_name) < 2 then
    raise exception 'Give their full name.';
  end if;
  if v_cid is not null and v_cid !~ '^[0-9]{11}$' then
    raise exception 'A CID number has 11 digits.';
  end if;
  if v_joined is null then
    raise exception 'Choose the day they joined.';
  end if;
  if v_left is not null and v_left < v_joined then
    raise exception 'The day they left is on or after the day they joined.';
  end if;
  if v_pay is not null and jsonb_typeof(v_pay) = 'object' and not public.office_can(v_org, 'office.payroll') then
    raise exception 'Only the owner, or someone given payroll, can set pay.';
  end if;

  if v_id is null then
    insert into public.office_employees (organisation_id, venue_id, full_name, position, phone, cid, email, joined_on, left_on, note,
                                         created_by, updated_by)
    values (v_org, v_branch, v_name, nullif(trim(coalesce(d ->> 'position', '')), ''), nullif(trim(coalesce(d ->> 'phone', '')), ''),
            v_cid, nullif(trim(coalesce(d ->> 'email', '')), ''), v_joined, v_left, nullif(trim(coalesce(d ->> 'note', '')), ''),
            (select auth.uid()), (select auth.uid()))
    returning id into v_id;
  else
    update public.office_employees e
    set venue_id = v_branch, full_name = v_name, position = nullif(trim(coalesce(d ->> 'position', '')), ''),
        phone = nullif(trim(coalesce(d ->> 'phone', '')), ''), cid = v_cid, email = nullif(trim(coalesce(d ->> 'email', '')), ''),
        joined_on = v_joined, left_on = v_left, note = nullif(trim(coalesce(d ->> 'note', '')), ''), updated_by = (select auth.uid())
    where e.id = v_id;
  end if;

  if v_pay is not null and jsonb_typeof(v_pay) = 'object' then
    v_basic := coalesce(nullif(v_pay ->> 'basic_pay', '')::int, 0);
    v_pf := coalesce(nullif(v_pay ->> 'pf_percent', '')::numeric, 0);
    if v_basic < 0 or v_basic > 10000000 then
      raise exception 'The basic pay: Nu. 0 to Nu. 1,00,00,000 a month.';
    end if;
    if v_pf < 0 or v_pf > 50 then
      raise exception 'The provident fund: 0 to 50 percent.';
    end if;
    insert into public.office_employee_pay (employee_id, organisation_id, basic_pay, allowances, deductions, pf_percent, bank,
                                            bank_account, updated_by, updated_at)
    values (v_id, v_org, v_basic, public.office_pay_lines(v_pay -> 'allowances', 'allowances'),
            public.office_pay_lines(v_pay -> 'deductions', 'deductions'), v_pf, nullif(trim(coalesce(v_pay ->> 'bank', '')), ''),
            nullif(trim(coalesce(v_pay ->> 'bank_account', '')), ''), (select auth.uid()), now())
    on conflict (employee_id) do update
      set basic_pay = excluded.basic_pay, allowances = excluded.allowances, deductions = excluded.deductions,
          pf_percent = excluded.pf_percent, bank = excluded.bank, bank_account = excluded.bank_account,
          updated_by = excluded.updated_by, updated_at = now();
  end if;
  return v_id;
end;
$$;

-- Removes [employee_id] (their register and draft payslips go too). Someone
-- with paid payslips stays: set the day they left instead.
create or replace function public.office_delete_employee(employee_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_org uuid;
begin
  select e.organisation_id into v_org from public.office_employees e where e.id = office_delete_employee.employee_id;
  if v_org is null or not (public.office_can(v_org, 'office.attendance') or public.office_can(v_org, 'office.payroll')) then
    raise exception 'This employee isn''t there any more.';
  end if;
  if exists (select 1 from public.office_payslips s where s.employee_id = office_delete_employee.employee_id and s.status = 'paid') then
    raise exception 'They have been paid through payroll, so they stay on the list. Set the day they left instead.';
  end if;
  delete from public.office_payslips s where s.employee_id = office_delete_employee.employee_id;
  delete from public.office_employees e where e.id = office_delete_employee.employee_id;
end;
$$;

-- Marks [day] in the register of [venue_id]'s organisation, from [marks]:
-- [{employee_id, status (present, absent, half_day, leave, off; null clears
-- it), note}]. A month already paid stays as it was paid. How many changed.
create or replace function public.office_mark_attendance(venue_id uuid, day date, marks jsonb)
returns int
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_org uuid := public.office_check(office_mark_attendance.venue_id, 'office.attendance');
  v_day date := office_mark_attendance.day;
  v_mark jsonb;
  v_emp public.office_employees;
  v_status text;
  v_count int := 0;
begin
  if v_day is null or v_day > public.bhutan_today() then
    raise exception 'Mark today or a day before.';
  end if;
  if marks is null or jsonb_typeof(marks) <> 'array' then
    return 0;
  end if;
  for v_mark in select * from jsonb_array_elements(marks) loop
    select * into v_emp from public.office_employees e
    where e.id = nullif(v_mark ->> 'employee_id', '')::uuid and e.organisation_id = v_org;
    if v_emp.id is null then
      raise exception 'Someone on the list isn''t there any more. Reload the page.';
    end if;
    v_status := nullif(v_mark ->> 'status', '');
    if v_status is not null and v_status not in ('present', 'absent', 'half_day', 'leave', 'off') then
      raise exception 'Mark them present, absent, half day, on leave or off.';
    end if;
    if v_status is not null and (v_day < v_emp.joined_on or (v_emp.left_on is not null and v_day > v_emp.left_on)) then
      raise exception '% didn''t work here on %.', v_emp.full_name, to_char(v_day, 'FMDD Mon YYYY');
    end if;
    if exists (select 1 from public.office_payslips s
               where s.employee_id = v_emp.id and s.month = date_trunc('month', v_day)::date and s.status = 'paid') then
      raise exception '%''s pay for % is paid, so that month''s register stays as it was paid.', v_emp.full_name,
        to_char(v_day, 'FMMonth YYYY');
    end if;
    if v_status is null then
      delete from public.office_attendance a where a.employee_id = v_emp.id and a.day = v_day;
    else
      insert into public.office_attendance (employee_id, organisation_id, day, status, note, marked_by, marked_at)
      values (v_emp.id, v_org, v_day, v_status, left(nullif(trim(coalesce(v_mark ->> 'note', '')), ''), 200), (select auth.uid()), now())
      on conflict (employee_id, day) do update
        set status = excluded.status, note = excluded.note, marked_by = excluded.marked_by, marked_at = now();
    end if;
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;

-- Adds up a payslip from its lines: gross, deductions and net.
create or replace function public.office_payslip_totals(earned_basic int, allowances jsonb, deductions jsonb, extras jsonb)
returns table (gross int, total_deductions int, net int)
language sql
immutable
set search_path = ''
as $$
  with t as (
    select earned_basic
             + coalesce((select sum((x ->> 'amount')::int) from jsonb_array_elements(allowances) x), 0)
             + coalesce((select sum((x ->> 'amount')::int) from jsonb_array_elements(extras) x where x ->> 'kind' = 'earning'), 0)
             as gross,
           coalesce((select sum((x ->> 'amount')::int) from jsonb_array_elements(deductions) x), 0)
             + coalesce((select sum((x ->> 'amount')::int) from jsonb_array_elements(extras) x where x ->> 'kind' = 'deduction'), 0)
             as total_deductions
  )
  select t.gross::int, t.total_deductions::int, (t.gross - t.total_deductions)::int from t;
$$;

-- Drafts [month]'s payslips at [venue_id]'s organisation: one for everyone
-- who worked there in it, worked out afresh from their pay and the register
-- (a draft's extra lines and note are kept; paid ones stay as they are).
-- Each day of the month is a day's pay (basic and allowances / days in the
-- month): days before joining or after leaving, absences and half of each
-- half day are not paid; leave, days off and unmarked days are. How many.
create or replace function public.office_prepare_payroll(venue_id uuid, month date)
returns int
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_org uuid := public.office_check(office_prepare_payroll.venue_id, 'office.payroll');
  v_month date := date_trunc('month', office_prepare_payroll.month)::date;
  v_end date;
  v_days int;
  v_emp record;
  v_from date;
  v_to date;
  v_employed int;
  v_present int; v_absent int; v_half int; v_leave int; v_off int;
  v_paid numeric;
  v_factor numeric;
  v_earned int;
  v_allow jsonb;
  v_deduct jsonb;
  v_pf int;
  v_old public.office_payslips;
  v_t record;
  v_count int := 0;
begin
  if office_prepare_payroll.month is null or v_month > date_trunc('month', public.bhutan_today())::date then
    raise exception 'Choose this month or one before.';
  end if;
  v_end := (v_month + interval '1 month - 1 day')::date;
  v_days := extract(day from v_end)::int;
  for v_emp in
    select e.*, coalesce(p.basic_pay, 0) as basic_pay, coalesce(p.allowances, '[]') as pay_allowances,
           coalesce(p.deductions, '[]') as pay_deductions, coalesce(p.pf_percent, 0) as pf_percent
    from public.office_employees e
    left join public.office_employee_pay p on p.employee_id = e.id
    where e.organisation_id = v_org and e.joined_on <= v_end and (e.left_on is null or e.left_on >= v_month)
    order by e.full_name
  loop
    select * into v_old from public.office_payslips s where s.employee_id = v_emp.id and s.month = v_month;
    continue when v_old.status = 'paid';
    v_from := greatest(v_month, v_emp.joined_on);
    v_to := least(v_end, coalesce(v_emp.left_on, v_end));
    v_employed := v_to - v_from + 1;
    select count(*) filter (where a.status = 'present'), count(*) filter (where a.status = 'absent'),
           count(*) filter (where a.status = 'half_day'), count(*) filter (where a.status = 'leave'),
           count(*) filter (where a.status = 'off')
      into v_present, v_absent, v_half, v_leave, v_off
    from public.office_attendance a
    where a.employee_id = v_emp.id and a.day between v_from and v_to;
    v_paid := v_employed - v_absent - v_half * 0.5;
    v_factor := v_paid / v_days;
    v_earned := round(v_emp.basic_pay * v_factor);
    select coalesce(jsonb_agg(jsonb_build_object('name', x ->> 'name', 'amount', round((x ->> 'amount')::int * v_factor)::int)), '[]')
      into v_allow
    from jsonb_array_elements(v_emp.pay_allowances) x
    where round((x ->> 'amount')::int * v_factor) > 0;
    v_pf := round(v_earned * v_emp.pf_percent / 100);
    v_deduct := case when v_pf > 0
                     then jsonb_build_array(jsonb_build_object('name', 'Provident fund (' || rtrim(to_char(v_emp.pf_percent, 'FM990.##'), '.') || '%)',
                                                               'amount', v_pf))
                     else '[]'::jsonb end
                || v_emp.pay_deductions;
    select * into v_t from public.office_payslip_totals(v_earned, v_allow, v_deduct, coalesce(v_old.extras, '[]'));
    insert into public.office_payslips (organisation_id, venue_id, employee_id, month, full_name, position, days_in_month,
                                        employed_days, present, absent, half_days, leave, off, unmarked, paid_days, basic_pay,
                                        earned_basic, allowances, deductions, extras, gross, total_deductions, net,
                                        created_by, updated_by)
    values (v_org, v_emp.venue_id, v_emp.id, v_month, v_emp.full_name, v_emp.position, v_days, v_employed, v_present, v_absent,
            v_half, v_leave, v_off, v_employed - v_present - v_absent - v_half - v_leave - v_off, v_paid, v_emp.basic_pay,
            v_earned, v_allow, v_deduct, coalesce(v_old.extras, '[]'), v_t.gross, v_t.total_deductions, v_t.net,
            (select auth.uid()), (select auth.uid()))
    on conflict (employee_id, month) do update
      set venue_id = excluded.venue_id, full_name = excluded.full_name, position = excluded.position,
          days_in_month = excluded.days_in_month, employed_days = excluded.employed_days, present = excluded.present,
          absent = excluded.absent, half_days = excluded.half_days, leave = excluded.leave, off = excluded.off,
          unmarked = excluded.unmarked, paid_days = excluded.paid_days, basic_pay = excluded.basic_pay,
          earned_basic = excluded.earned_basic, allowances = excluded.allowances, deductions = excluded.deductions,
          gross = excluded.gross, total_deductions = excluded.total_deductions, net = excluded.net,
          updated_by = excluded.updated_by;
    v_count := v_count + 1;
  end loop;
  -- Drafts of people no longer working in that month go.
  delete from public.office_payslips s
  where s.organisation_id = v_org and s.month = v_month and s.status = 'draft'
    and not exists (select 1 from public.office_employees e
                    where e.id = s.employee_id and e.joined_on <= v_end and (e.left_on is null or e.left_on >= v_month));
  return v_count;
end;
$$;

-- This month only, on a draft payslip: extra lines ([{name, amount, kind:
-- earning|deduction}]: a bonus, overtime, an advance taken back) and a note.
create or replace function public.office_save_payslip(payslip_id uuid, extras jsonb, note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_slip public.office_payslips;
  v_extras jsonb;
  v_t record;
begin
  select * into v_slip from public.office_payslips s where s.id = office_save_payslip.payslip_id for update;
  if v_slip.id is null or not public.office_can(v_slip.organisation_id, 'office.payroll') then
    raise exception 'This payslip isn''t there any more.';
  end if;
  if v_slip.status = 'paid' then
    raise exception 'This payslip is paid. Undo the payment to change it.';
  end if;
  v_extras := public.office_pay_lines(office_save_payslip.extras, 'extra lines');
  if exists (select 1 from jsonb_array_elements(v_extras) x where coalesce(x ->> 'kind', '') not in ('earning', 'deduction')) then
    raise exception 'Say whether each extra line is paid or taken off.';
  end if;
  select * into v_t from public.office_payslip_totals(v_slip.earned_basic, v_slip.allowances, v_slip.deductions, v_extras);
  update public.office_payslips s
  set extras = v_extras, note = left(nullif(trim(coalesce(office_save_payslip.note, '')), ''), 300), gross = v_t.gross,
      total_deductions = v_t.total_deductions, net = v_t.net, updated_by = (select auth.uid())
  where s.id = v_slip.id;
end;
$$;

-- Pays draft payslips [payslip_ids] of [venue_id]'s organisation, from
-- [details]: paid_on, method (cash, mbob, bank, other), reference,
-- bank_account_id (the account it left, for mBoB or bank). Each goes into
-- Expenses (salaries) at the employee's branch, and so into the bank book.
-- How many were paid.
create or replace function public.office_pay_payslips(venue_id uuid, payslip_ids uuid[], details jsonb)
returns int
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(office_pay_payslips.details, '{}');
  v_org uuid := public.office_check(office_pay_payslips.venue_id, 'office.payroll');
  v_on date := coalesce(nullif(d ->> 'paid_on', '')::date, public.bhutan_today());
  v_method text := nullif(d ->> 'method', '');
  v_ref text := nullif(trim(coalesce(d ->> 'reference', '')), '');
  v_account uuid := nullif(d ->> 'bank_account_id', '')::uuid;
  v_slip public.office_payslips;
  v_expense uuid;
  v_count int := 0;
begin
  if v_on > public.bhutan_today() then
    raise exception 'Choose the day it was paid (today or before).';
  end if;
  if v_method is null or v_method not in ('cash', 'mbob', 'bank', 'other') then
    raise exception 'Choose how it was paid.';
  end if;
  if v_method not in ('mbob', 'bank') then
    v_account := null;
  elsif v_account is not null
        and not exists (select 1 from public.office_bank_accounts a where a.id = v_account and a.organisation_id = v_org and a.is_active) then
    raise exception 'Choose one of the organisation''s open bank accounts.';
  end if;
  for v_slip in
    select * from public.office_payslips s
    where s.id = any (office_pay_payslips.payslip_ids) and s.organisation_id = v_org and s.status = 'draft'
    order by s.full_name
    for update
  loop
    if v_slip.net < 1 then
      raise exception '%''s pay comes to Nu. %: nothing to pay.', v_slip.full_name, v_slip.net;
    end if;
    insert into public.gym_expenses (venue_id, spent_on, category, amount, method, paid_to, note, bank_account_id,
                                     created_by, updated_by)
    values (v_slip.venue_id, v_on, 'salaries', v_slip.net, v_method, left(v_slip.full_name, 100),
            'Salary for ' || to_char(v_slip.month, 'FMMonth YYYY') || coalesce(' · ' || v_ref, ''), v_account,
            (select auth.uid()), (select auth.uid()))
    returning id into v_expense;
    update public.office_payslips s
    set status = 'paid', paid_on = v_on, method = v_method, reference = v_ref, expense_id = v_expense,
        updated_by = (select auth.uid())
    where s.id = v_slip.id;
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;

-- Undoes a payslip's payment (paid by mistake): it is a draft again and its
-- expense is removed.
create or replace function public.office_unpay_payslip(payslip_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_slip public.office_payslips;
begin
  select * into v_slip from public.office_payslips s where s.id = office_unpay_payslip.payslip_id for update;
  if v_slip.id is null or not public.office_can(v_slip.organisation_id, 'office.payroll') then
    raise exception 'This payslip isn''t there any more.';
  end if;
  if v_slip.status <> 'paid' then
    raise exception 'This payslip isn''t paid.';
  end if;
  update public.office_payslips s
  set status = 'draft', paid_on = null, method = null, reference = null, expense_id = null, updated_by = (select auth.uid())
  where s.id = v_slip.id;
  if v_slip.expense_id is not null then
    delete from public.gym_expenses e where e.id = v_slip.expense_id;
  end if;
end;
$$;

-- Removes a draft payslip.
create or replace function public.office_delete_payslip(payslip_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_slip public.office_payslips;
begin
  select * into v_slip from public.office_payslips s where s.id = office_delete_payslip.payslip_id;
  if v_slip.id is null or not public.office_can(v_slip.organisation_id, 'office.payroll') then
    raise exception 'This payslip isn''t there any more.';
  end if;
  if v_slip.status = 'paid' then
    raise exception 'This payslip is paid. Undo the payment first.';
  end if;
  delete from public.office_payslips s where s.id = v_slip.id;
end;
$$;

-- ---------------------------------------------------------------------
-- Who may call what
-- ---------------------------------------------------------------------

revoke execute on function public.office_can(uuid, text), public.office_check(uuid, text), public.office_branch(uuid, text),
  public.office_route_account(uuid, text), public.office_pay_lines(jsonb, text),
  public.office_payslip_totals(int, jsonb, jsonb, jsonb) from public, anon;
grant execute on function public.office_can(uuid, text) to authenticated;
revoke execute on function public.office_check(uuid, text), public.office_branch(uuid, text),
  public.office_route_account(uuid, text) from authenticated;

revoke execute on function
  public.office_save_bank_account(uuid, uuid, jsonb), public.office_delete_bank_account(uuid),
  public.office_bank_balances(uuid), public.office_bank_book(uuid, date, date), public.office_unfiled_bank_lines(uuid),
  public.office_move_bank_line(uuid, text, uuid, uuid), public.office_save_bank_entry(uuid, uuid, jsonb),
  public.office_delete_bank_entry(uuid),
  public.office_save_asset(uuid, uuid, jsonb), public.office_delete_asset(uuid), public.office_record_asset_event(uuid, jsonb),
  public.office_save_employee(uuid, uuid, jsonb), public.office_delete_employee(uuid),
  public.office_mark_attendance(uuid, date, jsonb), public.office_prepare_payroll(uuid, date),
  public.office_save_payslip(uuid, jsonb, text), public.office_pay_payslips(uuid, uuid[], jsonb),
  public.office_unpay_payslip(uuid), public.office_delete_payslip(uuid)
  from public, anon;
grant execute on function
  public.office_save_bank_account(uuid, uuid, jsonb), public.office_delete_bank_account(uuid),
  public.office_bank_balances(uuid), public.office_bank_book(uuid, date, date), public.office_unfiled_bank_lines(uuid),
  public.office_move_bank_line(uuid, text, uuid, uuid), public.office_save_bank_entry(uuid, uuid, jsonb),
  public.office_delete_bank_entry(uuid),
  public.office_save_asset(uuid, uuid, jsonb), public.office_delete_asset(uuid), public.office_record_asset_event(uuid, jsonb),
  public.office_save_employee(uuid, uuid, jsonb), public.office_delete_employee(uuid),
  public.office_mark_attendance(uuid, date, jsonb), public.office_prepare_payroll(uuid, date),
  public.office_save_payslip(uuid, jsonb, text), public.office_pay_payslips(uuid, uuid[], jsonb),
  public.office_unpay_payslip(uuid), public.office_delete_payslip(uuid)
  to authenticated;
