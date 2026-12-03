-- Health Pro reviews: members' reviews of Health Pro itself (not of a place
-- or a trainer: those are reviews and trainer_reviews). A member (an
-- account with a package at a place on Health Pro, now or before) writes
-- one, stars and words, from My dashboard, and may change or delete it; a
-- new or changed one waits. The Health Pro team shows or hides each one
-- (Admin -> Health Pro reviews, the 'reviews.manage' permission); the
-- Welcome page quotes those shown, naming the member by first name and
-- initial only. Safe to re-run.

create table if not exists public.app_reviews (
  id          uuid primary key default gen_random_uuid(),
  -- The member who wrote it; none for the "(Test)" samples of 20261202000002.
  user_id     uuid unique references public.profiles (id) on delete cascade,
  -- How the Welcome page names them: first name and initial ('Dechen W.').
  short_name  text not null check (char_length(short_name) between 1 and 60),
  rating      int not null check (rating between 1 and 5),
  comment     text not null check (char_length(btrim(comment)) between 10 and 500),
  -- waiting: new or changed, not shown yet; shown on the Welcome page; hidden by the team.
  status      text not null default 'waiting' check (status in ('waiting', 'shown', 'hidden')),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index if not exists app_reviews_shown on public.app_reviews (created_at desc) where status = 'shown';

drop trigger if exists app_reviews_updated_at on public.app_reviews;
create trigger app_reviews_updated_at before update on public.app_reviews
  for each row execute function public.set_updated_at();

-- Each member reads their own, the team reads them all; only the functions
-- below write. Visitors get the shown ones through shown_app_reviews().
alter table public.app_reviews enable row level security;
revoke all on public.app_reviews from anon, authenticated;
grant select on public.app_reviews to authenticated;
drop policy if exists "app_reviews: their own, and the team" on public.app_reviews;
create policy "app_reviews: their own, and the team" on public.app_reviews for select to authenticated
  using (user_id = (select auth.uid()) or public.has_permission('reviews.manage'));

-- The permission. As in 20261118000002: seen for the first time, the
-- platform_admin role gets it; after that, admins choose.
do $$
declare
  v_new_permissions text[];
begin
  with saved as (
    insert into public.permissions (key, scope, name, description, sort_order) values
      ('reviews.manage', 'platform', 'Health Pro reviews',
       'Show or hide members'' reviews of Health Pro on the Welcome page', 80)
    on conflict (key) do update
      set scope = excluded.scope, name = excluded.name, description = excluded.description,
          sort_order = excluded.sort_order
    returning key, (xmax = 0) as inserted
  )
  select coalesce(array_agg(key) filter (where inserted), '{}') into v_new_permissions from saved;

  insert into public.role_permissions (role_id, permission_key)
  select r.id, 'reviews.manage'
  from public.roles r
  where r.key = 'platform_admin' and 'reviews.manage' = any (v_new_permissions)
  on conflict do nothing;
end;
$$;

-- Whether the caller may review Health Pro: a member, with a package at a
-- place now or before (a request still waiting doesn't count).
create or replace function public.can_review_app()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.gym_subscriptions s
    where s.member_id = (select auth.uid()) and s.status in ('active', 'expired')
  );
$$;

revoke all on function public.can_review_app() from public;
grant execute on function public.can_review_app() to authenticated;

-- The caller's review of Health Pro, new or changed: it waits for the team
-- again either way. Named by their first name and the first letter of
-- their last ('Dechen W.'), never in full.
create or replace function public.save_app_review(stars int, words text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_words text := btrim(coalesce(words, ''));
  v_parts text[];
  v_name text;
  v_id uuid;
begin
  if v_user is null or not public.can_review_app() then
    raise exception 'Only members (with a package at a place on Health Pro) can review Health Pro'
      using errcode = '42501';
  end if;
  if stars is null or stars not between 1 and 5 then
    raise exception 'Choose 1 to 5 stars' using errcode = '22023';
  end if;
  if char_length(v_words) not between 10 and 500 then
    raise exception 'Write 10 to 500 characters' using errcode = '22023';
  end if;

  select regexp_split_to_array(btrim(p.full_name), '\s+') into v_parts from public.profiles p where p.id = v_user;
  v_name := case
    when v_parts is null or coalesce(v_parts[1], '') = '' then 'Member'
    when cardinality(v_parts) = 1 then left(v_parts[1], 40)
    else left(v_parts[1], 40) || ' ' || upper(left(v_parts[cardinality(v_parts)], 1)) || '.'
  end;

  insert into public.app_reviews (user_id, short_name, rating, comment)
  values (v_user, v_name, stars, v_words)
  on conflict (user_id) do update
    set short_name = excluded.short_name, rating = excluded.rating, comment = excluded.comment, status = 'waiting'
  returning id into v_id;
  return v_id;
end;
$$;

revoke all on function public.save_app_review(int, text) from public;
grant execute on function public.save_app_review(int, text) to authenticated;

-- The caller takes their review down.
create or replace function public.delete_my_app_review()
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.app_reviews where user_id = (select auth.uid());
$$;

revoke all on function public.delete_my_app_review() from public;
grant execute on function public.delete_my_app_review() to authenticated;

-- The team shows a review on the Welcome page, or hides it.
create or replace function public.set_app_review_status(review uuid, new_status text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.has_permission('reviews.manage') then
    raise exception 'Only the Health Pro team can show or hide reviews' using errcode = '42501';
  end if;
  if new_status is null or new_status not in ('shown', 'hidden') then
    raise exception 'A review is shown or hidden' using errcode = '22023';
  end if;
  update public.app_reviews r set status = new_status where r.id = review;
  if not found then
    raise exception 'That review is gone' using errcode = 'P0002';
  end if;
end;
$$;

revoke all on function public.set_app_review_status(uuid, text) from public;
grant execute on function public.set_app_review_status(uuid, text) to authenticated;

-- The reviews the team shows, newest first, for everyone (the Welcome
-- page): what the page quotes and nothing more, so not who wrote them.
create or replace function public.shown_app_reviews(max_count int default 10)
returns table (id uuid, short_name text, rating int, comment text, created_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select r.id, r.short_name, r.rating, r.comment, r.created_at
  from public.app_reviews r
  where r.status = 'shown'
  order by r.created_at desc
  limit least(greatest(coalesce(max_count, 10), 1), 20);
$$;

revoke all on function public.shown_app_reviews(int) from public;
grant execute on function public.shown_app_reviews(int) to anon, authenticated;
