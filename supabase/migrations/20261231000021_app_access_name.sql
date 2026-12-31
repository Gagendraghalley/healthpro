-- The team's page is now called App access (it was Staff): as in
-- 20261224000002, only the name in the message changed.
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
    raise exception 'They are on the team, so they stay on the list. Take them off the App access page, or set the day they left.';
  end if;
  if exists (select 1 from public.office_payslips s where s.employee_id = office_delete_employee.employee_id and s.status = 'paid') then
    raise exception 'They have been paid through payroll, so they stay on the list. Set the day they left instead.';
  end if;
  delete from public.office_payslips s where s.employee_id = office_delete_employee.employee_id;
  delete from public.office_employees e where e.id = office_delete_employee.employee_id;
end;
$$;
