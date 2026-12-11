-- =====================================================================
-- The counter's customer is chosen from a dropdown of the organisation's
-- members (searched on the device), so the till gets the whole list:
--   * sales_members(venue_id): for whoever sells at the counter
--     (sales.counter), every member of the organisation (every branch's),
--     by name: their name, card code and phone.
--   * sales_find_members (20261211000006_sales_customers.sql), the search
--     it replaces, goes.
-- Safe to re-run.
-- =====================================================================

create or replace function public.sales_members(venue_id uuid)
returns table (id uuid, full_name text, code text, phone text)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_venue uuid := sales_members.venue_id;
begin
  if not public.has_venue_permission(v_venue, 'sales.counter') then
    raise exception 'Your role here doesn''t include the sales counter.';
  end if;
  return query
    select m.id, m.full_name, m.code, m.phone
    from public.gym_members m
    where m.venue_id = any (public.organisation_branches(v_venue))
    order by lower(m.full_name), m.id
    limit 5000;
end;
$$;

revoke execute on function public.sales_members(uuid) from public, anon;
grant execute on function public.sales_members(uuid) to authenticated;

drop function if exists public.sales_find_members(uuid, text);
