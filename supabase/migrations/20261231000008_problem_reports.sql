-- Problem reports: a QR code on the wall of a branch opens a short form where
-- anyone, with no account, says what's wrong (an injury, broken equipment,
-- someone's behaviour...). It goes to the branch's owner, who is told, reads it
-- on the Problem reports page and marks where it stands.
--
-- Who sent it isn't kept, even when they're signed in: only a name and phone
-- they choose to type. A report may be about the staff, so only the owner sees
-- them, until they give 'gym.problems' to another role. Safe to re-run.

do $$
declare
  v_new boolean;
begin
  with saved as (
    insert into public.permissions (key, scope, module_key, name, description, sort_order)
    values ('gym.problems', 'venue', 'gym_membership', 'Problem reports',
            'See and answer the problems people report by scanning the QR code on the wall; some may be about staff', 190)
    on conflict (key) do update
      set name = excluded.name, description = excluded.description, sort_order = excluded.sort_order
    returning (xmax = 0) as inserted
  )
  select inserted into v_new from saved;
  if v_new then
    insert into public.role_permissions (role_id, permission_key)
    select r.id, 'gym.problems' from public.roles r where r.key = 'owner'
    on conflict do nothing;
  end if;
end;
$$;

create table if not exists public.gym_problem_reports (
  id             uuid primary key default gen_random_uuid(),
  venue_id       uuid not null references public.venues (id) on delete cascade,
  category       text not null check (category in ('safety', 'equipment', 'cleanliness', 'behaviour', 'lost', 'other')),
  details        text not null check (char_length(details) between 5 and 2000),
  -- Where in the place: 'Changing room'.
  spot           text check (char_length(spot) between 1 and 120),
  -- Only what they chose to leave.
  reporter_name  text check (char_length(reporter_name) between 1 and 100),
  reporter_phone text check (reporter_phone ~ '^\+[0-9]{8,15}$'),
  status         text not null default 'new' check (status in ('new', 'in_progress', 'resolved')),
  -- The owner's own note; the reporter never sees it.
  note           text check (char_length(note) between 1 and 1000),
  handled_by     uuid references public.profiles (id) on delete set null,
  handled_at     timestamptz,
  created_at     timestamptz not null default now()
);
create index if not exists gym_problem_reports_venue on public.gym_problem_reports (venue_id, created_at desc);

alter table public.gym_problem_reports enable row level security;
revoke all on public.gym_problem_reports from anon, authenticated;
grant select on public.gym_problem_reports to authenticated;
drop policy if exists "gym_problem_reports: who answers them" on public.gym_problem_reports;
create policy "gym_problem_reports: who answers them" on public.gym_problem_reports for select to authenticated
  using (public.has_venue_permission(venue_id, 'gym.problems'));

-- One report from the form, by anyone. [report]: category, details, spot,
-- name, phone. A branch takes 20 an hour and 60 a day, so nobody can flood it.
create or replace function public.gym_report_problem(venue_id uuid, report jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(gym_report_problem.report, '{}');
  v_venue public.venues;
  v_category text := coalesce(d ->> 'category', '');
  v_details text := btrim(coalesce(d ->> 'details', ''));
  v_spot text := nullif(btrim(coalesce(d ->> 'spot', '')), '');
  v_name text := nullif(btrim(coalesce(d ->> 'name', '')), '');
  v_phone text := nullif(regexp_replace(coalesce(d ->> 'phone', ''), '[\s()-]', '', 'g'), '');
  v_hour int;
  v_day int;
  v_id uuid;
begin
  v_venue := public.gym_require_gym(gym_report_problem.venue_id);
  if not v_venue.is_verified then
    raise exception '% isn''t taking reports on Health Pro yet.', v_venue.name;
  end if;
  if v_category not in ('safety', 'equipment', 'cleanliness', 'behaviour', 'lost', 'other') then
    raise exception 'Choose what the problem is about.';
  end if;
  if char_length(v_details) < 5 then
    raise exception 'Say what happened, in a few words.';
  end if;
  if char_length(v_details) > 2000 then
    raise exception 'Keep what happened under 2000 characters.';
  end if;
  if char_length(v_spot) > 120 then
    raise exception 'Keep where it is under 120 characters.';
  end if;
  if char_length(v_name) > 100 then
    raise exception 'Keep your name under 100 characters.';
  end if;
  if v_phone ~ '^[0-9]{8}$' then
    v_phone := '+975' || v_phone;
  elsif v_phone ~ '^975[0-9]{8}$' then
    v_phone := '+' || v_phone;
  end if;
  if v_phone is not null and v_phone !~ '^\+[0-9]{8,15}$' then
    raise exception 'Enter a valid phone number, e.g. 17123456, or leave it empty.';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('gym_report_problem:' || v_venue.id::text, 0));
  select count(*) filter (where r.created_at > now() - interval '1 hour'), count(*)
    into v_hour, v_day
  from public.gym_problem_reports r
  where r.venue_id = v_venue.id and r.created_at > now() - interval '1 day';
  if v_hour >= 20 or v_day >= 60 then
    raise exception '% has had many reports just now. Try again later, or tell the front desk.', v_venue.name;
  end if;

  insert into public.gym_problem_reports (venue_id, category, details, spot, reporter_name, reporter_phone)
  values (v_venue.id, v_category, v_details, v_spot, v_name, v_phone)
  returning id into v_id;

  -- Whoever may answer it is told, the sender too if they're one of them
  -- (leaving them out would hint at who sent it). What was written stays on the page.
  insert into public.notifications (user_id, module_key, title, body, link)
  select s.user_id, 'gym_membership', 'New problem report',
         'Someone reported a problem at ' || v_venue.name || ': ' ||
           case v_category
             when 'safety' then 'safety or injury'
             when 'equipment' then 'broken equipment'
             when 'cleanliness' then 'cleanliness'
             when 'behaviour' then 'someone''s behaviour'
             when 'lost' then 'lost or stolen'
             else 'something else' end || '.',
         '/gyms/' || v_venue.id || '/manage/problems?open=' || v_id
  from public.venue_staff s
  where s.venue_id = v_venue.id and public.user_has_venue_permission(s.user_id, v_venue.id, 'gym.problems');
end;
$$;

-- Where a report stands, and the owner's own note on it.
create or replace function public.gym_answer_problem(report_id uuid, new_status text, new_note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_venue uuid;
  v_note text := nullif(btrim(coalesce(new_note, '')), '');
begin
  select r.venue_id into v_venue from public.gym_problem_reports r where r.id = report_id;
  if v_venue is null or not public.has_venue_permission(v_venue, 'gym.problems') then
    raise exception 'This report isn''t there any more, or your role can''t answer it.';
  end if;
  if new_status is null or new_status not in ('new', 'in_progress', 'resolved') then
    raise exception 'Choose where it stands.';
  end if;
  if char_length(v_note) > 1000 then
    raise exception 'Keep the note under 1000 characters.';
  end if;
  update public.gym_problem_reports r
     set status = new_status, note = v_note, handled_by = (select auth.uid()), handled_at = now()
   where r.id = report_id;
end;
$$;

-- For a prank or a duplicate.
create or replace function public.gym_delete_problem(report_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_venue uuid;
begin
  select r.venue_id into v_venue from public.gym_problem_reports r where r.id = report_id;
  if v_venue is null or not public.has_venue_permission(v_venue, 'gym.problems') then
    raise exception 'This report isn''t there any more, or your role can''t delete it.';
  end if;
  delete from public.gym_problem_reports r where r.id = report_id;
end;
$$;

revoke all on function public.gym_report_problem(uuid, jsonb) from public;
grant execute on function public.gym_report_problem(uuid, jsonb) to anon, authenticated;
revoke all on function public.gym_answer_problem(uuid, text, text) from public, anon;
grant execute on function public.gym_answer_problem(uuid, text, text) to authenticated;
revoke all on function public.gym_delete_problem(uuid) from public, anon;
grant execute on function public.gym_delete_problem(uuid) to authenticated;
