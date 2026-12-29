-- =====================================================================
-- How an organisation keeps its payments book. With Sales & counter on,
-- Payments & income shows memberships and counter sales together in one
-- book, or one of them on its own. The owner's choice is kept for the
-- whole organisation (every branch), and the page opens on it for
-- everyone; others may look at another book, without changing it.
--   * gym_income_settings: one row per organisation, book 'together'
--     (until the owner says otherwise), 'memberships' or 'counter'.
--   * gym_income_book(venue_id): the book, for whoever sees income at
--     that branch (venue.income).
--   * gym_set_income_book(venue_id, book): the owner only.
-- Safe to re-run.
-- =====================================================================

create table if not exists public.gym_income_settings (
  organisation_id uuid primary key references public.organisations (id) on delete cascade,
  book            text not null default 'together' check (book in ('together', 'memberships', 'counter')),
  updated_by      uuid constraint gym_income_settings_updated_by_fkey references public.profiles (id) on delete set null,
  updated_at      timestamptz not null default now()
);

drop trigger if exists gym_income_settings_updated_at on public.gym_income_settings;
create trigger gym_income_settings_updated_at before update on public.gym_income_settings
  for each row execute function public.set_updated_at();

-- Read through gym_income_book(), changed through gym_set_income_book(): no one reads the table.
alter table public.gym_income_settings enable row level security;
revoke all on public.gym_income_settings from anon, authenticated;

-- How [venue_id]'s organisation keeps its payments book, for whoever sees
-- income there: 'together' until the owner chooses.
create or replace function public.gym_income_book(venue_id uuid)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_book text;
begin
  if not public.has_venue_permission(gym_income_book.venue_id, 'venue.income') then
    raise exception 'Your role here doesn''t include payments and income.';
  end if;
  select s.book into v_book
  from public.gym_income_settings s
  join public.venues v on v.organisation_id = s.organisation_id
  where v.id = gym_income_book.venue_id;
  return coalesce(v_book, 'together');
end;
$$;

-- The owner keeps [venue_id]'s organisation's payments [book] (every
-- branch): 'together', 'memberships' or 'counter'.
create or replace function public.gym_set_income_book(venue_id uuid, book text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_org uuid;
begin
  if not public.is_venue_owner(gym_set_income_book.venue_id) then
    raise exception 'Only the owner chooses how the organisation keeps its payments book.';
  end if;
  if gym_set_income_book.book is null or gym_set_income_book.book not in ('together', 'memberships', 'counter') then
    raise exception 'Choose Together, Memberships or Counter sales.';
  end if;
  select v.organisation_id into v_org from public.venues v where v.id = gym_set_income_book.venue_id;
  if v_org is null then
    raise exception 'This branch isn''t there any more.';
  end if;
  insert into public.gym_income_settings as s (organisation_id, book, updated_by)
  values (v_org, gym_set_income_book.book, (select auth.uid()))
  on conflict (organisation_id) do update set book = excluded.book, updated_by = excluded.updated_by;
end;
$$;

revoke execute on function public.gym_income_book(uuid), public.gym_set_income_book(uuid, text) from public, anon;
grant execute on function public.gym_income_book(uuid), public.gym_set_income_book(uuid, text) to authenticated;
