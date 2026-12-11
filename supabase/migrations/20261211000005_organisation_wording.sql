create or replace function public.register_venue(details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_details jsonb := register_venue.details;
  v_user uuid := (select auth.uid());
  v_type text := p_details ->> 'type';
  v_id uuid;
  v_name text;
  v_org uuid;
  v_lat double precision := (p_details ->> 'latitude')::double precision;
  v_lng double precision := (p_details ->> 'longitude')::double precision;
  v_plan_id uuid := nullif(p_details ->> 'plan_id', '')::uuid;
  v_plan public.organisation_plans;
begin
  if v_user is null then
    raise exception 'Please sign in first.';
  end if;
  if not exists (
    select 1 from public.venue_types t join public.app_modules m on m.key = t.module_key
    where t.key = v_type and (m.is_enabled or public.is_admin())
  ) then
    raise exception 'Organisations of this kind can''t be registered yet.';
  end if;
  if (select count(*) from public.venue_staff s join public.venues v on v.id = s.venue_id
      where s.user_id = v_user and s.role = 'owner' and v.verification_status = 'pending') >= 3 then
    raise exception 'You already have 3 organisations waiting for verification. Wait for the Health Pro team first.';
  end if;
  if v_plan_id is not null then
    select * into v_plan from public.organisation_plans p where p.id = v_plan_id and p.active;
    if not found then
      raise exception 'That plan isn''t offered now. Choose one of the plans shown.';
    end if;
  end if;
  perform public.venue_check_location(v_lat, v_lng);

  insert into public.venues (type, name, description, dzongkhag, town, address, phone, whatsapp, payment_info,
                             cancellation_policy, email, contact_person, latitude, longitude, opening_hours,
                             facilities, videos, created_by)
  values (
    v_type,
    trim(p_details ->> 'name'),
    nullif(trim(p_details ->> 'description'), ''),
    p_details ->> 'dzongkhag',
    nullif(trim(p_details ->> 'town'), ''),
    nullif(trim(p_details ->> 'address'), ''),
    nullif(trim(p_details ->> 'phone'), ''),
    nullif(trim(p_details ->> 'whatsapp'), ''),
    nullif(trim(p_details ->> 'payment_info'), ''),
    nullif(trim(p_details ->> 'cancellation_policy'), ''),
    nullif(lower(trim(p_details ->> 'email')), ''),
    nullif(regexp_replace(trim(coalesce(p_details ->> 'contact_person', '')), '\s+', ' ', 'g'), ''),
    v_lat,
    v_lng,
    public.venue_clean_hours(p_details -> 'opening_hours'),
    public.venue_clean_facilities(p_details -> 'facilities'),
    public.venue_clean_videos(p_details -> 'videos'),
    v_user
  )
  returning venues.id, venues.name, venues.organisation_id into v_id, v_name, v_org;

  insert into public.venue_staff (venue_id, user_id, role, added_by) values (v_id, v_user, 'owner', v_user);

  perform public.notify_admins('New organisation to verify', v_name || ' (' || v_type || ') was sent for verification.',
                               '/admin/venues');

  if v_plan_id is not null then
    update public.organisations o
      set plan_id = v_plan.id, plan_name = v_plan.name, plan_period = v_plan.billing_period, plan_price = v_plan.price,
          plan_started_on = public.bhutan_today(), plan_free_until = null
      where o.id = v_org and o.plan_period is null;
    perform public.notify_platform_permission('revenue.view', 'New organisation chose a plan',
      private.plan_chosen_words(v_name, v_plan), '/admin/billing');
  end if;
  return v_id;
end;
$$;

create or replace function public.remove_venue_staff(venue_id uuid, staff_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_venue uuid := remove_venue_staff.venue_id;
  p_user uuid := remove_venue_staff.staff_user_id;
  v_current text;
begin
  select s.role into v_current from public.venue_staff s where s.venue_id = p_venue and s.user_id = p_user for update;
  if public.has_permission('users.manage') then
    if v_current = 'owner' and not exists (select 1 from public.venue_staff s
                                           where s.venue_id = p_venue and s.role = 'owner' and s.user_id <> p_user) then
      raise exception 'An organisation needs an owner. Make someone else the owner first.';
    end if;
  else
    if not public.has_venue_permission(p_venue, 'venue.staff') then
      raise exception 'Only people who manage this organisation''s staff can remove staff.';
    end if;
    if v_current = 'owner' then
      raise exception 'The owner can''t be removed. Ask the Health Pro team to hand the organisation over.';
    end if;
    if p_user = (select auth.uid()) then
      raise exception 'You can''t remove yourself. Ask the owner.';
    end if;
    if v_current is not null and not public.can_give_role((select r.id from public.roles r where r.key = v_current), p_venue) then
      raise exception 'You can only remove people whose permissions you have yourself.';
    end if;
  end if;
  delete from public.venue_staff s where s.venue_id = p_venue and s.user_id = p_user;
end;
$$;

create or replace function public.review_venue(venue_id uuid, approve boolean, note text default null::text)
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
    raise exception 'Only the Health Pro team can verify organisations.';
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
    raise exception 'This organisation no longer exists.';
  end if;
  perform public.notify_venue_permission(
    p_venue, 'venue.edit', null,
    case when p_approve then v_name || ' is live on Health Pro' else v_name || ' needs changes' end,
    case when p_approve then 'Members can now find it and join.' else p_note end,
    '/manage/' || p_venue);
end;
$$;

create or replace function public.add_venue_staff(venue_id uuid, email text, staff_role text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_email text := lower(trim(add_venue_staff.email));
  v_user uuid;
begin
  if not (public.has_venue_permission(add_venue_staff.venue_id, 'venue.staff') or public.has_permission('users.manage')) then
    raise exception 'Only people who manage this organisation''s staff can add staff.';
  end if;
  select p.id into v_user from public.profiles p where lower(p.email) = p_email;
  if v_user is null then
    raise exception 'No Health Pro account uses %. Make their account instead.', p_email;
  end if;
  perform public.set_venue_staff_role(add_venue_staff.venue_id, v_user, add_venue_staff.staff_role);
end;
$$;

create or replace function public.set_venue_staff_role(venue_id uuid, user_id uuid, role_key text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_venue uuid := set_venue_staff_role.venue_id;
  p_user uuid := set_venue_staff_role.user_id;
  p_role text := set_venue_staff_role.role_key;
  v_me uuid := (select auth.uid());
  v_role public.roles;
  v_current text;
  v_platform boolean := public.has_permission('users.manage');
  v_venue_name text;
  v_org uuid;
begin
  select v.name, v.organisation_id into v_venue_name, v_org from public.venues v where v.id = p_venue;
  if v_venue_name is null then
    raise exception 'This organisation no longer exists.';
  end if;
  select * into v_role from public.roles r
  where r.key = p_role and r.scope = 'venue' and (r.organisation_id is null or r.organisation_id = v_org);
  if not found then
    raise exception 'Choose one of the organisation roles.';
  end if;
  if not public.role_is_on_at(v_role.id, v_org) then
    raise exception 'The % role is turned off.', v_role.name;
  end if;
  if not exists (select 1 from public.profiles p where p.id = p_user) then
    raise exception 'This account no longer exists.';
  end if;
  select s.role into v_current from public.venue_staff s where s.venue_id = p_venue and s.user_id = p_user for update;

  -- Who may first, so nobody learns anything from a change that changes nothing.
  if v_platform then
    if v_current = 'owner' and p_role <> 'owner'
       and not exists (select 1 from public.venue_staff s
                       where s.venue_id = p_venue and s.role = 'owner' and s.user_id <> p_user) then
      raise exception 'An organisation needs an owner. Make someone else the owner first.';
    end if;
  else
    if not public.has_venue_permission(p_venue, 'venue.staff') then
      raise exception 'Only people who manage this organisation''s staff can do this.';
    end if;
    if p_user = v_me then
      raise exception 'You can''t change your own role.';
    end if;
    if p_role = 'owner' then
      raise exception 'Only the Health Pro team can make someone an owner.';
    end if;
    if v_current = 'owner' then
      raise exception 'They own this organisation already.';
    end if;
    if not public.can_give_role(v_role.id, p_venue)
       or (v_current is not null and not public.can_give_role((select r.id from public.roles r where r.key = v_current), p_venue)) then
      raise exception 'You can only give roles whose permissions you have yourself.';
    end if;
  end if;
  if v_current is not distinct from p_role then
    return;
  end if;

  insert into public.venue_staff (venue_id, user_id, role, added_by)
  values (p_venue, p_user, p_role, v_me)
  on conflict on constraint venue_staff_pkey do update set role = excluded.role;

  perform public.notify(p_user, null,
                        case when v_current is null then 'You were added to ' || v_venue_name
                             else 'Your role at ' || v_venue_name || ' changed' end,
                        'You are ' || v_role.name || ' there. Find it under Your organisations.', '/manage/' || p_venue);
end;
$$;

create or replace function public.venue_staff_role_fits()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.roles r join public.venues v on v.id = new.venue_id
    where r.key = new.role and r.scope = 'venue' and (r.organisation_id is null or r.organisation_id = v.organisation_id)
  ) then
    raise exception 'The % role isn''t one of this organisation''s.', new.role;
  end if;
  return new;
end;
$$;

create or replace function public.set_organisation_role(organisation_id uuid, role_id uuid, active boolean, permission_keys text[] default null::text[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_org uuid := set_organisation_role.organisation_id;
  p_active boolean := coalesce(set_organisation_role.active, true);
  p_keys text[] := case when set_organisation_role.permission_keys is null then null
                        else array(select distinct k from unnest(set_organisation_role.permission_keys) k) end;
  v_role public.roles;
  v_before text[];
  v_after text[];
  v_was_on boolean;
  v_check text[];
begin
  if not exists (select 1 from public.organisations o where o.id = p_org) then
    raise exception 'This organisation no longer exists.';
  end if;
  if not public.can_manage_organisation_roles(p_org) then
    raise exception 'Only people who manage this organisation''s roles can change them.';
  end if;
  select * into v_role from public.roles r where r.id = set_organisation_role.role_id;
  if not found or v_role.scope <> 'venue' then
    raise exception 'Choose one of the organisation roles.';
  end if;
  if v_role.organisation_id is not null then
    raise exception '% is the organisation''s own role: change it directly.', v_role.name;
  end if;
  if v_role.key = 'owner' then
    raise exception 'The Owner role always has every permission and can''t be changed.';
  end if;
  if p_keys is not null and exists (
       select 1 from unnest(p_keys) k
       where not exists (select 1 from public.permissions pm where pm.key = k and pm.scope = 'venue')) then
    raise exception 'Some of those permissions aren''t for organisation roles.';
  end if;

  -- As save_role: the organisation's people change only what they have.
  if not public.has_permission('roles.manage') then
    v_before := array(select public.role_permission_keys(v_role.id, p_org));
    v_after := coalesce(p_keys, array(select rp.permission_key from public.role_permissions rp where rp.role_id = v_role.id));
    v_was_on := coalesce((select s.is_active from public.organisation_role_settings s
                          where s.organisation_id = p_org and s.role_id = v_role.id), true);
    v_check := array((select unnest(v_after) except select unnest(v_before))
                     union (select unnest(v_before) except select unnest(v_after)));
    if v_was_on is distinct from p_active then
      v_check := v_check || v_before || v_after;
    end if;
    if exists (select 1 from unnest(v_check) k where not public.has_organisation_permission(p_org, k)) then
      raise exception 'You can only give or take away permissions you have yourself, at all of the organisation''s branches.';
    end if;
  end if;

  if p_keys is null and p_active then
    delete from public.organisation_role_settings s where s.organisation_id = p_org and s.role_id = v_role.id;
    return;
  end if;
  insert into public.organisation_role_settings (organisation_id, role_id, is_active, custom_permissions, updated_by)
  values (p_org, v_role.id, p_active, p_keys is not null, (select auth.uid()))
  on conflict on constraint organisation_role_settings_pkey do update
    set is_active = excluded.is_active, custom_permissions = excluded.custom_permissions,
        updated_by = excluded.updated_by, updated_at = now();
  delete from public.organisation_role_permissions op
  where op.organisation_id = p_org and op.role_id = v_role.id
    and (p_keys is null or not (op.permission_key = any (p_keys)));
  insert into public.organisation_role_permissions (organisation_id, role_id, permission_key)
  select p_org, v_role.id, k from unnest(coalesce(p_keys, '{}')) k
  on conflict do nothing;
end;
$$;

create or replace function public.delete_organisation(organisation_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_venues int;
begin
  if not public.has_permission('organisations.manage') then
    raise exception 'Only people who manage organisations can change them.';
  end if;
  select count(*) into v_venues from public.venues v where v.organisation_id = delete_organisation.organisation_id;
  if v_venues > 0 then
    raise exception '% branches belong to it. Move them to another organisation first.', v_venues;
  end if;
  delete from public.organisations o where o.id = delete_organisation.organisation_id;
end;
$$;

create or replace function public.set_venue_promo_video(venue_id uuid, path text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_venue uuid := set_venue_promo_video.venue_id;
  p_path text := nullif(trim(set_venue_promo_video.path), '');
begin
  if not public.has_venue_permission(p_venue, 'venue.edit') then
    raise exception 'Only people who can edit this organisation can change it.';
  end if;
  if p_path is not null then
    if p_path !~ ('^' || p_venue::text || '/[0-9A-Za-z._-]{1,100}\.(mp4|webm|mov)$') then
      raise exception 'Upload the video to Health Pro.';
    end if;
    if not exists (select 1 from storage.objects o where o.bucket_id = 'venue-videos' and o.name = p_path) then
      raise exception 'Upload the video to Health Pro.';
    end if;
  end if;
  update public.venues v set promo_video = p_path where v.id = p_venue;
  if not found then
    raise exception 'This organisation no longer exists.';
  end if;
end;
$$;

create or replace function public.update_venue(venue_id uuid, details jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_venue uuid := update_venue.venue_id;
  p_details jsonb := update_venue.details;
  v_venue public.venues;
  v_photos text[];
  v_resubmit boolean;
  v_lat double precision;
  v_lng double precision;
begin
  if not public.has_venue_permission(p_venue, 'venue.edit') then
    raise exception 'Only people who can edit this organisation can change it.';
  end if;
  select * into v_venue from public.venues v where v.id = p_venue for update;
  if not found then
    raise exception 'This organisation no longer exists.';
  end if;
  v_resubmit := v_venue.verification_status = 'rejected'
                and exists (select 1 from jsonb_object_keys(p_details) k
                            where k not in ('photos', 'videos', 'facilities', 'opening_hours'));

  if p_details ? 'photos' then
    v_photos := array(select jsonb_array_elements_text(p_details -> 'photos'));
    if exists (select 1 from unnest(v_photos) u where u !~ '^https://') then
      raise exception 'Photos must be uploaded to Health Pro.';
    end if;
    if cardinality(v_photos) > 30 then
      raise exception 'Up to 30 photos.';
    end if;
  end if;
  v_lat := case when p_details ? 'latitude' then (p_details ->> 'latitude')::double precision else v_venue.latitude end;
  v_lng := case when p_details ? 'longitude' then (p_details ->> 'longitude')::double precision else v_venue.longitude end;
  perform public.venue_check_location(v_lat, v_lng);

  update public.venues v set
    name                = case when p_details ? 'name' then trim(p_details ->> 'name') else v.name end,
    description         = case when p_details ? 'description' then nullif(trim(p_details ->> 'description'), '') else v.description end,
    dzongkhag           = case when p_details ? 'dzongkhag' then p_details ->> 'dzongkhag' else v.dzongkhag end,
    town                = case when p_details ? 'town' then nullif(trim(p_details ->> 'town'), '') else v.town end,
    address             = case when p_details ? 'address' then nullif(trim(p_details ->> 'address'), '') else v.address end,
    phone               = case when p_details ? 'phone' then nullif(trim(p_details ->> 'phone'), '') else v.phone end,
    whatsapp            = case when p_details ? 'whatsapp' then nullif(trim(p_details ->> 'whatsapp'), '') else v.whatsapp end,
    latitude            = v_lat,
    longitude           = v_lng,
    photos              = case when p_details ? 'photos' then v_photos else v.photos end,
    payment_info        = case when p_details ? 'payment_info' then nullif(trim(p_details ->> 'payment_info'), '') else v.payment_info end,
    cancellation_policy = case when p_details ? 'cancellation_policy' then nullif(trim(p_details ->> 'cancellation_policy'), '') else v.cancellation_policy end,
    email               = case when p_details ? 'email' then nullif(lower(trim(p_details ->> 'email')), '') else v.email end,
    contact_person      = case when p_details ? 'contact_person'
                               then nullif(regexp_replace(trim(coalesce(p_details ->> 'contact_person', '')), '\s+', ' ', 'g'), '')
                               else v.contact_person end,
    opening_hours       = case when p_details ? 'opening_hours' then public.venue_clean_hours(p_details -> 'opening_hours') else v.opening_hours end,
    facilities          = case when p_details ? 'facilities' then public.venue_clean_facilities(p_details -> 'facilities') else v.facilities end,
    videos              = case when p_details ? 'videos' then public.venue_clean_videos(p_details -> 'videos') else v.videos end,
    verification_status = case when v_resubmit then 'pending' else v.verification_status end
  where v.id = p_venue;

  if v_resubmit then
    perform public.notify_admins('Organisation sent again', v_venue.name || ' was changed and sent for verification again.',
                                 '/admin/venues');
  end if;
end;
$$;

create or replace function public.save_review(venue_id uuid, rating integer, comment text default null::text)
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
    raise exception 'This organisation isn''t on Health Pro.';
  end if;
  if public.is_venue_staff(p_venue) then
    raise exception 'You can''t review an organisation you run.';
  end if;
  if not public.has_used_venue(p_venue) then
    raise exception 'Only members who have used this organisation can review it.';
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

create or replace function public.save_role(role_id uuid, scope text, name text, description text, active boolean, permission_keys text[], organisation_id uuid default null::uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_id uuid := save_role.role_id;
  p_name text := regexp_replace(trim(coalesce(save_role.name, '')), '\s+', ' ', 'g');
  p_description text := nullif(trim(save_role.description), '');
  p_active boolean := coalesce(save_role.active, true);
  p_keys text[] := array(select distinct k from unnest(coalesce(save_role.permission_keys, '{}')) k);
  v_team boolean := public.has_permission('roles.manage');
  v_role public.roles;
  v_scope text;
  v_org uuid;
  v_before text[] := '{}';
  v_check text[];
  v_key text;
  v_n int := 1;
begin
  if p_id is null then
    v_scope := save_role.scope;
    v_org := save_role.organisation_id;
    if v_scope is null or v_scope not in ('platform', 'venue') then
      raise exception 'Choose whether the role is for the Health Pro team or for organisations.';
    end if;
    if v_org is not null then
      if v_scope <> 'venue' then
        raise exception 'An organisation''s own roles are for its branches.';
      end if;
      if not exists (select 1 from public.organisations o where o.id = v_org) then
        raise exception 'This organisation no longer exists.';
      end if;
    end if;
  else
    select * into v_role from public.roles r where r.id = p_id for update;
    if not found then
      raise exception 'This role no longer exists.';
    end if;
    v_scope := v_role.scope;
    v_org := v_role.organisation_id;
    v_before := array(select rp.permission_key from public.role_permissions rp where rp.role_id = p_id);
  end if;

  -- Who may: the team's role managers any role; an organisation's people
  -- only its own.
  if v_org is null then
    if not v_team then
      raise exception 'Only people who manage roles can change them.';
    end if;
  elsif not public.can_manage_organisation_roles(v_org) then
    raise exception 'Only people who manage this organisation''s roles can change them.';
  end if;
  if v_role.key = 'owner' then
    raise exception 'The Owner role always has every permission and can''t be changed.';
  end if;
  if char_length(p_name) not between 2 and 60 then
    raise exception 'Enter the role''s name (2 to 60 letters).';
  end if;
  if v_org is not null and exists (select 1 from public.roles r
                                   where r.organisation_id is null and r.scope = 'venue' and lower(r.name) = lower(p_name)) then
    raise exception 'Health Pro already has a % role: change what it allows for this organisation instead.', p_name;
  end if;
  if exists (select 1 from unnest(p_keys) k
             where not exists (select 1 from public.permissions pm where pm.key = k and pm.scope = v_scope)) then
    raise exception 'Some of those permissions aren''t for this kind of role.';
  end if;

  -- Nobody hands on what they don't have. Team roles: unless a super admin.
  -- An organisation's role, for its own people: what they add or take away,
  -- and all of it when they turn the role on or off, only from what they
  -- have at all of its venues. (Venue roles the team makes are templates:
  -- the venue staff rules apply when they are given.)
  if v_scope = 'platform' and not public.is_admin()
     and exists (select 1 from unnest(p_keys) k where not public.has_permission(k)) then
    raise exception 'You can only give a role permissions you have yourself.';
  end if;
  if v_org is not null and not v_team then
    v_check := array((select unnest(p_keys) except select unnest(v_before))
                     union (select unnest(v_before) except select unnest(p_keys)));
    if p_id is not null and v_role.is_active is distinct from p_active then
      v_check := v_check || p_keys || v_before;
    end if;
    if exists (select 1 from unnest(v_check) k where not public.has_organisation_permission(v_org, k)) then
      raise exception 'You can only give or take away permissions you have yourself, at all of the organisation''s branches.';
    end if;
  end if;

  if p_id is null then
    v_key := left(trim(both '_' from regexp_replace(lower(p_name), '[^a-z0-9]+', '_', 'g')), 36);
    if v_key !~ '^[a-z]' then
      v_key := 'role_' || v_key;
    end if;
    if char_length(v_key) < 2 then
      v_key := 'role';
    end if;
    while exists (select 1 from public.roles r where r.key = case when v_n = 1 then v_key else v_key || '_' || v_n end) loop
      v_n := v_n + 1;
    end loop;
    if v_n > 1 then
      v_key := v_key || '_' || v_n;
    end if;
    insert into public.roles (key, scope, organisation_id, name, description, is_active, created_by)
    values (v_key, v_scope, v_org, p_name, p_description, p_active, (select auth.uid()))
    returning * into v_role;
  else
    update public.roles r set name = p_name, description = p_description, is_active = p_active
    where r.id = p_id returning * into v_role;
  end if;

  delete from public.role_permissions rp where rp.role_id = v_role.id and not (rp.permission_key = any (p_keys));
  insert into public.role_permissions (role_id, permission_key)
  select v_role.id, k from unnest(p_keys) k
  on conflict do nothing;
  return v_role.id;
exception when unique_violation then
  raise exception 'There is already a role called %.', p_name;
end;
$$;

create or replace function public.set_venue_organisation(venue_id uuid, organisation_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_venue uuid := set_venue_organisation.venue_id;
  p_org uuid := set_venue_organisation.organisation_id;
  v_venue public.venues;
  v_roles text;
begin
  if not public.has_permission('organisations.manage') then
    raise exception 'Only people who manage organisations can move branches.';
  end if;
  select * into v_venue from public.venues v where v.id = p_venue for update;
  if not found then
    raise exception 'This organisation no longer exists.';
  end if;
  if not exists (select 1 from public.organisations o where o.id = p_org) then
    raise exception 'This organisation no longer exists.';
  end if;
  if v_venue.organisation_id = p_org then
    return;
  end if;
  select string_agg(distinct r.name, ', ') into v_roles
  from public.venue_staff s join public.roles r on r.key = s.role
  where s.venue_id = p_venue and r.organisation_id = v_venue.organisation_id;
  if v_roles is not null then
    raise exception 'Some of its staff have its organisation''s own roles (%). Give them Health Pro-wide roles first.', v_roles;
  end if;
  update public.venues v set organisation_id = p_org where v.id = p_venue;
end;
$$;

create or replace function public.organisation_plan_of_venue(venue_id uuid)
returns jsonb
language plpgsql
STABLE SECURITY DEFINER
set search_path = ''
as $$
declare
  v_org public.organisations;
begin
  if not (exists (select 1 from public.venue_staff s
                  where s.venue_id = organisation_plan_of_venue.venue_id and s.user_id = (select auth.uid()) and s.role = 'owner')
          or public.has_permission('revenue.view')) then
    raise exception 'Only an owner sees the organisation''s plan' using errcode = '42501';
  end if;
  select o.* into v_org from public.organisations o join public.venues v on v.organisation_id = o.id
  where v.id = organisation_plan_of_venue.venue_id;
  if v_org.id is null then
    raise exception 'This organisation no longer exists.' using errcode = 'P0002';
  end if;
  return jsonb_build_object(
    'organisation_id', v_org.id, 'organisation_name', v_org.name, 'plan_id', v_org.plan_id, 'plan_name', v_org.plan_name,
    'plan_period', v_org.plan_period, 'plan_price', v_org.plan_price, 'plan_started_on', v_org.plan_started_on,
    'plan_free_until', v_org.plan_free_until, 'paid_until', public.organisation_paid_until(v_org.id),
    'standing', public.organisation_plan_standing(v_org.id),
    'invoices', coalesce((
      select jsonb_agg((to_jsonb(i) - 'created_by' - 'created_by_name' - 'voided_by' - 'voided_by_name' - 'void_reason')
                       || jsonb_build_object('receipt_no', s.receipt_no, 'paid_on', s.paid_on)
                       order by i.invoice_no desc)
      from public.subscription_invoices i
      left join public.subscription_payments s on s.id = i.payment_id
      where i.organisation_id = v_org.id and (i.voided_at is null or i.sent_count > 0)), '[]'::jsonb),
    'billing', (select to_jsonb(b) - 'id' - 'updated_at' from public.billing_settings b where b.id));
end;
$$;
