-- Packages and memberships belong to the organisation, not to one branch.
--   * Packages (gym_plans) and offers (gym_offers): one list for the whole
--     organisation. A row keeps the branch that made it (venue_id); every
--     branch shows and sells it, and whoever manages packages at any branch
--     (gym.plans) changes it.
--   * Members (gym_members): one membership for the whole organisation. The
--     branch that registered them is their home branch (venue_id, also on
--     their packages, pauses and progress). They check in, renew, pause and
--     book classes at any branch; every branch's staff see them (gym.members)
--     and look after them as their role there allows.
--   * A visit stays at the branch they came to (gym_check_ins.venue_id) and
--     a payment at the branch that took it (payments.venue_id, its receipt
--     number and income): gym_renew_member and gym_add_membership take
--     at_venue, and a confirmed online payment is the branch's it was sent to.
--   * A member of one branch isn't registered again at another: check-in
--     finds them, and Register member says they're registered already.
--     Anyone registered at two branches before this keeps both; check-in
--     uses the one whose package covers today, then the one at that branch.
--   * Trainers stay with their branch: a member's trainer is from their home
--     branch. Visits, income, expenses, settings, classes, enquiries and
--     receipt numbers stay per branch.
-- Every function below is as it was, with only its branch checks widened to
-- the organisation. Safe to re-run.

-- ---------------------------------------------------------------------
-- 1. Helpers
-- ---------------------------------------------------------------------

-- [venue] and the other branches of its organisation.
create or replace function public.organisation_branches(venue uuid)
returns uuid[]
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(array_agg(w.id order by w.created_at, w.id), array[venue])
  from public.venues v
  join public.venues w on w.organisation_id = v.organisation_id
  where v.id = venue;
$$;

-- [perm] at [venue] or at another branch of its organisation.
create or replace function public.has_permission_in_organisation(venue uuid, perm text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.has_venue_permission(venue, perm)
      or exists (select 1 from unnest(public.organisation_branches(venue)) b(id)
                 where b.id <> venue and public.has_venue_permission(b.id, perm));
$$;

-- On the staff of [venue] or of another branch of its organisation.
create or replace function public.is_staff_in_organisation(venue uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from unnest(public.organisation_branches(venue)) b(id) where public.is_venue_staff(b.id));
$$;

-- Whether [venue]'s organisation has a verified place: its packages are shown.
create or replace function public.gym_organisation_shown(venue uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.venues w
                 where w.id = any(public.organisation_branches(venue)) and w.verification_status = 'verified');
$$;

-- [person]'s registration in [venue]'s organisation: the one whose package
-- covers today, then the one at [venue], then the first.
create or replace function public.gym_organisation_member(venue uuid, person uuid)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select g.id from public.gym_members g
  where g.person_id = person and g.venue_id = any(public.organisation_branches(venue))
  order by exists (select 1 from public.gym_subscriptions s
                   where s.gym_member_id = g.id and s.status = 'active'
                     and public.bhutan_today() between s.start_date and s.end_date) desc,
           g.venue_id = venue desc, g.created_at, g.id
  limit 1;
$$;

-- Selling and renewing take the branch that takes the money (at_venue).
drop function if exists public.gym_add_membership(public.gym_members, uuid, int, date, int, text, text, jsonb);
drop function if exists public.gym_renew_member(uuid, uuid, int, int, text, text, jsonb);

-- ---------------------------------------------------------------------
-- 2. Selling a package: any of the organisation's packages, paid at the branch that took it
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
  if p_amount > 0 and (p_method is null or p_method not in ('mbob', 'cash', 'bank', 'other')) then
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
    if coalesce(gym_renew_member.amount, 0) > 0 then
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

create or replace function public.gym_confirm_payment_claim(claim_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  c public.gym_payment_claims;
  v_membership jsonb;
begin
  select * into c from public.gym_payment_claims x where x.id = gym_confirm_payment_claim.claim_id for update;
  if not found or not public.has_venue_permission(c.venue_id, 'gym.payments') then
    raise exception 'Only the gym''s staff who take payments can confirm them.';
  end if;
  if c.status <> 'pending' then
    raise exception 'That payment has been answered already.';
  end if;
  v_membership := public.gym_renew_member(c.gym_member_id, c.plan_id, c.months, c.amount, 'bank', c.jrn, null, c.venue_id);
  update public.gym_payment_claims x set status = 'confirmed', decided_by = (select auth.uid()), decided_at = now(),
    subscription_id = (v_membership ->> 'subscription_id')::uuid, payment_id = (v_membership ->> 'payment_id')::uuid
  where x.id = c.id;
  return v_membership;
end;
$$;

create or replace function public.gym_claim_payment(venue_id uuid, plan_id uuid, months integer, amount integer, jrn text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  uid uuid := (select auth.uid());
  v_venue public.venues;
  v public.people;
  v_member public.gym_members;
  v_plan public.gym_plans;
  v_jrn text := upper(regexp_replace(coalesce(gym_claim_payment.jrn, ''), '\s', '', 'g'));
  v_id uuid;
begin
  if uid is null then
    raise exception 'Sign in to pay.';
  end if;
  v_venue := public.gym_require_gym(gym_claim_payment.venue_id);
  if public.gym_payment_account(v_venue.id) is null then
    raise exception '% hasn''t set up its bank account for online payments yet. Pay at the front desk.', v_venue.name;
  end if;
  v := public.person_for_user(uid);
  select * into v_member from public.gym_members g where g.id = public.gym_organisation_member(v_venue.id, v.id);
  if not found then
    raise exception 'You''re not a member of % yet. Ask to join first.', v_venue.name;
  end if;
  perform 1 from public.gym_members g where g.id = v_member.id for update;
  select * into v_plan from public.gym_plans p where p.id = gym_claim_payment.plan_id and p.venue_id = any(public.organisation_branches(v_venue.id));
  if not found or not v_plan.is_active then
    raise exception 'Choose one of the gym''s packages.';
  end if;
  if gym_claim_payment.months is null or gym_claim_payment.months not between 1 and 24 then
    raise exception 'Choose how many months (1 to 24).';
  end if;
  if gym_claim_payment.amount is null or gym_claim_payment.amount not between 1 and 1000000 then
    raise exception 'Enter the amount you paid.';
  end if;
  if v_jrn !~ '^[0-9A-Z/-]{4,40}$' then
    raise exception 'Enter the journal number (JRN) from your bank''s receipt.';
  end if;
  if exists (select 1 from public.gym_payment_claims c where c.gym_member_id = v_member.id and c.status = 'pending') then
    raise exception 'You''ve sent a payment already. Wait for % to confirm it, or take it back.', v_venue.name;
  end if;
  if exists (select 1 from public.gym_payment_claims c
             where c.venue_id = v_venue.id and c.jrn = v_jrn and c.status in ('pending', 'confirmed'))
     or exists (select 1 from public.payments p
                where p.venue_id = v_venue.id and upper(replace(p.reference, ' ', '')) = v_jrn) then
    raise exception 'That journal number has been used at % already.', v_venue.name;
  end if;

  insert into public.gym_payment_claims (venue_id, gym_member_id, user_id, plan_id, plan_name, months, amount, jrn, channel)
  values (v_venue.id, v_member.id, uid, v_plan.id, v_plan.name, gym_claim_payment.months, gym_claim_payment.amount, v_jrn,
          'bank_account')
  returning id into v_id;
  perform public.notify_venue_permission(
    v_venue.id, 'gym.payments', 'gym_membership', 'Payment to confirm',
    v_member.full_name || ' paid Nu. ' || gym_claim_payment.amount || ' online for ' || v_plan.name || ' (JRN ' || v_jrn
      || '). Check it with the bank.',
    '/gyms/' || v_venue.id || '/manage/payments'
  );
  return v_id;
end;
$$;

-- ---------------------------------------------------------------------
-- 3. Check-in at any branch
-- ---------------------------------------------------------------------

create or replace function public.gym_check_in_by_code(venue_id uuid, code text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_venue uuid := gym_check_in_by_code.venue_id;
  p_code text := upper(regexp_replace(coalesce(gym_check_in_by_code.code, ''), '[\s-]', '', 'g'));
  v_registered public.gym_members;
  v_member uuid;
  v public.people;
  v_here uuid;
begin
  if not public.has_venue_permission(p_venue, 'gym.check_in') then
    raise exception 'Only the gym''s staff can check members in.';
  end if;
  select * into v_registered from public.gym_members g where g.code = p_code;
  if found then
    if not (v_registered.venue_id = any(public.organisation_branches(p_venue))) then
      raise exception 'Member % is registered at another gym. Scan their Health Pro QR code to add them here.', p_code;
    end if;
    return public.gym_check_in_registered(p_venue, v_registered.id);
  end if;
  select p.id into v_member from public.profiles p where p.member_code = p_code;
  if v_member is null then
    raise exception 'No member has the code %.', p_code;
  end if;
  select * into v from public.people p where p.user_id = v_member;
  if public.gym_trainer_verified(p_venue, v_member) then
    return public.gym_trainer_arrived(p_venue, v_member, v.qr_token);
  end if;
  v_here := public.gym_organisation_member(p_venue, v.id);
  if v_here is not null then
    return public.gym_check_in_registered(p_venue, v_here);
  end if;
  return public.gym_check_in(p_venue, v_member);
end;
$$;

create or replace function public.gym_check_in_by_phone(venue_id uuid, phone text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_venue uuid := gym_check_in_by_phone.venue_id;
  p_phone text := regexp_replace(coalesce(gym_check_in_by_phone.phone, ''), '[\s()-]', '', 'g');
  v_registered public.gym_members;
  v_member uuid;
begin
  if not public.has_venue_permission(p_venue, 'gym.check_in') then
    raise exception 'Only the gym''s staff can check members in.';
  end if;

  if p_phone ~ '^[0-9]{8}$' then
    p_phone := '+975' || p_phone;
  elsif p_phone ~ '^[0-9]{8,15}$' then
    p_phone := '+' || p_phone;
  end if;
  if p_phone !~ '^\+[0-9]{8,15}$' then
    raise exception 'Enter a valid phone number, e.g. 17123456.';
  end if;

  select g.* into v_registered
  from public.gym_members g
  where g.venue_id = any(public.organisation_branches(p_venue)) and g.phone = p_phone
  order by
    case
      when exists (
        select 1 from public.gym_subscriptions s
        where s.gym_member_id = g.id and s.status = 'active'
          and s.start_date <= public.bhutan_today() and s.end_date >= public.bhutan_today()
      ) then 0
      when exists (
        select 1 from public.gym_subscriptions s
        where s.gym_member_id = g.id and s.status = 'active'
          and s.end_date >= public.bhutan_today()
      ) then 1
      else 2
    end,
    g.created_at desc
  limit 1;
  if found then
    return public.gym_check_in_registered(p_venue, v_registered.id);
  end if;

  select p.id into v_member
  from public.profiles p
  where p.phone = p_phone
    and exists (
      select 1 from public.gym_subscriptions s
      where s.venue_id = p_venue and s.member_id = p.id
    )
  order by p.id
  limit 1;
  if v_member is null then
    raise exception 'No member with that phone number is registered at this gym.';
  end if;
  return public.gym_check_in(p_venue, v_member);
end;
$$;

create or replace function public.gym_check_in_person_at(venue uuid, person public.people, token text)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_member uuid;
begin
  if person.id is null then
    raise exception 'This QR code isn''t valid any more. Ask for their member code, or give them a new card.';
  end if;
  v_member := public.gym_organisation_member(venue, person.id);
  if v_member is not null then
    return public.gym_check_in_registered(venue, v_member);
  end if;
  if person.user_id is not null and exists (
    select 1 from public.gym_subscriptions s where s.venue_id = venue and s.member_id = person.user_id
  ) then
    return public.gym_check_in(venue, person.user_id);
  end if;
  return jsonb_build_object('not_member', true, 'member_name', public.person_name(person), 'person_token', token);
end;
$$;

create or replace function public.gym_check_in_registered(venue uuid, gym_member uuid)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_today date := public.bhutan_today();
  v_member public.gym_members;
  v_sub public.gym_subscriptions;
  v_other public.gym_subscriptions;
  v_pause public.gym_membership_pauses;
  v_earlier int;
begin
  select * into v_member from public.gym_members m where m.id = gym_member and m.venue_id = any(public.organisation_branches(venue));
  if not found then
    raise exception 'That member isn''t registered at this gym.';
  end if;
  select * into v_pause from public.gym_membership_pauses p
  where p.gym_member_id = v_member.id and v_today between p.start_date and p.end_date
  limit 1;
  if v_pause.id is not null then
    raise exception '%''s membership is paused until %. Resume it on their page to let them in.', v_member.full_name,
      to_char(v_pause.end_date, 'FMDD Mon YYYY');
  end if;
  select * into v_sub from public.gym_subscriptions s
  where s.gym_member_id = v_member.id and s.status = 'active' and s.start_date <= v_today and s.end_date >= v_today
  order by s.end_date desc
  limit 1;
  if v_sub.id is null then
    select * into v_other from public.gym_subscriptions s
    where s.gym_member_id = v_member.id and s.status in ('active', 'expired')
    order by case when s.status = 'active' then 0 else 1 end, s.end_date desc
    limit 1;
    if v_other.id is null then
      raise exception '% has no package yet. Sell them one on their page.', v_member.full_name;
    elsif v_other.status = 'active' then
      raise exception '%''s package starts on %.', v_member.full_name, to_char(v_other.start_date, 'FMDD Mon YYYY');
    else
      raise exception '%''s package ended on %. Renew it on their page.', v_member.full_name,
        to_char(v_other.end_date, 'FMDD Mon YYYY');
    end if;
  end if;

  select count(*) into v_earlier from public.gym_check_ins c
  where c.gym_member_id = v_member.id and (c.checked_in_at at time zone 'Asia/Thimphu')::date = v_today;
  insert into public.gym_check_ins (venue_id, gym_member_id, subscription_id, recorded_by)
  values (venue, v_member.id, v_sub.id, (select auth.uid()));

  return jsonb_build_object(
    'member_name', v_member.full_name,
    'member_code', v_member.code,
    'gym_member_id', v_member.id,
    'photo_path', v_member.photo_path,
    'medical_notes', v_member.medical_notes,
    'plan_name', v_sub.plan_name,
    'end_date', v_sub.end_date,
    'days_left', v_sub.end_date - v_today + 1,
    'earlier_today', v_earlier
  );
end;
$$;

-- ---------------------------------------------------------------------
-- 4. Registering and joining: once per organisation
-- ---------------------------------------------------------------------

create or replace function public.gym_person_details(venue_id uuid, qr_token text default null::text, join_request_id uuid default null::uuid)
returns jsonb
language plpgsql
STABLE SECURITY DEFINER
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_venue uuid := gym_person_details.venue_id;
  v public.people;
  j public.gym_join_requests;
  v_last public.gym_members;
  v_here uuid;
  v_profile public.profiles;
  v_details jsonb;
begin
  perform public.gym_require_gym(p_venue);
  if not public.has_venue_permission(p_venue, 'gym.register') then
    raise exception 'Only the gym''s staff who register members can do this.';
  end if;
  if gym_person_details.join_request_id is not null then
    select * into j from public.gym_join_requests r
    where r.id = gym_person_details.join_request_id and r.venue_id = p_venue;
    if not found or j.status <> 'pending' then
      raise exception 'That request isn''t waiting any more.';
    end if;
    select * into v from public.people p where p.id = j.person_id;
    v := public.person_current(v);
  else
    v := public.person_by_token(gym_person_details.qr_token);
  end if;
  if v.id is null then
    raise exception 'This QR code isn''t valid any more.';
  end if;

  v_here := public.gym_organisation_member(p_venue, v.id);
  select * into v_last from public.gym_members g where g.person_id = v.id order by g.updated_at desc limit 1;
  if v_last.id is not null then
    v_details := public.gym_member_details_json(v_last);
  else
    select * into v_profile from public.profiles p where p.id = v.user_id;
    v_details := jsonb_build_object(
      'full_name', public.person_name(v), 'phone', coalesce(v_profile.phone, v.phone),
      'email', coalesce(v_profile.email, v.email)
    );
  end if;
  return jsonb_build_object(
    'person_id', v.id, 'full_name', public.person_name(v), 'details', v_details,
    'gym_member_id', v_here, 'plan_id', j.plan_id, 'message', j.message
  );
end;
$$;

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
                                              gym_register_member.reference, gym_register_member.details -> 'discount');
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

create or replace function public.gym_request_to_join(venue_id uuid, plan_id uuid default null::uuid, message text default null::text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  uid uuid := (select auth.uid());
  v_venue public.venues;
  v public.people;
  v_id uuid;
  v_message text := nullif(left(trim(coalesce(gym_request_to_join.message, '')), 500), '');
  v_desk boolean;
begin
  if uid is null then
    raise exception 'Sign in to ask to join.';
  end if;
  v_venue := public.gym_require_gym(gym_request_to_join.venue_id);
  if not v_venue.is_verified then
    raise exception '% isn''t taking members on Health Pro yet.', v_venue.name;
  end if;
  v := public.person_for_user(uid);
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_venue.organisation_id::text || ':' || v.id::text, 0));
  if exists (select 1 from public.gym_members g where g.person_id = v.id and g.venue_id = any(public.organisation_branches(v_venue.id))) then
    raise exception 'You''re already a member of %. Ask the front desk there to renew your package.', v_venue.name;
  end if;
  if exists (select 1 from public.gym_join_requests j
             where j.person_id = v.id and j.venue_id = v_venue.id and j.status = 'pending') then
    raise exception 'You''ve already asked to join %. The front desk will answer soon.', v_venue.name;
  end if;
  if gym_request_to_join.plan_id is not null and not exists (
    select 1 from public.gym_plans p
    where p.id = gym_request_to_join.plan_id and p.venue_id = any(public.organisation_branches(v_venue.id)) and p.is_active
  ) then
    raise exception 'Choose one of the gym''s packages.';
  end if;

  insert into public.gym_join_requests (venue_id, person_id, user_id, plan_id, message)
  values (v_venue.id, v.id, uid, gym_request_to_join.plan_id, v_message)
  returning id into v_id;
  v_desk := (public.gym_settings_of(v_venue.id)).join_approval = 'desk';
  insert into public.notifications (user_id, module_key, title, body, link)
  select s.user_id, 'gym_membership', 'New request to join',
         public.person_name(v) || ' asked to join ' || v_venue.name || '.',
         '/gyms/' || v_venue.id || '/manage/requests'
  from public.venue_staff s
  where s.venue_id = v_venue.id and s.user_id is distinct from uid
    and public.user_has_venue_permission(s.user_id, v_venue.id, 'gym.register')
    and (v_desk or public.user_has_venue_permission(s.user_id, v_venue.id, 'gym.approve_joins'));
  return v_id;
end;
$$;

create or replace function public.gym_save_enquiry(venue_id uuid, enquiry_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(gym_save_enquiry.details, '{}');
  v_venue uuid := gym_save_enquiry.venue_id;
  v_old public.gym_enquiries;
  v_name text := trim(coalesce(d ->> 'full_name', ''));
  v_phone text := regexp_replace(coalesce(d ->> 'phone', ''), '[\s()-]', '', 'g');
  v_source text := coalesce(nullif(d ->> 'source', ''), 'walk_in');
  v_status text := coalesce(nullif(d ->> 'status', ''), 'open');
  v_interest text := nullif(trim(coalesce(d ->> 'interest', '')), '');
  v_notes text := nullif(trim(coalesce(d ->> 'notes', '')), '');
  v_trial_from date := nullif(d ->> 'trial_starts_on', '')::date;
  v_trial_to date := nullif(d ->> 'trial_ends_on', '')::date;
  v_follow date := nullif(d ->> 'follow_up_on', '')::date;
  v_other public.gym_enquiries;
  v_member public.gym_members;
  v_id uuid;
begin
  if gym_save_enquiry.enquiry_id is not null then
    select * into v_old from public.gym_enquiries e where e.id = gym_save_enquiry.enquiry_id;
    if not found or v_old.venue_id <> v_venue then
      raise exception 'This enquiry isn''t there any more.';
    end if;
  end if;
  if not public.has_venue_permission(v_venue, 'gym.register') then
    raise exception 'Your role here can''t keep enquiries.';
  end if;
  if char_length(v_name) not between 2 and 100 then
    raise exception 'Enter their name.';
  end if;
  if v_phone ~ '^[0-9]{8}$' then
    v_phone := '+975' || v_phone;
  end if;
  if v_phone !~ '^\+[0-9]{8,15}$' then
    raise exception 'Enter their phone number, e.g. 17123456.';
  end if;
  if v_source not in ('walk_in', 'phone', 'social', 'friend', 'other') then
    raise exception 'Choose how they heard of the gym.';
  end if;
  if v_status not in ('open', 'trial', 'joined', 'lost') then
    raise exception 'Choose where it stands.';
  end if;
  if char_length(v_interest) > 200 then
    raise exception 'Keep what they''re after under 200 characters.';
  end if;
  if char_length(v_notes) > 1000 then
    raise exception 'Keep the notes under 1000 characters.';
  end if;
  if v_status = 'trial' and (v_trial_from is null or v_trial_to is null) then
    raise exception 'Give the free trial''s first and last day.';
  end if;
  if (v_trial_from is null) <> (v_trial_to is null) then
    raise exception 'Give the free trial''s first and last day.';
  end if;
  if v_trial_to is not null and v_trial_to - v_trial_from not between 0 and 29 then
    raise exception 'A free trial runs 1 to 30 days.';
  end if;

  if v_status in ('open', 'trial') then
    select * into v_other from public.gym_enquiries e
    where e.venue_id = v_venue and e.phone = v_phone and e.status in ('open', 'trial')
      and e.id is distinct from gym_save_enquiry.enquiry_id
    limit 1;
    if v_other.id is not null then
      raise exception '% is on the enquiries list already, since %. Open theirs instead.', v_other.full_name,
        to_char(v_other.created_at at time zone 'Asia/Thimphu', 'FMDD Mon YYYY');
    end if;
  end if;
  if gym_save_enquiry.enquiry_id is null then
    select * into v_member from public.gym_members g where g.venue_id = any(public.organisation_branches(v_venue)) and g.phone = v_phone limit 1;
    if v_member.id is not null then
      raise exception '% (%) is registered here already. Open their page in Members to renew.', v_member.full_name,
        v_member.code;
    end if;
    insert into public.gym_enquiries (venue_id, full_name, phone, source, interest, status, trial_starts_on, trial_ends_on,
                                      follow_up_on, notes, created_by, updated_by)
    values (v_venue, v_name, v_phone, v_source, v_interest, v_status, v_trial_from, v_trial_to, v_follow, v_notes,
            (select auth.uid()), (select auth.uid()))
    returning id into v_id;
    return v_id;
  end if;

  update public.gym_enquiries e
     set full_name = v_name, phone = v_phone, source = v_source, interest = v_interest, status = v_status,
         trial_starts_on = v_trial_from, trial_ends_on = v_trial_to, follow_up_on = v_follow, notes = v_notes,
         updated_by = (select auth.uid())
   where e.id = v_old.id;
  return v_old.id;
end;
$$;

-- ---------------------------------------------------------------------
-- 5. A member's page, from any branch of the organisation
-- ---------------------------------------------------------------------

create or replace function public.gym_update_member(gym_member_id uuid, details jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_member public.gym_members;
  m public.gym_members;
  v_existing_name text;
  v_existing_code text;
  v_existing_until date;
begin
  select * into v_member from public.gym_members g where g.id = gym_update_member.gym_member_id for update;
  if not found then
    raise exception 'This member is no longer registered.';
  end if;
  if not public.has_permission_in_organisation(v_member.venue_id, 'gym.register') then
    raise exception 'Only the gym''s staff who register members can change their details.';
  end if;

  m := public.gym_member_from_details(details);
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended((select o.organisation_id from public.venues o where o.id = v_member.venue_id)::text || ':' || m.phone, 0)
  );
  select c.full_name, c.member_code, c.expires_on
    into v_existing_name, v_existing_code, v_existing_until
  from (
    select g.full_name, g.code as member_code, max(s.end_date) as expires_on
    from public.gym_members g
    join public.gym_subscriptions s on s.gym_member_id = g.id
    where g.venue_id = any(public.organisation_branches(v_member.venue_id)) and g.phone = m.phone and g.id <> v_member.id
      and s.status = 'active' and s.end_date >= public.bhutan_today()
    group by g.id, g.full_name, g.code
    union all
    select coalesce(nullif(trim(p.full_name), ''), 'Member'), null::text, max(s.end_date)
    from public.profiles p
    join public.gym_subscriptions s on s.member_id = p.id
    where s.venue_id = any(public.organisation_branches(v_member.venue_id)) and p.phone = m.phone
      and s.status = 'active' and s.end_date >= public.bhutan_today()
    group by p.id, p.full_name
  ) c
  order by c.expires_on desc
  limit 1;
  if v_existing_until is not null then
    raise exception 'This phone number belongs to % (%) until %. It cannot be assigned to another member before then.',
      v_existing_name, coalesce(v_existing_code, 'account member'), to_char(v_existing_until, 'FMDD Mon YYYY');
  end if;

  update public.gym_members g set
    full_name = m.full_name, phone = m.phone, email = m.email, date_of_birth = m.date_of_birth,
    blood_group = m.blood_group, occupation = m.occupation, dzongkhag_id = m.dzongkhag_id, gewog_id = m.gewog_id,
    village_id = m.village_id, emergency_contact_name = m.emergency_contact_name,
    emergency_contact_phone = m.emergency_contact_phone, medical_notes = m.medical_notes, joined_on = m.joined_on
  where g.id = v_member.id;
end;
$$;

create or replace function public.gym_set_member_photo(gym_member_id uuid, photo_path text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_member public.gym_members;
  p_path text := nullif(trim(gym_set_member_photo.photo_path), '');
begin
  select * into v_member from public.gym_members g where g.id = gym_set_member_photo.gym_member_id for update;
  if not found then
    raise exception 'This member is no longer registered.';
  end if;
  if not public.has_permission_in_organisation(v_member.venue_id, 'gym.register')
     and not (v_member.photo_path is null and p_path is not null
              and public.has_permission_in_organisation(v_member.venue_id, 'gym.classes')) then
    raise exception 'Only the gym''s staff who register members can change their photo.';
  end if;
  if p_path is not null and not (split_part(p_path, '/', 1) = any(public.organisation_branches(v_member.venue_id)::text[])) then
    raise exception 'The photo must be uploaded to this gym''s folder.';
  end if;
  update public.gym_members g set photo_path = p_path where g.id = v_member.id;
end;
$$;

create or replace function public.gym_reissue_member_qr(gym_member_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_member public.gym_members;
  v_token text := public.gym_new_qr_token();
begin
  select * into v_member from public.gym_members g where g.id = gym_reissue_member_qr.gym_member_id for update;
  if not found then
    raise exception 'This member is no longer registered.';
  end if;
  if not public.has_permission_in_organisation(v_member.venue_id, 'gym.register') then
    raise exception 'Only the gym''s staff who register members can issue cards.';
  end if;
  update public.gym_members g set qr_token = public.gym_new_qr_token() where g.id = v_member.id;
  update public.people p set qr_token = v_token where p.id = v_member.person_id;
  return v_token;
end;
$$;

create or replace function public.gym_note_message(gym_member_id uuid, kind text)
returns timestamp with time zone
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_member public.gym_members;
  v_at timestamptz;
begin
  select * into v_member from public.gym_members g where g.id = gym_note_message.gym_member_id;
  if not found then
    raise exception 'This member is no longer registered.';
  end if;
  if not public.has_permission_in_organisation(v_member.venue_id, 'gym.members') then
    raise exception 'Your role here can''t message members.';
  end if;
  if gym_note_message.kind is null or gym_note_message.kind not in ('renewal', 'birthday') then
    raise exception 'Choose a renewal reminder or a birthday wish.';
  end if;
  insert into public.gym_member_messages (venue_id, gym_member_id, kind, sent_by)
  values (v_member.venue_id, v_member.id, gym_note_message.kind, (select auth.uid()))
  returning sent_at into v_at;
  perform public.gym_audit(v_member.venue_id,
    case gym_note_message.kind when 'renewal' then 'member.reminded' else 'member.wished' end,
    case gym_note_message.kind when 'renewal' then 'Reminded ' || v_member.full_name || ' on WhatsApp to renew'
         else 'Wished ' || v_member.full_name || ' a happy birthday on WhatsApp' end,
    null, v_member.id, v_member.full_name);
  return v_at;
end;
$$;

create or replace function public.gym_pause_member(gym_member_id uuid, start_on date, days integer, reason text default null::text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_member public.gym_members;
  v_today date := public.bhutan_today();
  v_start date := coalesce(gym_pause_member.start_on, public.bhutan_today());
  v_days int := gym_pause_member.days;
  v_end date;
  v_current public.gym_subscriptions;
  v_open public.gym_membership_pauses;
  v_pause uuid;
  v_until date;
  v_user uuid;
  v_gym text;
begin
  select * into v_member from public.gym_members g where g.id = gym_pause_member.gym_member_id;
  if not found then
    raise exception 'This member is no longer registered.';
  end if;
  if not public.has_permission_in_organisation(v_member.venue_id, 'gym.payments') then
    raise exception 'Your role here can''t pause memberships.';
  end if;
  -- Serialises pauses and renewals of the same member.
  perform 1 from public.gym_members g where g.id = v_member.id for update;
  if v_days is null or v_days not between 1 and 180 then
    raise exception 'Pause for 1 to 180 days.';
  end if;
  if v_start < v_today then
    raise exception 'A pause can''t start before today.';
  end if;
  select * into v_open from public.gym_membership_pauses p
  where p.gym_member_id = v_member.id and p.end_date >= v_today
  order by p.start_date limit 1;
  if v_open.id is not null then
    raise exception '% is paused from % to % already. Resume that pause first.', v_member.full_name,
      to_char(v_open.start_date, 'FMDD Mon YYYY'), to_char(v_open.end_date, 'FMDD Mon YYYY');
  end if;
  -- The package running on the first paused day (the earliest, if two do).
  select * into v_current from public.gym_subscriptions s
  where s.gym_member_id = v_member.id and s.status = 'active' and s.start_date <= v_start and s.end_date >= v_start
  order by s.start_date, s.end_date limit 1;
  if v_current.id is null then
    raise exception '% has no package running on %. Only a running package can be paused.', v_member.full_name,
      to_char(v_start, 'FMDD Mon YYYY');
  end if;
  v_end := v_start + v_days - 1;

  -- It ends [days] later; the ones after it start and end [days] later.
  update public.gym_subscriptions s
     set start_date = case when s.id = v_current.id then s.start_date else s.start_date + v_days end,
         end_date = s.end_date + v_days
   where s.gym_member_id = v_member.id and s.status = 'active' and s.end_date >= v_start;

  insert into public.gym_membership_pauses (venue_id, gym_member_id, start_date, end_date, reason, created_by)
  values (v_member.venue_id, v_member.id, v_start, v_end, nullif(trim(coalesce(gym_pause_member.reason, '')), ''),
          (select auth.uid()))
  returning id into v_pause;

  select max(s.end_date) into v_until from public.gym_subscriptions s
  where s.gym_member_id = v_member.id and s.status = 'active';

  select p.user_id into v_user from public.people p where p.id = v_member.person_id;
  if v_user is not null then
    select v.name into v_gym from public.venues v where v.id = v_member.venue_id;
    perform public.notify(v_user, 'gym_membership', 'Membership paused',
      v_gym || ' paused your membership from ' || to_char(v_start, 'FMDD Mon YYYY') || ' to '
        || to_char(v_end, 'FMDD Mon YYYY') || '. It now runs until ' || to_char(v_until, 'FMDD Mon YYYY') || '.',
      '/gyms/my');
  end if;

  return jsonb_build_object('pause_id', v_pause, 'start_date', v_start, 'end_date', v_end, 'runs_until', v_until);
end;
$$;

create or replace function public.gym_resume_member(pause_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_pause public.gym_membership_pauses;
  v_member public.gym_members;
  v_today date := public.bhutan_today();
  v_from date;
  v_unused int;
  v_until date;
  v_user uuid;
  v_gym text;
begin
  select * into v_pause from public.gym_membership_pauses p where p.id = gym_resume_member.pause_id;
  if not found then
    raise exception 'This pause isn''t there any more.';
  end if;
  if not public.has_permission_in_organisation(v_pause.venue_id, 'gym.payments') then
    raise exception 'Your role here can''t resume memberships.';
  end if;
  select * into v_member from public.gym_members g where g.id = v_pause.gym_member_id;
  perform 1 from public.gym_members g where g.id = v_member.id for update;
  select * into v_pause from public.gym_membership_pauses p where p.id = gym_resume_member.pause_id;
  if v_pause.end_date < v_today then
    raise exception 'This pause is over already.';
  end if;
  v_from := greatest(v_today, v_pause.start_date);
  v_unused := v_pause.end_date - v_from + 1;

  -- Everything the pause moved ends after it.
  update public.gym_subscriptions s
     set start_date = case when s.start_date > v_pause.end_date then s.start_date - v_unused else s.start_date end,
         end_date = s.end_date - v_unused
   where s.gym_member_id = v_member.id and s.status = 'active' and s.end_date > v_pause.end_date;

  if v_from = v_pause.start_date then
    delete from public.gym_membership_pauses p where p.id = v_pause.id;
  else
    update public.gym_membership_pauses p
       set end_date = v_from - 1, ended_by = (select auth.uid()), ended_at = now()
     where p.id = v_pause.id;
  end if;

  select max(s.end_date) into v_until from public.gym_subscriptions s
  where s.gym_member_id = v_member.id and s.status = 'active';

  select p.user_id into v_user from public.people p where p.id = v_member.person_id;
  if v_user is not null then
    select v.name into v_gym from public.venues v where v.id = v_member.venue_id;
    perform public.notify(v_user, 'gym_membership', 'Membership resumed',
      v_gym || ' resumed your membership. It runs until ' || to_char(v_until, 'FMDD Mon YYYY') || '.', '/gyms/my');
  end if;

  return jsonb_build_object('runs_until', v_until, 'days_returned', v_unused);
end;
$$;

create or replace function public.gym_delete_member(gym_member_id uuid, even_if_active boolean default false)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_member public.gym_members;
  v_today date := public.bhutan_today();
  v_until date;
  v_user uuid;
  v_gym text;
begin
  select * into v_member from public.gym_members g where g.id = gym_delete_member.gym_member_id;
  if not found then
    raise exception 'This member is no longer registered.';
  end if;
  if not public.has_permission_in_organisation(v_member.venue_id, 'gym.register') then
    raise exception 'Your role here can''t delete members.';
  end if;
  -- Serialises with pauses, renewals and check-ins of the same member.
  perform 1 from public.gym_members g where g.id = v_member.id for update;

  if exists (select 1 from public.gym_payment_claims c where c.gym_member_id = v_member.id and c.status = 'pending') then
    raise exception '% has an online payment waiting to be checked. Confirm or reject it first.', v_member.full_name;
  end if;
  select max(s.end_date) into v_until from public.gym_subscriptions s
  where s.gym_member_id = v_member.id and s.status = 'active' and s.end_date >= v_today;
  if v_until is not null then
    if not public.has_permission_in_organisation(v_member.venue_id, 'gym.payments') then
      raise exception '%''s membership is active until %. Only staff who take payments can delete them.',
        v_member.full_name, to_char(v_until, 'FMDD Mon YYYY');
    end if;
    if not coalesce(gym_delete_member.even_if_active, false) then
      raise exception '%''s membership is still active until %. Confirm to delete them anyway.',
        v_member.full_name, to_char(v_until, 'FMDD Mon YYYY');
    end if;
  end if;

  select p.user_id into v_user from public.people p where p.id = v_member.person_id;
  select v.name into v_gym from public.venues v where v.id = v_member.venue_id;

  delete from public.gym_members g where g.id = v_member.id;
  if v_until is not null then
    -- Joins the register's own 'member.removed' entry (same call).
    perform public.gym_audit(v_member.venue_id, 'member.removed', 'Removed ' || v_member.full_name,
                             'Their membership was active until ' || public.gym_audit_day(v_until), null,
                             v_member.full_name);
  end if;

  delete from public.people p
  where p.id = v_member.person_id and p.user_id is null
    and not exists (select 1 from public.gym_members g where g.person_id = p.id)
    and not exists (select 1 from public.people o where o.merged_into = p.id);

  if v_user is not null then
    perform public.notify(v_user, 'gym_membership', 'Removed from ' || v_gym,
      v_gym || ' removed you from its members'
        || case when v_until is not null then ' (your membership ran until ' || to_char(v_until, 'FMDD Mon YYYY') || ')'
                else '' end
        || '. Your Health Pro account stays: sign in as before, and join a gym any time.',
      '/gyms');
  end if;

  return jsonb_build_object('photo_path', v_member.photo_path, 'active_until', v_until, 'told', v_user is not null);
end;
$$;

create or replace function public.gym_set_member_trainer(gym_member_id uuid, trainer_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  uid uuid := (select auth.uid());
  m public.gym_members;
  v_member_user uuid;
  v_old uuid;
  v_gym text;
  v_by_member boolean;
begin
  select * into m from public.gym_members g
  where g.id = gym_set_member_trainer.gym_member_id for update;
  if not found then
    raise exception 'This member is no longer registered.';
  end if;

  select p.user_id into v_member_user from public.people p where p.id = m.person_id;
  v_by_member := v_member_user is not null and v_member_user = uid;
  if not v_by_member and not public.has_permission_in_organisation(m.venue_id, 'gym.check_in') then
    raise exception 'Only the member, or the gym''s front desk, can choose their trainer.';
  end if;

  if gym_set_member_trainer.trainer_id is not null then
    perform 1 from public.gym_trainers g
    where g.venue_id = m.venue_id
      and g.user_id = gym_set_member_trainer.trainer_id
      and g.status = 'verified'
    for share;
    if not found then
      raise exception 'Choose one of the gym''s verified trainers.';
    end if;
    if gym_set_member_trainer.trainer_id = v_member_user then
      raise exception 'A trainer can''t train themselves.';
    end if;
  end if;

  select l.trainer_id into v_old from public.trainer_links l
  where l.gym_member_id = m.id and l.ended_at is null;
  if v_old is not distinct from gym_set_member_trainer.trainer_id then
    return;
  end if;

  update public.trainer_links l set ended_at = now()
  where l.gym_member_id = m.id and l.ended_at is null;
  if gym_set_member_trainer.trainer_id is not null then
    insert into public.trainer_links (gym_member_id, venue_id, trainer_id, set_by)
    values (m.id, m.venue_id, gym_set_member_trainer.trainer_id, uid);
  end if;

  select v.name into v_gym from public.venues v where v.id = m.venue_id;
  perform public.notify(v_old, 'gym_membership', 'Trainer changed',
    m.full_name || ' at ' || v_gym || ' has another trainer now.', '/gyms/trainer');
  perform public.notify(gym_set_member_trainer.trainer_id, 'gym_membership',
    case when v_old is null then 'New member' else 'Trainer changed' end,
    m.full_name || ' at ' || v_gym ||
      case when v_by_member then ' chose you as their trainer.' else ' was given to you as their trainer.' end,
    '/gyms/trainer');
  if not v_by_member and gym_set_member_trainer.trainer_id is not null then
    perform public.notify(v_member_user, 'gym_membership', 'Your trainer at ' || v_gym,
      public.trainer_name(gym_set_member_trainer.trainer_id) ||
        ' is your trainer now. You can change it in My gyms.', '/gyms/my');
  end if;
end;
$$;

create or replace function public.gym_member_can_coach(gym_member uuid)
returns boolean
language sql
STABLE SECURITY DEFINER
set search_path = ''
as $$
  select public.gym_member_is_my_trainee(gym_member)
      or coalesce((select public.has_permission_in_organisation(g.venue_id, 'gym.members') from public.gym_members g where g.id = gym_member),
                  false);
$$;

create or replace function public.gym_payment_receipt(payment_id uuid)
returns jsonb
language plpgsql
STABLE SECURITY DEFINER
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
    'discount_reason', v_sub.discount_reason
  );
end;
$$;

create or replace function public.gym_member_photo_access(object_name text, perm text)
returns boolean
language plpgsql
STABLE SECURITY DEFINER
set search_path = ''
as $$
declare
  v_folder text := (storage.foldername(object_name))[1];
begin
  if v_folder !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    return false;
  end if;
  return public.has_permission_in_organisation(v_folder::uuid, perm);
end;
$$;

-- ---------------------------------------------------------------------
-- 6. Classes: the organisation's members book at any branch
-- ---------------------------------------------------------------------

create or replace function public.gym_book_class(class_id uuid, class_date date, gym_member_id uuid default null::uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  c public.gym_classes;
  v_member public.gym_members;
  v_account uuid; -- the account booked in, when they have no registration here
  v_name text;
  v_self boolean := gym_book_class.gym_member_id is null;
  v_me uuid := (select auth.uid());
  v_today date := public.bhutan_today();
  v_day date := gym_book_class.class_date;
  v_person public.people;
  v_taken int;
  v_id uuid;
begin
  select * into c from public.gym_classes x where x.id = gym_book_class.class_id;
  if not found or not c.is_active then
    raise exception 'This class isn''t on the timetable any more.';
  end if;
  if v_self then
    if v_me is null then
      raise exception 'Sign in to Health Pro to book a class.';
    end if;
    v_person := public.person_for_user(v_me);
    select * into v_member from public.gym_members g where g.id = public.gym_organisation_member(c.venue_id, v_person.id);
    if v_member.id is null then
      if c.open_to_all or exists (select 1 from public.gym_subscriptions s
                                  where s.member_id = v_me and s.venue_id = c.venue_id and s.status in ('active', 'expired')) then
        v_account := v_me;
      else
        raise exception 'Only members of this gym can book %.', c.name;
      end if;
    end if;
  else
    select * into v_member from public.gym_members g where g.id = gym_book_class.gym_member_id and g.venue_id = any(public.organisation_branches(c.venue_id));
    if not found then
      raise exception 'That member isn''t registered at this gym.';
    end if;
    if not public.has_venue_permission(c.venue_id, 'gym.classes') and not public.gym_member_is_me(v_member.id) then
      raise exception 'Only the gym''s staff can book a class for a member.';
    end if;
  end if;
  v_name := coalesce(v_member.full_name, 'They');
  if v_day is null or extract(isodow from v_day) <> c.weekday then
    raise exception '% isn''t on that day.', c.name;
  end if;
  if v_day < v_today or v_day > v_today + 13 then
    raise exception 'Book a class up to two weeks ahead.';
  end if;
  if exists (select 1 from public.gym_class_days x where x.class_id = c.id and x.class_date = v_day and x.is_cancelled) then
    raise exception '% on % is cancelled.', c.name, to_char(v_day, 'FMDD Mon');
  end if;
  c := public.gym_class_on(c, v_day);
  if public.gym_class_start(c, v_day) <= now() then
    raise exception '% on % has started already.', c.name, to_char(v_day, 'FMDD Mon');
  end if;
  if not c.open_to_all then
    if not exists (select 1 from public.gym_subscriptions s
                   where s.status = 'active' and s.start_date <= v_day and s.end_date >= v_day
                     and ((v_account is null and s.gym_member_id = v_member.id)
                          or (v_account is not null and s.member_id = v_account and s.venue_id = c.venue_id))) then
      raise exception '%', case when v_self then 'Your package doesn''t cover ' || to_char(v_day, 'FMDD Mon') || '. Renew it first.'
                                else v_name || ' has no package on ' || to_char(v_day, 'FMDD Mon') || '.' end;
    end if;
    if v_account is null and exists (select 1 from public.gym_membership_pauses p
                                     where p.gym_member_id = v_member.id and v_day between p.start_date and p.end_date) then
      raise exception '%', case when v_self then 'Your membership is paused on ' || to_char(v_day, 'FMDD Mon') || '.'
                                else v_name || '''s membership is paused on ' || to_char(v_day, 'FMDD Mon') || '.' end;
    end if;
  end if;

  -- One booking at a time per class: the places are counted under the lock.
  -- Once a person: by their registration, or their account (booked as a
  -- guest before the desk registered them).
  perform 1 from public.gym_classes x where x.id = c.id for update;
  if exists (select 1 from public.gym_class_bookings b
             where b.class_id = c.id and b.class_date = v_day and b.status = 'booked'
               and (b.gym_member_id = v_member.id or b.user_id = v_account
                    or b.user_id = (select p.user_id from public.people p where p.id = v_member.person_id))) then
    raise exception '%', case when v_self then 'You''re booked in already.' else v_name || ' is booked in already.' end;
  end if;
  -- The date's places as they are now, read again under the lock.
  c := public.gym_class_on(c, v_day);
  select count(*) into v_taken from public.gym_class_bookings b
  where b.class_id = c.id and b.class_date = v_day and b.status = 'booked';
  if v_taken >= c.capacity then
    raise exception '% on % is full.', c.name, to_char(v_day, 'FMDD Mon');
  end if;

  insert into public.gym_class_bookings (class_id, venue_id, class_date, gym_member_id, user_id, booked_by)
  values (c.id, c.venue_id, v_day, v_member.id, v_account, v_me)
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.gym_class_member_choices(venue_id uuid)
returns jsonb
language plpgsql
STABLE SECURITY DEFINER
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_venue uuid := gym_class_member_choices.venue_id;
begin
  if not (public.has_venue_permission(v_venue, 'gym.classes') or public.has_venue_permission(v_venue, 'gym.members')) then
    raise exception 'Only the gym''s staff can book members into its classes.';
  end if;
  return (
    select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'full_name', g.full_name, 'code', g.code, 'phone', g.phone)
                              order by g.full_name), '[]'::jsonb)
    from public.gym_members g
    where g.venue_id = any(public.organisation_branches(v_venue))
  );
end;
$$;

create or replace function public.gym_class_bookings_on(venue_id uuid, class_date date)
returns jsonb
language plpgsql
STABLE SECURITY DEFINER
set search_path = ''
as $$
#variable_conflict use_column
begin
  if not public.has_venue_permission(gym_class_bookings_on.venue_id, 'gym.classes') then
    raise exception 'Only the gym''s staff can see who''s booked.';
  end if;
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
      'id', b.id,
      'class_id', b.class_id,
      'class_date', b.class_date,
      'gym_member_id', coalesce(g.id, reg.id),
      'user_id', b.user_id,
      'full_name', coalesce(g.full_name, reg.full_name, nullif(trim(pr.full_name), ''), pr.email, 'Member'),
      'member_code', coalesce(g.code, reg.code),
      'phone', coalesce(g.phone, reg.phone, pr.phone),
      'email', coalesce(g.email, reg.email, pr.email),
      'is_member', g.id is not null or reg.id is not null
                   or exists (select 1 from public.gym_subscriptions s
                              where s.member_id = b.user_id and s.venue_id = b.venue_id and s.status in ('active', 'expired')),
      'booked_by_desk', b.booked_by is distinct from coalesce(b.user_id, gp.user_id),
      'booked_at', b.booked_at
    ) order by b.booked_at), '[]'::jsonb)
    from public.gym_class_bookings b
    left join public.gym_members g on g.id = b.gym_member_id
    left join public.people gp on gp.id = g.person_id
    left join public.profiles pr on pr.id = b.user_id
    -- A guest the desk has registered since.
    left join lateral (select m.id, m.full_name, m.code, m.phone, m.email
                       from public.gym_members m join public.people p on p.id = m.person_id
                       where b.user_id is not null and p.user_id = b.user_id and m.venue_id = any(public.organisation_branches(b.venue_id))
                       limit 1) reg on true
    where b.venue_id = gym_class_bookings_on.venue_id and b.class_date = gym_class_bookings_on.class_date
      and b.status = 'booked'
  );
end;
$$;

create or replace function public.gym_class_registrations(venue_id uuid)
returns jsonb
language plpgsql
STABLE SECURITY DEFINER
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_venue uuid := gym_class_registrations.venue_id;
  v_today date := public.bhutan_today();
begin
  if not public.has_venue_permission(v_venue, 'gym.classes') then
    raise exception 'Only the gym''s staff can see who has registered for its classes.';
  end if;
  return (
    with b as (
      select x.class_id, x.class_date, x.booked_at, c.name as class_name,
             coalesce('m:' || coalesce(x.gym_member_id, reg.id), 'u:' || x.user_id) as who,
             coalesce(g.full_name, reg.full_name, nullif(trim(pr.full_name), ''), pr.email, 'Member') as full_name,
             coalesce(g.code, reg.code) as member_code,
             coalesce(g.phone, reg.phone, pr.phone) as phone,
             coalesce(g.email, reg.email, pr.email) as email,
             g.id is not null or reg.id is not null
               or exists (select 1 from public.gym_subscriptions s
                          where s.member_id = x.user_id and s.venue_id = x.venue_id and s.status in ('active', 'expired'))
               as is_member
      from public.gym_class_bookings x
      join public.gym_classes c on c.id = x.class_id
      left join public.gym_members g on g.id = x.gym_member_id
      left join public.profiles pr on pr.id = x.user_id
      left join lateral (select m.id, m.full_name, m.code, m.phone, m.email
                         from public.gym_members m join public.people p on p.id = m.person_id
                         where x.user_id is not null and p.user_id = x.user_id and m.venue_id = any(public.organisation_branches(x.venue_id))
                         limit 1) reg on true
      where x.venue_id = v_venue and x.status = 'booked'
    ),
    people as (
      select who, bool_or(is_member) as is_member,
             (array_agg(full_name order by booked_at desc))[1] as full_name,
             (array_agg(member_code order by booked_at desc) filter (where member_code is not null))[1] as member_code,
             (array_agg(phone order by booked_at desc) filter (where phone is not null))[1] as phone,
             (array_agg(email order by booked_at desc) filter (where email is not null))[1] as email,
             count(*) as bookings, count(*) filter (where class_date >= v_today) as upcoming,
             min(class_date) as first_date, max(class_date) as last_date,
             (array_agg(class_name order by class_date desc, booked_at desc))[1] as last_class
      from b group by who
    )
    select jsonb_build_object(
      'totals', jsonb_build_object(
        'bookings', (select count(*) from b),
        'people', (select count(*) from people),
        'members', (select count(*) from people where is_member),
        'non_members', (select count(*) from people where not is_member),
        'upcoming', (select count(*) from b where class_date >= v_today),
        'cancelled', (select count(*) from public.gym_class_bookings x where x.venue_id = v_venue and x.status = 'cancelled')),
      'classes', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'class_id', c.id, 'name', c.name, 'weekday', c.weekday, 'starts_at', c.starts_at, 'is_active', c.is_active,
          'bookings', k.bookings, 'people', k.people, 'members', k.members, 'non_members', k.people - k.members,
          'upcoming', k.upcoming, 'last_date', k.last_date
        ) order by k.bookings desc, c.name), '[]'::jsonb)
        from public.gym_classes c
        join (select b.class_id, count(*) as bookings, count(distinct b.who) as people,
                     count(distinct b.who) filter (where p.is_member) as members,
                     count(*) filter (where b.class_date >= v_today) as upcoming, max(b.class_date) as last_date
              from b join people p on p.who = b.who group by b.class_id) k on k.class_id = c.id),
      'people', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'key', p.who, 'full_name', p.full_name, 'is_member', p.is_member, 'member_code', p.member_code,
          'phone', p.phone, 'email', p.email, 'bookings', p.bookings, 'upcoming', p.upcoming,
          'first_date', p.first_date, 'last_date', p.last_date, 'last_class', p.last_class
        ) order by p.last_date desc, p.full_name), '[]'::jsonb)
        from people p)
    )
  );
end;
$$;

-- ---------------------------------------------------------------------
-- 7. Packages, offers and the dashboard: the organisation's
-- ---------------------------------------------------------------------

create or replace function public.gym_save_plan(venue_id uuid, plan_id uuid, name text, description text, duration_days integer, price integer, is_active boolean default true)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_venue uuid := gym_save_plan.venue_id;
  p_plan uuid := gym_save_plan.plan_id;
  p_name text := trim(gym_save_plan.name);
  p_description text := nullif(trim(gym_save_plan.description), '');
  p_days int := gym_save_plan.duration_days;
  p_price int := gym_save_plan.price;
  p_active boolean := coalesce(gym_save_plan.is_active, true);
  v_id uuid;
begin
  perform public.gym_require_gym(p_venue);
  if not public.has_venue_permission(p_venue, 'gym.plans') then
    raise exception 'Only people who manage plans can change them.';
  end if;
  if p_plan is null then
    insert into public.gym_plans (venue_id, name, description, duration_days, price, is_active)
    values (p_venue, p_name, p_description, p_days, p_price, p_active)
    returning gym_plans.id into v_id;
  else
    update public.gym_plans pl set
      name = p_name, description = p_description, duration_days = p_days, price = p_price, is_active = p_active
    where pl.id = p_plan and pl.venue_id = any(public.organisation_branches(p_venue))
    returning pl.id into v_id;
    if v_id is null then
      raise exception 'This plan no longer exists.';
    end if;
  end if;
  return v_id;
end;
$$;

create or replace function public.gym_save_offer(venue_id uuid, offer_id uuid, name text, kind text, value integer, is_active boolean default true)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_venue uuid := gym_save_offer.venue_id;
  v_name text := trim(coalesce(gym_save_offer.name, ''));
  v_id uuid;
begin
  if not public.has_venue_permission(v_venue, 'gym.plans') then
    raise exception 'Only those who set the gym''s prices can change its offers.';
  end if;
  if gym_save_offer.offer_id is not null
     and not exists (select 1 from public.gym_offers o where o.id = gym_save_offer.offer_id and o.venue_id = any(public.organisation_branches(v_venue))) then
    raise exception 'This offer isn''t there any more.';
  end if;
  if char_length(v_name) not between 2 and 60 then
    raise exception 'Give the offer a name, e.g. Student.';
  end if;
  if gym_save_offer.kind is null or gym_save_offer.kind not in ('percent', 'amount') then
    raise exception 'Choose a percentage or an amount off.';
  end if;
  if gym_save_offer.kind = 'percent' and (gym_save_offer.value is null or gym_save_offer.value not between 1 and 100) then
    raise exception 'A percentage off is 1 to 100.';
  end if;
  if gym_save_offer.kind = 'amount' and (gym_save_offer.value is null or gym_save_offer.value not between 1 and 1000000) then
    raise exception 'Enter the amount off in Ngultrum.';
  end if;
  if exists (select 1 from public.gym_offers o
             where o.venue_id = any(public.organisation_branches(v_venue)) and lower(o.name) = lower(v_name) and o.id is distinct from gym_save_offer.offer_id) then
    raise exception 'The gym has an offer called % already.', v_name;
  end if;

  if gym_save_offer.offer_id is null then
    insert into public.gym_offers (venue_id, name, kind, value, is_active, created_by)
    values (v_venue, v_name, gym_save_offer.kind, gym_save_offer.value, coalesce(gym_save_offer.is_active, true),
            (select auth.uid()))
    returning id into v_id;
    return v_id;
  end if;
  update public.gym_offers o
     set name = v_name, kind = gym_save_offer.kind, value = gym_save_offer.value,
         is_active = coalesce(gym_save_offer.is_active, true)
   where o.id = gym_save_offer.offer_id;
  return gym_save_offer.offer_id;
end;
$$;

create or replace function public.gym_venue_services()
returns table(venue_id uuid, services text[])
language sql
STABLE SECURITY DEFINER
set search_path = ''
as $$
  select v.id, array(
           select s.name from (
             select p.name from public.gym_plans p where p.venue_id = any(public.organisation_branches(v.id)) and p.is_active
             union
             select c.name from public.gym_classes c where c.venue_id = v.id and c.is_active
           ) s order by lower(s.name))
  from public.venues v
  where v.is_verified and v.module_key = 'gym_membership';
$$;

create or replace function public.gym_dashboard(venue_id uuid)
returns jsonb
language plpgsql
STABLE SECURITY DEFINER
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_venue uuid := gym_dashboard.venue_id;
  v_today date := public.bhutan_today();
  -- The 1st of this month, midnight in Bhutan.
  v_month_start timestamptz := date_trunc('month', v_today::timestamp) at time zone 'Asia/Thimphu';
begin
  if not (public.is_venue_staff(p_venue) or public.is_admin()) then
    raise exception 'Only the gym''s staff can see this.';
  end if;
  return jsonb_build_object(
    'pending', (select count(*) from public.gym_subscriptions s where s.venue_id = any(public.organisation_branches(p_venue)) and s.status = 'pending'),
    'active', (select count(distinct coalesce(s.member_id, s.gym_member_id)) from public.gym_subscriptions s
               where s.venue_id = any(public.organisation_branches(p_venue)) and s.status = 'active' and s.start_date <= v_today and s.end_date >= v_today),
    'expiring_soon', (select count(distinct coalesce(s.member_id, s.gym_member_id)) from public.gym_subscriptions s
                      where s.venue_id = any(public.organisation_branches(p_venue)) and s.status = 'active'
                        and s.start_date <= v_today and s.end_date between v_today and v_today + 6
                        and not exists (select 1 from public.gym_subscriptions r
                                        where r.venue_id = s.venue_id
                                          and coalesce(r.member_id, r.gym_member_id) = coalesce(s.member_id, s.gym_member_id)
                                          and r.status = 'active' and r.end_date > s.end_date)),
    'check_ins_today', (select count(*) from public.gym_check_ins c
                        where c.venue_id = p_venue and (c.checked_in_at at time zone 'Asia/Thimphu')::date = v_today),
    'income_this_month', case when public.has_venue_permission(p_venue, 'venue.income') then
                           (select coalesce(sum(p.amount), 0) from public.payments p
                            where p.venue_id = p_venue and p.module_key = 'gym_membership'
                              and p.status = 'completed' and p.created_at >= v_month_start)
                         end
  );
end;
$$;

-- ---------------------------------------------------------------------
-- 8. Price range: each place shows its organisation's packages
-- ---------------------------------------------------------------------

create or replace function public.gym_price_ranges()
returns table (venue_id uuid, lowest int, highest int)
language sql
stable
security definer
set search_path = ''
as $$
  select w.id, min(p.price), max(p.price)
  from public.venues w
  join public.venues v on v.organisation_id = w.organisation_id
  join public.gym_plans p on p.venue_id = v.id
  where p.is_active and w.is_verified
  group by w.id;
$$;

-- ---------------------------------------------------------------------
-- 9. Who reads what: every branch of the organisation
-- ---------------------------------------------------------------------

alter policy "gym_members: who sees members" on public.gym_members
  using (public.has_permission_in_organisation(venue_id, 'gym.members'));
alter policy "gym_subscriptions: member, and who sees members" on public.gym_subscriptions
  using (member_id = (select auth.uid()) or public.has_permission_in_organisation(venue_id, 'gym.members'));
alter policy "gym_check_ins: member, and who sees members" on public.gym_check_ins
  using (member_id = (select auth.uid()) or public.has_permission_in_organisation(venue_id, 'gym.members'));
alter policy "gym_membership_pauses: who sees members" on public.gym_membership_pauses
  using (public.has_permission_in_organisation(venue_id, 'gym.members'));
alter policy "gym_member_messages: who sees members" on public.gym_member_messages
  using (public.has_permission_in_organisation(venue_id, 'gym.members'));
alter policy "gym_body_measurements: staff, trainer and the member" on public.gym_body_measurements
  using (public.has_permission_in_organisation(venue_id, 'gym.members') or public.gym_member_is_me(gym_member_id)
         or public.gym_member_is_my_trainee(gym_member_id));
alter policy "gym_member_goals: staff, trainer and the member" on public.gym_member_goals
  using (public.has_permission_in_organisation(venue_id, 'gym.members') or public.gym_member_is_me(gym_member_id)
         or public.gym_member_is_my_trainee(gym_member_id));
alter policy "gym_member_plans: staff, trainer and the member" on public.gym_member_plans
  using (public.has_permission_in_organisation(venue_id, 'gym.members') or public.gym_member_is_me(gym_member_id)
         or public.gym_member_is_my_trainee(gym_member_id));
alter policy "gym_offers: who sells or prices packages" on public.gym_offers
  using (public.has_permission_in_organisation(venue_id, 'gym.payments') or public.has_permission_in_organisation(venue_id, 'gym.plans'));
alter policy "gym_plans: on sale, for visitors" on public.gym_plans
  using (is_active and public.gym_organisation_shown(venue_id));
alter policy "gym_plans: on sale, staff and admins" on public.gym_plans
  using ((is_active and public.gym_organisation_shown(venue_id)) or public.is_staff_in_organisation(venue_id)
         or (select public.is_admin()));

-- ---------------------------------------------------------------------
-- 10. Grants
-- ---------------------------------------------------------------------

revoke execute on function public.organisation_branches(uuid) from public;
grant execute on function public.organisation_branches(uuid) to anon, authenticated;
revoke execute on function public.gym_organisation_shown(uuid) from public;
grant execute on function public.gym_organisation_shown(uuid) to anon, authenticated;
revoke execute on function public.has_permission_in_organisation(uuid, text), public.is_staff_in_organisation(uuid) from public, anon;
grant execute on function public.has_permission_in_organisation(uuid, text), public.is_staff_in_organisation(uuid) to authenticated;
revoke execute on function public.gym_organisation_member(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.gym_add_membership(public.gym_members, uuid, int, date, int, text, text, jsonb, uuid)
  from public, anon, authenticated;
revoke execute on function public.gym_renew_member(uuid, uuid, int, int, text, text, jsonb, uuid) from public, anon;
grant execute on function public.gym_renew_member(uuid, uuid, int, int, text, text, jsonb, uuid) to authenticated;
