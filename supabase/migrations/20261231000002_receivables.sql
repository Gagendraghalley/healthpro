-- =====================================================================
-- Receivables: what each client owes, and each client's own report.
--   * gym_receivables(venue_id): every package and counter sale on credit
--     (paid or not, not voided) at the organisation's branches where the
--     caller sees income (venue.income), as one list. A member's packages
--     and counter sales share a client_key; a walk-in is known by their
--     phone, else by the name typed.
-- Safe to re-run.
-- =====================================================================

create or replace function public.gym_receivables(venue_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
begin
  if not public.has_venue_permission(gym_receivables.venue_id, 'venue.income') then
    raise exception 'Your role here doesn''t include payments and income.';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'payment_id', p.id, 'venue_id', p.venue_id, 'branch', v.name, 'module_key', p.module_key,
             'client_key', coalesce(m.id::text, 'phone:' || c.phone, 'name:' || lower(c.name)),
             'member_id', m.id, 'name', c.name, 'phone', c.phone,
             'what', coalesce(s.plan_name,
                              (select string_agg(l.name || case when l.quantity > 1 then ' × ' || l.quantity else '' end, ', ' order by l.name)
                               from public.sale_lines l where l.sale_id = x.id), 'Sale'),
             'receipt_no', p.receipt_no, 'sold_at', p.created_at, 'amount', p.amount,
             'total', case when x.id is not null then x.total else coalesce(s.price, p.amount) end,
             'due_on', p.due_on, 'note', p.reference, 'paid_at', p.credit_paid_at, 'paid_method', p.credit_paid_method,
             'paid_reference', p.credit_paid_reference) order by p.created_at desc)
    from public.payments p
    join public.venues v on v.id = p.venue_id
    left join public.gym_subscriptions s on p.module_key = 'gym_membership' and s.id = p.reference_id
    left join public.sales x on p.module_key = 'sales_counter' and x.payment_id = p.id
    left join public.gym_members m on m.id = coalesce(s.gym_member_id, x.member_id)
    cross join lateral (select
      coalesce(nullif(trim(m.full_name), ''), nullif(trim(x.customer_name), ''), nullif(trim(p.payer_name), ''), 'Unknown') as name,
      coalesce(m.phone, x.customer_phone) as phone) c
    where p.method = 'credit' and p.status = 'completed'
      and p.venue_id = any (public.organisation_branches(gym_receivables.venue_id))
      and public.has_venue_permission(p.venue_id, 'venue.income')), '[]'::jsonb);
end;
$$;

revoke execute on function public.gym_receivables(uuid) from public, anon;
grant execute on function public.gym_receivables(uuid) to authenticated;
