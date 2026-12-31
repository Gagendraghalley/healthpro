-- Lists read up to 10,000 rows (the app shows them ten at a time): the
-- counter's members, an item's stock movements, and bank lines not filed yet.
-- Each function is as it was but for its limit.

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
    limit 10000;
end;
$$;

create or replace function public.office_stock_moves_of(item_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
begin
  if not coalesce((select public.office_stock_can(i) from public.office_stock_items i where i.id = office_stock_moves_of.item_id), false) then
    raise exception 'This item isn''t there any more.';
  end if;
  return coalesce((
    select jsonb_agg(to_jsonb(x) order by x.created_at desc)
    from (select m.id, m.on_day, m.kind, m.change, m.value, m.quantity_after, m.note, m.undone, m.created_at,
                 (select nullif(trim(p.full_name), '') from public.profiles p where p.id = m.created_by) as by
          from public.office_stock_moves m where m.item_id = office_stock_moves_of.item_id order by m.created_at desc limit 10000) x), '[]'::jsonb);
end;
$$;

create or replace function public.office_unfiled_bank_lines(venue_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_org uuid := public.office_check(office_unfiled_bank_lines.venue_id, 'office.bank');
begin
  return coalesce((
    select jsonb_agg(to_jsonb(u) order by u.on_day desc, u.at desc)
    from (
      select p.id, 'payment' as source,
             ((case when p.method = 'credit' then p.credit_paid_at else p.created_at end) at time zone 'Asia/Thimphu')::date as on_day,
             case when p.method = 'credit' then p.credit_paid_at else p.created_at end as at,
             (case when p.method = 'credit' then p.credit_paid_method else p.method end) as method,
             concat_ws(' · ', case p.module_key when 'sales_counter' then 'Counter sale' when 'gym_membership' then 'Membership payment'
                                                else 'Payment' end, nullif(trim(p.payer_name), '')) as details,
             case when p.method = 'credit' then p.credit_paid_reference else p.reference end as ref,
             p.receipt_no, v.name as branch, p.amount::bigint as money_in, 0::bigint as money_out
      from public.payments p
      join public.venues v on v.id = p.venue_id
      where v.organisation_id = v_org and p.bank_account_id is null and p.status = 'completed'
        and (case when p.method = 'credit' then p.credit_paid_method else p.method end) in ('mbob', 'bank')
      union all
      select e.id, 'expense',
             case when e.method = 'credit' then (e.credit_paid_at at time zone 'Asia/Thimphu')::date else e.spent_on end,
             case when e.method = 'credit' then e.credit_paid_at else e.created_at end, (case when e.method = 'credit' then e.credit_paid_method else e.method end),
             concat_ws(' · ', upper(left(public.gym_expense_label(e.category), 1)) || substr(public.gym_expense_label(e.category), 2),
                       nullif(trim(e.paid_to), '')),
             null, null, v.name, 0::bigint, e.amount::bigint
      from public.gym_expenses e
      join public.venues v on v.id = e.venue_id
      where v.organisation_id = v_org and e.bank_account_id is null
        and (case when e.method = 'credit' then e.credit_paid_method else e.method end) in ('mbob', 'bank')
      order by 3 desc
      limit 10000
    ) u), '[]'::jsonb);
end;
$$;
