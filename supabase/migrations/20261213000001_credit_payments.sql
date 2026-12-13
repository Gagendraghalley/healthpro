-- =====================================================================
-- Credit: a package or a counter sale the customer pays later.
--   * payments.method and sales.method take 'credit'. A sale on credit is
--     still a sale (in the totals, as "Credit" under how they paid) and
--     stays credit; until it is paid it is owed.
--   * payments.credit_paid_at, _method, _reference, _by: when, how and by
--     whom it was paid. The same on sales, with the cash drawer cash went
--     into (credit_paid_shift_id), which counts it in that drawer's
--     expected cash (and in credit_cash(shift), read with the shift).
--   * settle_credit(payment_id, method, reference): records it paid. A
--     package: gym.payments at the branch that sold it. A counter sale:
--     sales.counter or sales.manage there; cash needs the person's open
--     cash drawer.
--   * gym_add_membership and gym_renew_member take 'credit' (the member is
--     told what they owe); sales_record_sale takes it with a customer (a
--     member, or a walk-in's name). The receipt says when it was paid; the
--     activity log says "on credit" and "credit paid". Otherwise as in
--     20261211000004 and 20261211000006.
-- Safe to re-run.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Columns
-- ---------------------------------------------------------------------

alter table public.payments drop constraint if exists payments_method_check;
alter table public.payments add constraint payments_method_check
  check (method in ('mbob', 'cash', 'bank', 'other', 'credit'));
alter table public.payments add column if not exists credit_paid_at timestamptz;
alter table public.payments add column if not exists credit_paid_method text;
alter table public.payments add column if not exists credit_paid_reference text;
alter table public.payments add column if not exists credit_paid_by uuid
  constraint payments_credit_paid_by_fkey references public.profiles (id) on delete set null;
do $$ begin
  alter table public.payments add constraint payments_credit_paid_valid check (
    (credit_paid_at is null and credit_paid_method is null and credit_paid_reference is null)
    or (method = 'credit' and credit_paid_at is not null and credit_paid_method in ('mbob', 'cash', 'bank', 'other')
        and coalesce(char_length(credit_paid_reference), 0) <= 100));
exception when duplicate_object then null;
end $$;
create index if not exists payments_credit_owed on public.payments (venue_id)
  where method = 'credit' and credit_paid_at is null;

alter table public.sales drop constraint if exists sales_method_check;
alter table public.sales add constraint sales_method_check
  check (method in ('cash', 'mbob', 'bank', 'other', 'credit'));
alter table public.sales add column if not exists credit_paid_at timestamptz;
alter table public.sales add column if not exists credit_paid_method text;
alter table public.sales add column if not exists credit_paid_reference text;
alter table public.sales add column if not exists credit_paid_by uuid
  constraint sales_credit_paid_by_fkey references public.profiles (id) on delete set null;
alter table public.sales add column if not exists credit_paid_shift_id uuid
  constraint sales_credit_paid_shift_id_fkey references public.sales_shifts (id) on delete set null;
do $$ begin
  alter table public.sales add constraint sales_credit_paid_valid check (
    (credit_paid_at is null and credit_paid_method is null and credit_paid_reference is null and credit_paid_shift_id is null)
    or (method = 'credit' and credit_paid_at is not null and credit_paid_method in ('mbob', 'cash', 'bank', 'other')
        and coalesce(char_length(credit_paid_reference), 0) <= 100));
exception when duplicate_object then null;
end $$;
create index if not exists sales_credit_paid_shift on public.sales (credit_paid_shift_id) where credit_paid_shift_id is not null;

-- ---------------------------------------------------------------------
-- 2. Selling a package on credit
-- ---------------------------------------------------------------------

create or replace function public.gym_add_membership(member public.gym_members, plan_id uuid, months integer, start date, amount integer, method text, reference text, discount jsonb default null::jsonb, at_venue uuid default null)
returns jsonb
language plpgsql
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_member public.gym_members := gym_add_membership.member;
  p_months int := gym_add_membership.months;
  p_start date := gym_add_membership.start;
  p_amount int := gym_add_membership.amount;
  p_method text := gym_add_membership.method;
  p_reference text := nullif(trim(gym_add_membership.reference), '');
  v_reason text := nullif(trim(coalesce(gym_add_membership.discount ->> 'reason', '')), '');
  v_offer public.gym_offers;
  v_plan public.gym_plans;
  v_list int;
  v_end date;
  v_status text;
  v_sub uuid;
  v_payment uuid;
  v_at uuid;
begin
  v_at := coalesce(gym_add_membership.at_venue, p_member.venue_id);
  if not (v_at = any(public.organisation_branches(p_member.venue_id))) then
    raise exception 'This member belongs to another organisation.';
  end if;
  if not public.has_venue_permission(v_at, 'gym.payments') then
    raise exception 'Your role here can register members but not sell them a package.';
  end if;
  select * into v_plan from public.gym_plans pl where pl.id = gym_add_membership.plan_id and pl.venue_id = any(public.organisation_branches(p_member.venue_id));
  if not found or not v_plan.is_active then
    raise exception 'Choose one of the gym''s packages.';
  end if;
  if p_months is null or p_months not between 1 and 24 then
    raise exception 'Choose how many months (1 to 24).';
  end if;
  if p_amount is null or p_amount < 0 or p_amount > 1000000 then
    raise exception 'Enter the amount received.';
  end if;
  if p_amount > 0 and (p_method is null or p_method not in ('mbob', 'cash', 'bank', 'other', 'credit')) then
    raise exception 'Choose how they paid.';
  end if;
  if nullif(gym_add_membership.discount ->> 'offer_id', '') is not null then
    select * into v_offer from public.gym_offers o
    where o.id = (gym_add_membership.discount ->> 'offer_id')::uuid and o.venue_id = any(public.organisation_branches(p_member.venue_id));
    if not found or not v_offer.is_active then
      raise exception 'That offer isn''t available any more. Choose another, or none.';
    end if;
  end if;
  if char_length(v_reason) > 200 then
    raise exception 'Keep the reason for the discount under 200 characters.';
  end if;
  v_list := public.gym_package_price(v_plan, p_months);
  if p_amount >= v_list then
    v_offer := null;
    v_reason := null;
  end if;
  v_end := (p_start + make_interval(months => p_months))::date;
  v_status := case when v_end < public.bhutan_today() then 'expired' else 'active' end;

  insert into public.gym_subscriptions (venue_id, gym_member_id, plan_id, plan_name, duration_days, price, status,
                                        start_date, end_date, activated_at, activated_by, list_price, offer_id, offer_name,
                                        discount_reason)
  values (p_member.venue_id, p_member.id, v_plan.id, v_plan.name, v_end - p_start + 1, p_amount, v_status,
          p_start, v_end, now(), (select auth.uid()), v_list, v_offer.id, v_offer.name, v_reason)
  returning gym_subscriptions.id into v_sub;

  if p_amount > 0 then
    insert into public.payments (venue_id, module_key, reference_id, amount, method, reference, recorded_by, payer_name)
    values (v_at, 'gym_membership', v_sub, p_amount, p_method, p_reference, (select auth.uid()),
            p_member.full_name)
    returning payments.id into v_payment;
    update public.gym_subscriptions s set payment_id = v_payment where s.id = v_sub;
  end if;

  return jsonb_build_object('subscription_id', v_sub, 'start_date', p_start, 'end_date', v_end, 'status', v_status,
                            'payment_id', v_payment);
end;
$$;

create or replace function public.gym_renew_member(gym_member_id uuid, plan_id uuid, months integer, amount integer, method text default null::text, reference text default null::text, discount jsonb default null::jsonb, at_venue uuid default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_member public.gym_members;
  v_last_end date;
  v_today date := public.bhutan_today();
  v_membership jsonb;
  v_user uuid;
  v_gym text;
  v_plan text;
  v_start date;
  v_runs text;
  v_reference text := nullif(trim(coalesce(gym_renew_member.reference, '')), '');
begin
  select * into v_member from public.gym_members g where g.id = gym_renew_member.gym_member_id;
  if not found then
    raise exception 'This member is no longer registered.';
  end if;
  -- Serialises renewals of the same member.
  perform 1 from public.gym_members g where g.id = v_member.id for update;
  select max(s.end_date) into v_last_end from public.gym_subscriptions s
  where s.gym_member_id = v_member.id and s.status = 'active';
  v_membership := public.gym_add_membership(v_member, gym_renew_member.plan_id, gym_renew_member.months,
                                            greatest(v_today, coalesce(v_last_end, v_today)), gym_renew_member.amount,
                                            gym_renew_member.method, gym_renew_member.reference,
                                            gym_renew_member.discount, gym_renew_member.at_venue);

  -- They're told, if they have an account.
  select p.user_id into v_user from public.people p where p.id = v_member.person_id;
  if v_user is not null then
    select v.name into v_gym from public.venues v where v.id = coalesce(gym_renew_member.at_venue, v_member.venue_id);
    select s.plan_name into v_plan from public.gym_subscriptions s
    where s.id = (v_membership ->> 'subscription_id')::uuid;
    v_start := (v_membership ->> 'start_date')::date;
    v_runs := v_plan
              || case when v_start > v_today then ' runs from ' || to_char(v_start, 'FMDD Mon YYYY') || ' until '
                      else ' runs until ' end
              || to_char((v_membership ->> 'end_date')::date, 'FMDD Mon YYYY') || '.';
    if coalesce(gym_renew_member.amount, 0) > 0 and gym_renew_member.method = 'credit' then
      perform public.notify(v_user, 'gym_membership', 'Your package was renewed on credit',
        v_gym || ' renewed your package on credit: Nu. ' || gym_renew_member.amount || ' to pay. ' || v_runs,
        '/gyms/my');
    elsif coalesce(gym_renew_member.amount, 0) > 0 then
      perform public.notify(v_user, 'gym_membership', 'Payment confirmed',
        v_gym || ' confirmed your ' || case when gym_renew_member.method = 'cash' then 'cash payment' else 'payment' end
          || ' of Nu. ' || gym_renew_member.amount
          || case when v_reference is null then ''
                  when gym_renew_member.method in ('mbob', 'bank') then ' (JRN ' || v_reference || ')'
                  else ' (ref ' || v_reference || ')' end
          || '. ' || v_runs,
        '/gyms/my');
    else
      perform public.notify(v_user, 'gym_membership', 'Your package was renewed', v_gym || ' renewed your package. ' || v_runs,
                            '/gyms/my');
    end if;
  end if;
  return v_membership;
end;
$$;

-- ---------------------------------------------------------------------
-- 3. A counter sale on credit: the customer must be known
-- ---------------------------------------------------------------------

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
  v_member_text text := nullif(trim(coalesce(d ->> 'member_id', '')), '');
  v_member uuid;
  v_phone text := nullif(regexp_replace(coalesce(d ->> 'customer_phone', ''), '[\s()-]', '', 'g'), '');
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
  if v_method not in ('cash', 'mbob', 'bank', 'other', 'credit') then
    raise exception 'Choose how they paid.';
  end if;
  if char_length(v_reference) > 100 then
    raise exception 'Keep the reference under 100 characters.';
  end if;

  -- The member's own name and phone; otherwise what was typed.
  if v_member_text is not null then
    if v_member_text !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
      raise exception 'Choose the member again.';
    end if;
    select m.id, m.full_name, m.phone into v_member, v_customer, v_phone
    from public.gym_members m
    where m.id = v_member_text::uuid and m.venue_id = any (public.organisation_branches(v_venue));
    if v_member is null then
      raise exception 'That member isn''t one of this organisation''s.';
    end if;
  elsif v_phone is not null then
    -- A Bhutan number typed without its country code.
    if v_phone ~ '^[0-9]{8}$' then
      v_phone := '+975' || v_phone;
    elsif v_phone ~ '^975[0-9]{8}$' then
      v_phone := '+' || v_phone;
    end if;
    if v_phone !~ '^\+[0-9]{8,15}$' then
      raise exception 'Enter the customer''s phone number, e.g. 17123456.';
    end if;
  end if;
  if char_length(v_customer) > 100 then
    raise exception 'Keep the customer''s name under 100 characters.';
  end if;
  -- Whoever owes it must be known.
  if v_method = 'credit' and v_customer is null then
    raise exception 'A sale on credit needs the customer: choose the member, or type their name.';
  end if;

  insert into public.payments (venue_id, module_key, reference_id, amount, method, reference, recorded_by, payer_name)
  values (v_venue, 'sales_counter', v_sale, (v_subtotal - v_discount)::int, v_method, v_reference, v_me, v_customer)
  returning id, receipt_no into v_payment, v_receipt;

  insert into public.sales (id, venue_id, shift_id, payment_id, receipt_no, customer_name, member_id, customer_phone,
                            subtotal, discount, total, method, reference, sold_by)
  values (v_sale, v_venue, v_shift, v_payment, v_receipt, v_customer, v_member, v_phone,
          v_subtotal::int, v_discount, (v_subtotal - v_discount)::int, v_method, v_reference, v_me);

  insert into public.sale_lines (sale_id, item_id, name, unit_price, quantity, line_total)
  select v_sale, nullif(r ->> 'item_id', '')::uuid, r ->> 'name', (r ->> 'price')::int, (r ->> 'quantity')::int,
         (r ->> 'price')::int * (r ->> 'quantity')::int
  from jsonb_array_elements(v_rows) r;

  return v_sale;
end;
$$;

-- The cash a shift should have: what it started with, its cash sales, and
-- credit paid in cash into it (voided sales gave the money back).
create or replace function public.sales_expected_cash(shift_id uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select s.opening_cash
         + coalesce((select sum(x.total) from public.sales x
                     where x.shift_id = s.id and x.method = 'cash' and x.status = 'completed'), 0)::int
         + coalesce((select sum(x.total) from public.sales x
                     where x.credit_paid_shift_id = s.id and x.credit_paid_method = 'cash'
                       and x.status = 'completed'), 0)::int
  from public.sales_shifts s where s.id = sales_expected_cash.shift_id
$$;
revoke execute on function public.sales_expected_cash(uuid) from public, anon, authenticated;

-- Credit paid in cash into [shift]: part of what its drawer should hold
-- while it is open. Read with the shift (sales_shifts?select=*,credit_cash),
-- by whoever sells or manages sales there; null for anyone else.
create or replace function public.credit_cash(shift public.sales_shifts)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select case when public.has_venue_permission(shift.venue_id, 'sales.counter')
                   or public.has_venue_permission(shift.venue_id, 'sales.manage')
              then coalesce((select sum(x.total) from public.sales x
                             where x.credit_paid_shift_id = shift.id and x.credit_paid_method = 'cash'
                               and x.status = 'completed'), 0)::int end
$$;
revoke execute on function public.credit_cash(public.sales_shifts) from public, anon;
grant execute on function public.credit_cash(public.sales_shifts) to authenticated;

-- ---------------------------------------------------------------------
-- 4. Paying what is owed
-- ---------------------------------------------------------------------

-- Records [payment_id] (on credit, not yet paid, not voided) paid now, by
-- [method] (cash, mbob, bank or other) with [reference] (e.g. the mBoB
-- journal number). A package: gym.payments at the branch that sold it; the
-- member is told. A counter sale: sales.counter or sales.manage there; cash
-- goes into the person's open cash drawer.
create or replace function public.settle_credit(payment_id uuid, method text, reference text default null)
returns void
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

  if v_pay.module_key = 'sales_counter' then
    select s.id into v_shift from public.sales_shifts s
     where s.venue_id = v_pay.venue_id and s.opened_by = v_me and s.closed_at is null;
    if v_method = 'cash' and v_shift is null then
      raise exception 'Open your cash drawer first: the cash goes into it.';
    end if;
    update public.sales x
       set credit_paid_at = now(), credit_paid_method = v_method, credit_paid_reference = v_reference,
           credit_paid_by = v_me, credit_paid_shift_id = v_shift
     where x.payment_id = v_pay.id;
  end if;

  update public.payments p
     set credit_paid_at = now(), credit_paid_method = v_method, credit_paid_reference = v_reference, credit_paid_by = v_me
   where p.id = v_pay.id;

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
        v_gym || ' received your payment of Nu. ' || v_pay.amount || ' for your package on credit. Thank you!',
        '/gyms/my');
    end if;
  end if;
end;
$$;

revoke execute on function public.settle_credit(uuid, text, text) from public, anon;
grant execute on function public.settle_credit(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------------
-- 5. The receipt and the activity log
-- ---------------------------------------------------------------------

create or replace function public.gym_payment_receipt(payment_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_pay public.payments;
  v_sub public.gym_subscriptions;
  v_member public.gym_members;
  v_profile public.profiles;
  v_venue public.venues;
  v_me uuid := (select auth.uid());
begin
  select * into v_pay from public.payments p where p.id = gym_payment_receipt.payment_id;
  if not found then
    raise exception 'There''s no such payment.';
  end if;
  if v_pay.reference_id is not null then
    select * into v_sub from public.gym_subscriptions s where s.id = v_pay.reference_id;
  end if;
  if v_sub.gym_member_id is not null then
    select * into v_member from public.gym_members g where g.id = v_sub.gym_member_id;
  end if;
  -- coalesce: a payment without an account (user_id null) is nobody's own.
  if not coalesce(public.has_permission_in_organisation(v_pay.venue_id, 'gym.members')
                  or public.has_permission_in_organisation(v_pay.venue_id, 'gym.payments')
                  or public.has_venue_permission(v_pay.venue_id, 'venue.income')
                  or v_pay.user_id = v_me
                  or exists (select 1 from public.people p where p.id = v_member.person_id and p.user_id = v_me),
                  false) then
    raise exception 'Only the gym''s staff and the member who paid can see this receipt.';
  end if;
  select * into v_venue from public.venues v where v.id = v_pay.venue_id;
  select * into v_profile from public.profiles pr where pr.id = coalesce(v_pay.user_id, v_sub.member_id);

  return jsonb_build_object(
    'payment_id', v_pay.id,
    'venue_id', v_pay.venue_id,
    'receipt_no', v_pay.receipt_no,
    'paid_at', v_pay.created_at,
    'amount', v_pay.amount,
    'method', v_pay.method,
    'reference', v_pay.reference,
    'status', v_pay.status,
    'gym_name', v_venue.name,
    'gym_phone', v_venue.phone,
    'gym_email', v_venue.email,
    'gym_address', concat_ws(', ', nullif(trim(v_venue.address), ''), nullif(trim(v_venue.town), ''), v_venue.dzongkhag),
    'member_name', coalesce(v_member.full_name, nullif(trim(v_profile.full_name), ''), v_pay.payer_name, 'Member'),
    'member_code', coalesce(v_member.code, v_profile.member_code),
    'member_phone', coalesce(v_member.phone, v_profile.phone),
    'plan_name', v_sub.plan_name,
    'start_date', v_sub.start_date,
    'end_date', v_sub.end_date,
    'received_by', (select nullif(trim(pr.full_name), '') from public.profiles pr where pr.id = v_pay.recorded_by),
    'list_price', case when v_sub.list_price > v_sub.price then v_sub.list_price end,
    'offer_name', v_sub.offer_name,
    'discount_reason', v_sub.discount_reason,
    'credit_paid_at', v_pay.credit_paid_at,
    'credit_paid_method', v_pay.credit_paid_method,
    'credit_paid_reference', v_pay.credit_paid_reference
  );
end;
$$;

create or replace function public.gym_audit_rank(action text)
returns int
language sql
immutable
set search_path = ''
as $$
  select case action
    when 'member.registered' then 3
    when 'claim.confirmed' then 2
    when 'membership.confirmed' then 2
    when 'payment.received' then 0
    when 'payment.credit' then 0
    else 1
  end
$$;

-- Money in (and refunds): how much, how, the journal number and receipt; a
-- package on credit, and the credit paid later.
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
  if tg_op = 'INSERT' and new.method = 'credit' then
    perform public.gym_audit(new.venue_id, 'payment.credit', public.gym_audit_nu(new.amount) || ' on credit to ' || v_name,
                             public.gym_audit_nu(new.amount) || ' on credit, to pay' || coalesce(' · receipt ' || new.receipt_no, ''),
                             v_sub.gym_member_id, v_name, new.amount);
  elsif tg_op = 'INSERT' then
    perform public.gym_audit(new.venue_id, 'payment.received', 'Received ' || public.gym_audit_nu(new.amount) || ' from ' || v_name,
                             public.gym_audit_nu(new.amount) || ' ' || v_how || coalesce(' · receipt ' || new.receipt_no, ''),
                             v_sub.gym_member_id, v_name, new.amount);
  elsif new.status = 'refunded' and old.status <> 'refunded' then
    perform public.gym_audit(new.venue_id, 'payment.refunded', 'Refunded ' || public.gym_audit_nu(new.amount) || ' to ' || v_name,
                             coalesce('Receipt ' || new.receipt_no, ''), v_sub.gym_member_id, v_name, new.amount);
  elsif new.credit_paid_at is not null and old.credit_paid_at is null then
    perform public.gym_audit(new.venue_id, 'payment.credit_paid', 'Received ' || public.gym_audit_nu(new.amount) || ' from ' || v_name
                             || ' (credit paid)',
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
