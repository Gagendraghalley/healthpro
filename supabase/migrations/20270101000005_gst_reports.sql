-- GST reports, and two things put right in the profit.
--   * gst_purchases: tax invoices from suppliers, for the GST on them that is
--     claimed back (input tax credit). Kept by whoever manages sales at the
--     branch: sales_save_gst_purchase, sales_delete_gst_purchase.
--   * sales_gst_report(venue_id, from_on, to_on): what a GST return needs for a
--     tax period, of the branches the caller manages sales at: sales with and
--     without GST by month, branch and rate; the purchases; and, for the owner
--     or whoever has the accounts, the organisation's GST to pay.
--     (GST Act of Bhutan 2020, section 44: output tax less input tax credits;
--     section 38: filed within 30 days of the period's end.)
--   * sales_gst_receipts(venue_id, from_on, to_on): the receipts behind it.
--   * gym_gst(venue_id, since): each month's GST, for Expenses & profit: what
--     was charged isn't the organisation's to keep.
--   * office_journal (from 20261231000012): an asset without a depreciation
--     rate that is sold is income (its money stayed in 1300 before); GST
--     claimed on purchases comes off GST to pay (account 5970).

create table if not exists public.gst_purchases (
  id           uuid primary key default gen_random_uuid(),
  venue_id     uuid not null references public.venues (id) on delete cascade,
  on_day       date not null,
  supplier     text not null check (char_length(supplier) between 2 and 100),
  supplier_tpn text not null check (supplier_tpn ~ '^[A-Z0-9][A-Z0-9/-]{3,19}$'),
  invoice_no   text not null check (char_length(invoice_no) between 1 and 60),
  amount       int not null check (amount between 1 and 100000000), -- before GST
  gst          int not null check (gst between 1 and 100000000),
  claim        int not null check (claim >= 0), -- what of it is claimed
  note         text check (char_length(note) <= 300),
  created_by   uuid constraint gst_purchases_created_by_fkey references public.profiles (id) on delete set null,
  created_at   timestamptz not null default now(),
  constraint gst_purchases_claim_most check (claim <= gst),
  constraint gst_purchases_gst_most check (gst <= amount)
);
create index if not exists gst_purchases_venue on public.gst_purchases (venue_id, on_day desc);
alter table public.gst_purchases enable row level security;
-- Read and written through the functions below only.
revoke all on public.gst_purchases from anon, authenticated;

create or replace function public.office_chart(org uuid)
returns table (code text, name text, kind text)
language sql
stable
security definer
set search_path = ''
as $$
  select x.code, x.name, x.kind from (values
    ('1000', 'Cash', 'asset'), ('1015', 'Bank transfers not in an account', 'asset'), ('1020', 'Paid in other ways', 'asset'),
    ('1030', 'Money moving between accounts', 'asset'), ('1100', 'Owed by customers', 'asset'), ('1200', 'Stock', 'asset'),
    ('1300', 'Refunds and asset sales to come in', 'asset'), ('1500', 'Equipment and assets', 'asset'),
    ('1590', 'Less: depreciation so far', 'asset'),
    ('2000', 'Owed to suppliers and others', 'liability'), ('2050', 'Goods received before their invoice (or on the way)', 'liability'),
    ('2100', 'GST to pay', 'liability'), ('2200', 'Withheld from pay, to pay over', 'liability'), ('2300', 'Loans', 'liability'),
    ('3000', 'Capital: what there was at the start', 'equity'), ('3100', 'Owner''s money in and out', 'equity'),
    ('3900', 'To be sorted', 'equity'),
    ('4000', 'Memberships', 'income'), ('4010', 'Counter sales', 'income'), ('4020', 'Other income', 'income'),
    ('5000', 'Cost of goods sold and used', 'expense'), ('5900', 'Depreciation', 'expense'), ('5960', 'Cash short or over', 'expense'),
    ('5970', 'GST claimed back on purchases', 'expense')
  ) x (code, name, kind)
  union all
  select '1010:' || a.id, a.account_name || ' · ' || right(a.account_number, 4), 'asset'
  from public.office_bank_accounts a where a.organisation_id = org
  union all
  select public.office_category_code(c), upper(left(public.gym_expense_label(c), 1)) || substr(public.gym_expense_label(c), 2), 'expense'
  from unnest(array['rent', 'salaries', 'equipment', 'maintenance', 'utilities', 'supplies', 'marketing', 'bank_charges', 'fees', 'other']) c;
$$;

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

-- A tax invoice from a supplier ([purchase_id] null: a new one): {on_day,
-- supplier, supplier_tpn, invoice_no, amount (before GST), gst, claim, note}.
-- The purchase itself is in Expenses or Purchases, its GST in its price.
create or replace function public.sales_save_gst_purchase(venue_id uuid, purchase_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_venue uuid := sales_save_gst_purchase.venue_id;
  v_id uuid := sales_save_gst_purchase.purchase_id;
  d jsonb := coalesce(sales_save_gst_purchase.details, '{}');
  v_org uuid;
  v_day date;
  v_supplier text := regexp_replace(trim(coalesce(d ->> 'supplier', '')), '\s+', ' ', 'g');
  v_tpn text := upper(regexp_replace(coalesce(d ->> 'supplier_tpn', ''), '\s+', '', 'g'));
  v_no text := trim(coalesce(d ->> 'invoice_no', ''));
  v_amount bigint;
  v_gst bigint;
  v_claim bigint;
begin
  if not public.has_venue_permission(v_venue, 'sales.manage') then
    raise exception 'Your role here doesn''t include managing sales.';
  end if;
  if v_id is not null and not exists (select 1 from public.gst_purchases g where g.id = v_id and g.venue_id = v_venue) then
    raise exception 'This tax invoice isn''t there any more.';
  end if;
  begin
    v_day := (d ->> 'on_day')::date;
    v_amount := (d ->> 'amount')::bigint;
    v_gst := (d ->> 'gst')::bigint;
    v_claim := coalesce((d ->> 'claim')::bigint, v_gst);
  exception when others then
    raise exception 'Check the day and the amounts: whole Ngultrum only.';
  end;
  if v_day is null or v_day > public.bhutan_today() or v_day < date '2026-01-01' then
    raise exception 'Choose the invoice''s day: from 1 January 2026, when GST began, to today.';
  end if;
  if char_length(v_supplier) not between 2 and 100 then
    raise exception 'Enter the supplier''s name.';
  end if;
  if v_tpn !~ '^[A-Z0-9][A-Z0-9/-]{3,19}$' then
    raise exception 'Enter the supplier''s TPN as on the tax invoice (4 to 20 letters and numbers).';
  end if;
  if char_length(v_no) not between 1 and 60 then
    raise exception 'Enter the tax invoice''s number.';
  end if;
  if v_amount is null or v_amount not between 1 and 100000000 then
    raise exception 'Enter the amount before GST.';
  end if;
  if v_gst is null or v_gst not between 1 and v_amount then
    raise exception 'Enter the GST on the invoice: more than 0, and less than the amount before it.';
  end if;
  if v_claim not between 0 and v_gst then
    raise exception 'You can''t claim more than the GST on the invoice.';
  end if;
  select v.organisation_id into v_org from public.venues v where v.id = v_venue;
  -- One at a time, so the same invoice isn't claimed twice at once.
  perform 1 from public.organisations o where o.id = v_org for update;
  if exists (select 1 from public.gst_purchases g join public.venues v on v.id = g.venue_id
             where v.organisation_id = v_org and g.supplier_tpn = v_tpn and lower(g.invoice_no) = lower(v_no) and g.id is distinct from v_id) then
    raise exception 'Invoice % from this supplier is already in the list. Its GST can be claimed once.', v_no;
  end if;
  if v_id is null then
    insert into public.gst_purchases (venue_id, on_day, supplier, supplier_tpn, invoice_no, amount, gst, claim, note, created_by)
    values (v_venue, v_day, v_supplier, v_tpn, v_no, v_amount, v_gst, v_claim, nullif(left(trim(d ->> 'note'), 300), ''), (select auth.uid()))
    returning id into v_id;
  else
    update public.gst_purchases g
       set on_day = v_day, supplier = v_supplier, supplier_tpn = v_tpn, invoice_no = v_no, amount = v_amount, gst = v_gst, claim = v_claim,
           note = nullif(left(trim(d ->> 'note'), 300), '')
     where g.id = v_id;
  end if;
  return v_id;
end;
$$;

create or replace function public.sales_delete_gst_purchase(purchase_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_venue uuid;
begin
  select g.venue_id into v_venue from public.gst_purchases g where g.id = sales_delete_gst_purchase.purchase_id;
  if v_venue is null or not public.has_venue_permission(v_venue, 'sales.manage') then
    raise exception 'This tax invoice isn''t there any more.';
  end if;
  delete from public.gst_purchases g where g.id = sales_delete_gst_purchase.purchase_id;
end;
$$;

-- The receipts from day to day at the branches of [venue_id]'s organisation
-- the caller manages sales at: what of each (after its discount) had GST on it
-- and what had none. Voided ones are listed, at 0.
create or replace function public.sales_gst_receipts(venue_id uuid, from_on date, to_on date)
returns table (sale_id uuid, branch_id uuid, branch text, on_day date, sold_at timestamptz, receipt_no int, customer text, tpn text,
               rate int, taxable bigint, untaxed bigint, gst bigint, voided boolean)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_org uuid;
begin
  if not public.has_venue_permission(sales_gst_receipts.venue_id, 'sales.manage') then
    raise exception 'Your role here doesn''t include managing sales.';
  end if;
  if from_on is null or to_on is null or to_on < from_on then
    raise exception 'Choose the days to show.';
  end if;
  select v.organisation_id into v_org from public.venues v where v.id = sales_gst_receipts.venue_id;
  return query
    with branches as (
      select v.id, v.name from public.venues v where v.organisation_id = v_org and public.has_venue_permission(v.id, 'sales.manage')
    ), found as (
      select s.*, b.name as place, s.status = 'voided' as is_void, (s.subtotal - s.discount)::bigint as net,
             case when s.gst_rate = 0 then 0
                  else (select coalesce(sum(l.line_total) filter (where not l.gst_exempt), 0) from public.sale_lines l where l.sale_id = s.id) end as with_gst
      from public.sales s join branches b on b.id = s.venue_id
      where s.created_at >= (sales_gst_receipts.from_on::timestamp at time zone 'Asia/Thimphu')
        and s.created_at < ((sales_gst_receipts.to_on + 1)::timestamp at time zone 'Asia/Thimphu')
    ), split as (
      -- The discount comes off both parts in proportion, as sales_gst_of has it.
      select f.*, round(f.with_gst::numeric * f.net / f.subtotal)::bigint as part from found f
    )
    select x.id, x.venue_id, x.place, (x.created_at at time zone 'Asia/Thimphu')::date, x.created_at, x.receipt_no, x.customer_name, x.gst_number,
           x.gst_rate, case when x.is_void then 0 else x.part end, case when x.is_void then 0 else x.net - x.part end,
           case when x.is_void then 0 else x.gst end::bigint, x.is_void
    from split x order by x.created_at desc, x.id;
end;
$$;

create or replace function public.sales_gst_report(venue_id uuid, from_on date, to_on date)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_venue uuid := sales_gst_report.venue_id;
  v_from date := sales_gst_report.from_on;
  v_to date := sales_gst_report.to_on;
  v_org uuid;
  v_sales jsonb;
  v_account jsonb;
begin
  -- Checks the right and the days too.
  select coalesce(jsonb_agg(to_jsonb(x) order by x.month, x.branch, x.rate desc), '[]'::jsonb) into v_sales
  from (select date_trunc('month', r.on_day)::date as month, r.branch_id, r.branch, r.rate, count(*)::int as count,
               sum(r.taxable)::bigint as taxable, sum(r.untaxed)::bigint as untaxed, sum(r.gst)::bigint as gst
        from public.sales_gst_receipts(v_venue, v_from, v_to) r where not r.voided group by 1, 2, 3, 4) x;
  select v.organisation_id into v_org from public.venues v where v.id = v_venue;
  if public.has_permission_in_organisation(v_venue, 'office.accounts') then
    with j as materialized (
      select x.*, case when x.credit = '2100' then x.amount else -x.amount end as change
      from public.office_journal(v_org) x where '2100' in (x.debit, x.credit) and x.on_day <= v_to
    )
    select jsonb_build_object(
      'opening', coalesce(sum(j.change) filter (where j.on_day < v_from), 0),
      'charged', coalesce(sum(j.change) filter (where j.on_day >= v_from and j.source = 'gst'), 0),
      'claimed', -coalesce(sum(j.change) filter (where j.on_day >= v_from and j.source = 'gst_claim'), 0),
      'paid', -coalesce(sum(j.change) filter (where j.on_day >= v_from and j.source not in ('gst', 'gst_claim')), 0),
      'closing', coalesce(sum(j.change), 0),
      'lines', coalesce((select jsonb_agg(jsonb_build_object('on_day', l.on_day, 'details', l.details, 'source', l.source, 'paid', -l.change) order by l.on_day desc, l.at desc)
                         from j l where l.on_day >= v_from and l.source not in ('gst', 'gst_claim')), '[]'::jsonb))
    into v_account from j;
  end if;
  return jsonb_build_object(
    'tpn', (select s.gst_number from public.sales_settings s where s.organisation_id = v_org),
    'registered', coalesce((select s.gst_registered from public.sales_settings s where s.organisation_id = v_org), false),
    'organisation', (select o.name from public.organisations o where o.id = v_org),
    'branches', (select count(*) from public.venues v where v.organisation_id = v_org and public.has_venue_permission(v.id, 'sales.manage')),
    'all_branches', (select count(*) from public.venues v where v.organisation_id = v_org),
    'sales', v_sales,
    'purchases', coalesce((
      select jsonb_agg(jsonb_build_object('id', g.id, 'branch_id', g.venue_id, 'branch', v.name, 'on_day', g.on_day, 'supplier', g.supplier,
                                          'supplier_tpn', g.supplier_tpn, 'invoice_no', g.invoice_no, 'amount', g.amount, 'gst', g.gst,
                                          'claim', g.claim, 'note', g.note) order by g.on_day desc, g.created_at desc)
      from public.gst_purchases g join public.venues v on v.id = g.venue_id
      where v.organisation_id = v_org and g.on_day between v_from and v_to and public.has_venue_permission(v.id, 'sales.manage')), '[]'::jsonb),
    -- Memberships and the rest: Health Pro puts no GST on them, so they are said apart.
    'other_income', (
      select coalesce(sum(p.amount), 0) from public.payments p join public.venues v on v.id = p.venue_id
      where v.organisation_id = v_org and p.status = 'completed' and p.module_key <> 'sales_counter'
        and (p.created_at at time zone 'Asia/Thimphu')::date between v_from and v_to
        and public.has_venue_permission(v.id, 'sales.manage') and public.has_venue_permission(v.id, 'venue.income')),
    'account', v_account);
end;
$$;

-- The GST in a branch's counter sales each month from [since], and what was
-- claimed back on its purchases, for Expenses & profit.
create or replace function public.gym_gst(venue_id uuid, since date)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_venue uuid := gym_gst.venue_id;
  v_since date := date_trunc('month', gym_gst.since)::date;
begin
  if not public.has_venue_permission(v_venue, 'venue.income') then
    raise exception 'Your role here doesn''t include payments and income.';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('month', x.month, 'charged', x.charged, 'claimed', x.claimed) order by x.month)
    from (select date_trunc('month', y.on_day)::date as month, sum(y.charged)::bigint as charged, sum(y.claimed)::bigint as claimed
          from (select (s.created_at at time zone 'Asia/Thimphu')::date as on_day, s.gst as charged, 0 as claimed
                from public.sales s where s.venue_id = v_venue and s.status = 'completed' and s.gst > 0
                union all
                select g.on_day, 0, g.claim from public.gst_purchases g where g.venue_id = v_venue) y
          where y.on_day >= v_since group by 1) x), '[]'::jsonb);
end;
$$;

revoke all on function public.office_chart(uuid), public.office_journal(uuid) from public, anon, authenticated;
revoke all on function public.sales_save_gst_purchase(uuid, uuid, jsonb), public.sales_delete_gst_purchase(uuid),
  public.sales_gst_receipts(uuid, date, date), public.sales_gst_report(uuid, date, date), public.gym_gst(uuid, date) from public, anon;
grant execute on function public.sales_save_gst_purchase(uuid, uuid, jsonb), public.sales_delete_gst_purchase(uuid),
  public.sales_gst_receipts(uuid, date, date), public.sales_gst_report(uuid, date, date), public.gym_gst(uuid, date) to authenticated;
