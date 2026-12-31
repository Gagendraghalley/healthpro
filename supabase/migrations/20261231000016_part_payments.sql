-- =====================================================================
-- A credit paid off bit by bit: someone who owes Nu. 1,000 pays 500 today and
-- the rest later, as many times as it takes. Receivables and payables both.
--
--   * settle_credit and settle_expense_credit take an amount (none: all that
--     is owed). Less than what is owed becomes a paid credit of its own
--     (part_of the one it came off), with its own receipt or voucher number,
--     method, reference and bank account; the rest stays owed, due the same
--     day. Together they are still what was sold on credit, so income, the
--     bank book, the cash book and the accounts need nothing new.
--   * payments.part_paid, gym_expenses.part_paid: what has come off so far.
--   * sales.credit_parts: the same for a counter sale, for its receipt, and
--     which cash drawer each part went into.
--   * The two reports say what was paid since, and their lines still add up.
--
-- Safe to re-run.
-- =====================================================================

alter table public.payments add column if not exists part_of uuid;
alter table public.payments add column if not exists part_paid int not null default 0 check (part_paid >= 0);
alter table public.gym_expenses add column if not exists part_of uuid;
alter table public.gym_expenses add column if not exists part_paid int not null default 0 check (part_paid >= 0);
alter table public.sales add column if not exists credit_parts jsonb not null default '[]';
create index if not exists payments_part_of on public.payments (part_of) where part_of is not null;
create index if not exists gym_expenses_part_of on public.gym_expenses (part_of) where part_of is not null;
create index if not exists sales_with_credit_parts on public.sales (venue_id) where credit_parts <> '[]';

-- ---------------------------------------------------------------------
-- 1. Paying all or some of what is owed
-- ---------------------------------------------------------------------

-- As in 20261213000001, with amount. The payment that is now paid.
drop function if exists public.settle_credit(uuid, text, text);
create or replace function public.settle_credit(payment_id uuid, method text, reference text default null, amount int default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_pay public.payments;
  v_me uuid := (select auth.uid());
  v_method text := nullif(trim(coalesce(settle_credit.method, '')), '');
  v_reference text := nullif(trim(coalesce(settle_credit.reference, '')), '');
  v_shift uuid;
  v_user uuid;
  v_gym text;
  v_amount int;
  v_paid public.payments;
begin
  select * into v_pay from public.payments p where p.id = settle_credit.payment_id for update;
  if not found then
    raise exception 'There''s no such payment.';
  end if;
  if v_pay.module_key = 'gym_membership' then
    if not public.has_venue_permission(v_pay.venue_id, 'gym.payments') then
      raise exception 'Your role here doesn''t include taking payments.';
    end if;
  elsif v_pay.module_key = 'sales_counter' then
    if not (public.has_venue_permission(v_pay.venue_id, 'sales.counter')
            or public.has_venue_permission(v_pay.venue_id, 'sales.manage')) then
      raise exception 'Your role here doesn''t include the sales counter.';
    end if;
  else
    raise exception 'This payment can''t be paid here.';
  end if;
  if v_pay.method <> 'credit' then
    raise exception 'This wasn''t on credit.';
  end if;
  if v_pay.status <> 'completed' then
    raise exception 'This sale was voided: nothing is owed.';
  end if;
  if v_pay.credit_paid_at is not null then
    raise exception 'This was already paid.';
  end if;
  if v_method is null or v_method not in ('mbob', 'cash', 'bank', 'other') then
    raise exception 'Choose how they paid.';
  end if;
  if char_length(v_reference) > 100 then
    raise exception 'Keep the reference under 100 characters.';
  end if;
  if v_method = 'mbob' and v_reference is null then
    raise exception 'Enter the journal number from the mBoB message.';
  end if;

  v_amount := coalesce(settle_credit.amount, v_pay.amount);
  if v_amount not between 1 and v_pay.amount then
    raise exception 'Nu. % is owed: enter that or less.', v_pay.amount;
  end if;

  if v_pay.module_key = 'sales_counter' then
    select s.id into v_shift from public.sales_shifts s
     where s.venue_id = v_pay.venue_id and s.opened_by = v_me and s.closed_at is null;
    if v_method = 'cash' and v_shift is null then
      raise exception 'Open your cash drawer first: the cash goes into it.';
    end if;
    if v_amount = v_pay.amount then
      update public.sales x
         set credit_paid_at = now(), credit_paid_method = v_method, credit_paid_reference = v_reference,
             credit_paid_by = v_me, credit_paid_shift_id = v_shift
       where x.payment_id = v_pay.id;
    end if;
  end if;

  if v_amount = v_pay.amount then
    update public.payments p
       set credit_paid_at = now(), credit_paid_method = v_method, credit_paid_reference = v_reference, credit_paid_by = v_me
     where p.id = v_pay.id
    returning * into v_paid;
  else
    -- Some of it: a paid credit of its own, sold the same day; the rest stays owed.
    v_paid := v_pay;
    v_paid.id := gen_random_uuid();
    v_paid.receipt_no := null; -- the branch's next
    v_paid.amount := v_amount;
    v_paid.part_of := v_pay.id;
    v_paid.part_paid := 0;
    v_paid.credit_paid_at := now();
    v_paid.credit_paid_method := v_method;
    v_paid.credit_paid_reference := v_reference;
    v_paid.credit_paid_by := v_me;
    insert into public.payments select (v_paid).* returning * into v_paid;
    update public.payments p set amount = p.amount - v_amount, part_paid = p.part_paid + v_amount where p.id = v_pay.id;
    if v_pay.module_key = 'sales_counter' then
      update public.sales x
         set credit_parts = x.credit_parts || jsonb_build_object('payment_id', v_paid.id, 'receipt_no', v_paid.receipt_no, 'amount', v_amount,
               'method', v_method, 'reference', v_reference, 'paid_at', v_paid.credit_paid_at, 'shift_id', v_shift)
       where x.payment_id = v_pay.id;
    end if;
  end if;

  -- The member is told, if they have an account.
  if v_pay.module_key = 'gym_membership' then
    select pe.user_id into v_user
    from public.gym_subscriptions s
    join public.gym_members g on g.id = s.gym_member_id
    join public.people pe on pe.id = g.person_id
    where s.id = v_pay.reference_id;
    if v_user is not null then
      select v.name into v_gym from public.venues v where v.id = v_pay.venue_id;
      perform public.notify(v_user, 'gym_membership', 'Payment confirmed',
        v_gym || ' received your payment of Nu. ' || v_amount || ' for your package on credit.'
          || case when v_amount < v_pay.amount then ' Nu. ' || (v_pay.amount - v_amount) || ' is still to pay.' else '' end || ' Thank you!',
        '/gyms/my');
    end if;
  end if;
  return v_paid.id;
end;
$$;
revoke execute on function public.settle_credit(uuid, text, text, int) from public, anon;
grant execute on function public.settle_credit(uuid, text, text, int) to authenticated;

-- As in 20261231000004, with amount. The expense line that is now paid.
drop function if exists public.settle_expense_credit(uuid, text, text);
create or replace function public.settle_expense_credit(expense_id uuid, method text, reference text default null, amount int default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_old public.gym_expenses;
  v_method text := nullif(trim(coalesce(settle_expense_credit.method, '')), '');
  v_reference text := nullif(trim(coalesce(settle_expense_credit.reference, '')), '');
  v_amount int;
  v_paid public.gym_expenses;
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
  v_amount := coalesce(settle_expense_credit.amount, v_old.amount);
  if v_amount not between 1 and v_old.amount then
    raise exception 'Nu. % is owed: enter that or less.', v_old.amount;
  end if;
  if v_amount = v_old.amount then
    update public.gym_expenses e
       set credit_paid_at = now(), credit_paid_method = v_method, credit_paid_reference = v_reference,
           credit_paid_by = (select auth.uid()), updated_by = (select auth.uid())
     where e.id = v_old.id;
    return v_old.id;
  end if;
  -- Some of it: a paid line of its own, with its own voucher; the rest stays
  -- owed. They share split_id, so they are one spending (removed together).
  v_old.split_id := coalesce(v_old.split_id, gen_random_uuid());
  v_paid := v_old;
  v_paid.id := gen_random_uuid();
  v_paid.voucher_no := null; -- the branch's next
  v_paid.amount := v_amount;
  v_paid.returned := 0;
  v_paid.part_of := v_old.id;
  v_paid.part_paid := 0;
  v_paid.credit_paid_at := now();
  v_paid.credit_paid_method := v_method;
  v_paid.credit_paid_reference := v_reference;
  v_paid.credit_paid_by := (select auth.uid());
  v_paid.updated_by := (select auth.uid());
  insert into public.gym_expenses select (v_paid).*;
  update public.gym_expenses e
     set amount = e.amount - v_amount, part_paid = e.part_paid + v_amount, split_id = v_old.split_id, updated_by = (select auth.uid())
   where e.id = v_old.id;
  return v_paid.id;
end;
$$;
revoke execute on function public.settle_expense_credit(uuid, text, text, int) from public, anon;
grant execute on function public.settle_expense_credit(uuid, text, text, int) to authenticated;

-- As in 20261231000012, with amount: only what is paid now leaves the drawer.
drop function if exists public.office_pay_expense(uuid, text, text, uuid);
create or replace function public.office_pay_expense(expense_id uuid, method text, reference text, drawer_id uuid, amount int default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_paid uuid;
begin
  v_paid := public.settle_expense_credit(office_pay_expense.expense_id, office_pay_expense.method, office_pay_expense.reference,
                                         office_pay_expense.amount);
  if office_pay_expense.drawer_id is not null then
    perform public.office_link_drawer(v_paid, office_pay_expense.drawer_id);
  end if;
end;
$$;
revoke execute on function public.office_pay_expense(uuid, text, text, uuid, int) from public, anon;
grant execute on function public.office_pay_expense(uuid, text, text, uuid, int) to authenticated;

-- ---------------------------------------------------------------------
-- 2. The cash drawer
-- ---------------------------------------------------------------------

-- What [parts] (sales.credit_parts) come to.
create or replace function public.sales_credit_parts(parts jsonb)
returns int
language sql
immutable
set search_path = ''
as $$
  select coalesce(sum((q ->> 'amount')::int), 0)::int from jsonb_array_elements(parts) q;
$$;

-- The parts of credits paid in cash into the drawer [shift_id].
create or replace function public.sales_credit_parts_cash(shift_id uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(sum((q.part ->> 'amount')::int), 0)::int
  from public.sales_shifts s
  join public.sales x on x.venue_id = s.venue_id and x.credit_parts <> '[]' and x.status = 'completed'
  cross join lateral jsonb_array_elements(x.credit_parts) q(part)
  where s.id = $1 and q.part ->> 'method' = 'cash' and q.part ->> 'shift_id' = $1::text;
$$;
revoke execute on function public.sales_credit_parts(jsonb), public.sales_credit_parts_cash(uuid) from public, anon, authenticated;

-- As in 20261231000012, with the parts.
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
         + coalesce((select sum(x.total - x.paid_now - public.sales_credit_parts(x.credit_parts)) from public.sales x
                     where x.credit_paid_shift_id = s.id and x.credit_paid_method = 'cash'
                       and x.status = 'completed'), 0)::int
         + public.sales_credit_parts_cash(s.id)
         - public.sales_drawer_paid(s.id))
  from public.sales_shifts s where s.id = sales_expected_cash.shift_id
$$;

-- As in 20261231000001, with the parts.
create or replace function public.credit_cash(shift public.sales_shifts)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select case when public.has_venue_permission(shift.venue_id, 'sales.counter')
                   or public.has_venue_permission(shift.venue_id, 'sales.manage')
              then coalesce((select sum(x.total - x.paid_now - public.sales_credit_parts(x.credit_parts)) from public.sales x
                             where x.credit_paid_shift_id = shift.id and x.credit_paid_method = 'cash'
                               and x.status = 'completed'), 0)::int
                   + public.sales_credit_parts_cash(shift.id) end
$$;

-- ---------------------------------------------------------------------
-- 3. The reports (as in 20261231000007, with what was paid since)
-- ---------------------------------------------------------------------

create or replace function public.gym_receivables(venue_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
begin
  if not public.has_venue_permission(gym_receivables.venue_id, 'venue.income') then
    raise exception 'Your role here doesn''t include payments and income.';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'payment_id', p.id, 'venue_id', p.venue_id, 'branch', v.name, 'module_key', p.module_key,
             'client_key', coalesce(m.id::text, 'phone:' || c.phone, 'name:' || lower(c.name)),
             'member_id', m.id, 'name', c.name, 'phone', c.phone,
             'what', coalesce(s.plan_name,
                              (select string_agg(l.name || case when l.quantity > 1 then ' × ' || l.quantity else '' end, ', ' order by l.name)
                               from public.sale_lines l where l.sale_id = x.id), 'Sale'),
             'receipt_no', p.receipt_no, 'sold_at', p.created_at, 'amount', p.amount,
             -- total: this line's share, so that lines add up; whole_total: all of it.
             'total', case when p.part_of is not null then p.amount else w.total - p.part_paid end,
             'whole_total', w.total, 'credit_total', coalesce(mp.amount + mp.part_paid, p.amount + p.part_paid), 'part_of', p.part_of,
             'paid_since', coalesce((select jsonb_agg(jsonb_build_object('method', q.credit_paid_method, 'amount', q.amount, 'paid_at', q.credit_paid_at,
                                                                         'reference', q.credit_paid_reference, 'receipt_no', q.receipt_no)
                                                      order by q.credit_paid_at, q.receipt_no)
                                     from public.payments q where q.part_of = p.id and q.status = 'completed'), '[]'::jsonb),
             'due_on', p.due_on, 'note', p.reference, 'paid_at', p.credit_paid_at, 'paid_method', p.credit_paid_method,
             'paid_reference', p.credit_paid_reference,
             'kind', case when x.id is not null then 'sale' else 'package' end,
             'member_code', m.code, 'start_date', s.start_date, 'end_date', s.end_date,
             'items', coalesce((select jsonb_agg(jsonb_build_object('name', l.name, 'quantity', l.quantity, 'unit_price', l.unit_price,
                                                                    'amount', l.line_total) order by l.name)
                                from public.sale_lines l where l.sale_id = x.id), '[]'::jsonb),
             'full_price', case when x.id is not null then x.subtotal else greatest(s.list_price, s.price) end,
             'discount_note', case when x.id is not null then x.discount_percent || '%'
                                   else coalesce(s.offer_name, s.discount_reason) end,
             'parts', case when p.part_of is not null then '[]'::jsonb when x.id is not null then (
                        select coalesce(jsonb_agg(jsonb_build_object('method', q.part ->> 'method', 'amount', (q.part ->> 'amount')::int,
                                                                     'reference', q.part ->> 'reference', 'receipt_no', pp.receipt_no)
                                                  order by q.at), '[]'::jsonb)
                        from jsonb_array_elements(x.paid_parts) with ordinality q(part, at)
                        left join public.payments pp on pp.id = (q.part ->> 'payment_id')::uuid)
                      else (
                        select coalesce(jsonb_agg(jsonb_build_object('method', o.method, 'amount', o.amount, 'reference', o.reference,
                                                                     'receipt_no', o.receipt_no) order by o.receipt_no), '[]'::jsonb)
                        from public.payments o
                        where o.module_key = 'gym_membership' and o.reference_id = s.id and o.id <> p.id
                          and o.status = 'completed' and o.method <> 'credit') end,
             'recorded_by', nullif(trim(rb.full_name), ''), 'paid_by', nullif(trim(pb.full_name), ''),
             'bank_account', case when p.credit_paid_method in ('bank', 'mbob') then public.office_account_label(b.id) end,
             'account_id', g.id, 'account', public.office_account_label(g.id))
             order by p.created_at desc)
    from public.payments p
    join public.venues v on v.id = p.venue_id
    left join public.gym_subscriptions s on p.module_key = 'gym_membership' and s.id = p.reference_id
    left join public.sales x on p.module_key = 'sales_counter' and x.payment_id = coalesce(p.part_of, p.id)
    left join public.payments mp on mp.id = p.part_of
    left join public.gym_members m on m.id = coalesce(s.gym_member_id, x.member_id)
    left join public.profiles rb on rb.id = p.recorded_by
    left join public.profiles pb on pb.id = p.credit_paid_by
    left join public.office_bank_accounts b on b.id = p.bank_account_id
    cross join lateral (select
      coalesce(nullif(trim(m.full_name), ''), nullif(trim(x.customer_name), ''), nullif(trim(p.payer_name), ''), 'Unknown') as name,
      coalesce(m.phone, x.customer_phone) as phone) c
    cross join lateral (select coalesce(case when p.credit_paid_method in ('bank', 'mbob') then p.bank_account_id end,
                                        public.credit_account(v.organisation_id, p.module_key, null)) as id) g
    cross join lateral (select case when x.id is not null then x.total else coalesce(s.price, p.amount + p.part_paid) end as total) w
    where p.method = 'credit' and p.status = 'completed'
      and p.venue_id = any (public.organisation_branches(gym_receivables.venue_id))
      and public.has_venue_permission(p.venue_id, 'venue.income')), '[]'::jsonb);
end;
$$;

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
             -- total: this line's share, so that lines add up; whole_total: all of it.
             'total', case when e.part_of is not null then e.amount else w.total - e.part_paid end,
             'whole_total', w.total, 'credit_total', coalesce(mp.amount + mp.part_paid, e.amount + e.part_paid), 'part_of', e.part_of,
             'paid_since', coalesce((select jsonb_agg(jsonb_build_object('method', q.credit_paid_method, 'amount', q.amount, 'paid_at', q.credit_paid_at,
                                                                         'reference', q.credit_paid_reference, 'receipt_no', q.voucher_no)
                                                      order by q.credit_paid_at, q.voucher_no)
                                     from public.gym_expenses q where q.part_of = e.id), '[]'::jsonb),
             'due_on', e.due_on, 'note', e.note, 'paid_at', e.credit_paid_at, 'paid_method', e.credit_paid_method,
             'paid_reference', e.credit_paid_reference,
             'kind', case e.source when 'asset' then 'asset' when 'maintenance' then 'repair' else 'expense' end,
             'asset', case when a.id is not null then a.name || coalesce(' (' || a.asset_code || ')', '') end,
             'parts', coalesce((select jsonb_agg(jsonb_build_object('method', o.method, 'amount', o.amount, 'receipt_no', o.voucher_no,
                                                                    'reference', substring(o.note from '(?:^| · )Ref\. (.+)$'))
                                                 order by o.voucher_no)
                                from public.gym_expenses o where o.split_id = e.split_id and o.method <> 'credit' and e.part_of is null), '[]'::jsonb),
             'recorded_by', nullif(trim(rb.full_name), ''), 'paid_by', nullif(trim(pb.full_name), ''),
             'bank_account', case when e.credit_paid_method in ('bank', 'mbob') then public.office_account_label(b.id) end,
             'account_id', g.id, 'account', public.office_account_label(g.id))
             order by e.spent_on desc, e.created_at desc)
    from public.gym_expenses e
    join public.venues v on v.id = e.venue_id
    left join public.office_assets a on e.source in ('asset', 'maintenance') and a.id = e.source_id
    left join public.profiles rb on rb.id = e.created_by
    left join public.profiles pb on pb.id = e.credit_paid_by
    left join public.office_bank_accounts b on b.id = e.bank_account_id
    cross join lateral (select coalesce(case when e.credit_paid_method in ('bank', 'mbob') then e.bank_account_id end,
                                        public.credit_account(v.organisation_id, 'expense', e.credit_account_id)) as id) g
    left join public.gym_expenses mp on mp.id = e.part_of
    cross join lateral (select e.amount + coalesce((select sum(o.amount) from public.gym_expenses o
                                                    where o.split_id = e.split_id and o.id <> e.id), 0) as total) w
    where e.method = 'credit'
      and e.venue_id = any (public.organisation_branches(gym_payables.venue_id))
      and public.has_venue_permission(e.venue_id, 'venue.income')), '[]'::jsonb);
end;
$$;

-- ---------------------------------------------------------------------
-- 4. The activity log: each part received or paid is one line
-- ---------------------------------------------------------------------

create or replace function public.gym_audit_payments()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_sub public.gym_subscriptions;
  v_name text;
  v_how text;
begin
  if new.module_key <> 'gym_membership' then
    return null;
  end if;
  select * into v_sub from public.gym_subscriptions s where s.id = new.reference_id;
  v_name := coalesce(nullif(trim(new.payer_name), ''),
                     (select g.full_name from public.gym_members g where g.id = v_sub.gym_member_id),
                     (select p.full_name from public.profiles p where p.id = coalesce(new.user_id, v_sub.member_id)), 'a member');
  v_how := case new.method when 'mbob' then 'mBoB' when 'cash' then 'cash' when 'bank' then 'bank transfer'
                           when 'credit' then 'on credit' else 'other' end
           || coalesce(', JRN ' || new.reference, '');
  if tg_op = 'INSERT' and new.method = 'credit' and new.part_of is null then
    perform public.gym_audit(new.venue_id, 'payment.credit', public.gym_audit_nu(new.amount) || ' on credit to ' || v_name,
                             public.gym_audit_nu(new.amount) || ' on credit, to pay'
                             || coalesce(' by ' || public.gym_audit_day(new.due_on), '') || coalesce(' · receipt ' || new.receipt_no, ''),
                             v_sub.gym_member_id, v_name, new.amount);
  elsif tg_op = 'INSERT' and new.part_of is null then
    perform public.gym_audit(new.venue_id, 'payment.received', 'Received ' || public.gym_audit_nu(new.amount) || ' from ' || v_name,
                             public.gym_audit_nu(new.amount) || ' ' || v_how || coalesce(' · receipt ' || new.receipt_no, ''),
                             v_sub.gym_member_id, v_name, new.amount);
  elsif tg_op = 'UPDATE' and new.status = 'refunded' and old.status <> 'refunded' then
    perform public.gym_audit(new.venue_id, 'payment.refunded', 'Refunded ' || public.gym_audit_nu(new.amount) || ' to ' || v_name,
                             coalesce('Receipt ' || new.receipt_no, ''), v_sub.gym_member_id, v_name, new.amount);
  elsif new.credit_paid_at is not null and (tg_op = 'INSERT' or old.credit_paid_at is null) then
    perform public.gym_audit(new.venue_id, 'payment.credit_paid', 'Received ' || public.gym_audit_nu(new.amount) || ' from ' || v_name
                             || case when new.part_of is null then ' (credit paid)' else ' (part of a credit)' end,
                             public.gym_audit_nu(new.amount) || ' '
                             || case new.credit_paid_method when 'mbob' then 'mBoB' when 'cash' then 'cash'
                                                            when 'bank' then 'bank transfer' else 'other' end
                             || coalesce(', JRN ' || new.credit_paid_reference, '')
                             || coalesce(' · receipt ' || new.receipt_no, ''),
                             v_sub.gym_member_id, v_name, new.amount);
  end if;
  return null;
end;
$$;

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
  if tg_op = 'INSERT' and new.part_of is null then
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
  elsif new.credit_paid_at is not null and (tg_op = 'INSERT' or old.credit_paid_at is null) then
    perform public.gym_audit(new.venue_id, 'expense.credit_paid',
                             'Paid ' || public.gym_audit_nu(new.amount) || ' to ' || coalesce(new.paid_to, 'a supplier') || case when new.part_of is null then ' (payable paid)' else ' (part of a payable)' end,
                             concat_ws(' · ', case new.credit_paid_method when 'cash' then 'cash' when 'other' then 'other' else 'bank transfer' end,
                                       new.credit_paid_reference, 'voucher ' || new.voucher_no), null, null, new.amount);
  elsif new.part_paid > old.part_paid then
    return null; -- the part paid has its own line in the log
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
