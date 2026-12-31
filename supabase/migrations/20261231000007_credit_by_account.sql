-- =====================================================================
-- Receivables and payables by bank account. An organisation can keep its
-- counter sales, its memberships and its expenses in different accounts.
--   * organisation_credit_settings: whether the two reports show every
--     account together (the default) or each on its own, and which account
--     counter sales, memberships and expenses use. Set in Admin ->
--     Organisations by the Health Pro team ('organisations.manage'), or by
--     whoever keeps the bank book ('office.bank').
--   * gym_expenses.credit_account_id: the account one payable is to be paid
--     from, when it isn't the expenses' one (credit_set_account).
--   * Money by bank transfer goes into the account of its business, so a
--     credit stays in its account once it is paid. Without one, into the
--     account that takes the transfers, as before. Money already in the
--     bank book stays where it is.
--   * gym_receivables, gym_payables: also account_id and account.
-- Safe to re-run.
-- =====================================================================

create table if not exists public.organisation_credit_settings (
  organisation_id       uuid primary key references public.organisations (id) on delete cascade,
  by_account            boolean not null default false,
  sales_account_id      uuid references public.office_bank_accounts (id) on delete set null,
  membership_account_id uuid references public.office_bank_accounts (id) on delete set null,
  expenses_account_id   uuid references public.office_bank_accounts (id) on delete set null,
  updated_by            uuid references public.profiles (id) on delete set null,
  updated_at            timestamptz not null default now()
);
alter table public.organisation_credit_settings enable row level security;
revoke all on public.organisation_credit_settings from anon, authenticated; -- only through the functions below

alter table public.gym_expenses add column if not exists credit_account_id uuid
  constraint gym_expenses_credit_account_id_fkey references public.office_bank_accounts (id) on delete set null;

-- 'BoB · Peak Fitness · 2333': an account in words, only the number's end.
create or replace function public.office_account_label(account uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select concat_ws(' · ', case a.bank when 'bob' then 'BoB' when 'bnb' then 'BNB' when 'tbank' then 'T Bank' when 'dpnb' then 'Druk PNB'
                                      when 'bdbl' then 'BDBL' when 'dkbank' then 'DK Bank' else coalesce(nullif(trim(a.bank_name), ''), 'Bank') end,
                   a.account_name, right(a.account_number, 4))
  from public.office_bank_accounts a where a.id = account;
$$;

-- The account set for [business] ('sales_counter', 'gym_membership' or
-- 'expense') of [org], while it is open; null when none is.
create or replace function public.office_business_account(org uuid, business text)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select a.id
  from public.organisation_credit_settings s
  join public.office_bank_accounts a on a.organisation_id = s.organisation_id and a.is_active
   and a.id = case business when 'sales_counter' then s.sales_account_id when 'gym_membership' then s.membership_account_id
                            when 'expense' then s.expenses_account_id end
  where s.organisation_id = org;
$$;

-- The account a credit of [business] belongs to: the one [chosen] for it,
-- else its business's, else the one that takes the transfers.
create or replace function public.credit_account(org uuid, business text, chosen uuid)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select a.id from public.office_bank_accounts a where a.id = chosen and a.organisation_id = org and a.is_active),
                  public.office_business_account(org, business), public.office_route_account(org, 'bank'));
$$;
revoke execute on function public.office_account_label(uuid), public.office_business_account(uuid, text),
  public.credit_account(uuid, text, uuid) from public, anon, authenticated;

create or replace function public.office_tag_bank_account()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_new jsonb := to_jsonb(new);
  v_how text := case when v_new ->> 'method' = 'credit' then v_new ->> 'credit_paid_method' else v_new ->> 'method' end;
  v_old jsonb;
  v_keep boolean := true;
  v_org uuid;
begin
  if v_how is null or v_how not in ('mbob', 'bank') then
    new.bank_account_id := null;
    return new;
  end if;
  select v.organisation_id into v_org from public.venues v where v.id = new.venue_id;
  if tg_op = 'UPDATE' then
    -- Paid another way now: routed afresh, unless an account was chosen with it.
    v_old := to_jsonb(old);
    v_keep := (case when v_old ->> 'method' = 'credit' then v_old ->> 'credit_paid_method' else v_old ->> 'method' end)
                is not distinct from v_how
              or (v_new ->> 'bank_account_id') is distinct from (v_old ->> 'bank_account_id');
  end if;
  if new.bank_account_id is not null and v_keep
     and exists (select 1 from public.office_bank_accounts a where a.id = new.bank_account_id and a.organisation_id = v_org) then
    return new;
  end if;
  new.bank_account_id := coalesce(
    (select a.id from public.office_bank_accounts a
     where a.id = (v_new ->> 'credit_account_id')::uuid and a.organisation_id = v_org and a.is_active and v_new ->> 'method' = 'credit'),
    public.office_business_account(v_org, case tg_table_name when 'gym_expenses' then 'expense' else v_new ->> 'module_key' end),
    public.office_route_account(v_org, v_how));
  return new;
end;
$$;
revoke execute on function public.office_tag_bank_account() from public, anon, authenticated;

create or replace function public.office_file_unfiled(org uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.payments p
     set bank_account_id = coalesce(public.office_business_account(org, p.module_key),
           public.office_route_account(org, case when p.method = 'credit' then p.credit_paid_method else p.method end))
   where p.bank_account_id is null
     and p.venue_id in (select v.id from public.venues v where v.organisation_id = org)
     and (case when p.method = 'credit' then p.credit_paid_method else p.method end) in ('mbob', 'bank')
     and coalesce(public.office_business_account(org, p.module_key),
           public.office_route_account(org, case when p.method = 'credit' then p.credit_paid_method else p.method end)) is not null;
  update public.gym_expenses e
     set bank_account_id = coalesce(public.office_business_account(org, 'expense'),
           public.office_route_account(org, case when e.method = 'credit' then e.credit_paid_method else e.method end))
   where e.bank_account_id is null
     and e.venue_id in (select v.id from public.venues v where v.organisation_id = org)
     and (case when e.method = 'credit' then e.credit_paid_method else e.method end) in ('mbob', 'bank')
     and coalesce(public.office_business_account(org, 'expense'),
           public.office_route_account(org, case when e.method = 'credit' then e.credit_paid_method else e.method end)) is not null;
end;
$$;
revoke execute on function public.office_file_unfiled(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- The setting
-- ---------------------------------------------------------------------

-- How [org_id]'s receivables and payables show, its open accounts, and
-- whether the caller may change it.
create or replace function public.credit_report_settings(org_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_edit boolean := public.has_permission('organisations.manage') or public.office_can(org_id, 'office.bank');
  v public.organisation_credit_settings;
begin
  if not v_edit and not public.office_can(org_id, 'venue.income') then
    raise exception 'Your role here doesn''t include payments and income.';
  end if;
  select * into v from public.organisation_credit_settings s where s.organisation_id = org_id;
  return jsonb_build_object(
    'by_account', coalesce(v.by_account, false), 'can_edit', v_edit,
    'sales_account_id', v.sales_account_id, 'membership_account_id', v.membership_account_id, 'expenses_account_id', v.expenses_account_id,
    'accounts', coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'label', public.office_account_label(a.id)) order by a.created_at)
                          from public.office_bank_accounts a where a.organisation_id = org_id and a.is_active), '[]'::jsonb));
end;
$$;

-- Saves it. [details]: by_account, sales_account_id, membership_account_id,
-- expenses_account_id (null: the account that takes the transfers).
create or replace function public.save_credit_report_settings(org_id uuid, details jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(save_credit_report_settings.details, '{}');
  v_id text;
begin
  if not public.has_permission('organisations.manage') and not public.office_can(org_id, 'office.bank') then
    raise exception 'Only Health Pro, the owner, or someone given the bank book, can change this.';
  end if;
  foreach v_id in array array[d ->> 'sales_account_id', d ->> 'membership_account_id', d ->> 'expenses_account_id'] loop
    if v_id is not null and not exists (select 1 from public.office_bank_accounts a
                                        where a.id::text = v_id and a.organisation_id = org_id and a.is_active) then
      raise exception 'Choose one of the organisation''s open bank accounts.';
    end if;
  end loop;
  insert into public.organisation_credit_settings as s (organisation_id, by_account, sales_account_id, membership_account_id,
                                                        expenses_account_id, updated_by)
  values (org_id, coalesce((d ->> 'by_account')::boolean, false), (d ->> 'sales_account_id')::uuid, (d ->> 'membership_account_id')::uuid,
          (d ->> 'expenses_account_id')::uuid, (select auth.uid()))
  on conflict (organisation_id) do update
    set by_account = excluded.by_account, sales_account_id = excluded.sales_account_id,
        membership_account_id = excluded.membership_account_id, expenses_account_id = excluded.expenses_account_id,
        updated_by = excluded.updated_by, updated_at = now();
  perform public.office_file_unfiled(org_id);
end;
$$;

-- The account one payable not paid yet is to be paid from; null for the
-- expenses' own.
create or replace function public.credit_set_account(expense_id uuid, account_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_old public.gym_expenses;
begin
  select * into v_old from public.gym_expenses e where e.id = credit_set_account.expense_id for update;
  if v_old.id is null or not public.has_venue_permission(v_old.venue_id, 'venue.income') then
    raise exception 'This expense isn''t there any more.';
  end if;
  if v_old.method <> 'credit' or v_old.credit_paid_at is not null then
    raise exception 'Only what is still to be paid can change its account.';
  end if;
  if credit_set_account.account_id is not null and not exists (
       select 1 from public.office_bank_accounts a join public.venues v on v.organisation_id = a.organisation_id
       where a.id = credit_set_account.account_id and v.id = v_old.venue_id and a.is_active) then
    raise exception 'Choose one of the organisation''s open bank accounts.';
  end if;
  update public.gym_expenses e set credit_account_id = credit_set_account.account_id, updated_by = (select auth.uid())
   where e.id = v_old.id;
end;
$$;
revoke execute on function public.credit_report_settings(uuid), public.save_credit_report_settings(uuid, jsonb),
  public.credit_set_account(uuid, uuid) from public, anon;
grant execute on function public.credit_report_settings(uuid), public.save_credit_report_settings(uuid, jsonb),
  public.credit_set_account(uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------
-- The reports, each credit with its account
-- ---------------------------------------------------------------------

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
             'bank_account', case when p.credit_paid_method in ('bank', 'mbob') then public.office_account_label(b.id) end,
             'account_id', g.id, 'account', public.office_account_label(g.id))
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
    cross join lateral (select coalesce(case when p.credit_paid_method in ('bank', 'mbob') then p.bank_account_id end,
                                        public.credit_account(v.organisation_id, p.module_key, null)) as id) g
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
             'bank_account', case when e.credit_paid_method in ('bank', 'mbob') then public.office_account_label(b.id) end,
             'account_id', g.id, 'account', public.office_account_label(g.id))
             order by e.spent_on desc, e.created_at desc)
    from public.gym_expenses e
    join public.venues v on v.id = e.venue_id
    left join public.office_assets a on e.source in ('asset', 'maintenance') and a.id = e.source_id
    left join public.profiles rb on rb.id = e.created_by
    left join public.profiles pb on pb.id = e.credit_paid_by
    left join public.office_bank_accounts b on b.id = e.bank_account_id
    cross join lateral (select coalesce(case when e.credit_paid_method in ('bank', 'mbob') then e.bank_account_id end,
                                        public.credit_account(v.organisation_id, 'expense', e.credit_account_id)) as id) g
    where e.method = 'credit'
      and e.venue_id = any (public.organisation_branches(gym_payables.venue_id))
      and public.has_venue_permission(e.venue_id, 'venue.income')), '[]'::jsonb);
end;
$$;

revoke execute on function public.gym_payables(uuid) from public, anon;
grant execute on function public.gym_payables(uuid) to authenticated;
