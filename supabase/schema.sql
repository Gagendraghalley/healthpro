-- =====================================================================
-- Kuzu Help - database schema (version 1)
-- Run ONCE in Supabase > SQL Editor on a fresh project.
-- Running it twice gives 'already exists' errors: use a fresh project instead.
-- =====================================================================
-- Creates:
--   Table:     profiles (RLS enabled)
--   Bucket:    avatars (public)
--   Trigger:   create profiles row on sign-up using full_name metadata
--   (Sports grounds, tournaments and everything else are in updates.sql:
--    run it after this.)
--
-- Kuzu Help is sports grounds only for now. Home services (workers and
-- the customers who hire them) come in a later phase; the first version of
-- this file had them, and updates.sql section 0 takes them out of
-- databases made with it.
--
-- Security rules it guarantees:
--   * users cannot set their own role (only admins, and only in updates.sql's functions)
--   * uploads only allowed inside the user's own <user-id>/ folder
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Tables
-- ---------------------------------------------------------------------

-- One row per user, created automatically on sign-up (section 3).
create table public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  full_name   text not null default '',
  role        text not null default 'player'
              check (role in ('player', 'admin')),
  email       text,
  phone       text,                       -- +975XXXXXXXX
  avatar_url  text,
  dzongkhag   text,
  town        text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);


-- ---------------------------------------------------------------------
-- 2. Helper functions
-- ---------------------------------------------------------------------

create function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger profiles_updated_at before update on public.profiles
  for each row execute function public.set_updated_at();

-- Used by the security rules. 'security definer' lets them read the caller's
-- role without running into the profiles table's own rules.
create function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid()) and role = 'admin'
  );
$$;


-- ---------------------------------------------------------------------
-- 3. Create a profile on sign-up
-- ---------------------------------------------------------------------
-- The app sends full_name as sign-up metadata. Everyone signs up as a
-- player: nobody can sign up as an admin.
create function public.handle_new_user()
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
    'player',
    new.email,
    case when coalesce(new.phone, '') <> '' then '+' || new.phone end
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();


-- ---------------------------------------------------------------------
-- 4. Who can do what (Row Level Security)
-- ---------------------------------------------------------------------
-- Supabase grants everything to 'anon' (not logged in) and 'authenticated'
-- by default. Start from nothing and give back only what the app needs.

alter table public.profiles enable row level security;

revoke all on public.profiles from anon, authenticated;

revoke execute on function public.is_admin() from public, anon;
grant execute on function public.is_admin() to authenticated;

-- profiles: read and edit your own row (admins read all). Only name, photo
-- and location are editable; roles change only through updates.sql's functions.
grant select on public.profiles to authenticated;
grant update (full_name, avatar_url, dzongkhag, town) on public.profiles to authenticated;

create policy "profiles: read own, admins read all"
  on public.profiles for select to authenticated
  using (id = (select auth.uid()) or (select public.is_admin()));

create policy "profiles: update own"
  on public.profiles for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));


-- ---------------------------------------------------------------------
-- 5. Storage: profile photos
-- ---------------------------------------------------------------------
-- Upload images with contentType 'image/jpeg' (or png/webp), or the bucket
-- rejects them.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 2097152, array['image/jpeg', 'image/png', 'image/webp']);

-- Uploads only inside your own <user-id>/ folder (see storage_paths.dart).
create policy "storage: upload into own folder"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

create policy "storage: replace own files"
  on storage.objects for update to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

create policy "storage: delete own files"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

-- Avatars are public, so anyone can view them through their public URL.
-- Through the API you can read your own.
create policy "storage: read own files"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );


-- ---------------------------------------------------------------------
-- Make yourself an admin: sign up in the app first, then run this line on
-- its own with your email.
-- update public.profiles set role = 'admin' where email = 'you@example.com';
