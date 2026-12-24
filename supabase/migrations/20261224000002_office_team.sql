-- Office: the team flows into the staff list.
--
-- Everyone on a branch's Staff page (venue_staff), the owners aside, is on
-- Office → Staff list by themselves, linked by user_id, so attendance and
-- payroll never need them typed again. Someone already added by hand with the
-- same phone or email is linked, not added twice. Taken off every branch of
-- the organisation, the day they left is set; put back, it is cleared. Workers
-- without the app are still added in Office. Safe to re-run.

alter table public.office_employees add column if not exists user_id uuid
  constraint office_employees_user_id_fkey references public.profiles (id) on delete set null;
create unique index if not exists office_employees_org_user on public.office_employees (organisation_id, user_id)
  where user_id is not null;

-- Puts [user_id], on [venue_id]'s team, on its organisation's staff list from
-- [joined_on]. Already there: with [rejoin], back from having left.
create or replace function public.office_take_team_member(venue_id uuid, user_id uuid, joined_on date, rejoin boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_org uuid;
  v_role text;
  v_role_name text;
  v_name text;
  v_phone text;
  v_email text;
  v_id uuid;
begin
  select v.organisation_id into v_org from public.venues v where v.id = office_take_team_member.venue_id;
  select s.role into v_role from public.venue_staff s
  where s.venue_id = office_take_team_member.venue_id and s.user_id = office_take_team_member.user_id;
  if v_org is null or v_role is null or v_role = 'owner' then
    return;
  end if;

  select e.id into v_id from public.office_employees e where e.organisation_id = v_org and e.user_id = office_take_team_member.user_id;
  if v_id is not null then
    if office_take_team_member.rejoin then
      update public.office_employees e set left_on = null where e.id = v_id and e.left_on is not null;
    end if;
    return;
  end if;

  select nullif(trim(p.full_name), ''), nullif(trim(p.phone), ''), nullif(lower(trim(p.email)), '')
  into v_name, v_phone, v_email
  from public.profiles p where p.id = office_take_team_member.user_id;
  v_name := left(coalesce(v_name, split_part(v_email, '@', 1), ''), 100);
  if char_length(v_name) < 2 then
    v_name := 'Team member';
  end if;
  select r.name into v_role_name from public.roles r where r.key = v_role;

  -- Added by hand before: the same phone (its last 8 digits) or email.
  select e.id into v_id from public.office_employees e
  where e.organisation_id = v_org and e.user_id is null
    and ((v_phone is not null and char_length(regexp_replace(v_phone, '\D', '', 'g')) >= 8
          and right(regexp_replace(coalesce(e.phone, ''), '\D', '', 'g'), 8) = right(regexp_replace(v_phone, '\D', '', 'g'), 8))
         or (v_email is not null and lower(e.email) = v_email))
  order by e.left_on nulls first, e.created_at
  limit 1;
  if v_id is not null then
    update public.office_employees e
    set user_id = office_take_team_member.user_id, left_on = case when office_take_team_member.rejoin then null else e.left_on end
    where e.id = v_id;
    return;
  end if;

  insert into public.office_employees (organisation_id, venue_id, full_name, position, phone, email, joined_on, user_id,
                                       created_by, updated_by)
  values (v_org, office_take_team_member.venue_id, v_name, left(v_role_name, 60), left(v_phone, 20), left(v_email, 120),
          office_take_team_member.joined_on, office_take_team_member.user_id, (select auth.uid()), (select auth.uid()))
  on conflict (organisation_id, user_id) where user_id is not null do nothing;
end;
$$;

-- [user_id] is no longer on any team of [organisation_id]: the day they left
-- is today (or the day they joined, if later).
create or replace function public.office_team_member_left(organisation_id uuid, user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
begin
  if office_team_member_left.organisation_id is null or exists (
    select 1 from public.venue_staff s join public.venues v on v.id = s.venue_id
    where v.organisation_id = office_team_member_left.organisation_id and s.user_id = office_team_member_left.user_id
  ) then
    return;
  end if;
  update public.office_employees e
  set left_on = greatest(e.joined_on, public.bhutan_today())
  where e.organisation_id = office_team_member_left.organisation_id and e.user_id = office_team_member_left.user_id
    and e.left_on is null;
end;
$$;

create or replace function public.office_follow_team()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op in ('UPDATE', 'DELETE') then
    perform public.office_team_member_left((select v.organisation_id from public.venues v where v.id = old.venue_id), old.user_id);
  end if;
  if tg_op in ('INSERT', 'UPDATE') then
    perform public.office_take_team_member(new.venue_id, new.user_id, public.bhutan_today(), true);
  end if;
  return null;
end;
$$;

drop trigger if exists venue_staff_office on public.venue_staff;
create trigger venue_staff_office after insert or update of venue_id, role or delete on public.venue_staff
  for each row execute function public.office_follow_team();

revoke all on function public.office_take_team_member(uuid, uuid, date, boolean) from public, anon, authenticated;
revoke all on function public.office_team_member_left(uuid, uuid) from public, anon, authenticated;
revoke all on function public.office_follow_team() from public, anon, authenticated;

-- The team as it is now, each from the day they were added. Someone already
-- linked is left as they are.
do $$
declare
  r record;
begin
  for r in select s.venue_id, s.user_id, s.created_at from public.venue_staff s where s.role <> 'owner' order by s.created_at loop
    perform public.office_take_team_member(r.venue_id, r.user_id, (r.created_at at time zone 'Asia/Thimphu')::date, false);
  end loop;
end;
$$;

-- Someone on the team stays on the list while they are: take them off the
-- team (the Staff page), or set the day they left.
create or replace function public.office_delete_employee(employee_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_org uuid;
  v_user uuid;
begin
  select e.organisation_id, e.user_id into v_org, v_user from public.office_employees e where e.id = office_delete_employee.employee_id;
  if v_org is null or not (public.office_can(v_org, 'office.attendance') or public.office_can(v_org, 'office.payroll')) then
    raise exception 'This employee isn''t there any more.';
  end if;
  if v_user is not null and exists (
    select 1 from public.venue_staff s join public.venues v on v.id = s.venue_id
    where v.organisation_id = v_org and s.user_id = v_user
  ) then
    raise exception 'They are on the team, so they stay on the list. Take them off the Staff page, or set the day they left.';
  end if;
  if exists (select 1 from public.office_payslips s where s.employee_id = office_delete_employee.employee_id and s.status = 'paid') then
    raise exception 'They have been paid through payroll, so they stay on the list. Set the day they left instead.';
  end if;
  delete from public.office_payslips s where s.employee_id = office_delete_employee.employee_id;
  delete from public.office_employees e where e.id = office_delete_employee.employee_id;
end;
$$;
