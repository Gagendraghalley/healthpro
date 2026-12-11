-- =====================================================================
-- Roles work by what they allow, never by their name. A role the Health
-- Pro team makes (for every organisation) or an organisation makes (for its
-- own venues) does exactly what the same rights do in a role that comes
-- with Health Pro. Only the Owner stays special: it always has everything.
-- Until now three things still went by a role's key:
--
--   * Membership settings' "only the owner and managers answer requests to
--     join" let only the Owner and Manager roles answer them. It is now a
--     right of its own, gym.approve_joins (Approve join requests): Manager
--     has it to start with, and any role can be given it.
--   * Staff were told of a membership request or its cancelling (Owner,
--     Manager, Front desk), of a new review and of their venue being
--     verified or sent back (Owner, Manager) by role key. Now everyone
--     whose role has the right the notice is about: gym.payments (they
--     confirm the request), venue.edit (they look after the venue's page).
--     With the roles as they come, the same people as before.
--   * notify_venue_staff (by role keys) and is_venue_manager (Owner or
--     Manager) are dropped: nothing uses them, and nothing new should.
--
-- Safe to re-run.
-- =====================================================================

do $$
declare
  v_new_permissions text[];
begin
  with saved as (
    insert into public.permissions (key, scope, module_key, name, description, sort_order) values
      ('gym.approve_joins', 'venue', 'gym_membership', 'Approve join requests',
       'Add or decline requests to join when the gym leaves them to those allowed (Membership settings)', 109)
    on conflict (key) do update
      set scope = excluded.scope, module_key = excluded.module_key, name = excluded.name,
          description = excluded.description, sort_order = excluded.sort_order
    returning key, (xmax = 0) as inserted
  )
  select coalesce(array_agg(key) filter (where inserted), '{}') into v_new_permissions from saved;

  -- Who had it until now: the Owner and Manager roles, Health Pro-wide...
  insert into public.role_permissions (role_id, permission_key)
  select r.id, 'gym.approve_joins'
  from public.roles r
  where r.key in ('owner', 'manager') and r.organisation_id is null and 'gym.approve_joins' = any (v_new_permissions)
  on conflict do nothing;
  -- ...and Manager where an organisation chose its own rights for it.
  insert into public.organisation_role_permissions (organisation_id, role_id, permission_key)
  select o.organisation_id, o.role_id, 'gym.approve_joins'
  from public.organisation_role_settings o
  join public.roles r on r.id = o.role_id and r.key = 'manager'
  where o.custom_permissions and 'gym.approve_joins' = any (v_new_permissions)
  on conflict do nothing;
end;
$$;

-- ---------------------------------------------------------------------
-- Requests to join
-- ---------------------------------------------------------------------

-- The caller may add or decline requests to join [venue]: they register
-- members there, and the gym lets the front desk answer, or their role may
-- approve join requests (a super admin and the Owner may do both).
create or replace function public.gym_can_answer_joins(venue uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.has_venue_permission(venue, 'gym.register')
     and ((public.gym_settings_of(venue)).join_approval = 'desk'
          or public.has_venue_permission(venue, 'gym.approve_joins'));
$$;

-- From 20261115000002_gym_payments_and_settings.sql; the words follow the right.
create or replace function public.gym_join_requests_answer_check()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.status = 'pending' and new.status in ('approved', 'declined')
     and not public.gym_can_answer_joins(new.venue_id) then
    raise exception 'At this gym, only those who approve join requests can answer them.';
  end if;
  return new;
end;
$$;

-- From 20261115000002_gym_payments_and_settings.sql. Who is told: everyone
-- who may answer it (as gym_can_answer_joins), whatever their role is called.
create or replace function public.gym_request_to_join(venue_id uuid, plan_id uuid default null, message text default null)
returns uuid
language plpgsql
volatile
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
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_venue.id::text || ':' || v.id::text, 0));
  if exists (select 1 from public.gym_members g where g.person_id = v.id and g.venue_id = v_venue.id) then
    raise exception 'You''re already a member of %. Ask the front desk there to renew your package.', v_venue.name;
  end if;
  if exists (select 1 from public.gym_join_requests j
             where j.person_id = v.id and j.venue_id = v_venue.id and j.status = 'pending') then
    raise exception 'You''ve already asked to join %. The front desk will answer soon.', v_venue.name;
  end if;
  if gym_request_to_join.plan_id is not null and not exists (
    select 1 from public.gym_plans p
    where p.id = gym_request_to_join.plan_id and p.venue_id = v_venue.id and p.is_active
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

-- ---------------------------------------------------------------------
-- Notices to staff go by the right they are about
-- ---------------------------------------------------------------------

-- From 20261115000006_health_pro_names_and_desk_payments.sql; told: those
-- who confirm it (gym.payments).
create or replace function public.gym_request_subscription(plan_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_plan uuid := gym_request_subscription.plan_id;
  v_user uuid := (select auth.uid());
  v_plan public.gym_plans;
  v_venue public.venues;
  v_member text;
  v_id uuid;
begin
  if v_user is null then
    raise exception 'Please sign in first.';
  end if;
  select * into v_plan from public.gym_plans pl where pl.id = p_plan;
  if not found or not v_plan.is_active then
    raise exception 'This plan is no longer offered.';
  end if;
  v_venue := public.gym_require_gym(v_plan.venue_id);
  if v_venue.verification_status <> 'verified' then
    raise exception 'This gym isn''t taking members on Health Pro yet.';
  end if;
  if not exists (select 1 from public.app_modules m where m.key = 'gym_membership' and m.is_enabled)
     and not public.is_admin() then
    raise exception 'Gym memberships aren''t open yet.';
  end if;
  if exists (select 1 from public.gym_subscriptions s
             where s.venue_id = v_venue.id and s.member_id = v_user and s.status = 'pending') then
    raise exception 'You already have a request waiting at this gym.';
  end if;

  insert into public.gym_subscriptions (venue_id, member_id, plan_id, plan_name, duration_days, price)
  values (v_venue.id, v_user, v_plan.id, v_plan.name, v_plan.duration_days, v_plan.price)
  returning gym_subscriptions.id into v_id;

  select coalesce(nullif(trim(p.full_name), ''), 'A member') into v_member from public.profiles p where p.id = v_user;
  perform public.notify_venue_permission(
    v_venue.id, 'gym.payments', 'gym_membership', 'New membership request',
    v_member || ' asked for ' || v_plan.name || ' (Nu. ' || v_plan.price || '). Confirm it once they have paid.',
    '/gyms/' || v_venue.id || '/manage/requests');
  return v_id;
end;
$$;

-- From 20261108000003_gym_permissions.sql; told: those who confirm requests
-- (gym.payments).
create or replace function public.gym_cancel_subscription(subscription_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_id uuid := gym_cancel_subscription.subscription_id;
  v_user uuid := (select auth.uid());
  v_sub public.gym_subscriptions;
  v_gym text;
  v_member text;
begin
  select * into v_sub from public.gym_subscriptions s where s.id = p_id for update;
  if not found then
    raise exception 'This request no longer exists.';
  end if;
  if not (v_sub.member_id = v_user or public.has_venue_permission(v_sub.venue_id, 'gym.payments')) then
    raise exception 'You can''t cancel this request.';
  end if;
  if v_sub.status <> 'pending' then
    raise exception 'Only requests that are still waiting can be cancelled.';
  end if;
  update public.gym_subscriptions s set status = 'cancelled', cancelled_at = now(), cancelled_by = v_user
  where s.id = v_sub.id;

  select v.name into v_gym from public.venues v where v.id = v_sub.venue_id;
  if v_sub.member_id = v_user then
    select coalesce(nullif(trim(p.full_name), ''), 'A member') into v_member from public.profiles p where p.id = v_user;
    perform public.notify_venue_permission(v_sub.venue_id, 'gym.payments', 'gym_membership', 'Request cancelled',
                                           v_member || ' cancelled their request for ' || v_sub.plan_name || '.',
                                           '/gyms/' || v_sub.venue_id || '/manage/requests');
  else
    perform public.notify(v_sub.member_id, 'gym_membership', 'Your request at ' || v_gym || ' was cancelled',
                          'Contact the gym if you think this is a mistake.', '/gyms/' || v_sub.venue_id);
  end if;
end;
$$;

-- From 20261115000006_health_pro_names_and_desk_payments.sql; told: those
-- who look after the venue's page (venue.edit).
create or replace function public.save_review(venue_id uuid, rating int, comment text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_venue uuid := save_review.venue_id;
  p_rating int := save_review.rating;
  p_comment text := nullif(trim(save_review.comment), '');
  v_user uuid := (select auth.uid());
  v_name text;
begin
  if v_user is null then
    raise exception 'Please sign in first.';
  end if;
  if p_rating is null or p_rating not between 1 and 5 then
    raise exception 'Give 1 to 5 stars.';
  end if;
  if not exists (select 1 from public.venues v where v.id = p_venue and v.verification_status = 'verified') then
    raise exception 'This venue isn''t on Health Pro.';
  end if;
  if public.is_venue_staff(p_venue) then
    raise exception 'You can''t review a venue you run.';
  end if;
  if not public.has_used_venue(p_venue) then
    raise exception 'Only members who have used this venue can review it.';
  end if;
  select coalesce(nullif(trim(p.full_name), ''), 'Member') into v_name from public.profiles p where p.id = v_user;
  insert into public.reviews (venue_id, user_id, reviewer_name, rating, comment)
  values (p_venue, v_user, v_name, p_rating, p_comment)
  on conflict on constraint reviews_one_per_user do update
    set rating = excluded.rating, comment = excluded.comment, reviewer_name = excluded.reviewer_name;
  perform public.notify_venue_permission(p_venue, 'venue.edit', null, 'New review: ' || p_rating || ' stars',
                                         p_comment, '/manage/' || p_venue);
end;
$$;

-- From 20261115000006_health_pro_names_and_desk_payments.sql; told: those
-- who look after the venue's page (venue.edit).
create or replace function public.review_venue(venue_id uuid, approve boolean, note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_venue uuid := review_venue.venue_id;
  p_approve boolean := review_venue.approve;
  p_note text := nullif(trim(review_venue.note), '');
  v_name text;
begin
  if not public.has_permission('venues.verify') then
    raise exception 'Only the Health Pro team can verify venues.';
  end if;
  if not p_approve and p_note is null then
    raise exception 'Say why it is sent back, so the owner can fix it.';
  end if;
  update public.venues v set
    verification_status = case when p_approve then 'verified' else 'rejected' end,
    verification_note   = case when p_approve then null else p_note end,
    verified_at         = case when p_approve then now() else null end,
    verified_by         = case when p_approve then (select auth.uid()) else null end
  where v.id = p_venue
  returning v.name into v_name;
  if v_name is null then
    raise exception 'This venue no longer exists.';
  end if;
  perform public.notify_venue_permission(
    p_venue, 'venue.edit', null,
    case when p_approve then v_name || ' is live on Health Pro' else v_name || ' needs changes' end,
    case when p_approve then 'Members can now find it and join.' else p_note end,
    '/manage/' || p_venue);
end;
$$;

-- Nothing goes by a role's key any more (the Owner aside).
drop function if exists public.notify_venue_staff(uuid, text, text, text, text, text[]);
drop function if exists public.is_venue_manager(uuid);
