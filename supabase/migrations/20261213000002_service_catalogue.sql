-- =====================================================================
-- The services organisations offer, kept by the Health Pro team (Admin ->
-- Master data -> Services offered), and ticked by each branch.
--   * service_categories: the groups (Fitness & Gyms, Mind & Mental
--     Wellness...), in order, on or off.
--   * service_offerings: the services in each group (Gym & Strength
--     Training, Personal Training...), with what they cover. Only the team
--     adds them: organisations tick, never type their own.
--   * venue_services: what one branch offers (its ticks). Seen by whoever
--     may see the branch.
--   * save_service_category, save_service_offering,
--     delete_service_category, delete_service_offering: masters.manage;
--     one in use is turned off rather than deleted.
--   * set_venue_services(venue_id, category_id, offering_ids): a branch's
--     ticks in one group, by whoever has venue.edit there.
--   * service_providers(): for masters.manage, every branch's ticks with
--     where it is, so the team sees what is offered where.
--   * Seeds the first five groups and their nineteen services.
-- Safe to re-run.
-- =====================================================================

create table if not exists public.service_categories (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (char_length(name) between 2 and 80),
  description text check (char_length(description) <= 300),
  sort_order  int not null default 100 check (sort_order between 0 and 10000),
  is_active   boolean not null default true,
  created_at  timestamptz not null default now()
);
create unique index if not exists service_categories_name on public.service_categories (lower(name));

create table if not exists public.service_offerings (
  id          uuid primary key default gen_random_uuid(),
  category_id uuid not null references public.service_categories (id) on delete restrict,
  name        text not null check (char_length(name) between 2 and 80),
  description text check (char_length(description) <= 300),
  sort_order  int not null default 100 check (sort_order between 0 and 10000),
  is_active   boolean not null default true,
  created_at  timestamptz not null default now()
);
create unique index if not exists service_offerings_name on public.service_offerings (category_id, lower(name));

create table if not exists public.venue_services (
  venue_id    uuid not null references public.venues (id) on delete cascade,
  offering_id uuid not null references public.service_offerings (id) on delete restrict,
  added_by    uuid constraint venue_services_added_by_fkey references public.profiles (id) on delete set null,
  created_at  timestamptz not null default now(),
  primary key (venue_id, offering_id)
);
create index if not exists venue_services_offering on public.venue_services (offering_id);

alter table public.service_categories enable row level security;
alter table public.service_offerings enable row level security;
alter table public.venue_services enable row level security;
revoke all on public.service_categories, public.service_offerings, public.venue_services from anon, authenticated;
grant select on public.service_categories, public.service_offerings, public.venue_services to anon, authenticated;

-- The lists: the ones on for everyone; turned-off ones too for whoever keeps them.
drop policy if exists "service_categories: active, for visitors" on public.service_categories;
create policy "service_categories: active, for visitors" on public.service_categories for select to anon using (is_active);
drop policy if exists "service_categories: active, and master managers" on public.service_categories;
create policy "service_categories: active, and master managers" on public.service_categories for select to authenticated
  using (is_active or (select public.has_permission('masters.manage')));
drop policy if exists "service_offerings: active, for visitors" on public.service_offerings;
create policy "service_offerings: active, for visitors" on public.service_offerings for select to anon using (is_active);
drop policy if exists "service_offerings: active, and master managers" on public.service_offerings;
create policy "service_offerings: active, and master managers" on public.service_offerings for select to authenticated
  using (is_active or (select public.has_permission('masters.manage')));
-- A branch's ticks: for whoever may see the branch (its own rules decide).
drop policy if exists "venue_services: whoever sees the branch" on public.venue_services;
create policy "venue_services: whoever sees the branch" on public.venue_services for select to anon, authenticated
  using (exists (select 1 from public.venues v where v.id = venue_services.venue_id));

-- ---------------------------------------------------------------------
-- The team keeps the lists
-- ---------------------------------------------------------------------

-- Adds a group ([category_id] null) or changes one, from [details]: name,
-- description, sort_order, active. Its id.
create or replace function public.save_service_category(category_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(save_service_category.details, '{}'::jsonb);
  v_id uuid := save_service_category.category_id;
  v_name text := regexp_replace(trim(coalesce(d ->> 'name', '')), '\s+', ' ', 'g');
  v_description text := nullif(trim(coalesce(d ->> 'description', '')), '');
  v_order_text text := nullif(trim(coalesce(d ->> 'sort_order', '')), '');
  v_active boolean := coalesce((d ->> 'active')::boolean, true);
  v_order int := 100;
begin
  if not public.has_permission('masters.manage') then
    raise exception 'Only people who keep the master data can change it.';
  end if;
  if char_length(v_name) not between 2 and 80 then
    raise exception 'Enter the group''s name (2 to 80 letters).';
  end if;
  if char_length(v_description) > 300 then
    raise exception 'Keep the description to 300 letters.';
  end if;
  if v_order_text is not null then
    if v_order_text !~ '^\d{1,5}$' or v_order_text::int > 10000 then
      raise exception 'The order is a number from 0 to 10000.';
    end if;
    v_order := v_order_text::int;
  end if;
  if exists (select 1 from public.service_categories c
             where lower(c.name) = lower(v_name) and c.id is distinct from v_id) then
    raise exception 'There is already a group called %.', v_name;
  end if;
  if v_id is null then
    insert into public.service_categories (name, description, sort_order, is_active)
    values (v_name, v_description, v_order, v_active)
    returning id into v_id;
  else
    update public.service_categories c
       set name = v_name, description = v_description, sort_order = v_order, is_active = v_active
     where c.id = v_id;
    if not found then
      raise exception 'That group was deleted.';
    end if;
  end if;
  return v_id;
end;
$$;

-- Adds a service ([offering_id] null) or changes one, from [details]:
-- category_id, name, description (what it covers), sort_order, active. Its id.
create or replace function public.save_service_offering(offering_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(save_service_offering.details, '{}'::jsonb);
  v_id uuid := save_service_offering.offering_id;
  v_category_text text := nullif(trim(coalesce(d ->> 'category_id', '')), '');
  v_category uuid;
  v_name text := regexp_replace(trim(coalesce(d ->> 'name', '')), '\s+', ' ', 'g');
  v_description text := nullif(trim(coalesce(d ->> 'description', '')), '');
  v_order_text text := nullif(trim(coalesce(d ->> 'sort_order', '')), '');
  v_active boolean := coalesce((d ->> 'active')::boolean, true);
  v_order int := 100;
begin
  if not public.has_permission('masters.manage') then
    raise exception 'Only people who keep the master data can change it.';
  end if;
  if v_category_text is null
     or v_category_text !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    raise exception 'Choose the group it belongs to.';
  end if;
  select c.id into v_category from public.service_categories c where c.id = v_category_text::uuid;
  if v_category is null then
    raise exception 'Choose the group it belongs to.';
  end if;
  if char_length(v_name) not between 2 and 80 then
    raise exception 'Enter the service''s name (2 to 80 letters).';
  end if;
  if char_length(v_description) > 300 then
    raise exception 'Keep what it covers to 300 letters.';
  end if;
  if v_order_text is not null then
    if v_order_text !~ '^\d{1,5}$' or v_order_text::int > 10000 then
      raise exception 'The order is a number from 0 to 10000.';
    end if;
    v_order := v_order_text::int;
  end if;
  if exists (select 1 from public.service_offerings o
             where o.category_id = v_category and lower(o.name) = lower(v_name) and o.id is distinct from v_id) then
    raise exception 'This group already has %.', v_name;
  end if;
  if v_id is null then
    insert into public.service_offerings (category_id, name, description, sort_order, is_active)
    values (v_category, v_name, v_description, v_order, v_active)
    returning id into v_id;
  else
    -- Moving a ticked service to another group would leave branches' ticks in the wrong place.
    if exists (select 1 from public.service_offerings o where o.id = v_id and o.category_id <> v_category)
       and exists (select 1 from public.venue_services vs where vs.offering_id = v_id) then
      raise exception 'Branches offer this service, so it stays in its group. Turn it off and add it to the other group.';
    end if;
    update public.service_offerings o
       set category_id = v_category, name = v_name, description = v_description, sort_order = v_order,
           is_active = v_active
     where o.id = v_id;
    if not found then
      raise exception 'That service was deleted.';
    end if;
  end if;
  return v_id;
end;
$$;

-- Deletes a group that has no services; one with services is turned off instead.
create or replace function public.delete_service_category(category_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.has_permission('masters.manage') then
    raise exception 'Only people who keep the master data can change it.';
  end if;
  if exists (select 1 from public.service_offerings o where o.category_id = delete_service_category.category_id) then
    raise exception 'This group has services. Delete them first, or turn the group off.';
  end if;
  delete from public.service_categories c where c.id = delete_service_category.category_id;
end;
$$;

-- Deletes a service no branch offers; one in use is turned off instead.
create or replace function public.delete_service_offering(offering_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.has_permission('masters.manage') then
    raise exception 'Only people who keep the master data can change it.';
  end if;
  if exists (select 1 from public.venue_services vs where vs.offering_id = delete_service_offering.offering_id) then
    raise exception 'Branches offer this service. Turn it off instead: they keep it, and nobody new can tick it.';
  end if;
  delete from public.service_offerings o where o.id = delete_service_offering.offering_id;
end;
$$;

-- ---------------------------------------------------------------------
-- A branch ticks what it offers
-- ---------------------------------------------------------------------

-- [venue_id]'s services in the group [category_id] become [offering_ids]
-- (the group's services that are on): the others in the group are
-- unticked. A turned-off service it already has stays. How many it now
-- has in the group.
create or replace function public.set_venue_services(venue_id uuid, category_id uuid, offering_ids uuid[])
returns int
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_venue uuid := set_venue_services.venue_id;
  v_category uuid := set_venue_services.category_id;
  v_ids uuid[] := coalesce(set_venue_services.offering_ids, '{}');
  v_count int;
begin
  if not public.has_venue_permission(v_venue, 'venue.edit') then
    raise exception 'Only those who keep this branch''s details can say what it offers.';
  end if;
  if not exists (select 1 from public.service_categories c where c.id = v_category and c.is_active) then
    raise exception 'Choose one of the service groups.';
  end if;
  if cardinality(v_ids) > 50 then
    raise exception 'Up to 50 services in one group.';
  end if;
  if exists (select 1 from unnest(v_ids) x
             where not exists (select 1 from public.service_offerings o
                               where o.id = x and o.category_id = v_category and o.is_active)) then
    raise exception 'A service you ticked isn''t offered in this group any more. Open it again.';
  end if;

  delete from public.venue_services vs
   using public.service_offerings o
   where vs.venue_id = v_venue and o.id = vs.offering_id and o.category_id = v_category and o.is_active
     and not (vs.offering_id = any (v_ids));
  insert into public.venue_services (venue_id, offering_id, added_by)
  select v_venue, x, (select auth.uid()) from unnest(v_ids) x
  on conflict do nothing;

  select count(*) into v_count
  from public.venue_services vs join public.service_offerings o on o.id = vs.offering_id
  where vs.venue_id = v_venue and o.category_id = v_category;
  return v_count;
end;
$$;

-- ---------------------------------------------------------------------
-- What is offered where, for the team
-- ---------------------------------------------------------------------

-- Every branch's ticks: the service and its group, the branch, its
-- organisation, where it is, whether it is verified. For masters.manage.
create or replace function public.service_providers()
returns table (offering_id uuid, category_id uuid, venue_id uuid, venue_name text, organisation_name text,
               dzongkhag text, town text, verification_status text, added_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.has_permission('masters.manage') then
    raise exception 'Only people who keep the master data can see this.';
  end if;
  return query
    select vs.offering_id, o.category_id, v.id, v.name, org.name, v.dzongkhag, v.town, v.verification_status,
           vs.created_at
    from public.venue_services vs
    join public.service_offerings o on o.id = vs.offering_id
    join public.venues v on v.id = vs.venue_id
    left join public.organisations org on org.id = v.organisation_id
    order by v.dzongkhag, lower(v.name);
end;
$$;

revoke execute on function public.save_service_category(uuid, jsonb), public.save_service_offering(uuid, jsonb),
  public.delete_service_category(uuid), public.delete_service_offering(uuid),
  public.set_venue_services(uuid, uuid, uuid[]), public.service_providers() from public, anon;
grant execute on function public.save_service_category(uuid, jsonb), public.save_service_offering(uuid, jsonb),
  public.delete_service_category(uuid), public.delete_service_offering(uuid),
  public.set_venue_services(uuid, uuid, uuid[]), public.service_providers() to authenticated;

-- ---------------------------------------------------------------------
-- The first groups and services (the team changes them in Master data)
-- ---------------------------------------------------------------------

insert into public.service_categories (id, name, sort_order) values
  ('5e7a1c00-0000-4000-8000-000000000001', 'Fitness & Gyms', 10),
  ('5e7a1c00-0000-4000-8000-000000000002', 'Mind & Mental Wellness', 20),
  ('5e7a1c00-0000-4000-8000-000000000003', 'Spa, Recovery & Traditional Wellness', 30),
  ('5e7a1c00-0000-4000-8000-000000000004', 'Sports & Outdoor Activities', 40),
  ('5e7a1c00-0000-4000-8000-000000000005', 'Nutrition & Preventive Health', 50)
on conflict (id) do nothing;

insert into public.service_offerings (id, category_id, name, description, sort_order) values
  ('5e7a1c00-0000-4000-8000-000000000101', '5e7a1c00-0000-4000-8000-000000000001', 'Gym & Strength Training',
   'Weight training, cardio, weight loss, and muscle gain programs', 10),
  ('5e7a1c00-0000-4000-8000-000000000102', '5e7a1c00-0000-4000-8000-000000000001', 'Personal Training',
   '1-on-1 fitness coaching (in-gym or at-home)', 20),
  ('5e7a1c00-0000-4000-8000-000000000103', '5e7a1c00-0000-4000-8000-000000000001', 'Combat & Martial Arts',
   'Boxing, kickboxing, Taekwondo, and MMA', 30),
  ('5e7a1c00-0000-4000-8000-000000000104', '5e7a1c00-0000-4000-8000-000000000001', 'Group Classes',
   'Zumba, aerobics, HIIT, CrossFit, and Pilates', 40),
  ('5e7a1c00-0000-4000-8000-000000000201', '5e7a1c00-0000-4000-8000-000000000002', 'Yoga',
   'Hatha, Vinyasa, power yoga, restorative yoga, and beginner classes', 10),
  ('5e7a1c00-0000-4000-8000-000000000202', '5e7a1c00-0000-4000-8000-000000000002', 'Meditation & Mindfulness',
   'Guided sessions, breathwork, and weekend mindfulness retreats', 20),
  ('5e7a1c00-0000-4000-8000-000000000203', '5e7a1c00-0000-4000-8000-000000000002', 'Counseling & Therapy',
   'Stress management, anxiety support, mental health counseling, and life coaching', 30),
  ('5e7a1c00-0000-4000-8000-000000000204', '5e7a1c00-0000-4000-8000-000000000002', 'Alternative Calm',
   'Sound healing and guided relaxation sessions', 40),
  ('5e7a1c00-0000-4000-8000-000000000301', '5e7a1c00-0000-4000-8000-000000000003', 'Thermal Therapy',
   'Sauna, steam rooms, and ice baths / cold plunges', 10),
  ('5e7a1c00-0000-4000-8000-000000000302', '5e7a1c00-0000-4000-8000-000000000003', 'Traditional Hot Stone Baths (Dotsho)',
   'Herbal and river-stone bathhouses', 20),
  ('5e7a1c00-0000-4000-8000-000000000303', '5e7a1c00-0000-4000-8000-000000000003', 'Massage & Bodywork',
   'Sports recovery massage, deep tissue, aromatherapy, and foot reflexology', 30),
  ('5e7a1c00-0000-4000-8000-000000000304', '5e7a1c00-0000-4000-8000-000000000003', 'Rehab & Mobility',
   'Physiotherapy, assisted stretching, posture correction, and acupuncture', 40),
  ('5e7a1c00-0000-4000-8000-000000000401', '5e7a1c00-0000-4000-8000-000000000004', 'Cycling & Mountain Biking',
   'Guided trail rides, cycling clubs, and bike rentals', 10),
  ('5e7a1c00-0000-4000-8000-000000000402', '5e7a1c00-0000-4000-8000-000000000004', 'Hiking & Running Clubs',
   'Organized weekend hikes, trail runs, and walking groups', 20),
  ('5e7a1c00-0000-4000-8000-000000000403', '5e7a1c00-0000-4000-8000-000000000004', 'Court & Field Bookings',
   'Futsal, badminton, basketball, tennis, indoor golf simulators, and swimming pools', 30),
  ('5e7a1c00-0000-4000-8000-000000000404', '5e7a1c00-0000-4000-8000-000000000004', 'Traditional Sports',
   'Archery and Khuru ranges or group sessions', 40),
  ('5e7a1c00-0000-4000-8000-000000000501', '5e7a1c00-0000-4000-8000-000000000005', 'Diet & Nutrition Coaching',
   'Personalized weight-loss, muscle-gain, and lifestyle meal plans', 10),
  ('5e7a1c00-0000-4000-8000-000000000502', '5e7a1c00-0000-4000-8000-000000000005', 'Healthy Food Partners',
   'Pre-ordered protein bowls, healthy meal subscriptions, and detox juices', 20),
  ('5e7a1c00-0000-4000-8000-000000000503', '5e7a1c00-0000-4000-8000-000000000005', 'Health Checkups & Tracking',
   'Body composition analysis (BMI/body fat), sleep coaching, and basic wellness screenings', 30)
on conflict (id) do nothing;
