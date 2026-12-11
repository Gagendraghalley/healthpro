-- Subscription income: every payment an organisation makes to Health Pro for
-- its plan (each month, 3 months, 6 months or year, or once), and how it is
-- split: 80% to Innovates (the company) and 20% to the developer.
-- Admin -> Subscription income: 'revenue.view' sees every payment and the
-- reports; 'revenue.record' records one, or voids a wrong one with a reason.
-- So both sides can trust the figures:
--   * the split is worked out here when a payment is recorded and kept on it,
--     with its percent, so a later change never moves money already shared;
--   * nothing is changed or deleted, by the app or by hand: a wrong payment is
--     voided (who, when, why) and stays in the list, no longer counted;
--   * payments are numbered 1, 2, 3... (HP-0001) without gaps, so a missing
--     one would show;
--   * everyone with 'revenue.view' is told (bell and push) of each payment
--     recorded or voided; never the one who did it.
-- The app takes no money: the team records what came in by mBoB, bank
-- transfer or cash. Safe to re-run.

-- ---------------------------------------------------------------------
-- 1. The payments
-- ---------------------------------------------------------------------

create table if not exists public.subscription_payments (
  id                uuid primary key default gen_random_uuid(),
  -- 1, 2, 3... in the order they were recorded, without gaps.
  receipt_no        int not null unique check (receipt_no > 0),
  -- Who paid; its name as it was, should the organisation go.
  organisation_id   uuid constraint subscription_payments_organisation_id_fkey
                    references public.organisations (id) on delete set null,
  organisation_name text not null check (char_length(organisation_name) between 1 and 100),
  -- The plan it paid for (Admin -> Organisation plans) and its name as it
  -- was; none for a deal of its own.
  plan_id           uuid constraint subscription_payments_plan_id_fkey
                    references public.organisation_plans (id) on delete set null,
  plan_name         text check (plan_name is null or char_length(plan_name) <= 40),
  billing_period    text not null check (billing_period in ('month', 'quarter', 'half_year', 'year', 'once')),
  -- What it pays for: from period_start to the same date 1, 3, 6 or 12
  -- months later (period_end, the day it runs out); one time: no end.
  period_start      date not null,
  period_end        date,
  -- Ngultrum received.
  amount            numeric(12, 2) not null check (amount > 0 and amount <= 10000000),
  -- The split as it was when recorded: Innovates' percent and share; the
  -- developer has the rest.
  innovates_percent numeric(5, 2) not null check (innovates_percent between 0 and 100),
  innovates_share   numeric(12, 2) not null,
  developer_share   numeric(12, 2) not null,
  paid_on           date not null,
  method            text not null check (method in ('mbob', 'cash', 'bank', 'other')),
  -- The bank's or mBoB's transaction number, a cheque number...
  reference         text check (reference is null or char_length(reference) <= 60),
  note              text check (note is null or char_length(note) <= 300),
  -- Who recorded it; their name as it was, should their account go.
  recorded_by       uuid constraint subscription_payments_recorded_by_fkey
                    references public.profiles (id) on delete set null,
  recorded_by_name  text,
  recorded_at       timestamptz not null default now(),
  -- A wrong payment, voided: when, by whom and why. It stays, not counted.
  voided_at         timestamptz,
  voided_by         uuid constraint subscription_payments_voided_by_fkey
                    references public.profiles (id) on delete set null,
  voided_by_name    text,
  void_reason       text check (void_reason is null or char_length(void_reason) between 3 and 200),
  constraint subscription_payments_split check (
    innovates_share = round(amount * innovates_percent / 100, 2) and developer_share = amount - innovates_share),
  constraint subscription_payments_period check (
    (billing_period = 'once') = (period_end is null) and (period_end is null or period_end > period_start)),
  constraint subscription_payments_voided check ((voided_at is null) = (void_reason is null))
);
create index if not exists subscription_payments_organisation_idx on public.subscription_payments (organisation_id);
create index if not exists subscription_payments_paid_on_idx on public.subscription_payments (paid_on desc, receipt_no desc);

-- Never changed, never deleted. Voiding once is the only change; an
-- organisation, plan or account going away may only clear its link.
create or replace function public.subscription_payments_kept()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_links constant text[] := array['organisation_id', 'plan_id', 'recorded_by', 'voided_by'];
  v_void constant text[] := array['voided_at', 'voided_by_name', 'void_reason'];
begin
  if tg_op = 'DELETE' then
    raise exception 'A subscription payment is never deleted: void it instead' using errcode = '42501';
  end if;
  if (to_jsonb(new) - v_links - v_void) is distinct from (to_jsonb(old) - v_links - v_void)
     or (new.organisation_id is distinct from old.organisation_id and new.organisation_id is not null)
     or (new.plan_id is distinct from old.plan_id and new.plan_id is not null)
     or (new.recorded_by is distinct from old.recorded_by and new.recorded_by is not null)
     or (old.voided_at is not null and new.voided_by is distinct from old.voided_by and new.voided_by is not null)
     or (old.voided_at is not null
         and (new.voided_at, new.voided_by_name, new.void_reason) is distinct from (old.voided_at, old.voided_by_name, old.void_reason))
  then
    raise exception 'A subscription payment is never changed: void it and record it again' using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists subscription_payments_kept on public.subscription_payments;
create trigger subscription_payments_kept before update or delete on public.subscription_payments
  for each row execute function public.subscription_payments_kept();

-- Those who see the income read every payment, voided ones too. Only the
-- functions below write.
alter table public.subscription_payments enable row level security;
revoke all on public.subscription_payments from anon, authenticated;
grant select on public.subscription_payments to authenticated;
drop policy if exists "subscription_payments: those who see the income" on public.subscription_payments;
create policy "subscription_payments: those who see the income" on public.subscription_payments for select to authenticated
  using ((select public.has_permission('revenue.view')));

-- ---------------------------------------------------------------------
-- 2. The permissions
-- ---------------------------------------------------------------------

-- As in 20261118000002: seen for the first time, the platform_admin role
-- gets them; after that, admins choose.
do $$
declare
  v_new_permissions text[];
begin
  with saved as (
    insert into public.permissions (key, scope, name, description, sort_order) values
      ('revenue.view', 'platform', 'Subscription income',
       'See every subscription payment organisations made to Health Pro, and its split: 80% Innovates, 20% the developer', 95),
      ('revenue.record', 'platform', 'Record subscription payments',
       'Record a payment an organisation made for its plan, or void a wrong one (with a reason)', 96)
    on conflict (key) do update
      set scope = excluded.scope, name = excluded.name, description = excluded.description,
          sort_order = excluded.sort_order
    returning key, (xmax = 0) as inserted
  )
  select coalesce(array_agg(key) filter (where inserted), '{}') into v_new_permissions from saved;

  insert into public.role_permissions (role_id, permission_key)
  select r.id, k
  from public.roles r, unnest(v_new_permissions) k
  where r.key = 'platform_admin'
  on conflict do nothing;
end;
$$;

-- ---------------------------------------------------------------------
-- 3. Recording and voiding
-- ---------------------------------------------------------------------

-- 'Nu. 1,500' or 'Nu. 1,200.80', as the app writes them.
create or replace function public.subscription_nu(amount numeric)
returns text
language sql
immutable
set search_path = ''
as $$
  select 'Nu. ' || case when amount = trunc(amount) then to_char(amount, 'FM999,999,999,990')
                        else to_char(amount, 'FM999,999,999,990.00') end
$$;

revoke all on function public.subscription_nu(numeric) from public;

-- The organisations a payment can be from, by name.
create or replace function public.subscription_organisations()
returns table (id uuid, name text, venue_type text)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not (public.has_permission('revenue.view') or public.has_permission('revenue.record')) then
    raise exception 'Only the Health Pro team can see subscription income' using errcode = '42501';
  end if;
  return query select o.id, o.name, o.venue_type from public.organisations o order by lower(o.name), o.id;
end;
$$;

revoke all on function public.subscription_organisations() from public;
grant execute on function public.subscription_organisations() to authenticated;

-- Records a payment. details: {organisation_id, plan_id (none for a deal of
-- its own), billing_period, amount, paid_on (today in Bhutan unless given),
-- period_start (the day it was paid unless given), method, reference, note}.
-- Splits it 80% Innovates, 20% the developer, numbers it, and tells everyone
-- who sees the income. Returns its id.
create or replace function public.record_subscription_payment(details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  d jsonb := coalesce(details, '{}'::jsonb);
  -- Innovates' percent; the developer has the rest (20).
  v_percent constant numeric := 80;
  v_today date := (now() at time zone 'Asia/Thimphu')::date;
  v_org uuid := nullif(d ->> 'organisation_id', '')::uuid;
  v_plan uuid := nullif(d ->> 'plan_id', '')::uuid;
  v_period text := coalesce(nullif(d ->> 'billing_period', ''), 'month');
  v_amount numeric := round(nullif(d ->> 'amount', '')::numeric, 2);
  v_paid date := coalesce(nullif(d ->> 'paid_on', '')::date, v_today);
  v_start date := coalesce(nullif(d ->> 'period_start', '')::date, v_paid);
  v_method text := coalesce(nullif(d ->> 'method', ''), 'bank');
  v_reference text := nullif(btrim(coalesce(d ->> 'reference', '')), '');
  v_note text := nullif(btrim(coalesce(d ->> 'note', '')), '');
  v_org_name text;
  v_plan_name text;
  v_months int;
  v_share numeric;
  v_me text;
  v_no int;
  v_id uuid;
begin
  if not public.has_permission('revenue.record') then
    raise exception 'Only the Health Pro team can record subscription payments' using errcode = '42501';
  end if;
  select o.name into v_org_name from public.organisations o where o.id = v_org;
  if v_org_name is null then
    raise exception 'Choose the organisation that paid' using errcode = '22023';
  end if;
  if v_plan is not null then
    select p.name into v_plan_name from public.organisation_plans p where p.id = v_plan;
    if v_plan_name is null then
      raise exception 'That plan is gone' using errcode = 'P0002';
    end if;
  end if;
  if v_period not in ('month', 'quarter', 'half_year', 'year', 'once') then
    raise exception 'A subscription is paid each month, 3 months, 6 months or year, or once' using errcode = '22023';
  end if;
  if v_amount is null or v_amount <= 0 or v_amount > 10000000 then
    raise exception 'Enter the amount paid (up to Nu. 10,000,000)' using errcode = '22023';
  end if;
  if v_paid > v_today then
    raise exception 'The day it was paid can''t be after today' using errcode = '22023';
  end if;
  if v_start not between v_paid - 366 and v_paid + 366 then
    raise exception 'What it pays for starts within a year of the day it was paid' using errcode = '22023';
  end if;
  if v_method not in ('mbob', 'cash', 'bank', 'other') then
    raise exception 'Choose how it was paid' using errcode = '22023';
  end if;
  if char_length(v_reference) > 60 then
    raise exception 'Keep the reference to 60 letters' using errcode = '22023';
  end if;
  if char_length(v_note) > 300 then
    raise exception 'Keep the note to 300 letters' using errcode = '22023';
  end if;

  v_months := case v_period when 'month' then 1 when 'quarter' then 3 when 'half_year' then 6 when 'year' then 12 end;
  v_share := round(v_amount * v_percent / 100, 2);
  select nullif(btrim(p.full_name), '') into v_me from public.profiles p where p.id = (select auth.uid());

  -- One at a time, so the numbers run on without a gap.
  perform pg_advisory_xact_lock(hashtext('public.subscription_payments'));
  select coalesce(max(s.receipt_no), 0) + 1 into v_no from public.subscription_payments s;

  insert into public.subscription_payments (receipt_no, organisation_id, organisation_name, plan_id, plan_name, billing_period,
                                            period_start, period_end, amount, innovates_percent, innovates_share,
                                            developer_share, paid_on, method, reference, note, recorded_by, recorded_by_name)
  values (v_no, v_org, v_org_name, v_plan, v_plan_name, v_period,
          v_start, case when v_months is null then null else (v_start + make_interval(months => v_months))::date end,
          v_amount, v_percent, v_share, v_amount - v_share, v_paid, v_method, v_reference, v_note,
          (select auth.uid()), v_me)
  returning id into v_id;

  perform public.notify_platform_permission('revenue.view',
    'Subscription payment recorded',
    format('HP-%s: %s paid %s. Innovates %s, developer %s. Recorded by %s.', lpad(v_no::text, 4, '0'), v_org_name,
           public.subscription_nu(v_amount), public.subscription_nu(v_share), public.subscription_nu(v_amount - v_share),
           coalesce(v_me, 'the team')),
    '/admin/income');
  return v_id;
end;
$$;

revoke all on function public.record_subscription_payment(jsonb) from public;
grant execute on function public.record_subscription_payment(jsonb) to authenticated;

-- Voids a wrong payment, saying why: it stays in the list, no longer counted,
-- and everyone who sees the income is told. Once voided, always voided.
create or replace function public.void_subscription_payment(payment_id uuid, reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_reason text := regexp_replace(btrim(coalesce(reason, '')), '\s+', ' ', 'g');
  v_me text;
  v_no int;
  v_org text;
  v_amount numeric;
begin
  if not public.has_permission('revenue.record') then
    raise exception 'Only the Health Pro team can void subscription payments' using errcode = '42501';
  end if;
  if char_length(v_reason) not between 3 and 200 then
    raise exception 'Say why it is voided (3 to 200 letters)' using errcode = '22023';
  end if;
  select nullif(btrim(p.full_name), '') into v_me from public.profiles p where p.id = (select auth.uid());

  update public.subscription_payments s
    set voided_at = now(), voided_by = (select auth.uid()), voided_by_name = v_me, void_reason = v_reason
    where s.id = payment_id and s.voided_at is null
    returning s.receipt_no, s.organisation_name, s.amount into v_no, v_org, v_amount;
  if v_no is null then
    if exists (select 1 from public.subscription_payments s where s.id = payment_id) then
      raise exception 'That payment is already voided' using errcode = '22023';
    end if;
    raise exception 'That payment is gone' using errcode = 'P0002';
  end if;

  perform public.notify_platform_permission('revenue.view',
    'Subscription payment voided',
    format('HP-%s: %s, %s, voided by %s: %s', lpad(v_no::text, 4, '0'), v_org, public.subscription_nu(v_amount),
           coalesce(v_me, 'the team'), v_reason),
    '/admin/income');
end;
$$;

revoke all on function public.void_subscription_payment(uuid, text) from public;
grant execute on function public.void_subscription_payment(uuid, text) to authenticated;
