-- GST on membership fees, if the owner wants it (off until turned on in
-- Sales & counter -> GST -> GST settings, and only while GST is on).
--   * The fee has the GST in it: the member pays the price shown, and the GST is
--     its tax fraction, rate / (100 + rate). (GST Act of Bhutan 2020: prices may
--     not be quoted exclusive of GST; GST Rules 2026, rule 48: fitness training
--     is no exempt medical service.) Counter sales still add it on top.
--   * sales_settings.gst_memberships; sales_set_gst(..., memberships) (null keeps
--     it); sales_gst says it.
--   * payments.gst, gst_rate, gst_number: what a membership payment had in it
--     when it was taken, set by a trigger, so it is the same whether it was sold
--     at the desk, renewed or paid online. A change of setting touches only later
--     payments. A credit paid in parts shares its GST out among them. (A counter
--     sale's GST stays on public.sales.)
--   * sales_gst_lines, in place of sales_gst_receipts: the counter's receipts and
--     the membership ones behind the GST report. Membership fees are shown where
--     the caller may see the income. sales_gst_report counts both.
--   * gym_gst, office_journal and gym_payment_receipt (from 20270101000005 and
--     20261231000003) have it too. Safe to re-run.

alter table public.sales_settings add column if not exists gst_memberships boolean not null default false;
alter table public.payments add column if not exists gst int not null default 0;
alter table public.payments add column if not exists gst_rate int not null default 0;
alter table public.payments add column if not exists gst_number text;
alter table public.payments drop constraint if exists payments_gst_valid;
alter table public.payments add constraint payments_gst_valid check (
  gst between 0 and amount and gst_rate between 0 and 100
  and ((gst_rate = 0 and gst = 0 and gst_number is null) or (gst_rate > 0 and gst_number is not null)));

create or replace function public.payments_set_gst()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_whole public.payments;
  v_set public.sales_settings;
begin
  if tg_op = 'UPDATE' then
    -- Part of a credit was paid: that part took its share of the GST (below).
    if old.gst > 0 and new.amount < old.amount then
      new.gst := old.gst - round(old.gst::numeric * (old.amount - new.amount) / old.amount)::int;
    end if;
    return new;
  end if;
  new.gst := 0;
  new.gst_rate := 0;
  new.gst_number := null;
  if new.part_of is not null then
    select * into v_whole from public.payments p where p.id = new.part_of;
    if v_whole.gst_rate > 0 then
      new.gst := round(v_whole.gst::numeric * new.amount / v_whole.amount)::int;
      new.gst_rate := v_whole.gst_rate;
      new.gst_number := v_whole.gst_number;
    end if;
  elsif new.module_key = 'gym_membership' and new.amount > 0 then
    select s.* into v_set from public.sales_settings s join public.venues v on v.organisation_id = s.organisation_id where v.id = new.venue_id;
    if v_set.gst_registered and v_set.gst_memberships then
      new.gst := round(new.amount::numeric * v_set.gst_rate / (100 + v_set.gst_rate))::int;
      new.gst_rate := v_set.gst_rate;
      new.gst_number := v_set.gst_number;
    end if;
  end if;
  return new;
end;
$$;
revoke all on function public.payments_set_gst() from public, anon, authenticated;
drop trigger if exists payments_set_gst on public.payments;
create trigger payments_set_gst before insert or update of amount on public.payments
  for each row execute function public.payments_set_gst();

-- From 20261222000001, with whether membership fees have it too.
create or replace function public.sales_gst(venue_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_on boolean;
  v_number text;
  v_rate int;
  v_memberships boolean;
begin
  if not (public.has_venue_permission(sales_gst.venue_id, 'sales.counter')
          or public.has_venue_permission(sales_gst.venue_id, 'sales.manage')) then
    raise exception 'Your role here doesn''t include the sales counter.';
  end if;
  select s.gst_registered, s.gst_number, s.gst_rate, s.gst_memberships into v_on, v_number, v_rate, v_memberships
  from public.sales_settings s
  join public.venues v on v.organisation_id = s.organisation_id
  where v.id = sales_gst.venue_id;
  return jsonb_build_object(
    'registered', coalesce(v_on, false),
    'gst_number', v_number,
    'gst_rate', coalesce(v_rate, 5),
    'rate', case when coalesce(v_on, false) then v_rate else 0 end,
    'memberships', coalesce(v_memberships, false));
end;
$$;

drop function if exists public.sales_set_gst(uuid, boolean, text, int);
create or replace function public.sales_set_gst(venue_id uuid, registered boolean, gst_number text default null,
                                                gst_rate int default null, memberships boolean default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_org uuid;
  v_on boolean := coalesce(sales_set_gst.registered, false);
  v_number text := nullif(upper(regexp_replace(coalesce(sales_set_gst.gst_number, ''), '\s+', '', 'g')), '');
begin
  if not public.is_venue_owner(sales_set_gst.venue_id) then
    raise exception 'Only the owner says whether the organisation charges GST.';
  end if;
  select v.organisation_id into v_org from public.venues v where v.id = sales_set_gst.venue_id;
  if v_org is null then
    raise exception 'This branch isn''t there any more.';
  end if;
  if v_number is not null and v_number !~ '^[A-Z0-9][A-Z0-9/-]{3,19}$' then
    raise exception 'Enter the TPN as on your GST registration (4 to 20 letters and numbers).';
  end if;
  if v_on and v_number is null then
    raise exception 'Enter the organisation''s TPN: it goes on every tax invoice.';
  end if;
  if sales_set_gst.gst_rate is not null and sales_set_gst.gst_rate not between 1 and 30 then
    raise exception 'Enter the GST rate in whole percent, from 1 to 30.';
  end if;
  insert into public.sales_settings as s (organisation_id, gst_registered, gst_number, gst_rate, gst_memberships, updated_by)
  values (v_org, v_on, v_number, coalesce(sales_set_gst.gst_rate, 5), coalesce(sales_set_gst.memberships, false), (select auth.uid()))
  on conflict (organisation_id) do update
    set gst_registered = excluded.gst_registered, gst_number = excluded.gst_number,
        gst_rate = coalesce(sales_set_gst.gst_rate, s.gst_rate),
        gst_memberships = coalesce(sales_set_gst.memberships, s.gst_memberships), updated_by = excluded.updated_by;
end;
$$;

drop function if exists public.sales_gst_receipts(uuid, date, date);
-- What is behind the GST report, from day to day, at the branches of
-- [venue_id]'s organisation the caller manages sales at: counter sales (kind
-- 'sale', after their discount) and membership payments ('membership'; only
-- where the caller sees the income), each with what had GST on it and what had
-- none. Voided and refunded ones are listed, at 0.
create or replace function public.sales_gst_lines(venue_id uuid, from_on date, to_on date)
returns table (kind text, ref_id uuid, branch_id uuid, branch text, on_day date, sold_at timestamptz, receipt_no int, customer text, tpn text,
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
  if not public.has_venue_permission(sales_gst_lines.venue_id, 'sales.manage') then
    raise exception 'Your role here doesn''t include managing sales.';
  end if;
  if from_on is null or to_on is null or to_on < from_on then
    raise exception 'Choose the days to show.';
  end if;
  select v.organisation_id into v_org from public.venues v where v.id = sales_gst_lines.venue_id;
  return query
    with branches as (
      select v.id, v.name from public.venues v where v.organisation_id = v_org and public.has_venue_permission(v.id, 'sales.manage')
    ), found as (
      select s.*, b.name as place, s.status = 'voided' as is_void, (s.subtotal - s.discount)::bigint as net,
             case when s.gst_rate = 0 then 0
                  else (select coalesce(sum(l.line_total) filter (where not l.gst_exempt), 0) from public.sale_lines l where l.sale_id = s.id) end as with_gst
      from public.sales s join branches b on b.id = s.venue_id
      where s.created_at >= (sales_gst_lines.from_on::timestamp at time zone 'Asia/Thimphu')
        and s.created_at < ((sales_gst_lines.to_on + 1)::timestamp at time zone 'Asia/Thimphu')
    ), split as (
      -- The discount comes off both parts in proportion, as sales_gst_of has it.
      select f.*, round(f.with_gst::numeric * f.net / f.subtotal)::bigint as part from found f
    )
    select 'sale', x.id, x.venue_id, x.place, (x.created_at at time zone 'Asia/Thimphu')::date, x.created_at, x.receipt_no, x.customer_name, x.gst_number,
           x.gst_rate, case when x.is_void then 0 else x.part end, case when x.is_void then 0 else x.net - x.part end,
           case when x.is_void then 0 else x.gst end::bigint, x.is_void
    from split x
    union all
    -- A membership payment: its GST is in it. Each part of a split is a receipt.
    select 'membership', p.id, p.venue_id, b.name, (p.created_at at time zone 'Asia/Thimphu')::date, p.created_at, p.receipt_no,
           coalesce((select m.full_name from public.gym_subscriptions s join public.gym_members m on m.id = s.gym_member_id where s.id = p.reference_id), p.payer_name),
           null, p.gst_rate,
           case when p.status = 'completed' and p.gst_rate > 0 then p.amount - p.gst else 0 end::bigint,
           case when p.status = 'completed' and p.gst_rate = 0 then p.amount else 0 end::bigint,
           case when p.status = 'completed' then p.gst else 0 end::bigint, p.status <> 'completed'
    from public.payments p join branches b on b.id = p.venue_id
    where p.module_key = 'gym_membership' and p.status in ('completed', 'refunded') and p.amount > 0
      and public.has_venue_permission(b.id, 'venue.income')
      and p.created_at >= (sales_gst_lines.from_on::timestamp at time zone 'Asia/Thimphu')
      and p.created_at < ((sales_gst_lines.to_on + 1)::timestamp at time zone 'Asia/Thimphu')
    order by 6 desc, 2;
end;
$$;

-- From 20270101000005, with membership fees.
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
  select coalesce(jsonb_agg(to_jsonb(x) order by x.month, x.branch, x.kind desc, x.rate desc), '[]'::jsonb) into v_sales
  from (select date_trunc('month', r.on_day)::date as month, r.branch_id, r.branch, r.kind, r.rate, count(*)::int as count,
               sum(r.taxable)::bigint as taxable, sum(r.untaxed)::bigint as untaxed, sum(r.gst)::bigint as gst
        from public.sales_gst_lines(v_venue, v_from, v_to) r where not r.voided group by 1, 2, 3, 4, 5) x;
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
    -- Whether new membership fees have GST in them.
    'memberships', coalesce((select s.gst_registered and s.gst_memberships from public.sales_settings s where s.organisation_id = v_org), false),
    -- Membership fees are left out at the branches whose income the caller can't see.
    'fees_hidden', exists (select 1 from public.venues v where v.organisation_id = v_org and public.has_venue_permission(v.id, 'sales.manage')
                             and not public.has_venue_permission(v.id, 'venue.income')),
    'account', v_account);
end;
$$;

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
                select (p.created_at at time zone 'Asia/Thimphu')::date, p.gst, 0
                from public.payments p where p.venue_id = v_venue and p.status = 'completed' and p.gst > 0
                union all
                select g.on_day, 0, g.claim from public.gst_purchases g where g.venue_id = v_venue) y
          where y.on_day >= v_since group by 1) x), '[]'::jsonb);
end;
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

-- From 20261231000003, with the GST in it.
create or replace function public.gym_payment_receipt(payment_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_pay public.payments;
  v_other public.payments;
  v_sub public.gym_subscriptions;
  v_member public.gym_members;
  v_profile public.profiles;
  v_venue public.venues;
  v_me uuid := (select auth.uid());
begin
  select * into v_pay from public.payments p where p.id = gym_payment_receipt.payment_id;
  if not found then
    raise exception 'There''s no such payment.';
  end if;
  if v_pay.reference_id is not null then
    select * into v_sub from public.gym_subscriptions s where s.id = v_pay.reference_id;
  end if;
  -- The other part of a split package.
  if v_sub.id is not null then
    select * into v_other from public.payments p
    where p.reference_id = v_sub.id and p.module_key = 'gym_membership' and p.id <> v_pay.id
    order by p.created_at desc limit 1;
  end if;
  if v_sub.gym_member_id is not null then
    select * into v_member from public.gym_members g where g.id = v_sub.gym_member_id;
  end if;
  -- coalesce: a payment without an account (user_id null) is nobody's own.
  if not coalesce(public.has_permission_in_organisation(v_pay.venue_id, 'gym.members')
                  or public.has_permission_in_organisation(v_pay.venue_id, 'gym.payments')
                  or public.has_venue_permission(v_pay.venue_id, 'venue.income')
                  or v_pay.user_id = v_me
                  or exists (select 1 from public.people p where p.id = v_member.person_id and p.user_id = v_me),
                  false) then
    raise exception 'Only the gym''s staff and the member who paid can see this receipt.';
  end if;
  select * into v_venue from public.venues v where v.id = v_pay.venue_id;
  select * into v_profile from public.profiles pr where pr.id = coalesce(v_pay.user_id, v_sub.member_id);

  return jsonb_build_object(
    'payment_id', v_pay.id,
    'venue_id', v_pay.venue_id,
    'receipt_no', v_pay.receipt_no,
    'paid_at', v_pay.created_at,
    'amount', v_pay.amount,
    'gst', v_pay.gst,
    'gst_rate', v_pay.gst_rate,
    'gst_number', v_pay.gst_number,
    'method', v_pay.method,
    'reference', v_pay.reference,
    'status', v_pay.status,
    'gym_name', v_venue.name,
    'gym_phone', v_venue.phone,
    'gym_email', v_venue.email,
    'gym_address', concat_ws(', ', nullif(trim(v_venue.address), ''), nullif(trim(v_venue.town), ''), v_venue.dzongkhag),
    'member_name', coalesce(v_member.full_name, nullif(trim(v_profile.full_name), ''), v_pay.payer_name, 'Member'),
    'member_code', coalesce(v_member.code, v_profile.member_code),
    'member_phone', coalesce(v_member.phone, v_profile.phone),
    'plan_name', v_sub.plan_name,
    'start_date', v_sub.start_date,
    'end_date', v_sub.end_date,
    'received_by', (select nullif(trim(pr.full_name), '') from public.profiles pr where pr.id = v_pay.recorded_by),
    'list_price', case when v_sub.list_price > v_sub.price then v_sub.list_price end,
    'offer_name', v_sub.offer_name,
    'discount_reason', v_sub.discount_reason,
    'credit_paid_at', v_pay.credit_paid_at,
    'credit_paid_method', v_pay.credit_paid_method,
    'credit_paid_reference', v_pay.credit_paid_reference,
    'due_on', v_pay.due_on,
    'other_part', case when v_other.id is not null then jsonb_build_object(
      'receipt_no', v_other.receipt_no, 'amount', v_other.amount, 'method', v_other.method, 'reference', v_other.reference,
      'due_on', v_other.due_on, 'credit_paid_at', v_other.credit_paid_at) end,
    'other_parts', coalesce((select jsonb_agg(jsonb_build_object(
      'receipt_no', p.receipt_no, 'amount', p.amount, 'method', p.method, 'reference', p.reference,
      'due_on', p.due_on, 'credit_paid_at', p.credit_paid_at) order by p.receipt_no)
      from public.payments p
      where p.reference_id = v_sub.id and p.module_key = 'gym_membership' and p.id <> v_pay.id), '[]'::jsonb)
  );
end;
$$;

revoke all on function public.office_journal(uuid) from public, anon, authenticated;
revoke all on function public.sales_gst(uuid), public.sales_set_gst(uuid, boolean, text, int, boolean), public.sales_gst_lines(uuid, date, date),
  public.sales_gst_report(uuid, date, date), public.gym_gst(uuid, date), public.gym_payment_receipt(uuid) from public, anon;
grant execute on function public.sales_gst(uuid), public.sales_set_gst(uuid, boolean, text, int, boolean), public.sales_gst_lines(uuid, date, date),
  public.sales_gst_report(uuid, date, date), public.gym_gst(uuid, date), public.gym_payment_receipt(uuid) to authenticated;
