-- =====================================================================
-- Payables: spending on credit, or split (part now, the rest by a date).
--   * gym_expenses.method takes 'credit' with due_on and who it is owed to.
--     It counts as spent on the day it was bought (as income on credit
--     does); until it is paid it is owed. Split
--     (payment_terms, 20261231000003): a line per method and one for what is
--     left on credit, sharing split_id. Typed in Expenses, or from
--     an asset bought or repaired in Office. Payroll, bank charges and the
--     Health Pro plan are paid in full, as before.
--   * settle_expense_credit(expense_id, method, reference): pays one off.
--     Into the bank book on the day it is paid, by how it is paid.
--   * gym_expenses.voucher_no: every expense's voucher number, 1, 2, 3...
--     per branch (what was there is numbered by its day).
--   * gym_payables(venue_id): every expense on credit, paid or not, for
--     whoever sees income (venue.income), as gym_receivables.
-- Otherwise as in 20261118000011, 20261224000001 and 20261228000001.
-- Safe to re-run.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Columns, and voucher numbers
-- ---------------------------------------------------------------------

alter table public.gym_expenses drop constraint if exists gym_expenses_method_check;
alter table public.gym_expenses add constraint gym_expenses_method_check check (method in ('cash', 'mbob', 'bank', 'other', 'credit'));
alter table public.gym_expenses add column if not exists due_on date;
alter table public.gym_expenses add column if not exists split_id uuid;
alter table public.gym_expenses add column if not exists credit_paid_at timestamptz;
alter table public.gym_expenses add column if not exists credit_paid_method text;
alter table public.gym_expenses add column if not exists credit_paid_reference text;
alter table public.gym_expenses add column if not exists credit_paid_by uuid
  constraint gym_expenses_credit_paid_by_fkey references public.profiles (id) on delete set null;
alter table public.gym_expenses add column if not exists voucher_no int check (voucher_no >= 1);
do $$ begin
  alter table public.gym_expenses add constraint gym_expenses_credit_valid check (
    (method = 'credit') = (due_on is not null)
    and ((credit_paid_at is null and credit_paid_method is null and credit_paid_reference is null)
         or (method = 'credit' and credit_paid_at is not null and credit_paid_method is not null
             and credit_paid_method in ('mbob', 'cash', 'bank', 'other') and coalesce(char_length(credit_paid_reference), 0) <= 100)));
exception when duplicate_object then null;
end $$;
create index if not exists gym_expenses_split on public.gym_expenses (split_id) where split_id is not null;

-- The numbers for what was there, without an entry in the activity log.
alter table public.gym_expenses disable trigger user;
with numbered as (
  select e.id, coalesce((select max(x.voucher_no) from public.gym_expenses x where x.venue_id = e.venue_id), 0)
               + row_number() over (partition by e.venue_id order by e.spent_on, e.created_at, e.id) as n
  from public.gym_expenses e where e.voucher_no is null
)
update public.gym_expenses e set voucher_no = numbered.n from numbered where numbered.id = e.id;
alter table public.gym_expenses enable trigger user;
create unique index if not exists gym_expenses_voucher on public.gym_expenses (venue_id, voucher_no);

-- The last number given at each branch: a removed expense's is not used again.
create table if not exists public.gym_voucher_numbers (
  venue_id uuid primary key references public.venues (id) on delete cascade,
  last_no  int not null
);
alter table public.gym_voucher_numbers enable row level security;
revoke all on public.gym_voucher_numbers from anon, authenticated;
insert into public.gym_voucher_numbers as n (venue_id, last_no)
select e.venue_id, max(e.voucher_no) from public.gym_expenses e group by e.venue_id
on conflict (venue_id) do update set last_no = greatest(n.last_no, excluded.last_no);

create or replace function public.gym_expenses_give_voucher_no()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.gym_voucher_numbers as n (venue_id, last_no) values (new.venue_id, 1)
  on conflict (venue_id) do update set last_no = n.last_no + 1
  returning n.last_no into new.voucher_no;
  return new;
end;
$$;
revoke execute on function public.gym_expenses_give_voucher_no() from public, anon, authenticated;
drop trigger if exists gym_expenses_voucher_no on public.gym_expenses;
create trigger gym_expenses_voucher_no before insert on public.gym_expenses
  for each row execute function public.gym_expenses_give_voucher_no();

-- ---------------------------------------------------------------------
-- 2. Spending, all of it paid, on credit, or split
-- ---------------------------------------------------------------------

-- Adds an expense the caller has already checked; [method] and
-- [credit] as payment_terms takes them. The id of its line; of a split's, the
-- one on credit, or else the largest.
create or replace function public.expense_add(venue uuid, spent_on date, category text, amount int, method text, paid_to text,
                                              note text, credit jsonb, source text, source_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_me uuid := (select auth.uid());
  v_terms jsonb;
  v_part jsonb;
  v_part_id uuid;
  v_split uuid;
  v_id uuid;
begin
  v_terms := public.payment_terms(expense_add.amount, expense_add.method, expense_add.credit);
  if v_terms ->> 'method' = 'credit' and nullif(trim(coalesce(expense_add.paid_to, '')), '') is null then
    raise exception 'Say who is to be paid: a payable needs who it is owed to.';
  end if;
  if jsonb_array_length(v_terms -> 'paid') > 0 then
    v_split := gen_random_uuid();
  end if;
  for v_part in select * from jsonb_array_elements(v_terms -> 'paid') loop
    insert into public.gym_expenses (venue_id, spent_on, category, amount, method, paid_to, note, source, source_id, split_id,
                                     created_by, updated_by)
    values (expense_add.venue, expense_add.spent_on, expense_add.category, (v_part ->> 'amount')::int, v_part ->> 'method',
            expense_add.paid_to, nullif(left(concat_ws(' · ', expense_add.note, 'Ref. ' || (v_part ->> 'reference')), 500), ''),
            expense_add.source, expense_add.source_id, v_split, v_me, v_me)
    returning id into v_part_id;
    v_id := coalesce(v_id, v_part_id);
  end loop;
  if v_terms ->> 'method' = 'split' then
    return v_id;
  end if;
  insert into public.gym_expenses (venue_id, spent_on, category, amount, method, paid_to, note, source, source_id, split_id, due_on,
                                   created_by, updated_by)
  values (expense_add.venue, expense_add.spent_on, expense_add.category, expense_add.amount - (v_terms ->> 'paid_now')::int,
          v_terms ->> 'method', expense_add.paid_to,
          nullif(left(concat_ws(' · ', expense_add.note, 'Ref. ' || (v_terms ->> 'reference')), 500), ''), expense_add.source,
          expense_add.source_id, v_split, (v_terms ->> 'due_on')::date, v_me, v_me)
  returning id into v_id;
  return v_id;
end;
$$;
revoke execute on function public.expense_add(uuid, date, text, int, text, text, text, jsonb, text, uuid) from public, anon, authenticated;

create or replace function public.gym_save_expense(venue_id uuid, expense_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(gym_save_expense.details, '{}');
  v_venue uuid := gym_save_expense.venue_id;
  v_on date := nullif(d ->> 'spent_on', '')::date;
  v_category text := nullif(d ->> 'category', '');
  v_amount int := nullif(d ->> 'amount', '')::int;
  v_method text := coalesce(nullif(d ->> 'method', ''), 'cash');
  v_paid_to text := nullif(trim(coalesce(d ->> 'paid_to', '')), '');
  v_note text := nullif(trim(coalesce(d ->> 'note', '')), '');
  v_old public.gym_expenses;
  v_due date;
begin
  if not public.has_venue_permission(v_venue, 'venue.income') then
    raise exception 'Only those who see the gym''s income can record its expenses.';
  end if;
  if gym_save_expense.expense_id is not null then
    select * into v_old from public.gym_expenses e where e.id = gym_save_expense.expense_id and e.venue_id = v_venue;
    if v_old.id is null then
      raise exception 'This expense isn''t there any more.';
    end if;
    if public.gym_expense_kept_by(v_old.source) is not null then
      raise exception '%', public.gym_expense_kept_by(v_old.source);
    end if;
  end if;
  if v_on is null or v_on > public.bhutan_today() or v_on < date '2000-01-01' then
    raise exception 'Choose the day it was spent (today or before).';
  end if;
  if v_category is null or v_category not in ('rent', 'salaries', 'equipment', 'maintenance', 'utilities', 'supplies',
                                              'marketing', 'bank_charges', 'fees', 'other') then
    raise exception 'Choose what it was for.';
  end if;
  if v_amount is null or v_amount not between 1 and 10000000 then
    raise exception 'Enter the amount spent.';
  end if;
  if v_method not in ('cash', 'mbob', 'bank', 'other', 'credit', 'split') then
    raise exception 'Choose how it was paid.';
  end if;
  if char_length(v_paid_to) > 100 then
    raise exception 'Keep who it was paid to under 100 characters.';
  end if;
  if char_length(v_note) > 500 then
    raise exception 'Keep the note under 500 characters.';
  end if;

  if gym_save_expense.expense_id is null then
    return public.expense_add(v_venue, v_on, v_category, v_amount, v_method, v_paid_to, v_note, d -> 'credit', null, null);
  end if;
  -- A credit already paid keeps its amount and how; the rest can be put right.
  if v_old.credit_paid_at is not null and (v_amount <> v_old.amount or v_method <> 'credit') then
    raise exception 'This was on credit and is paid: its amount can''t change. Remove it and add it again if it is wrong.';
  end if;
  if v_method = 'split' then
    raise exception 'To split it, remove this expense and add it again.';
  end if;
  if v_method = 'credit' then
    if v_paid_to is null then
      raise exception 'Say who is to be paid: a payable needs who it is owed to.';
    end if;
    v_due := v_old.due_on;
    if v_old.credit_paid_at is null and (v_due is null or (d -> 'credit' ->> 'due_on') is distinct from v_due::text) then
      v_due := (public.credit_terms(v_amount, (d -> 'credit') - 'paid_now') ->> 'due_on')::date;
    end if;
  end if;
  update public.gym_expenses e
     set spent_on = v_on, category = v_category, amount = v_amount, method = v_method, paid_to = v_paid_to, note = v_note,
         due_on = v_due, updated_by = (select auth.uid())
   where e.id = gym_save_expense.expense_id;
  return gym_save_expense.expense_id;
end;
$$;

-- A split goes whole: both its lines.
create or replace function public.gym_delete_expense(expense_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old public.gym_expenses;
begin
  select * into v_old from public.gym_expenses e where e.id = gym_delete_expense.expense_id;
  if v_old.id is null then
    raise exception 'This expense isn''t there any more.';
  end if;
  if not public.has_venue_permission(v_old.venue_id, 'venue.income') then
    raise exception 'Only those who see the gym''s income can record its expenses.';
  end if;
  if public.gym_expense_kept_by(v_old.source) is not null then
    raise exception '%', public.gym_expense_kept_by(v_old.source);
  end if;
  delete from public.gym_expenses e where e.id = v_old.id or e.split_id = v_old.split_id;
end;
$$;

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
  v_method text := coalesce(nullif(d ->> 'method', ''), 'cash');
  v_asset public.office_assets;
  v_total bigint;
  v_expense uuid;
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

  if coalesce((d ->> 'record_expense')::boolean, false) then
    select * into v_asset from public.office_assets a where a.id = v_id;
    if v_asset.expense_id is null then
      if v_asset.split_from is not null then
        raise exception 'This is part of a set: its cost went into Expenses with the set.';
      end if;
      v_total := v_asset.unit_cost::bigint * v_asset.quantity;
      if v_total < 1 then
        raise exception 'Give the cost of one to add it to Expenses.';
      end if;
      if v_total > 10000000 then
        raise exception 'Expenses take up to Nu. 10,000,000 a line: leave this out of Expenses, or add it there in parts.';
      end if;
      if v_method not in ('cash', 'mbob', 'bank', 'other', 'credit', 'split') then
        raise exception 'Choose how it was paid.';
      end if;
      v_expense := public.expense_add(v_asset.venue_id, coalesce(v_asset.bought_on, public.bhutan_today()), 'equipment', v_total::int,
        v_method, left(v_asset.supplier, 100),
        left('Bought: ' || case when v_asset.quantity > 1 then v_asset.quantity || ' × ' else '' end || v_asset.name, 500),
        d -> 'credit', 'asset', v_asset.id);
      update public.office_assets a set expense_id = v_expense where a.id = v_id;
    end if;
  end if;
  return v_id;
end;
$$;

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
    if v_method not in ('cash', 'mbob', 'bank', 'other', 'credit', 'split') then
      raise exception 'Choose how it was paid.';
    end if;
    v_expense := public.expense_add(v_asset.venue_id, v_on, 'maintenance', v_amount, v_method, v_done_by,
      left(concat_ws(': ', case v_kind when 'repair' then 'Repair of ' else 'Maintenance of ' end || v_asset.name, v_note), 500),
      d -> 'credit', 'maintenance', v_target);
  end if;

  insert into public.office_asset_events (asset_id, organisation_id, venue_id, happened_on, kind, quantity, amount, done_by, note,
                                          status_after, expense_id, created_by)
  values (v_target, v_asset.organisation_id, v_asset.venue_id, v_on, v_kind, v_quantity, v_amount, v_done_by, v_note,
          v_after, v_expense, (select auth.uid()))
  returning id into v_id;
  return v_id;
end;
$$;

-- Pays [expense_id] (on credit, not yet paid) today, by [method] (cash,
-- bank or other) with [reference].
create or replace function public.settle_expense_credit(expense_id uuid, method text, reference text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_old public.gym_expenses;
  v_method text := nullif(trim(coalesce(settle_expense_credit.method, '')), '');
  v_reference text := nullif(trim(coalesce(settle_expense_credit.reference, '')), '');
begin
  select * into v_old from public.gym_expenses e where e.id = settle_expense_credit.expense_id for update;
  if v_old.id is null or not public.has_venue_permission(v_old.venue_id, 'venue.income') then
    raise exception 'This expense isn''t there any more.';
  end if;
  if v_old.method <> 'credit' then
    raise exception 'This wasn''t on credit.';
  end if;
  if v_old.credit_paid_at is not null then
    raise exception 'This was already paid.';
  end if;
  if v_method is null or v_method not in ('mbob', 'cash', 'bank', 'other') then
    raise exception 'Choose how it was paid.';
  end if;
  if char_length(v_reference) > 100 then
    raise exception 'Keep the reference under 100 characters.';
  end if;
  update public.gym_expenses e
     set credit_paid_at = now(), credit_paid_method = v_method, credit_paid_reference = v_reference,
         credit_paid_by = (select auth.uid()), updated_by = (select auth.uid())
   where e.id = v_old.id;
end;
$$;
revoke execute on function public.settle_expense_credit(uuid, text, text) from public, anon;
grant execute on function public.settle_expense_credit(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------------
-- 3. The payables report
-- ---------------------------------------------------------------------

-- Every expense on credit at the organisation's branches where the caller
-- sees income; one payee is one client_key, by name.
create or replace function public.gym_payables(venue_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
begin
  if not public.has_venue_permission(gym_payables.venue_id, 'venue.income') then
    raise exception 'Your role here doesn''t include payments and income.';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'payment_id', e.id, 'venue_id', e.venue_id, 'branch', v.name, 'module_key', 'expense',
             'client_key', 'name:' || lower(regexp_replace(trim(e.paid_to), '\s+', ' ', 'g')), 'name', trim(e.paid_to),
             'what', upper(left(public.gym_expense_label(e.category), 1)) || substr(public.gym_expense_label(e.category), 2),
             'receipt_no', e.voucher_no, 'sold_at', (e.spent_on::timestamp at time zone 'Asia/Thimphu'), 'amount', e.amount,
             'total', e.amount + coalesce((select sum(o.amount) from public.gym_expenses o
                                           where o.split_id = e.split_id and o.id <> e.id), 0),
             'due_on', e.due_on, 'note', e.note, 'paid_at', e.credit_paid_at, 'paid_method', e.credit_paid_method,
             'paid_reference', e.credit_paid_reference) order by e.spent_on desc, e.created_at desc)
    from public.gym_expenses e
    join public.venues v on v.id = e.venue_id
    where e.method = 'credit'
      and e.venue_id = any (public.organisation_branches(gym_payables.venue_id))
      and public.has_venue_permission(e.venue_id, 'venue.income')), '[]'::jsonb);
end;
$$;
revoke execute on function public.gym_payables(uuid) from public, anon;
grant execute on function public.gym_payables(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- 4. The bank book: a payable goes in when it is paid
-- ---------------------------------------------------------------------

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
  select e.id, 'expense', e.category,
         case when e.method = 'credit' then (e.credit_paid_at at time zone 'Asia/Thimphu')::date else e.spent_on end,
         case when e.method = 'credit' then e.credit_paid_at else e.created_at end,
         concat_ws(' · ', upper(left(public.gym_expense_label(e.category), 1)) || substr(public.gym_expense_label(e.category), 2),
                   nullif(trim(e.paid_to), ''), nullif(trim(e.note), ''), case when e.method = 'credit' then 'credit paid' end),
         e.credit_paid_reference, null, v.name, 0::bigint, e.amount::bigint, null::uuid
  from public.gym_expenses e
  join public.venues v on v.id = e.venue_id
  where e.bank_account_id = account and e.source is distinct from 'bank'
    and (e.method <> 'credit' or e.credit_paid_at is not null)
  union all
  select x.id, 'entry', x.kind, x.entry_on, x.created_at,
         coalesce(nullif(trim(x.description), ''), public.office_entry_label(x.kind)), x.reference, null, null,
         case when x.kind in ('deposit', 'interest', 'transfer_in', 'money_in') then x.amount::bigint else 0::bigint end,
         case when x.kind in ('withdrawal', 'charges', 'transfer_out', 'money_out') then x.amount::bigint else 0::bigint end,
         x.transfer_id
  from public.office_bank_entries x
  where x.account_id = account;
$$;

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
      and (case when e.method = 'credit' then e.credit_paid_method else e.method end) in ('mbob', 'bank') and e.source is distinct from 'bank';
  else
    raise exception 'Only payments and expenses move between accounts; change an entry instead.';
  end if;
  get diagnostics v_found = row_count;
  if v_found = 0 then
    raise exception 'This line isn''t there any more, or it wasn''t by mBoB or bank.';
  end if;
end;
$$;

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
    where e.bank_account_id is null and (case when e.method = 'credit' then e.credit_paid_method else e.method end) = v_how
      and e.venue_id in (select v.id from public.venues v where v.organisation_id = org);
  end loop;
end;
$$;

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
                where e.bank_account_id is null and (case when e.method = 'credit' then e.credit_paid_method else e.method end) in ('mbob', 'bank')
                  and e.venue_id in (select v.id from public.venues v where v.organisation_id = v_org)));
end;
$$;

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
      select e.id, 'expense',
             case when e.method = 'credit' then (e.credit_paid_at at time zone 'Asia/Thimphu')::date else e.spent_on end,
             case when e.method = 'credit' then e.credit_paid_at else e.created_at end, (case when e.method = 'credit' then e.credit_paid_method else e.method end),
             concat_ws(' · ', upper(left(public.gym_expense_label(e.category), 1)) || substr(public.gym_expense_label(e.category), 2),
                       nullif(trim(e.paid_to), '')),
             null, null, v.name, 0::bigint, e.amount::bigint
      from public.gym_expenses e
      join public.venues v on v.id = e.venue_id
      where v.organisation_id = v_org and e.bank_account_id is null
        and (case when e.method = 'credit' then e.credit_paid_method else e.method end) in ('mbob', 'bank')
      order by 3 desc
      limit 500
    ) u), '[]'::jsonb);
end;
$$;

-- ---------------------------------------------------------------------
-- 5. The activity log
-- ---------------------------------------------------------------------

create or replace function public.gym_audit_expenses()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_changes text[];
  v_how text;
begin
  if tg_op = 'INSERT' then
    v_how := case new.method when 'mbob' then 'mBoB' when 'cash' then 'cash' when 'bank' then 'bank transfer'
                             when 'credit' then public.gym_audit_nu(new.amount) || ' on credit, to pay by ' || public.gym_audit_day(new.due_on)
                             else 'other' end;
    perform public.gym_audit(new.venue_id, 'expense.added',
                             'Spent ' || public.gym_audit_nu(new.amount) || ' on ' || public.gym_expense_label(new.category),
                             concat_ws(' · ', public.gym_audit_day(new.spent_on), 'paid to ' || new.paid_to, v_how, new.note),
                             null, null, new.amount);
  elsif tg_op = 'DELETE' then
    perform public.gym_audit(old.venue_id, 'expense.removed', 'Removed an expense of ' || public.gym_audit_nu(old.amount),
                             public.gym_expense_label(old.category) || ', ' || public.gym_audit_day(old.spent_on),
                             null, null, old.amount);
  elsif new.credit_paid_at is not null and old.credit_paid_at is null then
    perform public.gym_audit(new.venue_id, 'expense.credit_paid',
                             'Paid ' || public.gym_audit_nu(new.amount) || ' to ' || coalesce(new.paid_to, 'a supplier') || ' (payable paid)',
                             concat_ws(' · ', case new.credit_paid_method when 'cash' then 'cash' when 'other' then 'other' else 'bank transfer' end,
                                       new.credit_paid_reference, 'voucher ' || new.voucher_no), null, null, new.amount);
  else
    v_changes := array_remove(array[
      case when new.amount <> old.amount then 'amount ' || public.gym_audit_nu(old.amount) || ' to ' || public.gym_audit_nu(new.amount) end,
      case when new.category <> old.category then 'for ' || public.gym_expense_label(new.category) || ', not '
                                                  || public.gym_expense_label(old.category) end,
      case when new.spent_on <> old.spent_on then 'day ' || public.gym_audit_day(old.spent_on) || ' to ' || public.gym_audit_day(new.spent_on) end,
      case when new.method <> old.method then 'how it was paid' end,
      case when new.due_on is distinct from old.due_on then 'the day it is due' end,
      case when new.paid_to is distinct from old.paid_to then 'who it was paid to' end,
      case when new.note is distinct from old.note then 'note' end
    ], null);
    if cardinality(v_changes) > 0 then
      perform public.gym_audit(new.venue_id, 'expense.changed',
                               'Changed an expense of ' || public.gym_audit_nu(new.amount) || ' (' || public.gym_expense_label(new.category) || ')',
                               array_to_string(v_changes, ' · '), null, null, new.amount);
    end if;
  end if;
  return null;
end;
$$;
