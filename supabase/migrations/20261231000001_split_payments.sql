-- =====================================================================
-- Split payment, and when credit is due.
--   * A package or a counter sale on credit says by when it is to be paid:
--     payments.due_on (and sales.due_on). Asked for on every new credit;
--     older ones have none.
--   * Part may be paid now and the rest left on credit (Nu. 15,000: 10,000
--     now, 5,000 by a date). The part paid now is a payment and receipt of
--     its own, by how it was paid; the rest is the payment on credit, and
--     what settle_credit() marks paid. So takings, what is owed and the bank
--     book each count the right part. A counter sale stays one sale:
--     sales.paid_now, _method, _reference, _payment_id say what was paid.
--   * credit_terms(total, terms) checks {due_on, paid_now, paid_now_method,
--     paid_now_reference}, given as gym_renew_member's credit, or 'credit'
--     in gym_register_member's and sales_record_sale's details.
--   * Voiding a split sale gives both parts back; the cash paid now counts
--     in the drawer it was sold from.
--   * mBoB is no longer offered (it is a bank transfer). What was recorded
--     by it stays as it was. An account marked only for mBoB takes the bank
--     transfers, unless another does.
-- Otherwise as in 20261211000003, 20261211000004, 20261213000001 and
-- 20261222000001. Safe to re-run.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Columns
-- ---------------------------------------------------------------------

alter table public.payments add column if not exists due_on date;
alter table public.sales add column if not exists due_on date;
alter table public.sales add column if not exists paid_now int not null default 0;
alter table public.sales add column if not exists paid_now_method text;
alter table public.sales add column if not exists paid_now_reference text;
alter table public.sales add column if not exists paid_now_payment_id uuid
  constraint sales_paid_now_payment_id_fkey references public.payments (id) on delete set null;
do $$ begin
  alter table public.payments add constraint payments_due_on_credit check (due_on is null or method = 'credit');
exception when duplicate_object then null;
end $$;
do $$ begin
  alter table public.sales add constraint sales_split_valid check (
    (due_on is null or method = 'credit')
    and ((paid_now = 0 and paid_now_method is null and paid_now_reference is null)
         or (method = 'credit' and paid_now > 0 and paid_now < total and paid_now_method is not null
             and paid_now_method in ('mbob', 'cash', 'bank', 'other')
             and coalesce(char_length(paid_now_reference), 0) <= 100)));
exception when duplicate_object then null;
end $$;

-- ---------------------------------------------------------------------
-- 2. The terms of a credit
-- ---------------------------------------------------------------------

-- Checks [terms] of [total] sold on credit: due_on (today to two years on),
-- and for a split paid_now (less than the total), how, and its reference.
create or replace function public.credit_terms(total int, terms jsonb)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  v_due_text text := nullif(trim(coalesce(terms ->> 'due_on', '')), '');
  v_due date;
  v_now_text text := coalesce(nullif(trim(coalesce(terms ->> 'paid_now', '')), ''), '0');
  v_now int;
  v_method text := nullif(trim(coalesce(terms ->> 'paid_now_method', '')), '');
  v_reference text := nullif(trim(coalesce(terms ->> 'paid_now_reference', '')), '');
begin
  if v_due_text is null or v_due_text !~ '^\d{4}-\d{2}-\d{2}$' then
    raise exception 'Choose the date the credit is to be paid by.';
  end if;
  v_due := v_due_text::date;
  if v_due < public.bhutan_today() then
    raise exception 'The credit can''t be due before today.';
  end if;
  if v_due > public.bhutan_today() + 730 then
    raise exception 'The credit must be due within two years.';
  end if;
  if v_now_text !~ '^\d{1,8}$' then
    raise exception 'Enter what they pay now in whole Ngultrum.';
  end if;
  v_now := v_now_text::int;
  if v_now = 0 then
    return jsonb_build_object('due_on', v_due, 'paid_now', 0);
  end if;
  if v_now >= total then
    raise exception 'What they pay now must be less than the total: the rest goes on credit.';
  end if;
  if v_method is null or v_method not in ('mbob', 'cash', 'bank', 'other') then
    raise exception 'Choose how they pay the part they pay now.';
  end if;
  if char_length(v_reference) > 100 then
    raise exception 'Keep the reference under 100 characters.';
  end if;
  return jsonb_build_object('due_on', v_due, 'paid_now', v_now, 'paid_now_method', v_method, 'paid_now_reference', v_reference);
end;
$$;
revoke execute on function public.credit_terms(int, jsonb) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 3. Selling a package
-- ---------------------------------------------------------------------

drop function if exists public.gym_add_membership(public.gym_members, uuid, int, date, int, text, text, jsonb, uuid);
drop function if exists public.gym_renew_member(uuid, uuid, int, int, text, text, jsonb, uuid);

create or replace function public.gym_add_membership(member public.gym_members, plan_id uuid, months integer, start date, amount integer, method text, reference text, discount jsonb default null::jsonb, at_venue uuid default null, credit jsonb default null)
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
  v_terms jsonb;
  v_now int := 0;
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
  if p_amount > 0 and p_method = 'credit' then
    v_terms := public.credit_terms(p_amount, gym_add_membership.credit);
    v_now := (v_terms ->> 'paid_now')::int;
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
    -- A split: what they pay now is a payment (and receipt) of its own; the
    -- rest is the one on credit, which the package points to.
    if v_now > 0 then
      insert into public.payments (venue_id, module_key, reference_id, amount, method, reference, recorded_by, payer_name)
      values (v_at, 'gym_membership', v_sub, v_now, v_terms ->> 'paid_now_method', v_terms ->> 'paid_now_reference',
              (select auth.uid()), p_member.full_name);
    end if;
    insert into public.payments (venue_id, module_key, reference_id, amount, method, reference, recorded_by, payer_name, due_on)
    values (v_at, 'gym_membership', v_sub, p_amount - v_now, p_method, p_reference, (select auth.uid()),
            p_member.full_name, (v_terms ->> 'due_on')::date)
    returning payments.id into v_payment;
    update public.gym_subscriptions s set payment_id = v_payment where s.id = v_sub;
  end if;

  return jsonb_build_object('subscription_id', v_sub, 'start_date', p_start, 'end_date', v_end, 'status', v_status,
                            'payment_id', v_payment);
end;
$$;
revoke execute on function public.gym_add_membership(public.gym_members, uuid, int, date, int, text, text, jsonb, uuid, jsonb)
  from public, anon, authenticated;

create or replace function public.gym_renew_member(gym_member_id uuid, plan_id uuid, months integer, amount integer, method text default null::text, reference text default null::text, discount jsonb default null::jsonb, at_venue uuid default null, credit jsonb default null)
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
  v_pay public.payments;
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
                                            gym_renew_member.discount, gym_renew_member.at_venue, gym_renew_member.credit);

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
      select * into v_pay from public.payments p where p.id = (v_membership ->> 'payment_id')::uuid;
      perform public.notify(v_user, 'gym_membership',
        case when v_pay.amount < gym_renew_member.amount then 'Your package was renewed, part on credit'
             else 'Your package was renewed on credit' end,
        v_gym || case when v_pay.amount < gym_renew_member.amount
                      then ' received Nu. ' || (gym_renew_member.amount - v_pay.amount) || ' for your package. Nu. ' || v_pay.amount
                      else ' renewed your package on credit: Nu. ' || v_pay.amount end
          || ' to pay by ' || to_char(v_pay.due_on, 'FMDD Mon YYYY') || '. ' || v_runs,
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
revoke execute on function public.gym_renew_member(uuid, uuid, int, int, text, text, jsonb, uuid, jsonb) from public, anon;
grant execute on function public.gym_renew_member(uuid, uuid, int, int, text, text, jsonb, uuid, jsonb) to authenticated;

create or replace function public.gym_register_member(venue_id uuid, details jsonb, plan_id uuid default null::uuid, months integer default null::integer, amount integer default 0, method text default null::text, reference text default null::text, person_qr text default null::text, join_request_id uuid default null::uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_venue uuid := gym_register_member.venue_id;
  v_venue public.venues;
  m public.gym_members;
  v public.people;
  j public.gym_join_requests;
  v_existing_name text;
  v_existing_code text;
  v_existing_until date;
  v_membership jsonb;
begin
  v_venue := public.gym_require_gym(p_venue);
  if not public.has_venue_permission(p_venue, 'gym.register')
     and not (gym_register_member.join_request_id is null
              and nullif(trim(coalesce(gym_register_member.person_qr, '')), '') is null
              and public.has_venue_permission(p_venue, 'gym.classes')) then
    raise exception 'Only the gym''s staff who register members can do this.';
  end if;

  m := public.gym_member_from_details(details);

  -- Who: the person who asked to join, or whose QR code was shown, or someone new.
  if gym_register_member.join_request_id is not null then
    select * into j from public.gym_join_requests r
    where r.id = gym_register_member.join_request_id and r.venue_id = p_venue
    for update;
    if not found or j.status <> 'pending' then
      raise exception 'That request isn''t waiting any more.';
    end if;
    select * into v from public.people p where p.id = j.person_id;
    v := public.person_current(v);
  elsif nullif(trim(coalesce(gym_register_member.person_qr, '')), '') is not null then
    v := public.person_by_token(gym_register_member.person_qr);
    if v.id is null then
      raise exception 'This QR code isn''t valid any more.';
    end if;
  end if;
  if v.id is not null then
    perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_venue.organisation_id::text || ':' || v.id::text, 0));
    if exists (select 1 from public.gym_members g where g.person_id = v.id and g.venue_id = any(public.organisation_branches(p_venue))) then
      raise exception '% is registered here already. Open their page to renew their package.', public.person_name(v);
    end if;
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_venue.organisation_id::text || ':' || m.phone, 0));
  select c.full_name, c.member_code, c.expires_on
    into v_existing_name, v_existing_code, v_existing_until
  from (
    select g.full_name, g.code as member_code, max(s.end_date) as expires_on
    from public.gym_members g
    join public.gym_subscriptions s on s.gym_member_id = g.id
    where g.venue_id = any(public.organisation_branches(p_venue)) and g.phone = m.phone
      and s.status = 'active' and s.end_date >= public.bhutan_today()
    group by g.id, g.full_name, g.code
    union all
    select coalesce(nullif(trim(p.full_name), ''), 'Member'), null::text, max(s.end_date)
    from public.profiles p
    join public.gym_subscriptions s on s.member_id = p.id
    where s.venue_id = any(public.organisation_branches(p_venue)) and p.phone = m.phone and p.id is distinct from v.user_id
      and s.status = 'active' and s.end_date >= public.bhutan_today()
    group by p.id, p.full_name
  ) c
  order by c.expires_on desc
  limit 1;
  if v_existing_until is not null then
    raise exception 'This phone number belongs to % (%) until %. Register it again after the package expires.',
      v_existing_name, coalesce(v_existing_code, 'account member'), to_char(v_existing_until, 'FMDD Mon YYYY');
  end if;

  if v.id is null then
    insert into public.people (qr_token, full_name, email, phone, created_by)
    values (public.gym_new_qr_token(), m.full_name, m.email, m.phone, (select auth.uid()))
    returning * into v;
  elsif v.user_id is null then
    -- Someone without an account: what the desk writes is all they have.
    update public.people p set full_name = m.full_name, email = coalesce(m.email, p.email), phone = m.phone
    where p.id = v.id
    returning * into v;
  end if;

  m.id := gen_random_uuid();
  m.venue_id := p_venue;
  m.person_id := v.id;
  m.code := public.gym_new_member_code();
  m.qr_token := public.gym_new_qr_token();
  m.created_by := (select auth.uid());
  m.created_at := now();
  m.updated_at := now();
  insert into public.gym_members select m.*;

  if gym_register_member.plan_id is not null then
    v_membership := public.gym_add_membership(m, gym_register_member.plan_id, gym_register_member.months, m.joined_on,
                                              coalesce(gym_register_member.amount, 0), gym_register_member.method,
                                              gym_register_member.reference, gym_register_member.details -> 'discount', null,
                                              gym_register_member.details -> 'credit');
  end if;

  if j.id is not null then
    update public.gym_join_requests r set status = 'approved', gym_member_id = m.id, decided_by = (select auth.uid()),
      decided_at = now()
    where r.id = j.id;
  end if;
  -- Someone with an account sees the gym in their app.
  perform public.notify(v.user_id, 'gym_membership', 'Welcome to ' || v_venue.name,
                        case when j.id is not null then 'Your request to join was approved.'
                             else 'You''re now a member. Show your Health Pro QR code at the front desk.' end,
                        '/gyms/my');

  return jsonb_build_object('gym_member_id', m.id, 'code', m.code, 'qr_token', v.qr_token, 'person_id', v.id,
                            'membership', v_membership);
end;
$$;

-- ---------------------------------------------------------------------
-- 4. A counter sale, voiding it, and the drawer's cash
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
  v_exempt boolean;
  v_subtotal bigint := 0;
  v_taxable bigint := 0;
  v_discount_text text := nullif(trim(coalesce(d ->> 'discount', '')), '');
  v_discount int := 0;
  v_gst_on boolean;
  v_gst_number text;
  v_gst_rate int;
  v_rate int := 0;
  v_gst int := 0;
  v_total bigint;
  v_expected_text text := nullif(trim(coalesce(d ->> 'expected_total', '')), '');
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
  v_terms jsonb;
  v_now int := 0;
  v_now_payment uuid;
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
      v_exempt := v_item.gst_exempt;
    else
      v_name := regexp_replace(trim(coalesce(v_line ->> 'name', '')), '\s+', ' ', 'g');
      if char_length(v_name) not between 1 and 80 then
        raise exception 'Name what is being sold (up to 80 characters).';
      end if;
      if coalesce(v_line ->> 'price', '') !~ '^\d{1,8}$' or (v_line ->> 'price')::int not between 1 and 10000000 then
        raise exception 'Enter a price from Nu. 1 for %.', v_name;
      end if;
      v_price := (v_line ->> 'price')::int;
      v_exempt := coalesce(v_line ->> 'gst_exempt', '') = 'true';
    end if;
    v_subtotal := v_subtotal + v_price::bigint * v_qty;
    if not v_exempt then
      v_taxable := v_taxable + v_price::bigint * v_qty;
    end if;
    v_rows := v_rows || jsonb_build_object('item_id', v_line ->> 'item_id', 'name', v_name, 'price', v_price,
                                           'quantity', v_qty, 'gst_exempt', v_exempt);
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

  -- GST, when the organisation charges it.
  select s.gst_registered, s.gst_number, s.gst_rate into v_gst_on, v_gst_number, v_gst_rate
  from public.sales_settings s
  join public.venues v on v.organisation_id = s.organisation_id
  where v.id = v_venue;
  if coalesce(v_gst_on, false) then
    v_rate := v_gst_rate;
    v_gst := public.sales_gst_of(v_subtotal, v_taxable, v_discount, v_rate);
  else
    v_gst_number := null;
  end if;
  v_total := v_subtotal - v_discount + v_gst;

  if v_total > 10000000 then
    raise exception 'That is more than one sale can take (Nu. 1,00,00,000).';
  end if;
  if v_expected_text is not null and (v_expected_text !~ '^\d{1,9}$' or v_expected_text::bigint <> v_total) then
    raise exception 'The price list or GST has just changed: this sale now comes to Nu. %. Check the ticket and charge again.', v_total;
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

  if v_method = 'credit' then
    v_terms := public.credit_terms(v_total::int, d -> 'credit');
    v_now := (v_terms ->> 'paid_now')::int;
  end if;

  -- A split: what they pay now is a payment of its own; the sale's payment is the rest, on credit.
  if v_now > 0 then
    insert into public.payments (venue_id, module_key, reference_id, amount, method, reference, recorded_by, payer_name)
    values (v_venue, 'sales_counter', v_sale, v_now, v_terms ->> 'paid_now_method', v_terms ->> 'paid_now_reference', v_me, v_customer)
    returning id into v_now_payment;
  end if;
  insert into public.payments (venue_id, module_key, reference_id, amount, method, reference, recorded_by, payer_name, due_on)
  values (v_venue, 'sales_counter', v_sale, v_total::int - v_now, v_method, v_reference, v_me, v_customer, (v_terms ->> 'due_on')::date)
  returning id, receipt_no into v_payment, v_receipt;

  insert into public.sales (id, venue_id, shift_id, payment_id, receipt_no, customer_name, member_id, customer_phone,
                            subtotal, discount, gst, gst_rate, gst_number, total, method, reference, sold_by,
                            due_on, paid_now, paid_now_method, paid_now_reference, paid_now_payment_id)
  values (v_sale, v_venue, v_shift, v_payment, v_receipt, v_customer, v_member, v_phone,
          v_subtotal::int, v_discount, v_gst, v_rate, v_gst_number, v_total::int, v_method, v_reference, v_me,
          (v_terms ->> 'due_on')::date, v_now, v_terms ->> 'paid_now_method', v_terms ->> 'paid_now_reference', v_now_payment);

  insert into public.sale_lines (sale_id, item_id, name, unit_price, quantity, line_total, gst_exempt)
  select v_sale, nullif(r ->> 'item_id', '')::uuid, r ->> 'name', (r ->> 'price')::int, (r ->> 'quantity')::int,
         (r ->> 'price')::int * (r ->> 'quantity')::int, (r ->> 'gst_exempt')::boolean
  from jsonb_array_elements(v_rows) r;

  return v_sale;
end;
$$;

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
    raise exception 'Only those with Sales management can void a sale.';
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
  update public.payments p set status = 'refunded' where p.id in (v_sale.payment_id, v_sale.paid_now_payment_id);
end;
$$;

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
         + coalesce((select sum(x.paid_now) from public.sales x
                     where x.shift_id = s.id and x.paid_now_method = 'cash' and x.status = 'completed'), 0)::int
         + coalesce((select sum(x.total - x.paid_now) from public.sales x
                     where x.credit_paid_shift_id = s.id and x.credit_paid_method = 'cash'
                       and x.status = 'completed'), 0)::int
  from public.sales_shifts s where s.id = sales_expected_cash.shift_id
$$;

create or replace function public.credit_cash(shift public.sales_shifts)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select case when public.has_venue_permission(shift.venue_id, 'sales.counter')
                   or public.has_venue_permission(shift.venue_id, 'sales.manage')
              then coalesce((select sum(x.total - x.paid_now) from public.sales x
                             where x.credit_paid_shift_id = shift.id and x.credit_paid_method = 'cash'
                               and x.status = 'completed'), 0)::int end
$$;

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
  v_other public.payments;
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
  -- The other part of a split package.
  if v_sub.id is not null then
    select * into v_other from public.payments p
    where p.reference_id = v_sub.id and p.module_key = 'gym_membership' and p.id <> v_pay.id
    order by p.created_at desc limit 1;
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
    'credit_paid_reference', v_pay.credit_paid_reference,
    'due_on', v_pay.due_on,
    'other_part', case when v_other.id is not null then jsonb_build_object(
      'receipt_no', v_other.receipt_no, 'amount', v_other.amount, 'method', v_other.method, 'reference', v_other.reference,
      'due_on', v_other.due_on, 'credit_paid_at', v_other.credit_paid_at) end
  );
end;
$$;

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
                             public.gym_audit_nu(new.amount) || ' on credit, to pay'
                             || coalesce(' by ' || public.gym_audit_day(new.due_on), '') || coalesce(' · receipt ' || new.receipt_no, ''),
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

-- ---------------------------------------------------------------------
-- 6. Bank transfers in place of mBoB
-- ---------------------------------------------------------------------

update public.office_bank_accounts a set receives_transfers = true
where a.receives_mbob and a.is_active and not a.receives_transfers
  and not exists (select 1 from public.office_bank_accounts b
                  where b.organisation_id = a.organisation_id and b.is_active and b.receives_transfers);
