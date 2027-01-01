-- An asset sent back to its supplier (office_return_purchase writes it off at
-- its price, without a rate) was counted in the accounts as sold: Other income,
-- and money to come in that never would. office_journal is as in
-- 20270101000006, but leaves those out. The accounts are worked out when read,
-- so past returns are put right too. Safe to re-run.
create or replace function public.office_journal(org uuid)
returns table (source text, source_id uuid, venue_id uuid, on_day date, at timestamptz, details text, debit text, credit text, amount bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with branches as (
    select v.id, c.opening_on as cash_from, c.opening_cash
    from public.venues v left join public.office_cash_settings c on c.venue_id = v.id where v.organisation_id = org
  ), main as (
    select public.organisation_main_branch(org) as id
  ), paid as (
    select p.*, b.cash_from, a.opening_on as bank_from,
           (p.created_at at time zone 'Asia/Thimphu')::date as made_on, (p.credit_paid_at at time zone 'Asia/Thimphu')::date as settled_on,
           case p.module_key when 'gym_membership' then '4000' when 'sales_counter' then '4010' else '4020' end as income,
           concat_ws(' · ', case p.module_key when 'gym_membership' then 'Membership payment' when 'sales_counter' then 'Counter sale' else 'Payment' end,
                     coalesce(nullif(trim(p.payer_name), ''),
                              (select g.full_name from public.gym_subscriptions s join public.gym_members g on g.id = s.gym_member_id
                               where p.module_key = 'gym_membership' and s.id = p.reference_id)), 'receipt ' || p.receipt_no) as words
    from public.payments p join branches b on b.id = p.venue_id left join public.office_bank_accounts a on a.id = p.bank_account_id
    where p.status = 'completed'
  ), spent as (
    select e.*, b.cash_from, a.opening_on as bank_from, (e.credit_paid_at at time zone 'Asia/Thimphu')::date as settled_on,
           concat_ws(' · ', upper(left(public.gym_expense_label(e.category), 1)) || substr(public.gym_expense_label(e.category), 2),
                     nullif(trim(e.paid_to), ''), nullif(trim(e.note), '')) as words,
           case when e.source = 'stock' then '1200'
                when e.source = 'purchase' then '2050'
                when e.source = 'asset' and exists (select 1 from public.office_assets x where x.id = e.source_id and x.depreciation_rate is not null
                                                      and x.bought_on is not null) then '1500'
                else public.office_category_code(e.category) end as spent_as,
           (e.source = 'payroll' and exists (select 1 from public.office_payslips s
                                             where s.id = e.source_id and s.expense_id is distinct from e.id)) as withheld
    from public.gym_expenses e join branches b on b.id = e.venue_id left join public.office_bank_accounts a on a.id = e.bank_account_id
  ), assets as (
    select x.*, x.unit_cost::bigint * x.quantity as cost from public.office_assets x
    where x.organisation_id = org and x.depreciation_rate is not null and x.bought_on is not null and x.unit_cost > 0
  ), wear as (
    select w.*, b.id as venue_id, least((w.month + interval '1 month')::date - 1, public.bhutan_today()) as on_day
    from branches b cross join lateral public.office_wear(b.id, '1900-01-01') w
  ), entries as (
    select x.*, coalesce(x.cash_venue_id, m.id) as cash_branch, a.opening_on as bank_from,
           public.office_money_code('bank', x.account_id, a.opening_on, x.entry_on) as bank,
           coalesce(nullif(trim(x.description), ''), public.office_entry_label(x.kind)) as words,
           case x.against when 'owner' then '3100' when 'loan' then '2300' when 'withheld' then '2200' when 'gst' then '2100'
                          when 'asset_sale' then '1300' when 'purchase_refund' then '1300' when 'other_income' then '4020' else '3900' end as sorted
    from public.office_bank_entries x join public.office_bank_accounts a on a.id = x.account_id cross join main m
    where x.organisation_id = org
  ), posted (source, source_id, venue_id, on_day, at, details, debit, credit, amount) as (
    -- What there was at the start.
    select 'opening', a.id, m.id, a.opening_on, a.created_at, 'Opening balance', '1010:' || a.id, '3000', a.opening_balance
    from public.office_bank_accounts a cross join main m where a.organisation_id = org
    union all
    select 'opening', b.id, b.id, b.cash_from, '-infinity', 'Cash at the start', '1000', '3000', b.opening_cash from branches b where b.cash_from is not null
    -- Money in: income the day it was sold; on credit, owed until paid.
    union all
    select 'payment', p.id, p.venue_id, p.made_on, p.created_at, p.words,
           case when p.method = 'credit' then '1100'
                else public.office_money_code(p.method, p.bank_account_id, case when p.method = 'cash' then p.cash_from else p.bank_from end, p.made_on) end,
           p.income, p.amount::bigint
    from paid p
    union all
    select 'payment', p.id, p.venue_id, p.settled_on, p.credit_paid_at, p.words || ' · credit paid',
           public.office_money_code(p.credit_paid_method, p.bank_account_id,
                                    case when p.credit_paid_method = 'cash' then p.cash_from else p.bank_from end, p.settled_on), '1100', p.amount
    from paid p where p.method = 'credit' and p.settled_on is not null
    union all
    select 'gst', x.id, x.venue_id, (x.created_at at time zone 'Asia/Thimphu')::date, x.created_at, 'GST on receipt ' || x.receipt_no, '4010', '2100', x.gst
    from public.sales x join branches b on b.id = x.venue_id where x.status = 'completed'
    union all
    select 'gst', p.id, p.venue_id, p.made_on, p.created_at, 'GST on receipt ' || p.receipt_no, p.income, '2100', p.gst::bigint from paid p where p.gst > 0
    -- GST paid on purchases and claimed back: less to pay over, and less spent
    -- (the purchases are in the expenses with their GST).
    union all
    select 'gst_claim', g.id, g.venue_id, g.on_day, g.created_at, 'GST claimed · ' || g.supplier || ' · invoice ' || g.invoice_no, '2100', '5970', g.claim::bigint
    from public.gst_purchases g join branches b on b.id = g.venue_id
    -- Money out, the same way.
    union all
    select 'expense', e.id, e.venue_id, e.spent_on, e.created_at, e.words, e.spent_as,
           case when e.method = 'credit' then '2000' when e.withheld then '2200'
                else public.office_money_code(e.method, e.bank_account_id, case when e.method = 'cash' then e.cash_from else e.bank_from end, e.spent_on) end,
           e.amount
    from spent e
    union all
    select 'expense', e.id, e.venue_id, e.settled_on, e.credit_paid_at, e.words || ' · credit paid', '2000',
           public.office_money_code(e.credit_paid_method, e.bank_account_id,
                                    case when e.credit_paid_method = 'cash' then e.cash_from else e.bank_from end, e.settled_on), e.amount
    from spent e where e.method = 'credit' and e.settled_on is not null
    -- A purchase: what of its invoice is no stock and no asset with a rate; a
    -- discount bigger than that comes off the cost of goods.
    union all
    select 'purchase', o.id, o.venue_id, o.invoiced_on, o.created_at, 'PO-' || lpad(o.order_no::text, 4, '0') || ', invoice ' || o.invoice_no,
           case when n.rest >= 0 then public.office_category_code(o.category) else '5000' end, '2050', n.rest
    from public.office_purchase_orders o
    cross join lateral (select coalesce((select sum(e.amount - e.returned) from public.gym_expenses e where e.source = 'purchase' and e.source_id = o.id), 0)::bigint
                               - public.office_purchase_spread(o.id) as rest) n
    where o.organisation_id = org and o.invoiced_on is not null
    union all
    select 'purchase', o.id, o.venue_id, r.credited_on, r.created_at, 'Refund from the supplier · PO-' || lpad(o.order_no::text, 4, '0'),
           case when r.refund_method = 'bank' then '1300'
                else public.office_money_code(r.refund_method, null, case when r.refund_method = 'cash' then b.cash_from end, r.credited_on) end,
           '2050', r.refunded
    from public.office_purchase_vouchers r join public.office_purchase_orders o on o.id = r.order_id join branches b on b.id = o.venue_id
    where r.credited_on is not null and r.refunded > 0
    -- Stock. (Bought without an order: its expense.)
    union all
    select 'stock', m.id, m.venue_id, m.on_day, m.created_at, i.name || coalesce(' · ' || m.note, ''), '1200',
           case when m.kind = 'opening' then '3000' when m.kind in ('purchase', 'returned') then '2050' else '5000' end, m.value
    from public.office_stock_moves m join public.office_stock_items i on i.id = m.item_id
    where i.organisation_id = org and m.kind not in ('bought', 'bought_undone')
    -- Assets with a rate: from a purchase, or what one cost less its expense.
    union all
    select 'asset', x.id, x.venue_id, x.bought_on, x.created_at, x.name, '1500', case when x.purchase_line_id is null then '3000' else '2050' end,
           x.cost - case when x.purchase_line_id is null
                         then (select coalesce(sum(e.amount), 0) from public.gym_expenses e where e.source = 'asset' and e.source_id = x.id) else 0 end
    from assets x
    union all
    select 'depreciation', w.asset_id, w.venue_id, w.on_day, null, 'Depreciation · ' || w.name, '5900', '1590', w.amount from wear w
    -- One gone (lost, sold, written off) leaves with all it had lost.
    union all
    select 'asset', w.asset_id, w.venue_id, w.on_day, null, 'Gone · ' || w.name, '1590', '1500', w.cost from wear w where w.month = w.gone
    union all
    select 'asset', w.asset_id, w.venue_id, w.on_day, null, 'Got for ' || w.name, '1300', '1590', w.recovered from wear w where w.month = w.gone
    union all
    select 'asset', w.asset_id, w.venue_id, w.on_day, null, 'Got more than it was worth · ' || w.name, '1590', '4020',
           greatest(w.before + w.recovered - w.cost, 0) from wear w where w.month = w.gone
    -- One without a rate was an expense when it was bought: what it sells for is income.
    union all
    select 'asset', x.id, x.venue_id, e.happened_on, e.created_at, 'Sold · ' || x.name, '1300', '4020', e.amount::bigint
    from public.office_asset_events e join public.office_assets x on x.id = e.asset_id
    where x.organisation_id = org and e.kind = 'disposed' and e.amount > 0 and x.status in ('lost', 'disposed')
      and not exists (select 1 from assets r where r.id = x.id)
      -- One sent back to its supplier wasn't sold: the supplier's sales return says what comes back.
      and not exists (select 1 from public.office_purchase_lines l
                      join public.office_purchase_vouchers r on r.order_id = l.order_id and r.kind = 'returned'
                      where l.id = x.purchase_line_id
                        and starts_with(e.note, 'Returned to the supplier (PR-' || lpad(r.voucher_no::text, 4, '0') || '):'))
    -- The bank book's own entries (one with an expense is that expense).
    union all
    select 'bank', x.id, case when x.kind in ('deposit', 'withdrawal') then x.cash_branch else m.id end, x.entry_on, x.created_at, x.words, x.bank,
           case x.kind when 'interest' then '4020' when 'transfer_in' then '1030' when 'transfer_out' then '1030'
                       when 'deposit' then public.office_money_code('cash', null, b.cash_from, x.entry_on)
                       when 'withdrawal' then public.office_money_code('cash', null, b.cash_from, x.entry_on) else x.sorted end,
           case when x.kind in ('deposit', 'interest', 'transfer_in', 'money_in') then x.amount::bigint else -x.amount::bigint end
    from entries x cross join main m left join branches b on b.id = x.cash_branch
    where not exists (select 1 from public.gym_expenses e where e.source = 'bank' and e.source_id = x.id)
    -- The cash book's own entries.
    union all
    select 'cash', c.id, c.venue_id, c.on_day, c.created_at,
           concat_ws(' · ', public.office_cash_label(c.kind), (select v.name from public.venues v where v.id = c.to_venue_id), c.note),
           public.office_money_code('cash', null, b.cash_from, c.on_day),
           case c.kind when 'owner_in' then '3100' when 'owner_out' then '3100' when 'loan_in' then '2300' when 'loan_out' then '2300'
                       when 'withheld_out' then '2200' when 'gst_out' then '2100' when 'asset_sale_in' then '1300' when 'other_in' then '4020'
                       when 'branch_out' then '1030' else '5960' end,
           case when c.kind in ('owner_in', 'loan_in', 'asset_sale_in', 'other_in', 'over') then c.amount::bigint else -c.amount::bigint end
    from public.office_cash_entries c join branches b on b.id = c.venue_id
    union all
    select 'cash', c.id, c.to_venue_id, c.on_day, c.created_at,
           concat_ws(' · ', 'Cash from another branch', (select v.name from public.venues v where v.id = c.venue_id), c.note),
           public.office_money_code('cash', null, b.cash_from, c.on_day), '1030', c.amount
    from public.office_cash_entries c join branches b on b.id = c.to_venue_id
    -- A drawer that didn't hold what it should when it was closed.
    union all
    select 'drawer', s.id, s.venue_id, d.on_day, s.closed_at,
           concat_ws(' · ', case when s.counted_cash < s.expected_cash then 'Drawer short' else 'Drawer over' end,
                     (select nullif(trim(p.full_name), '') from public.profiles p where p.id = s.opened_by)),
           public.office_money_code('cash', null, b.cash_from, d.on_day), '5960', (s.counted_cash - s.expected_cash)::bigint
    from public.sales_shifts s join branches b on b.id = s.venue_id
    cross join lateral (select (s.closed_at at time zone 'Asia/Thimphu')::date as on_day) d
    where s.closed_at is not null
    -- The accountant's own.
    union all
    select 'journal', j.id, m.id, j.on_day, j.created_at, 'Entry ' || j.entry_no || ' · ' || j.note, j.debit, j.credit, j.amount
    from public.office_journal_entries j cross join main m where j.organisation_id = org
  )
  select p.source, p.source_id, p.venue_id, p.on_day, coalesce(p.at, p.on_day::timestamptz), p.details,
         case when p.amount > 0 then p.debit else p.credit end, case when p.amount > 0 then p.credit else p.debit end, abs(p.amount)
  from posted p where p.amount <> 0 and p.debit <> p.credit;
$$;

revoke all on function public.office_journal(uuid) from public, anon, authenticated;
