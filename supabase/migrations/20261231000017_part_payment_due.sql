-- =====================================================================
-- When only some of a credit is paid (20261231000016), the rest can be given a
-- new day to be paid by: due_on on settle_credit, settle_expense_credit and
-- office_pay_expense. None given, or all of it paid: the day stays as it was.
-- The activity log says when it moved. Otherwise as in 20261231000016. Safe to
-- re-run.
-- =====================================================================

drop function if exists public.settle_credit(uuid, text, text, int);
create or replace function public.settle_credit(payment_id uuid, method text, reference text default null, amount int default null, due_on date default null)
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
  v_due date;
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
  -- The rest is due the same day, unless another is agreed (today to two years on).
  v_due := v_pay.due_on;
  if v_amount < v_pay.amount and settle_credit.due_on is distinct from v_pay.due_on and settle_credit.due_on is not null then
    v_due := (public.credit_terms(v_pay.amount, jsonb_build_object('due_on', settle_credit.due_on)) ->> 'due_on')::date;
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
    update public.payments p set amount = p.amount - v_amount, part_paid = p.part_paid + v_amount, due_on = v_due where p.id = v_pay.id;
    if v_pay.module_key = 'sales_counter' then
      update public.sales x
         set due_on = v_due, credit_parts = x.credit_parts || jsonb_build_object('payment_id', v_paid.id, 'receipt_no', v_paid.receipt_no, 'amount', v_amount,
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
          || case when v_amount < v_pay.amount then ' Nu. ' || (v_pay.amount - v_amount) || ' is still to pay'
               || coalesce(' by ' || to_char(v_due, 'FMDD Mon YYYY'), '') || '.' else '' end || ' Thank you!',
        '/gyms/my');
    end if;
  end if;
  return v_paid.id;
end;
$$;
revoke execute on function public.settle_credit(uuid, text, text, int, date) from public, anon;
grant execute on function public.settle_credit(uuid, text, text, int, date) to authenticated;

drop function if exists public.settle_expense_credit(uuid, text, text, int);
create or replace function public.settle_expense_credit(expense_id uuid, method text, reference text default null, amount int default null, due_on date default null)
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
  v_due date;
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
  -- The rest is due the same day, unless another is agreed (today to two years on).
  v_due := v_old.due_on;
  if v_amount < v_old.amount and settle_expense_credit.due_on is distinct from v_old.due_on and settle_expense_credit.due_on is not null then
    v_due := (public.credit_terms(v_old.amount, jsonb_build_object('due_on', settle_expense_credit.due_on)) ->> 'due_on')::date;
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
     set amount = e.amount - v_amount, part_paid = e.part_paid + v_amount, split_id = v_old.split_id, due_on = v_due, updated_by = (select auth.uid())
   where e.id = v_old.id;
  return v_paid.id;
end;
$$;
revoke execute on function public.settle_expense_credit(uuid, text, text, int, date) from public, anon;
grant execute on function public.settle_expense_credit(uuid, text, text, int, date) to authenticated;

drop function if exists public.office_pay_expense(uuid, text, text, uuid, int);
create or replace function public.office_pay_expense(expense_id uuid, method text, reference text, drawer_id uuid, amount int default null,
                                                     due_on date default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_paid uuid;
begin
  v_paid := public.settle_expense_credit(office_pay_expense.expense_id, office_pay_expense.method, office_pay_expense.reference,
                                         office_pay_expense.amount, office_pay_expense.due_on);
  if office_pay_expense.drawer_id is not null then
    perform public.office_link_drawer(v_paid, office_pay_expense.drawer_id);
  end if;
end;
$$;
revoke execute on function public.office_pay_expense(uuid, text, text, uuid, int, date) from public, anon;
grant execute on function public.office_pay_expense(uuid, text, text, uuid, int, date) to authenticated;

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
  -- Joins the entry of the part paid (gym_audit: one a transaction), as its details.
  elsif tg_op = 'UPDATE' and new.part_paid > old.part_paid and new.due_on is distinct from old.due_on then
    perform public.gym_audit(new.venue_id, 'payment.credit', v_name || ' has until ' || public.gym_audit_day(new.due_on) || ' to pay the rest',
                             'the rest, ' || public.gym_audit_nu(new.amount) || ', now due ' || public.gym_audit_day(new.due_on)
                             || coalesce(', not ' || public.gym_audit_day(old.due_on), ''), v_sub.gym_member_id, v_name, new.amount);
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
    -- The part paid has its own line in the log; a new day for the rest joins its details.
    if new.due_on is distinct from old.due_on then
      perform public.gym_audit(new.venue_id, 'expense.changed',
                               'The rest owed to ' || coalesce(new.paid_to, 'a supplier') || ' is now due ' || public.gym_audit_day(new.due_on),
                               'the rest, ' || public.gym_audit_nu(new.amount) || ', now due ' || public.gym_audit_day(new.due_on)
                               || coalesce(', not ' || public.gym_audit_day(old.due_on), ''),
                               null, null, new.amount);
    end if;
    return null;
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
