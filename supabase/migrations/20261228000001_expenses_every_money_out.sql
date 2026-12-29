-- Every bit of money that leaves an organisation is in Expenses (Expenses &
-- profit), not only what is typed there. Before, a paid payslip (its net pay)
-- and asset maintenance (when ticked) went in; now also:
--   * what each paid payslip withholds (provident fund, TDS, GIS...: paid over
--     to the authorities), a second Salaries line;
--   * bank charges in the bank book, always; "Other money out" when it was
--     spending (the owner says on what);
--   * an asset's purchase, when "Add to Expenses" is on (and so the bank book
--     too, when paid by mBoB or bank);
--   * what the organisation pays Health Pro for its plan (voided: gone).
-- Each line says where it came from (gym_expenses.source, source_id) and is
-- changed there: lines from Payroll, the bank book and Health Pro can't be
-- changed or removed in Expenses. Money of the whole organisation (the bank
-- book, Health Pro) goes into its main branch's Expenses: the first branch
-- that runs the membership module (else the first). Safe to re-run.

-- ---------------------------------------------------------------------
-- 1. Expenses: two more kinds, and where a line came from
-- ---------------------------------------------------------------------

alter table public.gym_expenses drop constraint if exists gym_expenses_category_check;
alter table public.gym_expenses add constraint gym_expenses_category_check
  check (category in ('rent', 'salaries', 'equipment', 'maintenance', 'utilities', 'supplies', 'marketing', 'bank_charges',
                      'fees', 'other'));

-- Null: typed in Expenses. 'payroll' (source_id: the payslip), 'maintenance'
-- and 'asset' (the asset), 'bank' (the bank book entry), 'health_pro' (the
-- subscription payment).
alter table public.gym_expenses add column if not exists source text
  constraint gym_expenses_source_check check (source in ('payroll', 'maintenance', 'asset', 'bank', 'health_pro'));
alter table public.gym_expenses add column if not exists source_id uuid;
create index if not exists gym_expenses_source on public.gym_expenses (source, source_id) where source is not null;

-- 'rent' -> 'rent', 'utilities' -> 'electricity, water and internet'.
create or replace function public.gym_expense_label(category text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case category
    when 'utilities' then 'electricity, water and internet'
    when 'supplies' then 'supplies'
    when 'bank_charges' then 'bank charges'
    when 'fees' then 'fees and subscriptions'
    when 'other' then 'something else'
    else category
  end
$$;

-- Why a line from [source] can't be changed in Expenses; null when it can.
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
  end
$$;

-- As in 20261118000011, with bank charges and fees, and lines kept by where
-- they came from refused.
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
  v_id uuid;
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
  if v_method not in ('cash', 'mbob', 'bank', 'other') then
    raise exception 'Choose how it was paid.';
  end if;
  if char_length(v_paid_to) > 100 then
    raise exception 'Keep who it was paid to under 100 characters.';
  end if;
  if char_length(v_note) > 500 then
    raise exception 'Keep the note under 500 characters.';
  end if;

  if gym_save_expense.expense_id is null then
    insert into public.gym_expenses (venue_id, spent_on, category, amount, method, paid_to, note, created_by, updated_by)
    values (v_venue, v_on, v_category, v_amount, v_method, v_paid_to, v_note, (select auth.uid()), (select auth.uid()))
    returning id into v_id;
    return v_id;
  end if;
  update public.gym_expenses e
     set spent_on = v_on, category = v_category, amount = v_amount, method = v_method, paid_to = v_paid_to, note = v_note,
         updated_by = (select auth.uid())
   where e.id = gym_save_expense.expense_id;
  return gym_save_expense.expense_id;
end;
$$;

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
  delete from public.gym_expenses e where e.id = gym_delete_expense.expense_id;
end;
$$;

-- [org]'s main branch, where money of the whole organisation is spent: the
-- first that runs the membership module (it has Expenses), else the first.
create or replace function public.organisation_main_branch(org uuid)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select v.id from public.venues v
  where v.organisation_id = org
  order by (v.module_key = 'gym_membership') desc nulls last, v.created_at, v.id
  limit 1;
$$;
revoke execute on function public.organisation_main_branch(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 2. Payroll: the net pay and what was withheld
-- ---------------------------------------------------------------------

-- What [slip] withholds (its deductions: provident fund, TDS, GIS...; not an
-- extra taken off, such as an advance paid back): how much, and in words.
create or replace function public.office_withheld(slip public.office_payslips)
returns table (amount int, words text)
language sql
stable
set search_path = ''
as $$
  select coalesce(sum((x.line ->> 'amount')::int), 0)::int,
         string_agg((x.line ->> 'name') || ' ' || public.gym_audit_nu((x.line ->> 'amount')::int), ', ' order by x.n)
  from jsonb_array_elements(slip.deductions) with ordinality x (line, n)
  where (x.line ->> 'amount')::int > 0;
$$;
revoke execute on function public.office_withheld(public.office_payslips) from public, anon, authenticated;

-- [slip]'s withheld line in Expenses (Salaries, not through any bank: it is
-- paid over later), when it withholds anything.
create or replace function public.office_expense_withheld(slip public.office_payslips)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_w record;
begin
  select * into v_w from public.office_withheld(slip);
  if v_w.amount < 1 then
    return;
  end if;
  insert into public.gym_expenses (venue_id, spent_on, category, amount, method, paid_to, note, source, source_id,
                                   created_by, updated_by)
  values (slip.venue_id, slip.paid_on, 'salaries', least(v_w.amount, 10000000), 'other', left(slip.full_name, 100),
          left('Withheld from the salary for ' || to_char(slip.month, 'FMMonth YYYY') || ', to pay over: ' || v_w.words, 500),
          'payroll', slip.id, (select auth.uid()), (select auth.uid()));
end;
$$;
revoke execute on function public.office_expense_withheld(public.office_payslips) from public, anon, authenticated;

-- As in 20261224000001; what each payslip withholds goes in too.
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
    insert into public.gym_expenses (venue_id, spent_on, category, amount, method, paid_to, note, bank_account_id, source, source_id,
                                     created_by, updated_by)
    values (v_slip.venue_id, v_on, 'salaries', v_slip.net, v_method, left(v_slip.full_name, 100),
            'Salary for ' || to_char(v_slip.month, 'FMMonth YYYY') || coalesce(' · ' || v_ref, ''), v_account, 'payroll', v_slip.id,
            (select auth.uid()), (select auth.uid()))
    returning id into v_expense;
    update public.office_payslips s
    set status = 'paid', paid_on = v_on, method = v_method, reference = v_ref, expense_id = v_expense,
        updated_by = (select auth.uid())
    where s.id = v_slip.id
    returning * into v_slip;
    perform public.office_expense_withheld(v_slip);
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;

-- As in 20261224000001: a draft again, and both its lines leave Expenses.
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
  delete from public.gym_expenses e where e.id = v_slip.expense_id or (e.source = 'payroll' and e.source_id = v_slip.id);
end;
$$;

-- ---------------------------------------------------------------------
-- 3. Bank book: bank charges always, other money out when it was spending
-- ---------------------------------------------------------------------

-- Keeps [entry]'s line in Expenses in step with it: bank charges are one;
-- other money out is one when [category] (what it was spent on) is given;
-- anything else has none. Out of its account (method bank), at the main
-- branch.
create or replace function public.office_entry_expense(entry uuid, category text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  x public.office_bank_entries;
  v_acc public.office_bank_accounts;
  v_category text;
  v_note text;
  v_expense uuid;
begin
  select * into x from public.office_bank_entries e where e.id = entry;
  v_category := case x.kind when 'charges' then 'bank_charges' when 'money_out' then nullif(category, '') end;
  select e.id into v_expense from public.gym_expenses e where e.source = 'bank' and e.source_id = entry;
  if x.id is null or v_category is null then
    delete from public.gym_expenses e where e.source = 'bank' and e.source_id = entry;
    return;
  end if;
  if v_category not in ('rent', 'salaries', 'equipment', 'maintenance', 'utilities', 'supplies', 'marketing', 'bank_charges',
                        'fees', 'other') then
    raise exception 'Choose what it was spent on.';
  end if;
  if x.amount > 10000000 then
    raise exception 'Expenses take up to Nu. 10,000,000 a line: leave this out of Expenses, or split it.';
  end if;
  select * into v_acc from public.office_bank_accounts a where a.id = x.account_id;
  v_note := left(concat_ws(' · ', coalesce(nullif(trim(x.description), ''), public.office_entry_label(x.kind)),
                           v_acc.account_name || ' ' || right(v_acc.account_number, 4), x.reference), 500);
  if v_expense is null then
    insert into public.gym_expenses (venue_id, spent_on, category, amount, method, note, bank_account_id, source, source_id,
                                     created_by, updated_by)
    values (public.organisation_main_branch(x.organisation_id), x.entry_on, v_category, x.amount, 'bank', v_note, x.account_id,
            'bank', x.id, coalesce((select auth.uid()), x.created_by), coalesce((select auth.uid()), x.created_by));
  else
    update public.gym_expenses e
    set spent_on = x.entry_on, category = v_category, amount = x.amount, method = 'bank', note = v_note,
        bank_account_id = x.account_id, updated_by = (select auth.uid())
    where e.id = v_expense;
  end if;
end;
$$;
revoke execute on function public.office_entry_expense(uuid, text) from public, anon, authenticated;

-- Every line of [account]'s book, as in 20261224000001; an entry's line in
-- Expenses shows once (as the entry), not twice.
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
  where e.bank_account_id = account and e.source is distinct from 'bank'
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

-- [account_id]'s book, as in 20261224000001; an entry in Expenses says what
-- it was spent on (expense_category).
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
                                                     where e.source = 'bank' and e.source_id = l.id limit 1) end)
                                        order by l.on_day, l.at, l.id)
                       from public.office_bank_lines(v_acc.id) l
                       where l.on_day >= v_from and l.on_day <= to_on), '[]'::jsonb));
end;
$$;

-- As in 20261224000001; an entry's line in Expenses moves with the entry.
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
      and e.method in ('mbob', 'bank') and e.source is distinct from 'bank';
  else
    raise exception 'Only payments and expenses move between accounts; change an entry instead.';
  end if;
  get diagnostics v_found = row_count;
  if v_found = 0 then
    raise exception 'This line isn''t there any more, or it wasn''t by mBoB or bank.';
  end if;
end;
$$;

-- As in 20261224000001, and [details].expense_category: what other money out
-- was spent on (into Expenses), or none. Bank charges always go in.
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
  perform public.office_entry_expense(v_id, d ->> 'expense_category');
  return v_id;
end;
$$;

-- Removes an entry (both sides of a transfer) and its line in Expenses.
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
    delete from public.gym_expenses e where e.source = 'bank' and e.source_id = v_old.id;
    delete from public.office_bank_entries x where x.id = v_old.id;
  end if;
end;
$$;

-- ---------------------------------------------------------------------
-- 4. Assets: what one cost, into Expenses
-- ---------------------------------------------------------------------

-- Its purchase in Expenses (Equipment), once added there.
alter table public.office_assets add column if not exists expense_id uuid
  constraint office_assets_expense_id_fkey references public.gym_expenses (id) on delete set null;

-- As in 20261224000001, and [details].record_expense with method: what it
-- cost (each × how many) goes into Expenses as equipment at its branch, on
-- the day it was bought (today if not given), once. Not for part of a set
-- split off (its cost went in with the set). Changed in Expenses afterwards.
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
      if v_method not in ('cash', 'mbob', 'bank', 'other') then
        raise exception 'Choose how it was paid.';
      end if;
      insert into public.gym_expenses (venue_id, spent_on, category, amount, method, paid_to, note, source, source_id,
                                       created_by, updated_by)
      values (v_asset.venue_id, coalesce(v_asset.bought_on, public.bhutan_today()), 'equipment', v_total, v_method,
              left(v_asset.supplier, 100),
              left('Bought: ' || case when v_asset.quantity > 1 then v_asset.quantity || ' × ' else '' end || v_asset.name, 500),
              'asset', v_asset.id, (select auth.uid()), (select auth.uid()))
      returning id into v_expense;
      update public.office_assets a set expense_id = v_expense where a.id = v_id;
    end if;
  end if;
  return v_id;
end;
$$;

-- Maintenance or a repair put into Expenses says it came from the asset.
create or replace function public.office_asset_event_expense()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.expense_id is not null then
    update public.gym_expenses e set source = 'maintenance', source_id = new.asset_id
    where e.id = new.expense_id and e.source is null;
  end if;
  return null;
end;
$$;
revoke execute on function public.office_asset_event_expense() from public, anon, authenticated;
drop trigger if exists office_asset_events_expense on public.office_asset_events;
create trigger office_asset_events_expense after insert on public.office_asset_events
  for each row execute function public.office_asset_event_expense();

-- ---------------------------------------------------------------------
-- 5. What the organisation pays Health Pro for its plan
-- ---------------------------------------------------------------------

-- A subscription payment recorded (by the Health Pro team) is in the
-- organisation's Expenses (Fees & subscriptions, paid to Health Pro) at its
-- main branch; voided, it goes.
create or replace function public.subscription_payment_expense()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_branch uuid;
begin
  if new.voided_at is not null or new.organisation_id is null then
    delete from public.gym_expenses e where e.source = 'health_pro' and e.source_id = new.id;
    return null;
  end if;
  if exists (select 1 from public.gym_expenses e where e.source = 'health_pro' and e.source_id = new.id) then
    return null;
  end if;
  v_branch := public.organisation_main_branch(new.organisation_id);
  if v_branch is null then
    return null;
  end if;
  insert into public.gym_expenses (venue_id, spent_on, category, amount, method, paid_to, note, source, source_id,
                                   created_by, updated_by)
  values (v_branch, new.paid_on, 'fees', least(greatest(round(new.amount)::int, 1), 10000000), new.method, 'Health Pro',
          left(concat_ws(' · ', coalesce('Health Pro plan: ' || new.plan_name, 'Health Pro plan'),
                         'HP-' || lpad(new.receipt_no::text, 4, '0'), new.reference), 500),
          'health_pro', new.id, (select auth.uid()), (select auth.uid()));
  return null;
end;
$$;
revoke execute on function public.subscription_payment_expense() from public, anon, authenticated;
drop trigger if exists subscription_payments_expense on public.subscription_payments;
create trigger subscription_payments_expense after insert or update of voided_at on public.subscription_payments
  for each row execute function public.subscription_payment_expense();

-- ---------------------------------------------------------------------
-- 6. What was already there
-- ---------------------------------------------------------------------

-- Where the lines from Payroll and Assets came from.
update public.gym_expenses e set source = 'payroll', source_id = s.id
from public.office_payslips s where s.expense_id = e.id and e.source is null;
update public.gym_expenses e set source = 'maintenance', source_id = v.asset_id
from public.office_asset_events v where v.expense_id = e.id and e.source is null;

-- What paid payslips withheld.
do $$
declare
  s public.office_payslips;
begin
  for s in
    select * from public.office_payslips p
    where p.status = 'paid'
      and not exists (select 1 from public.gym_expenses e
                      where e.source = 'payroll' and e.source_id = p.id and e.id is distinct from p.expense_id)
  loop
    perform public.office_expense_withheld(s);
  end loop;
end;
$$;

-- Bank charges already in the bank book.
do $$
declare
  x public.office_bank_entries;
begin
  for x in
    select * from public.office_bank_entries e
    where e.kind = 'charges' and e.amount <= 10000000
      and not exists (select 1 from public.gym_expenses g where g.source = 'bank' and g.source_id = e.id)
  loop
    perform public.office_entry_expense(x.id, null);
  end loop;
end;
$$;

-- Health Pro plans already paid.
insert into public.gym_expenses (venue_id, spent_on, category, amount, method, paid_to, note, source, source_id)
select public.organisation_main_branch(p.organisation_id), p.paid_on, 'fees', least(greatest(round(p.amount)::int, 1), 10000000),
       p.method, 'Health Pro',
       left(concat_ws(' · ', coalesce('Health Pro plan: ' || p.plan_name, 'Health Pro plan'),
                      'HP-' || lpad(p.receipt_no::text, 4, '0'), p.reference), 500),
       'health_pro', p.id
from public.subscription_payments p
where p.voided_at is null and p.organisation_id is not null
  and public.organisation_main_branch(p.organisation_id) is not null
  and not exists (select 1 from public.gym_expenses e where e.source = 'health_pro' and e.source_id = p.id);
