-- Organisation plans: what Health Pro offers organisations (a gym, pool,
-- studio or centre) that join it, a section of cards on the Welcome page.
-- The Health Pro team keeps it all (Admin -> Organisation plans, the
-- 'plans.manage' permission):
--   the section (organisation_plans_page, one row): whether it shows, its
--     eyebrow, heading (and the words of it in colour), a line, and a button
--     to Register your organisation (or none);
--   each plan (organisation_plans): name, a line on who it's for, an icon,
--     a badge ('Most popular'), the price in Ngultrum (0 free, none "Ask
--     us") each month, 3 months, 6 months, year or one time, a price it
--     was (struck through), a note under the price, up to 10 points it
--     includes and 10 it doesn't, its button's words and where it goes
--     (Register your organisation, or a link, email or phone), whether it
--     stands out (at most one), whether it shows, and its place in the row.
-- Up to 4 plans show at once. Anyone (a visitor too) reads what shows.
-- Nothing is billed here: the cards only say what Health Pro charges.
-- Safe to re-run.

-- ---------------------------------------------------------------------
-- 1. The plans
-- ---------------------------------------------------------------------

create table if not exists public.organisation_plans (
  id              uuid primary key default gen_random_uuid(),
  name            text not null check (char_length(name) between 2 and 40),
  -- Who it's for ('For one small place'); none for no line.
  tagline         text check (tagline is null or char_length(tagline) <= 80),
  -- One of the app's plan icons (OrganisationPlanIcons); none: by its place.
  icon            text check (icon is null or icon ~ '^[a-z][a-z_]{1,30}$'),
  -- A tab on the card's top ('Most popular', 'Launch offer'); none for none.
  badge           text check (badge is null or char_length(badge) <= 24),
  -- Ngultrum each billing_period; 0 is free, null is "Ask us".
  price           numeric(12, 2) check (price is null or price between 0 and 10000000),
  -- What it cost before, struck through beside the price.
  compare_price   numeric(12, 2) check (compare_price is null or compare_price between 1 and 10000000),
  billing_period  text not null default 'month'
                  check (billing_period in ('month', 'quarter', 'half_year', 'year', 'once')),
  -- A small line under the price ('Billed once a year', 'First month free').
  price_note      text check (price_note is null or char_length(price_note) <= 80),
  features        text[] not null default '{}' check (cardinality(features) <= 10),
  -- What it doesn't include, crossed out under the features.
  excluded        text[] not null default '{}' check (cardinality(excluded) <= 10),
  -- The button's words; none: 'Get started'.
  button_label    text check (button_label is null or char_length(button_label) <= 30),
  -- Where the button goes: https, mailto: or tel:; none: Register your organisation.
  button_link     text check (button_link is null or (char_length(button_link) <= 300 and button_link ~ '^(https://|mailto:|tel:)')),
  -- The one that stands out, deep green (at most one).
  featured        boolean not null default false,
  -- On the Welcome page.
  active          boolean not null default true,
  sort_order      int not null default 100 check (sort_order between 0 and 10000),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);
create unique index if not exists organisation_plans_one_featured on public.organisation_plans (featured) where featured;

drop trigger if exists organisation_plans_updated_at on public.organisation_plans;
create trigger organisation_plans_updated_at before update on public.organisation_plans
  for each row execute function public.set_updated_at();

-- Anyone reads the plans that show; the team reads them all. Only the
-- functions below write.
alter table public.organisation_plans enable row level security;
revoke all on public.organisation_plans from anon, authenticated;
grant select on public.organisation_plans to anon, authenticated;
drop policy if exists "organisation_plans: visitors see those shown" on public.organisation_plans;
create policy "organisation_plans: visitors see those shown" on public.organisation_plans for select to anon
  using (active);
drop policy if exists "organisation_plans: those shown, and the team" on public.organisation_plans;
create policy "organisation_plans: those shown, and the team" on public.organisation_plans for select to authenticated
  using (active or public.has_permission('plans.manage'));

-- ---------------------------------------------------------------------
-- 2. The section
-- ---------------------------------------------------------------------

create table if not exists public.organisation_plans_page (
  id            boolean primary key default true check (id),
  -- Whether the section shows at all (with at least one plan showing).
  visible       boolean not null default true,
  eyebrow       text not null default 'FOR ORGANISATIONS' check (char_length(eyebrow) between 1 and 40),
  title         text not null default 'Plans for your organisation' check (char_length(title) between 2 and 80),
  -- How the heading ends, in colour; none for none.
  accent        text default 'your organisation' check (accent is null or char_length(accent) <= 80),
  intro         text default 'Run your gym, pool, studio or centre on Health Pro: members, packages, check-in and payments in one place.'
                check (intro is null or char_length(intro) <= 300),
  -- The section's button to Register your organisation; none for no button.
  button_label  text default 'Register your organisation' check (button_label is null or char_length(button_label) <= 40),
  updated_at    timestamptz not null default now()
);
insert into public.organisation_plans_page (id) values (true) on conflict (id) do nothing;

drop trigger if exists organisation_plans_page_updated_at on public.organisation_plans_page;
create trigger organisation_plans_page_updated_at before update on public.organisation_plans_page
  for each row execute function public.set_updated_at();

alter table public.organisation_plans_page enable row level security;
revoke all on public.organisation_plans_page from anon, authenticated;
grant select on public.organisation_plans_page to anon, authenticated;
drop policy if exists "organisation_plans_page: anyone reads it" on public.organisation_plans_page;
create policy "organisation_plans_page: anyone reads it" on public.organisation_plans_page for select to anon, authenticated
  using (true);

-- ---------------------------------------------------------------------
-- 3. The permission
-- ---------------------------------------------------------------------

-- As in 20261118000002: seen for the first time, the platform_admin role
-- gets it; after that, admins choose.
do $$
declare
  v_new_permissions text[];
begin
  with saved as (
    insert into public.permissions (key, scope, name, description, sort_order) values
      ('plans.manage', 'platform', 'Organisation plans',
       'Set the plans and prices for organisations shown on the Welcome page', 90)
    on conflict (key) do update
      set scope = excluded.scope, name = excluded.name, description = excluded.description,
          sort_order = excluded.sort_order
    returning key, (xmax = 0) as inserted
  )
  select coalesce(array_agg(key) filter (where inserted), '{}') into v_new_permissions from saved;

  insert into public.role_permissions (role_id, permission_key)
  select r.id, 'plans.manage'
  from public.roles r
  where r.key = 'platform_admin' and 'plans.manage' = any (v_new_permissions)
  on conflict do nothing;
end;
$$;

-- ---------------------------------------------------------------------
-- 4. Keeping them
-- ---------------------------------------------------------------------

-- The lines of a JSON array, trimmed, empty ones left out, in order.
create or replace function public.plan_lines(lines jsonb)
returns text[]
language sql
immutable
set search_path = ''
as $$
  select coalesce(array_agg(btrim(f) order by n), '{}')
  from jsonb_array_elements_text(case when jsonb_typeof(lines) = 'array' then lines else '[]'::jsonb end)
       with ordinality as x(f, n)
  where btrim(f) <> '';
$$;

revoke all on function public.plan_lines(jsonb) from public;

-- Adds a plan (plan_id null) or changes one. details: {name, tagline,
-- icon, badge, price (null for "Ask us"), compare_price, billing_period,
-- price_note, features[], excluded[], button_label, button_link, featured,
-- active, sort_order}. Making one stand out takes it off the others.
-- Returns its id.
create or replace function public.save_organisation_plan(plan_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  d jsonb := coalesce(details, '{}'::jsonb);
  v_name text := regexp_replace(btrim(coalesce(d ->> 'name', '')), '\s+', ' ', 'g');
  v_tagline text := nullif(btrim(coalesce(d ->> 'tagline', '')), '');
  v_icon text := nullif(btrim(coalesce(d ->> 'icon', '')), '');
  v_badge text := nullif(btrim(coalesce(d ->> 'badge', '')), '');
  v_price numeric := nullif(d ->> 'price', '')::numeric;
  v_compare numeric := nullif(d ->> 'compare_price', '')::numeric;
  v_period text := coalesce(nullif(d ->> 'billing_period', ''), 'month');
  v_note text := nullif(btrim(coalesce(d ->> 'price_note', '')), '');
  v_features text[] := public.plan_lines(d -> 'features');
  v_excluded text[] := public.plan_lines(d -> 'excluded');
  v_label text := nullif(btrim(coalesce(d ->> 'button_label', '')), '');
  v_link text := nullif(btrim(coalesce(d ->> 'button_link', '')), '');
  v_featured boolean := coalesce((d ->> 'featured')::boolean, false);
  v_active boolean := coalesce((d ->> 'active')::boolean, true);
  v_order int := coalesce((d ->> 'sort_order')::int, 100);
  v_id uuid;
begin
  if not public.has_permission('plans.manage') then
    raise exception 'Only the Health Pro team can change organisation plans' using errcode = '42501';
  end if;
  if char_length(v_name) not between 2 and 40 then
    raise exception 'Enter the plan''s name (2 to 40 letters)' using errcode = '22023';
  end if;
  if char_length(v_tagline) > 80 then
    raise exception 'Keep the line on who it''s for to 80 letters' using errcode = '22023';
  end if;
  if v_icon is not null and v_icon !~ '^[a-z][a-z_]{1,30}$' then
    raise exception 'Choose an icon' using errcode = '22023';
  end if;
  if char_length(v_badge) > 24 then
    raise exception 'Keep the badge to 24 letters' using errcode = '22023';
  end if;
  if v_price is not null and v_price not between 0 and 10000000 then
    raise exception 'The price is 0 (free) up to Nu. 10,000,000' using errcode = '22023';
  end if;
  if v_compare is not null and (v_price is null or v_compare <= v_price or v_compare > 10000000) then
    raise exception 'The price it was is more than the price' using errcode = '22023';
  end if;
  if v_period not in ('month', 'quarter', 'half_year', 'year', 'once') then
    raise exception 'A plan is paid each month, 3 months, 6 months or year, or once' using errcode = '22023';
  end if;
  if char_length(v_note) > 80 then
    raise exception 'Keep the note under the price to 80 letters' using errcode = '22023';
  end if;
  if cardinality(v_features) > 10 or cardinality(v_excluded) > 10 then
    raise exception 'Up to 10 points it includes, and 10 it doesn''t' using errcode = '22023';
  end if;
  if exists (select 1 from unnest(v_features || v_excluded) f where char_length(f) > 100) then
    raise exception 'Keep each point to 100 letters' using errcode = '22023';
  end if;
  if char_length(v_label) > 30 then
    raise exception 'Keep the button''s words to 30 letters' using errcode = '22023';
  end if;
  if v_link is not null and (char_length(v_link) > 300 or v_link !~ '^(https://|mailto:|tel:)') then
    raise exception 'The button''s link starts with https://, mailto: or tel:' using errcode = '22023';
  end if;
  if v_order not between 0 and 10000 then
    raise exception 'The order is a number from 0 to 10000' using errcode = '22023';
  end if;

  if v_featured then
    update public.organisation_plans p set featured = false where p.featured and p.id is distinct from plan_id;
  end if;

  if plan_id is null then
    insert into public.organisation_plans (name, tagline, icon, badge, price, compare_price, billing_period, price_note,
                                           features, excluded, button_label, button_link, featured, active, sort_order)
    values (v_name, v_tagline, v_icon, v_badge, v_price, v_compare, v_period, v_note,
            v_features, v_excluded, v_label, v_link, v_featured, v_active, v_order)
    returning id into v_id;
  else
    update public.organisation_plans p
      set name = v_name, tagline = v_tagline, icon = v_icon, badge = v_badge, price = v_price,
          compare_price = v_compare, billing_period = v_period, price_note = v_note, features = v_features,
          excluded = v_excluded, button_label = v_label, button_link = v_link, featured = v_featured,
          active = v_active, sort_order = v_order
      where p.id = plan_id
      returning p.id into v_id;
    if v_id is null then
      raise exception 'That plan is gone' using errcode = 'P0002';
    end if;
  end if;

  if (select count(*) from public.organisation_plans where active) > 4 then
    raise exception 'Up to 4 plans can show on the Welcome page: hide one first' using errcode = '22023';
  end if;
  return v_id;
end;
$$;

revoke all on function public.save_organisation_plan(uuid, jsonb) from public;
grant execute on function public.save_organisation_plan(uuid, jsonb) to authenticated;

-- Puts the plans in this order (the first first); any left out keep theirs, after.
create or replace function public.set_organisation_plan_order(plan_ids uuid[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.has_permission('plans.manage') then
    raise exception 'Only the Health Pro team can change organisation plans' using errcode = '42501';
  end if;
  update public.organisation_plans p set sort_order = least(x.n * 10, 10000)
  from unnest(coalesce(plan_ids, '{}')) with ordinality as x(id, n)
  where p.id = x.id;
end;
$$;

revoke all on function public.set_organisation_plan_order(uuid[]) from public;
grant execute on function public.set_organisation_plan_order(uuid[]) to authenticated;

-- Takes a plan away for good.
create or replace function public.delete_organisation_plan(plan_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.has_permission('plans.manage') then
    raise exception 'Only the Health Pro team can change organisation plans' using errcode = '42501';
  end if;
  delete from public.organisation_plans p where p.id = plan_id;
  if not found then
    raise exception 'That plan is gone' using errcode = 'P0002';
  end if;
end;
$$;

revoke all on function public.delete_organisation_plan(uuid) from public;
grant execute on function public.delete_organisation_plan(uuid) to authenticated;

-- Changes the section. details: {visible, eyebrow, title, accent, intro,
-- button_label (empty for no button)}.
create or replace function public.save_organisation_plans_page(details jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  d jsonb := coalesce(details, '{}'::jsonb);
  v_visible boolean := coalesce((d ->> 'visible')::boolean, true);
  v_eyebrow text := upper(btrim(coalesce(d ->> 'eyebrow', '')));
  v_title text := regexp_replace(btrim(coalesce(d ->> 'title', '')), '\s+', ' ', 'g');
  v_accent text := nullif(regexp_replace(btrim(coalesce(d ->> 'accent', '')), '\s+', ' ', 'g'), '');
  v_intro text := nullif(btrim(coalesce(d ->> 'intro', '')), '');
  v_label text := nullif(btrim(coalesce(d ->> 'button_label', '')), '');
begin
  if not public.has_permission('plans.manage') then
    raise exception 'Only the Health Pro team can change organisation plans' using errcode = '42501';
  end if;
  if char_length(v_eyebrow) not between 1 and 40 then
    raise exception 'Enter the small line above the heading (up to 40 letters)' using errcode = '22023';
  end if;
  if char_length(v_title) not between 2 and 80 then
    raise exception 'Enter the heading (2 to 80 letters)' using errcode = '22023';
  end if;
  if v_accent is not null and (char_length(v_accent) > 80 or right(v_title, char_length(v_accent)) <> v_accent) then
    raise exception 'The words in colour are how the heading ends' using errcode = '22023';
  end if;
  if char_length(v_intro) > 300 then
    raise exception 'Keep the line under the heading to 300 letters' using errcode = '22023';
  end if;
  if char_length(v_label) > 40 then
    raise exception 'Keep the button''s words to 40 letters' using errcode = '22023';
  end if;
  insert into public.organisation_plans_page (id, visible, eyebrow, title, accent, intro, button_label)
  values (true, v_visible, v_eyebrow, v_title, v_accent, v_intro, v_label)
  on conflict (id) do update
    set visible = excluded.visible, eyebrow = excluded.eyebrow, title = excluded.title, accent = excluded.accent,
        intro = excluded.intro, button_label = excluded.button_label;
end;
$$;

revoke all on function public.save_organisation_plans_page(jsonb) from public;
grant execute on function public.save_organisation_plans_page(jsonb) to authenticated;
