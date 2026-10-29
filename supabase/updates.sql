create or replace function public.set_worker_verification(worker_id uuid, new_status text, note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'Only admins can approve or reject workers' using errcode = '42501';
  end if;
  if new_status not in ('pending', 'approved', 'rejected') then
    raise exception 'Unknown status: %', new_status using errcode = '22023';
  end if;

  update public.worker_profiles
  set verification_status = new_status,
      admin_notes = case when new_status = 'rejected' then note end
  where id = worker_id;

  if not found then
    raise exception 'No worker with this ID' using errcode = 'P0002';
  end if;
end;
$$;

revoke execute on function public.set_worker_verification(uuid, text, text) from public, anon;
grant execute on function public.set_worker_verification(uuid, text, text) to authenticated;


-- ---------------------------------------------------------------------
-- 2. Deactivating (blacklisting) users
-- ---------------------------------------------------------------------
-- A deactivated user:
--   * sees 'Your account is deactivated' (with the admin's reason) when they
--     open the app, and nothing else;
--   * if a worker, is hidden from customers (worker_directory, section 4);
--   * can't write anything through the API: the rules below refuse it;
--   * has their reviews hidden, and left out of workers' ratings.
-- Admins can't be deactivated, so there is always a way back in.
alter table public.profiles
  add column if not exists is_active boolean not null default true,
  add column if not exists deactivated_reason text check (char_length(deactivated_reason) <= 500);

-- False once an admin has deactivated the user (or if there's no such user).
-- 'security definer' so the rules below can check other users' rows.
create or replace function public.is_active_profile(user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select is_active from public.profiles where id = user_id), false);
$$;

revoke execute on function public.is_active_profile(uuid) from public, anon;
grant execute on function public.is_active_profile(uuid) to authenticated;

-- Admins: deactivate or reactivate a user. [reason] is shown to them.
create or replace function public.set_user_active(user_id uuid, active boolean, reason text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'Only admins can deactivate users' using errcode = '42501';
  end if;
  if exists (select 1 from public.profiles where id = user_id and role = 'admin') then
    raise exception 'Admins cannot be deactivated' using errcode = '42501';
  end if;

  update public.profiles
  set is_active = active,
      deactivated_reason = case when active then null else reason end
  where id = user_id;

  if not found then
    raise exception 'No user with this ID' using errcode = 'P0002';
  end if;
end;
$$;

revoke execute on function public.set_user_active(uuid, boolean, text) from public, anon;
grant execute on function public.set_user_active(uuid, boolean, text) to authenticated;

-- Deactivated users can't write. Same rules as schema.sql section 5, plus
-- the is_active_profile() check.
alter policy "profiles: update own" on public.profiles
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()) and (select public.is_active_profile((select auth.uid()))));

alter policy "worker_profiles: workers create their own" on public.worker_profiles
  with check (
    id = (select auth.uid())
    and (select public.is_worker())
    and (select public.is_active_profile((select auth.uid())))
  );

alter policy "worker_profiles: update own" on public.worker_profiles
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()) and (select public.is_active_profile((select auth.uid()))));

alter policy "worker_services: workers add their own" on public.worker_services
  with check (worker_id = (select auth.uid()) and (select public.is_active_profile((select auth.uid()))));

alter policy "worker_services: workers edit their own" on public.worker_services
  using (worker_id = (select auth.uid()))
  with check (worker_id = (select auth.uid()) and (select public.is_active_profile((select auth.uid()))));

alter policy "worker_services: workers remove their own" on public.worker_services
  using (worker_id = (select auth.uid()) and (select public.is_active_profile((select auth.uid()))));

alter policy "worker_verifications: workers add their own" on public.worker_verifications
  with check (worker_id = (select auth.uid()) and (select public.is_active_profile((select auth.uid()))));

alter policy "worker_verifications: workers update their own" on public.worker_verifications
  using (worker_id = (select auth.uid()))
  with check (worker_id = (select auth.uid()) and (select public.is_active_profile((select auth.uid()))));

alter policy "reviews: write your own" on public.reviews
  with check (customer_id = (select auth.uid()) and (select public.is_active_profile((select auth.uid()))));

alter policy "reviews: edit your own" on public.reviews
  using (customer_id = (select auth.uid()))
  with check (customer_id = (select auth.uid()) and (select public.is_active_profile((select auth.uid()))));

alter policy "reports: report as yourself" on public.reports
  with check (reporter_id = (select auth.uid()) and (select public.is_active_profile((select auth.uid()))));

-- Reviews by deactivated customers are hidden.
alter policy "reviews: everyone reads" on public.reviews
  using (public.is_active_profile(customer_id));


-- ---------------------------------------------------------------------
-- 3. Switching roles, and checking emails
-- ---------------------------------------------------------------------
-- B1 'I only want to find workers', for someone who signed up as a worker
-- by mistake: worker -> customer. It only changes that one role, so admins
-- can never switch. The worker profile is kept (hidden by section 4) in
-- case an admin makes them a worker again.
create or replace function public.become_customer()
returns void
language sql
security definer
set search_path = ''
as $$
  update public.profiles
  set role = 'customer'
  where id = (select auth.uid()) and role = 'worker';
$$;

revoke execute on function public.become_customer() from public, anon;
grant execute on function public.become_customer() to authenticated;

-- schema.sql's become_worker() ('Become a worker' in Settings) isn't for
-- users any more: Settings has no role switching, so nobody gets confused.
-- Roles come from signing up, and admins change them (set_user_roles, 13d).
revoke execute on function public.become_worker() from public, anon, authenticated;

-- A3: is there a confirmed account with this email? Callable before logging
-- in, so sign-up can say 'already registered' (instead of quietly logging the
-- person in) and log-in can say 'no account'. This does tell anyone whether
-- an email is registered; that is what those messages need. Sign-ups whose
-- code was never entered don't count, so those people can sign up again.
create or replace function public.is_email_registered(check_email text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from auth.users
    where lower(email) = lower(trim(check_email)) and email_confirmed_at is not null
  );
$$;

revoke execute on function public.is_email_registered(text) from public;
grant execute on function public.is_email_registered(text) to anon, authenticated;


-- ---------------------------------------------------------------------
-- 4. What customers see: approved, active, current workers, rated by
--    active customers. (Same columns as in schema.sql; replacing the view
--    keeps its grants.) It runs with the owner's rights, on purpose
--    (schema.sql): never with the caller's (security_invoker).
-- ---------------------------------------------------------------------
create or replace view public.worker_directory with (security_invoker = false) as
select
  w.id,
  p.full_name,
  p.avatar_url,
  p.dzongkhag,
  p.town,
  w.bio,
  w.years_experience,
  w.whatsapp_number,
  w.is_available,
  coalesce(avg(r.rating), 0)::float8 as avg_rating,
  count(r.id)::int                   as review_count
from public.worker_profiles w
join public.profiles p on p.id = w.id
left join public.reviews r
  on r.worker_id = w.id
  and exists (select 1 from public.profiles c where c.id = r.customer_id and c.is_active)
where w.verification_status = 'approved' and p.is_active and p.role = 'worker'
group by w.id, p.id;


-- ---------------------------------------------------------------------
-- 5. Notifications
-- ---------------------------------------------------------------------
-- Each user's own list of what has happened that concerns them, under the
-- bell on their home screen. Only this section's functions add to it, never
-- the app, so a notification always means it really happened:
--   admins:    someone registered; a worker sent their documents or asks to
--              be checked again; a customer reported a worker
--   workers:   approved or rejected; a customer reviewed them, or tapped
--              Call or WhatsApp on their page
--   customers: the team has dealt with their report
--   everyone:  welcome; account deactivated or reactivated
-- The app words each one from [type] and [data] (app_strings.dart), so it
-- can be translated. Workers aren't told which customer reviewed or
-- contacted them, as the app doesn't show reviewers' names.
create table if not exists public.notifications (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles (id) on delete cascade,
  type        text not null,
  data        jsonb not null default '{}',
  actor_id    uuid references public.profiles (id) on delete set null, -- who caused it, when a user did
  read_at     timestamptz,
  created_at  timestamptz not null default now()
);
create index if not exists notifications_user_idx on public.notifications (user_id, created_at desc);

alter table public.notifications enable row level security;
revoke all on public.notifications from anon, authenticated;

-- Users read their own and mark them read; nothing else.
grant select on public.notifications to authenticated;
grant update (read_at) on public.notifications to authenticated;

drop policy if exists "notifications: read own" on public.notifications;
create policy "notifications: read own"
  on public.notifications for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists "notifications: mark own read" on public.notifications;
create policy "notifications: mark own read"
  on public.notifications for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- New ones reach the bell straight away (Supabase Realtime).
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'notifications'
     ) then
    alter publication supabase_realtime add table public.notifications;
  end if;
end;
$$;

-- Adding notifications. The app can't call these; the triggers below do.
-- No [recipient] (a venue without a manager, section 13): nobody is told.
create or replace function public.add_notification(recipient uuid, kind text, details jsonb default '{}', actor uuid default null)
returns void
language sql
security definer
set search_path = ''
as $$
  insert into public.notifications (user_id, type, data, actor_id)
  select recipient, kind, coalesce(details, '{}'), actor
  where recipient is not null;
$$;

-- Every admin except [actor], so an admin isn't told about what they did.
create or replace function public.add_admin_notification(kind text, details jsonb default '{}', actor uuid default null)
returns void
language sql
security definer
set search_path = ''
as $$
  insert into public.notifications (user_id, type, data, actor_id)
  select id, kind, coalesce(details, '{}'), actor
  from public.profiles
  where role = 'admin' and id is distinct from actor;
$$;

revoke execute on function public.add_notification(uuid, text, jsonb, uuid),
  public.add_admin_notification(text, jsonb, uuid)
  from public, anon, authenticated;

-- 5a. Someone registered: they entered the code from their email (A4). Their
-- profiles row is made earlier, when the code is sent, so people who never
-- enter it aren't announced. The insert trigger is for projects that don't
-- ask for the code; its name sorts after on_auth_user_created (schema.sql),
-- so the profiles row is there first.
create or replace function public.handle_user_registered()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  p public.profiles;
begin
  select * into p from public.profiles where id = new.id;
  if not found then
    return new;
  end if;
  perform public.add_notification(p.id, 'welcome', jsonb_build_object('role', p.role));
  perform public.add_admin_notification('new_user',
    jsonb_build_object('user_id', p.id, 'name', p.full_name, 'email', p.email, 'role', p.role), p.id);
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_confirmed on auth.users;
create trigger on_auth_user_created_confirmed
  after insert on auth.users
  for each row when (new.email_confirmed_at is not null)
  execute function public.handle_user_registered();

drop trigger if exists on_auth_user_confirmed on auth.users;
create trigger on_auth_user_confirmed
  after update of email_confirmed_at on auth.users
  for each row when (old.email_confirmed_at is null and new.email_confirmed_at is not null)
  execute function public.handle_user_registered();

-- 5b. A worker sent their documents for checking for the first time (B3).
create or replace function public.handle_worker_documents_sent()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.add_admin_notification('worker_submitted',
    jsonb_build_object(
      'worker_id', new.worker_id,
      'name', (select full_name from public.profiles where id = new.worker_id)),
    new.worker_id);
  return new;
end;
$$;

drop trigger if exists worker_verifications_notify on public.worker_verifications;
create trigger worker_verifications_notify
  after insert on public.worker_verifications
  for each row execute function public.handle_worker_documents_sent();

-- 5c. An admin approved or rejected a worker (section 1): the worker. A
-- rejected worker asked to be checked again (B4): the admins.
create or replace function public.handle_verification_changed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.verification_status = 'approved' then
    perform public.add_notification(new.id, 'worker_approved', '{}', (select auth.uid()));
  elsif new.verification_status = 'rejected' then
    perform public.add_notification(new.id, 'worker_rejected',
      jsonb_build_object('note', new.admin_notes), (select auth.uid()));
  elsif old.verification_status = 'rejected' and new.id = (select auth.uid()) then
    perform public.add_admin_notification('worker_resubmitted',
      jsonb_build_object('worker_id', new.id, 'name', (select full_name from public.profiles where id = new.id)),
      new.id);
  end if;
  return new;
end;
$$;

drop trigger if exists worker_profiles_verification_notify on public.worker_profiles;
create trigger worker_profiles_verification_notify
  after update of verification_status on public.worker_profiles
  for each row when (old.verification_status is distinct from new.verification_status)
  execute function public.handle_verification_changed();

-- 5d. A customer reviewed a worker, or changed their review (C4): the worker.
-- Saving the same review again changes nothing, so tells no one.
create or replace function public.handle_review_saved()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.add_notification(new.worker_id,
    case when tg_op = 'INSERT' then 'review_new' else 'review_updated' end,
    jsonb_build_object('worker_id', new.worker_id, 'rating', new.rating),
    new.customer_id);
  return new;
end;
$$;

drop trigger if exists reviews_notify_new on public.reviews;
create trigger reviews_notify_new
  after insert on public.reviews
  for each row execute function public.handle_review_saved();

drop trigger if exists reviews_notify_changed on public.reviews;
create trigger reviews_notify_changed
  after update of rating, comment on public.reviews
  for each row when (old.rating is distinct from new.rating or old.comment is distinct from new.comment)
  execute function public.handle_review_saved();

-- 5e. A customer reported a worker (C5): the admins. The worker isn't told.
-- An admin changed the report's status (in the Supabase dashboard): the
-- customer who sent it.
create or replace function public.handle_report_sent()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.add_admin_notification('report_new',
    jsonb_build_object(
      'report_id', new.id,
      'worker_id', new.worker_id,
      'worker_name', (select full_name from public.profiles where id = new.worker_id),
      'reason', new.reason),
    new.reporter_id);
  return new;
end;
$$;

drop trigger if exists reports_notify_new on public.reports;
create trigger reports_notify_new
  after insert on public.reports
  for each row execute function public.handle_report_sent();

create or replace function public.handle_report_status_changed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.add_notification(new.reporter_id, 'report_updated',
    jsonb_build_object(
      'report_id', new.id,
      'worker_name', (select full_name from public.profiles where id = new.worker_id),
      'status', new.status),
    (select auth.uid()));
  return new;
end;
$$;

drop trigger if exists reports_notify_status on public.reports;
create trigger reports_notify_status
  after update of status on public.reports
  for each row when (old.status is distinct from new.status)
  execute function public.handle_report_status_changed();

-- 5f. An admin deactivated or reactivated a user (section 2): that user.
create or replace function public.handle_account_status_changed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.add_notification(new.id,
    case when new.is_active then 'account_reactivated' else 'account_deactivated' end,
    jsonb_build_object('reason', new.deactivated_reason),
    (select auth.uid()));
  return new;
end;
$$;

drop trigger if exists profiles_active_notify on public.profiles;
create trigger profiles_active_notify
  after update of is_active on public.profiles
  for each row when (old.is_active is distinct from new.is_active)
  execute function public.handle_account_status_changed();

-- 5g. C3: a customer tapped Call or WhatsApp on a worker's page. It's
-- recorded in worker_contacts (a customer can only review workers they've
-- been in touch with, section 7), and the worker is told someone is getting
-- in touch: at most once a day for each customer and worker; only for
-- workers customers can see; never for yourself. [method] is 'call' or
-- 'whatsapp'. Sending a job request counts as getting in touch too (section 11).
-- Each tap is also kept for the records, with [dzongkhag] and [town], where
-- the customer is, roughly (contact_events, section 24).
create table if not exists public.worker_contacts (
  worker_id    uuid not null references public.worker_profiles (id) on delete cascade,
  customer_id  uuid not null references public.profiles (id) on delete cascade,
  first_at     timestamptz not null default now(),
  last_at      timestamptz not null default now(),
  constraint worker_contacts_pkey primary key (worker_id, customer_id)
);

alter table public.worker_contacts enable row level security;
revoke all on public.worker_contacts from anon, authenticated;
grant select on public.worker_contacts to authenticated;

drop policy if exists "worker_contacts: customers read their own" on public.worker_contacts;
create policy "worker_contacts: customers read their own"
  on public.worker_contacts for select to authenticated
  using (customer_id = (select auth.uid()));

-- Contacts from before this table: Call/WhatsApp taps already notified, and
-- reviews already written (so their authors can still edit them).
insert into public.worker_contacts (worker_id, customer_id, first_at, last_at)
select n.user_id, n.actor_id, min(n.created_at), max(n.created_at)
from public.notifications n
where n.type = 'contact' and n.actor_id is not null
  and exists (select 1 from public.worker_profiles w where w.id = n.user_id)
group by n.user_id, n.actor_id
on conflict on constraint worker_contacts_pkey do nothing;

insert into public.worker_contacts (worker_id, customer_id, first_at, last_at)
select worker_id, customer_id, created_at, created_at from public.reviews
on conflict on constraint worker_contacts_pkey do nothing;

-- The one without the area, from before section 24: calling it by name would
-- otherwise be ambiguous.
drop function if exists public.record_contact(uuid, text);

create or replace function public.record_contact(
  worker_id uuid, method text, dzongkhag text default null, town text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  previous timestamptz;
begin
  if method not in ('call', 'whatsapp') then
    raise exception 'Unknown contact method: %', method using errcode = '22023';
  end if;
  if me is null or me = record_contact.worker_id or not public.is_active_profile(me) then
    return;
  end if;
  if not exists (select 1 from public.worker_directory d where d.id = record_contact.worker_id) then
    return;
  end if;

  select c.last_at into previous from public.worker_contacts c
  where c.worker_id = record_contact.worker_id and c.customer_id = me;

  insert into public.worker_contacts as c (worker_id, customer_id)
  values (record_contact.worker_id, me)
  on conflict on constraint worker_contacts_pkey do update set last_at = now();

  if previous is null or previous < now() - interval '1 day' then
    perform public.add_notification(record_contact.worker_id, 'contact',
      jsonb_build_object('method', method), me);
  end if;

  if not public.is_admin() then
    perform public.add_contact_event(null, record_contact.worker_id, me, null, method, dzongkhag, town);
  end if;
end;
$$;

revoke execute on function public.record_contact(uuid, text, text, text) from public, anon;
grant execute on function public.record_contact(uuid, text, text, text) to authenticated;


-- ---------------------------------------------------------------------
-- 6. Reports, for admins in the app
-- ---------------------------------------------------------------------
-- Settings -> Reports: each report with the names of the worker and of the
-- customer who sent it. The view runs with the caller's rights
-- (security_invoker), so the tables' rules still apply: admins see every
-- report; anyone else only their own, without other people's names.
create or replace view public.report_list with (security_invoker = true) as
select
  r.id,
  r.worker_id,
  w.full_name  as worker_name,
  w.avatar_url as worker_avatar_url,
  r.reporter_id,
  c.full_name  as reporter_name,
  c.email      as reporter_email,
  r.reason,
  r.details,
  r.status,
  r.created_at
from public.reports r
left join public.profiles w on w.id = r.worker_id
left join public.profiles c on c.id = r.reporter_id;

revoke all on public.report_list from anon, authenticated;
grant select on public.report_list to authenticated;

-- Admins: mark a report 'reviewed' or 'closed', or 'open' again. The
-- customer who sent it is told (section 5e).
create or replace function public.set_report_status(report_id uuid, new_status text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'Only admins can update reports' using errcode = '42501';
  end if;
  if new_status not in ('open', 'reviewed', 'closed') then
    raise exception 'Unknown status: %', new_status using errcode = '22023';
  end if;

  update public.reports set status = new_status where id = report_id;

  if not found then
    raise exception 'No report with this ID' using errcode = 'P0002';
  end if;
end;
$$;

revoke execute on function public.set_report_status(uuid, text) from public, anon;
grant execute on function public.set_report_status(uuid, text) to authenticated;


-- ---------------------------------------------------------------------
-- 7. Reviews only from customers who got in touch
-- ---------------------------------------------------------------------
-- C4: a customer can only review a worker they have called, messaged or sent
-- a job request (worker_contacts, section 5g), which makes fake reviews
-- harder. These replace section 2's review rules, adding that check.
create or replace function public.has_contacted(worker uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.worker_contacts
    where worker_id = worker and customer_id = (select auth.uid())
  );
$$;

revoke execute on function public.has_contacted(uuid) from public, anon;
grant execute on function public.has_contacted(uuid) to authenticated;

alter policy "reviews: write your own" on public.reviews
  with check (
    customer_id = (select auth.uid())
    and (select public.is_active_profile((select auth.uid())))
    and public.has_contacted(worker_id)
  );

alter policy "reviews: edit your own" on public.reviews
  using (customer_id = (select auth.uid()))
  with check (
    customer_id = (select auth.uid())
    and (select public.is_active_profile((select auth.uid())))
    and public.has_contacted(worker_id)
  );

-- Customers change only their own words; the worker's reply (section 8) is
-- the worker's. worker_id and customer_id are here because saving a review
-- again (upsert) sets them to the same values.
revoke update on public.reviews from authenticated;
grant update (worker_id, customer_id, rating, comment) on public.reviews to authenticated;


-- ---------------------------------------------------------------------
-- 8. Workers reply to reviews
-- ---------------------------------------------------------------------
-- One public reply per review, shown under it. Only the worker who was
-- reviewed can write it; an empty reply removes it. The customer is told.
alter table public.reviews
  add column if not exists reply text check (char_length(reply) <= 500),
  add column if not exists replied_at timestamptz;

create or replace function public.reply_to_review(review_id uuid, reply_text text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  cleaned text := nullif(trim(reply_text), '');
begin
  if char_length(cleaned) > 500 then
    raise exception 'Replies can be up to 500 characters' using errcode = '22001';
  end if;

  update public.reviews r
  set reply = cleaned,
      replied_at = case when cleaned is null then null else now() end
  where r.id = review_id
    and r.worker_id = (select auth.uid())
    and public.is_active_profile((select auth.uid()));

  if not found then
    raise exception 'Only the worker who was reviewed can reply' using errcode = '42501';
  end if;
end;
$$;

revoke execute on function public.reply_to_review(uuid, text) from public, anon;
grant execute on function public.reply_to_review(uuid, text) to authenticated;

create or replace function public.handle_review_reply()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.add_notification(new.customer_id, 'review_reply',
    jsonb_build_object(
      'worker_id', new.worker_id,
      'worker_name', (select full_name from public.profiles where id = new.worker_id)),
    new.worker_id);
  return new;
end;
$$;

drop trigger if exists reviews_notify_reply on public.reviews;
create trigger reviews_notify_reply
  after update of reply on public.reviews
  for each row when (new.reply is not null and new.reply is distinct from old.reply)
  execute function public.handle_review_reply();


-- ---------------------------------------------------------------------
-- 9. Photos of past work
-- ---------------------------------------------------------------------
-- Up to 12 per worker, on their page. Public like avatars (anyone with the
-- link can see them), in work-photos/<worker-id>/.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('work-photos', 'work-photos', true, 2097152, array['image/jpeg', 'image/png', 'image/webp']),
  ('job-photos', 'job-photos', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

create table if not exists public.work_photos (
  id          uuid primary key default gen_random_uuid(),
  worker_id   uuid not null default auth.uid() references public.worker_profiles (id) on delete cascade,
  path        text not null,
  created_at  timestamptz not null default now(),
  check (split_part(path, '/', 1) = worker_id::text)
);
create index if not exists work_photos_worker_idx on public.work_photos (worker_id, created_at desc);

alter table public.work_photos enable row level security;
revoke all on public.work_photos from anon, authenticated;
grant select, delete on public.work_photos to authenticated;
grant insert (worker_id, path) on public.work_photos to authenticated;

drop policy if exists "work_photos: everyone reads" on public.work_photos;
create policy "work_photos: everyone reads"
  on public.work_photos for select to authenticated
  using (true);

drop policy if exists "work_photos: workers add their own" on public.work_photos;
create policy "work_photos: workers add their own"
  on public.work_photos for insert to authenticated
  with check (
    worker_id = (select auth.uid())
    and (select public.is_worker())
    and (select public.is_active_profile((select auth.uid())))
    and (select count(*) from public.work_photos p where p.worker_id = (select auth.uid())) < 12
  );

drop policy if exists "work_photos: workers remove their own" on public.work_photos;
create policy "work_photos: workers remove their own"
  on public.work_photos for delete to authenticated
  using (worker_id = (select auth.uid()));


-- ---------------------------------------------------------------------
-- 10. Saved workers
-- ---------------------------------------------------------------------
-- The heart on a worker's page: customers keep workers to call again.
-- Private to each customer.
create table if not exists public.saved_workers (
  customer_id  uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  worker_id    uuid not null references public.worker_profiles (id) on delete cascade,
  created_at   timestamptz not null default now(),
  primary key (customer_id, worker_id)
);

alter table public.saved_workers enable row level security;
revoke all on public.saved_workers from anon, authenticated;
grant select, delete on public.saved_workers to authenticated;
grant insert (customer_id, worker_id) on public.saved_workers to authenticated;

drop policy if exists "saved_workers: read own" on public.saved_workers;
create policy "saved_workers: read own"
  on public.saved_workers for select to authenticated
  using (customer_id = (select auth.uid()));

drop policy if exists "saved_workers: add own" on public.saved_workers;
create policy "saved_workers: add own"
  on public.saved_workers for insert to authenticated
  with check (customer_id = (select auth.uid()) and (select public.is_active_profile((select auth.uid()))));

drop policy if exists "saved_workers: remove own" on public.saved_workers;
create policy "saved_workers: remove own"
  on public.saved_workers for delete to authenticated
  using (customer_id = (select auth.uid()));


-- ---------------------------------------------------------------------
-- 11. Job requests
-- ---------------------------------------------------------------------
-- A customer describes a job to a worker who is taking work: what, where,
-- when, a phone number to reach them and an optional photo. The worker
-- accepts or declines (with an optional note); either can mark an accepted
-- job done; the customer can cancel until then. Each step notifies the
-- other person. One open (pending or accepted) request per customer and
-- worker. Names are copied in when it's sent, so each side sees the other's
-- name without reading their profile. Sending one counts as getting in touch
-- (section 7).
create table if not exists public.job_requests (
  id             uuid primary key default gen_random_uuid(),
  customer_id    uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  worker_id      uuid not null references public.worker_profiles (id) on delete cascade,
  category_id    uuid references public.service_categories (id) on delete set null,
  description    text not null check (char_length(trim(description)) between 1 and 1000),
  when_needed    text check (char_length(when_needed) <= 100),
  address        text not null check (char_length(trim(address)) between 1 and 200),
  contact_phone  text not null check (contact_phone ~ '^\+[0-9]{8,15}$'),
  photo_path     text,
  status         text not null default 'pending'
                 check (status in ('pending', 'accepted', 'declined', 'cancelled', 'completed')),
  worker_note    text check (char_length(worker_note) <= 500),
  customer_name  text not null default '',
  worker_name    text not null default '',
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  check (customer_id <> worker_id),
  check (split_part(photo_path, '/', 1) = customer_id::text)
);
create index if not exists job_requests_worker_idx on public.job_requests (worker_id, created_at desc);
create index if not exists job_requests_customer_idx on public.job_requests (customer_id, created_at desc);
create unique index if not exists job_requests_one_open_idx
  on public.job_requests (customer_id, worker_id) where status in ('pending', 'accepted');

drop trigger if exists job_requests_updated_at on public.job_requests;
create trigger job_requests_updated_at before update on public.job_requests
  for each row execute function public.set_updated_at();

-- Copies in both names, and makes sure a new request starts as pending.
create or replace function public.prepare_job_request()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.customer_name := coalesce((select full_name from public.profiles where id = new.customer_id), '');
  new.worker_name := coalesce((select full_name from public.profiles where id = new.worker_id), '');
  new.status := 'pending';
  new.worker_note := null;
  return new;
end;
$$;

drop trigger if exists job_requests_prepare on public.job_requests;
create trigger job_requests_prepare before insert on public.job_requests
  for each row execute function public.prepare_job_request();

alter table public.job_requests enable row level security;
revoke all on public.job_requests from anon, authenticated;
grant select on public.job_requests to authenticated;
grant insert (customer_id, worker_id, category_id, description, when_needed, address, contact_phone, photo_path)
  on public.job_requests to authenticated;

drop policy if exists "job_requests: the customer, the worker and admins read" on public.job_requests;
create policy "job_requests: the customer, the worker and admins read"
  on public.job_requests for select to authenticated
  using (
    customer_id = (select auth.uid())
    or worker_id = (select auth.uid())
    or (select public.is_admin())
  );

-- Only to workers customers can see who are taking work (B5 'Available').
drop policy if exists "job_requests: customers send their own" on public.job_requests;
create policy "job_requests: customers send their own"
  on public.job_requests for insert to authenticated
  with check (
    customer_id = (select auth.uid())
    and (select public.is_active_profile((select auth.uid())))
    and exists (select 1 from public.worker_directory d where d.id = worker_id and d.is_available)
  );

-- The only way to change a request's status:
--   the worker:   pending -> accepted or declined ([note] is shown to the customer)
--   the customer: pending or accepted -> cancelled
--   either:       accepted -> completed
create or replace function public.set_job_status(request_id uuid, new_status text, note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  j public.job_requests;
begin
  select * into j from public.job_requests where id = request_id for update;
  if not found or me is null or me not in (j.customer_id, j.worker_id) then
    raise exception 'No job request with this ID' using errcode = 'P0002';
  end if;
  if not public.is_active_profile(me) then
    raise exception 'This account is deactivated' using errcode = '42501';
  end if;
  if not (
    (me = j.worker_id and j.status = 'pending' and new_status in ('accepted', 'declined'))
    or (me = j.customer_id and j.status in ('pending', 'accepted') and new_status = 'cancelled')
    or (j.status = 'accepted' and new_status = 'completed')
  ) then
    raise exception 'A % job request cannot become %', j.status, new_status using errcode = '22023';
  end if;

  update public.job_requests
  set status = new_status,
      worker_note = case
        when new_status in ('accepted', 'declined') then left(nullif(trim(note), ''), 500)
        else worker_note
      end
  where id = request_id;
end;
$$;

revoke execute on function public.set_job_status(uuid, text, text) from public, anon;
grant execute on function public.set_job_status(uuid, text, text) to authenticated;

-- A new request: the worker is told, and the customer has now been in touch.
create or replace function public.handle_job_request_sent()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.worker_contacts (worker_id, customer_id)
  values (new.worker_id, new.customer_id)
  on conflict on constraint worker_contacts_pkey do update set last_at = now();

  perform public.add_notification(new.worker_id, 'job_new',
    jsonb_build_object(
      'job_id', new.id,
      'customer_name', new.customer_name,
      'category', (select name from public.service_categories where id = new.category_id)),
    new.customer_id);
  return new;
end;
$$;

drop trigger if exists job_requests_notify_new on public.job_requests;
create trigger job_requests_notify_new
  after insert on public.job_requests
  for each row execute function public.handle_job_request_sent();

-- Accepted or declined: the customer. Cancelled: the worker. Done: whoever
-- didn't mark it.
create or replace function public.handle_job_status_changed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  details jsonb := jsonb_build_object(
    'job_id', new.id,
    'worker_id', new.worker_id,
    'worker_name', new.worker_name,
    'customer_name', new.customer_name,
    'note', new.worker_note,
    'by', case when (select auth.uid()) = new.worker_id then 'worker' else 'customer' end);
begin
  if new.status in ('accepted', 'declined') then
    perform public.add_notification(new.customer_id, 'job_' || new.status, details, new.worker_id);
  elsif new.status = 'cancelled' then
    perform public.add_notification(new.worker_id, 'job_cancelled', details, new.customer_id);
  elsif new.status = 'completed' then
    if (select auth.uid()) = new.worker_id then
      perform public.add_notification(new.customer_id, 'job_completed', details, new.worker_id);
    else
      perform public.add_notification(new.worker_id, 'job_completed', details, new.customer_id);
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists job_requests_notify_status on public.job_requests;
create trigger job_requests_notify_status
  after update of status on public.job_requests
  for each row when (old.status is distinct from new.status)
  execute function public.handle_job_status_changed();

-- Storage for sections 9 and 11. Uploads only into your own <user-id>/
-- folder, as for the other buckets (schema.sql, section 6). work-photos is
-- public; a job photo can be read by the customer who sent it, the worker it
-- was sent to, and admins.
drop policy if exists "storage: photos upload into own folder" on storage.objects;
create policy "storage: photos upload into own folder"
  on storage.objects for insert to authenticated
  with check (
    bucket_id in ('work-photos', 'job-photos')
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "storage: photos delete own" on storage.objects;
create policy "storage: photos delete own"
  on storage.objects for delete to authenticated
  using (
    bucket_id in ('work-photos', 'job-photos')
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "storage: photos read own, job photos by the job's worker" on storage.objects;
create policy "storage: photos read own, job photos by the job's worker"
  on storage.objects for select to authenticated
  using (
    bucket_id in ('work-photos', 'job-photos')
    and (
      (storage.foldername(name))[1] = (select auth.uid())::text
      or (bucket_id = 'job-photos' and (select public.is_admin()))
      or (bucket_id = 'job-photos' and exists (
        select 1 from public.job_requests j
        where j.photo_path = objects.name and j.worker_id = (select auth.uid())
      ))
    )
  );


-- ---------------------------------------------------------------------
-- 12. Push notifications
-- ---------------------------------------------------------------------
-- Every notification (section 5) is also sent to the user's phones through
-- Firebase Cloud Messaging, so they see it with the app closed. Nothing is
-- sent until push is set up (README, 'Push notifications'): Firebase, the
-- send-push Edge Function, and two Vault secrets. Until then, and if sending
-- ever fails, notifications still reach the bell as before.
--
-- push_tokens: which phones get which user's notifications. A phone's token
-- moves to whoever logs in on it last; logging out removes it.
create table if not exists public.push_tokens (
  token       text primary key,
  user_id     uuid not null references public.profiles (id) on delete cascade,
  platform    text not null check (platform in ('android', 'ios')),
  updated_at  timestamptz not null default now()
);
create index if not exists push_tokens_user_idx on public.push_tokens (user_id);

-- Only through the two functions below; nobody reads other people's tokens.
alter table public.push_tokens enable row level security;
revoke all on public.push_tokens from anon, authenticated;

create or replace function public.register_push_token(push_token text, device_platform text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select auth.uid()) is null then
    raise exception 'Log in first' using errcode = '42501';
  end if;
  if device_platform not in ('android', 'ios') then
    raise exception 'Unknown platform: %', device_platform using errcode = '22023';
  end if;
  if char_length(push_token) not between 1 and 4096 then
    raise exception 'Not a push token' using errcode = '22023';
  end if;

  insert into public.push_tokens as t (token, user_id, platform)
  values (push_token, (select auth.uid()), device_platform)
  on conflict (token) do update
    set user_id = excluded.user_id, platform = excluded.platform, updated_at = now();
end;
$$;

create or replace function public.unregister_push_token(push_token text)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.push_tokens where token = push_token and user_id = (select auth.uid());
$$;

revoke execute on function public.register_push_token(text, text), public.unregister_push_token(text)
  from public, anon;
grant execute on function public.register_push_token(text, text), public.unregister_push_token(text)
  to authenticated;

-- pg_net lets the database call the Edge Function. Supabase has it; if a
-- database doesn't, push just stays off.
do $$
begin
  create extension if not exists pg_net with schema extensions;
exception when others then
  raise notice 'pg_net is not available, so push notifications are off: %', sqlerrm;
end;
$$;

-- A new notification for someone with a registered phone: ask the send-push
-- Edge Function to deliver it. The function's address and a shared secret
-- come from Supabase Vault (README); without them nothing is sent. The call
-- happens after the notification is saved, and any problem here is only
-- logged, so push can never stop a notification.
create or replace function public.send_push()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  project_url text;
  push_secret text;
begin
  if not exists (select 1 from public.push_tokens where user_id = new.user_id) then
    return new;
  end if;
  select decrypted_secret into project_url from vault.decrypted_secrets where name = 'kuzu_project_url';
  select decrypted_secret into push_secret from vault.decrypted_secrets where name = 'kuzu_push_secret';
  if project_url is null or push_secret is null then
    return new;
  end if;

  perform net.http_post(
    url := rtrim(project_url, '/') || '/functions/v1/send-push',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', push_secret),
    body := jsonb_build_object('notification_id', new.id)
  );
  return new;
exception when others then
  raise warning 'Push notification not sent: %', sqlerrm;
  return new;
end;
$$;

revoke execute on function public.send_push() from public, anon, authenticated;

drop trigger if exists notifications_send_push on public.notifications;
create trigger notifications_send_push
  after insert on public.notifications
  for each row execute function public.send_push();


-- ---------------------------------------------------------------------
-- 13. Sports grounds: futsal and football booking
-- ---------------------------------------------------------------------
-- An admin registers each venue (a futsal arena, a football ground)
-- together with the one person who runs it, its ground manager
-- (profiles.role 'ground_manager'): add_venue (13d) saves both at once. The
-- manager runs everything about their venue: its grounds (courts, pitches)
-- with their prices and opening hours, its details, and its bookings. Admins
-- can do all of that for every venue, and change or remove its manager. In the app a venue
-- is a 'ground' with one playing area (its grounds row); its timings are time slots,
-- several a day if the manager likes (ground_time_slots), and customers book a whole
-- slot up to a week ahead, at venues with an active manager; the manager also books
-- slots for people who call (book_by_phone). The manager
-- confirms or rejects each request (or the venue confirms them straight
-- away), blocks time for maintenance or tournaments, and marks bookings
-- done, no-show or paid. Two bookings of one ground can never overlap: the
-- database refuses the second, even when two people book the same hour at
-- the same moment. Times are Bhutan time (Asia/Thimphu, UTC+6 all year).
-- venue_type also allows 'restaurant' and 'bar', for party bookings later.
-- Each step notifies the other person.
--
-- A manager's account is made first by the create-venue-manager Edge
-- Function (README), which needs the service_role key; add_venue or
-- set_venue_manager (13d) then gives them the venue.

-- An early draft of this section ('Migration 02') made public.venues with
-- other columns. Stop with a clear message instead of failing further down.
do $$
begin
  if exists (select 1 from information_schema.columns
             where table_schema = 'public' and table_name = 'venues' and column_name = 'cover_image_url') then
    raise exception 'public.venues was made by an older script. Drop the venues, grounds, ground_opening_hours, '
      'ground_bookings, venue_verifications and venue_reviews tables (they hold no real data yet), then run this again.';
  end if;
end;
$$;

-- Ground managers are a fourth kind of user; only set_venue_manager makes one.
-- They were called venue managers ('venue_manager') at first: renamed here.
-- Players, a fifth, book sports grounds: kept apart from customers, who use
-- the home services. They sign up from a ground (the app sends role
-- 'player', handle_new_user below).
alter table public.profiles drop constraint if exists profiles_role_check;
update public.profiles set role = 'ground_manager' where role = 'venue_manager';
alter table public.profiles add constraint profiles_role_check
  check (role in ('customer', 'worker', 'admin', 'ground_manager', 'player'));

-- schema.sql's, now letting people sign up as players too. Never as an
-- admin or ground manager: those are only given by admins.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name, role, email, phone)
  values (
    new.id,
    coalesce(trim(new.raw_user_meta_data ->> 'full_name'), ''),
    case when new.raw_user_meta_data ->> 'role' in ('worker', 'player') then new.raw_user_meta_data ->> 'role'
         else 'customer' end,
    new.email,
    case when coalesce(new.phone, '') <> '' then '+' || new.phone end
  );
  return new;
end;
$$;

-- The caller's profiles row, made now if their account has none (one made
-- before schema.sql's trigger, or whose row went missing), just as
-- handle_new_user makes it. The app calls it when it finds no row after
-- logging in (A1). Does nothing when the row is there.
create or replace function public.ensure_my_profile()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name, role, email, phone)
  select u.id,
         coalesce(trim(u.raw_user_meta_data ->> 'full_name'), ''),
         case when u.raw_user_meta_data ->> 'role' in ('worker', 'player') then u.raw_user_meta_data ->> 'role'
              else 'customer' end,
         u.email,
         case when coalesce(u.phone, '') <> '' then '+' || u.phone end
  from auth.users u
  where u.id = (select auth.uid())
  on conflict (id) do nothing;
end;
$$;

revoke execute on function public.ensure_my_profile() from public, anon;
grant execute on function public.ensure_my_profile() to authenticated;

-- The first version of this section let anyone list a venue, as its owner,
-- for an admin to approve from its trade licence. Venues now have a manager
-- chosen by an admin instead, and no approval or licence: bring a database
-- that ran the first version up to date. (Its venue-docs bucket, for
-- licences, isn't used any more; delete it in Storage if you like.)
do $$
begin
  if exists (select 1 from information_schema.columns
             where table_schema = 'public' and table_name = 'venues' and column_name = 'owner_id') then
    drop view if exists public.venue_directory;
    drop view if exists public.ground_booking_list;
    drop trigger if exists venues_notify_new on public.venues;
    drop trigger if exists venues_verification_notify on public.venues;
    drop function if exists public.handle_venue_added();
    drop function if exists public.handle_venue_verification_changed();
    drop function if exists public.set_venue_verification(uuid, text, text);
    drop function if exists public.request_venue_review(uuid);
    drop policy if exists "venues: owners and admins read" on public.venues;
    drop policy if exists "venues: add your own" on public.venues;
    drop policy if exists "venues: edit your own" on public.venues;
    drop policy if exists "grounds: listed ones, owners and admins read" on public.grounds;
    drop policy if exists "grounds: owners add" on public.grounds;
    drop policy if exists "grounds: owners edit" on public.grounds;
    drop policy if exists "ground_opening_hours: owners add" on public.ground_opening_hours;
    drop policy if exists "ground_opening_hours: owners edit" on public.ground_opening_hours;
    drop policy if exists "ground_opening_hours: owners remove" on public.ground_opening_hours;
    drop policy if exists "ground_bookings: the customer, the owner and admins read" on public.ground_bookings;
    drop function if exists public.owns_venue(uuid);
    drop function if exists public.owns_ground(uuid);
    alter table public.venues drop constraint if exists venues_check;
    alter table public.venues drop constraint if exists venues_owner_id_fkey;
    alter table public.venues rename column owner_id to manager_id;
    alter table public.venues alter column manager_id drop not null;
    alter table public.venues alter column manager_id drop default;
    alter table public.venues add constraint venues_manager_id_fkey
      foreign key (manager_id) references public.profiles (id) on delete set null;
    alter table public.venues
      drop column if exists trade_license_path,
      drop column if exists verification_status,
      drop column if exists admin_notes;
    drop index if exists public.venues_owner_idx;
    -- Customers who listed a venue now manage it.
    update public.profiles p set role = 'ground_manager'
    where p.role = 'customer' and exists (select 1 from public.venues v where v.manager_id = p.id);
  end if;
end;
$$;

-- Lets the database compare a ground's ID and time together (no overlaps).
create extension if not exists btree_gist with schema extensions;

create table if not exists public.venues (
  id                   uuid primary key default gen_random_uuid(),
  -- The one account that runs the venue (set_venue_manager, 13d). Null: none
  -- yet, so customers can't book it. Deleting that account leaves the venue.
  manager_id           uuid references public.profiles (id) on delete set null,
  venue_type           text not null default 'sports_ground'
                       check (venue_type in ('sports_ground', 'restaurant', 'bar')),
  name                 text not null check (char_length(trim(name)) between 2 and 80),
  description          text check (char_length(description) <= 1000),
  dzongkhag            text not null check (char_length(dzongkhag) <= 40),
  town                 text check (char_length(town) <= 80),
  address              text check (char_length(address) <= 200),
  phone                text not null check (phone ~ '^\+[0-9]{8,15}$'),
  whatsapp_number      text check (whatsapp_number ~ '^\+[0-9]{8,15}$'),
  cover_url            text,                           -- public venue-photos bucket
  auto_confirm         boolean not null default false, -- true: bookings are confirmed at once
  free_cancel_hours    int not null default 24 check (free_cancel_hours between 0 and 168),
  cancellation_policy  text check (char_length(cancellation_policy) <= 500),
  payment_info         text check (char_length(payment_info) <= 300), -- e.g. the mBoB account for advances
  is_active            boolean not null default true,  -- false: bookings are paused
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now()
);
-- Where the venue is on the map, set by its manager or an admin (from their
-- phone's location, or a Google Maps link): the app shows customers how far
-- away it is and opens Google Maps for directions. Null until it's set.
-- Added after the table, so they're added here where it's older.
alter table public.venues
  add column if not exists latitude double precision check (latitude between -90 and 90),
  add column if not exists longitude double precision check (longitude between -180 and 180);
alter table public.venues drop constraint if exists venues_location_check;
alter table public.venues add constraint venues_location_check
  check ((latitude is null) = (longitude is null));
-- Its subscription (section 14): listed for players until
-- subscription_ends_at (a Bhutan midnight), the end of its latest period, of
-- subscription_kind ('trial', 'free' or 'paid'); and its monthly fee. Only
-- section 14's functions change them.
alter table public.venues
  add column if not exists subscription_ends_at timestamptz,
  add column if not exists subscription_kind text check (subscription_kind in ('trial', 'free', 'paid')),
  add column if not exists subscription_fee_nu int check (subscription_fee_nu between 1 and 1000000);
-- Registered before it has a manager (add_venue): who will run it, as far
-- as an admin knows, kept for when they add the manager with an email; and
-- whether an admin shows it to players meanwhile, with WhatsApp only and no
-- booking (is_shown_venue). set_venue_manager clears all three.
alter table public.venues
  add column if not exists pending_manager_name text check (char_length(pending_manager_name) <= 100),
  add column if not exists pending_manager_phone text check (pending_manager_phone ~ '^\+[0-9]{8,15}$'),
  add column if not exists listed_before_manager boolean not null default false;
-- Shown that way, players need to find it: its photo and place on the map,
-- besides the number and dzongkhag every venue has.
alter table public.venues drop constraint if exists venues_listed_before_manager_check;
alter table public.venues add constraint venues_listed_before_manager_check
  check (not listed_before_manager or (cover_url is not null and latitude is not null));

create index if not exists venues_manager_idx on public.venues (manager_id);
create index if not exists venues_dzongkhag_idx on public.venues (dzongkhag);

drop trigger if exists venues_updated_at on public.venues;
create trigger venues_updated_at before update on public.venues
  for each row execute function public.set_updated_at();

-- A pitch or court inside a venue: 'Court A', 'Main ground'. Prices are in
-- whole Ngultrum; from evening_from_hour the evening price is used, if set.
create table if not exists public.grounds (
  id                 uuid primary key default gen_random_uuid(),
  venue_id           uuid not null references public.venues (id) on delete cascade,
  name               text not null check (char_length(trim(name)) between 1 and 60),
  sport              text not null default 'futsal'
                     check (sport in ('futsal', 'football', 'basketball', 'badminton', 'other')),
  format             text check (char_length(format) <= 40),  -- e.g. 5-a-side
  surface            text check (char_length(surface) <= 40), -- e.g. Artificial turf
  is_indoor          boolean not null default false,
  has_floodlights    boolean not null default true,
  price_per_hour_nu  int not null check (price_per_hour_nu between 1 and 100000),
  evening_price_nu   int check (evening_price_nu between 1 and 100000),
  evening_from_hour  smallint not null default 17 check (evening_from_hour between 0 and 23),
  is_active          boolean not null default true,           -- false: not taking bookings
  created_at         timestamptz not null default now()
);
create index if not exists grounds_venue_idx on public.grounds (venue_id);
-- A ground registered before its manager is on Kuzu Help may have no price
-- yet: it takes no bookings until it has one (ground_slot_price,
-- set_ground_time_slots).
alter table public.grounds alter column price_per_hour_nu drop not null;

-- No longer used: ground_time_slots (below) replaced it, and its rows move
-- there. It was one row for each day a ground is open (0 = Sunday ... 6 =
-- Saturday); close_hour 24 is midnight.
create table if not exists public.ground_opening_hours (
  ground_id   uuid not null references public.grounds (id) on delete cascade,
  weekday     smallint not null check (weekday between 0 and 6),
  open_hour   smallint not null check (open_hour between 0 and 23),
  close_hour  smallint not null check (close_hour between 1 and 24),
  primary key (ground_id, weekday),
  check (close_hour > open_hour)
);

-- The times a ground can be booked, for each day of the week (0 = Sunday ...
-- 6 = Saturday): as many a day as the manager sets, e.g. Sunday 6-9 pm,
-- 8-10 pm and 10 pm-midnight. Customers book a whole slot; slots may overlap,
-- and ground_bookings_no_overlap stops two bookings of the same time. No slot
-- on a day: closed that day. end_hour 24 is midnight. Only
-- set_ground_time_slots (13d) changes them. (They replace
-- ground_opening_hours, one window a day, which is no longer used.)
create table if not exists public.ground_time_slots (
  id          uuid primary key default gen_random_uuid(),
  ground_id   uuid not null references public.grounds (id) on delete cascade,
  weekday     smallint not null check (weekday between 0 and 6),
  start_hour  smallint not null check (start_hour between 0 and 23),
  end_hour    smallint not null check (end_hour between 1 and 24),
  check (end_hour > start_hour),
  unique (ground_id, weekday, start_hour, end_hour)
);

-- Grounds set up before time slots: each day's opening hours become one slot
-- (moved, so running this again changes nothing).
with moved as (delete from public.ground_opening_hours returning *)
insert into public.ground_time_slots (ground_id, weekday, start_hour, end_hour)
select ground_id, weekday, open_hour, close_hour from moved
on conflict (ground_id, weekday, start_hour, end_hour) do nothing;

-- Customers' bookings, bookings the manager took by phone (kind 'phone'),
-- and time the manager blocked (kind 'owner_block'). Only the functions
-- below add or change them. Pending and confirmed ones
-- hold their time: ground_bookings_no_overlap refuses any other that
-- overlaps it (Postgres error 23P01). contact_name is copied in, so the
-- manager sees who booked without reading their profile.
create table if not exists public.ground_bookings (
  id                 uuid primary key default gen_random_uuid(),
  ground_id          uuid not null references public.grounds (id) on delete cascade,
  booked_by          uuid not null references public.profiles (id) on delete cascade,
  kind               text not null default 'customer' check (kind in ('customer', 'owner_block', 'phone')),
  starts_at          timestamptz not null,
  ends_at            timestamptz not null,
  status             text not null default 'pending'
                     check (status in ('pending', 'confirmed', 'rejected', 'cancelled', 'completed', 'no_show')),
  price_nu           int not null default 0,
  team_name          text check (char_length(team_name) <= 60),
  players_count      int check (players_count between 1 and 30),
  contact_name       text not null default '',
  contact_phone      text check (contact_phone ~ '^\+[0-9]{8,15}$'),
  payment_method     text not null default 'pay_at_venue'
                     check (payment_method in ('pay_at_venue', 'mbob_transfer', 'mpay_transfer')),
  payment_reference  text check (char_length(payment_reference) <= 60), -- the mBoB / mPay journal number
  payment_status     text not null default 'unpaid'
                     check (payment_status in ('unpaid', 'deposit_claimed', 'paid')),
  customer_note      text check (char_length(customer_note) <= 500),
  owner_note         text check (char_length(owner_note) <= 500),     -- the venue's message, or why time is blocked
  cancelled_by       uuid references public.profiles (id) on delete set null, -- null: expired unanswered
  cancelled_at       timestamptz,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  check (ends_at > starts_at),
  constraint ground_bookings_no_overlap exclude using gist (
    ground_id with =,
    tstzrange(starts_at, ends_at, '[)') with &&
  ) where (status in ('pending', 'confirmed'))
);
create index if not exists ground_bookings_booked_by_idx on public.ground_bookings (booked_by, starts_at desc);
create index if not exists ground_bookings_ground_idx on public.ground_bookings (ground_id, starts_at);

drop trigger if exists ground_bookings_updated_at on public.ground_bookings;
create trigger ground_bookings_updated_at before update on public.ground_bookings
  for each row execute function public.set_updated_at();

-- Regular bookings: the same time every week, for someone who always plays
-- then (e.g. a team, every Tuesday 6-8 pm), with no end: it holds until the
-- manager changes or removes it. Everyone sees that time as a regular
-- booking and nobody else can book it; only the ground's manager (and
-- admins) see who it is. Two can't overlap on the same day. Only
-- add_regular_booking(s), update_regular_booking, make_booking_regular and
-- remove_regular_booking (13d) change them.
create table if not exists public.ground_regular_bookings (
  id          uuid primary key default gen_random_uuid(),
  ground_id   uuid not null references public.grounds (id) on delete cascade,
  weekday     smallint not null check (weekday between 0 and 6),
  start_hour  smallint not null check (start_hour between 0 and 23),
  end_hour    smallint not null check (end_hour between 1 and 24),
  name        text not null check (char_length(trim(name)) between 1 and 100),
  phone       text check (phone ~ '^\+[0-9]{8,15}$'),
  team_name   text check (char_length(team_name) <= 60),
  created_by  uuid references public.profiles (id) on delete set null,
  created_at  timestamptz not null default now(),
  check (end_hour > start_hour),
  constraint ground_regular_bookings_no_overlap exclude using gist (
    ground_id with =,
    weekday with =,
    int4range(start_hour, end_hour) with &&
  )
);
create index if not exists ground_regular_bookings_ground_idx on public.ground_regular_bookings (ground_id);

-- Bookings taken by phone came after the table: allow them where it's older.
alter table public.ground_bookings drop constraint if exists ground_bookings_kind_check;
alter table public.ground_bookings add constraint ground_bookings_kind_check
  check (kind in ('customer', 'owner_block', 'phone'));

-- One review per customer per venue, once they have played there.
create table if not exists public.venue_reviews (
  id           uuid primary key default gen_random_uuid(),
  venue_id     uuid not null references public.venues (id) on delete cascade,
  customer_id  uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  rating       smallint not null check (rating between 1 and 5),
  comment      text check (char_length(comment) <= 1000),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (venue_id, customer_id)
);
create index if not exists venue_reviews_venue_idx on public.venue_reviews (venue_id, created_at desc);

drop trigger if exists venue_reviews_updated_at on public.venue_reviews;
create trigger venue_reviews_updated_at before update on public.venue_reviews
  for each row execute function public.set_updated_at();

-- One account, more than one service: profiles.role is the main role (the
-- home the app opens), and roles every role the account has. Someone who
-- signs up for another service with the same email gets that role too
-- (add_my_role, 13d): a customer who books grounds as well is a customer and
-- a player. Only customer and player are added this way. The trigger keeps
-- roles in step: it always holds role, plus customer and player once added,
-- whatever role becomes later. Users can't change either column themselves.
alter table public.profiles add column if not exists roles text[] not null default '{}';

create or replace function public.keep_profile_roles()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.roles := array(
    select distinct r from unnest(array[new.role] || coalesce(new.roles, '{}')) r
    where r = new.role or r in ('customer', 'player')
    order by r);
  return new;
end;
$$;

drop trigger if exists profiles_keep_roles on public.profiles;
create trigger profiles_keep_roles before insert or update of role, roles on public.profiles
  for each row execute function public.keep_profile_roles();

-- Accounts from before roles: their role. Those who have booked a ground are
-- players too, so they go on booking.
update public.profiles set roles = roles where not (role = any(roles));
update public.profiles p set roles = p.roles || array['player']
where not ('player' = any(p.roles))
  and exists (select 1 from public.ground_bookings b where b.booked_by = p.id and b.kind = 'customer');

-- 13a. Helpers for the rules below.
-- The caller's account has [check_role] (profiles.roles), or is an admin's.
create or replace function public.has_role(check_role text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid()) and (check_role = any(roles) or role = 'admin')
  );
$$;

revoke execute on function public.has_role(text) from public, anon;
grant execute on function public.has_role(text) to authenticated;

create or replace function public.is_venue_manager()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid()) and role = 'ground_manager'
  );
$$;

-- The venue's manager, or an admin.
create or replace function public.can_manage_venue(venue uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.is_admin()
      or exists (select 1 from public.venues where id = venue and manager_id = (select auth.uid()));
$$;

create or replace function public.can_manage_ground(ground uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.is_admin()
      or exists (
        select 1 from public.grounds g join public.venues v on v.id = g.venue_id
        where g.id = ground and v.manager_id = (select auth.uid())
      );
$$;

-- Customers can see and book it: it has a manager who isn't deactivated,
-- bookings aren't paused, and its subscription hasn't ended (section 14).
create or replace function public.is_listed_venue(venue uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.venues v join public.profiles p on p.id = v.manager_id
    where v.id = venue and v.is_active and p.is_active and v.subscription_ends_at > now()
  );
$$;

-- Customers can see it: listed, or with no manager yet and shown by an
-- admin (listed_before_manager, not paused). Those they see with WhatsApp
-- only, and can't book (venue_directory).
create or replace function public.is_shown_venue(venue uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.is_listed_venue(venue)
      or exists (
        select 1 from public.venues v
        where v.id = venue and v.is_active and v.manager_id is null and v.listed_before_manager
      );
$$;

-- The ground's venue has a subscription that hasn't ended (section 14).
create or replace function public.ground_subscribed(ground uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.grounds g join public.venues v on v.id = g.venue_id
    where g.id = ground and v.subscription_ends_at > now()
  );
$$;

-- The caller has played at the venue (a booking that has ended), so may review it.
create or replace function public.has_played_at(venue uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.ground_bookings b join public.grounds g on g.id = b.ground_id
    where g.venue_id = venue
      and b.booked_by = (select auth.uid())
      and b.kind = 'customer'
      and b.status in ('confirmed', 'completed')
      and b.ends_at <= now()
  );
$$;

revoke execute on function public.is_venue_manager(), public.can_manage_venue(uuid),
  public.can_manage_ground(uuid), public.is_listed_venue(uuid), public.is_shown_venue(uuid),
  public.has_played_at(uuid), public.ground_subscribed(uuid)
  from public, anon;
grant execute on function public.is_venue_manager(), public.can_manage_venue(uuid),
  public.can_manage_ground(uuid), public.is_listed_venue(uuid), public.is_shown_venue(uuid),
  public.has_played_at(uuid), public.ground_subscribed(uuid)
  to authenticated;
-- Visitors who haven't logged in (the anon role) browse venues too (13c):
-- the rules they read by call these.
grant execute on function public.is_listed_venue(uuid), public.is_shown_venue(uuid), public.is_active_profile(uuid)
  to anon;

-- 13b. What customers see. Like worker_directory, these views run with the
-- owner's rights and choose their rows themselves. Supabase's Security
-- Advisor reports them as 'security definer views'; that is on purpose. Don't
-- turn security_invoker on for them: visitors and customers would then get
-- 'permission denied for table venues', or no venues at all. Running this
-- file again turns it back off.
-- venue_directory: listed venues (as is_listed_venue: with an active manager, not
-- paused, subscribed) with at least one ground taking bookings (with timings),
-- their lowest hourly price, sports, rating (from active customers) and place on
-- the map. Also those an admin shows before they have a manager (is_shown_venue),
-- with their grounds, timings or not: manager_id null, so the app offers
-- WhatsApp instead of booking. (A replaced view can only gain columns at the end.)
create or replace view public.venue_directory with (security_invoker = false) as
select
  v.id,
  v.manager_id,
  v.venue_type,
  v.name,
  v.description,
  v.dzongkhag,
  v.town,
  v.address,
  v.phone,
  v.whatsapp_number,
  v.cover_url,
  v.auto_confirm,
  v.free_cancel_hours,
  v.cancellation_policy,
  v.payment_info,
  g.from_price_nu,
  g.ground_count,
  g.sports,
  coalesce(r.avg_rating, 0)::float8 as avg_rating,
  coalesce(r.review_count, 0)::int  as review_count,
  v.latitude,
  v.longitude,
  v.listed_before_manager
from public.venues v
left join public.profiles m on m.id = v.manager_id
join lateral (
  select min(gr.price_per_hour_nu)                   as from_price_nu,
         count(*)::int                               as ground_count,
         array_agg(distinct gr.sport order by gr.sport) as sports
  from public.grounds gr
  where gr.venue_id = v.id and gr.is_active
    and (m.id is null or exists (select 1 from public.ground_time_slots s where s.ground_id = gr.id))
) g on g.ground_count > 0
left join lateral (
  select avg(vr.rating) as avg_rating, count(*) as review_count
  from public.venue_reviews vr
  join public.profiles c on c.id = vr.customer_id
  where vr.venue_id = v.id and c.is_active
) r on true
where v.is_active
  and (
    (m.is_active and v.subscription_ends_at > now())
    or (v.manager_id is null and v.listed_before_manager)
  );

-- ground_booking_list: 'My bookings' for customers and the bookings screen
-- for managers, with the ground and venue. Each user gets the bookings they
-- made and the ones at the venues they manage (admins: all).
create or replace view public.ground_booking_list with (security_invoker = false) as
select
  b.id,
  b.ground_id,
  b.booked_by,
  b.kind,
  b.starts_at,
  b.ends_at,
  b.status,
  b.price_nu,
  b.team_name,
  b.players_count,
  b.contact_name,
  b.contact_phone,
  b.payment_method,
  b.payment_reference,
  b.payment_status,
  b.customer_note,
  b.owner_note,
  b.cancelled_by,
  b.cancelled_at,
  b.created_at,
  g.name              as ground_name,
  g.sport,
  v.id                as venue_id,
  v.manager_id,
  v.name              as venue_name,
  v.town              as venue_town,
  v.dzongkhag         as venue_dzongkhag,
  v.phone             as venue_phone,
  v.whatsapp_number   as venue_whatsapp,
  v.free_cancel_hours,
  v.payment_info
from public.ground_bookings b
join public.grounds g on g.id = b.ground_id
join public.venues v on v.id = g.venue_id
where b.booked_by = (select auth.uid())
   or v.manager_id = (select auth.uid())
   or (select public.is_admin());

-- 13c. Who can do what.
alter table public.venues               enable row level security;
alter table public.grounds              enable row level security;
alter table public.ground_opening_hours enable row level security;
alter table public.ground_bookings      enable row level security;
alter table public.ground_time_slots    enable row level security;
alter table public.ground_regular_bookings enable row level security;
alter table public.venue_reviews        enable row level security;

revoke all on public.venues, public.grounds, public.ground_opening_hours, public.ground_bookings,
  public.venue_reviews, public.venue_directory, public.ground_booking_list, public.ground_time_slots,
  public.ground_regular_bookings
  from anon, authenticated;

grant select on public.venue_directory, public.ground_booking_list to authenticated;

-- Sports grounds are public: visitors who haven't logged in (anon) read
-- listed venues, their grounds, opening hours, reviews and taken times
-- (get_ground_availability, 13d), so they can choose before signing up.
-- Booking, My bookings and everything else still need an account.
grant select on public.venue_directory, public.grounds, public.ground_opening_hours,
  public.venue_reviews, public.ground_time_slots to anon;

-- venues: their manager and admins read and edit them. Customers read
-- venue_directory instead. Only add_venue (admins) adds one, with its
-- manager or none yet, and only set_venue_manager (admins) changes the
-- manager. listed_before_manager matters only while it has none, so only
-- admins' change anything.
grant select on public.venues to authenticated;
grant update (name, description, dzongkhag, town, address, phone, whatsapp_number, cover_url,
  auto_confirm, free_cancel_hours, cancellation_policy, payment_info, is_active, latitude, longitude,
  listed_before_manager)
  on public.venues to authenticated;

drop policy if exists "venues: managers and admins read" on public.venues;
create policy "venues: managers and admins read"
  on public.venues for select to authenticated
  using (manager_id = (select auth.uid()) or (select public.is_admin()));

drop policy if exists "venues: admins add" on public.venues;

drop policy if exists "venues: managers and admins edit" on public.venues;
create policy "venues: managers and admins edit"
  on public.venues for update to authenticated
  using (manager_id = (select auth.uid()) or (select public.is_admin()))
  with check (
    (manager_id = (select auth.uid()) and (select public.is_active_profile((select auth.uid()))))
    or (select public.is_admin())
  );

-- grounds and their opening hours: everyone reads those of listed venues
-- (and of those shown before they have a manager, is_shown_venue); the
-- manager and admins manage them. Grounds are paused (is_active), never
-- deleted, so past bookings keep them.
grant select on public.grounds to authenticated;
grant insert (venue_id, name, sport, format, surface, is_indoor, has_floodlights, price_per_hour_nu,
  evening_price_nu, evening_from_hour, is_active) on public.grounds to authenticated;
grant update (name, sport, format, surface, is_indoor, has_floodlights, price_per_hour_nu,
  evening_price_nu, evening_from_hour, is_active) on public.grounds to authenticated;

drop policy if exists "grounds: listed ones, managers and admins read" on public.grounds;
create policy "grounds: listed ones, managers and admins read"
  on public.grounds for select to authenticated
  using (public.is_shown_venue(venue_id) or public.can_manage_venue(venue_id));

drop policy if exists "grounds: visitors read listed ones" on public.grounds;
create policy "grounds: visitors read listed ones"
  on public.grounds for select to anon
  using (public.is_shown_venue(venue_id));

drop policy if exists "grounds: managers and admins add" on public.grounds;
create policy "grounds: managers and admins add"
  on public.grounds for insert to authenticated
  with check (public.can_manage_venue(venue_id) and (select public.is_active_profile((select auth.uid()))));

drop policy if exists "grounds: managers and admins edit" on public.grounds;
create policy "grounds: managers and admins edit"
  on public.grounds for update to authenticated
  using (public.can_manage_venue(venue_id))
  with check (public.can_manage_venue(venue_id) and (select public.is_active_profile((select auth.uid()))));

grant select, insert, update, delete on public.ground_opening_hours to authenticated;

drop policy if exists "ground_opening_hours: whoever sees the ground reads" on public.ground_opening_hours;
create policy "ground_opening_hours: whoever sees the ground reads"
  on public.ground_opening_hours for select to anon, authenticated
  using (exists (select 1 from public.grounds g where g.id = ground_id));

drop policy if exists "ground_opening_hours: managers and admins add" on public.ground_opening_hours;
create policy "ground_opening_hours: managers and admins add"
  on public.ground_opening_hours for insert to authenticated
  with check (public.can_manage_ground(ground_id) and (select public.is_active_profile((select auth.uid()))));

drop policy if exists "ground_opening_hours: managers and admins edit" on public.ground_opening_hours;
create policy "ground_opening_hours: managers and admins edit"
  on public.ground_opening_hours for update to authenticated
  using (public.can_manage_ground(ground_id))
  with check (public.can_manage_ground(ground_id) and (select public.is_active_profile((select auth.uid()))));

drop policy if exists "ground_opening_hours: managers and admins remove" on public.ground_opening_hours;
create policy "ground_opening_hours: managers and admins remove"
  on public.ground_opening_hours for delete to authenticated
  using (public.can_manage_ground(ground_id) and (select public.is_active_profile((select auth.uid()))));

-- ground_time_slots: whoever sees the ground reads them, logged in or not;
-- only set_ground_time_slots (13d) changes them.
grant select on public.ground_time_slots to authenticated;

drop policy if exists "ground_time_slots: whoever sees the ground reads" on public.ground_time_slots;
create policy "ground_time_slots: whoever sees the ground reads"
  on public.ground_time_slots for select to anon, authenticated
  using (exists (select 1 from public.grounds g where g.id = ground_id));

-- ground_regular_bookings: only the ground's manager and admins read them
-- (everyone else sees their times through get_ground_availability).
grant select on public.ground_regular_bookings to authenticated;

drop policy if exists "ground_regular_bookings: the manager and admins read" on public.ground_regular_bookings;
create policy "ground_regular_bookings: the manager and admins read"
  on public.ground_regular_bookings for select to authenticated
  using (public.can_manage_ground(ground_id));

-- ground_bookings: the customer, the venue's manager and admins read.
-- Changes only through the functions in 13d.
grant select on public.ground_bookings to authenticated;

drop policy if exists "ground_bookings: the customer, the manager and admins read" on public.ground_bookings;
create policy "ground_bookings: the customer, the manager and admins read"
  on public.ground_bookings for select to authenticated
  using (booked_by = (select auth.uid()) or public.can_manage_ground(ground_id));

-- venue_reviews: everyone reads those by active customers; customers write
-- and edit their own once they have played there.
grant select, insert on public.venue_reviews to authenticated;
grant update (venue_id, customer_id, rating, comment) on public.venue_reviews to authenticated;

drop policy if exists "venue_reviews: everyone reads" on public.venue_reviews;
create policy "venue_reviews: everyone reads"
  on public.venue_reviews for select to anon, authenticated
  using (public.is_active_profile(customer_id));

drop policy if exists "venue_reviews: write your own" on public.venue_reviews;
create policy "venue_reviews: write your own"
  on public.venue_reviews for insert to authenticated
  with check (
    customer_id = (select auth.uid())
    and (select public.is_active_profile((select auth.uid())))
    and public.has_played_at(venue_id)
  );

drop policy if exists "venue_reviews: edit your own" on public.venue_reviews;
create policy "venue_reviews: edit your own"
  on public.venue_reviews for update to authenticated
  using (customer_id = (select auth.uid()))
  with check (
    customer_id = (select auth.uid())
    and (select public.is_active_profile((select auth.uid())))
    and public.has_played_at(venue_id)
  );

-- 13d. Functions the app calls.

-- The caller uses another service with the same account: 'player' (sports
-- grounds) or 'customer' (home services) is added to their roles, keeping
-- the ones they have. Called when someone signs up for it with an email
-- that already has an account (once they've entered the code), or adds it
-- in the app. A player who adds home services opens Customer Home from then
-- on, which has sports grounds too.
create or replace function public.add_my_role(new_role text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
begin
  if new_role is null or new_role not in ('customer', 'player') then
    raise exception 'Only home services or sports grounds can be added' using errcode = '22023';
  end if;
  if me is null or not public.is_active_profile(me) then
    raise exception 'This account can''t add services' using errcode = '42501';
  end if;
  update public.profiles
  set roles = roles || array[new_role],
      role = case when new_role = 'customer' and role = 'player' then 'customer' else role end
  where id = me;
end;
$$;

revoke execute on function public.add_my_role(text) from public, anon;
grant execute on function public.add_my_role(text) to authenticated;

-- A3 'Continue with Google': a Google sign-in can't send the role picked on
-- Welcome as an email sign-up's metadata does, so handle_new_user makes
-- every new Google account a customer. Straight after, the app calls this
-- to make it a 'worker' or 'player' instead. Only for an account made in
-- the last 10 minutes that is still just a customer, so it can't be used
-- to change role later (admins do that: set_user_roles).
create or replace function public.claim_signup_role(new_role text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
begin
  if new_role is null or new_role not in ('worker', 'player') then
    raise exception 'Only worker or player can be picked when signing up' using errcode = '22023';
  end if;
  update public.profiles p
  set role = new_role, roles = '{}' -- keep_profile_roles puts the new role in
  where p.id = me
    and p.role = 'customer' and p.roles <@ array['customer'] and p.is_active
    and exists (select 1 from auth.users u where u.id = me and u.created_at > now() - interval '10 minutes');
  if found then
    -- Their welcome and the admins' 'new user' notice (5a) were made with
    -- the account, as a customer's: they now say the role picked.
    update public.notifications n
    set data = n.data || jsonb_build_object('role', new_role)
    where (n.user_id = me and n.type = 'welcome') or (n.actor_id = me and n.type = 'new_user');
  end if;
end;
$$;

revoke execute on function public.claim_signup_role(text) from public, anon;
grant execute on function public.claim_signup_role(text) to authenticated;

-- Admins: Settings -> Users -> Edit roles. [new_roles] is every role the
-- account should have: 'customer', 'player' and 'worker', and
-- 'ground_manager' kept as it is (managers are chosen from Sports venues,
-- set_venue_manager). The main role, the home the app opens, follows:
-- ground manager or worker when there, else customer, else player. A
-- worker who stops being one keeps their worker profile, hidden, as with
-- become_customer. Admins' roles aren't changed here, and nobody becomes
-- an admin: that stays in the SQL editor.
create or replace function public.set_user_roles(target uuid, new_roles text[])
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  p public.profiles;
  wanted text[] := array(select distinct r from unnest(coalesce(new_roles, '{}')) r);
begin
  if not public.is_admin() or not public.is_active_profile((select auth.uid())) then
    raise exception 'Only admins can change roles' using errcode = '42501';
  end if;
  select * into p from public.profiles where id = target for update;
  if not found then
    raise exception 'No user with this ID' using errcode = 'P0002';
  end if;
  if p.role = 'admin' then
    raise exception 'Admins'' roles can''t be changed here' using errcode = '42501';
  end if;
  if cardinality(wanted) = 0 or not wanted <@ array['customer', 'player', 'worker', 'ground_manager'] then
    raise exception 'Roles are customer, player, worker and ground_manager; at least one' using errcode = '22023';
  end if;
  if ('ground_manager' = any(wanted)) <> (p.role = 'ground_manager') then
    raise exception 'Ground managers are chosen from Sports venues' using errcode = '22023';
  end if;
  if 'ground_manager' = any(wanted) and 'worker' = any(wanted) then
    raise exception 'A ground manager can''t be a worker too' using errcode = '22023';
  end if;

  update public.profiles
  set role = case
        when 'ground_manager' = any(wanted) then 'ground_manager'
        when 'worker' = any(wanted) then 'worker'
        when 'customer' = any(wanted) then 'customer'
        else 'player'
      end,
      roles = wanted -- keep_profile_roles keeps the main role, customer and player
  where id = target;
end;
$$;

revoke execute on function public.set_user_roles(uuid, text[]) from public, anon;
grant execute on function public.set_user_roles(uuid, text[]) to authenticated;

-- Admins give a venue its manager: an account made by the
-- create-venue-manager Edge Function, or one that already exists. [manager]
-- null removes the manager, and customers can't book the venue until it
-- has another. The manager becomes a 'ground_manager'; a previous one who
-- runs no other venue becomes a customer again. Workers' and admins'
-- accounts can't be managers (they would stop being what they are), nor
-- deactivated ones. The new manager is told. A venue's first manager
-- starts its free month (start_free_trial, section 14), its ground to
-- invite (section 23) is marked joined, and what was kept before it had
-- one (pending_manager_*, listed_before_manager) goes.
create or replace function public.set_venue_manager(venue uuid, manager uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  previous uuid;
  venue_name text;
  target public.profiles;
begin
  if not public.is_admin() then
    raise exception 'Only admins can choose a venue''s manager' using errcode = '42501';
  end if;
  select v.manager_id, v.name into previous, venue_name from public.venues v where v.id = venue for update;
  if not found then
    raise exception 'No venue with this ID' using errcode = 'P0002';
  end if;

  if manager is not null then
    select * into target from public.profiles where id = manager;
    if not found then
      raise exception 'No user with this ID' using errcode = 'P0002';
    end if;
    if target.role in ('admin', 'worker') or not target.is_active then
      raise exception 'This account can''t manage a venue: it is an admin''s or a worker''s, or deactivated'
        using errcode = '22023';
    end if;
    update public.profiles set role = 'ground_manager' where id = manager;
  end if;

  update public.venues set manager_id = manager where id = venue;
  if manager is not null then
    update public.venues
    set pending_manager_name = null, pending_manager_phone = null, listed_before_manager = false
    where id = venue;
    update public.ground_leads set status = 'joined' where venue_id = venue and status <> 'joined';
  end if;

  if previous is not null and previous is distinct from manager
     and not exists (select 1 from public.venues where manager_id = previous) then
    update public.profiles set role = 'customer' where id = previous and role = 'ground_manager';
  end if;
  if manager is not null and manager is distinct from previous then
    perform public.add_notification(manager, 'venue_assigned',
      jsonb_build_object('venue_id', venue, 'venue_name', venue_name), (select auth.uid()));
  end if;
  -- After, so the manager is told of it. Only if it has never had a period.
  if manager is not null and not exists (select 1 from public.venue_subscription_periods p where p.venue_id = venue) then
    perform public.start_free_trial(venue);
  end if;
end;
$$;

-- Admins register a venue together with its manager, in one go: if the
-- manager can't run it (set_venue_manager), no venue is made. [details]
-- holds the venues columns an admin fills in (name, dzongkhag, phone and
-- so on), and under 'ground' its type and price (grounds columns: sport,
-- price_per_hour_nu and so on; the price may wait); its manager adds the
-- timings. [manager] is the account from create-venue-manager, and its
-- free month starts now (set_venue_manager). Or null, when the manager has
-- no email yet: then details' pending_manager_name and pending_manager_phone
-- keep who they are, and listed_before_manager whether players see it
-- meanwhile; its free month waits for the manager. Returns the new venue's ID.
create or replace function public.add_venue(details jsonb, manager uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  venue uuid;
begin
  if not public.is_admin() then
    raise exception 'Only admins can register venues' using errcode = '42501';
  end if;

  insert into public.venues (
    venue_type, name, description, dzongkhag, town, address, phone, whatsapp_number, cover_url,
    auto_confirm, free_cancel_hours, cancellation_policy, payment_info, latitude, longitude,
    pending_manager_name, pending_manager_phone, listed_before_manager
  )
  select coalesce(d.venue_type, 'sports_ground'), d.name, d.description, d.dzongkhag, d.town, d.address,
         d.phone, d.whatsapp_number, d.cover_url, coalesce(d.auto_confirm, false),
         coalesce(d.free_cancel_hours, 24), d.cancellation_policy, d.payment_info, d.latitude, d.longitude,
         nullif(trim(d.pending_manager_name), ''), d.pending_manager_phone, coalesce(d.listed_before_manager, false)
  from jsonb_populate_record(null::public.venues, details) d
  returning id into venue;

  insert into public.grounds (
    venue_id, name, sport, format, surface, is_indoor, has_floodlights,
    price_per_hour_nu, evening_price_nu, evening_from_hour
  )
  select venue, left(trim(details ->> 'name'), 60), coalesce(g.sport, 'futsal'), g.format, g.surface,
         coalesce(g.is_indoor, false), coalesce(g.has_floodlights, true),
         g.price_per_hour_nu, g.evening_price_nu, coalesce(g.evening_from_hour, 17)
  from jsonb_populate_record(null::public.grounds, details -> 'ground') g
  where jsonb_typeof(details -> 'ground') = 'object';

  if manager is not null then
    perform public.set_venue_manager(venue, manager);
  end if;
  return venue;
end;
$$;

-- Pending requests the manager hasn't answered in 12 hours, or whose time
-- has come, stop holding their time (the customer is told, 13e). Run before
-- each booking, and every 15 minutes if pg_cron is set up (end of 13).
create or replace function public.expire_stale_ground_bookings(only_ground uuid default null)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  expired int;
begin
  update public.ground_bookings
  set status = 'cancelled', cancelled_by = null, cancelled_at = now()
  where status = 'pending'
    and (only_ground is null or ground_id = only_ground)
    and (created_at < now() - interval '12 hours' or starts_at <= now());
  get diagnostics expired = row_count;
  return expired;
end;
$$;

revoke execute on function public.expire_stale_ground_bookings(uuid) from public, anon, authenticated;

-- The price of one of [ground]'s time slots: the one that starts at
-- [start_time] (on the hour, from now to a week ahead) and lasts [hours]
-- hours. Each hour costs the day price, or the night price from the hour
-- it starts. Postgres error 22023 when there's no such slot, or it's too
-- soon or too far ahead; 23P01 when a regular booking has that time every
-- week. For book_ground and book_by_phone, so both keep the same rules.
create or replace function public.ground_slot_price(ground uuid, start_time timestamptz, hours int)
returns int
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  g record;
  local_start timestamp := start_time at time zone 'Asia/Thimphu';
  first_hour int := extract(hour from local_start)::int;
  total int := 0;
begin
  if hours is null or hours not between 1 and 24 then
    raise exception 'Bookings are 1 to 24 hours long' using errcode = '22023';
  end if;
  if date_trunc('hour', local_start) <> local_start then
    raise exception 'Bookings start on the hour' using errcode = '22023';
  end if;
  if start_time <= now() or start_time > now() + interval '7 days' then
    raise exception 'Bookings are for a time in the next 7 days' using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.ground_time_slots s
    where s.ground_id = ground
      and s.weekday = extract(dow from local_start)::int
      and s.start_hour = first_hour
      and s.end_hour = first_hour + hours
  ) then
    raise exception 'This is not one of the ground''s time slots' using errcode = '22023';
  end if;
  if exists (
    select 1 from public.ground_regular_bookings r
    where r.ground_id = ground
      and r.weekday = extract(dow from local_start)::int
      and int4range(r.start_hour, r.end_hour) && int4range(first_hour, first_hour + hours)
  ) then
    raise exception 'This time is a regular booking, every week' using errcode = '23P01';
  end if;

  select gr.price_per_hour_nu, gr.evening_price_nu, gr.evening_from_hour into g
  from public.grounds gr where gr.id = ground;
  if g.price_per_hour_nu is null then
    raise exception 'This ground has no price yet' using errcode = '42501';
  end if;
  for i in 0 .. hours - 1 loop
    total := total + case
      when g.evening_price_nu is not null and first_hour + i >= g.evening_from_hour then g.evening_price_nu
      else g.price_per_hour_nu
    end;
  end loop;
  return total;
end;
$$;

revoke execute on function public.ground_slot_price(uuid, timestamptz, int) from public, anon, authenticated;

-- A customer books one of a listed ground's time slots: the one that starts
-- at [start_time] and lasts [hours] hours, up to a week ahead. The price
-- (ground_slot_price) comes from the ground, not the app. Confirmed at once
-- if the venue confirms automatically; otherwise pending, and a customer can
-- have 3 pending at most. One booking of a ground at a time: a customer
-- whose booking there (waiting or confirmed) hasn't ended yet books it again
-- once it's over; other grounds they can book meanwhile. [payment] is a
-- payment_method value; [payment_ref] the mBoB / mPay journal number, if
-- they've paid an advance. Returns the booking's ID. Postgres error 23P01:
-- someone else has that time; 23505: they have a booking here not yet over.
create or replace function public.book_ground(
  ground uuid,
  start_time timestamptz,
  hours int,
  phone text,
  team text default null,
  players int default null,
  payment text default 'pay_at_venue',
  payment_ref text default null,
  note text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  g record;
  total int;
  ref text := nullif(trim(payment_ref), '');
  booking uuid;
begin
  if me is null or not public.is_active_profile(me) then
    raise exception 'This account can''t make bookings' using errcode = '42501';
  end if;
  if not public.has_role('player') then
    raise exception 'Add sports grounds to this account first (add_my_role)' using errcode = '42501';
  end if;

  select gr.price_per_hour_nu, gr.evening_price_nu, gr.evening_from_hour, gr.is_active,
         v.id as venue_id, v.manager_id, v.auto_confirm
  into g
  from public.grounds gr join public.venues v on v.id = gr.venue_id
  where gr.id = ground;
  if not found or not g.is_active or not public.is_listed_venue(g.venue_id) then
    raise exception 'This ground is not taking bookings' using errcode = '42501';
  end if;
  if g.manager_id = me then
    raise exception 'You manage this ground: block the time instead' using errcode = '42501';
  end if;

  total := public.ground_slot_price(ground, start_time, hours);

  perform public.expire_stale_ground_bookings(ground);
  -- Two bookings sent at once by the same customer for this ground wait
  -- for each other here, so the second sees the first.
  perform pg_advisory_xact_lock(hashtextextended(me::text || ground::text, 0));
  if exists (
    select 1 from public.ground_bookings b
    where b.ground_id = ground and b.booked_by = me and b.kind = 'customer'
      and b.status in ('pending', 'confirmed') and b.ends_at > now()
  ) then
    raise exception 'You have a booking at this ground that isn''t over yet' using errcode = '23505';
  end if;
  if not g.auto_confirm and (
    select count(*) from public.ground_bookings b
    where b.booked_by = me and b.status = 'pending' and b.starts_at > now()
  ) >= 3 then
    raise exception 'You have 3 bookings waiting for an answer' using errcode = '54000';
  end if;

  insert into public.ground_bookings (
    ground_id, booked_by, kind, starts_at, ends_at, status, price_nu, team_name, players_count,
    contact_name, contact_phone, payment_method, payment_reference, payment_status, customer_note
  )
  values (
    ground, me, 'customer', start_time, start_time + make_interval(hours => hours),
    case when g.auto_confirm then 'confirmed' else 'pending' end,
    total,
    nullif(trim(team), ''),
    players,
    coalesce((select full_name from public.profiles where id = me), ''),
    phone,
    payment,
    ref,
    case when ref is not null and payment <> 'pay_at_venue' then 'deposit_claimed' else 'unpaid' end,
    nullif(trim(note), '')
  )
  returning id into booking;
  -- Remembered for next time: a profile with no phone keeps the one they
  -- booked with (checked by ground_bookings), which the app fills in on
  -- their next booking.
  update public.profiles p
  set phone = book_ground.phone
  where p.id = me and coalesce(p.phone, '') = '' and book_ground.phone is not null;
  return booking;
exception when exclusion_violation then
  raise exception 'Someone else has just booked this time' using errcode = '23P01';
end;
$$;

-- The manager (or an admin) books one of the ground's time slots for
-- someone who called: [name] and [phone] are theirs. Confirmed at once, so
-- everyone sees the time as booked; nobody is notified. Same slots, prices
-- and week ahead as book_ground. Returns the booking's ID. Postgres error
-- 23P01: that time is taken; KH402: the ground's subscription has ended
-- (admins can still add them).
create or replace function public.book_by_phone(
  ground uuid,
  start_time timestamptz,
  hours int,
  name text,
  phone text default null,
  team text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  total int;
  booking uuid;
begin
  if not public.can_manage_ground(ground) or not public.is_active_profile(me) then
    raise exception 'Only the ground''s manager can add bookings' using errcode = '42501';
  end if;
  if not public.is_admin() and not public.ground_subscribed(ground) then
    raise exception 'This ground''s subscription has ended' using errcode = 'KH402';
  end if;
  if nullif(trim(name), '') is null then
    raise exception 'The name of the person who called is needed' using errcode = '22023';
  end if;
  total := public.ground_slot_price(ground, start_time, hours);

  perform public.expire_stale_ground_bookings(ground);
  insert into public.ground_bookings (
    ground_id, booked_by, kind, starts_at, ends_at, status, price_nu, team_name, contact_name, contact_phone
  )
  values (
    ground, me, 'phone', start_time, start_time + make_interval(hours => hours), 'confirmed', total,
    nullif(trim(team), ''), left(trim(name), 100), nullif(trim(phone), '')
  )
  returning id into booking;
  return booking;
exception when exclusion_violation then
  raise exception 'This time is already booked' using errcode = '23P01';
end;
$$;

-- The manager (or an admin) blocks time on a ground (maintenance, a
-- tournament): on the hour, up to 14 days at once. Returns the block's ID.
-- Postgres error 23P01: a booking has that time; reject or cancel it first.
create or replace function public.block_ground_time(
  ground uuid,
  start_time timestamptz,
  end_time timestamptz,
  reason text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  local_start timestamp := start_time at time zone 'Asia/Thimphu';
  local_end timestamp := end_time at time zone 'Asia/Thimphu';
  block uuid;
begin
  if not public.can_manage_ground(ground) then
    raise exception 'Only the venue''s manager can block its time' using errcode = '42501';
  end if;
  if not public.is_active_profile(me) then
    raise exception 'This account is deactivated' using errcode = '42501';
  end if;
  if date_trunc('hour', local_start) <> local_start or date_trunc('hour', local_end) <> local_end then
    raise exception 'Blocks start and end on the hour' using errcode = '22023';
  end if;
  if end_time <= start_time or end_time <= now() or end_time - start_time > interval '14 days' then
    raise exception 'Blocks are up to 14 days, and not in the past' using errcode = '22023';
  end if;

  insert into public.ground_bookings (ground_id, booked_by, kind, starts_at, ends_at, status, contact_name, owner_note)
  values (ground, me, 'owner_block', start_time, end_time, 'confirmed',
          coalesce((select full_name from public.profiles where id = me), ''),
          left(nullif(trim(reason), ''), 500))
  returning id into block;
  return block;
exception when exclusion_violation then
  raise exception 'A booking already has some of this time' using errcode = '23P01';
end;
$$;

-- The only way to change a booking's status:
--   the manager (or an admin): pending -> confirmed or rejected (before it starts);
--                              confirmed -> cancelled (also removes a block, or
--                              a booking taken by phone);
--                              confirmed -> completed or no_show (once it has started)
--   the customer:              pending or confirmed -> cancelled, before it starts
-- The manager's [note] is shown to the customer.
create or replace function public.set_booking_status(booking uuid, new_status text, note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  b public.ground_bookings;
  is_manager boolean;
  is_customer boolean;
begin
  select * into b from public.ground_bookings where id = booking for update;
  if not found or me is null then
    raise exception 'No booking with this ID' using errcode = 'P0002';
  end if;
  is_manager := public.can_manage_ground(b.ground_id);
  is_customer := b.kind = 'customer' and b.booked_by = me;
  if not is_manager and not is_customer then
    raise exception 'No booking with this ID' using errcode = 'P0002';
  end if;
  if not public.is_active_profile(me) then
    raise exception 'This account is deactivated' using errcode = '42501';
  end if;
  if not (
    (is_manager and b.status = 'pending' and new_status in ('confirmed', 'rejected') and b.starts_at > now())
    or (is_manager and b.status = 'confirmed' and new_status = 'cancelled')
    or (is_manager and b.kind in ('customer', 'phone') and b.status = 'confirmed'
        and new_status in ('completed', 'no_show') and b.starts_at <= now())
    or (is_customer and b.status in ('pending', 'confirmed') and new_status = 'cancelled' and b.starts_at > now())
  ) then
    raise exception 'A % booking cannot become %', b.status, new_status using errcode = '22023';
  end if;

  -- Each answer replaces the venue's last message (blank: none), so a
  -- cancellation never shows the note that came with the confirmation.
  update public.ground_bookings
  set status = new_status,
      owner_note = case
        when is_manager and not is_customer and b.kind = 'customer'
             and new_status in ('confirmed', 'rejected', 'cancelled')
          then left(nullif(trim(note), ''), 500)
        else owner_note
      end,
      cancelled_by = case when new_status = 'cancelled' then me else cancelled_by end,
      cancelled_at = case when new_status = 'cancelled' then now() else cancelled_at end
  where id = booking;
end;
$$;

-- The customer adds the journal number of an advance they paid by mBoB or mPay.
create or replace function public.set_booking_payment_ref(booking uuid, payment_ref text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  ref text := left(nullif(trim(payment_ref), ''), 60);
begin
  update public.ground_bookings
  set payment_reference = ref,
      payment_status = case
        when payment_status = 'paid' then 'paid'
        when ref is null then 'unpaid'
        else 'deposit_claimed'
      end
  where id = booking
    and booked_by = (select auth.uid())
    and kind = 'customer'
    and status in ('pending', 'confirmed')
    and public.is_active_profile((select auth.uid()));
  if not found then
    raise exception 'Only the customer can add a payment to an open booking' using errcode = '42501';
  end if;
end;
$$;

-- The manager (or an admin) marks a booking paid, or not paid after all.
create or replace function public.set_booking_paid(booking uuid, paid boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.ground_bookings
  set payment_status = case
    when paid then 'paid'
    when payment_reference is not null then 'deposit_claimed'
    else 'unpaid'
  end
  where id = booking
    and kind in ('customer', 'phone')
    and public.can_manage_ground(ground_id)
    and public.is_active_profile((select auth.uid()));
  if not found then
    raise exception 'Only the venue''s manager can mark a booking paid' using errcode = '42501';
  end if;
end;
$$;

-- Behind add_regular_booking, update_regular_booking and make_booking_regular
-- (only they call it): the checks, then a new regular booking when [regular]
-- is null, else that one changed. A new or moved time must be one of the
-- ground's slots (Postgres error 22023). 23P01: another regular booking has
-- some of that time, or someone else's booking already has it in the week
-- ahead (cancel it first); bookings with the same phone number, and
-- [except_booking], are theirs. KH402: a new or moved one at a ground whose
-- subscription has ended (admins can still). Returns its ID; null when
-- [regular] isn't one of the ground's.
create or replace function public.save_regular_booking(
  regular uuid,
  ground uuid,
  weekday int,
  start_hour int,
  end_hour int,
  name text,
  phone text,
  team text,
  except_booking uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  who text := left(nullif(trim(save_regular_booking.name), ''), 100);
  mobile text := nullif(trim(save_regular_booking.phone), '');
  -- Only a name or number changed: the time stays as it is.
  moved boolean := not exists (
    select 1 from public.ground_regular_bookings r
    where r.id = regular and r.weekday = save_regular_booking.weekday
      and r.start_hour = save_regular_booking.start_hour and r.end_hour = save_regular_booking.end_hour
  );
  saved uuid;
begin
  if not public.can_manage_ground(ground) or not public.is_active_profile(me) then
    raise exception 'Only the ground''s manager can change regular bookings' using errcode = '42501';
  end if;
  if who is null then
    raise exception 'The name of who books it is needed' using errcode = '22023';
  end if;
  if moved and not public.is_admin() and not public.ground_subscribed(ground) then
    raise exception 'This ground''s subscription has ended' using errcode = 'KH402';
  end if;
  if moved and not exists (
    select 1 from public.ground_time_slots s
    where s.ground_id = ground and s.weekday = save_regular_booking.weekday
      and s.start_hour = save_regular_booking.start_hour and s.end_hour = save_regular_booking.end_hour
  ) then
    raise exception 'This is not one of the ground''s time slots' using errcode = '22023';
  end if;
  if moved and exists (
    select 1 from public.ground_bookings b
    where b.ground_id = ground
      and b.status in ('pending', 'confirmed')
      and b.ends_at > now()
      and b.id is distinct from except_booking
      and (mobile is null or b.contact_phone is distinct from mobile)
      and extract(dow from b.starts_at at time zone 'Asia/Thimphu')::int = save_regular_booking.weekday
      and int4range(extract(hour from b.starts_at at time zone 'Asia/Thimphu')::int,
                    extract(hour from b.starts_at at time zone 'Asia/Thimphu')::int
                      + ceil(extract(epoch from b.ends_at - b.starts_at) / 3600)::int)
          && int4range(save_regular_booking.start_hour, save_regular_booking.end_hour)
  ) then
    raise exception 'A booking already has this time; cancel it first' using errcode = '23P01';
  end if;

  begin
    if regular is null then
      insert into public.ground_regular_bookings (ground_id, weekday, start_hour, end_hour, name, phone, team_name, created_by)
      values (ground, save_regular_booking.weekday, save_regular_booking.start_hour, save_regular_booking.end_hour,
              who, mobile, left(nullif(trim(team), ''), 60), me)
      returning id into saved;
    else
      update public.ground_regular_bookings r
      set weekday = save_regular_booking.weekday,
          start_hour = save_regular_booking.start_hour,
          end_hour = save_regular_booking.end_hour,
          name = who,
          phone = mobile,
          team_name = left(nullif(trim(team), ''), 60)
      where r.id = regular and r.ground_id = ground
      returning r.id into saved;
    end if;
  exception when exclusion_violation then
    raise exception 'Another regular booking has this time' using errcode = '23P01';
  end;
  return saved;
end;
$$;
revoke execute on function public.save_regular_booking(uuid, uuid, int, int, int, text, text, text, uuid)
  from public, anon, authenticated;

-- The manager (or an admin) holds one of the ground's time slots every week,
-- until they change or remove it, for someone who always plays then:
-- [weekday] (0 = Sunday), the slot's hours, and [name] and [phone] for the
-- record. Postgres error 22023: not one of the ground's slots; 23P01:
-- another regular booking has some of that time, or someone else's booking
-- already has it in the week ahead (cancel it first). Returns its ID.
create or replace function public.add_regular_booking(
  ground uuid,
  weekday int,
  start_hour int,
  end_hour int,
  name text,
  phone text default null,
  team text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
begin
  return public.save_regular_booking(null, ground, weekday, start_hour, end_hour, name, phone, team);
end;
$$;

-- The same, for someone who plays more than once a week (e.g. a team, every
-- Tuesday 6-8 pm and Friday 8-10 pm): [slots] is a list of {weekday,
-- start_hour, end_hour}, all held for them. All or none: errors as
-- add_regular_booking, and 22023 when [slots] is empty. Returns their IDs.
create or replace function public.add_regular_bookings(
  ground uuid,
  slots jsonb,
  name text,
  phone text default null,
  team text default null
)
returns uuid[]
language plpgsql
security definer
set search_path = ''
as $$
declare
  s jsonb;
  ids uuid[] := '{}';
begin
  if coalesce(jsonb_typeof(slots), '') <> 'array' or jsonb_array_length(slots) = 0 then
    raise exception 'Choose at least one time' using errcode = '22023';
  end if;
  for s in select value from jsonb_array_elements(slots) loop
    ids := ids || public.save_regular_booking(null, ground, (s ->> 'weekday')::int, (s ->> 'start_hour')::int,
                                              (s ->> 'end_hour')::int, name, phone, team);
  end loop;
  return ids;
end;
$$;

-- The manager (or an admin) changes a regular booking: its day and time,
-- or who has it. Errors as add_regular_booking.
create or replace function public.update_regular_booking(
  regular uuid,
  weekday int,
  start_hour int,
  end_hour int,
  name text,
  phone text default null,
  team text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  ground uuid := (select r.ground_id from public.ground_regular_bookings r where r.id = regular);
begin
  if ground is null
     or public.save_regular_booking(regular, ground, weekday, start_hour, end_hour, name, phone, team) is null then
    raise exception 'Only the ground''s manager can change a regular booking' using errcode = '42501';
  end if;
end;
$$;

-- The manager (or an admin) makes a confirmed booking regular: its day of
-- the week and time are held every week from now on, for the same person,
-- until the manager changes or removes it. Errors as add_regular_booking;
-- also 22023 when the booking isn't confirmed (or played). Returns its ID.
create or replace function public.make_booking_regular(booking uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  b public.ground_bookings;
  starts timestamp;
begin
  select * into b from public.ground_bookings where id = booking;
  if not found or not public.can_manage_ground(b.ground_id) then
    raise exception 'Only the ground''s manager can make a booking regular' using errcode = '42501';
  end if;
  if b.kind not in ('customer', 'phone') or b.status not in ('confirmed', 'completed') then
    raise exception 'Only a confirmed booking can be made regular' using errcode = '22023';
  end if;
  starts := b.starts_at at time zone 'Asia/Thimphu';
  return public.save_regular_booking(
    null,
    b.ground_id,
    extract(dow from starts)::int,
    extract(hour from starts)::int,
    extract(hour from starts)::int + ceil(extract(epoch from b.ends_at - b.starts_at) / 3600)::int,
    coalesce(nullif(trim(b.contact_name), ''), (select p.full_name from public.profiles p where p.id = b.booked_by)),
    b.contact_phone,
    b.team_name,
    b.id
  );
end;
$$;

-- The manager (or an admin) stops a regular booking: the time is free again.
create or replace function public.remove_regular_booking(regular uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.ground_regular_bookings r
  where r.id = regular
    and public.can_manage_ground(r.ground_id)
    and public.is_active_profile((select auth.uid()));
  if not found then
    raise exception 'Only the ground''s manager can stop a regular booking' using errcode = '42501';
  end if;
end;
$$;

-- The manager (or an admin) sets a ground's timings for the whole week at
-- once: [slots] is a list of {weekday, start_hour, end_hour}, replacing the
-- ones it had. Repeats are kept once. Only once it has a price.
create or replace function public.set_ground_time_slots(ground uuid, slots jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.can_manage_ground(ground) or not public.is_active_profile((select auth.uid())) then
    raise exception 'Only the ground''s manager can set its timings' using errcode = '42501';
  end if;
  if jsonb_array_length(coalesce(slots, '[]'::jsonb)) > 0
     and exists (select 1 from public.grounds g where g.id = ground and g.price_per_hour_nu is null) then
    raise exception 'Add the ground''s price before its timings' using errcode = '22023';
  end if;
  delete from public.ground_time_slots where ground_id = ground;
  insert into public.ground_time_slots (ground_id, weekday, start_hour, end_hour)
  select distinct ground, (s ->> 'weekday')::smallint, (s ->> 'start_hour')::smallint, (s ->> 'end_hour')::smallint
  from jsonb_array_elements(coalesce(slots, '[]'::jsonb)) s;
end;
$$;

-- The times on [day] (Bhutan time) that a ground is taken: booked
-- (confirmed), waiting for the manager's answer, blocked, or a regular
-- booking (every week). No names or numbers, only times. Anyone may call
-- it, logged in or not (13c). Dropped first: 'confirmed' and 'regular' were
-- added, and a function's columns can't change.
drop function if exists public.get_ground_availability(uuid, date);
create or replace function public.get_ground_availability(ground uuid, day date)
returns table (start_time timestamptz, end_time timestamptz, blocked boolean, confirmed boolean, regular boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select (day + make_interval(hours => r.start_hour))::timestamp at time zone 'Asia/Thimphu',
         (day + make_interval(hours => r.end_hour))::timestamp at time zone 'Asia/Thimphu',
         false, true, true
  from public.ground_regular_bookings r
  join public.grounds g on g.id = r.ground_id
  where r.ground_id = ground
    and r.weekday = extract(dow from day)::int
    and (public.is_listed_venue(g.venue_id) or public.can_manage_venue(g.venue_id))
  union all
  select b.starts_at, b.ends_at, b.kind = 'owner_block', b.status = 'confirmed', false
  from public.ground_bookings b
  join public.grounds g on g.id = b.ground_id
  where b.ground_id = ground
    and (public.is_listed_venue(g.venue_id) or public.can_manage_venue(g.venue_id))
    and b.status in ('pending', 'confirmed')
    and not (b.status = 'pending' and (b.created_at < now() - interval '12 hours' or b.starts_at <= now()))
    and tstzrange(b.starts_at, b.ends_at, '[)') && tstzrange(
      day::timestamp at time zone 'Asia/Thimphu',
      (day + 1)::timestamp at time zone 'Asia/Thimphu',
      '[)')
  order by 1;
$$;

revoke execute on function
  public.set_venue_manager(uuid, uuid),
  public.add_venue(jsonb, uuid),
  public.book_ground(uuid, timestamptz, int, text, text, int, text, text, text),
  public.book_by_phone(uuid, timestamptz, int, text, text, text),
  public.block_ground_time(uuid, timestamptz, timestamptz, text),
  public.set_booking_status(uuid, text, text),
  public.set_booking_payment_ref(uuid, text),
  public.set_booking_paid(uuid, boolean),
  public.set_ground_time_slots(uuid, jsonb),
  public.add_regular_booking(uuid, int, int, int, text, text, text),
  public.add_regular_bookings(uuid, jsonb, text, text, text),
  public.update_regular_booking(uuid, int, int, int, text, text, text),
  public.make_booking_regular(uuid),
  public.remove_regular_booking(uuid),
  public.get_ground_availability(uuid, date)
  from public, anon;
grant execute on function
  public.set_venue_manager(uuid, uuid),
  public.add_venue(jsonb, uuid),
  public.book_ground(uuid, timestamptz, int, text, text, int, text, text, text),
  public.book_by_phone(uuid, timestamptz, int, text, text, text),
  public.block_ground_time(uuid, timestamptz, timestamptz, text),
  public.set_booking_status(uuid, text, text),
  public.set_booking_payment_ref(uuid, text),
  public.set_booking_paid(uuid, boolean),
  public.set_ground_time_slots(uuid, jsonb),
  public.add_regular_booking(uuid, int, int, int, text, text, text),
  public.add_regular_bookings(uuid, jsonb, text, text, text),
  public.update_regular_booking(uuid, int, int, int, text, text, text),
  public.make_booking_regular(uuid),
  public.remove_regular_booking(uuid),
  public.get_ground_availability(uuid, date)
  to authenticated;
grant execute on function public.get_ground_availability(uuid, date) to anon;

-- 13e. Notifications (section 5).
--   managers:  they were given a venue (set_venue_manager, 13d); a new
--              booking; a customer cancelled; a customer reviewed the venue
--   customers: their booking was confirmed, rejected, cancelled by the
--              venue, expired unanswered, or is done (so they can review)
-- What a booking's notifications say: where, when and who.
create or replace function public.booking_notification_data(b public.ground_bookings)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'booking_id', b.id,
    'venue_id', v.id,
    'venue_name', v.name,
    'ground_name', g.name,
    'customer_name', b.contact_name,
    'starts_at', b.starts_at,
    'hours', (extract(epoch from b.ends_at - b.starts_at) / 3600)::int,
    'status', b.status,
    'note', b.owner_note)
  from public.grounds g join public.venues v on v.id = g.venue_id
  where g.id = b.ground_id;
$$;

revoke execute on function public.booking_notification_data(public.ground_bookings) from public, anon, authenticated;

-- A new booking: the manager (a request to answer, or already confirmed).
create or replace function public.handle_ground_booking_added()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.add_notification(
    (select v.manager_id from public.grounds g join public.venues v on v.id = g.venue_id where g.id = new.ground_id),
    'booking_new', public.booking_notification_data(new), new.booked_by);
  return new;
end;
$$;

drop trigger if exists ground_bookings_notify_new on public.ground_bookings;
create trigger ground_bookings_notify_new
  after insert on public.ground_bookings
  for each row when (new.kind = 'customer')
  execute function public.handle_ground_booking_added();

-- Confirmed, rejected, done: the customer. Cancelled: whoever didn't cancel
-- it (by the customer: the manager). Expired (cancelled by no one): the customer.
create or replace function public.handle_ground_booking_status_changed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  manager uuid := (select v.manager_id from public.grounds g join public.venues v on v.id = g.venue_id
                   where g.id = new.ground_id);
  details jsonb := public.booking_notification_data(new);
begin
  if new.status in ('confirmed', 'rejected', 'completed') then
    perform public.add_notification(new.booked_by, 'booking_' || new.status, details, manager);
  elsif new.status = 'cancelled' and new.cancelled_by is null then
    perform public.add_notification(new.booked_by, 'booking_expired', details);
  elsif new.status = 'cancelled' and new.cancelled_by = new.booked_by then
    perform public.add_notification(manager, 'booking_cancelled', details || '{"by": "customer"}', new.booked_by);
  elsif new.status = 'cancelled' then
    perform public.add_notification(new.booked_by, 'booking_cancelled', details || '{"by": "owner"}',
      new.cancelled_by);
  end if;
  return new;
end;
$$;

drop trigger if exists ground_bookings_notify_status on public.ground_bookings;
create trigger ground_bookings_notify_status
  after update of status on public.ground_bookings
  for each row when (old.status is distinct from new.status and new.kind = 'customer')
  execute function public.handle_ground_booking_status_changed();

-- A customer reviewed the venue, or changed their review: the manager.
create or replace function public.handle_venue_review_saved()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.add_notification(
    (select manager_id from public.venues where id = new.venue_id),
    case when tg_op = 'INSERT' then 'venue_review_new' else 'venue_review_updated' end,
    jsonb_build_object('venue_id', new.venue_id, 'rating', new.rating),
    new.customer_id);
  return new;
end;
$$;

drop trigger if exists venue_reviews_notify_new on public.venue_reviews;
create trigger venue_reviews_notify_new
  after insert on public.venue_reviews
  for each row execute function public.handle_venue_review_saved();

drop trigger if exists venue_reviews_notify_changed on public.venue_reviews;
create trigger venue_reviews_notify_changed
  after update of rating, comment on public.venue_reviews
  for each row when (old.rating is distinct from new.rating or old.comment is distinct from new.comment)
  execute function public.handle_venue_review_saved();

-- 13f. Storage: venue-photos (public, like avatars) for venues' cover
-- photos. Only managers and admins upload, into their own <user-id>/
-- folder as for the other buckets. The photos belong to the venue, so
-- deleting the account that uploaded one keeps it (delete-account).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('venue-photos', 'venue-photos', true, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

-- The first version's rules, which also covered trade licences.
drop policy if exists "storage: venue files upload into own folder" on storage.objects;
drop policy if exists "storage: venue files delete own" on storage.objects;
drop policy if exists "storage: venue files read own, admins read licences" on storage.objects;

drop policy if exists "storage: venue photos upload by managers and admins" on storage.objects;
create policy "storage: venue photos upload by managers and admins"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'venue-photos'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and ((select public.is_admin()) or (select public.is_venue_manager()))
  );

-- Optional: expire unanswered requests every 15 minutes, so customers hear
-- in good time (without it, they expire when someone next books that
-- ground). Database -> Extensions -> turn on pg_cron, then run this line on
-- its own:
-- select cron.schedule('expire-ground-bookings', '*/15 * * * *', $$select public.expire_stale_ground_bookings()$$);

-- ---------------------------------------------------------------------
-- 14. Ground subscriptions
-- ---------------------------------------------------------------------
-- Each ground pays Kuzu Help every month to be listed for players. A new
-- ground gets its first month free (start_free_trial, from add_venue). After
-- that an admin records each month's payment (record_subscription_payment):
-- one month at a time, never more, and only in the last 7 days of the
-- current period, so nobody pays far ahead. Admins can also give free time
-- of any length (extend_free_period), take back free time not had yet
-- (shorten_free_time), and set each ground's monthly fee.
-- Only admins change subscriptions and billing; a ground's manager reads
-- them (Settings stays theirs: none of this is in the venues update grant).
--
-- Periods follow one another: each starts where the last one ends (or now,
-- once that has passed, so the time in between isn't charged) and ends at a
-- Bhutan midnight. venues.subscription_ends_at is the end of the latest.
-- Once it has passed, players can't find or book the ground
-- (is_listed_venue, venue_directory), and its manager can't add bookings by
-- phone or regular bookings (Postgres error KH402) until the next month is
-- paid. Bookings already made stay as they are, and the manager still sees
-- and answers them.
--
-- The manager is told when a period is added (their free month, free time,
-- a payment) or free time is taken back, 7, 3 and 1 days before it ends, and
-- when it has ended; admins when a payment is recorded, 7, 3 and 1 days
-- before a ground's end, and when it has ended (send_subscription_notices,
-- every hour once pg_cron is on: end of this section). Each notification
-- also reaches their phones once push is set up (section 12). Each payment
-- has an invoice, emailed to the manager (send-invoice, README).

-- A ground's billing history: its free month, free time, and each month paid.
create table if not exists public.venue_subscription_periods (
  id                 uuid primary key default gen_random_uuid(),
  venue_id           uuid not null references public.venues (id) on delete cascade,
  kind               text not null check (kind in ('trial', 'free', 'paid')),
  starts_at          timestamptz not null,
  ends_at            timestamptz not null,
  amount_nu          int check (amount_nu between 1 and 1000000), -- paid ones only
  payment_method     text check (payment_method in ('mbob_transfer', 'mpay_transfer', 'bank_transfer', 'cash', 'other')),
  payment_reference  text check (char_length(payment_reference) <= 60), -- the mBoB / mPay journal number
  note               text check (char_length(note) <= 300),
  created_by         uuid references public.profiles (id) on delete set null, -- null: the database (a free month)
  created_at         timestamptz not null default now(),
  check (ends_at > starts_at),
  check ((kind = 'paid') = (amount_nu is not null and payment_method is not null)),
  check (kind = 'paid' or payment_reference is null)
);
create index if not exists venue_subscription_periods_venue_idx
  on public.venue_subscription_periods (venue_id, ends_at desc);

-- Each month paid has an invoice, emailed to the ground's manager (the
-- send-invoice Edge Function, below): its number, KH-<year>-<00001 on>,
-- when it was last emailed (null: not yet, or emailing isn't set up), and
-- when emailing it was last asked for, so it isn't sent again and again.
alter table public.venue_subscription_periods
  add column if not exists invoice_number text unique,
  add column if not exists invoice_sent_at timestamptz,
  add column if not exists invoice_requested_at timestamptz;
create sequence if not exists public.subscription_invoice_seq;
revoke all on sequence public.subscription_invoice_seq from public, anon, authenticated;

-- The reminders each ground's manager has had, so each goes once for each
-- end: after a payment or free time there's a new end, and they start again.
create table if not exists public.venue_subscription_notices (
  venue_id  uuid not null references public.venues (id) on delete cascade,
  ends_at   timestamptz not null,
  stage     text not null check (stage in ('7_days', '3_days', '1_day', 'ended')),
  sent_at   timestamptz not null default now(),
  primary key (venue_id, ends_at, stage)
);

-- What admins set once for every ground (one row): the monthly fee new
-- grounds get (each ground's own is venues.subscription_fee_nu), and how
-- managers pay Kuzu Help, shown with their subscription.
create table if not exists public.subscription_settings (
  id              boolean primary key default true check (id),
  default_fee_nu  int check (default_fee_nu between 1 and 1000000),
  payment_info    text check (char_length(payment_info) <= 500),
  updated_at      timestamptz not null default now()
);
insert into public.subscription_settings (id) values (true) on conflict (id) do nothing;

alter table public.venue_subscription_periods enable row level security;
alter table public.venue_subscription_notices enable row level security;
alter table public.subscription_settings      enable row level security;

revoke all on public.venue_subscription_periods, public.venue_subscription_notices, public.subscription_settings
  from anon, authenticated;

-- The ground's manager and admins read its billing history; only the
-- functions below add to it.
grant select on public.venue_subscription_periods to authenticated;

drop policy if exists "venue_subscription_periods: the manager and admins read" on public.venue_subscription_periods;
create policy "venue_subscription_periods: the manager and admins read"
  on public.venue_subscription_periods for select to authenticated
  using (public.can_manage_venue(venue_id));

-- Anyone logged in reads how to pay and the fee for new grounds (managers
-- need them); only set_subscription_settings changes them.
grant select on public.subscription_settings to authenticated;

drop policy if exists "subscription_settings: everyone logged in reads" on public.subscription_settings;
create policy "subscription_settings: everyone logged in reads"
  on public.subscription_settings for select to authenticated
  using (true);

-- [start_time] plus [add_months] and [add_days] in Bhutan time, rounded up to
-- the next Bhutan midnight, so a period ends at the end of a day (31 Jan
-- plus a month ends after 28 Feb, or 29). The app works it out the same way
-- (VenueSubscription.periodEnd).
create or replace function public.subscription_period_end(start_time timestamptz, add_months int, add_days int default 0)
returns timestamptz
language sql
stable
set search_path = ''
as $$
  select (case when e = date_trunc('day', e) then e else date_trunc('day', e) + interval '1 day' end)
         at time zone 'Asia/Thimphu'
  from (select (start_time at time zone 'Asia/Thimphu') + make_interval(months => add_months, days => add_days) as e) moved;
$$;

-- Behind start_free_trial, extend_free_period and record_subscription_payment
-- (only they call it): a period of [add_months] and [add_days] for [venue],
-- from where its subscription ends, or from now once that has passed. The
-- trigger below moves the venue's end and tells its manager. Returns its ID.
create or replace function public.add_subscription_period(
  venue uuid,
  period_kind text,
  add_months int,
  add_days int,
  amount int default null,
  method text default null,
  reference text default null,
  period_note text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  current_end timestamptz;
  starts timestamptz;
  period uuid;
begin
  -- Two at once for the same venue wait here, so the second starts where the first ends.
  select v.subscription_ends_at into current_end from public.venues v where v.id = venue for update;
  if not found then
    raise exception 'No venue with this ID' using errcode = 'P0002';
  end if;
  starts := greatest(coalesce(current_end, now()), now());
  insert into public.venue_subscription_periods (
    venue_id, kind, starts_at, ends_at, amount_nu, payment_method, payment_reference, note, created_by
  )
  values (
    venue, period_kind, starts, public.subscription_period_end(starts, add_months, add_days), amount, method,
    left(nullif(trim(reference), ''), 60), left(nullif(trim(period_note), ''), 300), (select auth.uid())
  )
  returning id into period;
  return period;
end;
$$;

-- A new period: the venue is listed until it ends, and its manager is told
-- (with the ground's fee, for what comes after a free month).
create or replace function public.handle_subscription_period_added()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v public.venues;
begin
  update public.venues
  set subscription_ends_at = new.ends_at, subscription_kind = new.kind
  where id = new.venue_id and (subscription_ends_at is null or subscription_ends_at <= new.ends_at);
  select * into v from public.venues where id = new.venue_id;
  perform public.add_notification(v.manager_id, 'subscription_updated',
    jsonb_build_object(
      'venue_id', v.id,
      'venue_name', v.name,
      'kind', new.kind,
      'starts_at', new.starts_at,
      'ends_at', new.ends_at,
      'amount_nu', new.amount_nu,
      'fee_nu', v.subscription_fee_nu,
      'invoice_number', new.invoice_number),
    new.created_by);
  return new;
end;
$$;

drop trigger if exists venue_subscription_periods_added on public.venue_subscription_periods;
create trigger venue_subscription_periods_added
  after insert on public.venue_subscription_periods
  for each row execute function public.handle_subscription_period_added();

-- A month paid gets the next invoice number as it's saved.
create or replace function public.number_subscription_invoice()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.kind = 'paid' and new.invoice_number is null then
    new.invoice_number := 'KH-' || to_char(now() at time zone 'Asia/Thimphu', 'YYYY') || '-'
      || lpad(nextval('public.subscription_invoice_seq')::text, 5, '0');
  end if;
  return new;
end;
$$;

drop trigger if exists venue_subscription_periods_invoice_number on public.venue_subscription_periods;
create trigger venue_subscription_periods_invoice_number
  before insert on public.venue_subscription_periods
  for each row execute function public.number_subscription_invoice();

-- Payments recorded before invoices get their numbers now, oldest first
-- (they aren't emailed: an admin can send one from the ground's page).
do $$
declare
  p record;
begin
  for p in
    select id, created_at from public.venue_subscription_periods
    where kind = 'paid' and invoice_number is null
    order by created_at
  loop
    update public.venue_subscription_periods
    set invoice_number = 'KH-' || to_char(p.created_at at time zone 'Asia/Thimphu', 'YYYY') || '-'
      || lpad(nextval('public.subscription_invoice_seq')::text, 5, '0')
    where id = p.id;
  end loop;
end;
$$;

-- Asks the send-invoice Edge Function to email [period]'s invoice to its
-- ground's manager, as send_push does for pushes (section 12): with the
-- project's address and the shared secret from Vault, once the payment is
-- saved. Without them (README, 'Invoice emails') nothing is sent, and any
-- problem here is only logged, so an email can never stop a payment being
-- recorded. Returns null once it has asked, else what's missing (admins see
-- it in the app: email_subscription_invoice). It returned a boolean at first.
drop function if exists public.request_invoice_email(uuid);
create or replace function public.request_invoice_email(period uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  project_url text;
  push_secret text;
begin
  if not exists (select 1 from pg_catalog.pg_extension where extname = 'pg_net') then
    return 'pg_net is off. Supabase: Database > Extensions > turn on pg_net.';
  end if;
  if pg_catalog.to_regclass('vault.decrypted_secrets') is null then
    return 'Vault is off. Supabase: Database > Extensions > turn on supabase_vault.';
  end if;
  select decrypted_secret into project_url from vault.decrypted_secrets where name = 'kuzu_project_url';
  select decrypted_secret into push_secret from vault.decrypted_secrets where name = 'kuzu_push_secret';
  if project_url is null or push_secret is null then
    return 'Vault has no ' || concat_ws(' or ',
        case when project_url is null then 'kuzu_project_url' end,
        case when push_secret is null then 'kuzu_push_secret' end)
      || ' secret. Add it in the SQL Editor (README: Push notifications, step 4).';
  end if;
  perform net.http_post(
    url := rtrim(project_url, '/') || '/functions/v1/send-invoice',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', push_secret),
    body := jsonb_build_object('period_id', period)
  );
  update public.venue_subscription_periods set invoice_requested_at = now() where id = period;
  return null;
exception when others then
  raise warning 'Invoice email not sent: %', sqlerrm;
  return sqlerrm;
end;
$$;

-- A payment: the other admins are told (the one who recorded it knows),
-- and its invoice goes to the manager by email. The manager's own
-- notification is handle_subscription_period_added's.
create or replace function public.handle_subscription_paid()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v public.venues;
begin
  select * into v from public.venues where id = new.venue_id;
  perform public.add_admin_notification('subscription_paid',
    jsonb_build_object(
      'venue_id', v.id,
      'venue_name', v.name,
      'kind', new.kind,
      'ends_at', new.ends_at,
      'amount_nu', new.amount_nu,
      'payment_method', new.payment_method,
      'invoice_number', new.invoice_number),
    new.created_by);
  perform public.request_invoice_email(new.id);
  return new;
end;
$$;

drop trigger if exists venue_subscription_periods_paid on public.venue_subscription_periods;
create trigger venue_subscription_periods_paid
  after insert on public.venue_subscription_periods
  for each row when (new.kind = 'paid')
  execute function public.handle_subscription_paid();

-- A new ground's free month (add_venue, and grounds from before
-- subscriptions, below). Its fee is the one for new grounds, unless it has one.
create or replace function public.start_free_trial(venue uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.venues
  set subscription_fee_nu = coalesce(subscription_fee_nu, (select s.default_fee_nu from public.subscription_settings s))
  where id = venue;
  perform public.add_subscription_period(venue, 'trial', 1, 0);
end;
$$;

-- Admins give a ground free time, as long as they like: [add_months] and
-- [add_days] (at least a day; at most 24 months and 366 days at once, to
-- catch typing mistakes). [note] is for the record, e.g. why. Returns the
-- period's ID.
create or replace function public.extend_free_period(venue uuid, add_months int, add_days int default 0, note text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() or not public.is_active_profile((select auth.uid())) then
    raise exception 'Only admins change subscriptions' using errcode = '42501';
  end if;
  if add_months is null or add_days is null or add_months not between 0 and 24 or add_days not between 0 and 366
     or add_months + add_days = 0 then
    raise exception 'Free time is at least a day, and at most 24 months and 366 days at once' using errcode = '22023';
  end if;
  return public.add_subscription_period(venue, 'free', add_months, add_days, period_note => note);
end;
$$;

-- Admins take back free time a ground hasn't had yet, e.g. 6 months given
-- that should have been 1: it is listed until the end of [last_day] (a
-- Bhutan date, today or later) instead. Only free time goes (the free trial
-- and free time admins gave), never a month paid for: Postgres error KH410
-- if [last_day] is before the last paid month ends. Free periods that would
-- start after it leave the billing history, and the one it falls in ends
-- then, with [note] (e.g. why) added to its own. The manager is told.
create or replace function public.shorten_free_time(venue uuid, last_day date, note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  current_end timestamptz;
  new_end timestamptz;
  paid_until timestamptz;
  reason text := left(nullif(trim(note), ''), 300);
  shortened public.venues;
begin
  if not public.is_admin() or not public.is_active_profile((select auth.uid())) then
    raise exception 'Only admins change subscriptions' using errcode = '42501';
  end if;
  -- Waits for (and makes wait) periods being added (add_subscription_period).
  select v.subscription_ends_at into current_end from public.venues v where v.id = venue for update;
  if not found then
    raise exception 'No venue with this ID' using errcode = 'P0002';
  end if;
  -- The Bhutan midnight after [last_day], as periods end.
  new_end := (last_day + 1)::timestamp at time zone 'Asia/Thimphu';
  if new_end is null or new_end <= now() then
    raise exception 'The new last day is today or later' using errcode = '22023';
  end if;
  if current_end is null or new_end >= current_end then
    raise exception 'It is listed only until % already', current_end using errcode = '22023';
  end if;
  select max(p.ends_at) into paid_until
  from public.venue_subscription_periods p
  where p.venue_id = venue and p.kind = 'paid';
  if paid_until > new_end then
    raise exception 'Paid until %: months paid for stay', paid_until using errcode = 'KH410';
  end if;

  -- Periods follow one another from now on, so one ends after new_end, and
  -- any after it start there: all free, as nothing paid ends after new_end.
  delete from public.venue_subscription_periods p where p.venue_id = venue and p.starts_at >= new_end;
  update public.venue_subscription_periods p
  set ends_at = new_end, note = nullif(left(concat_ws(' · ', p.note, reason), 300), '')
  where p.venue_id = venue and p.ends_at > new_end;

  update public.venues v
  set subscription_ends_at = new_end,
      subscription_kind = (select p.kind from public.venue_subscription_periods p
                           where p.venue_id = venue order by p.ends_at desc limit 1)
  where v.id = venue
  returning * into shortened;

  perform public.add_notification(shortened.manager_id, 'subscription_shortened',
    jsonb_build_object(
      'venue_id', shortened.id,
      'venue_name', shortened.name,
      'kind', shortened.subscription_kind,
      'ends_at', new_end,
      'fee_nu', shortened.subscription_fee_nu,
      'note', reason),
    (select auth.uid()));
end;
$$;

-- Admins record a ground's payment for its next month: [amount] in Ngultrum,
-- how it was paid ([method]: a payment_method value) and the journal number
-- ([reference]). Always exactly one month: Postgres error KH409 while more
-- than 7 days of the current period are left (record it nearer the end), so
-- no ground pays for more than a month at a time. Returns the period's ID.
create or replace function public.record_subscription_payment(
  venue uuid,
  amount int,
  method text,
  reference text default null,
  note text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  current_end timestamptz;
begin
  if not public.is_admin() or not public.is_active_profile((select auth.uid())) then
    raise exception 'Only admins record payments' using errcode = '42501';
  end if;
  if amount is null or amount not between 1 and 1000000 then
    raise exception 'The amount is 1 to 1,000,000 Ngultrum' using errcode = '22023';
  end if;
  if method is null or method not in ('mbob_transfer', 'mpay_transfer', 'bank_transfer', 'cash', 'other') then
    raise exception 'Say how it was paid' using errcode = '22023';
  end if;
  select v.subscription_ends_at into current_end from public.venues v where v.id = venue for update;
  if not found then
    raise exception 'No venue with this ID' using errcode = 'P0002';
  end if;
  if current_end > now() + interval '7 days' then
    raise exception 'Already paid until %: one month at a time, in the last 7 days', current_end using errcode = 'KH409';
  end if;
  return public.add_subscription_period(venue, 'paid', 1, 0, amount, method, reference, note);
end;
$$;

-- Admins set a ground's monthly fee; null: none set yet. Its manager sees it
-- with their subscription, and in their reminders.
create or replace function public.set_subscription_fee(venue uuid, fee int)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() or not public.is_active_profile((select auth.uid())) then
    raise exception 'Only admins change subscriptions' using errcode = '42501';
  end if;
  if fee is not null and fee not between 1 and 1000000 then
    raise exception 'The fee is 1 to 1,000,000 Ngultrum' using errcode = '22023';
  end if;
  update public.venues set subscription_fee_nu = fee where id = venue;
  if not found then
    raise exception 'No venue with this ID' using errcode = 'P0002';
  end if;
end;
$$;

-- Admins: the monthly fee new grounds get ([fee], null: none), and how
-- managers pay ([how_to_pay], blank: not said).
create or replace function public.set_subscription_settings(fee int, how_to_pay text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() or not public.is_active_profile((select auth.uid())) then
    raise exception 'Only admins change billing settings' using errcode = '42501';
  end if;
  if fee is not null and fee not between 1 and 1000000 then
    raise exception 'The fee is 1 to 1,000,000 Ngultrum' using errcode = '22023';
  end if;
  update public.subscription_settings
  set default_fee_nu = fee, payment_info = left(nullif(trim(how_to_pay), ''), 500), updated_at = now()
  where id;
end;
$$;

-- Admins: email a payment's invoice to its ground's manager (again), e.g.
-- one they lost, or one recorded before emailing was set up. Postgres error
-- KH503 when emailing isn't set up, saying what's missing (README, 'Invoice
-- emails'), and KH429 within 10 minutes of the last time it was asked for or
-- sent, however often it's tapped. Returns true once it has asked.
create or replace function public.email_subscription_invoice(period uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  problem text;
  last_asked timestamptz;
begin
  if not public.is_admin() or not public.is_active_profile((select auth.uid())) then
    raise exception 'Only admins email invoices' using errcode = '42501';
  end if;
  if not exists (select 1 from public.venue_subscription_periods p where p.id = period and p.kind = 'paid') then
    raise exception 'No payment with this ID' using errcode = 'P0002';
  end if;
  -- Locked, so two requests at the same moment can't both send it.
  select greatest(p.invoice_requested_at, p.invoice_sent_at) into last_asked
  from public.venue_subscription_periods p where p.id = period for update;
  if last_asked > now() - interval '10 minutes' then
    raise exception 'This invoice was emailed less than 10 minutes ago' using errcode = 'KH429';
  end if;
  problem := public.request_invoice_email(period);
  if problem is not null then
    raise exception 'Invoice emails aren''t set up yet: %', problem using errcode = 'KH503';
  end if;
  return true;
end;
$$;

-- Reminders: each ground's manager 7, 3 and 1 days before its subscription
-- ends, to pay, and admins too, to collect it ('subscription_due'); once it
-- has ended, the manager and admins again. Each once for each end. Grounds that ended more than 7 days ago are left alone (e.g. the
-- first time this runs). Returns how many were sent. Every hour once pg_cron
-- is on (below).
create or replace function public.send_subscription_notices()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v record;
  reached text;
  details jsonb;
  sent int := 0;
begin
  for v in
    select id, name, manager_id, subscription_ends_at, subscription_kind, subscription_fee_nu
    from public.venues
    where subscription_ends_at between now() - interval '7 days' and now() + interval '7 days'
  loop
    reached := case
      when v.subscription_ends_at <= now() then 'ended'
      when v.subscription_ends_at <= now() + interval '1 day' then '1_day'
      when v.subscription_ends_at <= now() + interval '3 days' then '3_days'
      else '7_days'
    end;
    insert into public.venue_subscription_notices (venue_id, ends_at, stage)
    values (v.id, v.subscription_ends_at, reached)
    on conflict do nothing;
    continue when not found; -- already sent
    details := jsonb_build_object(
      'venue_id', v.id,
      'venue_name', v.name,
      'kind', v.subscription_kind,
      'ends_at', v.subscription_ends_at,
      'fee_nu', v.subscription_fee_nu);
    if reached = 'ended' then
      perform public.add_notification(v.manager_id, 'subscription_ended', details);
      perform public.add_admin_notification('subscription_lapsed', details);
    else
      perform public.add_notification(v.manager_id, 'subscription_ending', details);
      perform public.add_admin_notification('subscription_due', details);
    end if;
    sent := sent + 1;
  end loop;
  return sent;
end;
$$;

revoke execute on function
  public.subscription_period_end(timestamptz, int, int),
  public.add_subscription_period(uuid, text, int, int, int, text, text, text),
  public.handle_subscription_period_added(),
  public.number_subscription_invoice(),
  public.request_invoice_email(uuid),
  public.handle_subscription_paid(),
  public.start_free_trial(uuid),
  public.send_subscription_notices()
  from public, anon, authenticated;
revoke execute on function
  public.extend_free_period(uuid, int, int, text),
  public.shorten_free_time(uuid, date, text),
  public.record_subscription_payment(uuid, int, text, text, text),
  public.set_subscription_fee(uuid, int),
  public.set_subscription_settings(int, text),
  public.email_subscription_invoice(uuid)
  from public, anon;
grant execute on function
  public.extend_free_period(uuid, int, int, text),
  public.shorten_free_time(uuid, date, text),
  public.record_subscription_payment(uuid, int, text, text, text),
  public.set_subscription_fee(uuid, int),
  public.set_subscription_settings(int, text),
  public.email_subscription_invoice(uuid)
  to authenticated;

-- Grounds registered before subscriptions start their free month now, and
-- their managers are told. Running this again changes nothing. Not those
-- without a manager yet: theirs starts with the manager (set_venue_manager).
do $$
declare
  venue uuid;
begin
  for venue in
    select x.id from public.venues x
    where x.subscription_ends_at is null and x.manager_id is not null
      and not exists (select 1 from public.venue_subscription_periods p where p.venue_id = x.id)
  loop
    perform public.start_free_trial(venue);
  end loop;
end;
$$;

-- Reminders go out every hour once pg_cron is on: Database -> Extensions ->
-- turn on pg_cron, then run this file again. Without it, managers still see
-- how long they have left on their home screen, but aren't reminded.
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('subscription-notices', '0 * * * *', 'select public.send_subscription_notices()');
  end if;
end;
$$;

-- ---------------------------------------------------------------------
-- 15. Income: the money a ground has collected
-- ---------------------------------------------------------------------
-- The Income page of a ground's manager (and admins): what the venue
-- collected each day, which the app adds up into a day, a week, a month or
-- a year. A booking counts at its price, on the Bhutan day it's played:
--   collected:    marked paid (set_booking_paid), and not rejected or
--                 cancelled since
--   not paid yet: confirmed or played, and not marked paid
-- (GroundBooking.isCollected and isOwed in the app.) Blocked time has no
-- price, and regular bookings no booking to mark paid, so neither counts.

-- Each Bhutan day from first_day to last_day (up to a year) with money
-- collected or still to collect at the venue. Nothing for anyone but its
-- manager and admins.
create or replace function public.venue_income(venue uuid, first_day date, last_day date)
returns table (day date, collected_nu bigint, paid_count int, unpaid_nu bigint, unpaid_count int)
language sql
stable
security definer
set search_path = ''
as $$
  select (b.starts_at at time zone 'Asia/Thimphu')::date,
         coalesce(sum(b.price_nu) filter (where b.payment_status = 'paid'), 0),
         (count(*) filter (where b.payment_status = 'paid'))::int,
         coalesce(sum(b.price_nu) filter (where b.payment_status <> 'paid'), 0),
         (count(*) filter (where b.payment_status <> 'paid'))::int
  from public.ground_bookings b
  join public.grounds g on g.id = b.ground_id
  where g.venue_id = venue
    and public.can_manage_venue(venue)
    and last_day - first_day between 0 and 366
    and b.kind in ('customer', 'phone')
    and ((b.payment_status = 'paid' and b.status not in ('rejected', 'cancelled'))
         or b.status in ('confirmed', 'completed'))
    and b.starts_at >= first_day::timestamp at time zone 'Asia/Thimphu'
    and b.starts_at < (last_day + 1)::timestamp at time zone 'Asia/Thimphu'
  group by 1
  order by 1;
$$;

revoke execute on function public.venue_income(uuid, date, date) from public, anon;
grant execute on function public.venue_income(uuid, date, date) to authenticated;

-- ---------------------------------------------------------------------
-- 16. Tournaments
-- ---------------------------------------------------------------------
-- A ground's manager (and admins) runs football and futsal tournaments at
-- their grounds, from start to finish:
--   setting up:  the tournament, the grounds its matches are played on
--                (tournament_pitches), its fees, terms, rules and documents
--                (save_tournament, 16d)
--   publishing:  set_tournament_status: its page is then public, like the
--                grounds, for visitors too, until it's over: once it has
--                finished, been cancelled or had its last day, only the
--                people involved see it (can_see_tournament, 16b).
--                Registration opens and closes by itself on the dates set
--                (until the first day, if no date).
--   teams:       players register a team from its page and accept its terms
--                (save_team); the manager approves, waitlists or rejects
--                each one (set_team_status), adds teams by hand, and records
--                what each team pays (record_team_payment). A team whose fee
--                must be paid first is confirmed once it has paid.
--   groups:      save_groups, after a draw the app makes (with seeding)
--   fixtures:    the app plans them (lib/features/tournaments/logic) around
--                the times its grounds are booked already
--                (tournament_busy_times); save_fixtures saves them and blocks
--                that time on the grounds, so players can't book it.
--                update_match and swap_matches move matches later.
--   results:     save_match_result: the score, extra time, penalties, scorers
--                and cards. The app works out the tables (with tiebreakers),
--                suspensions and who goes through to the knockouts, and fills
--                those in with the result.
--   winners:     save_awards, then set_tournament_status 'completed'
--   and:         officials, announcements, documents, and the next season
--                of a tournament played every year (start_next_season)
-- Players run tournaments too, at any listed ground: saving one asks the
-- ground's manager for the ground on its days and times (16a). The manager
-- agrees, which holds that time on the ground, or declines
-- (answer_ground_request); once they agree, the player publishes it and
-- runs it from start to finish, just as above.
-- Teams hear about each step: in the bell and by push (the player who
-- registered the team), and by email to the captain once tournament emails
-- are set up (README, 'Tournament emails'). Times are Bhutan time.
-- Only the functions in 16d change any of it.

-- 16a. Tables.

-- [venue_id]: the venue whose manager runs it. Seasons of a tournament
-- played every year share [series_id], the first season's id (null: a
-- one-off so far). A match lasts two halves and half-time; a knockout match
-- that ends level goes to extra time ([extra_time_minutes] each half; 0:
-- straight to penalties). The day's matches are played between
-- [day_start_minute] and [day_end_minute] (minutes after midnight).
create table if not exists public.tournaments (
  id                      uuid primary key default gen_random_uuid(),
  venue_id                uuid not null references public.venues (id) on delete cascade,
  series_id               uuid,
  season                  text check (char_length(season) <= 20),
  is_recurring            boolean not null default false,
  name                    text not null check (char_length(trim(name)) between 2 and 80),
  sport                   text not null default 'football' check (sport in ('football', 'futsal')),
  description             text check (char_length(description) <= 2000),
  banner_url              text,                          -- public tournament-files bucket
  logo_url                text,
  status                  text not null default 'draft'
                          check (status in ('draft', 'published', 'completed', 'cancelled')),
  format                  text not null default 'groups_knockout'
                          check (format in ('groups_knockout', 'league', 'knockout')),
  starts_on               date not null,
  ends_on                 date not null,
  day_start_minute        smallint not null default 540 check (day_start_minute between 0 and 1439),
  day_end_minute          smallint not null default 1080 check (day_end_minute between 1 and 1440),
  half_minutes            smallint not null default 20 check (half_minutes between 5 and 60),
  half_time_minutes       smallint not null default 5 check (half_time_minutes between 0 and 30),
  break_minutes           smallint not null default 10 check (break_minutes between 0 and 120),
  rest_minutes            smallint not null default 60 check (rest_minutes between 0 and 1440),
  extra_time_minutes      smallint not null default 0 check (extra_time_minutes between 0 and 30),
  max_teams               smallint not null default 16 check (max_teams between 2 and 64),
  squad_min               smallint not null default 5 check (squad_min between 1 and 40),
  squad_max               smallint not null default 15 check (squad_max between 1 and 40),
  group_count             smallint not null default 4 check (group_count between 1 and 16),
  advance_per_group       smallint not null default 2 check (advance_per_group between 1 and 8),
  league_rounds           smallint not null default 1 check (league_rounds in (1, 2)),
  third_place_match       boolean not null default false,
  registration_opens_at   timestamptz,                   -- null: as soon as it's published
  registration_closes_at  timestamptz,                   -- null: when the first day starts
  entry_fee_nu            int not null default 0 check (entry_fee_nu between 0 and 1000000),
  fee_required            boolean not null default false, -- true: a team is confirmed once it has paid
  payment_info            text check (char_length(payment_info) <= 300),
  terms                   text check (char_length(terms) <= 5000),
  rules                   text check (char_length(rules) <= 5000),
  yellow_card_limit       smallint not null default 2 check (yellow_card_limit between 0 and 10), -- yellows for a one-match ban; 0: none
  red_card_ban            smallint not null default 1 check (red_card_ban between 0 and 10),      -- matches missed after a red card
  fixtures_published_at   timestamptz,
  created_by              uuid references public.profiles (id) on delete set null,
  created_at              timestamptz not null default now(),
  updated_at              timestamptz not null default now(),
  check (ends_on >= starts_on and ends_on - starts_on <= 60),
  check (day_end_minute > day_start_minute),
  check (squad_max >= squad_min),
  check (registration_closes_at > registration_opens_at)
);
create index if not exists tournaments_venue_idx on public.tournaments (venue_id, starts_on desc);
create index if not exists tournaments_series_idx on public.tournaments (series_id);
create index if not exists tournaments_public_idx on public.tournaments (starts_on desc) where status <> 'draft';

drop trigger if exists tournaments_updated_at on public.tournaments;
create trigger tournaments_updated_at before update on public.tournaments
  for each row execute function public.set_updated_at();

-- A tournament a player runs ([organizer_id]; null: the ground's manager
-- runs it) at any listed ground, once the ground's manager lets them have
-- it: their request for the ground ([ground_request]) is 'pending' until
-- the manager answers (answer_ground_request, 16d), 'approved' or
-- 'declined'. The player's name and mobile are on its page, for teams and
-- the manager to call. Should the player's account go, the ground's
-- manager runs it.
alter table public.tournaments
  add column if not exists organizer_id     uuid references public.profiles (id) on delete set null,
  add column if not exists organizer_name   text check (char_length(organizer_name) <= 100),
  add column if not exists organizer_phone  text check (organizer_phone ~ '^\+[0-9]{8,15}$'),
  add column if not exists ground_request   text check (ground_request in ('pending', 'approved', 'declined'));
create index if not exists tournaments_organizer_idx on public.tournaments (organizer_id) where organizer_id is not null;

-- What the player and the ground's manager say about the request: the
-- player's [message], and the manager's answer, [note] (why, when they
-- decline) and [price_nu] (what the ground costs, if they say). Only the
-- two of them and admins read it.
create table if not exists public.tournament_ground_requests (
  tournament_id  uuid primary key references public.tournaments (id) on delete cascade,
  message        text check (char_length(message) <= 500),
  note           text check (char_length(note) <= 500),
  price_nu       int check (price_nu between 0 and 10000000),
  asked_at       timestamptz not null default now(),
  answered_at    timestamptz
);

-- The grounds its matches are played on: grounds its manager runs.
create table if not exists public.tournament_pitches (
  tournament_id  uuid not null references public.tournaments (id) on delete cascade,
  ground_id      uuid not null references public.grounds (id) on delete cascade,
  position       smallint not null default 0,
  primary key (tournament_id, ground_id)
);

-- Fees besides the entry fee: every team pays those that aren't [optional];
-- a team chooses the optional ones (tournament_team_fees).
create table if not exists public.tournament_fees (
  id             uuid primary key default gen_random_uuid(),
  tournament_id  uuid not null references public.tournaments (id) on delete cascade,
  name           text not null check (char_length(trim(name)) between 1 and 60),
  amount_nu      int not null check (amount_nu between 1 and 1000000),
  optional       boolean not null default false,
  position       smallint not null default 0
);
create index if not exists tournament_fees_tournament_idx on public.tournament_fees (tournament_id);

create table if not exists public.tournament_groups (
  id             uuid primary key default gen_random_uuid(),
  tournament_id  uuid not null references public.tournaments (id) on delete cascade,
  name           text not null check (char_length(trim(name)) between 1 and 20),
  position       smallint not null default 0
);
create index if not exists tournament_groups_tournament_idx on public.tournament_groups (tournament_id);

-- A team: registered by a player ([registered_by]), or added by the
-- manager (null). [fee_due_nu] (the entry fee and the team's other fees)
-- and [paid_nu] (its payments) are kept up to date by refresh_team_money.
create table if not exists public.tournament_teams (
  id                 uuid primary key default gen_random_uuid(),
  tournament_id      uuid not null references public.tournaments (id) on delete cascade,
  name               text not null check (char_length(trim(name)) between 2 and 60),
  logo_url           text,
  captain_name       text not null check (char_length(trim(captain_name)) between 1 and 100),
  captain_phone      text check (captain_phone ~ '^\+[0-9]{8,15}$'),
  captain_email      text check (char_length(captain_email) <= 200),
  registered_by      uuid references public.profiles (id) on delete set null,
  status             text not null default 'pending'
                     check (status in ('pending', 'approved', 'waitlisted', 'rejected', 'withdrawn')),
  status_note        text check (char_length(status_note) <= 500), -- the manager's message to the team
  seed               smallint check (seed between 1 and 64),
  group_id           uuid references public.tournament_groups (id) on delete set null,
  accepted_terms_at  timestamptz,
  payment_reference  text check (char_length(payment_reference) <= 60), -- the journal number the team gave
  fee_due_nu         int not null default 0,
  paid_nu            int not null default 0,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);
create index if not exists tournament_teams_tournament_idx on public.tournament_teams (tournament_id, created_at);
create index if not exists tournament_teams_registered_by_idx on public.tournament_teams (registered_by);
create unique index if not exists tournament_teams_name_key
  on public.tournament_teams (tournament_id, lower(trim(name))) where status not in ('rejected', 'withdrawn');

drop trigger if exists tournament_teams_updated_at on public.tournament_teams;
create trigger tournament_teams_updated_at before update on public.tournament_teams
  for each row execute function public.set_updated_at();

create table if not exists public.tournament_team_fees (
  team_id  uuid not null references public.tournament_teams (id) on delete cascade,
  fee_id   uuid not null references public.tournament_fees (id) on delete cascade,
  primary key (team_id, fee_id)
);

create table if not exists public.tournament_players (
  id             uuid primary key default gen_random_uuid(),
  team_id        uuid not null references public.tournament_teams (id) on delete cascade,
  name           text not null check (char_length(trim(name)) between 1 and 80),
  shirt_number   smallint check (shirt_number between 0 and 99),
  is_goalkeeper  boolean not null default false,
  position       smallint not null default 0
);
create index if not exists tournament_players_team_idx on public.tournament_players (team_id, position);

-- What a team paid, recorded by the manager. [method] is a BillingMethod.
create table if not exists public.tournament_payments (
  id           uuid primary key default gen_random_uuid(),
  team_id      uuid not null references public.tournament_teams (id) on delete cascade,
  amount_nu    int not null check (amount_nu between 1 and 1000000),
  method       text not null check (method in ('mbob_transfer', 'mpay_transfer', 'bank_transfer', 'cash', 'other')),
  reference    text check (char_length(reference) <= 60),
  note         text check (char_length(note) <= 300),
  recorded_by  uuid references public.profiles (id) on delete set null,
  created_at   timestamptz not null default now()
);
create index if not exists tournament_payments_team_idx on public.tournament_payments (team_id, created_at);

-- A match. Group and league matches have their teams from the start;
-- knockout ones say where theirs come from until they're known
-- ([home_source], [away_source]): 'group:<group id>:<place>', or
-- 'winner:<match number>' / 'loser:<match number>'. No time
-- ([starts_at] null): not scheduled (postponed). Two matches can't be on
-- one ground at once, in any tournament.
create table if not exists public.tournament_matches (
  id              uuid primary key default gen_random_uuid(),
  tournament_id   uuid not null references public.tournaments (id) on delete cascade,
  number          smallint not null check (number between 1 and 999),
  stage           text not null check (stage in ('group', 'league', 'knockout', 'third_place')),
  round           smallint not null default 1 check (round between 1 and 99),
  group_id        uuid references public.tournament_groups (id) on delete set null,
  home_team_id    uuid references public.tournament_teams (id) on delete set null,
  away_team_id    uuid references public.tournament_teams (id) on delete set null,
  home_source     text check (char_length(home_source) <= 80),
  away_source     text check (char_length(away_source) <= 80),
  ground_id       uuid references public.grounds (id) on delete set null,
  starts_at       timestamptz,
  ends_at         timestamptz,
  status          text not null default 'scheduled' check (status in ('scheduled', 'completed', 'postponed')),
  home_score      smallint check (home_score between 0 and 99),
  away_score      smallint check (away_score between 0 and 99),
  extra_time      boolean not null default false,
  home_penalties  smallint check (home_penalties between 0 and 99),
  away_penalties  smallint check (away_penalties between 0 and 99),
  notes           text check (char_length(notes) <= 500),
  updated_at      timestamptz not null default now(),
  unique (tournament_id, number),
  check ((starts_at is null) = (ends_at is null)),
  check (ends_at > starts_at),
  check (home_team_id <> away_team_id),
  constraint tournament_matches_no_overlap exclude using gist (
    ground_id with =,
    tstzrange(starts_at, ends_at, '[)') with &&
  ) where (ground_id is not null and starts_at is not null)
);
create index if not exists tournament_matches_tournament_idx on public.tournament_matches (tournament_id, starts_at);
create index if not exists tournament_matches_home_idx on public.tournament_matches (home_team_id);
create index if not exists tournament_matches_away_idx on public.tournament_matches (away_team_id);

-- Goals and cards. [team_id] is the player's own team, also for an own goal
-- (which counts for the other team). A second yellow sends a player off.
create table if not exists public.tournament_match_events (
  id             uuid primary key default gen_random_uuid(),
  match_id       uuid not null references public.tournament_matches (id) on delete cascade,
  tournament_id  uuid not null references public.tournaments (id) on delete cascade,
  team_id        uuid not null references public.tournament_teams (id) on delete cascade,
  player_id      uuid references public.tournament_players (id) on delete set null,
  player_name    text not null default '' check (char_length(player_name) <= 80),
  kind           text not null check (kind in ('goal', 'penalty_goal', 'own_goal', 'yellow', 'second_yellow', 'red')),
  minute         smallint check (minute between 0 and 150),
  created_at     timestamptz not null default now()
);
create index if not exists tournament_match_events_match_idx on public.tournament_match_events (match_id);
create index if not exists tournament_match_events_tournament_idx on public.tournament_match_events (tournament_id);

-- Referees and other officials. Everyone sees their names and roles; only
-- the manager sees their phone numbers (get_tournament_officials).
create table if not exists public.tournament_officials (
  id             uuid primary key default gen_random_uuid(),
  tournament_id  uuid not null references public.tournaments (id) on delete cascade,
  name           text not null check (char_length(trim(name)) between 1 and 80),
  phone          text check (phone ~ '^\+[0-9]{8,15}$'),
  role           text not null default 'referee'
                 check (role in ('referee', 'assistant_referee', 'fourth_official', 'match_commissioner', 'other')),
  created_at     timestamptz not null default now()
);
create index if not exists tournament_officials_tournament_idx on public.tournament_officials (tournament_id);

create table if not exists public.tournament_match_officials (
  match_id       uuid not null references public.tournament_matches (id) on delete cascade,
  official_id    uuid not null references public.tournament_officials (id) on delete cascade,
  tournament_id  uuid not null references public.tournaments (id) on delete cascade,
  primary key (match_id, official_id)
);

-- Winners and individual awards, as the manager declares them. 'other' has
-- its own [title].
create table if not exists public.tournament_awards (
  id             uuid primary key default gen_random_uuid(),
  tournament_id  uuid not null references public.tournaments (id) on delete cascade,
  kind           text not null check (kind in ('champion', 'runner_up', 'third_place', 'top_scorer', 'best_player',
                                                'best_goalkeeper', 'fair_play', 'other')),
  title          text check (char_length(title) <= 60),
  team_id        uuid references public.tournament_teams (id) on delete set null,
  player_id      uuid references public.tournament_players (id) on delete set null,
  player_name    text check (char_length(player_name) <= 80),
  note           text check (char_length(note) <= 200),
  position       smallint not null default 0
);
create index if not exists tournament_awards_tournament_idx on public.tournament_awards (tournament_id);

create table if not exists public.tournament_announcements (
  id             uuid primary key default gen_random_uuid(),
  tournament_id  uuid not null references public.tournaments (id) on delete cascade,
  title          text not null check (char_length(trim(title)) between 1 and 100),
  body           text check (char_length(body) <= 2000),
  created_by     uuid references public.profiles (id) on delete set null,
  created_at     timestamptz not null default now()
);
create index if not exists tournament_announcements_tournament_idx
  on public.tournament_announcements (tournament_id, created_at desc);

-- Rules and other documents: a PDF or photo in tournament-files, or a link.
create table if not exists public.tournament_documents (
  id             uuid primary key default gen_random_uuid(),
  tournament_id  uuid not null references public.tournaments (id) on delete cascade,
  title          text not null check (char_length(trim(title)) between 1 and 100),
  url            text not null check (url ~ '^https://' and char_length(url) <= 2000),
  file_type      text not null default 'pdf' check (file_type in ('pdf', 'image', 'link')),
  created_at     timestamptz not null default now()
);
create index if not exists tournament_documents_tournament_idx on public.tournament_documents (tournament_id);

-- The time a tournament's matches block on its grounds (section 13's
-- 'owner_block' bookings), so players can't book it: made again by
-- sync_tournament_blocks whenever matches move.
alter table public.ground_bookings
  add column if not exists tournament_id uuid references public.tournaments (id) on delete cascade;
create index if not exists ground_bookings_tournament_idx
  on public.ground_bookings (tournament_id) where tournament_id is not null;

-- 16b. Helpers for the rules and functions below.

-- Whoever runs the tournament: the player who organizes it, or (when no
-- player does) its ground's manager; or an admin. The ground's manager
-- doesn't run a player's tournament: they answer its request for the
-- ground (answer_ground_request).
create or replace function public.can_manage_tournament(tournament uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.is_admin()
      or exists (
        select 1 from public.tournaments t join public.venues v on v.id = t.venue_id
        where t.id = tournament
          and (t.organizer_id = (select auth.uid())
               or (t.organizer_id is null and v.manager_id = (select auth.uid())))
      );
$$;

-- Public, for everyone (visitors too): published, and its last day (in
-- Bhutan) hasn't passed. Once it has finished, been cancelled or had its
-- last day, it's hidden from the public (the app's Tournament.isPast).
create or replace function public.tournament_is_public(t_status text, last_day date)
returns boolean
language sql
stable
set search_path = ''
as $$
  select t_status = 'published' and last_day >= (now() at time zone 'Asia/Thimphu')::date;
$$;

-- Everyone sees a tournament while it's public (tournament_is_public). Once
-- it's over, only the people involved still see it, with its results and
-- winners: whoever runs it, its ground's manager, admins, and the players
-- who registered a team in it. Whoever runs it, its ground's manager (a
-- player's request for their ground) and admins see it as a draft too.
create or replace function public.can_see_tournament(tournament uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
           select 1 from public.tournaments t
           where t.id = tournament
             and (public.tournament_is_public(t.status, t.ends_on)
                  or public.can_manage_venue(t.venue_id)
                  or (t.status <> 'draft' and exists (
                        select 1 from public.tournament_teams tt
                        where tt.tournament_id = t.id and tt.registered_by = (select auth.uid()))))
         )
      or public.can_manage_tournament(tournament);
$$;

-- A player's tournament, and the caller manages its ground (or is an
-- admin): they answer its request for the ground.
create or replace function public.is_tournament_ground_manager(tournament uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.tournaments
    where id = tournament and organizer_id is not null and public.can_manage_venue(venue_id)
  );
$$;

-- The player who registered the team.
create or replace function public.is_team_registrant(team uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.tournament_teams where id = team and registered_by = (select auth.uid())
  );
$$;

create or replace function public.can_manage_team(team uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.can_manage_tournament((select tournament_id from public.tournament_teams where id = team));
$$;

-- In the tournament: approved, and paid if its fee must be paid first.
create or replace function public.team_is_confirmed(team uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.tournament_teams tt join public.tournaments t on t.id = tt.tournament_id
    where tt.id = team and tt.status = 'approved' and (not t.fee_required or tt.paid_nu >= tt.fee_due_nu)
  );
$$;

-- A team's squad: whoever sees the tournament (can_see_tournament) sees
-- confirmed teams' (and those already in a match); the team and the
-- manager, any.
create or replace function public.can_see_team(team uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
           select 1 from public.tournament_teams tt
           where tt.id = team and public.can_see_tournament(tt.tournament_id)
             and (public.team_is_confirmed(tt.id)
                  or exists (select 1 from public.tournament_matches m
                             where tt.id in (m.home_team_id, m.away_team_id)))
         )
      or public.is_team_registrant(team)
      or public.can_manage_team(team);
$$;

-- Teams can register (or change their entry) now: it's published, and
-- it's between the opening and closing dates (until the first day starts,
-- if there's no closing date).
create or replace function public.tournament_registration_open(t public.tournaments)
returns boolean
language sql
stable
set search_path = ''
as $$
  select t.status = 'published'
     and (t.registration_opens_at is null or t.registration_opens_at <= now())
     and now() < coalesce(t.registration_closes_at, t.starts_on::timestamp at time zone 'Asia/Thimphu');
$$;

-- Each team's fees due (the entry fee, the fees every team pays, and the
-- optional ones it chose) and what it has paid: one team, or every team
-- of the tournament.
create or replace function public.refresh_team_money(tournament uuid, team uuid default null)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.tournament_teams tt
  set fee_due_nu = t.entry_fee_nu + coalesce((
        select sum(f.amount_nu) from public.tournament_fees f
        where f.tournament_id = tt.tournament_id
          and (not f.optional
               or exists (select 1 from public.tournament_team_fees x where x.team_id = tt.id and x.fee_id = f.id))
      ), 0),
      paid_nu = coalesce((select sum(p.amount_nu) from public.tournament_payments p where p.team_id = tt.id), 0)
  from public.tournaments t
  where t.id = tt.tournament_id
    and tt.tournament_id = refresh_team_money.tournament
    and (refresh_team_money.team is null or tt.id = refresh_team_money.team);
$$;

-- What every tournament notification says it's about, with [extra].
create or replace function public.tournament_notice(tournament uuid, extra jsonb default '{}')
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object('tournament_id', t.id, 'tournament_name', t.name) || coalesce(extra, '{}')
  from public.tournaments t where t.id = tournament;
$$;

-- A match's notifications: its number, teams, ground, time and score.
create or replace function public.match_notice(m public.tournament_matches)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select public.tournament_notice(m.tournament_id, jsonb_build_object(
    'match_id', m.id,
    'match_number', m.number,
    'starts_at', m.starts_at,
    'status', m.status,
    'ground_name', (select g.name from public.grounds g where g.id = m.ground_id),
    'home_name', (select x.name from public.tournament_teams x where x.id = m.home_team_id),
    'away_name', (select x.name from public.tournament_teams x where x.id = m.away_team_id),
    'home_score', m.home_score,
    'away_score', m.away_score,
    'home_penalties', m.home_penalties,
    'away_penalties', m.away_penalties));
$$;

-- Asks the send-tournament-email Edge Function to email [team]'s captain
-- about [kind] (a notification type), as request_invoice_email does for
-- invoices (section 14). Without the setup (README, 'Tournament emails')
-- nothing is sent, and a problem here is only logged, so an email can
-- never stop what the manager is doing. Returns null once it has asked,
-- else why it didn't.
create or replace function public.request_tournament_email(team uuid, kind text, details jsonb default '{}')
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  project_url text;
  push_secret text;
begin
  if not exists (select 1 from public.tournament_teams where id = team and coalesce(captain_email, '') <> '') then
    return 'The team has no email';
  end if;
  if not exists (select 1 from pg_catalog.pg_extension where extname = 'pg_net')
     or pg_catalog.to_regclass('vault.decrypted_secrets') is null then
    return 'pg_net or Vault is off';
  end if;
  select decrypted_secret into project_url from vault.decrypted_secrets where name = 'kuzu_project_url';
  select decrypted_secret into push_secret from vault.decrypted_secrets where name = 'kuzu_push_secret';
  if project_url is null or push_secret is null then
    return 'Vault has no kuzu_project_url or kuzu_push_secret';
  end if;
  perform net.http_post(
    url := rtrim(project_url, '/') || '/functions/v1/send-tournament-email',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', push_secret),
    body := jsonb_build_object('team_id', team, 'kind', kind, 'data', coalesce(details, '{}'))
  );
  return null;
exception when others then
  raise warning 'Tournament email not sent: %', sqlerrm;
  return sqlerrm;
end;
$$;

-- A team's news: to the player who registered it (unless they did it
-- themselves), and with [email] to its captain's email.
create or replace function public.notify_team(team uuid, kind text, details jsonb, actor uuid default null,
                                              email boolean default true)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  tt public.tournament_teams;
begin
  select * into tt from public.tournament_teams where id = team;
  if not found then
    return;
  end if;
  if tt.registered_by is distinct from actor then
    perform public.add_notification(tt.registered_by, kind,
      details || jsonb_build_object('team_id', tt.id, 'team_name', tt.name), actor);
  end if;
  if email then
    perform public.request_tournament_email(team, kind, details);
  end if;
end;
$$;

-- The same news to every team of the tournament with one of [statuses].
create or replace function public.notify_tournament_teams(tournament uuid, kind text, details jsonb, actor uuid,
                                                          statuses text[] default array['approved'],
                                                          email boolean default true)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  team uuid;
begin
  for team in
    select id from public.tournament_teams
    where tournament_id = notify_tournament_teams.tournament and status = any(statuses)
  loop
    perform public.notify_team(team, kind, details, actor, email);
  end loop;
end;
$$;

-- Whoever runs the tournament (the player who organizes it, or the
-- ground's manager), unless they did it themselves.
create or replace function public.notify_tournament_manager(tournament uuid, kind text, details jsonb, actor uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  select public.add_notification(coalesce(t.organizer_id, v.manager_id), kind, details, actor)
  from public.tournaments t join public.venues v on v.id = t.venue_id
  where t.id = tournament and coalesce(t.organizer_id, v.manager_id) is distinct from actor;
$$;

-- A player's request for the ground, to its manager ([kind]: a request
-- ('tournament_ground_request'), or 'tournament_ground_withdrawn'), with
-- the days and who asks.
create or replace function public.notify_ground_manager(tournament uuid, kind text, actor uuid, extra jsonb default '{}')
returns void
language sql
security definer
set search_path = ''
as $$
  select public.add_notification(v.manager_id, kind, public.tournament_notice(t.id, jsonb_build_object(
           'venue_id', v.id,
           'venue_name', v.name,
           'organizer_name', t.organizer_name,
           'starts_on', t.starts_on,
           'ends_on', t.ends_on) || coalesce(extra, '{}')), actor)
  from public.tournaments t join public.venues v on v.id = t.venue_id
  where t.id = tournament and t.organizer_id is not null and v.manager_id is distinct from actor;
$$;

-- The time a player's tournament has on its grounds once the ground's
-- manager agrees: every one of its days, from its first kick-off to its
-- last whistle, in whole hours as bookings are (9:30 am to 5:15 pm holds 9
-- am to 6 pm), on each of its grounds.
create or replace function public.tournament_ground_times(t public.tournaments)
returns table (ground_id uuid, span tstzrange)
language sql
stable
set search_path = ''
as $$
  select p.ground_id,
         tstzrange((d.day + make_interval(hours => t.day_start_minute / 60)) at time zone 'Asia/Thimphu',
                   (d.day + make_interval(hours => (t.day_end_minute + 59) / 60)) at time zone 'Asia/Thimphu',
                   '[)')
  from public.tournament_pitches p
  cross join generate_series(t.starts_on::timestamp, t.ends_on::timestamp, interval '1 day') d(day)
  where p.tournament_id = t.id;
$$;

-- Two of the tournament's matches overlap in time with a team in both.
create or replace function public.tournament_team_clash(tournament uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.tournament_matches a
    join public.tournament_matches b on b.tournament_id = a.tournament_id and a.id < b.id
    where a.tournament_id = tournament
      and a.starts_at is not null and b.starts_at is not null
      and a.starts_at < b.ends_at and b.starts_at < a.ends_at
      and (a.home_team_id in (b.home_team_id, b.away_team_id) or a.away_team_id in (b.home_team_id, b.away_team_id))
  );
$$;

-- Blocks the time the tournament's matches take on its grounds, in whole
-- hours as bookings are (a match from 9:30 to 10:15 blocks 9 to 11 am;
-- matches one after another make one block), replacing the blocks it had.
-- Nothing is blocked for a draft or a cancelled tournament. Postgres error
-- 23P01 when a booking already has some of that time.
-- A player's tournament instead holds every time its ground's manager
-- agreed to (tournament_ground_times), from when they agree, draft or not;
-- its matches must be within those times (22023). Its blocks are the
-- manager's, with the player's name and mobile.
create or replace function public.sync_tournament_blocks(tournament uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  t public.tournaments;
  g uuid;
begin
  select * into t from public.tournaments where id = tournament;
  delete from public.ground_bookings where tournament_id = tournament;
  if t.organizer_id is not null then
    if t.ground_request is distinct from 'approved' or t.status = 'cancelled' then
      return;
    end if;
    if exists (
      select 1 from public.tournament_matches m
      where m.tournament_id = tournament and m.ground_id is not null and m.starts_at is not null
        and not exists (
          select 1 from public.tournament_ground_times(t) w
          where w.ground_id = m.ground_id and w.span @> tstzrange(m.starts_at, m.ends_at, '[)')
        )
    ) then
      raise exception 'Matches must be on the days and at the times the ground''s manager agreed to'
        using errcode = '22023';
    end if;
    for g in select ground_id from public.tournament_pitches where tournament_id = tournament loop
      perform public.expire_stale_ground_bookings(g);
    end loop;
    insert into public.ground_bookings (ground_id, booked_by, kind, starts_at, ends_at, status, contact_name,
                                        contact_phone, owner_note, tournament_id)
    select w.ground_id, coalesce(v.manager_id, me, t.created_by), 'owner_block', lower(w.span), upper(w.span),
           'confirmed', coalesce(t.organizer_name, ''), t.organizer_phone, left(t.name, 500), tournament
    from public.tournament_ground_times(t) w
    join public.venues v on v.id = t.venue_id;
    return;
  end if;
  if t.id is null or t.status not in ('published', 'completed') then
    return;
  end if;
  for g in
    select distinct m.ground_id from public.tournament_matches m
    where m.tournament_id = tournament and m.ground_id is not null and m.starts_at is not null
  loop
    perform public.expire_stale_ground_bookings(g);
  end loop;

  insert into public.ground_bookings (ground_id, booked_by, kind, starts_at, ends_at, status, contact_name, owner_note,
                                      tournament_id)
  select b.ground_id, coalesce(me, t.created_by), 'owner_block', lower(b.span), upper(b.span), 'confirmed',
         coalesce((select full_name from public.profiles where id = coalesce(me, t.created_by)), ''),
         left(t.name, 500), tournament
  from (
    select x.ground_id, unnest(range_agg(x.span)) as span
    from (
      select m.ground_id,
             tstzrange(date_trunc('hour', m.starts_at, 'Asia/Thimphu'),
                       case when date_trunc('hour', m.ends_at, 'Asia/Thimphu') = m.ends_at then m.ends_at
                            else date_trunc('hour', m.ends_at, 'Asia/Thimphu') + interval '1 hour' end,
                       '[)') as span
      from public.tournament_matches m
      where m.tournament_id = tournament and m.ground_id is not null and m.starts_at is not null
    ) x
    group by x.ground_id
  ) b;
exception when exclusion_violation then
  raise exception 'A booking already has some of this time on the ground. Move the match, or cancel that booking first'
    using errcode = '23P01';
end;
$$;

-- For save_match_result and clear_match_result: the teams the app worked
-- out for knockout matches not played yet ([fills]: match_id, and
-- home_team_id and/or away_team_id, null to empty a place).
create or replace function public.apply_match_fills(tournament uuid, fills jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  f jsonb;
  home uuid;
  away uuid;
begin
  for f in select value from jsonb_array_elements(coalesce(fills, '[]')) loop
    home := nullif(f ->> 'home_team_id', '')::uuid;
    away := nullif(f ->> 'away_team_id', '')::uuid;
    if exists (
      select 1 from unnest(array[home, away]) x(team)
      where x.team is not null and not exists (
        select 1 from public.tournament_teams tt
        where tt.id = x.team and tt.tournament_id = apply_match_fills.tournament and tt.status = 'approved')
    ) then
      raise exception 'A team in the knockouts is not in this tournament' using errcode = '22023';
    end if;
    update public.tournament_matches m
    set home_team_id = case when f ? 'home_team_id' then home else m.home_team_id end,
        away_team_id = case when f ? 'away_team_id' then away else m.away_team_id end,
        updated_at = now()
    where m.id = (f ->> 'match_id')::uuid
      and m.tournament_id = apply_match_fills.tournament
      and m.status <> 'completed';
  end loop;
end;
$$;

revoke execute on function
  public.refresh_team_money(uuid, uuid),
  public.tournament_notice(uuid, jsonb),
  public.match_notice(public.tournament_matches),
  public.request_tournament_email(uuid, text, jsonb),
  public.notify_team(uuid, text, jsonb, uuid, boolean),
  public.notify_tournament_teams(uuid, text, jsonb, uuid, text[], boolean),
  public.notify_tournament_manager(uuid, text, jsonb, uuid),
  public.notify_ground_manager(uuid, text, uuid, jsonb),
  public.tournament_ground_times(public.tournaments),
  public.tournament_team_clash(uuid),
  public.sync_tournament_blocks(uuid),
  public.apply_match_fills(uuid, jsonb)
  from public, anon, authenticated;
revoke execute on function public.can_manage_tournament(uuid), public.can_see_tournament(uuid),
  public.tournament_is_public(text, date), public.is_tournament_ground_manager(uuid),
  public.is_team_registrant(uuid), public.can_manage_team(uuid), public.team_is_confirmed(uuid),
  public.can_see_team(uuid), public.tournament_registration_open(public.tournaments)
  from public;
-- The rules below call these, for visitors too.
grant execute on function public.can_manage_tournament(uuid), public.can_see_tournament(uuid),
  public.tournament_is_public(text, date), public.is_tournament_ground_manager(uuid),
  public.is_team_registrant(uuid), public.can_manage_team(uuid), public.team_is_confirmed(uuid),
  public.can_see_team(uuid), public.tournament_registration_open(public.tournaments)
  to anon, authenticated;

-- Teams as everyone sees them: confirmed teams, and any already in a match,
-- of the tournaments the caller sees (can_see_tournament), without their
-- contacts. Like venue_directory, it runs with the owner's rights on purpose
-- (13b). [confirmed] false: the team was in a match and has since left.
create or replace view public.tournament_team_directory with (security_invoker = false) as
select
  tt.id,
  tt.tournament_id,
  tt.name,
  tt.logo_url,
  tt.group_id,
  tt.seed,
  tt.status,
  (tt.status = 'approved' and (not t.fee_required or tt.paid_nu >= tt.fee_due_nu)) as confirmed,
  tt.created_at
from public.tournament_teams tt
join public.tournaments t on t.id = tt.tournament_id
where public.can_see_tournament(t.id)
  and ((tt.status = 'approved' and (not t.fee_required or tt.paid_nu >= tt.fee_due_nu))
       or exists (select 1 from public.tournament_matches m where tt.id in (m.home_team_id, m.away_team_id)));

-- tournament_list: tournaments as the app reads them, with their venue's
-- name and place and how many teams are confirmed: for whoever sees them
-- (can_see_tournament): public ones for everyone, finished ones for the
-- people involved, drafts for whoever runs them, their ground's manager (a
-- player's request) and admins. The venue shows even once its subscription
-- has ended (venue_directory hides it then), so a tournament's page stays
-- whole. t.* is fixed when the view is made, so it's made again each time
-- (its grants are given again in 16c), and so takes in new columns.
drop view if exists public.tournament_list;
create view public.tournament_list with (security_invoker = false) as
select
  t.*,
  v.name       as venue_name,
  v.town       as venue_town,
  v.dzongkhag  as venue_dzongkhag,
  v.manager_id as venue_manager_id,
  (select count(*) from public.tournament_teams tt
   where tt.tournament_id = t.id and tt.status = 'approved'
     and (not t.fee_required or tt.paid_nu >= tt.fee_due_nu))::int as team_count
from public.tournaments t
join public.venues v on v.id = t.venue_id
where public.can_see_tournament(t.id);

-- tournament_pitch_list: the grounds a tournament is played on, by name,
-- for whoever sees it (as tournament_list).
create or replace view public.tournament_pitch_list with (security_invoker = false) as
select
  p.tournament_id,
  p.ground_id,
  p.position,
  g.name as ground_name,
  v.id   as venue_id,
  v.name as venue_name
from public.tournament_pitches p
join public.tournaments t on t.id = p.tournament_id
join public.grounds g on g.id = p.ground_id
join public.venues v on v.id = g.venue_id
where public.can_see_tournament(t.id);

-- 16c. Who can do what. Everyone, logged in or not, reads public
-- tournaments (published and not over: tournament_is_public) and
-- everything on their pages; finished ones only the people involved
-- (can_see_tournament); teams' contacts, fees and
-- payments only the team and the manager. Nobody changes anything except
-- through the functions in 16d.
alter table public.tournaments                enable row level security;
alter table public.tournament_pitches         enable row level security;
alter table public.tournament_fees            enable row level security;
alter table public.tournament_groups          enable row level security;
alter table public.tournament_teams           enable row level security;
alter table public.tournament_team_fees       enable row level security;
alter table public.tournament_players         enable row level security;
alter table public.tournament_payments        enable row level security;
alter table public.tournament_matches         enable row level security;
alter table public.tournament_match_events    enable row level security;
alter table public.tournament_officials       enable row level security;
alter table public.tournament_match_officials enable row level security;
alter table public.tournament_awards          enable row level security;
alter table public.tournament_announcements   enable row level security;
alter table public.tournament_documents       enable row level security;
alter table public.tournament_ground_requests enable row level security;

revoke all on public.tournaments, public.tournament_pitches, public.tournament_fees, public.tournament_groups,
  public.tournament_teams, public.tournament_team_fees, public.tournament_players, public.tournament_payments,
  public.tournament_matches, public.tournament_match_events, public.tournament_officials,
  public.tournament_match_officials, public.tournament_awards, public.tournament_announcements,
  public.tournament_documents, public.tournament_ground_requests, public.tournament_team_directory,
  public.tournament_list, public.tournament_pitch_list
  from anon, authenticated;

grant select on public.tournaments, public.tournament_pitches, public.tournament_fees, public.tournament_groups,
  public.tournament_players, public.tournament_matches, public.tournament_match_events,
  public.tournament_match_officials, public.tournament_awards, public.tournament_announcements,
  public.tournament_documents, public.tournament_team_directory, public.tournament_list,
  public.tournament_pitch_list
  to anon, authenticated;
grant select (id, tournament_id, name, role, created_at) on public.tournament_officials to anon, authenticated;
grant select on public.tournament_teams, public.tournament_team_fees, public.tournament_payments,
  public.tournament_ground_requests to authenticated;

-- Visitors: public ones only, never finished ones.
drop policy if exists "tournaments: visitors read published ones" on public.tournaments;
create policy "tournaments: visitors read published ones"
  on public.tournaments for select to anon
  using (public.tournament_is_public(status, ends_on));

-- Logged in: public ones, and the ones they're involved in (can_see_tournament).
drop policy if exists "tournaments: published ones, and the manager's" on public.tournaments;
create policy "tournaments: published ones, and the manager's"
  on public.tournaments for select to authenticated
  using (public.tournament_is_public(status, ends_on) or public.can_see_tournament(id));

-- A player's request for the ground: the player who asks, the ground's
-- manager and admins.
drop policy if exists "tournament_ground_requests: the player and the ground's manager read"
  on public.tournament_ground_requests;
create policy "tournament_ground_requests: the player and the ground's manager read"
  on public.tournament_ground_requests for select to authenticated
  using (public.can_manage_tournament(tournament_id) or public.is_tournament_ground_manager(tournament_id));

do $$
declare
  tbl text;
begin
  foreach tbl in array array['tournament_pitches', 'tournament_fees', 'tournament_groups', 'tournament_matches',
                             'tournament_match_events', 'tournament_officials', 'tournament_match_officials',
                             'tournament_awards', 'tournament_announcements', 'tournament_documents']
  loop
    execute format('drop policy if exists %I on public.%I', tbl || ': whoever sees the tournament reads', tbl);
    execute format('create policy %I on public.%I for select to anon, authenticated '
                   'using (public.can_see_tournament(tournament_id))',
                   tbl || ': whoever sees the tournament reads', tbl);
  end loop;
end;
$$;

drop policy if exists "tournament_teams: the team and the manager read" on public.tournament_teams;
create policy "tournament_teams: the team and the manager read"
  on public.tournament_teams for select to authenticated
  using (registered_by = (select auth.uid()) or public.can_manage_tournament(tournament_id));

drop policy if exists "tournament_players: whoever sees the team reads" on public.tournament_players;
create policy "tournament_players: whoever sees the team reads"
  on public.tournament_players for select to anon, authenticated
  using (public.can_see_team(team_id));

drop policy if exists "tournament_team_fees: the team and the manager read" on public.tournament_team_fees;
create policy "tournament_team_fees: the team and the manager read"
  on public.tournament_team_fees for select to authenticated
  using (public.is_team_registrant(team_id) or public.can_manage_team(team_id));

drop policy if exists "tournament_payments: the team and the manager read" on public.tournament_payments;
create policy "tournament_payments: the team and the manager read"
  on public.tournament_payments for select to authenticated
  using (public.is_team_registrant(team_id) or public.can_manage_team(team_id));

-- 16d. Functions the app calls. Each checks who is calling: whoever runs
-- the tournament (or an admin), the ground's manager for a player's
-- request, or for a team the player who registered it. Postgres errors
-- besides the usual ones: KH402, the ground's subscription has ended;
-- KH409, not now (results are in, the tournament is full); KH423,
-- registration is closed.

-- A new tournament at [details.venue_id] ([tournament] null), or changes
-- to one. [details] has every tournaments column its organizer sets, its
-- 'pitches' (ground IDs, in order) and its 'fees' (id for one it has, name,
-- amount_nu, optional). Returns its ID.
--   the ground's manager (and admins): at their venue, on grounds they run.
--   a player: at any listed ground, on its grounds, with their mobile
--             ('organizer_phone') and a message for its manager
--             ('ground_message'): this asks the manager for the ground
--             (16a), who is told. Its days, times and grounds change only
--             while it's a draft (KH409); changing them, or saving once the
--             manager has declined, asks again. Up to 3 requests wait for
--             managers at once (KH409).
create or replace function public.save_tournament(tournament uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  d public.tournaments := jsonb_populate_record(null::public.tournaments, details);
  was public.tournaments;
  pitches uuid[];
  venue uuid;
  organizer uuid;
  tid uuid := tournament;
  r record;
  fee_id uuid;
  org_phone text := nullif(trim(details ->> 'organizer_phone'), '');
  ground_msg text := left(nullif(trim(details ->> 'ground_message'), ''), 500);
  ground_changed boolean;
  ask boolean := false;
begin
  if me is null or not public.is_active_profile(me) then
    raise exception 'This account can''t run tournaments' using errcode = '42501';
  end if;
  if tournament is null then
    venue := d.venue_id;
    if venue is not null and public.can_manage_venue(venue) then
      organizer := null;
    elsif venue is not null and public.has_role('player') then
      if not public.is_listed_venue(venue) then
        raise exception 'This ground isn''t taking bookings now' using errcode = 'KH402';
      end if;
      organizer := me;
    else
      raise exception 'Only the ground''s manager, or a player, can add tournaments' using errcode = '42501';
    end if;
  else
    select * into was from public.tournaments where id = tournament for update;
    if not found or not public.can_manage_tournament(tournament) then
      raise exception 'No tournament with this ID' using errcode = 'P0002';
    end if;
    venue := was.venue_id;
    organizer := was.organizer_id;
  end if;

  select coalesce(array_agg((e.value #>> '{}')::uuid order by e.ordinality), '{}') into pitches
  from jsonb_array_elements(coalesce(details -> 'pitches', '[]')) with ordinality e;
  if cardinality(pitches) = 0 then
    raise exception 'Choose at least one ground to play on' using errcode = '22023';
  end if;
  if organizer is null then
    if exists (select 1 from unnest(pitches) p(ground) where not public.can_manage_ground(p.ground)) then
      raise exception 'Matches can only be on grounds you run' using errcode = '42501';
    end if;
  -- A player: the venue's grounds taking bookings, or ones it's on already.
  elsif exists (
    select 1 from unnest(pitches) p(ground)
    where not exists (
      select 1 from public.grounds g
      where g.id = p.ground and g.venue_id = venue
        and (g.is_active or exists (select 1 from public.tournament_pitches x
                                    where x.tournament_id = tournament and x.ground_id = g.id))
    )
  ) then
    raise exception 'Choose grounds at this venue' using errcode = '22023';
  end if;
  if char_length(trim(coalesce(d.name, ''))) < 2 then
    raise exception 'Enter the tournament''s name' using errcode = '22023';
  end if;

  if organizer is not null then
    if org_phone is null or org_phone !~ '^\+[0-9]{8,15}$' then
      raise exception 'Enter your mobile number, for the ground''s manager and teams to call' using errcode = '22023';
    end if;
    ground_changed := tournament is null
      or d.starts_on is distinct from was.starts_on or d.ends_on is distinct from was.ends_on
      or d.day_start_minute is distinct from was.day_start_minute
      or d.day_end_minute is distinct from was.day_end_minute
      or exists (select unnest(pitches) except select ground_id from public.tournament_pitches where tournament_id = tournament)
      or exists (select ground_id from public.tournament_pitches where tournament_id = tournament except select unnest(pitches));
    if ground_changed and tournament is not null and was.status <> 'draft' then
      raise exception 'Its days, times and grounds are what the ground''s manager agreed to, so they stay as they are once it''s published'
        using errcode = 'KH409';
    end if;
    ask := ground_changed or was.ground_request = 'declined';
    if ask and d.starts_on < (now() at time zone 'Asia/Thimphu')::date then
      raise exception 'The first day has passed: choose days from today on' using errcode = '22023';
    end if;
    if ask and (
      select count(*) from public.tournaments x
      where x.organizer_id = organizer and x.ground_request = 'pending' and x.status <> 'cancelled'
        and x.id is distinct from tournament
    ) >= 3 then
      raise exception 'You have 3 requests waiting for grounds'' managers: wait for an answer first' using errcode = 'KH409';
    end if;
  end if;

  if tournament is null then
    insert into public.tournaments (
      venue_id, created_by, name, sport, description, banner_url, logo_url, format, starts_on, ends_on,
      day_start_minute, day_end_minute, half_minutes, half_time_minutes, break_minutes, rest_minutes,
      extra_time_minutes, max_teams, squad_min, squad_max, group_count, advance_per_group, league_rounds,
      third_place_match, registration_opens_at, registration_closes_at, entry_fee_nu, fee_required, payment_info,
      terms, rules, yellow_card_limit, red_card_ban, is_recurring, season,
      organizer_id, organizer_name, organizer_phone, ground_request
    )
    values (
      venue, me, trim(d.name), d.sport, nullif(trim(d.description), ''), d.banner_url, d.logo_url, d.format,
      d.starts_on, d.ends_on, d.day_start_minute, d.day_end_minute, d.half_minutes, d.half_time_minutes,
      d.break_minutes, d.rest_minutes, d.extra_time_minutes, d.max_teams, d.squad_min, d.squad_max, d.group_count,
      d.advance_per_group, d.league_rounds, d.third_place_match, d.registration_opens_at, d.registration_closes_at,
      d.entry_fee_nu, d.fee_required, nullif(trim(d.payment_info), ''), nullif(trim(d.terms), ''),
      nullif(trim(d.rules), ''), d.yellow_card_limit, d.red_card_ban, d.is_recurring, nullif(trim(d.season), ''),
      organizer,
      case when organizer is not null
           then (select left(nullif(trim(full_name), ''), 100) from public.profiles where id = organizer) end,
      case when organizer is not null then org_phone end,
      case when organizer is not null then 'pending' end
    )
    returning id into tid;
  else
    -- A ground that matches are still on can't be taken out.
    if exists (
      select 1 from public.tournament_matches m
      where m.tournament_id = tournament and m.ground_id is not null and m.starts_at is not null
        and not (m.ground_id = any(pitches))
    ) then
      raise exception 'Matches are still on a ground you took out: move them first' using errcode = 'KH409';
    end if;
    update public.tournaments
    set name = trim(d.name), sport = d.sport, description = nullif(trim(d.description), ''),
        banner_url = d.banner_url, logo_url = d.logo_url, format = d.format, starts_on = d.starts_on,
        ends_on = d.ends_on, day_start_minute = d.day_start_minute, day_end_minute = d.day_end_minute,
        half_minutes = d.half_minutes, half_time_minutes = d.half_time_minutes, break_minutes = d.break_minutes,
        rest_minutes = d.rest_minutes, extra_time_minutes = d.extra_time_minutes, max_teams = d.max_teams,
        squad_min = d.squad_min, squad_max = d.squad_max, group_count = d.group_count,
        advance_per_group = d.advance_per_group, league_rounds = d.league_rounds,
        third_place_match = d.third_place_match, registration_opens_at = d.registration_opens_at,
        registration_closes_at = d.registration_closes_at, entry_fee_nu = d.entry_fee_nu,
        fee_required = d.fee_required, payment_info = nullif(trim(d.payment_info), ''),
        terms = nullif(trim(d.terms), ''), rules = nullif(trim(d.rules), ''),
        yellow_card_limit = d.yellow_card_limit, red_card_ban = d.red_card_ban, is_recurring = d.is_recurring,
        season = nullif(trim(d.season), ''),
        organizer_phone = case when organizer is not null then org_phone else organizer_phone end,
        ground_request = case when ask then 'pending' else ground_request end
    where id = tournament;
  end if;

  delete from public.tournament_pitches where tournament_id = tid and not (ground_id = any(pitches));
  insert into public.tournament_pitches (tournament_id, ground_id, position)
  select tid, p.ground, p.n from unnest(pitches) with ordinality p(ground, n)
  on conflict (tournament_id, ground_id) do update set position = excluded.position;

  -- A player's request: its manager is asked (again), and the time it held
  -- is free until they agree.
  if ask then
    insert into public.tournament_ground_requests (tournament_id, message)
    values (tid, ground_msg)
    on conflict (tournament_id) do update
      set message = excluded.message, note = null, price_nu = null, asked_at = now(), answered_at = null;
    perform public.sync_tournament_blocks(tid);
    perform public.notify_ground_manager(tid, 'tournament_ground_request', me,
      jsonb_build_object('again', tournament is not null));
  elsif organizer is not null then
    update public.tournament_ground_requests set message = ground_msg where tournament_id = tid;
  end if;

  delete from public.tournament_fees f
  where f.tournament_id = tid
    and not exists (
      select 1 from jsonb_array_elements(coalesce(details -> 'fees', '[]')) e
      where nullif(e.value ->> 'id', '')::uuid = f.id
    );
  for r in select e.value as fee, e.ordinality as n from jsonb_array_elements(coalesce(details -> 'fees', '[]')) with ordinality e
  loop
    fee_id := nullif(r.fee ->> 'id', '')::uuid;
    if fee_id is not null and exists (select 1 from public.tournament_fees where id = fee_id and tournament_id = tid) then
      update public.tournament_fees
      set name = trim(r.fee ->> 'name'), amount_nu = (r.fee ->> 'amount_nu')::int,
          optional = coalesce((r.fee ->> 'optional')::boolean, false), position = r.n
      where id = fee_id;
    else
      insert into public.tournament_fees (tournament_id, name, amount_nu, optional, position)
      values (tid, trim(r.fee ->> 'name'), (r.fee ->> 'amount_nu')::int, coalesce((r.fee ->> 'optional')::boolean, false),
              r.n);
    end if;
  end loop;

  perform public.refresh_team_money(tid);
  return tid;
end;
$$;

-- Publishing, finishing, cancelling:
--   draft -> published:      its page goes public (the ground's
--                            subscription must not have ended; KH402).
--                            A player's, once the ground's manager has
--                            agreed (KH409).
--   published -> draft:      only before any team registered (KH409)
--   published -> completed:  the teams hear who won (save_awards first);
--                            only once every match has its result (KH426)
--   completed -> published:  to change something after all
--   draft or published -> cancelled: the teams hear; its grounds are free
--                            again, and for a player's, the ground's
--                            manager hears
create or replace function public.set_tournament_status(tournament uuid, new_status text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  t public.tournaments;
  champion text;
begin
  select * into t from public.tournaments where id = tournament for update;
  if not found or not public.can_manage_tournament(tournament) then
    raise exception 'No tournament with this ID' using errcode = 'P0002';
  end if;
  if not public.is_active_profile(me) then
    raise exception 'This account is deactivated' using errcode = '42501';
  end if;
  if new_status = t.status then
    return;
  end if;
  if not (
    (t.status = 'draft' and new_status in ('published', 'cancelled'))
    or (t.status = 'published' and new_status in ('draft', 'completed', 'cancelled'))
    or (t.status = 'completed' and new_status = 'published')
  ) then
    raise exception 'A % tournament cannot become %', t.status, new_status using errcode = '22023';
  end if;
  if new_status = 'published' and t.status = 'draft' and not public.is_admin()
     and not exists (select 1 from public.venues v where v.id = t.venue_id and v.subscription_ends_at > now()) then
    raise exception 'This ground''s subscription has ended' using errcode = 'KH402';
  end if;
  if new_status = 'published' and t.organizer_id is not null and t.ground_request is distinct from 'approved' then
    raise exception 'You can publish it once the ground''s manager agrees to let you have the ground'
      using errcode = 'KH409';
  end if;
  if new_status = 'draft' and exists (
    select 1 from public.tournament_teams
    where tournament_id = tournament and registered_by is not null and status in ('pending', 'approved', 'waitlisted')
  ) then
    raise exception 'Teams have registered, so it stays published: cancel it instead' using errcode = 'KH409';
  end if;
  if new_status = 'completed' and (
    not exists (select 1 from public.tournament_matches where tournament_id = tournament)
    or exists (select 1 from public.tournament_matches where tournament_id = tournament and status <> 'completed')
  ) then
    raise exception 'It can be finished once every match has its result' using errcode = 'KH426';
  end if;

  update public.tournaments set status = new_status where id = tournament;

  if new_status = 'cancelled' then
    delete from public.ground_bookings where tournament_id = tournament and ends_at > now();
    perform public.notify_tournament_teams(tournament, 'tournament_cancelled', public.tournament_notice(tournament),
      me, array['pending', 'approved', 'waitlisted']);
    if t.ground_request in ('pending', 'approved') then
      perform public.notify_ground_manager(tournament, 'tournament_ground_withdrawn', me);
    end if;
  elsif new_status in ('draft', 'published') then
    perform public.sync_tournament_blocks(tournament);
  elsif new_status = 'completed' then
    select tt.name into champion
    from public.tournament_awards a join public.tournament_teams tt on tt.id = a.team_id
    where a.tournament_id = tournament and a.kind = 'champion'
    order by a.position limit 1;
    perform public.notify_tournament_teams(tournament, 'tournament_completed',
      public.tournament_notice(tournament, jsonb_build_object('champion', champion)), me, array['approved'], false);
  end if;
end;
$$;

-- Only drafts are deleted; published ones are cancelled instead. For a
-- player's that asked for a ground, its manager hears.
create or replace function public.delete_tournament(tournament uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.can_manage_tournament(tournament) or not public.is_active_profile((select auth.uid())) then
    raise exception 'No tournament with this ID' using errcode = 'P0002';
  end if;
  if exists (select 1 from public.tournaments where id = tournament and status <> 'draft') then
    raise exception 'Only a draft can be deleted: cancel it instead' using errcode = 'KH409';
  end if;
  if exists (select 1 from public.tournaments where id = tournament and ground_request in ('pending', 'approved')) then
    perform public.notify_ground_manager(tournament, 'tournament_ground_withdrawn', (select auth.uid()));
  end if;
  delete from public.tournaments where id = tournament;
end;
$$;

-- The ground's manager (or an admin) answers a player's request for the
-- ground: [approve] it, saying what the ground costs ([price], if they
-- like) and anything else ([note]); or decline it, saying why ([note]).
-- Agreeing holds its days and times on the ground (sync_tournament_blocks);
-- Postgres error 23P01 when a booking or a regular booking has some of
-- them already. The player is told.
create or replace function public.answer_ground_request(tournament uuid, approve boolean, note text default null,
                                                        price int default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  t public.tournaments;
  answer text := case when approve then 'approved' else 'declined' end;
  said text := left(nullif(trim(note), ''), 500);
begin
  select * into t from public.tournaments where id = tournament for update;
  if not found or not public.is_tournament_ground_manager(tournament) or not public.is_active_profile(me) then
    raise exception 'No request with this ID' using errcode = 'P0002';
  end if;
  if t.status = 'cancelled' then
    raise exception 'The player has cancelled this tournament' using errcode = 'KH409';
  end if;
  if t.ground_request is distinct from 'pending' then
    raise exception 'This request has been answered already' using errcode = 'KH409';
  end if;
  if approve and t.ends_on < (now() at time zone 'Asia/Thimphu')::date then
    raise exception 'Its days have passed' using errcode = 'KH409';
  end if;
  if approve and price is not null and (price < 0 or price > 10000000) then
    raise exception 'Enter what the ground costs, in Ngultrum' using errcode = '22023';
  end if;
  if approve and exists (
    select 1
    from public.tournament_pitches p
    join public.ground_regular_bookings rb on rb.ground_id = p.ground_id
    cross join generate_series(t.starts_on::timestamp, t.ends_on::timestamp, interval '1 day') d(day)
    where p.tournament_id = t.id
      and rb.weekday = extract(dow from d.day)::int
      and int4range(rb.start_hour, rb.end_hour) && int4range(t.day_start_minute / 60, (t.day_end_minute + 59) / 60)
  ) then
    raise exception 'A regular booking has some of these times: move it first, or decline' using errcode = '23P01';
  end if;

  update public.tournaments set ground_request = answer where id = t.id;
  insert into public.tournament_ground_requests (tournament_id) values (t.id) on conflict (tournament_id) do nothing;
  update public.tournament_ground_requests
  set note = said, price_nu = case when approve then price end, answered_at = now()
  where tournament_id = t.id;
  if approve then
    begin
      perform public.sync_tournament_blocks(t.id);
    exception when exclusion_violation then
      raise exception 'Some of these times are booked already: cancel those bookings first, or decline'
        using errcode = '23P01';
    end;
  end if;
  perform public.add_notification(t.organizer_id, 'tournament_ground_answer', public.tournament_notice(t.id,
    jsonb_build_object('status', answer, 'note', said, 'price_nu', case when approve then price end,
                       'venue_id', t.venue_id, 'venue_name', (select v.name from public.venues v where v.id = t.venue_id))),
    me);
end;
$$;

-- A team's entry: a new one ([team] null) for [tournament], or changes to
-- [team]. [details]: name, logo_url, captain_name, captain_phone,
-- captain_email, players (id for one it has, name, shirt_number,
-- is_goalkeeper), fee_ids (the optional fees it chose), accept_terms and
-- payment_reference (players only).
--   players:  register once per tournament while registration is open,
--             accepting its terms; the entry waits for the manager. They
--             change it while registration is open.
--   manager:  adds teams (approved at once, or waitlisted when it's full)
--             and changes any.
-- Returns the team's ID.
create or replace function public.save_team(team uuid, tournament uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  t public.tournaments;
  tt public.tournament_teams;
  is_manager boolean;
  tid uuid := team;
  team_name text := trim(coalesce(details ->> 'name', ''));
  captain text := trim(coalesce(details ->> 'captain_name', ''));
  player_count int := jsonb_array_length(coalesce(details -> 'players', '[]'));
  ref text := left(nullif(trim(details ->> 'payment_reference'), ''), 60);
  new_status text;
  r record;
  pid uuid;
  kept uuid[] := '{}';
begin
  if me is null or not public.is_active_profile(me) then
    raise exception 'This account can''t register teams' using errcode = '42501';
  end if;
  if team is not null then
    select * into tt from public.tournament_teams where id = team for update;
    if not found then
      raise exception 'No team with this ID' using errcode = 'P0002';
    end if;
    tournament := tt.tournament_id;
  end if;
  -- One entry at a time per tournament, so two can't take its last place.
  select * into t from public.tournaments where id = tournament for update;
  if not found or not public.can_see_tournament(tournament) then
    raise exception 'No tournament with this ID' using errcode = 'P0002';
  end if;
  is_manager := public.can_manage_tournament(tournament);
  if team is not null and not is_manager and tt.registered_by is distinct from me then
    raise exception 'No team with this ID' using errcode = 'P0002';
  end if;

  if not is_manager then
    if not public.has_role('player') then
      raise exception 'Add sports grounds to this account first (add_my_role)' using errcode = '42501';
    end if;
    if not public.tournament_registration_open(t) then
      raise exception 'Registration for this tournament is closed' using errcode = 'KH423';
    end if;
    if team is not null and tt.status not in ('pending', 'approved', 'waitlisted') then
      raise exception 'This entry can''t be changed any more' using errcode = '22023';
    end if;
    if team is null and not coalesce((details ->> 'accept_terms')::boolean, false) then
      raise exception 'Accept the terms and conditions first' using errcode = '22023';
    end if;
    if team is null and exists (
      select 1 from public.tournament_teams x
      where x.tournament_id = tournament and x.registered_by = me and x.status in ('pending', 'approved', 'waitlisted')
    ) then
      raise exception 'You have already registered a team for this tournament' using errcode = '23505';
    end if;
    if player_count not between t.squad_min and t.squad_max then
      raise exception 'A squad is % to % players', t.squad_min, t.squad_max using errcode = '22023';
    end if;
  elsif player_count > t.squad_max then
    raise exception 'A squad is at most % players', t.squad_max using errcode = '22023';
  end if;
  if char_length(team_name) < 2 then
    raise exception 'Enter the team''s name' using errcode = '22023';
  end if;
  if captain = '' then
    raise exception 'Enter the captain''s name' using errcode = '22023';
  end if;
  if exists (
    select 1 from public.tournament_teams x
    where x.tournament_id = tournament and lower(trim(x.name)) = lower(team_name)
      and x.status not in ('rejected', 'withdrawn') and x.id is distinct from team
  ) then
    raise exception 'Another team has this name' using errcode = '23505';
  end if;

  if team is null then
    new_status := 'pending';
    if is_manager then
      new_status := case
        when (select count(*) from public.tournament_teams x
              where x.tournament_id = tournament and x.status = 'approved') >= t.max_teams then 'waitlisted'
        else 'approved' end;
    end if;
    insert into public.tournament_teams (tournament_id, name, logo_url, captain_name, captain_phone, captain_email,
                                         registered_by, status, accepted_terms_at, payment_reference)
    values (tournament, team_name, nullif(details ->> 'logo_url', ''), captain,
            nullif(trim(details ->> 'captain_phone'), ''), nullif(lower(trim(details ->> 'captain_email')), ''),
            case when is_manager then null else me end, new_status,
            case when is_manager then null else now() end, case when is_manager then null else ref end)
    returning id into tid;
  else
    update public.tournament_teams
    set name = team_name,
        logo_url = nullif(details ->> 'logo_url', ''),
        captain_name = captain,
        captain_phone = nullif(trim(details ->> 'captain_phone'), ''),
        captain_email = nullif(lower(trim(details ->> 'captain_email')), ''),
        payment_reference = case when tt.registered_by = me and details ? 'payment_reference' then ref
                                 else payment_reference end
    where id = team;
  end if;

  for r in
    select e.value as p, e.ordinality as n from jsonb_array_elements(coalesce(details -> 'players', '[]')) with ordinality e
  loop
    pid := nullif(r.p ->> 'id', '')::uuid;
    if pid is not null and exists (select 1 from public.tournament_players where id = pid and team_id = tid) then
      update public.tournament_players
      set name = trim(r.p ->> 'name'), shirt_number = nullif(r.p ->> 'shirt_number', '')::smallint,
          is_goalkeeper = coalesce((r.p ->> 'is_goalkeeper')::boolean, false), position = r.n
      where id = pid;
    else
      insert into public.tournament_players (team_id, name, shirt_number, is_goalkeeper, position)
      values (tid, trim(r.p ->> 'name'), nullif(r.p ->> 'shirt_number', '')::smallint,
              coalesce((r.p ->> 'is_goalkeeper')::boolean, false), r.n)
      returning id into pid;
    end if;
    kept := kept || pid;
  end loop;
  delete from public.tournament_players where team_id = tid and not (id = any(kept));

  if details ? 'fee_ids' then
    delete from public.tournament_team_fees where team_id = tid;
    insert into public.tournament_team_fees (team_id, fee_id)
    select tid, f.id from public.tournament_fees f
    where f.tournament_id = tournament and f.optional
      and f.id in (select (e.value #>> '{}')::uuid from jsonb_array_elements(details -> 'fee_ids') e);
  end if;
  perform public.refresh_team_money(tournament, tid);

  if team is null and not is_manager then
    perform public.notify_tournament_manager(tournament, 'tournament_registration',
      public.tournament_notice(tournament, jsonb_build_object('team_id', tid, 'team_name', team_name)), me);
  end if;
  if not is_manager and ref is not null and ref is distinct from tt.payment_reference then
    perform public.notify_tournament_manager(tournament, 'tournament_payment_claimed',
      public.tournament_notice(tournament, jsonb_build_object('team_id', tid, 'team_name', team_name,
        'reference', ref)), me);
  end if;
  return tid;
end;
$$;

-- The manager answers an entry: approved (while there's room; KH409),
-- waitlisted, rejected, or back to waiting; [note] is shown to the team.
-- The player who registered it can withdraw it. A team that isn't
-- approved any more leaves its group.
create or replace function public.set_team_status(team uuid, new_status text, note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  tt public.tournament_teams;
  t public.tournaments;
  is_manager boolean;
begin
  select * into tt from public.tournament_teams where id = team for update;
  if not found then
    raise exception 'No team with this ID' using errcode = 'P0002';
  end if;
  select * into t from public.tournaments where id = tt.tournament_id for update;
  is_manager := public.can_manage_tournament(t.id);
  if not is_manager and tt.registered_by is distinct from me then
    raise exception 'No team with this ID' using errcode = 'P0002';
  end if;
  if not public.is_active_profile(me) then
    raise exception 'This account is deactivated' using errcode = '42501';
  end if;
  if new_status not in ('pending', 'approved', 'waitlisted', 'rejected', 'withdrawn') then
    raise exception 'Unknown status: %', new_status using errcode = '22023';
  end if;
  if not is_manager and not (new_status = 'withdrawn' and tt.status in ('pending', 'approved', 'waitlisted')) then
    raise exception 'A % entry cannot become %', tt.status, new_status using errcode = '22023';
  end if;
  if new_status = tt.status then
    return;
  end if;
  if new_status = 'approved' and (
    select count(*) from public.tournament_teams x
    where x.tournament_id = t.id and x.status = 'approved' and x.id <> team
  ) >= t.max_teams then
    raise exception 'The tournament has all its % teams: waitlist this one, or allow more teams', t.max_teams
      using errcode = 'KH409';
  end if;
  if new_status = 'approved' and exists (
    select 1 from public.tournament_teams x
    where x.tournament_id = t.id and lower(trim(x.name)) = lower(trim(tt.name))
      and x.status not in ('rejected', 'withdrawn') and x.id <> team
  ) then
    raise exception 'Another team has this name' using errcode = '23505';
  end if;

  update public.tournament_teams
  set status = new_status,
      status_note = case when is_manager then left(nullif(trim(note), ''), 500) else status_note end,
      group_id = case when new_status = 'approved' then group_id end,
      seed = case when new_status = 'approved' then seed end
  where id = team;

  if is_manager then
    perform public.notify_team(team, 'tournament_team_status',
      public.tournament_notice(t.id, jsonb_build_object('status', new_status, 'note', left(nullif(trim(note), ''), 500))),
      me);
  else
    perform public.notify_tournament_manager(t.id, 'tournament_team_withdrawn',
      public.tournament_notice(t.id, jsonb_build_object('team_id', tt.id, 'team_name', tt.name)), me);
  end if;
end;
$$;

-- The player who registered a team gives the journal number of what they
-- paid by mBoB or mPay (null: none); the manager is told, to check it.
create or replace function public.set_team_payment_ref(team uuid, payment_ref text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  ref text := left(nullif(trim(payment_ref), ''), 60);
  tt public.tournament_teams;
begin
  update public.tournament_teams
  set payment_reference = ref
  where id = team and registered_by = me and status in ('pending', 'approved', 'waitlisted')
    and public.is_active_profile(me)
  returning * into tt;
  if not found then
    raise exception 'Only the team can add its payment' using errcode = '42501';
  end if;
  if ref is not null then
    perform public.notify_tournament_manager(tt.tournament_id, 'tournament_payment_claimed',
      public.tournament_notice(tt.tournament_id, jsonb_build_object('team_id', tt.id, 'team_name', tt.name,
        'reference', ref)), me);
  end if;
end;
$$;

-- The manager records what a team paid; the team hears, with what's left.
-- [method] is a BillingMethod value. Returns the payment's ID.
-- [extras]: optional fees the team takes as it pays (jerseys bought at the
-- desk, say), added to what it owes first. A payment is no more than the
-- team still owes, the fees the manager set plus the extras it chose
-- (KH413): money for anything else is an extra to add, not an overpayment.
drop function if exists public.record_team_payment(uuid, int, text, text, text);
create or replace function public.record_team_payment(team uuid, amount int, method text, reference text default null,
                                                      note text default null, extras uuid[] default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  tt public.tournament_teams;
  payment uuid;
begin
  if not public.can_manage_team(team) or not public.is_active_profile(me) then
    raise exception 'Only the tournament''s manager records payments' using errcode = '42501';
  end if;
  if amount is null or amount not between 1 and 1000000 then
    raise exception 'The amount is 1 to 1,000,000 Ngultrum' using errcode = '22023';
  end if;
  if method is null or method not in ('mbob_transfer', 'mpay_transfer', 'bank_transfer', 'cash', 'other') then
    raise exception 'Say how it was paid' using errcode = '22023';
  end if;
  -- One payment at a time per team, so two can't both take what's owed.
  select * into tt from public.tournament_teams where id = team for update;
  if coalesce(cardinality(extras), 0) > 0 then
    insert into public.tournament_team_fees (team_id, fee_id)
    select team, f.id from public.tournament_fees f
    where f.tournament_id = tt.tournament_id and f.optional and f.id = any(extras)
    on conflict do nothing;
    perform public.refresh_team_money(tt.tournament_id, team);
    select * into tt from public.tournament_teams where id = team;
  end if;
  if amount > tt.fee_due_nu - tt.paid_nu then
    raise exception 'That''s more than the team owes (Nu. %)', greatest(tt.fee_due_nu - tt.paid_nu, 0)
      using errcode = 'KH413';
  end if;
  insert into public.tournament_payments (team_id, amount_nu, method, reference, note, recorded_by)
  values (team, amount, method, left(nullif(trim(reference), ''), 60), left(nullif(trim(note), ''), 300), me)
  returning id into payment;
  perform public.refresh_team_money(tt.tournament_id, team);
  select * into tt from public.tournament_teams where id = team;
  perform public.notify_team(team, 'tournament_payment',
    public.tournament_notice(tt.tournament_id, jsonb_build_object(
      'amount_nu', amount, 'paid_nu', tt.paid_nu, 'due_nu', tt.fee_due_nu,
      'confirmed', public.team_is_confirmed(team))),
    me);
  return payment;
end;
$$;

-- A team's logo on its own (the camera on its page): its manager, or the
-- player who registered it while the entry stands. Null takes it off.
create or replace function public.set_team_logo(team uuid, logo text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  tt public.tournament_teams;
begin
  select * into tt from public.tournament_teams where id = team for update;
  if not found or me is null or not public.is_active_profile(me)
     or not (public.can_manage_team(team)
             or (tt.registered_by = me and tt.status in ('pending', 'approved', 'waitlisted'))) then
    raise exception 'No team with this ID' using errcode = 'P0002';
  end if;
  if nullif(trim(logo), '') is not null and trim(logo) !~ '^https://' then
    raise exception 'A logo is an uploaded picture' using errcode = '22023';
  end if;
  update public.tournament_teams set logo_url = nullif(trim(logo), '') where id = team;
end;
$$;

-- A payment recorded by mistake.
create or replace function public.remove_team_payment(payment uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  p public.tournament_payments;
  tournament uuid;
begin
  select * into p from public.tournament_payments where id = payment for update;
  if not found or not public.can_manage_team(p.team_id) or not public.is_active_profile((select auth.uid())) then
    raise exception 'No payment with this ID' using errcode = 'P0002';
  end if;
  delete from public.tournament_payments where id = payment;
  select tournament_id into tournament from public.tournament_teams where id = p.team_id;
  perform public.refresh_team_money(tournament, p.team_id);
end;
$$;


create or replace function public.save_groups(tournament uuid, group_list jsonb, seeds jsonb default '{}')
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
  gid uuid;
begin
  if not public.can_manage_tournament(tournament) or not public.is_active_profile((select auth.uid())) then
    raise exception 'Only the tournament''s manager can change its groups' using errcode = '42501';
  end if;
  if exists (
    select 1 from public.tournament_matches
    where tournament_id = tournament and stage = 'group' and status = 'completed'
  ) then
    raise exception 'Group results are in, so the groups can''t change' using errcode = 'KH409';
  end if;

  delete from public.tournament_groups g
  where g.tournament_id = tournament
    and not exists (
      select 1 from jsonb_array_elements(coalesce(group_list, '[]')) e where nullif(e.value ->> 'id', '')::uuid = g.id
    );
  update public.tournament_teams set group_id = null, seed = null where tournament_id = tournament;

  for r in
    select e.value as g, e.ordinality as n from jsonb_array_elements(coalesce(group_list, '[]')) with ordinality e
  loop
    gid := nullif(r.g ->> 'id', '')::uuid;
    if gid is not null and exists (select 1 from public.tournament_groups where id = gid and tournament_id = tournament) then
      update public.tournament_groups set name = trim(r.g ->> 'name'), position = r.n where id = gid;
    else
      insert into public.tournament_groups (tournament_id, name, position)
      values (tournament, trim(r.g ->> 'name'), r.n)
      returning id into gid;
    end if;
    update public.tournament_teams
    set group_id = gid
    where tournament_id = tournament and status = 'approved'
      and id in (select (e.value #>> '{}')::uuid from jsonb_array_elements(coalesce(r.g -> 'team_ids', '[]')) e);
  end loop;

  update public.tournament_teams tt
  set seed = nullif(seeds ->> tt.id::text, '')::smallint
  where tt.tournament_id = tournament and tt.status = 'approved' and coalesce(seeds, '{}') ? tt.id::text;
end;
$$;

-- The whole fixture list the app planned, replacing the one before (not
-- once a match has a result: KH409): number, stage, round, group_id,
-- home_team_id, away_team_id, home_source, away_source, ground_id,
-- starts_at, ends_at. Blocks the time on the grounds, and tells the
-- approved teams. Postgres error 23P01: two matches on one ground at once,
-- a team in two matches at once, or a booking has the time already.
-- Returns how many matches there are.
create or replace function public.save_fixtures(tournament uuid, fixtures jsonb)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  t public.tournaments;
  f jsonb;
  n int := 0;
  broken text;
begin
  select * into t from public.tournaments where id = tournament for update;
  if not found or not public.can_manage_tournament(tournament) or not public.is_active_profile(me) then
    raise exception 'Only the tournament''s manager can make its fixtures' using errcode = '42501';
  end if;
  if t.status <> 'published' then
    raise exception 'Publish the tournament first' using errcode = 'KH409';
  end if;
  if exists (select 1 from public.tournament_matches where tournament_id = tournament and status = 'completed') then
    raise exception 'Results are in, so the fixtures can''t be made again: move matches one at a time'
      using errcode = 'KH409';
  end if;

  delete from public.tournament_matches where tournament_id = tournament;
  for f in select value from jsonb_array_elements(coalesce(fixtures, '[]')) loop
    if nullif(f ->> 'ground_id', '') is not null and not exists (
      select 1 from public.tournament_pitches p
      where p.tournament_id = tournament and p.ground_id = (f ->> 'ground_id')::uuid
    ) then
      raise exception 'A match is on a ground the tournament doesn''t use' using errcode = '22023';
    end if;
    if exists (
      select 1 from unnest(array[nullif(f ->> 'home_team_id', '')::uuid, nullif(f ->> 'away_team_id', '')::uuid]) x(team)
      where x.team is not null and not exists (
        select 1 from public.tournament_teams tt
        where tt.id = x.team and tt.tournament_id = tournament and tt.status = 'approved')
    ) then
      raise exception 'A match has a team that isn''t approved for this tournament' using errcode = '22023';
    end if;
    if nullif(f ->> 'group_id', '') is not null and not exists (
      select 1 from public.tournament_groups g where g.id = (f ->> 'group_id')::uuid and g.tournament_id = tournament
    ) then
      raise exception 'A match is in a group the tournament doesn''t have' using errcode = '22023';
    end if;
    insert into public.tournament_matches (tournament_id, number, stage, round, group_id, home_team_id, away_team_id,
                                           home_source, away_source, ground_id, starts_at, ends_at, status)
    values (tournament, (f ->> 'number')::smallint, f ->> 'stage', coalesce((f ->> 'round')::smallint, 1),
            nullif(f ->> 'group_id', '')::uuid, nullif(f ->> 'home_team_id', '')::uuid,
            nullif(f ->> 'away_team_id', '')::uuid, nullif(f ->> 'home_source', ''), nullif(f ->> 'away_source', ''),
            nullif(f ->> 'ground_id', '')::uuid, nullif(f ->> 'starts_at', '')::timestamptz,
            nullif(f ->> 'ends_at', '')::timestamptz,
            case when nullif(f ->> 'starts_at', '') is null then 'postponed' else 'scheduled' end);
    n := n + 1;
  end loop;
  if public.tournament_team_clash(tournament) then
    raise exception 'A team would play two matches at the same time' using errcode = '23P01';
  end if;
  perform public.sync_tournament_blocks(tournament);
  update public.tournaments set fixtures_published_at = now() where id = tournament;
  perform public.notify_tournament_teams(tournament, 'tournament_fixtures',
    public.tournament_notice(tournament, jsonb_build_object('count', n)), me);
  return n;
exception when exclusion_violation then
  get stacked diagnostics broken = constraint_name;
  if broken = 'tournament_matches_no_overlap' then
    raise exception 'Two matches are on the same ground at the same time' using errcode = '23P01';
  end if;
  raise;
end;
$$;

-- Changes to one match: when and where (starts_at, ends_at, ground_id;
-- no time: postponed), its teams (home_team_id, away_team_id: for a
-- knockout place the app can't work out), notes, and its officials
-- (official_ids). Only the keys given change. Its teams hear when the time,
-- ground or status changes. A played match keeps its time and teams.
create or replace function public.update_match(match uuid, details jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  m public.tournament_matches;
  changed public.tournament_matches;
  new_start timestamptz;
  new_end timestamptz;
  new_ground uuid;
  new_home uuid;
  new_away uuid;
  broken text;
begin
  select * into m from public.tournament_matches where id = match for update;
  if not found or not public.can_manage_tournament(m.tournament_id) or not public.is_active_profile(me) then
    raise exception 'No match with this ID' using errcode = 'P0002';
  end if;
  new_start := case when details ? 'starts_at' then nullif(details ->> 'starts_at', '')::timestamptz else m.starts_at end;
  new_end := case when details ? 'ends_at' then nullif(details ->> 'ends_at', '')::timestamptz else m.ends_at end;
  new_ground := case when details ? 'ground_id' then nullif(details ->> 'ground_id', '')::uuid else m.ground_id end;
  new_home := case when details ? 'home_team_id' then nullif(details ->> 'home_team_id', '')::uuid else m.home_team_id end;
  new_away := case when details ? 'away_team_id' then nullif(details ->> 'away_team_id', '')::uuid else m.away_team_id end;
  if m.status = 'completed' and (new_start is distinct from m.starts_at or new_ground is distinct from m.ground_id
                                 or new_home is distinct from m.home_team_id or new_away is distinct from m.away_team_id) then
    raise exception 'This match has been played: clear its result first' using errcode = 'KH409';
  end if;
  if new_ground is not null and not exists (
    select 1 from public.tournament_pitches p where p.tournament_id = m.tournament_id and p.ground_id = new_ground
  ) then
    raise exception 'The tournament doesn''t use this ground' using errcode = '22023';
  end if;
  if exists (
    select 1 from unnest(array[new_home, new_away]) x(team)
    where x.team is not null and not exists (
      select 1 from public.tournament_teams tt
      where tt.id = x.team and tt.tournament_id = m.tournament_id and tt.status = 'approved')
  ) then
    raise exception 'A team that isn''t approved for this tournament' using errcode = '22023';
  end if;

  update public.tournament_matches
  set starts_at = new_start, ends_at = new_end, ground_id = new_ground, home_team_id = new_home,
      away_team_id = new_away,
      status = case when status = 'completed' then status
                    when new_start is null then 'postponed' else 'scheduled' end,
      notes = case when details ? 'notes' then left(nullif(trim(details ->> 'notes'), ''), 500) else notes end,
      updated_at = now()
  where id = match
  returning * into changed;

  if details ? 'official_ids' then
    delete from public.tournament_match_officials where match_id = match;
    insert into public.tournament_match_officials (match_id, official_id, tournament_id)
    select match, o.id, m.tournament_id from public.tournament_officials o
    where o.tournament_id = m.tournament_id
      and o.id in (select (e.value #>> '{}')::uuid from jsonb_array_elements(details -> 'official_ids') e);
  end if;
  if public.tournament_team_clash(m.tournament_id) then
    raise exception 'A team would play two matches at the same time' using errcode = '23P01';
  end if;
  if changed.starts_at is distinct from m.starts_at or changed.ground_id is distinct from m.ground_id
     or changed.status is distinct from m.status then
    perform public.sync_tournament_blocks(m.tournament_id);
    perform public.notify_team(changed.home_team_id, 'tournament_match_changed', public.match_notice(changed), me);
    perform public.notify_team(changed.away_team_id, 'tournament_match_changed', public.match_notice(changed), me);
  end if;
exception when exclusion_violation then
  get stacked diagnostics broken = constraint_name;
  if broken = 'tournament_matches_no_overlap' then
    raise exception 'Another match is on this ground at that time' using errcode = '23P01';
  end if;
  raise;
end;
$$;

-- Two matches change places: each takes the other's ground and kick-off,
-- keeping its own length. Neither may have a result.
create or replace function public.swap_matches(match_a uuid, match_b uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  a public.tournament_matches;
  b public.tournament_matches;
  a_length interval;
  b_length interval;
  broken text;
begin
  select * into a from public.tournament_matches where id = match_a for update;
  select * into b from public.tournament_matches where id = match_b for update;
  if a.id is null or b.id is null or a.tournament_id <> b.tournament_id or a.id = b.id
     or not public.can_manage_tournament(a.tournament_id) or not public.is_active_profile(me) then
    raise exception 'No match with this ID' using errcode = 'P0002';
  end if;
  if a.status = 'completed' or b.status = 'completed' then
    raise exception 'This match has been played: clear its result first' using errcode = 'KH409';
  end if;
  a_length := coalesce(a.ends_at - a.starts_at, b.ends_at - b.starts_at);
  b_length := coalesce(b.ends_at - b.starts_at, a.ends_at - a.starts_at);

  update public.tournament_matches set starts_at = null, ends_at = null where id in (a.id, b.id);
  update public.tournament_matches
  set ground_id = b.ground_id, starts_at = b.starts_at, ends_at = b.starts_at + a_length,
      status = case when b.starts_at is null then 'postponed' else 'scheduled' end, updated_at = now()
  where id = a.id;
  update public.tournament_matches
  set ground_id = a.ground_id, starts_at = a.starts_at, ends_at = a.starts_at + b_length,
      status = case when a.starts_at is null then 'postponed' else 'scheduled' end, updated_at = now()
  where id = b.id;

  if public.tournament_team_clash(a.tournament_id) then
    raise exception 'A team would play two matches at the same time' using errcode = '23P01';
  end if;
  perform public.sync_tournament_blocks(a.tournament_id);
  select * into a from public.tournament_matches where id = match_a;
  select * into b from public.tournament_matches where id = match_b;
  perform public.notify_team(a.home_team_id, 'tournament_match_changed', public.match_notice(a), me);
  perform public.notify_team(a.away_team_id, 'tournament_match_changed', public.match_notice(a), me);
  perform public.notify_team(b.home_team_id, 'tournament_match_changed', public.match_notice(b), me);
  perform public.notify_team(b.away_team_id, 'tournament_match_changed', public.match_notice(b), me);
exception when exclusion_violation then
  get stacked diagnostics broken = constraint_name;
  if broken = 'tournament_matches_no_overlap' then
    raise exception 'Another match is on this ground at that time' using errcode = '23P01';
  end if;
  raise;
end;
$$;

-- A match's result: [result] has home_score, away_score, extra_time,
-- home_penalties, away_penalties (a knockout match that ends level),
-- notes, and events (team_id, player_id or player_name, kind, minute),
-- replacing those it had. [fills]: the knockout places the app worked out
-- with it (apply_match_fills). Its teams hear the first time. Only once the
-- match has kicked off (KH425), with no more goals listed than the score (KH422).
create or replace function public.save_match_result(match uuid, result jsonb, fills jsonb default '[]')
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  m public.tournament_matches;
  saved public.tournament_matches;
  home_goals int := nullif(result ->> 'home_score', '')::int;
  away_goals int := nullif(result ->> 'away_score', '')::int;
  home_pens int := nullif(result ->> 'home_penalties', '')::int;
  away_pens int := nullif(result ->> 'away_penalties', '')::int;
  knockout boolean;
  e jsonb;
  team_ref uuid;
  player_ref uuid;
begin
  select * into m from public.tournament_matches where id = match for update;
  if not found or not public.can_manage_tournament(m.tournament_id) or not public.is_active_profile(me) then
    raise exception 'No match with this ID' using errcode = 'P0002';
  end if;
  if m.home_team_id is null or m.away_team_id is null then
    raise exception 'Both teams are needed before the result' using errcode = '22023';
  end if;
  -- Only once it has kicked off (KH425).
  if m.starts_at is null or m.status = 'postponed' or m.starts_at > now() then
    raise exception 'The match hasn''t kicked off yet: its result can be entered from then' using errcode = 'KH425';
  end if;
  if home_goals is null or away_goals is null or home_goals not between 0 and 99 or away_goals not between 0 and 99 then
    raise exception 'Enter both scores' using errcode = '22023';
  end if;
  knockout := m.stage in ('knockout', 'third_place');
  if knockout and home_goals = away_goals
     and (home_pens is null or away_pens is null or home_pens = away_pens) then
    raise exception 'A knockout match needs a winner: enter the penalty shootout' using errcode = '22023';
  end if;
  if not knockout or home_goals <> away_goals then
    home_pens := null;
    away_pens := null;
  end if;

  update public.tournament_matches
  set status = 'completed', home_score = home_goals, away_score = away_goals,
      extra_time = knockout and coalesce((result ->> 'extra_time')::boolean, false),
      home_penalties = home_pens, away_penalties = away_pens,
      notes = case when result ? 'notes' then left(nullif(trim(result ->> 'notes'), ''), 500) else notes end,
      updated_at = now()
  where id = match
  returning * into saved;

  delete from public.tournament_match_events where match_id = match;
  for e in select value from jsonb_array_elements(coalesce(result -> 'events', '[]')) loop
    team_ref := nullif(e ->> 'team_id', '')::uuid;
    player_ref := nullif(e ->> 'player_id', '')::uuid;
    if team_ref is null or team_ref not in (m.home_team_id, m.away_team_id) then
      raise exception 'A goal or card is for a team not in this match' using errcode = '22023';
    end if;
    if player_ref is not null and not exists (
      select 1 from public.tournament_players where id = player_ref and team_id = team_ref
    ) then
      raise exception 'A player is not in that team' using errcode = '22023';
    end if;
    insert into public.tournament_match_events (match_id, tournament_id, team_id, player_id, player_name, kind, minute)
    values (match, m.tournament_id, team_ref, player_ref,
            coalesce((select name from public.tournament_players where id = player_ref),
                     left(trim(coalesce(e ->> 'player_name', '')), 80)),
            e ->> 'kind', nullif(e ->> 'minute', '')::smallint);
  end loop;
  -- The goals listed (an own goal counts for the other team) are no more
  -- than the score; fewer is fine, when some scorers aren't known (KH422).
  if (select count(*) filter (where (x.team_id = m.home_team_id) <> (x.kind = 'own_goal')) > home_goals
            or count(*) filter (where (x.team_id = m.away_team_id) <> (x.kind = 'own_goal')) > away_goals
      from public.tournament_match_events x
      where x.match_id = match and x.kind in ('goal', 'penalty_goal', 'own_goal')) then
    raise exception 'The goals listed add up to more than the score' using errcode = 'KH422';
  end if;

  perform public.apply_match_fills(m.tournament_id, fills);
  if m.status <> 'completed' then
    perform public.notify_team(saved.home_team_id, 'tournament_result', public.match_notice(saved), me, false);
    perform public.notify_team(saved.away_team_id, 'tournament_result', public.match_notice(saved), me, false);
  end if;
end;
$$;

-- Takes a result back (entered by mistake): the match is to be played again.
create or replace function public.clear_match_result(match uuid, fills jsonb default '[]')
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  m public.tournament_matches;
begin
  select * into m from public.tournament_matches where id = match for update;
  if not found or not public.can_manage_tournament(m.tournament_id) or not public.is_active_profile((select auth.uid())) then
    raise exception 'No match with this ID' using errcode = 'P0002';
  end if;
  update public.tournament_matches
  set status = case when starts_at is null then 'postponed' else 'scheduled' end,
      home_score = null, away_score = null, extra_time = false, home_penalties = null, away_penalties = null,
      updated_at = now()
  where id = match;
  delete from public.tournament_match_events where match_id = match;
  perform public.apply_match_fills(m.tournament_id, fills);
end;
$$;

-- The tournament's officials, replacing its list: [{id (one it has), name,
-- phone, role}]. Officials taken off leave their matches.
create or replace function public.save_officials(tournament uuid, officials jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  o jsonb;
  oid uuid;
begin
  if not public.can_manage_tournament(tournament) or not public.is_active_profile((select auth.uid())) then
    raise exception 'Only the tournament''s manager can change its officials' using errcode = '42501';
  end if;
  delete from public.tournament_officials x
  where x.tournament_id = tournament
    and not exists (
      select 1 from jsonb_array_elements(coalesce(officials, '[]')) e where nullif(e.value ->> 'id', '')::uuid = x.id
    );
  for o in select value from jsonb_array_elements(coalesce(officials, '[]')) loop
    oid := nullif(o ->> 'id', '')::uuid;
    if oid is not null and exists (select 1 from public.tournament_officials where id = oid and tournament_id = tournament) then
      update public.tournament_officials
      set name = trim(o ->> 'name'), phone = nullif(trim(o ->> 'phone'), ''), role = coalesce(o ->> 'role', 'referee')
      where id = oid;
    else
      insert into public.tournament_officials (tournament_id, name, phone, role)
      values (tournament, trim(o ->> 'name'), nullif(trim(o ->> 'phone'), ''), coalesce(o ->> 'role', 'referee'));
    end if;
  end loop;
end;
$$;

-- The officials with their phone numbers: the manager only.
create or replace function public.get_tournament_officials(tournament uuid)
returns setof public.tournament_officials
language sql
stable
security definer
set search_path = ''
as $$
  select * from public.tournament_officials o
  where o.tournament_id = tournament and public.can_manage_tournament(tournament)
  order by o.created_at;
$$;

-- The winners and awards, replacing those declared before: [{kind, title,
-- team_id, player_id, player_name, note}], in order. They come from the
-- results, so only once every match has one (KH426); clearing them is
-- always allowed.
create or replace function public.save_awards(tournament uuid, awards jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
  team_ref uuid;
  player_ref uuid;
begin
  if not public.can_manage_tournament(tournament) or not public.is_active_profile((select auth.uid())) then
    raise exception 'Only the tournament''s manager can declare its winners' using errcode = '42501';
  end if;
  if jsonb_array_length(coalesce(awards, '[]')) > 0 and (
    not exists (select 1 from public.tournament_matches where tournament_id = tournament)
    or exists (select 1 from public.tournament_matches where tournament_id = tournament and status <> 'completed')
  ) then
    raise exception 'Winners and awards can be declared once every match has its result' using errcode = 'KH426';
  end if;
  delete from public.tournament_awards where tournament_id = tournament;
  for r in select e.value as a, e.ordinality as n from jsonb_array_elements(coalesce(awards, '[]')) with ordinality e loop
    team_ref := nullif(r.a ->> 'team_id', '')::uuid;
    player_ref := nullif(r.a ->> 'player_id', '')::uuid;
    if team_ref is not null and not exists (
      select 1 from public.tournament_teams where id = team_ref and tournament_id = tournament
    ) then
      raise exception 'An award is for a team not in this tournament' using errcode = '22023';
    end if;
    if player_ref is not null and not exists (
      select 1 from public.tournament_players p join public.tournament_teams tt on tt.id = p.team_id
      where p.id = player_ref and tt.tournament_id = tournament
    ) then
      raise exception 'An award is for a player not in this tournament' using errcode = '22023';
    end if;
    insert into public.tournament_awards (tournament_id, kind, title, team_id, player_id, player_name, note, position)
    values (tournament, r.a ->> 'kind', left(nullif(trim(r.a ->> 'title'), ''), 60), team_ref, player_ref,
            coalesce((select name from public.tournament_players where id = player_ref),
                     left(nullif(trim(r.a ->> 'player_name'), ''), 80)),
            left(nullif(trim(r.a ->> 'note'), ''), 200), r.n);
  end loop;
end;
$$;

-- An announcement on the tournament's page; every team that registered
-- hears it. Returns its ID.
create or replace function public.post_announcement(tournament uuid, title text, body text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  announcement uuid;
begin
  if not public.can_manage_tournament(tournament) or not public.is_active_profile(me) then
    raise exception 'Only the tournament''s manager can post announcements' using errcode = '42501';
  end if;
  if nullif(trim(title), '') is null then
    raise exception 'Give the announcement a title' using errcode = '22023';
  end if;
  insert into public.tournament_announcements (tournament_id, title, body, created_by)
  values (tournament, left(trim(title), 100), left(nullif(trim(body), ''), 2000), me)
  returning id into announcement;
  if exists (select 1 from public.tournaments where id = tournament and status <> 'draft') then
    perform public.notify_tournament_teams(tournament, 'tournament_announcement',
      public.tournament_notice(tournament, jsonb_build_object('title', left(trim(title), 100),
        'body', left(nullif(trim(body), ''), 300))),
      me, array['pending', 'approved', 'waitlisted']);
  end if;
  return announcement;
end;
$$;

create or replace function public.delete_announcement(announcement uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.tournament_announcements a
  where a.id = announcement and public.can_manage_tournament(a.tournament_id)
    and public.is_active_profile((select auth.uid()));
  if not found then
    raise exception 'No announcement with this ID' using errcode = 'P0002';
  end if;
end;
$$;

-- A rules document or other file (uploaded to tournament-files), or a link.
create or replace function public.add_tournament_document(tournament uuid, title text, url text, file_type text default 'pdf')
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  document uuid;
begin
  if not public.can_manage_tournament(tournament) or not public.is_active_profile((select auth.uid())) then
    raise exception 'Only the tournament''s manager can add documents' using errcode = '42501';
  end if;
  insert into public.tournament_documents (tournament_id, title, url, file_type)
  values (tournament, left(trim(title), 100), trim(url), file_type)
  returning id into document;
  return document;
end;
$$;

create or replace function public.remove_tournament_document(document uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.tournament_documents d
  where d.id = document and public.can_manage_tournament(d.tournament_id)
    and public.is_active_profile((select auth.uid()));
  if not found then
    raise exception 'No document with this ID' using errcode = 'P0002';
  end if;
end;
$$;

-- The next season of a tournament played every year: a new draft with the
-- same settings, grounds, fees, officials and documents, from [first_day]
-- to [last_day] (registration moves with them). Past seasons stay, with
-- their results and winners. Returns the new season's ID.
create or replace function public.start_next_season(tournament uuid, first_day date, last_day date,
                                                    season_name text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  t public.tournaments;
  shift interval;
  series uuid;
  next_season uuid;
begin
  select * into t from public.tournaments where id = tournament for update;
  if not found or not public.can_manage_tournament(tournament) or not public.is_active_profile(me) then
    raise exception 'No tournament with this ID' using errcode = 'P0002';
  end if;
  if first_day is null or last_day is null or last_day < first_day or last_day - first_day > 60 then
    raise exception 'A season is 1 to 61 days' using errcode = '22023';
  end if;
  -- A player's: they ask the ground's manager for its days again.
  if t.organizer_id is not null then
    if not public.is_listed_venue(t.venue_id) then
      raise exception 'This ground isn''t taking bookings now' using errcode = 'KH402';
    end if;
    if first_day < (now() at time zone 'Asia/Thimphu')::date then
      raise exception 'The first day has passed: choose days from today on' using errcode = '22023';
    end if;
  end if;
  shift := make_interval(days => first_day - t.starts_on);
  series := coalesce(t.series_id, t.id);
  update public.tournaments set series_id = series, is_recurring = true where id = tournament;

  insert into public.tournaments (
    venue_id, series_id, season, is_recurring, name, sport, description, banner_url, logo_url, format, starts_on,
    ends_on, day_start_minute, day_end_minute, half_minutes, half_time_minutes, break_minutes, rest_minutes,
    extra_time_minutes, max_teams, squad_min, squad_max, group_count, advance_per_group, league_rounds,
    third_place_match, registration_opens_at, registration_closes_at, entry_fee_nu, fee_required, payment_info,
    terms, rules, yellow_card_limit, red_card_ban, created_by,
    organizer_id, organizer_name, organizer_phone, ground_request
  )
  values (
    t.venue_id, series, coalesce(nullif(trim(season_name), ''), extract(year from first_day)::text), true, t.name,
    t.sport, t.description, t.banner_url, t.logo_url, t.format, first_day, last_day, t.day_start_minute,
    t.day_end_minute, t.half_minutes, t.half_time_minutes, t.break_minutes, t.rest_minutes, t.extra_time_minutes,
    t.max_teams, t.squad_min, t.squad_max, t.group_count, t.advance_per_group, t.league_rounds,
    t.third_place_match, t.registration_opens_at + shift, t.registration_closes_at + shift, t.entry_fee_nu,
    t.fee_required, t.payment_info, t.terms, t.rules, t.yellow_card_limit, t.red_card_ban, me,
    t.organizer_id, t.organizer_name, t.organizer_phone, case when t.organizer_id is not null then 'pending' end
  )
  returning id into next_season;

  insert into public.tournament_pitches (tournament_id, ground_id, position)
  select next_season, p.ground_id, p.position from public.tournament_pitches p
  join public.grounds g on g.id = p.ground_id
  where p.tournament_id = tournament
    and (public.can_manage_ground(p.ground_id) or (t.organizer_id is not null and g.is_active));
  if t.organizer_id is not null then
    insert into public.tournament_ground_requests (tournament_id) values (next_season);
    perform public.notify_ground_manager(next_season, 'tournament_ground_request', me);
  end if;
  insert into public.tournament_fees (tournament_id, name, amount_nu, optional, position)
  select next_season, f.name, f.amount_nu, f.optional, f.position from public.tournament_fees f
  where f.tournament_id = tournament;
  insert into public.tournament_officials (tournament_id, name, phone, role)
  select next_season, o.name, o.phone, o.role from public.tournament_officials o where o.tournament_id = tournament;
  insert into public.tournament_documents (tournament_id, title, url, file_type)
  select next_season, d.title, d.url, d.file_type from public.tournament_documents d where d.tournament_id = tournament;
  return next_season;
end;
$$;

-- What already has time on the tournament's grounds from [first_day] to
-- [last_day] (Bhutan days, up to 62): bookings and blocked time (not its
-- own), regular bookings, and other tournaments' matches. The app plans
-- the fixtures around them. The manager only.
create or replace function public.tournament_busy_times(tournament uuid, first_day date, last_day date)
returns table (ground_id uuid, start_time timestamptz, end_time timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select b.ground_id, b.starts_at, b.ends_at
  from public.ground_bookings b
  join public.tournament_pitches p on p.ground_id = b.ground_id and p.tournament_id = tournament
  where public.can_manage_tournament(tournament)
    and last_day - first_day between 0 and 62
    and b.status in ('pending', 'confirmed')
    and not (b.status = 'pending' and (b.created_at < now() - interval '12 hours' or b.starts_at <= now()))
    and b.tournament_id is distinct from tournament
    and b.starts_at < (last_day + 1)::timestamp at time zone 'Asia/Thimphu'
    and b.ends_at > first_day::timestamp at time zone 'Asia/Thimphu'
  union all
  select r.ground_id,
         (d.day + make_interval(hours => r.start_hour)) at time zone 'Asia/Thimphu',
         (d.day + make_interval(hours => r.end_hour)) at time zone 'Asia/Thimphu'
  from public.ground_regular_bookings r
  join public.tournament_pitches p on p.ground_id = r.ground_id and p.tournament_id = tournament
  cross join generate_series(first_day::timestamp, last_day::timestamp, interval '1 day') d(day)
  where public.can_manage_tournament(tournament)
    and last_day - first_day between 0 and 62
    and r.weekday = extract(dow from d.day)::int
  union all
  select m.ground_id, m.starts_at, m.ends_at
  from public.tournament_matches m
  join public.tournament_pitches p on p.ground_id = m.ground_id and p.tournament_id = tournament
  where public.can_manage_tournament(tournament)
    and last_day - first_day between 0 and 62
    and m.tournament_id <> tournament
    and m.starts_at < (last_day + 1)::timestamp at time zone 'Asia/Thimphu'
    and m.ends_at > first_day::timestamp at time zone 'Asia/Thimphu'
  order by 1, 2;
$$;

revoke execute on function
  public.save_tournament(uuid, jsonb),
  public.set_tournament_status(uuid, text),
  public.delete_tournament(uuid),
  public.save_team(uuid, uuid, jsonb),
  public.set_team_status(uuid, text, text),
  public.set_team_payment_ref(uuid, text),
  public.record_team_payment(uuid, int, text, text, text, uuid[]),
  public.set_team_logo(uuid, text),
  public.remove_team_payment(uuid),
  public.save_groups(uuid, jsonb, jsonb),
  public.save_fixtures(uuid, jsonb),
  public.update_match(uuid, jsonb),
  public.swap_matches(uuid, uuid),
  public.save_match_result(uuid, jsonb, jsonb),
  public.clear_match_result(uuid, jsonb),
  public.save_officials(uuid, jsonb),
  public.get_tournament_officials(uuid),
  public.save_awards(uuid, jsonb),
  public.post_announcement(uuid, text, text),
  public.delete_announcement(uuid),
  public.add_tournament_document(uuid, text, text, text),
  public.remove_tournament_document(uuid),
  public.start_next_season(uuid, date, date, text),
  public.tournament_busy_times(uuid, date, date),
  public.answer_ground_request(uuid, boolean, text, int)
  from public, anon;
grant execute on function
  public.save_tournament(uuid, jsonb),
  public.set_tournament_status(uuid, text),
  public.delete_tournament(uuid),
  public.answer_ground_request(uuid, boolean, text, int),
  public.save_team(uuid, uuid, jsonb),
  public.set_team_status(uuid, text, text),
  public.set_team_payment_ref(uuid, text),
  public.record_team_payment(uuid, int, text, text, text, uuid[]),
  public.set_team_logo(uuid, text),
  public.remove_team_payment(uuid),
  public.save_groups(uuid, jsonb, jsonb),
  public.save_fixtures(uuid, jsonb),
  public.update_match(uuid, jsonb),
  public.swap_matches(uuid, uuid),
  public.save_match_result(uuid, jsonb, jsonb),
  public.clear_match_result(uuid, jsonb),
  public.save_officials(uuid, jsonb),
  public.get_tournament_officials(uuid),
  public.save_awards(uuid, jsonb),
  public.post_announcement(uuid, text, text),
  public.delete_announcement(uuid),
  public.add_tournament_document(uuid, text, text, text),
  public.remove_tournament_document(uuid),
  public.start_next_season(uuid, date, date, text),
  public.tournament_busy_times(uuid, date, date)
  to authenticated;

-- 16e. Storage: tournament-files (public) for banners, logos, team logos
-- and rules documents. Managers, admins and players who organize a
-- tournament upload images and PDFs, other players their team's logo
-- (images only), each into their own <user-id>/ folder.
-- The files belong to the tournament, so deleting the account that
-- uploaded one keeps it (delete-account).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('tournament-files', 'tournament-files', true, 10485760,
        array['image/jpeg', 'image/png', 'image/webp', 'application/pdf'])
on conflict (id) do nothing;

drop policy if exists "storage: tournament files upload into own folder" on storage.objects;
create policy "storage: tournament files upload into own folder"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'tournament-files'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and (select public.is_active_profile((select auth.uid())))
    and (
      (select public.is_admin()) or (select public.is_venue_manager())
      or ((select public.has_role('player')) and lower(storage.extension(name)) in ('jpg', 'jpeg', 'png', 'webp'))
      or exists (select 1 from public.tournaments t where t.organizer_id = (select auth.uid()))
    )
  );

-- ---------------------------------------------------------------------
-- 17. Inventory: a ground's equipment
-- ---------------------------------------------------------------------
-- A ground's manager (and admins) keeps track of what the ground has:
-- balls, bibs, cones, goals and nets, first aid, things for looking after
-- the ground, and anything else.
--   items:    how many of each there are, how many of those are damaged,
--             and the number at which it's running low (the app warns once
--             there are that many usable or fewer, and suggests how many to
--             buy). save_inventory_item, add_inventory_items (a starter set
--             at once), adjust_inventory_item (+ and -), set_inventory_damage
--             (damaged, repaired, thrown away), remove_inventory_item.
--   lending:  balls and bibs lent to a team for their game
--             (lend_inventory), until they're back (return_inventory, with
--             any damaged or lost). Lent ones are still counted; only those
--             on the shelf (not damaged, not lent) can be lent.
--   history:  every change, who made it and when (venue_inventory_events,
--             read with inventory_history). Quick + and - taps by the same
--             person count as one change.
-- Only the ground's manager and admins see or change any of it; players
-- never do. Only the functions in 17c change it, and each checks who is
-- calling. Errors the app explains: KH451, not that many on the shelf;
-- KH452, some are lent out (to remove an item, or to count fewer than are
-- lent); 22023, something else isn't allowed.

-- 17a. Tables.
create table if not exists public.venue_inventory_items (
  id          uuid primary key default gen_random_uuid(),
  venue_id    uuid not null references public.venues (id) on delete cascade,
  name        text not null check (char_length(trim(name)) between 1 and 80),
  category    text not null default 'other'
              check (category in ('ball', 'bibs', 'cones', 'goals', 'first_aid', 'ground_care', 'other')),
  quantity    int not null default 0 check (quantity between 0 and 100000), -- lent and damaged ones too
  damaged     int not null default 0 check (damaged >= 0),
  low_at      int check (low_at between 1 and 100000), -- null: never warn
  note        text check (char_length(note) <= 300),   -- e.g. 'Size 5, in the store room'
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  check (damaged <= quantity)
);
create index if not exists venue_inventory_items_venue_idx on public.venue_inventory_items (venue_id);

drop trigger if exists venue_inventory_items_updated_at on public.venue_inventory_items;
create trigger venue_inventory_items_updated_at before update on public.venue_inventory_items
  for each row execute function public.set_updated_at();

-- Items lent to a team (or anyone), one row per item; those lent together
-- share [group_id]. Open until [returned_at]. [booking_id]: the game they
-- were lent for, if any; [due_at]: when they should be back (null: no set
-- time). On return, [damaged_on_return] and [lost] of [quantity] weren't
-- back in good shape.
create table if not exists public.venue_inventory_loans (
  id                 uuid primary key default gen_random_uuid(),
  group_id           uuid not null,
  venue_id           uuid not null references public.venues (id) on delete cascade,
  item_id            uuid not null references public.venue_inventory_items (id) on delete cascade,
  quantity           int not null check (quantity between 1 and 100000),
  borrower           text not null check (char_length(trim(borrower)) between 1 and 100),
  phone              text check (phone ~ '^\+[0-9]{8,15}$'),
  booking_id         uuid references public.ground_bookings (id) on delete set null,
  due_at             timestamptz,
  note               text check (char_length(note) <= 300),
  lent_by            uuid references public.profiles (id) on delete set null,
  lent_at            timestamptz not null default now(),
  returned_at        timestamptz,
  damaged_on_return  int not null default 0 check (damaged_on_return >= 0),
  lost               int not null default 0 check (lost >= 0),
  check (damaged_on_return + lost <= quantity)
);
create index if not exists venue_inventory_loans_venue_idx on public.venue_inventory_loans (venue_id, returned_at);
create index if not exists venue_inventory_loans_item_idx on public.venue_inventory_loans (item_id) where returned_at is null;

-- Every change to an item: [kind], how many ([amount]: signed for 'added',
-- 'edited' and 'adjusted', the change in the count; otherwise how many it
-- was about), [detail] (who borrowed them), and the item's counts after it.
create table if not exists public.venue_inventory_events (
  id          uuid primary key default gen_random_uuid(),
  venue_id    uuid not null references public.venues (id) on delete cascade,
  item_id     uuid not null references public.venue_inventory_items (id) on delete cascade,
  kind        text not null check (kind in ('added', 'edited', 'adjusted', 'damaged', 'repaired', 'discarded',
                                            'lent', 'returned', 'lost')),
  amount      int not null default 0,
  detail      text check (char_length(detail) <= 100),
  quantity    int not null,
  damaged     int not null,
  by_user     uuid references public.profiles (id) on delete set null,
  created_at  timestamptz not null default clock_timestamp() -- in order, within one call too
);
create index if not exists venue_inventory_events_venue_idx on public.venue_inventory_events (venue_id, created_at desc);
create index if not exists venue_inventory_events_item_idx on public.venue_inventory_events (item_id, created_at desc);

-- 17b. Who can do what: the venue's manager and admins read; only the
-- functions in 17c change anything. (A first draft of this section let them
-- change items in the table itself: taken back here.)
alter table public.venue_inventory_items  enable row level security;
alter table public.venue_inventory_loans  enable row level security;
alter table public.venue_inventory_events enable row level security;
revoke all on public.venue_inventory_items, public.venue_inventory_loans, public.venue_inventory_events
  from anon, authenticated;
grant select on public.venue_inventory_items, public.venue_inventory_loans, public.venue_inventory_events
  to authenticated;

drop policy if exists "venue_inventory_items: the manager and admins add" on public.venue_inventory_items;
drop policy if exists "venue_inventory_items: the manager and admins edit" on public.venue_inventory_items;
drop policy if exists "venue_inventory_items: the manager and admins remove" on public.venue_inventory_items;

drop policy if exists "venue_inventory_items: the manager and admins read" on public.venue_inventory_items;
create policy "venue_inventory_items: the manager and admins read"
  on public.venue_inventory_items for select to authenticated
  using (public.can_manage_venue(venue_id));

drop policy if exists "venue_inventory_loans: the manager and admins read" on public.venue_inventory_loans;
create policy "venue_inventory_loans: the manager and admins read"
  on public.venue_inventory_loans for select to authenticated
  using (public.can_manage_venue(venue_id));

drop policy if exists "venue_inventory_events: the manager and admins read" on public.venue_inventory_events;
create policy "venue_inventory_events: the manager and admins read"
  on public.venue_inventory_events for select to authenticated
  using (public.can_manage_venue(venue_id));

-- 17c. Functions the app calls.

-- Only they call it: the caller runs [venue] and isn't deactivated.
create or replace function public.check_inventory_access(venue uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if venue is null or not public.can_manage_venue(venue) or not public.is_active_profile((select auth.uid())) then
    raise exception 'Only the ground''s manager can change its inventory' using errcode = '42501';
  end if;
end;
$$;

-- Only they call it: how many of [item] are lent out now.
create or replace function public.inventory_lent_out(item uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(sum(l.quantity), 0)::int
  from public.venue_inventory_loans l
  where l.item_id = item and l.returned_at is null;
$$;

-- Only they call it: notes a change to [item] in its history, with its
-- counts now.
create or replace function public.log_inventory_event(item uuid, kind text, amount int, detail text default null)
returns void
language sql
security definer
set search_path = ''
as $$
  insert into public.venue_inventory_events (venue_id, item_id, kind, amount, detail, quantity, damaged, by_user)
  select i.venue_id, i.id, log_inventory_event.kind, log_inventory_event.amount,
         left(log_inventory_event.detail, 100), i.quantity, i.damaged, (select auth.uid())
  from public.venue_inventory_items i
  where i.id = log_inventory_event.item;
$$;

-- Adds an item to [venue] when [item] is null, else saves the changes to
-- that one. Returns its ID. KH452: fewer than are lent out, with the
-- damaged ones.
create or replace function public.save_inventory_item(
  venue uuid,
  item uuid,
  name text,
  category text,
  quantity int,
  damaged int,
  low_at int,
  note text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  old_quantity int;
  item_venue uuid;
  saved uuid;
begin
  if item is null then
    perform public.check_inventory_access(venue);
    insert into public.venue_inventory_items (venue_id, name, category, quantity, damaged, low_at, note)
    values (venue, trim(save_inventory_item.name), save_inventory_item.category, save_inventory_item.quantity,
            coalesce(save_inventory_item.damaged, 0), save_inventory_item.low_at,
            nullif(trim(save_inventory_item.note), ''))
    returning id into saved;
    perform public.log_inventory_event(saved, 'added', save_inventory_item.quantity);
    return saved;
  end if;

  select i.quantity, i.venue_id into old_quantity, item_venue
  from public.venue_inventory_items i where i.id = item for update;
  perform public.check_inventory_access(item_venue);
  if save_inventory_item.quantity < coalesce(save_inventory_item.damaged, 0) + public.inventory_lent_out(item) then
    raise exception 'Some of them are lent out' using errcode = 'KH452';
  end if;
  update public.venue_inventory_items i
  set name = trim(save_inventory_item.name),
      category = save_inventory_item.category,
      quantity = save_inventory_item.quantity,
      damaged = coalesce(save_inventory_item.damaged, 0),
      low_at = save_inventory_item.low_at,
      note = nullif(trim(save_inventory_item.note), '')
  where i.id = item;
  perform public.log_inventory_event(item, 'edited', save_inventory_item.quantity - old_quantity);
  return item;
end;
$$;

-- Adds several items to [venue] at once (a starter set): [items] is a list
-- of {name, category, quantity, low_at}. All of them, or none. Returns how
-- many were added.
create or replace function public.add_inventory_items(venue uuid, items jsonb)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  entry jsonb;
  added uuid;
  n int := 0;
begin
  perform public.check_inventory_access(venue);
  for entry in select * from jsonb_array_elements(coalesce(items, '[]'::jsonb)) loop
    insert into public.venue_inventory_items (venue_id, name, category, quantity, low_at)
    values (venue, trim(entry ->> 'name'), coalesce(entry ->> 'category', 'other'),
            coalesce((entry ->> 'quantity')::int, 0), (entry ->> 'low_at')::int)
    returning id into added;
    perform public.log_inventory_event(added, 'added', coalesce((entry ->> 'quantity')::int, 0));
    n := n + 1;
  end loop;
  return n;
end;
$$;

-- Adds [change] to an item's count, or takes it away when negative: never
-- fewer than are lent out (or 0), and damaged ones stay at most the rest.
-- Returns the new count. One person's taps within two minutes of each other
-- are one change in its history.
create or replace function public.adjust_inventory_item(item uuid, change int)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  old_quantity int;
  item_venue uuid;
  out_now int;
  new_quantity int;
  latest public.venue_inventory_events;
begin
  select i.quantity, i.venue_id into old_quantity, item_venue
  from public.venue_inventory_items i where i.id = item for update;
  perform public.check_inventory_access(item_venue);
  out_now := public.inventory_lent_out(item);
  new_quantity := least(greatest(old_quantity + change, out_now, 0), 100000);
  if new_quantity = old_quantity then
    return new_quantity;
  end if;
  update public.venue_inventory_items i
  set quantity = new_quantity,
      damaged = least(i.damaged, new_quantity - out_now)
  where i.id = item;

  select * into latest from public.venue_inventory_events e
  where e.item_id = item order by e.created_at desc limit 1;
  if latest.kind = 'adjusted' and latest.by_user = me and latest.created_at > now() - interval '2 minutes' then
    if latest.amount + (new_quantity - old_quantity) = 0 then
      delete from public.venue_inventory_events where id = latest.id; -- back where it was
    else
      update public.venue_inventory_events e
      set amount = e.amount + (new_quantity - old_quantity),
          quantity = new_quantity,
          damaged = (select i.damaged from public.venue_inventory_items i where i.id = item),
          created_at = clock_timestamp()
      where e.id = latest.id;
    end if;
  else
    perform public.log_inventory_event(item, 'adjusted', new_quantity - old_quantity);
  end if;
  return new_quantity;
end;
$$;

-- [amount] of an item are damaged ([action] 'damaged': only ones on the
-- shelf, KH451), repaired ('repaired'), or damaged ones thrown away
-- ('discarded': they're no longer counted).
create or replace function public.set_inventory_damage(item uuid, action text, amount int)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  it public.venue_inventory_items;
begin
  select * into it from public.venue_inventory_items i where i.id = item for update;
  perform public.check_inventory_access(it.venue_id);
  if amount is null or amount < 1 then
    raise exception 'Choose how many' using errcode = '22023';
  end if;
  if action = 'damaged' then
    if amount > it.quantity - it.damaged - public.inventory_lent_out(item) then
      raise exception 'Not that many on the shelf' using errcode = 'KH451';
    end if;
    update public.venue_inventory_items set damaged = damaged + amount where id = item;
  elsif action in ('repaired', 'discarded') then
    if amount > it.damaged then
      raise exception 'Not that many are damaged' using errcode = '22023';
    end if;
    update public.venue_inventory_items
    set damaged = damaged - amount,
        quantity = quantity - case when action = 'discarded' then amount else 0 end
    where id = item;
  else
    raise exception 'Unknown action: %', action using errcode = '22023';
  end if;
  perform public.log_inventory_event(item, action, amount);
end;
$$;

-- Removes an item and its history. KH452: some are lent out (mark them
-- returned first).
create or replace function public.remove_inventory_item(item uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  item_venue uuid;
begin
  select i.venue_id into item_venue from public.venue_inventory_items i where i.id = item for update;
  perform public.check_inventory_access(item_venue);
  if public.inventory_lent_out(item) > 0 then
    raise exception 'Some of them are lent out' using errcode = 'KH452';
  end if;
  delete from public.venue_inventory_items where id = item;
end;
$$;

-- Lends items at [venue] to [borrower] (a team, or anyone): [items] is a
-- list of {item, quantity}, all of them or none. [booking]: the game
-- they're for, if any; [due_at]: when they should be back. KH451: not that
-- many on the shelf. Returns the loans' group ID.
create or replace function public.lend_inventory(
  venue uuid,
  items jsonb,
  borrower text,
  phone text,
  booking uuid,
  due_at timestamptz,
  note text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  grp uuid := gen_random_uuid();
  who text := left(nullif(trim(borrower), ''), 100);
  entry jsonb;
  it public.venue_inventory_items;
  wanted int;
begin
  perform public.check_inventory_access(venue);
  if who is null then
    raise exception 'Enter who they''re lent to' using errcode = '22023';
  end if;
  if booking is not null and not exists (
    select 1 from public.ground_bookings b join public.grounds g on g.id = b.ground_id
    where b.id = booking and g.venue_id = venue
  ) then
    raise exception 'Not a booking at this ground' using errcode = '22023';
  end if;
  if jsonb_array_length(coalesce(items, '[]'::jsonb)) = 0 then
    raise exception 'Choose what to lend' using errcode = '22023';
  end if;
  for entry in select * from jsonb_array_elements(items) loop
    wanted := (entry ->> 'quantity')::int;
    select * into it from public.venue_inventory_items i
    where i.id = (entry ->> 'item')::uuid and i.venue_id = venue
    for update;
    if it.id is null or wanted is null or wanted < 1 then
      raise exception 'Choose what to lend' using errcode = '22023';
    end if;
    if wanted > it.quantity - it.damaged - public.inventory_lent_out(it.id) then
      raise exception 'Not that many on the shelf' using errcode = 'KH451';
    end if;
    insert into public.venue_inventory_loans
      (group_id, venue_id, item_id, quantity, borrower, phone, booking_id, due_at, note, lent_by)
    values (grp, venue, it.id, wanted, who, nullif(trim(phone), ''), booking, due_at,
            nullif(trim(note), ''), (select auth.uid()));
    perform public.log_inventory_event(it.id, 'lent', wanted, who);
  end loop;
  return grp;
end;
$$;

-- Marks everything lent in [loan_group] back. [items]: a list of {loan,
-- damaged, lost} for loans that didn't all come back in good shape (the
-- rest did). Damaged ones are counted as damaged; lost ones are no longer
-- counted. Loans already back are left as they are, so a second tap
-- changes nothing.
create or replace function public.return_inventory(loan_group uuid, items jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  loan public.venue_inventory_loans;
  entry jsonb;
  hurt int;
  gone int;
begin
  for loan in
    select * from public.venue_inventory_loans l
    where l.group_id = loan_group and l.returned_at is null
    for update
  loop
    perform public.check_inventory_access(loan.venue_id);
    select e into entry from jsonb_array_elements(coalesce(items, '[]'::jsonb)) e
    where (e ->> 'loan')::uuid = loan.id;
    hurt := greatest(coalesce((entry ->> 'damaged')::int, 0), 0);
    gone := greatest(coalesce((entry ->> 'lost')::int, 0), 0);
    if hurt + gone > loan.quantity then
      raise exception 'More damaged and lost than were lent' using errcode = '22023';
    end if;
    update public.venue_inventory_loans
    set returned_at = now(), damaged_on_return = hurt, lost = gone
    where id = loan.id;
    update public.venue_inventory_items
    set quantity = quantity - gone,
        damaged = damaged + hurt
    where id = loan.item_id;
    perform public.log_inventory_event(loan.item_id, 'returned', loan.quantity - gone, loan.borrower);
    if hurt > 0 then
      perform public.log_inventory_event(loan.item_id, 'damaged', hurt, loan.borrower);
    end if;
    if gone > 0 then
      perform public.log_inventory_event(loan.item_id, 'lost', gone, loan.borrower);
    end if;
  end loop;
end;
$$;

-- The latest changes at [venue] (or to one [item]), newest first, with the
-- item's name and who made each.
create or replace function public.inventory_history(venue uuid, item uuid default null, max_rows int default 100)
returns table (
  id uuid, item_id uuid, item_name text, kind text, amount int, detail text,
  quantity int, damaged int, by_name text, created_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select e.id, e.item_id, i.name, e.kind, e.amount, e.detail, e.quantity, e.damaged, p.full_name, e.created_at
  from public.venue_inventory_events e
  join public.venue_inventory_items i on i.id = e.item_id
  left join public.profiles p on p.id = e.by_user
  where e.venue_id = venue
    and (item is null or e.item_id = item)
    and public.can_manage_venue(venue)
  order by e.created_at desc
  limit least(greatest(coalesce(max_rows, 100), 1), 500);
$$;

revoke execute on function
  public.check_inventory_access(uuid),
  public.inventory_lent_out(uuid),
  public.log_inventory_event(uuid, text, int, text)
  from public, anon, authenticated;

revoke execute on function
  public.save_inventory_item(uuid, uuid, text, text, int, int, int, text),
  public.add_inventory_items(uuid, jsonb),
  public.adjust_inventory_item(uuid, int),
  public.set_inventory_damage(uuid, text, int),
  public.remove_inventory_item(uuid),
  public.lend_inventory(uuid, jsonb, text, text, uuid, timestamptz, text),
  public.return_inventory(uuid, jsonb),
  public.inventory_history(uuid, uuid, int)
  from public, anon;
grant execute on function
  public.save_inventory_item(uuid, uuid, text, text, int, int, int, text),
  public.add_inventory_items(uuid, jsonb),
  public.adjust_inventory_item(uuid, int),
  public.set_inventory_damage(uuid, text, int),
  public.remove_inventory_item(uuid),
  public.lend_inventory(uuid, jsonb, text, text, uuid, timestamptz, text),
  public.return_inventory(uuid, jsonb),
  public.inventory_history(uuid, uuid, int)
  to authenticated;

-- ---------------------------------------------------------------------
-- 18. Billing, made easier: managers say they've paid
-- ---------------------------------------------------------------------
-- A ground's manager pays Kuzu Help (mBoB, mPay, a bank transfer, cash),
-- then says so in the app (claim_subscription_payment): the amount, how,
-- the journal number, and a photo of the receipt if they like (the private
-- payment-proofs bucket). Admins see it under Billing (To check), with the
-- photo, and either approve it in one tap (approve_payment_claim: the next
-- month is recorded with those details, as record_subscription_payment
-- does, and its invoice goes out) or reject it with a reason
-- (reject_payment_claim), which the manager reads. As with recording a
-- payment, a manager can say they've paid from the last 7 days of their
-- period (or once it has ended), and one claim waits at a time for each
-- ground (KH412); a claim still waiting can be withdrawn
-- (withdraw_payment_claim). Admins can also remind a ground's manager to
-- pay (remind_subscription_payment), once a day at most for each ground
-- (KH429).
-- Notifications: admins, a payment to check ('subscription_claim'); the
-- manager, a claim rejected ('subscription_claim_rejected') and a reminder
-- ('subscription_reminder'). An approved claim is a recorded payment, so
-- the manager gets section 14's 'subscription_updated', with its invoice.

-- 18a. Tables.
create table if not exists public.venue_payment_claims (
  id                 uuid primary key default gen_random_uuid(),
  venue_id           uuid not null references public.venues (id) on delete cascade,
  amount_nu          int not null check (amount_nu between 1 and 1000000),
  payment_method     text not null
                     check (payment_method in ('mbob_transfer', 'mpay_transfer', 'bank_transfer', 'cash', 'other')),
  payment_reference  text check (char_length(payment_reference) <= 60), -- the journal number
  note               text check (char_length(note) <= 300),
  proof_path         text check (char_length(proof_path) <= 300),      -- in payment-proofs
  status             text not null default 'pending'
                     check (status in ('pending', 'approved', 'rejected', 'withdrawn')),
  admin_note         text check (char_length(admin_note) <= 300),      -- why it was rejected
  period_id          uuid references public.venue_subscription_periods (id) on delete set null, -- the month recorded
  claimed_by         uuid references public.profiles (id) on delete set null,
  decided_by         uuid references public.profiles (id) on delete set null,
  decided_at         timestamptz,
  created_at         timestamptz not null default now()
);
create index if not exists venue_payment_claims_venue_idx on public.venue_payment_claims (venue_id, created_at desc);
create unique index if not exists venue_payment_claims_one_pending
  on public.venue_payment_claims (venue_id) where status = 'pending';

-- 18b. Who can do what: the ground's manager and admins read its claims;
-- only the functions in 18c change them.
alter table public.venue_payment_claims enable row level security;
revoke all on public.venue_payment_claims from anon, authenticated;
grant select on public.venue_payment_claims to authenticated;

drop policy if exists "venue_payment_claims: the manager and admins read" on public.venue_payment_claims;
create policy "venue_payment_claims: the manager and admins read"
  on public.venue_payment_claims for select to authenticated
  using (public.can_manage_venue(venue_id));

-- 18c. Functions the app calls.

-- The manager says they've paid for the next month: [amount] in Ngultrum,
-- how ([method]: a payment_method value), the journal number ([reference]:
-- needed for a transfer), a [note], and [proof], the receipt's photo in
-- their payment-proofs folder. Postgres error KH409: it's too early (more
-- than 7 days left); KH412: one is waiting already. Returns its ID.
create or replace function public.claim_subscription_payment(
  venue uuid,
  amount int,
  method text,
  reference text default null,
  note text default null,
  proof text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  v public.venues;
  ref text := left(nullif(trim(reference), ''), 60);
  photo text := nullif(trim(proof), '');
  claim uuid;
begin
  select * into v from public.venues x where x.id = venue for update;
  if not found or v.manager_id is distinct from me or not public.is_active_profile(me) then
    raise exception 'Only the ground''s manager says they''ve paid' using errcode = '42501';
  end if;
  if amount is null or amount not between 1 and 1000000 then
    raise exception 'The amount is 1 to 1,000,000 Ngultrum' using errcode = '22023';
  end if;
  if method is null or method not in ('mbob_transfer', 'mpay_transfer', 'bank_transfer', 'cash', 'other') then
    raise exception 'Say how it was paid' using errcode = '22023';
  end if;
  if ref is null and method in ('mbob_transfer', 'mpay_transfer', 'bank_transfer') then
    raise exception 'Enter the journal number of the transfer' using errcode = '22023';
  end if;
  if photo is not null and split_part(photo, '/', 1) <> me::text then
    raise exception 'The receipt''s photo is one you uploaded' using errcode = '22023';
  end if;
  if v.subscription_ends_at > now() + interval '7 days' then
    raise exception 'Paid until %: the next month is paid from its last 7 days', v.subscription_ends_at
      using errcode = 'KH409';
  end if;

  begin
    insert into public.venue_payment_claims (venue_id, amount_nu, payment_method, payment_reference, note, proof_path,
                                             claimed_by)
    values (venue, amount, method, ref, left(nullif(trim(note), ''), 300), photo, me)
    returning id into claim;
  exception when unique_violation then
    raise exception 'A payment is already waiting to be checked' using errcode = 'KH412';
  end;

  perform public.add_admin_notification('subscription_claim',
    jsonb_build_object(
      'venue_id', v.id,
      'venue_name', v.name,
      'claim_id', claim,
      'amount_nu', amount,
      'payment_method', method,
      'reference', ref,
      'fee_nu', v.subscription_fee_nu,
      'ends_at', v.subscription_ends_at),
    me);
  return claim;
end;
$$;

-- The manager takes back a claim still waiting (a wrong number, say), to
-- send it again.
create or replace function public.withdraw_payment_claim(claim uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.venue_payment_claims c
  set status = 'withdrawn', decided_by = (select auth.uid()), decided_at = now()
  where c.id = claim
    and c.status = 'pending'
    and exists (select 1 from public.venues v where v.id = c.venue_id and v.manager_id = (select auth.uid()))
    and public.is_active_profile((select auth.uid()));
  if not found then
    raise exception 'No payment waiting with this ID' using errcode = 'P0002';
  end if;
end;
$$;

-- Admins approve a claim: the next month is recorded with its amount (or
-- [amount], when what came in was different), how it was paid, its journal
-- number and note, as record_subscription_payment does (KH409 and all), and
-- the invoice goes to the manager. Returns the month's period ID.
create or replace function public.approve_payment_claim(claim uuid, amount int default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  c public.venue_payment_claims;
  period uuid;
begin
  if not public.is_admin() or not public.is_active_profile((select auth.uid())) then
    raise exception 'Only admins check payments' using errcode = '42501';
  end if;
  select * into c from public.venue_payment_claims x where x.id = claim for update;
  if not found or c.status <> 'pending' then
    raise exception 'No payment waiting with this ID' using errcode = 'P0002';
  end if;
  period := public.record_subscription_payment(c.venue_id, coalesce(amount, c.amount_nu), c.payment_method,
                                               c.payment_reference, c.note);
  update public.venue_payment_claims
  set status = 'approved', period_id = period, decided_by = (select auth.uid()), decided_at = now()
  where id = claim;
  return period;
end;
$$;

-- Admins reject a claim: [reason] is shown to the manager, who can say
-- they've paid again.
create or replace function public.reject_payment_claim(claim uuid, reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  c public.venue_payment_claims;
  v public.venues;
  why text := left(nullif(trim(reason), ''), 300);
begin
  if not public.is_admin() or not public.is_active_profile((select auth.uid())) then
    raise exception 'Only admins check payments' using errcode = '42501';
  end if;
  if why is null then
    raise exception 'Say why, so the manager can put it right' using errcode = '22023';
  end if;
  select * into c from public.venue_payment_claims x where x.id = claim for update;
  if not found or c.status <> 'pending' then
    raise exception 'No payment waiting with this ID' using errcode = 'P0002';
  end if;
  update public.venue_payment_claims
  set status = 'rejected', admin_note = why, decided_by = (select auth.uid()), decided_at = now()
  where id = claim;
  select * into v from public.venues where id = c.venue_id;
  perform public.add_notification(v.manager_id, 'subscription_claim_rejected',
    jsonb_build_object(
      'venue_id', v.id,
      'venue_name', v.name,
      'claim_id', c.id,
      'amount_nu', c.amount_nu,
      'reference', c.payment_reference,
      'note', why),
    (select auth.uid()));
end;
$$;

-- Admins remind a ground's manager to pay: in the last 7 days of its
-- period, or once it has ended, and not while a payment of theirs waits to
-- be checked (22023). Once a day at most for each ground (KH429).
create or replace function public.remind_subscription_payment(venue uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v public.venues;
begin
  if not public.is_admin() or not public.is_active_profile((select auth.uid())) then
    raise exception 'Only admins send reminders' using errcode = '42501';
  end if;
  select * into v from public.venues x where x.id = venue for update;
  if not found then
    raise exception 'No venue with this ID' using errcode = 'P0002';
  end if;
  if v.manager_id is null then
    raise exception 'This ground has no manager to remind' using errcode = '22023';
  end if;
  if v.subscription_ends_at > now() + interval '7 days' then
    raise exception 'It isn''t due yet' using errcode = '22023';
  end if;
  if exists (select 1 from public.venue_payment_claims c where c.venue_id = venue and c.status = 'pending') then
    raise exception 'They''ve said they paid: check it under Billing' using errcode = '22023';
  end if;
  if exists (
    select 1 from public.notifications n
    where n.user_id = v.manager_id and n.type = 'subscription_reminder'
      and n.data ->> 'venue_id' = venue::text and n.created_at > now() - interval '20 hours'
  ) then
    raise exception 'They were reminded today already' using errcode = 'KH429';
  end if;
  perform public.add_notification(v.manager_id, 'subscription_reminder',
    jsonb_build_object(
      'venue_id', v.id,
      'venue_name', v.name,
      'kind', v.subscription_kind,
      'ends_at', v.subscription_ends_at,
      'fee_nu', v.subscription_fee_nu),
    (select auth.uid()));
end;
$$;

revoke execute on function
  public.claim_subscription_payment(uuid, int, text, text, text, text),
  public.withdraw_payment_claim(uuid),
  public.approve_payment_claim(uuid, int),
  public.reject_payment_claim(uuid, text),
  public.remind_subscription_payment(uuid)
  from public, anon;
grant execute on function
  public.claim_subscription_payment(uuid, int, text, text, text, text),
  public.withdraw_payment_claim(uuid),
  public.approve_payment_claim(uuid, int),
  public.reject_payment_claim(uuid, text),
  public.remind_subscription_payment(uuid)
  to authenticated;

-- 18d. Storage: payment-proofs (private) for photos of receipts. Managers
-- upload into their own <user-id>/ folder; they and admins read them. A
-- photo stays once a claim has it (it's part of the billing record, so
-- deleting the account keeps it, as delete-account keeps venue photos);
-- one no claim has (a claim that failed to send) its owner can delete.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('payment-proofs', 'payment-proofs', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

drop policy if exists "storage: payment proofs upload by managers" on storage.objects;
create policy "storage: payment proofs upload by managers"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'payment-proofs'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and (select public.is_active_profile((select auth.uid())))
    and (select public.is_venue_manager())
  );

drop policy if exists "storage: payment proofs read own, admins read all" on storage.objects;
create policy "storage: payment proofs read own, admins read all"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'payment-proofs'
    and ((storage.foldername(name))[1] = (select auth.uid())::text or (select public.is_admin()))
  );

drop policy if exists "storage: payment proofs delete own unused" on storage.objects;
create policy "storage: payment proofs delete own unused"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'payment-proofs'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and not exists (select 1 from public.venue_payment_claims c where c.proof_path = objects.name)
  );

-- ---------------------------------------------------------------------
-- 19. Opponents: a team that has the ground but no one to play
-- ---------------------------------------------------------------------
-- A team has booked the ground (in the app or by phone, or it's their
-- regular booking that day) but has no other team to play. A team that
-- booked in the app posts its game itself (ask_for_opponent): the team, the
-- time and a note for other teams, e.g. 'Friendly, 5-a-side, we share the
-- fee'; the ground's manager is told. The manager posts the others
-- (post_opponent_wanted), and can change any (publish_opponent_post).
-- Everyone, logged in or not, sees open posts (opponent_wanted) under Find a
-- match and on the ground's page; players ask to play (reply_to_opponent_post)
-- with their team and a phone number. The team that booked in the app sees
-- who asked (my_opponent_post_replies) and chooses one (choose_opponent);
-- the manager can choose too, or put in a team that called (set_opponent).
-- The other teams are told the match is taken. A chosen team that can't play
-- after all takes its request back (withdraw_opponent_reply), or the team
-- that booked (or the manager) opens the search again
-- (reopen_opponent_post). The team that booked can stop the search
-- (withdraw_opponent_request); the manager can stop any
-- (close_opponent_post). Cancelling or rejecting the booking stops its
-- search too. (Searches a team asked for before teams posted their own wait
-- for the manager, as 'requested'.)
-- One search at a time for each game: two can't share any time on a ground.
-- Phone numbers: the manager (and admins) sees them all. Once a team is
-- chosen, it and the team that booked in the app see each other's number,
-- to set up the match; never before.
-- Errors the app explains: KH431, the match isn't looking for an opponent
-- (any more): taken, stopped, or its time has come; 23505, this player has
-- asked to play it already; 23P01, the game has a search already; KH402, the
-- ground's subscription has ended (as for bookings).
-- Notifications (each with the game's time, 13e's 'starts_at' and 'hours'):
--   the manager:           a team posted its game ('opponent_requested',
--                          'posted'); a team wants to play a game it posted
--                          ('opponent_reply'); the chosen team pulled out, or
--                          the team that booked doesn't need one any more
--                          ('opponent_withdrawn', 'by')
--   the team that booked   a team wants to play ('opponent_reply', 'to_team');
--   (in the app):          the manager posted its game or chose its opponent,
--                          the search stopped, or it's open again
--                          ('opponent_status')
--   teams that asked       chosen, another team was chosen, or the match is
--   to play:               off ('opponent_answer', 'status')

-- 19a. Tables.
create table if not exists public.opponent_posts (
  id              uuid primary key default gen_random_uuid(),
  venue_id        uuid not null references public.venues (id) on delete cascade,
  ground_id       uuid not null references public.grounds (id) on delete cascade,
  booking_id      uuid references public.ground_bookings (id) on delete set null, -- the game, when it's a booking
  starts_at       timestamptz not null,
  ends_at         timestamptz not null,
  team_name       text not null check (char_length(trim(team_name)) between 1 and 60),
  contact_name    text check (char_length(contact_name) <= 100),  -- who to call: the manager's eyes only
  contact_phone   text check (contact_phone ~ '^\+[0-9]{8,15}$'),
  note            text check (char_length(note) <= 300),          -- for everyone, e.g. 'Friendly, 5-a-side'
  status          text not null default 'open' check (status in ('requested', 'open', 'matched', 'closed')),
  requested_by    uuid references public.profiles (id) on delete set null, -- the player who asked in the app
  opponent_reply  uuid,                                           -- the request to play that was chosen
  opponent_team   text check (char_length(opponent_team) <= 60),
  opponent_name   text check (char_length(opponent_name) <= 100),
  opponent_phone  text check (opponent_phone ~ '^\+[0-9]{8,15}$'),
  manager_note    text check (char_length(manager_note) <= 300),  -- why the manager said no, or stopped
  created_by      uuid references public.profiles (id) on delete set null,
  created_at      timestamptz not null default now(),
  published_at    timestamptz,
  matched_at      timestamptz,
  closed_at       timestamptz,
  updated_at      timestamptz not null default now(),
  check (ends_at > starts_at),
  check (status <> 'matched' or opponent_team is not null),
  constraint opponent_posts_one_per_game exclude using gist (
    ground_id with =,
    tstzrange(starts_at, ends_at, '[)') with &&
  ) where (status in ('requested', 'open', 'matched'))
);
create index if not exists opponent_posts_venue_idx on public.opponent_posts (venue_id, starts_at);
create index if not exists opponent_posts_open_idx on public.opponent_posts (starts_at) where status = 'open';
create index if not exists opponent_posts_booking_idx on public.opponent_posts (booking_id);

drop trigger if exists opponent_posts_updated_at on public.opponent_posts;
create trigger opponent_posts_updated_at before update on public.opponent_posts
  for each row execute function public.set_updated_at();

-- A team asking to play a post's match, with a phone for the manager. One
-- waiting (or chosen) at a time for each player and post.
create table if not exists public.opponent_replies (
  id            uuid primary key default gen_random_uuid(),
  post_id       uuid not null references public.opponent_posts (id) on delete cascade,
  user_id       uuid not null references public.profiles (id) on delete cascade,
  team_name     text not null check (char_length(trim(team_name)) between 1 and 60),
  contact_name  text not null default '',                       -- copied in, as for bookings
  phone         text not null check (phone ~ '^\+[0-9]{8,15}$'),
  note          text check (char_length(note) <= 300),
  status        text not null default 'pending' check (status in ('pending', 'accepted', 'declined', 'withdrawn')),
  created_at    timestamptz not null default now(),
  decided_at    timestamptz
);
create index if not exists opponent_replies_post_idx on public.opponent_replies (post_id, created_at);
create index if not exists opponent_replies_user_idx on public.opponent_replies (user_id, created_at desc);
create unique index if not exists opponent_replies_one_each
  on public.opponent_replies (post_id, user_id) where status in ('pending', 'accepted');

alter table public.opponent_posts drop constraint if exists opponent_posts_opponent_reply_fkey;
alter table public.opponent_posts add constraint opponent_posts_opponent_reply_fkey
  foreign key (opponent_reply) references public.opponent_replies (id) on delete set null;

-- 19b. Who can do what: the ground's manager and admins read its posts and
-- the requests to play them; a player reads their own requests. Everyone
-- else sees open posts through opponent_wanted, and the team that booked
-- its own through my_opponent_posts. Only the functions in 19c change them.
alter table public.opponent_posts   enable row level security;
alter table public.opponent_replies enable row level security;
revoke all on public.opponent_posts, public.opponent_replies from anon, authenticated;
grant select on public.opponent_posts, public.opponent_replies to authenticated;

drop policy if exists "opponent_posts: the manager and admins read" on public.opponent_posts;
create policy "opponent_posts: the manager and admins read"
  on public.opponent_posts for select to authenticated
  using (public.can_manage_venue(venue_id));

drop policy if exists "opponent_replies: the team, the manager and admins read" on public.opponent_replies;
create policy "opponent_replies: the team, the manager and admins read"
  on public.opponent_replies for select to authenticated
  using (
    user_id = (select auth.uid())
    or exists (select 1 from public.opponent_posts p where p.id = post_id and public.can_manage_venue(p.venue_id))
  );

-- Like the views in 13b, these run with the owner's rights and choose their
-- rows themselves (keep security_invoker off).
-- opponent_wanted: open posts still to come at listed grounds (as
-- is_listed_venue), for everyone: the team, the time, the note and how many
-- teams have asked to play, never a phone number. [my_reply_id] and
-- [my_reply_status]: the caller's own request to play it, if any; [is_mine]:
-- it's the caller's own game (their booking, or their ground).
create or replace view public.opponent_wanted with (security_invoker = false) as
select
  p.id,
  p.venue_id,
  p.ground_id,
  p.starts_at,
  p.ends_at,
  p.team_name,
  p.note,
  p.published_at,
  g.name        as ground_name,
  g.sport,
  g.format      as ground_format,
  v.name        as venue_name,
  v.town        as venue_town,
  v.dzongkhag   as venue_dzongkhag,
  (select count(*) from public.opponent_replies r where r.post_id = p.id and r.status = 'pending')::int
                as reply_count,
  mine.id       as my_reply_id,
  mine.status   as my_reply_status,
  coalesce((select auth.uid()) in (p.requested_by, v.manager_id, b.booked_by), false) as is_mine
from public.opponent_posts p
join public.grounds g on g.id = p.ground_id
join public.venues v on v.id = p.venue_id
join public.profiles m on m.id = v.manager_id
left join public.ground_bookings b on b.id = p.booking_id and b.kind = 'customer'
left join lateral (
  select r.id, r.status from public.opponent_replies r
  where r.post_id = p.id and r.user_id = (select auth.uid()) and r.status in ('pending', 'accepted')
  limit 1
) mine on true
where p.status = 'open'
  and p.starts_at > now()
  and v.is_active and m.is_active and v.subscription_ends_at > now();

-- my_opponent_replies: a player's requests to play, with the match they're
-- for and the ground (to call it); once they're chosen, who to call in the
-- team they play ([team_contact], [team_phone]).
create or replace view public.my_opponent_replies with (security_invoker = false) as
select
  r.id,
  r.post_id,
  r.team_name,
  r.phone,
  r.note,
  r.status,
  r.created_at,
  r.decided_at,
  p.status            as post_status,
  p.starts_at,
  p.ends_at,
  p.team_name         as post_team_name,
  p.note              as post_note,
  p.venue_id,
  p.ground_id,
  g.name              as ground_name,
  g.sport,
  v.name              as venue_name,
  v.town              as venue_town,
  v.dzongkhag         as venue_dzongkhag,
  v.phone             as venue_phone,
  v.whatsapp_number   as venue_whatsapp,
  case when r.status = 'accepted' then p.contact_name end  as team_contact,
  case when r.status = 'accepted' then p.contact_phone end as team_phone
from public.opponent_replies r
join public.opponent_posts p on p.id = r.post_id
join public.grounds g on g.id = p.ground_id
join public.venues v on v.id = p.venue_id
where r.user_id = (select auth.uid());

-- my_opponent_posts: searches for the caller's own bookings (posted by
-- them, or by the manager), with who to call in the team chosen to play
-- ([opponent_name], [opponent_phone]) once there is one.
create or replace view public.my_opponent_posts with (security_invoker = false) as
select
  p.id,
  p.venue_id,
  p.ground_id,
  p.booking_id,
  p.starts_at,
  p.ends_at,
  p.team_name,
  p.note,
  p.status,
  p.requested_by,
  p.opponent_team,
  p.manager_note,
  p.created_at,
  p.published_at,
  p.matched_at,
  p.closed_at,
  (select count(*) from public.opponent_replies r where r.post_id = p.id and r.status = 'pending')::int as reply_count,
  case when p.status = 'matched' then p.opponent_name end  as opponent_name,
  case when p.status = 'matched' then p.opponent_phone end as opponent_phone
from public.opponent_posts p
join public.ground_bookings b on b.id = p.booking_id
where b.booked_by = (select auth.uid()) and b.kind = 'customer';

-- my_opponent_post_replies: the teams that asked to play the caller's own
-- games (as my_opponent_posts), to choose one. A team's number only once
-- it's chosen.
create or replace view public.my_opponent_post_replies with (security_invoker = false) as
select
  r.id,
  r.post_id,
  r.team_name,
  r.contact_name,
  case when r.status = 'accepted' then r.phone end as phone,
  r.note,
  r.status,
  r.created_at
from public.opponent_replies r
join public.opponent_posts p on p.id = r.post_id
join public.ground_bookings b on b.id = p.booking_id
where b.booked_by = (select auth.uid()) and b.kind = 'customer';

revoke all on public.opponent_wanted, public.my_opponent_replies, public.my_opponent_posts,
  public.my_opponent_post_replies from anon, authenticated;
grant select on public.opponent_wanted to anon, authenticated;
grant select on public.my_opponent_replies, public.my_opponent_posts, public.my_opponent_post_replies to authenticated;

-- 19c. Functions the app calls, and their helpers.

-- Only they call it: the player told about [p] as the team that booked
-- (the one who asked for it, or whose booking it is); null for a game
-- booked by phone or a regular booking.
create or replace function public.opponent_post_team(p public.opponent_posts)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(p.requested_by,
    (select b.booked_by from public.ground_bookings b where b.id = p.booking_id and b.kind = 'customer'));
$$;

-- Only they call it: what a post's notifications say (where, when, who),
-- with [extra] on top.
create or replace function public.opponent_notice(p public.opponent_posts, extra jsonb default '{}')
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'post_id', p.id,
    'booking_id', p.booking_id,
    'venue_id', v.id,
    'venue_name', v.name,
    'ground_name', g.name,
    'team_name', p.team_name,
    'opponent_team', p.opponent_team,
    'starts_at', p.starts_at,
    'hours', (extract(epoch from p.ends_at - p.starts_at) / 3600)::int,
    'status', p.status) || coalesce(extra, '{}')
  from public.grounds g join public.venues v on v.id = g.venue_id
  where g.id = p.ground_id;
$$;

-- Only they call it: every request to play [post] still waiting or chosen,
-- apart from [kept], is turned down, and its team told: 'declined' when
-- another team got the match ([taken]), else 'closed' (the match is off).
create or replace function public.end_opponent_replies(post uuid, kept uuid, taken boolean, actor uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  p public.opponent_posts;
  r record;
begin
  select * into p from public.opponent_posts x where x.id = post;
  for r in
    with ended as (
      select x.id, x.status as was from public.opponent_replies x
      where x.post_id = post and x.status in ('pending', 'accepted') and x.id is distinct from kept
    )
    update public.opponent_replies x
    set status = 'declined', decided_at = now()
    from ended
    where x.id = ended.id
    returning x.id, x.user_id, x.team_name, ended.was
  loop
    perform public.add_notification(r.user_id, 'opponent_answer',
      public.opponent_notice(p, jsonb_build_object(
        'reply_id', r.id,
        'reply_team', r.team_name,
        'status', case when taken and r.was = 'pending' then 'declined' else 'closed' end,
        'was_chosen', r.was = 'accepted')),
      actor);
  end loop;
end;
$$;

-- Only they call it: the caller runs [venue] and isn't deactivated; and,
-- unless an admin, the ground's subscription hasn't ended (KH402).
create or replace function public.check_opponent_access(venue uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if venue is null or not public.can_manage_venue(venue) or not public.is_active_profile((select auth.uid())) then
    raise exception 'Only the ground''s manager finds opponents for its games' using errcode = '42501';
  end if;
  if not public.is_admin() and not exists (
    select 1 from public.venues v where v.id = venue and v.subscription_ends_at > now()
  ) then
    raise exception 'This ground''s subscription has ended' using errcode = 'KH402';
  end if;
end;
$$;

-- A player posts that their booking, still to come (waiting for the
-- manager's answer or confirmed), needs an opponent: [team] is their team's
-- name, [note] what other teams should know. Open at once, under Find a
-- match; the manager is told ('posted'). Returns the post's ID. KH431: the
-- booking's time has come, or it's cancelled; 23P01: its game has a search
-- already.
create or replace function public.ask_for_opponent(booking uuid, team text, note text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  b public.ground_bookings;
  v public.venues;
  p public.opponent_posts;
begin
  if me is null or not public.is_active_profile(me) then
    raise exception 'This account can''t ask for an opponent' using errcode = '42501';
  end if;
  select * into b from public.ground_bookings x where x.id = booking;
  if not found or b.booked_by <> me or b.kind <> 'customer' then
    raise exception 'No booking with this ID' using errcode = 'P0002';
  end if;
  if b.status not in ('pending', 'confirmed') or b.starts_at <= now() then
    raise exception 'Only a booking still to come can look for an opponent' using errcode = 'KH431';
  end if;
  if nullif(trim(team), '') is null then
    raise exception 'Enter your team''s name' using errcode = '22023';
  end if;
  select x.* into v from public.venues x join public.grounds g on g.venue_id = x.id where g.id = b.ground_id;

  insert into public.opponent_posts (venue_id, ground_id, booking_id, starts_at, ends_at, team_name, contact_name,
                                     contact_phone, note, status, requested_by, created_by, published_at)
  values (v.id, b.ground_id, b.id, b.starts_at, b.ends_at, left(trim(team), 60), nullif(b.contact_name, ''),
          b.contact_phone, left(nullif(trim(note), ''), 300), 'open', me, me, now())
  returning * into p;
  perform public.add_notification(v.manager_id, 'opponent_requested',
    public.opponent_notice(p, jsonb_build_object('note', p.note, 'posted', true)), me);
  return p.id;
exception when exclusion_violation then
  raise exception 'This game is looking for an opponent already' using errcode = '23P01';
end;
$$;

-- The team that booked stops the search for its game (it found a team
-- itself, say): any team that asked to play, or was chosen, is told it's
-- off, and so is the manager. KH431: it's over already.
create or replace function public.withdraw_opponent_request(post uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  p public.opponent_posts;
  was text;
begin
  select * into p from public.opponent_posts x where x.id = post for update;
  if not found or me is null or public.opponent_post_team(p) is distinct from me then
    raise exception 'No search with this ID' using errcode = 'P0002';
  end if;
  if not public.is_active_profile(me) then
    raise exception 'This account is deactivated' using errcode = '42501';
  end if;
  if p.status not in ('requested', 'open', 'matched') or p.starts_at <= now() then
    raise exception 'This search is over' using errcode = 'KH431';
  end if;
  was := p.status;
  update public.opponent_posts x set status = 'closed', closed_at = now() where x.id = post returning * into p;
  perform public.end_opponent_replies(post, null, false, me);
  perform public.add_notification((select manager_id from public.venues where id = p.venue_id), 'opponent_withdrawn',
    public.opponent_notice(p, jsonb_build_object('by', 'team', 'was', was)), me);
end;
$$;

-- The manager (or an admin) posts that a game needs an opponent: [team] at
-- [ground] from [start_time] to [end_time] (on the hour, up to 60 days
-- ahead), with a [note] for everyone. [booking]: the game is that booking (in
-- the app or by phone), whose time it takes; [contact] and [phone] (who to
-- call; only the manager sees them) come from it unless given. Open at once;
-- the team that booked in the app is told. Returns the post's ID. KH431: the
-- game's time has come, or the booking is cancelled; 23P01: it has a search
-- already.
create or replace function public.post_opponent_wanted(
  ground uuid,
  start_time timestamptz,
  end_time timestamptz,
  team text,
  note text default null,
  booking uuid default null,
  contact text default null,
  phone text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  b public.ground_bookings;
  venue uuid := (select g.venue_id from public.grounds g where g.id = ground);
  starts timestamptz := start_time;
  ends timestamptz := end_time;
  who text := left(nullif(trim(contact), ''), 100);
  mobile text := nullif(trim(phone), '');
  p public.opponent_posts;
begin
  perform public.check_opponent_access(venue);
  if nullif(trim(team), '') is null then
    raise exception 'Enter the team''s name' using errcode = '22023';
  end if;
  if booking is not null then
    select * into b from public.ground_bookings x where x.id = booking;
    if not found or b.ground_id <> ground or b.kind not in ('customer', 'phone') then
      raise exception 'No booking with this ID' using errcode = 'P0002';
    end if;
    if b.status not in ('pending', 'confirmed') then
      raise exception 'This booking is cancelled' using errcode = 'KH431';
    end if;
    starts := b.starts_at;
    ends := b.ends_at;
    who := coalesce(who, nullif(b.contact_name, ''));
    mobile := coalesce(mobile, b.contact_phone);
  end if;
  if starts is null or ends is null
     or date_trunc('hour', starts at time zone 'Asia/Thimphu') <> starts at time zone 'Asia/Thimphu'
     or date_trunc('hour', ends at time zone 'Asia/Thimphu') <> ends at time zone 'Asia/Thimphu'
     or ends <= starts or ends - starts > interval '24 hours' or starts > now() + interval '60 days' then
    raise exception 'A game starts and ends on the hour, up to 24 hours long and 60 days ahead' using errcode = '22023';
  end if;
  if starts <= now() then
    raise exception 'This game has started already' using errcode = 'KH431';
  end if;
  if mobile is not null and mobile !~ '^\+[0-9]{8,15}$' then
    raise exception 'The phone number is not valid' using errcode = '22023';
  end if;

  insert into public.opponent_posts (venue_id, ground_id, booking_id, starts_at, ends_at, team_name, contact_name,
                                     contact_phone, note, status, created_by, published_at)
  values (venue, ground, booking, starts, ends, left(trim(team), 60), who, mobile,
          left(nullif(trim(note), ''), 300), 'open', me, now())
  returning * into p;
  perform public.add_notification(public.opponent_post_team(p), 'opponent_status', public.opponent_notice(p), me);
  return p.id;
exception when exclusion_violation then
  raise exception 'This game is looking for an opponent already' using errcode = '23P01';
end;
$$;

-- The manager posts a search a team asked for (it's open from now on, and
-- the team is told), or changes an open one: its [team] name and [note].
create or replace function public.publish_opponent_post(post uuid, team text, note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  p public.opponent_posts;
  was text;
begin
  select * into p from public.opponent_posts x where x.id = post for update;
  if not found then
    raise exception 'No search with this ID' using errcode = 'P0002';
  end if;
  perform public.check_opponent_access(p.venue_id);
  if p.status not in ('requested', 'open') or p.starts_at <= now() then
    raise exception 'This search is over' using errcode = 'KH431';
  end if;
  if nullif(trim(team), '') is null then
    raise exception 'Enter the team''s name' using errcode = '22023';
  end if;
  was := p.status;
  update public.opponent_posts x
  set team_name = left(trim(publish_opponent_post.team), 60),
      note = left(nullif(trim(publish_opponent_post.note), ''), 300),
      status = 'open',
      published_at = coalesce(x.published_at, now())
  where x.id = post
  returning * into p;
  if was = 'requested' then
    perform public.add_notification(public.opponent_post_team(p), 'opponent_status', public.opponent_notice(p),
      (select auth.uid()));
  end if;
end;
$$;

-- A player asks to play an open post's match: their [team], a [phone] for
-- the team they'd play (once chosen) and the manager, and a [note]. The team
-- that booked in the app is told, to choose; for the manager's other games,
-- the manager. Returns the request's ID. KH431: it isn't open (any more);
-- 23505: they've asked already; 22023: it's their own game.
create or replace function public.reply_to_opponent_post(post uuid, team text, phone text, note text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  p public.opponent_posts;
  mobile text := nullif(trim(phone), '');
  reply uuid;
begin
  if me is null or not public.is_active_profile(me) then
    raise exception 'This account can''t ask to play' using errcode = '42501';
  end if;
  if not public.has_role('player') then
    raise exception 'Add sports grounds to this account first (add_my_role)' using errcode = '42501';
  end if;
  select * into p from public.opponent_posts x where x.id = post;
  if not found or not public.is_listed_venue(p.venue_id) then
    raise exception 'No match with this ID' using errcode = 'P0002';
  end if;
  if p.status <> 'open' or p.starts_at <= now() then
    raise exception 'This match isn''t looking for an opponent any more' using errcode = 'KH431';
  end if;
  if me = public.opponent_post_team(p) or public.can_manage_venue(p.venue_id) then
    raise exception 'This is your own game' using errcode = '22023';
  end if;
  if nullif(trim(team), '') is null then
    raise exception 'Enter your team''s name' using errcode = '22023';
  end if;
  if mobile is null or mobile !~ '^\+[0-9]{8,15}$' then
    raise exception 'Enter a phone number the manager can call' using errcode = '22023';
  end if;

  begin
    insert into public.opponent_replies (post_id, user_id, team_name, contact_name, phone, note)
    values (post, me, left(trim(team), 60), coalesce((select full_name from public.profiles where id = me), ''),
            mobile, left(nullif(trim(note), ''), 300))
    returning id into reply;
  exception when unique_violation then
    raise exception 'You have asked to play this match already' using errcode = '23505';
  end;
  perform public.add_notification(
    coalesce(public.opponent_post_team(p), (select manager_id from public.venues where id = p.venue_id)),
    'opponent_reply',
    public.opponent_notice(p, jsonb_build_object('reply_id', reply, 'reply_team', left(trim(team), 60),
                                                 'note', left(nullif(trim(note), ''), 300),
                                                 'to_team', public.opponent_post_team(p) is not null)),
    me);
  return reply;
end;
$$;

-- A player takes back their request to play: one waiting, or one chosen
-- before the match starts (they can't play after all). A chosen team pulling
-- out opens the search again; the manager and the team that booked are told.
create or replace function public.withdraw_opponent_reply(reply uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  r public.opponent_replies;
  p public.opponent_posts;
begin
  select * into r from public.opponent_replies x where x.id = reply for update;
  if not found or me is null or r.user_id <> me or r.status not in ('pending', 'accepted') then
    raise exception 'No request to play with this ID' using errcode = 'P0002';
  end if;
  if not public.is_active_profile(me) then
    raise exception 'This account is deactivated' using errcode = '42501';
  end if;
  select * into p from public.opponent_posts x where x.id = r.post_id for update;
  if r.status = 'accepted' and p.starts_at <= now() then
    raise exception 'The match has started' using errcode = 'KH431';
  end if;
  update public.opponent_replies x set status = 'withdrawn', decided_at = now() where x.id = reply;
  if r.status = 'accepted' and p.status = 'matched' and p.opponent_reply = reply then
    update public.opponent_posts x
    set status = 'open', opponent_reply = null, opponent_team = null, opponent_name = null, opponent_phone = null,
        matched_at = null
    where x.id = p.id
    returning * into p;
    perform public.add_notification((select manager_id from public.venues where id = p.venue_id), 'opponent_withdrawn',
      public.opponent_notice(p, jsonb_build_object('by', 'opponent', 'reply_team', r.team_name)), me);
    perform public.add_notification(public.opponent_post_team(p), 'opponent_status',
      public.opponent_notice(p, jsonb_build_object('reopened', true, 'reply_team', r.team_name)), me);
  end if;
end;
$$;

-- The team that booked in the app (or the manager) chooses [reply]'s team as
-- [post]'s opponent: they're told, and so is the team that booked when the
-- manager chose; every other team that asked is told the match is taken.
-- The two teams now see each other's number. KH431: the search isn't open,
-- or its time has come.
create or replace function public.choose_opponent(post uuid, reply uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  p public.opponent_posts;
  r public.opponent_replies;
begin
  select * into p from public.opponent_posts x where x.id = post for update;
  if not found then
    raise exception 'No search with this ID' using errcode = 'P0002';
  end if;
  if me is not null and public.opponent_post_team(p) = me then
    if not public.is_active_profile(me) then
      raise exception 'This account is deactivated' using errcode = '42501';
    end if;
  else
    perform public.check_opponent_access(p.venue_id);
  end if;
  if p.status <> 'open' or p.starts_at <= now() then
    raise exception 'This search isn''t open' using errcode = 'KH431';
  end if;
  select * into r from public.opponent_replies x where x.id = reply and x.post_id = post for update;
  if not found or r.status <> 'pending' then
    raise exception 'No request to play with this ID' using errcode = 'P0002';
  end if;

  update public.opponent_replies x set status = 'accepted', decided_at = now() where x.id = reply;
  update public.opponent_posts x
  set status = 'matched', opponent_reply = reply, opponent_team = r.team_name, opponent_name = nullif(r.contact_name, ''),
      opponent_phone = r.phone, matched_at = now()
  where x.id = post
  returning * into p;
  perform public.end_opponent_replies(post, reply, true, me);
  perform public.add_notification(r.user_id, 'opponent_answer',
    public.opponent_notice(p, jsonb_build_object('status', 'accepted', 'reply_id', reply, 'reply_team', r.team_name)),
    me);
  if public.opponent_post_team(p) is distinct from me then
    perform public.add_notification(public.opponent_post_team(p), 'opponent_status', public.opponent_notice(p), me);
  end if;
end;
$$;

-- The manager puts in [team] as the opponent by hand (a team that called):
-- [contact] and [phone] are who to call. From a search that's open, or one
-- a team asked for. As choose_opponent, every team that asked is told the
-- match is taken.
create or replace function public.set_opponent(post uuid, team text, contact text default null, phone text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  p public.opponent_posts;
  mobile text := nullif(trim(phone), '');
begin
  select * into p from public.opponent_posts x where x.id = post for update;
  if not found then
    raise exception 'No search with this ID' using errcode = 'P0002';
  end if;
  perform public.check_opponent_access(p.venue_id);
  if p.status not in ('requested', 'open') or p.starts_at <= now() then
    raise exception 'This search isn''t open' using errcode = 'KH431';
  end if;
  if nullif(trim(team), '') is null then
    raise exception 'Enter the other team''s name' using errcode = '22023';
  end if;
  if mobile is not null and mobile !~ '^\+[0-9]{8,15}$' then
    raise exception 'The phone number is not valid' using errcode = '22023';
  end if;

  update public.opponent_posts x
  set status = 'matched', opponent_reply = null, opponent_team = left(trim(set_opponent.team), 60),
      opponent_name = left(nullif(trim(contact), ''), 100), opponent_phone = mobile, matched_at = now()
  where x.id = post
  returning * into p;
  perform public.end_opponent_replies(post, null, true, me);
  perform public.add_notification(public.opponent_post_team(p), 'opponent_status', public.opponent_notice(p), me);
end;
$$;

-- The team that booked in the app (or the manager) opens a matched search
-- again: the opponent can't play after all (they called). A team chosen in
-- the app is told the match is off; the team that booked, when the manager
-- did it, that it's looking again.
create or replace function public.reopen_opponent_post(post uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  p public.opponent_posts;
  dropped_team text;
begin
  select * into p from public.opponent_posts x where x.id = post for update;
  if not found then
    raise exception 'No search with this ID' using errcode = 'P0002';
  end if;
  if me is not null and public.opponent_post_team(p) = me then
    if not public.is_active_profile(me) then
      raise exception 'This account is deactivated' using errcode = '42501';
    end if;
  else
    perform public.check_opponent_access(p.venue_id);
  end if;
  if p.status <> 'matched' or p.starts_at <= now() then
    raise exception 'This search has no opponent to take off' using errcode = 'KH431';
  end if;
  dropped_team := p.opponent_team;
  -- The chosen team is turned down (and told) by end_opponent_replies below.
  update public.opponent_posts x
  set status = 'open', opponent_reply = null, opponent_team = null, opponent_name = null, opponent_phone = null,
      matched_at = null, published_at = coalesce(x.published_at, now())
  where x.id = post
  returning * into p;
  perform public.end_opponent_replies(post, null, false, me);
  if public.opponent_post_team(p) is distinct from me then
    perform public.add_notification(public.opponent_post_team(p), 'opponent_status',
      public.opponent_notice(p, jsonb_build_object('reopened', true, 'reply_team', dropped_team)), me);
  end if;
end;
$$;

-- The manager stops a search, or says no to one a team asked for: [reason]
-- is shown to the team that booked. Teams that asked to play, or were
-- chosen, are told the match is off.
create or replace function public.close_opponent_post(post uuid, reason text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  p public.opponent_posts;
  was text;
begin
  select * into p from public.opponent_posts x where x.id = post for update;
  if not found then
    raise exception 'No search with this ID' using errcode = 'P0002';
  end if;
  if not public.can_manage_venue(p.venue_id) or not public.is_active_profile(me) then
    raise exception 'Only the ground''s manager finds opponents for its games' using errcode = '42501';
  end if;
  if p.status not in ('requested', 'open', 'matched') then
    raise exception 'This search is over' using errcode = 'KH431';
  end if;
  was := p.status;
  update public.opponent_posts x
  set status = 'closed', closed_at = now(), manager_note = left(nullif(trim(reason), ''), 300)
  where x.id = post
  returning * into p;
  perform public.end_opponent_replies(post, null, false, me);
  if p.starts_at > now() then
    perform public.add_notification(public.opponent_post_team(p), 'opponent_status',
      public.opponent_notice(p, jsonb_build_object('was', was, 'note', p.manager_note)), me);
  end if;
end;
$$;

-- A booking cancelled or rejected: its search stops, and teams that asked
-- to play (or were chosen) are told the match is off. The team that booked
-- hears about the booking itself (13e).
create or replace function public.handle_booking_ended_for_opponents()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  ended uuid;
begin
  for ended in
    update public.opponent_posts x
    set status = 'closed', closed_at = now()
    where x.booking_id = new.id and x.status in ('requested', 'open', 'matched')
    returning x.id
  loop
    perform public.end_opponent_replies(ended, null, false, coalesce(new.cancelled_by, (select auth.uid())));
  end loop;
  return new;
end;
$$;

drop trigger if exists ground_bookings_end_opponent_posts on public.ground_bookings;
create trigger ground_bookings_end_opponent_posts
  after update of status on public.ground_bookings
  for each row when (old.status is distinct from new.status and new.status in ('cancelled', 'rejected'))
  execute function public.handle_booking_ended_for_opponents();

revoke execute on function
  public.opponent_post_team(public.opponent_posts),
  public.opponent_notice(public.opponent_posts, jsonb),
  public.end_opponent_replies(uuid, uuid, boolean, uuid),
  public.check_opponent_access(uuid),
  public.handle_booking_ended_for_opponents()
  from public, anon, authenticated;
revoke execute on function
  public.ask_for_opponent(uuid, text, text),
  public.withdraw_opponent_request(uuid),
  public.post_opponent_wanted(uuid, timestamptz, timestamptz, text, text, uuid, text, text),
  public.publish_opponent_post(uuid, text, text),
  public.reply_to_opponent_post(uuid, text, text, text),
  public.withdraw_opponent_reply(uuid),
  public.choose_opponent(uuid, uuid),
  public.set_opponent(uuid, text, text, text),
  public.reopen_opponent_post(uuid),
  public.close_opponent_post(uuid, text)
  from public, anon;
grant execute on function
  public.ask_for_opponent(uuid, text, text),
  public.withdraw_opponent_request(uuid),
  public.post_opponent_wanted(uuid, timestamptz, timestamptz, text, text, uuid, text, text),
  public.publish_opponent_post(uuid, text, text),
  public.reply_to_opponent_post(uuid, text, text, text),
  public.withdraw_opponent_reply(uuid),
  public.choose_opponent(uuid, uuid),
  public.set_opponent(uuid, text, text, text),
  public.reopen_opponent_post(uuid),
  public.close_opponent_post(uuid, text)
  to authenticated;

-- ---------------------------------------------------------------------
-- 20. Game reminders
-- ---------------------------------------------------------------------
-- A notification (in the bell, and by push) about 2 hours before each
-- game, so nobody forgets it:
--   the player who booked:  their confirmed booking ('booking_reminder'),
--                           with its opponent, once one is found (section 19)
--   a team chosen to play:  the match it asked to play in the app
--                           ('opponent_reminder')
--   tournament teams:       the player who registered each team, before its
--                           match ('tournament_match_reminder'); teams the
--                           manager added by hand have no player to tell
--   the ground's manager:   a booking request still unanswered, about 2
--                           hours before it's cancelled for that (12 hours
--                           after it came, or when its time comes)
--                           ('booking_request_expiring'), once it has
--                           waited an hour
-- Each goes once (game_reminders_sent). A game booked (or matched) less
-- than 3 hours ahead gets none: it was only just arranged.
-- send_game_reminders sends them every 15 minutes once pg_cron is on, as
-- section 14's reminders: Database -> Extensions -> turn on pg_cron, then
-- run this file again. Without it there are no reminders; nothing else changes.

-- 20a. The reminders sent: only send_game_reminders reads or writes it.
create table if not exists public.game_reminders_sent (
  kind     text not null,  -- its notification type
  ref_id   uuid not null,  -- the booking, search or match it was about
  user_id  uuid not null references public.profiles (id) on delete cascade,
  sent_at  timestamptz not null default now(),
  primary key (kind, ref_id, user_id)
);
alter table public.game_reminders_sent enable row level security;
revoke all on public.game_reminders_sent from anon, authenticated;

-- 20b. Sends the reminders that are due. Returns how many were sent.
create or replace function public.send_game_reminders()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  ahead constant interval := interval '2 hours';
  b public.ground_bookings;
  p public.opponent_posts;
  m public.tournament_matches;
  who uuid;
  team uuid;
  lapses timestamptz;
  sent int := 0;
begin
  -- Bookings, for the player who booked.
  for b in
    select * from public.ground_bookings x
    where x.kind = 'customer' and x.status = 'confirmed'
      and x.starts_at > now() and x.starts_at <= now() + ahead
      and x.created_at <= x.starts_at - interval '3 hours'
  loop
    insert into public.game_reminders_sent (kind, ref_id, user_id) values ('booking_reminder', b.id, b.booked_by)
    on conflict do nothing;
    continue when not found; -- already sent
    perform public.add_notification(b.booked_by, 'booking_reminder',
      (public.booking_notification_data(b) - 'note') || jsonb_build_object('opponent_team',
        (select o.opponent_team from public.opponent_posts o where o.booking_id = b.id and o.status = 'matched' limit 1)));
    sent := sent + 1;
  end loop;

  -- Teams chosen in the app to play a match (section 19).
  for p in
    select * from public.opponent_posts x
    where x.status = 'matched' and x.opponent_reply is not null
      and x.starts_at > now() and x.starts_at <= now() + ahead
      and x.matched_at <= x.starts_at - interval '3 hours'
  loop
    select r.user_id into who from public.opponent_replies r where r.id = p.opponent_reply and r.status = 'accepted';
    continue when who is null;
    insert into public.game_reminders_sent (kind, ref_id, user_id) values ('opponent_reminder', p.id, who)
    on conflict do nothing;
    continue when not found;
    perform public.add_notification(who, 'opponent_reminder', public.opponent_notice(p));
    sent := sent + 1;
  end loop;

  -- Tournament matches whose fixtures are out, for both teams.
  for m in
    select x.* from public.tournament_matches x join public.tournaments t on t.id = x.tournament_id
    where t.status = 'published' and t.fixtures_published_at is not null and x.status = 'scheduled'
      and x.starts_at > now() and x.starts_at <= now() + ahead
  loop
    foreach team in array array_remove(array[m.home_team_id, m.away_team_id], null) loop
      select tt.registered_by into who from public.tournament_teams tt where tt.id = team;
      continue when who is null;
      insert into public.game_reminders_sent (kind, ref_id, user_id) values ('tournament_match_reminder', m.id, who)
      on conflict do nothing;
      continue when not found;
      perform public.notify_team(team, 'tournament_match_reminder', public.match_notice(m), null, false);
      sent := sent + 1;
    end loop;
  end loop;

  -- Requests still unanswered, for the ground's manager, before they lapse
  -- (as expire_stale_ground_bookings, 13d).
  for b in
    select * from public.ground_bookings x
    where x.kind = 'customer' and x.status = 'pending'
      and x.created_at <= now() - interval '1 hour'
      and least(x.created_at + interval '12 hours', x.starts_at) > now()
      and least(x.created_at + interval '12 hours', x.starts_at) <= now() + ahead
  loop
    select v.manager_id into who from public.grounds g join public.venues v on v.id = g.venue_id where g.id = b.ground_id;
    continue when who is null;
    lapses := least(b.created_at + interval '12 hours', b.starts_at);
    insert into public.game_reminders_sent (kind, ref_id, user_id) values ('booking_request_expiring', b.id, who)
    on conflict do nothing;
    continue when not found;
    perform public.add_notification(who, 'booking_request_expiring',
      public.booking_notification_data(b) || jsonb_build_object('lapses_at', lapses));
    sent := sent + 1;
  end loop;
  return sent;
end;
$$;

revoke execute on function public.send_game_reminders() from public, anon, authenticated;

-- Every 15 minutes once pg_cron is on (scheduling it again just updates it).
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('game-reminders', '*/15 * * * *', 'select public.send_game_reminders()');
  end if;
end;
$$;

-- ---------------------------------------------------------------------
-- 21. Play tonight: every free time left today (or tomorrow)
-- ---------------------------------------------------------------------
-- Play tonight lists the times still free on a Bhutan [day] at every
-- listed ground (as venue_directory: with an active manager, not paused,
-- subscribed), in [dzongkhag] (null: all of Bhutan), in one call: the
-- ground's time slots that haven't started, less those a regular booking
-- holds that day and those a booking (waiting for an answer, or confirmed)
-- has some of, as get_ground_availability (13d) shows them. Each with its
-- price, worked out as ground_slot_price does. Everyone, logged in or not,
-- can ask; booking one is book_ground, as from the ground's page, which
-- checks again that it's free.
create or replace function public.free_ground_times(day date, dzongkhag text default null)
returns table (venue_id uuid, ground_id uuid, sport text, start_time timestamptz, end_time timestamptz, price_nu int)
language sql
stable
security definer
set search_path = ''
as $$
  select g.venue_id, g.id, g.sport, x.starts, x.ends,
         (select sum(case when g.evening_price_nu is not null and h >= g.evening_from_hour then g.evening_price_nu
                          else g.price_per_hour_nu end)
          from generate_series(s.start_hour, s.end_hour - 1) h)::int
  from public.ground_time_slots s
  join public.grounds g on g.id = s.ground_id and g.is_active
  join public.venues v on v.id = g.venue_id
  join public.profiles m on m.id = v.manager_id
  cross join lateral (
    select (free_ground_times.day + make_interval(hours => s.start_hour))::timestamp at time zone 'Asia/Thimphu' as starts,
           (free_ground_times.day + make_interval(hours => s.end_hour))::timestamp at time zone 'Asia/Thimphu' as ends
  ) x
  where s.weekday = extract(dow from free_ground_times.day)::int
    and v.venue_type = 'sports_ground' and v.is_active and m.is_active and v.subscription_ends_at > now()
    and (free_ground_times.dzongkhag is null or v.dzongkhag = free_ground_times.dzongkhag)
    and x.starts > now() and x.starts <= now() + interval '7 days'
    and not exists (
      select 1 from public.ground_regular_bookings r
      where r.ground_id = g.id and r.weekday = s.weekday
        and int4range(r.start_hour, r.end_hour) && int4range(s.start_hour, s.end_hour)
    )
    and not exists (
      select 1 from public.ground_bookings b
      where b.ground_id = g.id
        and b.status in ('pending', 'confirmed')
        and not (b.status = 'pending' and (b.created_at < now() - interval '12 hours' or b.starts_at <= now()))
        and tstzrange(b.starts_at, b.ends_at, '[)') && tstzrange(x.starts, x.ends, '[)')
    )
  order by x.starts, g.venue_id, x.ends;
$$;

revoke execute on function public.free_ground_times(date, text) from public;
grant execute on function public.free_ground_times(date, text) to anon, authenticated;


-- ---------------------------------------------------------------------
-- 22. Registering a ground: applications from the public
-- ---------------------------------------------------------------------
-- Anyone who runs a sports ground can ask to list it, as well as admins
-- registering grounds themselves (add_venue, 13d), from the website or the
-- app's Welcome ('Register your ground'), without an account. They send
-- what an admin fills in on Register a ground (add_venue's [details], with
-- its 'ground'), 1 to 5 photos of the ground (the private
-- venue-applications bucket), its place on the map, and their name, email
-- and phone (submit_venue_application). Admins are told
-- (venue_application). Nothing else happens until an admin answers it,
-- with the review-venue-application Edge Function (README):
--   approved:  it makes their account (confirmed, with a temporary password
--              they replace when they first log in; or the account their
--              email has already), puts the first photo up as the ground's
--              cover, registers the ground with them as its manager
--              (review_venue_application, as the admin: add_venue), and
--              emails them how to log in. Then they run it in the app.
--   sent back: with the admin's note, which the function emails them; they
--              can send a new one.
-- Only these functions write applications.

-- A first draft of this section had applicants sign up first, and kept
-- their account in applicant_id: its table and functions go.
do $$
begin
  if exists (select 1 from information_schema.columns
             where table_schema = 'public' and table_name = 'venue_applications' and column_name = 'applicant_id') then
    drop function if exists public.submit_venue_application(jsonb, text, text, text[]);
    drop function if exists public.review_venue_application(uuid, boolean, text);
    drop table public.venue_applications;
  end if;
end;
$$;
drop policy if exists "storage: venue photos upload by applicants" on storage.objects;

create table if not exists public.venue_applications (
  id             uuid primary key default gen_random_uuid(),
  status         text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  details        jsonb not null check (jsonb_typeof(details) = 'object'),
  manager_name   text not null check (char_length(trim(manager_name)) between 1 and 100),
  manager_email  text not null check (manager_email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' and char_length(manager_email) <= 200),
  manager_phone  text not null check (manager_phone ~ '^\+[0-9]{8,15}$'),
  photo_paths    text[] not null check (cardinality(photo_paths) between 1 and 5), -- in venue-applications
  admin_note     text check (char_length(admin_note) <= 500),               -- why it was sent back
  venue_id       uuid references public.venues (id) on delete set null,     -- once approved
  manager_id     uuid references public.profiles (id) on delete set null,   -- the account that runs it
  reviewed_by    uuid references public.profiles (id) on delete set null,
  reviewed_at    timestamptz,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);
-- One waiting at a time for each email.
create unique index if not exists venue_applications_one_waiting_idx
  on public.venue_applications (lower(manager_email)) where status = 'pending';
create index if not exists venue_applications_status_idx on public.venue_applications (status, created_at desc);

drop trigger if exists venue_applications_updated_at on public.venue_applications;
create trigger venue_applications_updated_at before update on public.venue_applications
  for each row execute function public.set_updated_at();

-- Admins read them; nobody else (whoever sent one has no account yet).
alter table public.venue_applications enable row level security;
revoke all on public.venue_applications from anon, authenticated;
grant select on public.venue_applications to authenticated;

drop policy if exists "venue_applications: admins read" on public.venue_applications;
create policy "venue_applications: admins read"
  on public.venue_applications for select to authenticated
  using ((select public.is_admin()));

-- Storage: venue-applications (private) for the photos sent. Anyone,
-- logged in or not, uploads them, under new/<a random id>/photo_<n>.jpg
-- (StoragePaths.venueApplicationPhoto), up to 200 an hour from everyone
-- together, so the bucket can't be flooded; only admins read them. The
-- cover is copied to venue-photos once the ground is approved.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('venue-applications', 'venue-applications', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

create or replace function public.recent_application_photos()
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::int from storage.objects
  where bucket_id = 'venue-applications' and created_at > now() - interval '1 hour';
$$;

revoke execute on function public.recent_application_photos() from public;
grant execute on function public.recent_application_photos() to anon, authenticated;

drop policy if exists "storage: ground application photos upload by anyone" on storage.objects;
create policy "storage: ground application photos upload by anyone"
  on storage.objects for insert to anon, authenticated
  with check (
    bucket_id = 'venue-applications'
    and name ~ '^new/[0-9a-f-]{36}/photo_[0-9]\.jpg$'
    and (select public.recent_application_photos()) < 200
  );

drop policy if exists "storage: ground application photos admins read" on storage.objects;
create policy "storage: ground application photos admins read"
  on storage.objects for select to authenticated
  using (bucket_id = 'venue-applications' and (select public.is_admin()));

-- Anyone sends a ground for approval: [details] is add_venue's; [photo_paths]
-- are 1 to 5 photos they uploaded (the rule above), the first to become its
-- cover; [manager_name], [manager_email] and [manager_phone] are theirs, for
-- the account it will be run with. The admins are told. Returns its ID.
-- Postgres error 23505: one sent with this email is waiting already; KH429:
-- more than 20 were sent by everyone in the last hour (try again later),
-- which stops a flood of them.
create or replace function public.submit_venue_application(
  details jsonb, manager_name text, manager_email text, manager_phone text, photo_paths text[])
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v public.venues;
  g public.grounds;
  who text := trim(coalesce(submit_venue_application.manager_name, ''));
  email text := lower(trim(coalesce(submit_venue_application.manager_email, '')));
  application uuid;
begin
  -- What the ground needs before it can be checked; add_venue checks the rest.
  if jsonb_typeof(submit_venue_application.details) is distinct from 'object'
     or jsonb_typeof(submit_venue_application.details -> 'ground') is distinct from 'object' then
    raise exception 'The ground''s details are missing' using errcode = '22023';
  end if;
  v := jsonb_populate_record(null::public.venues, submit_venue_application.details);
  g := jsonb_populate_record(null::public.grounds, submit_venue_application.details -> 'ground');
  if char_length(trim(coalesce(v.name, ''))) not between 2 and 80 then
    raise exception 'Enter the ground''s name' using errcode = '22023';
  end if;
  if trim(coalesce(v.dzongkhag, '')) = '' then
    raise exception 'Choose the ground''s dzongkhag' using errcode = '22023';
  end if;
  if coalesce(v.phone, '') !~ '^\+[0-9]{8,15}$' then
    raise exception 'Enter the ground''s phone number' using errcode = '22023';
  end if;
  if v.latitude is null or v.longitude is null then
    raise exception 'Put the ground on the map' using errcode = '22023';
  end if;
  if g.price_per_hour_nu is null or g.price_per_hour_nu not between 1 and 100000 then
    raise exception 'Enter the ground''s price per hour' using errcode = '22023';
  end if;
  if coalesce(cardinality(submit_venue_application.photo_paths), 0) not between 1 and 5
     or exists (
       select 1 from unnest(submit_venue_application.photo_paths) path
       where path !~ '^new/[0-9a-f-]{36}/photo_[0-9]\.jpg$'
          or not exists (select 1 from storage.objects o where o.bucket_id = 'venue-applications' and o.name = path)
     ) then
    raise exception 'Add 1 to 5 photos of the ground' using errcode = '22023';
  end if;
  if char_length(who) not between 1 and 100 then
    raise exception 'Enter your name' using errcode = '22023';
  end if;
  if email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or char_length(email) > 200 then
    raise exception 'Enter your email' using errcode = '22023';
  end if;
  if coalesce(submit_venue_application.manager_phone, '') !~ '^\+[0-9]{8,15}$' then
    raise exception 'Enter your mobile number' using errcode = '22023';
  end if;
  if (select count(*) from public.venue_applications a where a.created_at > now() - interval '1 hour') >= 20 then
    raise exception 'Many grounds were sent in the last hour. Please try again later' using errcode = 'KH429';
  end if;

  begin
    insert into public.venue_applications (details, manager_name, manager_email, manager_phone, photo_paths)
    values (submit_venue_application.details, who, email, submit_venue_application.manager_phone,
            submit_venue_application.photo_paths)
    returning id into application;
  exception when unique_violation then
    raise exception 'A ground sent with this email is waiting to be checked already' using errcode = '23505';
  end;

  perform public.add_admin_notification('venue_application', jsonb_build_object(
    'application_id', application, 'venue_name', trim(v.name), 'name', who));
  return application;
end;
$$;

revoke execute on function public.submit_venue_application(jsonb, text, text, text, text[]) from public;
grant execute on function public.submit_venue_application(jsonb, text, text, text, text[]) to anon, authenticated;

-- Admins answer an application that is waiting; the review-venue-application
-- Edge Function calls it as the admin, after making the account. [approve]:
-- the ground is made from it (add_venue) with [manager], that account, as
-- its manager, who is told when they log in; [cover_url] is its cover
-- (the first photo, copied to venue-photos); their name and phone go on the
-- account where it has none. Returns the new ground's ID. Otherwise it's
-- sent back with [note], the reason; returns null. Postgres error 22023:
-- answered already, or that account can't run a ground (set_venue_manager).
create or replace function public.review_venue_application(
  application uuid, approve boolean, note text default null, manager uuid default null, cover_url text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
  a public.venue_applications;
  venue uuid;
begin
  if not public.is_admin() or not public.is_active_profile(me) then
    raise exception 'Only admins can answer ground applications' using errcode = '42501';
  end if;
  select * into a from public.venue_applications where id = application for update;
  if not found then
    raise exception 'No application with this ID' using errcode = 'P0002';
  end if;
  if a.status <> 'pending' then
    raise exception 'This application has been answered already' using errcode = '22023';
  end if;

  if not approve then
    if nullif(trim(coalesce(note, '')), '') is null then
      raise exception 'Say what they should change' using errcode = '22023';
    end if;
    update public.venue_applications
    set status = 'rejected', admin_note = left(trim(note), 500), reviewed_by = me, reviewed_at = now()
    where id = a.id;
    return null;
  end if;

  if manager is null then
    raise exception 'The account that runs it is needed' using errcode = '22023';
  end if;
  update public.profiles
  set full_name = case when trim(full_name) = '' then a.manager_name else full_name end,
      phone = coalesce(phone, a.manager_phone)
  where id = manager;
  venue := public.add_venue(
    a.details || jsonb_build_object('venue_type', 'sports_ground', 'cover_url', review_venue_application.cover_url),
    manager);
  -- add_venue's set_venue_manager told them they run it now: it says their
  -- ground is approved (its push, sent after this, reads it so too).
  update public.notifications n
  set data = n.data || jsonb_build_object('approved', true)
  where n.user_id = manager and n.type = 'venue_assigned' and n.data ->> 'venue_id' = venue::text;
  update public.venue_applications
  set status = 'approved', venue_id = venue, manager_id = manager, admin_note = null,
      reviewed_by = me, reviewed_at = now()
  where id = a.id;
  return venue;
end;
$$;

revoke execute on function public.review_venue_application(uuid, boolean, text, uuid, text) from public, anon;
grant execute on function public.review_venue_application(uuid, boolean, text, uuid, text) to authenticated;


-- ---------------------------------------------------------------------
-- 23. Grounds to invite: ones found before their managers are on Kuzu Help
-- ---------------------------------------------------------------------
-- Sports grounds found on the web (scripts/ground_leads.ts researches a
-- dzongkhag with Claude, then imports what you've checked; README, 'Finding
-- grounds to invite'), for our team to call and invite to Register your
-- ground. Only admins see or change them, and players never do: what the
-- web says can be out of date, and their managers haven't agreed to be
-- listed. Once one runs on Kuzu Help, venue_id says which venue it became.

create table if not exists public.ground_leads (
  id                 uuid primary key default gen_random_uuid(),
  name               text not null check (char_length(trim(name)) between 2 and 80),
  -- 'business': a private ground that takes bookings, the ones to invite.
  -- 'public' (the city's or government's) and 'institution' (a school's or
  -- college's) are kept too, so they aren't researched again.
  kind               text not null default 'business' check (kind in ('business', 'public', 'institution')),
  sports             text[] not null default '{}'
                     check (sports <@ array['futsal', 'football', 'basketball', 'badminton', 'other']),
  dzongkhag          text not null check (char_length(dzongkhag) <= 40),
  town               text check (char_length(town) <= 80),
  address            text check (char_length(address) <= 200),
  phone              text check (phone ~ '^\+[0-9]{8,15}$'),  -- the one it gives for bookings
  links              text[] not null default '{}',            -- its Facebook page, website or map
  is_indoor          boolean,
  price_per_hour_nu  int check (price_per_hour_nu between 1 and 100000),
  notes              text check (char_length(notes) <= 1000),
  sources            text[] not null default '{}',            -- the pages it was found on
  confidence         text check (confidence in ('high', 'medium', 'low')),
  -- Where our team is with it: 'new' (not called yet), 'called',
  -- 'interested', 'joined' (venue_id), 'declined', or 'wrong' (closed, not
  -- a ground, or found twice).
  status             text not null default 'new'
                     check (status in ('new', 'called', 'interested', 'joined', 'declined', 'wrong')),
  admin_note         text check (char_length(admin_note) <= 1000),
  venue_id           uuid references public.venues (id) on delete set null,
  -- The same ground found again: its name in small letters, without spaces
  -- or punctuation ('Hi-Tech Futsal' and 'hitech futsal'), in its dzongkhag.
  name_key           text generated always as (lower(regexp_replace(name, '[^[:alnum:]]+', '', 'g'))) stored,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);
create unique index if not exists ground_leads_name_idx on public.ground_leads (dzongkhag, name_key);
create index if not exists ground_leads_status_idx on public.ground_leads (status, dzongkhag);

drop trigger if exists ground_leads_updated_at on public.ground_leads;
create trigger ground_leads_updated_at before update on public.ground_leads
  for each row execute function public.set_updated_at();

-- Admins read them and note how the call went; the import adds them (with
-- the service role key, which RLS doesn't stop).
alter table public.ground_leads enable row level security;
revoke all on public.ground_leads from anon, authenticated;
grant select, update on public.ground_leads to authenticated;

drop policy if exists "ground_leads: admins read" on public.ground_leads;
create policy "ground_leads: admins read"
  on public.ground_leads for select to authenticated
  using ((select public.is_admin()));

drop policy if exists "ground_leads: admins edit" on public.ground_leads;
create policy "ground_leads: admins edit"
  on public.ground_leads for update to authenticated
  using ((select public.is_admin()))
  with check ((select public.is_admin()));


-- ---------------------------------------------------------------------
-- 24. Getting in touch through Kuzu Help: calls, WhatsApp and bookings
-- ---------------------------------------------------------------------
-- Every tap on Call or WhatsApp on a ground's or a worker's page is kept in
-- contact_events, with where the person was, roughly: a dzongkhag and town
-- (the dzongkhag the phone is in, when the app already has its place; else
-- their profile's area; else the area they were looking at grounds in).
-- Never more exact. Admins see each one with the person's name and phone,
-- with the bookings asked for in the app (contact_activity; Settings ->
-- Contacts and bookings). A ground's manager sees only how many and from
-- where (venue_contact_summary), never who: tapping Call isn't agreeing to
-- give the ground your number. Visitors who aren't logged in count too,
-- without a name: [visitor_id] is a random ID their browser or phone keeps.
-- The same tap by the same person within the hour counts once. Admins and
-- the ground's own manager tapping aren't kept.

create table if not exists public.contact_events (
  id          uuid primary key default gen_random_uuid(),
  venue_id    uuid references public.venues (id) on delete cascade,
  worker_id   uuid references public.worker_profiles (id) on delete cascade,
  user_id     uuid references public.profiles (id) on delete set null, -- null: a visitor, or an account since deleted
  visitor_id  uuid,                                                   -- visitors only
  method      text not null check (method in ('call', 'whatsapp')),
  dzongkhag   text check (char_length(dzongkhag) <= 40),
  town        text check (char_length(town) <= 80),
  created_at  timestamptz not null default now(),
  constraint contact_events_one_place check ((venue_id is null) <> (worker_id is null))
);
create index if not exists contact_events_venue_idx on public.contact_events (venue_id, created_at desc);
create index if not exists contact_events_worker_idx on public.contact_events (worker_id, created_at desc);
create index if not exists contact_events_created_idx on public.contact_events (created_at desc);

-- Only the functions below write them, and contact_activity reads them.
alter table public.contact_events enable row level security;
revoke all on public.contact_events from anon, authenticated;

-- Keeps one tap, unless the same person made the same one in the last hour.
-- The area is cut to what the table holds; empty is left out.
create or replace function public.add_contact_event(
  venue uuid, worker uuid, by_user uuid, visitor uuid, method text, dzongkhag text, town text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if by_user is null and visitor is null then
    return;
  end if;
  if exists (
    select 1 from public.contact_events e
    where e.venue_id is not distinct from add_contact_event.venue
      and e.worker_id is not distinct from add_contact_event.worker
      and e.method = add_contact_event.method
      and e.created_at > now() - interval '1 hour'
      and case when by_user is not null then e.user_id = by_user else e.visitor_id = visitor end
  ) then
    return;
  end if;
  insert into public.contact_events (venue_id, worker_id, user_id, visitor_id, method, dzongkhag, town)
  values (
    add_contact_event.venue,
    add_contact_event.worker,
    by_user,
    case when by_user is null then visitor end,
    add_contact_event.method,
    nullif(left(trim(add_contact_event.dzongkhag), 40), ''),
    nullif(left(trim(add_contact_event.town), 80), '')
  );
end;
$$;

revoke execute on function public.add_contact_event(uuid, uuid, uuid, uuid, text, text, text)
  from public, anon, authenticated;

-- C3 for grounds: someone tapped Call or WhatsApp on a ground's page.
-- Anyone, logged in or not ([visitor]: the random ID of one who isn't);
-- only grounds players can see. A flood of visitors' taps on one ground (a
-- script) stops counting after 100 in an hour.
create or replace function public.record_venue_contact(
  venue uuid, method text, visitor uuid default null, dzongkhag text default null, town text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := (select auth.uid());
begin
  if method not in ('call', 'whatsapp') then
    raise exception 'Unknown contact method: %', method using errcode = '22023';
  end if;
  if me is not null and (not public.is_active_profile(me) or public.is_admin()) then
    return;
  end if;
  if not exists (
    select 1 from public.venue_directory d
    where d.id = record_venue_contact.venue and d.manager_id is distinct from me
  ) then
    return;
  end if;
  if me is null and (
    select count(*) from public.contact_events e
    where e.venue_id = record_venue_contact.venue and e.visitor_id is not null
      and e.created_at > now() - interval '1 hour'
  ) >= 100 then
    return;
  end if;
  perform public.add_contact_event(venue, null, me, visitor, method, dzongkhag, town);
end;
$$;

revoke execute on function public.record_venue_contact(uuid, text, uuid, text, text) from public;
grant execute on function public.record_venue_contact(uuid, text, uuid, text, text) to anon, authenticated;

-- Settings -> Contacts and bookings, for admins (anyone else gets no rows):
-- every tap kept, and every booking asked for in the app (ground_bookings,
-- kind 'customer'). [method]: 'call', 'whatsapp' or 'booking'. The person's
-- name and phone are their profile's (a booking's: as given when booking);
-- null for a visitor (visitor_id: theirs, to count each one once), or an
-- account since deleted. A booking's area is its player's profile's.
create or replace view public.contact_activity with (security_invoker = false) as
select
  e.id,
  e.method,
  e.venue_id,
  e.worker_id,
  coalesce(v.name, w.full_name, '') as place_name,
  e.user_id,
  e.visitor_id,
  p.full_name as user_name,
  p.phone     as user_phone,
  p.email     as user_email,
  e.dzongkhag,
  e.town,
  null::text  as booking_status,
  e.created_at
from public.contact_events e
left join public.venues v on v.id = e.venue_id
left join public.profiles w on w.id = e.worker_id
left join public.profiles p on p.id = e.user_id
where (select public.is_admin())
union all
select
  b.id,
  'booking',
  v.id,
  null,
  v.name,
  b.booked_by,
  null,
  coalesce(nullif(b.contact_name, ''), p.full_name),
  coalesce(b.contact_phone, p.phone),
  p.email,
  p.dzongkhag,
  p.town,
  b.status,
  b.created_at
from public.ground_bookings b
join public.grounds g on g.id = b.ground_id
join public.venues v on v.id = g.venue_id
join public.profiles p on p.id = b.booked_by
where b.kind = 'customer' and (select public.is_admin());

revoke all on public.contact_activity from anon, authenticated;
grant select on public.contact_activity to authenticated;

-- A ground's page, for its manager (or an admin): how many got in touch
-- through Kuzu Help from [first_day] to [last_day] (Bhutan dates), by the
-- dzongkhag they were in (null: not known). Never who.
create or replace function public.venue_contact_summary(venue uuid, first_day date, last_day date)
returns table (dzongkhag text, calls int, whatsapps int, bookings int)
language sql
stable
security definer
set search_path = ''
as $$
  select a.dzongkhag,
         (count(*) filter (where a.method = 'call'))::int,
         (count(*) filter (where a.method = 'whatsapp'))::int,
         (count(*) filter (where a.method = 'booking'))::int
  from (
    select e.dzongkhag, e.method, e.created_at
    from public.contact_events e
    where e.venue_id = venue
    union all
    select p.dzongkhag, 'booking', b.created_at
    from public.ground_bookings b
    join public.grounds g on g.id = b.ground_id
    join public.profiles p on p.id = b.booked_by
    where g.venue_id = venue and b.kind = 'customer'
  ) a
  where public.can_manage_venue(venue)
    and last_day - first_day between 0 and 366
    and a.created_at >= first_day::timestamp at time zone 'Asia/Thimphu'
    and a.created_at < (last_day + 1)::timestamp at time zone 'Asia/Thimphu'
  group by a.dzongkhag;
$$;

revoke execute on function public.venue_contact_summary(uuid, date, date) from public, anon;
grant execute on function public.venue_contact_summary(uuid, date, date) to authenticated;


-- ---------------------------------------------------------------------
-- 25. Admins delete a ground
-- ---------------------------------------------------------------------
-- For a ground added to try things out, or by mistake (a real one that
-- stops is paused instead, and keeps its history). Everything that's its
-- goes with it: its grounds and timings, bookings and regular bookings,
-- tournaments, inventory, games needing an opponent, contacts, and its
-- subscription and billing history (every reference to venues is on delete
-- cascade). Its manager's account stays. A ground to invite that became it
-- goes back to Interested; an application that became it forgets it.

create or replace function public.delete_venue(venue uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'Only admins can delete grounds' using errcode = '42501';
  end if;

  update public.ground_leads
  set status = 'interested'
  where venue_id = venue and status = 'joined';

  delete from public.venues where id = venue;
  if not found then
    raise exception 'No ground with this ID' using errcode = 'P0002';
  end if;
end;
$$;

revoke execute on function public.delete_venue(uuid) from public, anon;
grant execute on function public.delete_venue(uuid) to authenticated;


-- ---------------------------------------------------------------------
-- 26. Admins add grounds to invite by hand
-- ---------------------------------------------------------------------
-- Grounds the research missed (section 23), added from Grounds to invite:
-- its details as Correct details has them, and its dzongkhag. It starts as
-- not called yet. Another with its name in its dzongkhag is refused (23505).
grant insert (name, kind, sports, dzongkhag, town, address, phone, is_indoor, price_per_hour_nu, notes, status,
  admin_note) on public.ground_leads to authenticated;

drop policy if exists "ground_leads: admins add" on public.ground_leads;
create policy "ground_leads: admins add"
  on public.ground_leads for insert to authenticated
  with check ((select public.is_admin()) and status = 'new');


-- ---------------------------------------------------------------------
-- 27. Admins edit a ground's manager
-- ---------------------------------------------------------------------
-- Edit manager, on a ground's page: the same person, their name and mobile
-- number put right. They are the manager's own profile, so they change on
-- every ground the manager runs. The email stays: it is their login, and
-- another email is another account (Change manager). The mobile is +975
-- and 8 digits; a missing name or mobile is refused (22023).
create or replace function public.update_venue_manager(venue uuid, manager_name text, manager_phone text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  manager uuid;
begin
  if not public.is_admin() then
    raise exception 'Only admins can edit a venue''s manager' using errcode = '42501';
  end if;
  select v.manager_id into manager from public.venues v where v.id = venue;
  if manager is null then
    raise exception 'This venue has no manager' using errcode = 'P0002';
  end if;
  if coalesce(btrim(manager_name), '') = '' or coalesce(manager_phone, '') !~ '^\+975[0-9]{8}$' then
    raise exception 'A name and a mobile number (+975 and 8 digits) are needed' using errcode = '22023';
  end if;

  update public.profiles
  set full_name = btrim(manager_name), phone = manager_phone
  where id = manager;
end;
$$;

revoke execute on function public.update_venue_manager(uuid, text, text) from public, anon;
grant execute on function public.update_venue_manager(uuid, text, text) to authenticated;


-- ---------------------------------------------------------------------
-- 28. A new manager's notices say they joined as a ground manager
-- ---------------------------------------------------------------------
-- An admin adds a manager (create-venue-manager), or approves a ground
-- (review-venue-application): the account is made first, as a customer,
-- and its welcome and the admins' 'new user' notice (5a) say so; a moment
-- later set_venue_manager makes it a ground manager. Then they say that
-- instead, as claim_signup_role does for Google sign-ups. Only for an
-- account made in the last 10 minutes: one that has been a customer for a
-- while keeps the notice of how it joined.
create or replace function public.handle_new_account_made_manager()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if exists (select 1 from auth.users u where u.id = new.id and u.created_at > now() - interval '10 minutes') then
    update public.notifications n
    set data = n.data || jsonb_build_object('role', 'ground_manager')
    where (n.user_id = new.id and n.type = 'welcome') or (n.actor_id = new.id and n.type = 'new_user');
  end if;
  return new;
end;
$$;

revoke execute on function public.handle_new_account_made_manager() from public, anon, authenticated;

drop trigger if exists profiles_new_manager_notices on public.profiles;
create trigger profiles_new_manager_notices
  after update of role on public.profiles
  for each row when (new.role = 'ground_manager' and old.role is distinct from 'ground_manager')
  execute function public.handle_new_account_made_manager();

-- Managers added before this: those given a ground within 10 minutes of
-- their account being made.
update public.notifications n
set data = n.data || jsonb_build_object('role', 'ground_manager')
from public.profiles p
join auth.users u on u.id = p.id
where p.role = 'ground_manager'
  and ((n.user_id = p.id and n.type = 'welcome') or (n.actor_id = p.id and n.type = 'new_user'))
  and n.data ->> 'role' is distinct from 'ground_manager'
  and exists (
    select 1 from public.notifications a
    where a.user_id = p.id and a.type = 'venue_assigned' and a.created_at < u.created_at + interval '10 minutes'
  );


-- Make the app's API see the new functions now, not in a few minutes.
notify pgrst, 'reload schema';
