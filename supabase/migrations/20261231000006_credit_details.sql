-- =====================================================================
-- Receivables and payables with every detail of each credit.
--   * gym_receivables: also the kind (package or sale), the member's code,
--     the package's days, the items sold, the full price and discount, what
--     was paid at the time (parts), who recorded it, who took the payment
--     and the bank account it went into.
--   * gym_payables: also the kind (expense, asset or repair), the asset,
--     what was paid at the time, who recorded it, who paid it and the bank
--     account it came out of.
-- The fields from before are unchanged. Safe to re-run.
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
             'paid_reference', p.credit_paid_reference,
             'kind', case when x.id is not null then 'sale' else 'package' end,
             'member_code', m.code, 'start_date', s.start_date, 'end_date', s.end_date,
             'items', coalesce((select jsonb_agg(jsonb_build_object('name', l.name, 'quantity', l.quantity, 'unit_price', l.unit_price,
                                                                    'amount', l.line_total) order by l.name)
                                from public.sale_lines l where l.sale_id = x.id), '[]'::jsonb),
             'full_price', case when x.id is not null then x.subtotal else greatest(s.list_price, s.price) end,
             'discount_note', case when x.id is not null then x.discount_percent || '%'
                                   else coalesce(s.offer_name, s.discount_reason) end,
             'parts', case when x.id is not null then (
                        select coalesce(jsonb_agg(jsonb_build_object('method', q.part ->> 'method', 'amount', (q.part ->> 'amount')::int,
                                                                     'reference', q.part ->> 'reference', 'receipt_no', pp.receipt_no)
                                                  order by q.at), '[]'::jsonb)
                        from jsonb_array_elements(x.paid_parts) with ordinality q(part, at)
                        left join public.payments pp on pp.id = (q.part ->> 'payment_id')::uuid)
                      else (
                        select coalesce(jsonb_agg(jsonb_build_object('method', o.method, 'amount', o.amount, 'reference', o.reference,
                                                                     'receipt_no', o.receipt_no) order by o.receipt_no), '[]'::jsonb)
                        from public.payments o
                        where o.module_key = 'gym_membership' and o.reference_id = s.id and o.id <> p.id
                          and o.status = 'completed' and o.method <> 'credit') end,
             'recorded_by', nullif(trim(rb.full_name), ''), 'paid_by', nullif(trim(pb.full_name), ''),
             'bank_account', case when p.credit_paid_method in ('bank', 'mbob') then b.account_name || ' · ' || b.account_number end)
             order by p.created_at desc)
    from public.payments p
    join public.venues v on v.id = p.venue_id
    left join public.gym_subscriptions s on p.module_key = 'gym_membership' and s.id = p.reference_id
    left join public.sales x on p.module_key = 'sales_counter' and x.payment_id = p.id
    left join public.gym_members m on m.id = coalesce(s.gym_member_id, x.member_id)
    left join public.profiles rb on rb.id = p.recorded_by
    left join public.profiles pb on pb.id = p.credit_paid_by
    left join public.office_bank_accounts b on b.id = p.bank_account_id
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

create or replace function public.gym_payables(venue_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
begin
  if not public.has_venue_permission(gym_payables.venue_id, 'venue.income') then
    raise exception 'Your role here doesn''t include payments and income.';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'payment_id', e.id, 'venue_id', e.venue_id, 'branch', v.name, 'module_key', 'expense',
             'client_key', 'name:' || lower(regexp_replace(trim(e.paid_to), '\s+', ' ', 'g')), 'name', trim(e.paid_to),
             'what', upper(left(public.gym_expense_label(e.category), 1)) || substr(public.gym_expense_label(e.category), 2),
             'receipt_no', e.voucher_no, 'sold_at', (e.spent_on::timestamp at time zone 'Asia/Thimphu'), 'amount', e.amount,
             'total', e.amount + coalesce((select sum(o.amount) from public.gym_expenses o
                                           where o.split_id = e.split_id and o.id <> e.id), 0),
             'due_on', e.due_on, 'note', e.note, 'paid_at', e.credit_paid_at, 'paid_method', e.credit_paid_method,
             'paid_reference', e.credit_paid_reference,
             'kind', case e.source when 'asset' then 'asset' when 'maintenance' then 'repair' else 'expense' end,
             'asset', case when a.id is not null then a.name || coalesce(' (' || a.asset_code || ')', '') end,
             'parts', coalesce((select jsonb_agg(jsonb_build_object('method', o.method, 'amount', o.amount, 'receipt_no', o.voucher_no,
                                                                    'reference', substring(o.note from '(?:^| · )Ref\. (.+)$'))
                                                 order by o.voucher_no)
                                from public.gym_expenses o where o.split_id = e.split_id and o.id <> e.id), '[]'::jsonb),
             'recorded_by', nullif(trim(rb.full_name), ''), 'paid_by', nullif(trim(pb.full_name), ''),
             'bank_account', case when e.credit_paid_method in ('bank', 'mbob') then b.account_name || ' · ' || b.account_number end)
             order by e.spent_on desc, e.created_at desc)
    from public.gym_expenses e
    join public.venues v on v.id = e.venue_id
    left join public.office_assets a on e.source in ('asset', 'maintenance') and a.id = e.source_id
    left join public.profiles rb on rb.id = e.created_by
    left join public.profiles pb on pb.id = e.credit_paid_by
    left join public.office_bank_accounts b on b.id = e.bank_account_id
    where e.method = 'credit'
      and e.venue_id = any (public.organisation_branches(gym_payables.venue_id))
      and public.has_venue_permission(e.venue_id, 'venue.income')), '[]'::jsonb);
end;
$$;

revoke execute on function public.gym_payables(uuid) from public, anon;
grant execute on function public.gym_payables(uuid) to authenticated;
