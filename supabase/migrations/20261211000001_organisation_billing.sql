-- Organisation billing: the plan each organisation is on, reminders before
-- it runs out, and the invoices the Health Pro team sends.
--   * An organisation chooses its plan when it registers its first place
--     (register_venue, details.plan_id: one of the plans shown), or later
--     from its Plan & billing page while it has none
--     (choose_organisation_plan). After that the team sets it (Admin -> Plans
--     & invoices, set_organisation_plan): a plan, or a deal of its own, its
--     price, when it started, and any free time at the start.
--   * Where it stands: paid until the latest end of what it paid for (voided
--     payments aside) or its free time; Paid up, Ends soon (14 days), Lapsed
--     (ran out on or before today), Not paid yet, Paid once, Free, No plan.
--   * Invoices (subscription_invoices): numbered INV-0001, 2, 3... without
--     gaps; made, sent (bell, push and email to the organisation's owners)
--     and voided by 'revenue.record'; paid when a payment is recorded
--     against one. Never changed or deleted: a wrong one is voided.
--   * Told (bell and push; owners by email too): the team ('revenue.view')
--     when an organisation chooses a plan, 14 days before a plan runs out,
--     the day it runs out and a week after, and when an invoice goes unpaid
--     past its day; the owners when their plan is set, when an invoice is
--     sent or cancelled, when a payment comes in, 14, 7, 3 and 1 days
--     before the plan runs out, the day it does, a week after, and when an
--     invoice goes unpaid past its day. Daily at 08:30 Bhutan time.
--   * Invoice details (billing_settings, one row): who Health Pro is on the
--     invoice, how to pay, a note, and how many days to pay.
-- The app takes no money. Safe to re-run.

-- ---------------------------------------------------------------------
-- 1. Each organisation's plan
-- ---------------------------------------------------------------------

alter table public.organisations
  -- The plan it is on (Admin -> Organisation plans); none for a deal of its own.
  add column if not exists plan_id uuid constraint organisations_plan_id_fkey
    references public.organisation_plans (id) on delete set null,
  -- The plan's name as it was, should the plan go.
  add column if not exists plan_name text check (plan_name is null or char_length(plan_name) <= 40),
  -- How often it pays; none: no plan yet.
  add column if not exists plan_period text
    check (plan_period is null or plan_period in ('month', 'quarter', 'half_year', 'year', 'once')),
  -- Ngultrum each period, as agreed: 0 free, none "to agree".
  add column if not exists plan_price numeric(12, 2) check (plan_price is null or plan_price between 0 and 10000000),
  add column if not exists plan_started_on date,
  -- Free until this day (a free first month...): paid until it at least.
  add column if not exists plan_free_until date;

-- ---------------------------------------------------------------------
-- 2. Invoice details: who Health Pro is on an invoice, and how to pay
-- ---------------------------------------------------------------------

create table if not exists public.billing_settings (
  id              boolean primary key default true check (id),
  issuer_name     text not null default 'Health Pro' check (char_length(issuer_name) between 2 and 100),
  issuer_address  text check (issuer_address is null or char_length(issuer_address) <= 300),
  issuer_email    text default 'healthprobhutan@gmail.com' check (issuer_email is null or char_length(issuer_email) <= 200),
  issuer_phone    text check (issuer_phone is null or char_length(issuer_phone) <= 30),
  -- Its taxpayer number (TPN), when it has one.
  tax_number      text check (tax_number is null or char_length(tax_number) <= 40),
  -- mBoB or bank account, who to pay...
  how_to_pay      text check (how_to_pay is null or char_length(how_to_pay) <= 500),
  -- At the foot of every invoice.
  invoice_note    text check (invoice_note is null or char_length(invoice_note) <= 500),
  -- An invoice is due this many days after it is made, unless given.
  days_to_pay     int not null default 7 check (days_to_pay between 0 and 90),
  updated_at      timestamptz not null default now()
);
insert into public.billing_settings (id) values (true) on conflict (id) do nothing;

drop trigger if exists billing_settings_updated_at on public.billing_settings;
create trigger billing_settings_updated_at before update on public.billing_settings
  for each row execute function public.set_updated_at();

alter table public.billing_settings enable row level security;
revoke all on public.billing_settings from anon, authenticated;
grant select on public.billing_settings to authenticated;
drop policy if exists "billing_settings: the team" on public.billing_settings;
create policy "billing_settings: the team" on public.billing_settings for select to authenticated
  using ((select public.has_permission('revenue.view')) or (select public.has_permission('revenue.record')));

-- ---------------------------------------------------------------------
-- 3. Invoices
-- ---------------------------------------------------------------------

create table if not exists public.subscription_invoices (
  id                uuid primary key default gen_random_uuid(),
  -- 1, 2, 3... in the order they were made, without gaps (INV-0001).
  invoice_no        int not null unique check (invoice_no > 0),
  organisation_id   uuid constraint subscription_invoices_organisation_id_fkey
                    references public.organisations (id) on delete set null,
  organisation_name text not null check (char_length(organisation_name) between 1 and 100),
  -- Who it is for, as it was: a name, an email and a phone.
  bill_to_name      text check (bill_to_name is null or char_length(bill_to_name) <= 100),
  bill_to_email     text check (bill_to_email is null or char_length(bill_to_email) <= 200),
  bill_to_phone     text check (bill_to_phone is null or char_length(bill_to_phone) <= 30),
  plan_id           uuid constraint subscription_invoices_plan_id_fkey
                    references public.organisation_plans (id) on delete set null,
  -- The plan's name as it was; none for a deal of its own.
  plan_name         text check (plan_name is null or char_length(plan_name) <= 40),
  billing_period    text not null check (billing_period in ('month', 'quarter', 'half_year', 'year', 'once')),
  -- What it is for: as a payment, from period_start to the same date 1, 3,
  -- 6 or 12 months later; one time: no end.
  period_start      date not null,
  period_end        date,
  amount            numeric(12, 2) not null check (amount > 0 and amount <= 10000000),
  issued_on         date not null,
  due_on            date not null,
  note              text check (note is null or char_length(note) <= 300),
  -- Paid: the payment recorded against it (record_subscription_payment).
  payment_id        uuid constraint subscription_invoices_payment_id_fkey
                    references public.subscription_payments (id) on delete set null,
  paid_at           timestamptz,
  -- Sent to the owners: the last time, and how many times.
  sent_at           timestamptz,
  sent_count        int not null default 0 check (sent_count >= 0),
  created_by        uuid constraint subscription_invoices_created_by_fkey
                    references public.profiles (id) on delete set null,
  created_by_name   text,
  created_at        timestamptz not null default now(),
  -- A wrong invoice, voided: when, by whom and why. It stays.
  voided_at         timestamptz,
  voided_by         uuid constraint subscription_invoices_voided_by_fkey
                    references public.profiles (id) on delete set null,
  voided_by_name    text,
  void_reason       text check (void_reason is null or char_length(void_reason) between 3 and 200),
  constraint subscription_invoices_period check (
    (billing_period = 'once') = (period_end is null) and (period_end is null or period_end > period_start)),
  constraint subscription_invoices_due check (due_on >= issued_on),
  constraint subscription_invoices_voided check ((voided_at is null) = (void_reason is null)),
  constraint subscription_invoices_paid check ((payment_id is null) = (paid_at is null) and (payment_id is null or voided_at is null))
);
create index if not exists subscription_invoices_organisation_idx on public.subscription_invoices (organisation_id);
create unique index if not exists subscription_invoices_one_payment on public.subscription_invoices (payment_id)
  where payment_id is not null;

-- Never deleted. Once made, only these change: paid (or open again when its
-- payment is voided), sent, voided once; an organisation, plan or account
-- going away may only clear its link.
create or replace function public.subscription_invoices_kept()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_links constant text[] := array['organisation_id', 'plan_id', 'created_by', 'voided_by'];
  v_free constant text[] := array['payment_id', 'paid_at', 'sent_at', 'sent_count', 'voided_at', 'voided_by_name', 'void_reason'];
begin
  if tg_op = 'DELETE' then
    raise exception 'An invoice is never deleted: void it instead' using errcode = '42501';
  end if;
  if (to_jsonb(new) - v_links - v_free) is distinct from (to_jsonb(old) - v_links - v_free)
     or (new.organisation_id is distinct from old.organisation_id and new.organisation_id is not null)
     or (new.plan_id is distinct from old.plan_id and new.plan_id is not null)
     or (new.created_by is distinct from old.created_by and new.created_by is not null)
     or (old.voided_at is not null and new.voided_by is distinct from old.voided_by and new.voided_by is not null)
     or (old.voided_at is not null
         and (new.voided_at, new.voided_by_name, new.void_reason) is distinct from (old.voided_at, old.voided_by_name, old.void_reason))
     or new.sent_count < old.sent_count
  then
    raise exception 'An invoice is never changed: void it and make another' using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists subscription_invoices_kept on public.subscription_invoices;
create trigger subscription_invoices_kept before update or delete on public.subscription_invoices
  for each row execute function public.subscription_invoices_kept();

-- The team reads every invoice; owners read their own through
-- organisation_plan_of_venue. Only the functions below write.
alter table public.subscription_invoices enable row level security;
revoke all on public.subscription_invoices from anon, authenticated;
grant select on public.subscription_invoices to authenticated;
drop policy if exists "subscription_invoices: the team" on public.subscription_invoices;
create policy "subscription_invoices: the team" on public.subscription_invoices for select to authenticated
  using ((select public.has_permission('revenue.view')));

-- ---------------------------------------------------------------------
-- 4. Words, where a plan stands, and its owners
-- ---------------------------------------------------------------------

-- '12 Jan 2027', as the app writes a day.
create or replace function public.billing_day(d date)
returns text
language sql
immutable
set search_path = ''
as $$
  select to_char(d, 'FMDD Mon YYYY')
$$;

-- 'INV-0007'.
create or replace function public.invoice_number(n int)
returns text
language sql
immutable
set search_path = ''
as $$
  select 'INV-' || lpad(n::text, 4, '0')
$$;

-- 'Nu. 1,500 each month', 'Nu. 5,000 one time', 'free', or 'price to agree'.
create or replace function public.plan_price_words(price numeric, period text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case
    when price is null then 'price to agree'
    when price = 0 then 'free'
    else public.subscription_nu(price) || case period
      when 'month' then ' each month' when 'quarter' then ' each 3 months' when 'half_year' then ' each 6 months'
      when 'year' then ' each year' when 'once' then ' one time' else '' end
  end
$$;

-- What a payment or invoice is for: '12 Jan 2027 to 12 Feb 2027', or 'one time, from 12 Jan 2027'.
create or replace function public.billing_covers(period_start date, period_end date)
returns text
language sql
immutable
set search_path = ''
as $$
  select case when period_end is null then 'one time, from ' || public.billing_day(period_start)
              else public.billing_day(period_start) || ' to ' || public.billing_day(period_end) end
$$;

-- Words only, nothing read: anyone may use them.
grant execute on function public.billing_day(date), public.invoice_number(int), public.plan_price_words(numeric, text),
  public.billing_covers(date, date) to anon, authenticated;

-- The day [org]'s plan runs out: the latest end of what it paid for (voided
-- payments aside) or its free time, whichever is later; none for neither.
create or replace function public.organisation_paid_until(org uuid)
returns date
language sql
stable
security definer
set search_path = ''
as $$
  select greatest((select o.plan_free_until from public.organisations o where o.id = org),
                  (select max(s.period_end) from public.subscription_payments s
                   where s.organisation_id = org and s.voided_at is null))
$$;

-- Where [org]'s plan stands on [today]: no_plan, free, paid_once, not_paid,
-- lapsed (ran out on or before today), ends_soon (within 14 days), paid_up.
create or replace function public.organisation_plan_standing(org uuid, today date default public.bhutan_today())
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when o.plan_period is null then 'no_plan'
    when o.plan_price = 0 then 'free'
    when o.plan_period = 'once' and exists (select 1 from public.subscription_payments s
                                            where s.organisation_id = o.id and s.voided_at is null and s.period_end is null)
      then 'paid_once'
    when u.until is null then 'not_paid'
    when u.until <= today then 'lapsed'
    when u.until - today <= 14 then 'ends_soon'
    else 'paid_up'
  end
  from public.organisations o
  cross join lateral (select public.organisation_paid_until(o.id) as until) u
  where o.id = org
$$;

-- The owners of [org]'s venues (accounts that are on), each with the first
-- of its venues they own: where their Plan & billing page is.
create or replace function public.organisation_owners(org uuid)
returns table (user_id uuid, venue_id uuid, full_name text, email text)
language sql
stable
security definer
set search_path = ''
as $$
  select distinct on (s.user_id) s.user_id, s.venue_id, nullif(btrim(p.full_name), ''),
         case when lower(btrim(p.email)) ~ '^[^@\s<>]+@[^@\s<>]+\.[^@\s<>]+$' then lower(btrim(p.email)) end
  from public.venue_staff s
  join public.venues v on v.id = s.venue_id
  join public.profiles p on p.id = s.user_id and p.is_active
  where v.organisation_id = org and s.role = 'owner'
  order by s.user_id, v.created_at, v.id
$$;

-- Tells [org]'s owners (bell and push), each with the link to their Plan &
-- billing page; not the caller. Returns how many were told.
create or replace function public.notify_organisation_owners(org uuid, p_title text, p_body text default null)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count int;
begin
  insert into public.notifications (user_id, title, body, link)
  select o.user_id, p_title, p_body, '/manage/' || o.venue_id || '/plan'
  from public.organisation_owners(org) o
  where o.user_id is distinct from (select auth.uid());
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

revoke all on function public.organisation_paid_until(uuid), public.organisation_plan_standing(uuid, date),
  public.organisation_owners(uuid), public.notify_organisation_owners(uuid, text, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 5. Emails to owners: an invoice, a plan running out
-- ---------------------------------------------------------------------

alter table private.email_outbox drop constraint if exists email_outbox_kind_check;
alter table private.email_outbox add constraint email_outbox_kind_check
  check (kind in ('class_booked', 'class_changed', 'class_cancelled', 'plan_invoice', 'plan_reminder'));

-- An invoice as its email shows it, with how to pay.
create or replace function private.invoice_email_data(i public.subscription_invoices)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'number', public.invoice_number(i.invoice_no), 'organisation', i.organisation_name, 'bill_to', i.bill_to_name,
    'plan', i.plan_name, 'period', i.billing_period, 'period_start', i.period_start, 'period_end', i.period_end,
    'amount', public.subscription_nu(i.amount), 'issued_on', i.issued_on, 'due_on', i.due_on, 'note', i.note,
    'issuer', coalesce(b.issuer_name, 'Health Pro'), 'issuer_email', b.issuer_email, 'issuer_phone', b.issuer_phone,
    'how_to_pay', b.how_to_pay)
  from (select 1) one
  left join public.billing_settings b on b.id
$$;

-- Queues email [kind] with [data] to [org]'s owners and to [extra] (the
-- invoice's own address), once each address, when emails are on. Each says
-- who it is for and links to their Plan & billing page. Returns how many.
create or replace function private.email_organisation_owners(org uuid, p_kind text, p_data jsonb, p_extra text default null)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_extra text := lower(btrim(coalesce(p_extra, '')));
  v_count int;
begin
  if not private.emails_on() then
    return 0;
  end if;
  insert into private.email_outbox (to_email, kind, data)
  select x.email, p_kind,
         coalesce(p_data, '{}'::jsonb) || jsonb_build_object('name', x.full_name,
                                                              'link', case when x.venue_id is not null then '/manage/' || x.venue_id || '/plan' end)
  from (
    select distinct on (e.email) e.email, e.full_name, e.venue_id
    from (
      select o.email, o.full_name, o.venue_id, 1 as rank from public.organisation_owners(org) o where o.email is not null
      union all
      select v_extra, null, (select o.venue_id from public.organisation_owners(org) o limit 1), 0
      where v_extra ~ '^[^@\s<>]+@[^@\s<>]+\.[^@\s<>]+$'
    ) e
    order by e.email, e.rank desc
  ) x;
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

revoke all on function private.invoice_email_data(public.subscription_invoices),
  private.email_organisation_owners(uuid, text, jsonb, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- 6. Choosing the plan
-- ---------------------------------------------------------------------

-- What the team is told when an organisation chooses [plan].
create or replace function private.plan_chosen_words(org_name text, plan public.organisation_plans)
returns text
language sql
immutable
set search_path = ''
as $$
  select format('%s chose %s (%s). %s', org_name, plan.name, public.plan_price_words(plan.price, plan.billing_period),
                case when plan.price = 0 then 'Nothing to invoice.'
                     when plan.price is null then 'Agree its price, then send its first invoice.'
                     else 'Send its first invoice from Plans & invoices once it is verified.' end)
$$;

revoke all on function private.plan_chosen_words(text, public.organisation_plans) from public, anon, authenticated;

-- As in 20261115000003, and with details.plan_id: one of the plans shown on
-- the Welcome page, which the new place's organisation goes on from today.
-- The team is told which plan it chose.
create or replace function public.register_venue(details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_details jsonb := register_venue.details;
  v_user uuid := (select auth.uid());
  v_type text := p_details ->> 'type';
  v_id uuid;
  v_name text;
  v_org uuid;
  v_lat double precision := (p_details ->> 'latitude')::double precision;
  v_lng double precision := (p_details ->> 'longitude')::double precision;
  v_plan_id uuid := nullif(p_details ->> 'plan_id', '')::uuid;
  v_plan public.organisation_plans;
begin
  if v_user is null then
    raise exception 'Please sign in first.';
  end if;
  if not exists (
    select 1 from public.venue_types t join public.app_modules m on m.key = t.module_key
    where t.key = v_type and (m.is_enabled or public.is_admin())
  ) then
    raise exception 'Venues of this kind can''t be registered yet.';
  end if;
  if (select count(*) from public.venue_staff s join public.venues v on v.id = s.venue_id
      where s.user_id = v_user and s.role = 'owner' and v.verification_status = 'pending') >= 3 then
    raise exception 'You already have 3 venues waiting for verification. Wait for the Health Pro team first.';
  end if;
  if v_plan_id is not null then
    select * into v_plan from public.organisation_plans p where p.id = v_plan_id and p.active;
    if not found then
      raise exception 'That plan isn''t offered now. Choose one of the plans shown.';
    end if;
  end if;
  perform public.venue_check_location(v_lat, v_lng);

  insert into public.venues (type, name, description, dzongkhag, town, address, phone, whatsapp, payment_info,
                             cancellation_policy, email, contact_person, latitude, longitude, opening_hours,
                             facilities, videos, created_by)
  values (
    v_type,
    trim(p_details ->> 'name'),
    nullif(trim(p_details ->> 'description'), ''),
    p_details ->> 'dzongkhag',
    nullif(trim(p_details ->> 'town'), ''),
    nullif(trim(p_details ->> 'address'), ''),
    nullif(trim(p_details ->> 'phone'), ''),
    nullif(trim(p_details ->> 'whatsapp'), ''),
    nullif(trim(p_details ->> 'payment_info'), ''),
    nullif(trim(p_details ->> 'cancellation_policy'), ''),
    nullif(lower(trim(p_details ->> 'email')), ''),
    nullif(regexp_replace(trim(coalesce(p_details ->> 'contact_person', '')), '\s+', ' ', 'g'), ''),
    v_lat,
    v_lng,
    public.venue_clean_hours(p_details -> 'opening_hours'),
    public.venue_clean_facilities(p_details -> 'facilities'),
    public.venue_clean_videos(p_details -> 'videos'),
    v_user
  )
  returning venues.id, venues.name, venues.organisation_id into v_id, v_name, v_org;

  insert into public.venue_staff (venue_id, user_id, role, added_by) values (v_id, v_user, 'owner', v_user);

  perform public.notify_admins('New venue to verify', v_name || ' (' || v_type || ') was sent for verification.',
                               '/admin/venues');

  if v_plan_id is not null then
    update public.organisations o
      set plan_id = v_plan.id, plan_name = v_plan.name, plan_period = v_plan.billing_period, plan_price = v_plan.price,
          plan_started_on = public.bhutan_today(), plan_free_until = null
      where o.id = v_org and o.plan_period is null;
    perform public.notify_platform_permission('revenue.view', 'New organisation chose a plan',
      private.plan_chosen_words(v_name, v_plan), '/admin/billing');
  end if;
  return v_id;
end;
$$;

-- An owner of [venue] chooses its organisation's plan, while it has none:
-- one of the plans shown, from today. After that the team changes it.
create or replace function public.choose_organisation_plan(venue_id uuid, plan_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_org public.organisations;
  v_plan public.organisation_plans;
begin
  if not exists (select 1 from public.venue_staff s
                 where s.venue_id = choose_organisation_plan.venue_id and s.user_id = (select auth.uid()) and s.role = 'owner') then
    raise exception 'Only an owner chooses the organisation''s plan' using errcode = '42501';
  end if;
  select o.* into v_org from public.organisations o join public.venues v on v.organisation_id = o.id
  where v.id = choose_organisation_plan.venue_id for update of o;
  if v_org.plan_period is not null then
    raise exception 'Your organisation is on a plan already. To change it, ask the Health Pro team.' using errcode = '22023';
  end if;
  select * into v_plan from public.organisation_plans p where p.id = choose_organisation_plan.plan_id and p.active;
  if not found then
    raise exception 'That plan isn''t offered now. Choose one of the plans shown.' using errcode = '22023';
  end if;
  update public.organisations o
    set plan_id = v_plan.id, plan_name = v_plan.name, plan_period = v_plan.billing_period, plan_price = v_plan.price,
        plan_started_on = public.bhutan_today(), plan_free_until = null
    where o.id = v_org.id;
  perform public.notify_platform_permission('revenue.view', 'Organisation chose a plan',
    private.plan_chosen_words(v_org.name, v_plan), '/admin/billing');
end;
$$;

revoke all on function public.choose_organisation_plan(uuid, uuid) from public, anon;
grant execute on function public.choose_organisation_plan(uuid, uuid) to authenticated;

-- The team sets [organisation_id]'s plan. details: {plan_id (none for a
-- deal of its own), billing_period (the plan's unless given), price (the
-- plan's unless given; null "to agree"), started_on (as it was, or today),
-- free_until (none for no free time)}, or {none: true} to take it off its
-- plan. Its owners and the team are told.
create or replace function public.set_organisation_plan(organisation_id uuid, details jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  d jsonb := coalesce(details, '{}'::jsonb);
  v_today date := public.bhutan_today();
  v_org public.organisations;
  v_plan public.organisation_plans;
  v_plan_id uuid := nullif(d ->> 'plan_id', '')::uuid;
  v_period text := nullif(d ->> 'billing_period', '');
  v_price numeric := round(nullif(d ->> 'price', '')::numeric, 2);
  v_started date := nullif(d ->> 'started_on', '')::date;
  v_free date := nullif(d ->> 'free_until', '')::date;
  v_me text;
  v_words text;
begin
  if not public.has_permission('revenue.record') then
    raise exception 'Only the Health Pro team can set an organisation''s plan' using errcode = '42501';
  end if;
  select * into v_org from public.organisations o where o.id = set_organisation_plan.organisation_id for update;
  if not found then
    raise exception 'This organisation no longer exists.' using errcode = 'P0002';
  end if;
  select nullif(btrim(p.full_name), '') into v_me from public.profiles p where p.id = (select auth.uid());

  if coalesce((d ->> 'none')::boolean, false) then
    update public.organisations o
      set plan_id = null, plan_name = null, plan_period = null, plan_price = null, plan_started_on = null, plan_free_until = null
      where o.id = v_org.id;
    perform public.notify_organisation_owners(v_org.id, 'Your Health Pro plan',
      format('%s is no longer on a Health Pro plan.', v_org.name));
    perform public.notify_platform_permission('revenue.view', 'Organisation plan ended',
      format('%s is no longer on a plan (by %s).', v_org.name, coalesce(v_me, 'the team')), '/admin/billing');
    return;
  end if;

  if v_plan_id is not null then
    select * into v_plan from public.organisation_plans p where p.id = v_plan_id;
    if not found then
      raise exception 'That plan is gone' using errcode = 'P0002';
    end if;
    v_period := coalesce(v_period, v_plan.billing_period);
    if not (d ? 'price') then
      v_price := v_plan.price;
    end if;
  end if;
  if v_period is null or v_period not in ('month', 'quarter', 'half_year', 'year', 'once') then
    raise exception 'Choose how often it pays: each month, 3 months, 6 months or year, or once' using errcode = '22023';
  end if;
  if v_price is not null and v_price not between 0 and 10000000 then
    raise exception 'The price is 0 (free) up to Nu. 10,000,000' using errcode = '22023';
  end if;
  v_started := coalesce(v_started, v_org.plan_started_on, v_today);
  if v_started > v_today + 366 then
    raise exception 'It starts within a year from today' using errcode = '22023';
  end if;
  if v_free is not null and (v_free <= v_started or v_free > v_started + 366) then
    raise exception 'Free time ends after it starts, and within a year' using errcode = '22023';
  end if;

  update public.organisations o
    set plan_id = v_plan_id, plan_name = v_plan.name, plan_period = v_period, plan_price = v_price,
        plan_started_on = v_started, plan_free_until = v_free
    where o.id = v_org.id;

  v_words := format('%s (%s%s)', coalesce(v_plan.name, 'a plan of its own'), public.plan_price_words(v_price, v_period),
                    case when v_free is not null then ', free until ' || public.billing_day(v_free) else '' end);
  perform public.notify_organisation_owners(v_org.id, 'Your Health Pro plan',
    format('%s is on %s.', v_org.name, v_words));
  perform public.notify_platform_permission('revenue.view', 'Organisation plan set',
    format('%s is on %s (by %s).', v_org.name, v_words, coalesce(v_me, 'the team')), '/admin/billing');
end;
$$;

revoke all on function public.set_organisation_plan(uuid, jsonb) from public, anon;
grant execute on function public.set_organisation_plan(uuid, jsonb) to authenticated;

-- ---------------------------------------------------------------------
-- 7. Invoice details
-- ---------------------------------------------------------------------

-- details: {issuer_name, issuer_address, issuer_email, issuer_phone,
-- tax_number, how_to_pay, invoice_note, days_to_pay}.
create or replace function public.save_billing_settings(details jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  d jsonb := coalesce(details, '{}'::jsonb);
  v_name text := regexp_replace(btrim(coalesce(d ->> 'issuer_name', '')), '\s+', ' ', 'g');
  v_address text := nullif(btrim(coalesce(d ->> 'issuer_address', '')), '');
  v_email text := nullif(lower(btrim(coalesce(d ->> 'issuer_email', ''))), '');
  v_phone text := nullif(btrim(coalesce(d ->> 'issuer_phone', '')), '');
  v_tax text := nullif(btrim(coalesce(d ->> 'tax_number', '')), '');
  v_how text := nullif(btrim(coalesce(d ->> 'how_to_pay', '')), '');
  v_note text := nullif(btrim(coalesce(d ->> 'invoice_note', '')), '');
  v_days int := coalesce(nullif(d ->> 'days_to_pay', '')::int, 7);
begin
  if not public.has_permission('revenue.record') then
    raise exception 'Only the Health Pro team can change the invoice details' using errcode = '42501';
  end if;
  if char_length(v_name) not between 2 and 100 then
    raise exception 'Enter the name on the invoices (2 to 100 letters)' using errcode = '22023';
  end if;
  if char_length(v_address) > 300 then
    raise exception 'Keep the address to 300 letters' using errcode = '22023';
  end if;
  if v_email is not null and (char_length(v_email) > 200 or v_email !~ '^[^@\s<>]+@[^@\s<>]+\.[^@\s<>]+$') then
    raise exception 'Enter a real email address' using errcode = '22023';
  end if;
  if char_length(v_phone) > 30 or char_length(v_tax) > 40 then
    raise exception 'Keep the phone to 30 letters and the TPN to 40' using errcode = '22023';
  end if;
  if char_length(v_how) > 500 or char_length(v_note) > 500 then
    raise exception 'Keep how to pay and the note to 500 letters each' using errcode = '22023';
  end if;
  if v_days not between 0 and 90 then
    raise exception 'Days to pay is 0 to 90' using errcode = '22023';
  end if;
  insert into public.billing_settings (id, issuer_name, issuer_address, issuer_email, issuer_phone, tax_number, how_to_pay,
                                       invoice_note, days_to_pay)
  values (true, v_name, v_address, v_email, v_phone, v_tax, v_how, v_note, v_days)
  on conflict (id) do update
    set issuer_name = excluded.issuer_name, issuer_address = excluded.issuer_address, issuer_email = excluded.issuer_email,
        issuer_phone = excluded.issuer_phone, tax_number = excluded.tax_number, how_to_pay = excluded.how_to_pay,
        invoice_note = excluded.invoice_note, days_to_pay = excluded.days_to_pay;
end;
$$;

revoke all on function public.save_billing_settings(jsonb) from public, anon;
grant execute on function public.save_billing_settings(jsonb) to authenticated;

-- ---------------------------------------------------------------------
-- 8. Invoices: make, send, void
-- ---------------------------------------------------------------------

-- Sends invoice [invoice_id] to its organisation's owners: bell and push,
-- and an email to each of them and to the invoice's own address. Returns
-- {told, emailed}: how many were told and emailed.
create or replace function public.send_subscription_invoice(invoice_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v public.subscription_invoices;
  v_told int := 0;
  v_emailed int := 0;
begin
  if not public.has_permission('revenue.record') then
    raise exception 'Only the Health Pro team can send invoices' using errcode = '42501';
  end if;
  select * into v from public.subscription_invoices i where i.id = send_subscription_invoice.invoice_id for update;
  if not found then
    raise exception 'That invoice is gone' using errcode = 'P0002';
  end if;
  if v.voided_at is not null then
    raise exception 'That invoice is voided' using errcode = '22023';
  end if;
  if v.payment_id is not null then
    raise exception 'That invoice is paid already' using errcode = '22023';
  end if;
  if v.organisation_id is null then
    raise exception 'Its organisation is gone: download it instead' using errcode = '22023';
  end if;
  v_told := public.notify_organisation_owners(v.organisation_id,
    format('Invoice %s from Health Pro', public.invoice_number(v.invoice_no)),
    format('%s for %s, %s. Please pay by %s.', public.subscription_nu(v.amount), coalesce(v.plan_name, 'your plan'),
           public.billing_covers(v.period_start, v.period_end), public.billing_day(v.due_on)));
  v_emailed := private.email_organisation_owners(v.organisation_id, 'plan_invoice', private.invoice_email_data(v), v.bill_to_email);
  update public.subscription_invoices i set sent_at = now(), sent_count = i.sent_count + 1 where i.id = v.id;
  return jsonb_build_object('told', v_told, 'emailed', v_emailed);
end;
$$;

revoke all on function public.send_subscription_invoice(uuid) from public, anon;
grant execute on function public.send_subscription_invoice(uuid) to authenticated;

-- Makes an invoice. details: {organisation_id, plan_id (none for a deal of
-- its own), billing_period (the organisation's unless given), period_start
-- (where it is paid until, unless that was over a month ago or there is
-- none: today), amount, issued_on (today unless given), due_on (the
-- invoice details' days to pay later unless given), bill_to_name,
-- bill_to_email, bill_to_phone (its first owner and place unless given),
-- note, send (true: send it now)}. Numbers it. Returns its id.
create or replace function public.create_subscription_invoice(details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  d jsonb := coalesce(details, '{}'::jsonb);
  v_today date := public.bhutan_today();
  v_org public.organisations;
  v_plan_id uuid := nullif(d ->> 'plan_id', '')::uuid;
  v_plan_name text;
  v_period text;
  v_until date;
  v_start date;
  v_end date;
  v_months int;
  v_amount numeric := round(nullif(d ->> 'amount', '')::numeric, 2);
  v_issued date := coalesce(nullif(d ->> 'issued_on', '')::date, v_today);
  v_due date;
  v_days int;
  v_note text := nullif(btrim(coalesce(d ->> 'note', '')), '');
  v_bill_name text := nullif(regexp_replace(btrim(coalesce(d ->> 'bill_to_name', '')), '\s+', ' ', 'g'), '');
  v_bill_email text := nullif(lower(btrim(coalesce(d ->> 'bill_to_email', ''))), '');
  v_bill_phone text := nullif(btrim(coalesce(d ->> 'bill_to_phone', '')), '');
  v_owner_name text;
  v_owner_email text;
  v_clash int;
  v_me text;
  v_no int;
  v_id uuid;
begin
  if not public.has_permission('revenue.record') then
    raise exception 'Only the Health Pro team can make invoices' using errcode = '42501';
  end if;
  select * into v_org from public.organisations o where o.id = nullif(d ->> 'organisation_id', '')::uuid;
  if not found then
    raise exception 'Choose the organisation to invoice' using errcode = '22023';
  end if;
  -- Its own plan and price unless given.
  if not (d ? 'plan_id') then
    v_plan_id := v_org.plan_id;
  end if;
  v_amount := coalesce(v_amount, v_org.plan_price);
  if v_plan_id is not null then
    select p.name into v_plan_name from public.organisation_plans p where p.id = v_plan_id;
    if v_plan_name is null then
      raise exception 'That plan is gone' using errcode = 'P0002';
    end if;
  end if;
  v_period := coalesce(nullif(d ->> 'billing_period', ''), v_org.plan_period, 'month');
  if v_period not in ('month', 'quarter', 'half_year', 'year', 'once') then
    raise exception 'An invoice is for a month, 3 months, 6 months or a year, or one time' using errcode = '22023';
  end if;
  if v_amount is null or v_amount <= 0 or v_amount > 10000000 then
    raise exception 'Enter the amount (up to Nu. 10,000,000)' using errcode = '22023';
  end if;
  if v_issued not between v_today - 31 and v_today then
    raise exception 'It is made today, or up to a month ago' using errcode = '22023';
  end if;
  v_until := public.organisation_paid_until(v_org.id);
  v_start := coalesce(nullif(d ->> 'period_start', '')::date,
                      case when v_until >= v_issued - 31 then v_until end, v_issued);
  if v_start not between v_issued - 366 and v_issued + 366 then
    raise exception 'What it is for starts within a year of the day it is made' using errcode = '22023';
  end if;
  select b.days_to_pay into v_days from public.billing_settings b where b.id;
  v_due := coalesce(nullif(d ->> 'due_on', '')::date, v_issued + coalesce(v_days, 7));
  if v_due not between v_issued and v_issued + 90 then
    raise exception 'It is due on the day it is made or up to 90 days after' using errcode = '22023';
  end if;
  if char_length(v_note) > 300 then
    raise exception 'Keep the note to 300 letters' using errcode = '22023';
  end if;

  -- Who it is for: its first owner, their email, its first place's phone.
  select o.full_name, o.email into v_owner_name, v_owner_email
  from public.organisation_owners(v_org.id) o
  order by o.email is null, o.full_name nulls last
  limit 1;
  v_bill_name := coalesce(v_bill_name, v_owner_name, v_org.name);
  v_bill_email := coalesce(v_bill_email, v_owner_email);
  if v_bill_phone is null then
    select v.phone into v_bill_phone from public.venues v
    where v.organisation_id = v_org.id and v.phone is not null order by v.created_at, v.id limit 1;
  end if;
  if char_length(v_bill_name) > 100 or char_length(v_bill_phone) > 30 then
    raise exception 'Keep who it is for to 100 letters and the phone to 30' using errcode = '22023';
  end if;
  if v_bill_email is not null and (char_length(v_bill_email) > 200 or v_bill_email !~ '^[^@\s<>]+@[^@\s<>]+\.[^@\s<>]+$') then
    raise exception 'Enter a real email address to send it to' using errcode = '22023';
  end if;

  v_months := case v_period when 'month' then 1 when 'quarter' then 3 when 'half_year' then 6 when 'year' then 12 end;
  v_end := case when v_months is null then null else (v_start + make_interval(months => v_months))::date end;

  -- One invoice for one stretch of time.
  select i.invoice_no into v_clash from public.subscription_invoices i
  where i.organisation_id = v_org.id and i.voided_at is null and i.period_start = v_start
  limit 1;
  if v_clash is not null then
    raise exception '% is already for that time: void it first, or start this one later', public.invoice_number(v_clash)
      using errcode = '22023';
  end if;

  select nullif(btrim(p.full_name), '') into v_me from public.profiles p where p.id = (select auth.uid());

  -- One at a time, so the numbers run on without a gap.
  perform pg_advisory_xact_lock(hashtext('public.subscription_invoices'));
  select coalesce(max(i.invoice_no), 0) + 1 into v_no from public.subscription_invoices i;

  insert into public.subscription_invoices (invoice_no, organisation_id, organisation_name, bill_to_name, bill_to_email,
                                            bill_to_phone, plan_id, plan_name, billing_period, period_start, period_end,
                                            amount, issued_on, due_on, note, created_by, created_by_name)
  values (v_no, v_org.id, left(v_org.name, 100), v_bill_name, v_bill_email, v_bill_phone, v_plan_id, v_plan_name, v_period,
          v_start, v_end, v_amount, v_issued, v_due, v_note, (select auth.uid()), v_me)
  returning id into v_id;

  if coalesce((d ->> 'send')::boolean, false) then
    perform public.send_subscription_invoice(v_id);
  end if;
  return v_id;
end;
$$;

revoke all on function public.create_subscription_invoice(jsonb) from public, anon;
grant execute on function public.create_subscription_invoice(jsonb) to authenticated;

-- Voids a wrong invoice, saying why. A paid one can't be: void its payment
-- first. Owners who were sent it are told it is cancelled.
create or replace function public.void_subscription_invoice(invoice_id uuid, reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_reason text := regexp_replace(btrim(coalesce(reason, '')), '\s+', ' ', 'g');
  v_me text;
  v public.subscription_invoices;
begin
  if not public.has_permission('revenue.record') then
    raise exception 'Only the Health Pro team can void invoices' using errcode = '42501';
  end if;
  if char_length(v_reason) not between 3 and 200 then
    raise exception 'Say why it is voided (3 to 200 letters)' using errcode = '22023';
  end if;
  select nullif(btrim(p.full_name), '') into v_me from public.profiles p where p.id = (select auth.uid());

  update public.subscription_invoices i
    set voided_at = now(), voided_by = (select auth.uid()), voided_by_name = v_me, void_reason = v_reason
    where i.id = void_subscription_invoice.invoice_id and i.voided_at is null and i.payment_id is null
    returning i.* into v;
  if v.id is null then
    select * into v from public.subscription_invoices i where i.id = void_subscription_invoice.invoice_id;
    if v.id is null then
      raise exception 'That invoice is gone' using errcode = 'P0002';
    elsif v.voided_at is not null then
      raise exception 'That invoice is already voided' using errcode = '22023';
    end if;
    raise exception 'That invoice is paid: void its payment first' using errcode = '22023';
  end if;

  if v.sent_count > 0 and v.organisation_id is not null then
    perform public.notify_organisation_owners(v.organisation_id,
      format('Invoice %s cancelled', public.invoice_number(v.invoice_no)),
      format('Health Pro cancelled invoice %s (%s). You don''t need to pay it.', public.invoice_number(v.invoice_no),
             public.subscription_nu(v.amount)));
  end if;
end;
$$;

revoke all on function public.void_subscription_invoice(uuid, text) from public, anon;
grant execute on function public.void_subscription_invoice(uuid, text) to authenticated;

-- ---------------------------------------------------------------------
-- 9. Payments: against an invoice, and the owners told
-- ---------------------------------------------------------------------

-- As in 20261210000003, and with details.invoice_id: an open invoice of the
-- same organisation, for no more than is paid; it is paid by this payment.
-- The organisation's owners are told it came in, and until when it is paid.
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
  v_invoice_id uuid := nullif(d ->> 'invoice_id', '')::uuid;
  v_invoice public.subscription_invoices;
  v_org_name text;
  v_plan_name text;
  v_months int;
  v_share numeric;
  v_me text;
  v_no int;
  v_id uuid;
  v_until date;
begin
  if not public.has_permission('revenue.record') then
    raise exception 'Only the Health Pro team can record subscription payments' using errcode = '42501';
  end if;
  select o.name into v_org_name from public.organisations o where o.id = v_org;
  if v_org_name is null then
    raise exception 'Choose the organisation that paid' using errcode = '22023';
  end if;
  if v_invoice_id is not null then
    select * into v_invoice from public.subscription_invoices i where i.id = v_invoice_id for update;
    if not found then
      raise exception 'That invoice is gone' using errcode = 'P0002';
    end if;
    if v_invoice.organisation_id is distinct from v_org then
      raise exception 'That invoice is for another organisation' using errcode = '22023';
    end if;
    if v_invoice.voided_at is not null then
      raise exception 'That invoice is voided' using errcode = '22023';
    end if;
    if v_invoice.payment_id is not null then
      raise exception 'That invoice is paid already' using errcode = '22023';
    end if;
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
  if v_invoice_id is not null and v_amount < v_invoice.amount then
    raise exception 'That is less than the invoice (%): record it without the invoice', public.subscription_nu(v_invoice.amount)
      using errcode = '22023';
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

  if v_invoice_id is not null then
    update public.subscription_invoices i set payment_id = v_id, paid_at = now() where i.id = v_invoice_id;
  end if;

  perform public.notify_platform_permission('revenue.view',
    'Subscription payment recorded',
    format('HP-%s: %s paid %s. Innovates %s, developer %s. Recorded by %s.', lpad(v_no::text, 4, '0'), v_org_name,
           public.subscription_nu(v_amount), public.subscription_nu(v_share), public.subscription_nu(v_amount - v_share),
           coalesce(v_me, 'the team')),
    '/admin/income');

  v_until := public.organisation_paid_until(v_org);
  perform public.notify_organisation_owners(v_org, 'Payment received',
    format('Health Pro received %s (HP-%s)%s.%s', public.subscription_nu(v_amount), lpad(v_no::text, 4, '0'),
           case when v_invoice_id is not null then ' for invoice ' || public.invoice_number(v_invoice.invoice_no) else '' end,
           case when v_months is not null and v_until is not null
                then ' Your plan is paid until ' || public.billing_day(v_until) || '. Thank you.' else ' Thank you.' end));
  return v_id;
end;
$$;

revoke all on function public.record_subscription_payment(jsonb) from public;
grant execute on function public.record_subscription_payment(jsonb) to authenticated;

-- As in 20261210000003, and the invoice it paid, if any, is open again.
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
    where s.id = void_subscription_payment.payment_id and s.voided_at is null
    returning s.receipt_no, s.organisation_name, s.amount into v_no, v_org, v_amount;
  if v_no is null then
    if exists (select 1 from public.subscription_payments s where s.id = void_subscription_payment.payment_id) then
      raise exception 'That payment is already voided' using errcode = '22023';
    end if;
    raise exception 'That payment is gone' using errcode = 'P0002';
  end if;

  update public.subscription_invoices i set payment_id = null, paid_at = null
    where i.payment_id = void_subscription_payment.payment_id;

  perform public.notify_platform_permission('revenue.view',
    'Subscription payment voided',
    format('HP-%s: %s, %s, voided by %s: %s', lpad(v_no::text, 4, '0'), v_org, public.subscription_nu(v_amount),
           coalesce(v_me, 'the team'), v_reason),
    '/admin/income');
end;
$$;

revoke all on function public.void_subscription_payment(uuid, text) from public;
grant execute on function public.void_subscription_payment(uuid, text) to authenticated;

-- ---------------------------------------------------------------------
-- 10. Reading
-- ---------------------------------------------------------------------

-- Every organisation with its plan and where it stands, its owners, and
-- its open invoices (Admin -> Plans & invoices).
create or replace function public.organisation_billing()
returns table (id uuid, name text, venue_type text, plan_id uuid, plan_name text, plan_period text, plan_price numeric,
               plan_started_on date, plan_free_until date, paid_until date, standing text, owners text, owner_name text,
               owner_email text, phone text, open_invoices int, open_amount numeric, created_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_today date := public.bhutan_today();
begin
  if not (public.has_permission('revenue.view') or public.has_permission('revenue.record')) then
    raise exception 'Only the Health Pro team can see organisations'' plans' using errcode = '42501';
  end if;
  return query
  select o.id, o.name, o.venue_type, o.plan_id, o.plan_name, o.plan_period, o.plan_price, o.plan_started_on,
         o.plan_free_until, public.organisation_paid_until(o.id), public.organisation_plan_standing(o.id, v_today),
         (select string_agg(coalesce(w.full_name, w.email, 'An owner'), ', ' order by w.full_name) from public.organisation_owners(o.id) w),
         (select w.full_name from public.organisation_owners(o.id) w order by w.email is null, w.full_name nulls last limit 1),
         (select w.email from public.organisation_owners(o.id) w where w.email is not null order by w.full_name nulls last limit 1),
         (select v.phone from public.venues v where v.organisation_id = o.id and v.phone is not null order by v.created_at, v.id limit 1),
         (select count(*)::int from public.subscription_invoices i
          where i.organisation_id = o.id and i.voided_at is null and i.payment_id is null),
         (select coalesce(sum(i.amount), 0) from public.subscription_invoices i
          where i.organisation_id = o.id and i.voided_at is null and i.payment_id is null),
         o.created_at
  from public.organisations o
  order by lower(o.name), o.id;
end;
$$;

revoke all on function public.organisation_billing() from public, anon;
grant execute on function public.organisation_billing() to authenticated;

-- [venue]'s organisation's plan, as its owners see it (Plan & billing):
-- the plan, where it stands, its invoices (voided ones only if they were
-- sent), and how to pay. Owners of the venue and the team only.
create or replace function public.organisation_plan_of_venue(venue_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_org public.organisations;
begin
  if not (exists (select 1 from public.venue_staff s
                  where s.venue_id = organisation_plan_of_venue.venue_id and s.user_id = (select auth.uid()) and s.role = 'owner')
          or public.has_permission('revenue.view')) then
    raise exception 'Only an owner sees the organisation''s plan' using errcode = '42501';
  end if;
  select o.* into v_org from public.organisations o join public.venues v on v.organisation_id = o.id
  where v.id = organisation_plan_of_venue.venue_id;
  if v_org.id is null then
    raise exception 'This venue no longer exists.' using errcode = 'P0002';
  end if;
  return jsonb_build_object(
    'organisation_id', v_org.id, 'organisation_name', v_org.name, 'plan_id', v_org.plan_id, 'plan_name', v_org.plan_name,
    'plan_period', v_org.plan_period, 'plan_price', v_org.plan_price, 'plan_started_on', v_org.plan_started_on,
    'plan_free_until', v_org.plan_free_until, 'paid_until', public.organisation_paid_until(v_org.id),
    'standing', public.organisation_plan_standing(v_org.id),
    'invoices', coalesce((
      select jsonb_agg((to_jsonb(i) - 'created_by' - 'created_by_name' - 'voided_by' - 'voided_by_name' - 'void_reason')
                       || jsonb_build_object('receipt_no', s.receipt_no, 'paid_on', s.paid_on)
                       order by i.invoice_no desc)
      from public.subscription_invoices i
      left join public.subscription_payments s on s.id = i.payment_id
      where i.organisation_id = v_org.id and (i.voided_at is null or i.sent_count > 0)), '[]'::jsonb),
    'billing', (select to_jsonb(b) - 'id' - 'updated_at' from public.billing_settings b where b.id));
end;
$$;

revoke all on function public.organisation_plan_of_venue(uuid) from public, anon;
grant execute on function public.organisation_plan_of_venue(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- 11. Reminders, daily
-- ---------------------------------------------------------------------

-- What each organisation was reminded of, so nothing is said twice.
create table if not exists private.organisation_plan_reminders (
  organisation_id uuid not null references public.organisations (id) on delete cascade,
  -- ends_in_14, ends_in_7, ends_in_3, ends_in_1, ran_out, lapsed_week, overdue.
  kind            text not null,
  -- The day the plan runs out, or the overdue invoice.
  about           text not null,
  sent_at         timestamptz not null default now(),
  primary key (organisation_id, kind, about)
);
revoke all on private.organisation_plan_reminders from public, anon, authenticated;

-- Owners: 14, 7, 3 and 1 days before a paid plan runs out, the day it does
-- and a week after; the team 14 days before (time to send the invoice), the
-- day it runs out and a week after. Both the day after an invoice was due
-- and it is still unpaid. Free plans, one-time plans and those not paid yet
-- aren't reminded. Returns how many reminders went out.
create or replace function public.organisation_plan_reminders()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_today date := public.bhutan_today();
  r record;
  v_open public.subscription_invoices;
  v_days int;
  v_kind text;
  v_plan text;
  v_title text;
  v_body text;
  v_next text;
  v_count int := 0;
begin
  for r in
    select o.id, o.name, o.plan_name, o.plan_period, o.plan_price, public.organisation_paid_until(o.id) as until
    from public.organisations o
    where o.plan_period is not null and o.plan_period <> 'once' and o.plan_price is distinct from 0
  loop
    continue when r.until is null;
    v_days := r.until - v_today;
    v_kind := case when v_days in (14, 7, 3, 1) then 'ends_in_' || v_days when v_days = 0 then 'ran_out'
                   when v_days = -7 then 'lapsed_week' end;
    continue when v_kind is null;
    insert into private.organisation_plan_reminders (organisation_id, kind, about) values (r.id, v_kind, r.until::text)
      on conflict do nothing;
    continue when not found;

    -- The invoice to pay, if one is open.
    select * into v_open from public.subscription_invoices i
    where i.organisation_id = r.id and i.voided_at is null and i.payment_id is null
    order by i.period_start desc, i.invoice_no desc
    limit 1;
    v_plan := coalesce(r.plan_name || ' plan', 'Your Health Pro plan');
    v_next := case when v_open.id is not null
                   then format('Please pay invoice %s (%s) by %s.', public.invoice_number(v_open.invoice_no),
                               public.subscription_nu(v_open.amount), public.billing_day(v_open.due_on))
                   when r.plan_price is null then 'The Health Pro team will be in touch to renew it.'
                   else format('Renew it: %s. Health Pro will send you an invoice.', public.plan_price_words(r.plan_price, r.plan_period)) end;
    if v_days > 0 then
      v_title := 'Your plan renews soon';
      v_body := format('%s runs out on %s (in %s). %s', v_plan, public.billing_day(r.until),
                       case when v_days = 1 then '1 day' else v_days || ' days' end, v_next);
    elsif v_days = 0 then
      v_title := 'Your plan has run out';
      v_body := format('%s ran out today. %s', v_plan, v_next);
    else
      v_title := 'Your plan ran out a week ago';
      v_body := format('%s ran out on %s. %s', v_plan, public.billing_day(r.until), v_next);
    end if;
    perform public.notify_organisation_owners(r.id, v_title, v_body);
    perform private.email_organisation_owners(r.id, 'plan_reminder', jsonb_build_object(
      'organisation', r.name, 'plan', r.plan_name, 'days', v_days, 'ends_on', r.until,
      'price', public.plan_price_words(r.plan_price, r.plan_period),
      'invoice', case when v_open.id is not null then private.invoice_email_data(v_open) end));

    if v_days in (14, 0, -7) then
      perform public.notify_platform_permission('revenue.view',
        case v_days when 14 then 'Plan renews in 14 days' when 0 then 'Plan ran out' else 'Plan ran out a week ago' end,
        format('%s: %s %s on %s. %s', r.name, coalesce(r.plan_name, 'its plan'), case when v_days > 0 then 'runs out' else 'ran out' end,
               public.billing_day(r.until),
               case when v_open.id is not null
                    then format('Invoice %s (%s) is open.', public.invoice_number(v_open.invoice_no), public.subscription_nu(v_open.amount))
                    else 'No invoice sent yet.' end),
        '/admin/billing');
    end if;
    v_count := v_count + 1;
  end loop;

  -- Invoices not paid by their day: the day after, once.
  for v_open in
    select i.* from public.subscription_invoices i
    where i.voided_at is null and i.payment_id is null and i.organisation_id is not null and i.due_on = v_today - 1
  loop
    insert into private.organisation_plan_reminders (organisation_id, kind, about)
    values (v_open.organisation_id, 'overdue', v_open.id::text)
    on conflict do nothing;
    continue when not found;
    perform public.notify_organisation_owners(v_open.organisation_id, 'Invoice overdue',
      format('Invoice %s (%s) was due on %s. Please pay it to keep your plan.', public.invoice_number(v_open.invoice_no),
             public.subscription_nu(v_open.amount), public.billing_day(v_open.due_on)));
    perform public.notify_platform_permission('revenue.view', 'Invoice overdue',
      format('%s hasn''t paid invoice %s (%s), due on %s.', v_open.organisation_name, public.invoice_number(v_open.invoice_no),
             public.subscription_nu(v_open.amount), public.billing_day(v_open.due_on)),
      '/admin/billing');
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;

revoke execute on function public.organisation_plan_reminders() from public, anon, authenticated;

-- Daily at 08:30 Bhutan time (02:30 UTC) with pg_cron, as the daily gym jobs.
-- Without it, run "select public.organisation_plan_reminders()" once a day.
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron with schema pg_catalog;
    perform cron.schedule('organisation-plan-reminders', '30 2 * * *', 'select public.organisation_plan_reminders()');
  else
    raise notice 'pg_cron is not available: run "select public.organisation_plan_reminders()" once a day.';
  end if;
exception when others then
  raise warning 'The plan reminders job was not scheduled (%). See the README, "Daily job".', sqlerrm;
end;
$$;

-- ---------------------------------------------------------------------
-- 12. What the permissions now cover
-- ---------------------------------------------------------------------

update public.permissions
  set description = 'See every subscription payment organisations made to Health Pro, and its split: 80% Innovates, 20% '
                    'the developer; each organisation''s plan and its invoices'
  where key = 'revenue.view';
update public.permissions
  set description = 'Record a payment an organisation made for its plan, or void a wrong one (with a reason); set an '
                    'organisation''s plan; make, send and void its invoices'
  where key = 'revenue.record';
