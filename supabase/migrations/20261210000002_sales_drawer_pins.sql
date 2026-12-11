-- Cash drawer PINs. Each person who sells opens and closes a cash drawer with
-- their own 4-digit PIN, which only the organisation's owner sets (their own
-- too); a sale needs none. Only a bcrypt hash is kept, in the private schema:
-- the app never reads it. Five wrong PINs in a row lock that person's PIN for
-- 15 minutes; the owner setting a new one clears the lock. sales_open_shift
-- and sales_close_shift now take the PIN and their old forms are dropped, so
-- no drawer opens or closes without one. Safe to re-run.

create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

create table if not exists private.sales_pins (
  venue_id        uuid not null references public.venues(id) on delete cascade,
  user_id         uuid not null references public.profiles(id) on delete cascade,
  pin_hash        text not null,
  set_by          uuid references public.profiles(id) on delete set null,
  set_at          timestamptz not null default now(),
  failed_attempts int not null default 0 check (failed_attempts >= 0),
  locked_until    timestamptz,
  constraint sales_pins_pkey primary key (venue_id, user_id)
);
revoke all on private.sales_pins from public, anon, authenticated;

-- Whether [who] may sell at [venue]: has_venue_permission's rule for
-- 'sales.counter', for someone other than the caller.
create or replace function private.sales_can_sell(venue uuid, who uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.venue_staff s
    join public.venues v on v.id = s.venue_id
    join public.roles r on r.key = s.role and r.is_active
                       and (r.organisation_id is null or r.organisation_id = v.organisation_id)
    join public.profiles p on p.id = s.user_id and p.is_active
    left join public.organisation_role_settings o on o.organisation_id = v.organisation_id and o.role_id = r.id
    where s.venue_id = venue and s.user_id = who
      and coalesce(o.is_active, true)
      and (r.key = 'owner'
           or (coalesce(o.custom_permissions, false) and exists (
                 select 1 from public.organisation_role_permissions op
                 where op.organisation_id = o.organisation_id and op.role_id = r.id and op.permission_key = 'sales.counter'))
           or (not coalesce(o.custom_permissions, false) and exists (
                 select 1 from public.role_permissions rp where rp.role_id = r.id and rp.permission_key = 'sales.counter')))
  );
$$;

-- A PIN too easy to guess: one digit four times (1111), or a run (1234, 9876).
create or replace function private.sales_weak_pin(pin text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select pin ~ '^([0-9])\1{3}$' or position(pin in '0123456789') > 0 or position(pin in '9876543210') > 0;
$$;

revoke execute on function private.sales_can_sell(uuid, uuid), private.sales_weak_pin(text) from public, anon, authenticated;

-- The owner sets [user_id]'s PIN at [venue_id]: someone who sells there (the
-- owner too), 4 digits, not easy to guess. Clears any lock.
create or replace function public.sales_set_pin(venue_id uuid, user_id uuid, pin text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_venue_owner(sales_set_pin.venue_id) then
    raise exception 'Only the owner sets cash drawer PINs.';
  end if;
  if not private.sales_can_sell(sales_set_pin.venue_id, sales_set_pin.user_id) then
    raise exception 'They don''t sell at the counter here.';
  end if;
  if sales_set_pin.pin is null or sales_set_pin.pin !~ '^[0-9]{4}$' then
    raise exception 'A PIN is 4 digits.';
  end if;
  if private.sales_weak_pin(sales_set_pin.pin) then
    raise exception 'Choose a PIN that''s harder to guess (not 1111 or 1234).';
  end if;
  insert into private.sales_pins (venue_id, user_id, pin_hash, set_by)
  values (sales_set_pin.venue_id, sales_set_pin.user_id,
          extensions.crypt(sales_set_pin.pin, extensions.gen_salt('bf', 8)), (select auth.uid()))
  on conflict on constraint sales_pins_pkey do update
    set pin_hash = excluded.pin_hash, set_by = excluded.set_by, set_at = now(), failed_attempts = 0, locked_until = null;
end;
$$;

-- The owner removes [user_id]'s PIN at [venue_id]: they can't open a drawer
-- until a new one is set.
create or replace function public.sales_remove_pin(venue_id uuid, user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_venue_owner(sales_remove_pin.venue_id) then
    raise exception 'Only the owner sets cash drawer PINs.';
  end if;
  delete from private.sales_pins x where x.venue_id = sales_remove_pin.venue_id and x.user_id = sales_remove_pin.user_id;
end;
$$;

-- For the owner: everyone who sells at [venue_id] (the owner first), when
-- their PIN was set (null: none yet), and until when it's locked.
create or replace function public.sales_drawer_pins(venue_id uuid)
returns table (user_id uuid, full_name text, role_name text, pin_set_at timestamptz, locked_until timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_venue_owner(sales_drawer_pins.venue_id) then
    raise exception 'Only the owner sets cash drawer PINs.';
  end if;
  return query
    select s.user_id, p.full_name,
           coalesce((select r.name from public.roles r
                     where r.key = s.role and (r.organisation_id is null or r.organisation_id = v.organisation_id)
                     order by r.organisation_id nulls last limit 1), s.role),
           x.set_at, case when x.locked_until > now() then x.locked_until end
    from public.venue_staff s
    join public.venues v on v.id = s.venue_id
    join public.profiles p on p.id = s.user_id
    left join private.sales_pins x on x.venue_id = s.venue_id and x.user_id = s.user_id
    where s.venue_id = sales_drawer_pins.venue_id and private.sales_can_sell(s.venue_id, s.user_id)
    order by s.role = 'owner' desc, p.full_name;
end;
$$;

-- The caller's own PIN at [venue_id]: whether it's set, and until when it's
-- locked (null: it isn't).
create or replace function public.sales_my_pin(venue_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object('set', x.user_id is not null,
                            'locked_until', case when x.locked_until > now() then x.locked_until end)
  from (select 1) one
  left join private.sales_pins x on x.venue_id = sales_my_pin.venue_id and x.user_id = (select auth.uid());
$$;

-- The caller's own [pin] at [venue]: null when it's right; else what's wrong,
-- as sales_open_shift answers it. A wrong one counts (five in a row lock it
-- for 15 minutes); a right one clears the count. Only for the functions here.
create or replace function private.sales_check_pin(venue uuid, pin text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := (select auth.uid());
  v_pin private.sales_pins;
begin
  select * into v_pin from private.sales_pins x
  where x.venue_id = venue and x.user_id = v_me
  for update;
  if not found then
    return jsonb_build_object('error', 'no_pin');
  end if;
  if v_pin.locked_until > now() then
    return jsonb_build_object('error', 'locked', 'minutes', ceil(extract(epoch from v_pin.locked_until - now()) / 60)::int);
  end if;
  if pin is null or extensions.crypt(pin, v_pin.pin_hash) <> v_pin.pin_hash then
    if v_pin.failed_attempts + 1 >= 5 then
      update private.sales_pins x set failed_attempts = 0, locked_until = now() + interval '15 minutes'
      where x.venue_id = venue and x.user_id = v_me;
      return jsonb_build_object('error', 'locked', 'minutes', 15);
    end if;
    update private.sales_pins x set failed_attempts = x.failed_attempts + 1
    where x.venue_id = venue and x.user_id = v_me;
    return jsonb_build_object('error', 'wrong_pin', 'tries_left', 4 - v_pin.failed_attempts);
  end if;
  if v_pin.failed_attempts > 0 or v_pin.locked_until is not null then
    update private.sales_pins x set failed_attempts = 0, locked_until = null
    where x.venue_id = venue and x.user_id = v_me;
  end if;
  return null;
end;
$$;
revoke execute on function private.sales_check_pin(uuid, text) from public, anon, authenticated;

drop function if exists public.sales_open_shift(uuid, int);

-- The caller opens their cash drawer at [venue_id] with [opening_cash] in it
-- and their own [pin]. {"shift_id": ...} when it opens; else {"error":
-- "no_pin"}, {"error": "wrong_pin", "tries_left": n} or {"error": "locked",
-- "minutes": n}. A wrong PIN is answered, not raised, so its count is kept.
create or replace function public.sales_open_shift(venue_id uuid, opening_cash int, pin text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_refused jsonb;
  v_id uuid;
begin
  if not public.has_venue_permission(sales_open_shift.venue_id, 'sales.counter') then
    raise exception 'Your role here doesn''t include the sales counter.';
  end if;
  if sales_open_shift.opening_cash is null or sales_open_shift.opening_cash not between 0 and 10000000 then
    raise exception 'Enter the cash in the drawer (0 or more).';
  end if;
  if exists (select 1 from public.sales_shifts s
             where s.venue_id = sales_open_shift.venue_id and s.opened_by = (select auth.uid()) and s.closed_at is null) then
    raise exception 'Your cash drawer is already open.';
  end if;
  v_refused := private.sales_check_pin(sales_open_shift.venue_id, sales_open_shift.pin);
  if v_refused is not null then
    return v_refused;
  end if;
  insert into public.sales_shifts (venue_id, opened_by, opening_cash)
  values (sales_open_shift.venue_id, (select auth.uid()), sales_open_shift.opening_cash)
  returning id into v_id;
  return jsonb_build_object('shift_id', v_id);
end;
$$;

drop function if exists public.sales_close_shift(uuid, int, text);

-- Closes [shift_id] with the cash counted, by its opener or the owner or a
-- manager (someone who left without closing), each with their own [pin].
-- {"difference": counted less expected} (0 when it matches, below 0 when
-- cash is short); a refused PIN is answered as sales_open_shift answers it.
create or replace function public.sales_close_shift(shift_id uuid, counted_cash int, pin text, note text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_shift public.sales_shifts;
  v_expected int;
  v_refused jsonb;
  v_note text := nullif(trim(coalesce(sales_close_shift.note, '')), '');
begin
  select * into v_shift from public.sales_shifts s where s.id = sales_close_shift.shift_id for update;
  if v_shift.id is null
     or not (public.has_venue_permission(v_shift.venue_id, 'sales.manage')
             or (v_shift.opened_by = (select auth.uid()) and public.has_venue_permission(v_shift.venue_id, 'sales.counter'))) then
    raise exception 'This cash drawer isn''t there any more.';
  end if;
  if v_shift.closed_at is not null then
    raise exception 'This cash drawer is already closed.';
  end if;
  if sales_close_shift.counted_cash is null or sales_close_shift.counted_cash not between 0 and 10000000 then
    raise exception 'Enter the cash you counted (0 or more).';
  end if;
  if char_length(v_note) > 500 then
    raise exception 'Keep the note under 500 characters.';
  end if;
  v_refused := private.sales_check_pin(v_shift.venue_id, sales_close_shift.pin);
  if v_refused is not null then
    return v_refused;
  end if;
  v_expected := public.sales_expected_cash(v_shift.id);
  update public.sales_shifts s
     set closed_at = now(), closed_by = (select auth.uid()), expected_cash = v_expected,
         counted_cash = sales_close_shift.counted_cash, note = v_note
   where s.id = v_shift.id;
  return jsonb_build_object('difference', sales_close_shift.counted_cash - v_expected);
end;
$$;

revoke execute on function public.sales_set_pin(uuid, uuid, text), public.sales_remove_pin(uuid, uuid),
  public.sales_drawer_pins(uuid), public.sales_my_pin(uuid), public.sales_open_shift(uuid, int, text),
  public.sales_close_shift(uuid, int, text, text) from public, anon;
grant execute on function public.sales_set_pin(uuid, uuid, text), public.sales_remove_pin(uuid, uuid),
  public.sales_drawer_pins(uuid), public.sales_my_pin(uuid), public.sales_open_shift(uuid, int, text),
  public.sales_close_shift(uuid, int, text, text) to authenticated;
