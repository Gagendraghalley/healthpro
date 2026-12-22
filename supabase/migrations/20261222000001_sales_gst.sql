-- =====================================================================
-- GST at the counter. Bhutan's GST is 5% (from 1 January 2026). Only a
-- business registered for GST charges it, so each organisation turns it on
-- or off, with its taxpayer number (TPN), which goes on its tax invoices,
-- and its rate (5% unless the owner sets another). Prices on the price list
-- are before GST and the till adds the rate on top (the Department of
-- Revenue and Customs: the base price, then 5% of it).
--   * sales_settings: one row per organisation (gst_registered, gst_number,
--     gst_rate). Read with sales_gst(venue_id) by whoever sells or manages
--     sales at a branch; changed with sales_set_gst(venue_id, registered,
--     gst_number, gst_rate) by the owner only (Back office -> GST settings).
--   * sales_items.gst_exempt and sale_lines.gst_exempt: no GST on it (an
--     exempt supply, e.g. medical treatment).
--   * sales.gst (Nu.), gst_rate (the rate then; 0 when no GST) and
--     gst_number (the TPN then). total = subtotal - discount + gst. A sale keeps the GST
--     it was charged; turning GST on or off changes only later sales.
--   * sales_gst_of(subtotal, taxable, discount, rate): the GST on a sale.
--     The discount comes off the whole sale, so off its taxable part in
--     proportion; rounded to the nearest Ngultrum, half up. The app's
--     gstOn() works it out the same way.
--   * sales_record_sale charges it, and refuses a sale whose total in the
--     app (expected_total) isn't the database's, because the price list or
--     GST has changed since the ticket was rung up.
--   * sales_save_item takes gst_exempt.
-- Otherwise as in 20261213000001 and 20261211000003. Safe to re-run.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Tables and columns
-- ---------------------------------------------------------------------

create table if not exists public.sales_settings (
  organisation_id uuid primary key references public.organisations (id) on delete cascade,
  gst_registered  boolean not null default false,
  -- Its taxpayer number (TPN) as on its GST registration, kept when GST is turned off.
  gst_number      text check (gst_number is null or gst_number ~ '^[A-Z0-9][A-Z0-9/-]{3,19}$'),
  -- In whole percent: Bhutan's 5% unless the owner sets another.
  gst_rate        int not null default 5 check (gst_rate between 1 and 30),
  updated_by      uuid constraint sales_settings_updated_by_fkey references public.profiles (id) on delete set null,
  updated_at      timestamptz not null default now(),
  constraint sales_settings_gst_needs_number check (not gst_registered or gst_number is not null)
);

drop trigger if exists sales_settings_updated_at on public.sales_settings;
create trigger sales_settings_updated_at before update on public.sales_settings
  for each row execute function public.set_updated_at();

-- Read through sales_gst(), changed through sales_set_gst(): no one reads the table.
alter table public.sales_settings enable row level security;
revoke all on public.sales_settings from anon, authenticated;

alter table public.sales_items add column if not exists gst_exempt boolean not null default false;
alter table public.sale_lines add column if not exists gst_exempt boolean not null default false;
alter table public.sales add column if not exists gst int not null default 0;
alter table public.sales add column if not exists gst_rate int not null default 0;
alter table public.sales add column if not exists gst_number text;

alter table public.sales drop constraint if exists sales_total_adds_up;
alter table public.sales add constraint sales_total_adds_up check (total = subtotal - discount + gst);
alter table public.sales drop constraint if exists sales_gst_valid;
alter table public.sales add constraint sales_gst_valid check (
  gst >= 0 and gst_rate between 0 and 100
  and ((gst_rate = 0 and gst = 0 and gst_number is null) or (gst_rate > 0 and gst_number is not null)));

-- ---------------------------------------------------------------------
-- 2. The sum
-- ---------------------------------------------------------------------

-- The GST on a sale of [subtotal], [taxable] of it not exempt, with
-- [discount] off the whole sale, at [rate]%: the discount comes off the
-- taxable part in proportion, and the GST is rounded to the nearest
-- Ngultrum (half up). 0 when there is nothing to tax.
create or replace function public.sales_gst_of(subtotal bigint, taxable bigint, discount bigint, rate int)
returns int
language sql
immutable
set search_path = ''
as $$
  select case
           when sales_gst_of.rate <= 0 or sales_gst_of.taxable <= 0 or sales_gst_of.subtotal <= 0
                or sales_gst_of.discount >= sales_gst_of.subtotal then 0
           else round(sales_gst_of.taxable::numeric * (sales_gst_of.subtotal - sales_gst_of.discount) * sales_gst_of.rate
                      / (100 * sales_gst_of.subtotal))::int
         end
$$;

-- ---------------------------------------------------------------------
-- 3. The organisation's GST
-- ---------------------------------------------------------------------

-- GST at [venue_id]'s organisation, for whoever sells or manages sales
-- there: {registered, gst_number, gst_rate (its rate, 5 until set), rate
-- (what the till adds: gst_rate when on, 0 when off)}.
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
begin
  if not (public.has_venue_permission(sales_gst.venue_id, 'sales.counter')
          or public.has_venue_permission(sales_gst.venue_id, 'sales.manage')) then
    raise exception 'Your role here doesn''t include the sales counter.';
  end if;
  select s.gst_registered, s.gst_number, s.gst_rate into v_on, v_number, v_rate
  from public.sales_settings s
  join public.venues v on v.organisation_id = s.organisation_id
  where v.id = sales_gst.venue_id;
  return jsonb_build_object(
    'registered', coalesce(v_on, false),
    'gst_number', v_number,
    'gst_rate', coalesce(v_rate, 5),
    'rate', case when coalesce(v_on, false) then v_rate else 0 end);
end;
$$;

-- The owner turns GST on or off for [venue_id]'s organisation (every
-- branch), with its TPN [gst_number] (needed to charge it, kept when it
-- stops) and its [gst_rate] in whole percent, 1 to 30 (null keeps it; 5 at
-- first).
drop function if exists public.sales_set_gst(uuid, boolean, text);
create or replace function public.sales_set_gst(venue_id uuid, registered boolean, gst_number text default null,
                                                gst_rate int default null)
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
  insert into public.sales_settings as s (organisation_id, gst_registered, gst_number, gst_rate, updated_by)
  values (v_org, v_on, v_number, coalesce(sales_set_gst.gst_rate, 5), (select auth.uid()))
  on conflict (organisation_id) do update
    set gst_registered = excluded.gst_registered, gst_number = excluded.gst_number,
        gst_rate = coalesce(sales_set_gst.gst_rate, s.gst_rate), updated_by = excluded.updated_by;
end;
$$;

-- ---------------------------------------------------------------------
-- 4. The price list: an item can be left out of GST
-- ---------------------------------------------------------------------

-- From 20261211000003, with gst_exempt (an edit without it keeps the item's).
create or replace function public.sales_save_item(venue_id uuid, item_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(sales_save_item.details, '{}');
  v_venue uuid := sales_save_item.venue_id;
  v_name text := regexp_replace(trim(coalesce(d ->> 'name', '')), '\s+', ' ', 'g');
  v_category text := nullif(regexp_replace(trim(coalesce(d ->> 'category', '')), '\s+', ' ', 'g'), '');
  v_price_text text := nullif(trim(coalesce(d ->> 'price', '')), '');
  v_price int;
  v_active boolean := coalesce((d ->> 'is_active')::boolean, true);
  v_exempt boolean := case when d ? 'gst_exempt' then d ->> 'gst_exempt' = 'true' end;
  v_id uuid;
begin
  if not public.has_venue_permission(v_venue, 'sales.manage') then
    raise exception 'Only those with Sales management can change the price list.';
  end if;
  if sales_save_item.item_id is not null
     and not exists (select 1 from public.sales_items i where i.id = sales_save_item.item_id and i.venue_id = v_venue) then
    raise exception 'This item isn''t there any more.';
  end if;
  if char_length(v_name) not between 2 and 80 then
    raise exception 'Give the item a name (2 to 80 characters).';
  end if;
  if char_length(v_category) > 40 then
    raise exception 'Keep the category under 40 characters.';
  end if;
  if v_price_text is null or v_price_text !~ '^\d{1,8}$' then
    raise exception 'Enter the price in whole Ngultrum.';
  end if;
  v_price := v_price_text::int;
  if v_price not between 1 and 10000000 then
    raise exception 'Enter a price from Nu. 1.';
  end if;
  if exists (select 1 from public.sales_items i
             where i.venue_id = v_venue and lower(i.name) = lower(v_name)
               and i.id is distinct from sales_save_item.item_id) then
    raise exception 'There is already an item called %.', v_name;
  end if;

  if sales_save_item.item_id is null then
    insert into public.sales_items (venue_id, name, category, price, is_active, gst_exempt, created_by, updated_by)
    values (v_venue, v_name, v_category, v_price, v_active, coalesce(v_exempt, false), (select auth.uid()), (select auth.uid()))
    returning id into v_id;
    return v_id;
  end if;
  update public.sales_items i
     set name = v_name, category = v_category, price = v_price, is_active = v_active,
         gst_exempt = coalesce(v_exempt, i.gst_exempt), updated_by = (select auth.uid())
   where i.id = sales_save_item.item_id;
  return sales_save_item.item_id;
end;
$$;

-- ---------------------------------------------------------------------
-- 5. Selling with GST
-- ---------------------------------------------------------------------

-- A sale at [venue_id] in the caller's open shift, from [details]:
--   lines           [{item_id, quantity}] from the price list (its price and
--                   GST), or [{name, price, quantity, gst_exempt}] for
--                   something not on it
--   discount        Ngultrum off the whole sale (0 for none)
--   method          cash, mbob, bank, other or credit (needs the customer)
--   reference       e.g. the mBoB journal number; a note on credit
--   customer_name, customer_phone, member_id: who bought it
--   expected_total  what the app showed: refused when the database's differs
-- GST is added when the organisation charges it. Records its payment (the
-- venue's next receipt number). The sale's id. Otherwise as in 20261213000001.
create or replace function public.sales_record_sale(venue_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(sales_record_sale.details, '{}');
  v_venue uuid := sales_record_sale.venue_id;
  v_me uuid := (select auth.uid());
  v_shift uuid;
  v_lines jsonb := d -> 'lines';
  v_line jsonb;
  v_item public.sales_items;
  v_name text;
  v_price int;
  v_qty int;
  v_exempt boolean;
  v_subtotal bigint := 0;
  v_taxable bigint := 0;
  v_discount_text text := nullif(trim(coalesce(d ->> 'discount', '')), '');
  v_discount int := 0;
  v_gst_on boolean;
  v_gst_number text;
  v_gst_rate int;
  v_rate int := 0;
  v_gst int := 0;
  v_total bigint;
  v_expected_text text := nullif(trim(coalesce(d ->> 'expected_total', '')), '');
  v_method text := coalesce(nullif(d ->> 'method', ''), 'cash');
  v_reference text := nullif(trim(coalesce(d ->> 'reference', '')), '');
  v_customer text := nullif(regexp_replace(trim(coalesce(d ->> 'customer_name', '')), '\s+', ' ', 'g'), '');
  v_member_text text := nullif(trim(coalesce(d ->> 'member_id', '')), '');
  v_member uuid;
  v_phone text := nullif(regexp_replace(coalesce(d ->> 'customer_phone', ''), '[\s()-]', '', 'g'), '');
  v_sale uuid := gen_random_uuid();
  v_payment uuid;
  v_receipt int;
  v_rows jsonb := '[]';
begin
  if not public.has_venue_permission(v_venue, 'sales.counter') then
    raise exception 'Your role here doesn''t include the sales counter.';
  end if;
  select s.id into v_shift from public.sales_shifts s
   where s.venue_id = v_venue and s.opened_by = v_me and s.closed_at is null;
  if v_shift is null then
    raise exception 'Open your cash drawer first.';
  end if;
  if v_lines is null or jsonb_typeof(v_lines) <> 'array' or jsonb_array_length(v_lines) = 0 then
    raise exception 'Add something to the sale.';
  end if;
  if jsonb_array_length(v_lines) > 50 then
    raise exception 'One sale takes up to 50 lines.';
  end if;

  for v_line in select * from jsonb_array_elements(v_lines) loop
    if coalesce(v_line ->> 'quantity', '') !~ '^\d{1,4}$' or (v_line ->> 'quantity')::int not between 1 and 1000 then
      raise exception 'Each line needs a quantity from 1 to 1000.';
    end if;
    v_qty := (v_line ->> 'quantity')::int;
    if nullif(v_line ->> 'item_id', '') is not null then
      select * into v_item from public.sales_items i
       where i.id = (v_line ->> 'item_id')::uuid and i.venue_id = v_venue and i.is_active;
      if v_item.id is null then
        raise exception 'An item in the sale is no longer on the price list.';
      end if;
      v_name := v_item.name;
      v_price := v_item.price;
      v_exempt := v_item.gst_exempt;
    else
      v_name := regexp_replace(trim(coalesce(v_line ->> 'name', '')), '\s+', ' ', 'g');
      if char_length(v_name) not between 1 and 80 then
        raise exception 'Name what is being sold (up to 80 characters).';
      end if;
      if coalesce(v_line ->> 'price', '') !~ '^\d{1,8}$' or (v_line ->> 'price')::int not between 1 and 10000000 then
        raise exception 'Enter a price from Nu. 1 for %.', v_name;
      end if;
      v_price := (v_line ->> 'price')::int;
      v_exempt := coalesce(v_line ->> 'gst_exempt', '') = 'true';
    end if;
    v_subtotal := v_subtotal + v_price::bigint * v_qty;
    if not v_exempt then
      v_taxable := v_taxable + v_price::bigint * v_qty;
    end if;
    v_rows := v_rows || jsonb_build_object('item_id', v_line ->> 'item_id', 'name', v_name, 'price', v_price,
                                           'quantity', v_qty, 'gst_exempt', v_exempt);
  end loop;

  if v_discount_text is not null then
    if v_discount_text !~ '^\d{1,8}$' then
      raise exception 'Enter the discount in whole Ngultrum.';
    end if;
    v_discount := v_discount_text::int;
  end if;
  if v_discount >= v_subtotal then
    raise exception 'A discount can''t take the whole price.';
  end if;

  -- GST, when the organisation charges it.
  select s.gst_registered, s.gst_number, s.gst_rate into v_gst_on, v_gst_number, v_gst_rate
  from public.sales_settings s
  join public.venues v on v.organisation_id = s.organisation_id
  where v.id = v_venue;
  if coalesce(v_gst_on, false) then
    v_rate := v_gst_rate;
    v_gst := public.sales_gst_of(v_subtotal, v_taxable, v_discount, v_rate);
  else
    v_gst_number := null;
  end if;
  v_total := v_subtotal - v_discount + v_gst;

  if v_total > 10000000 then
    raise exception 'That is more than one sale can take (Nu. 1,00,00,000).';
  end if;
  if v_expected_text is not null and (v_expected_text !~ '^\d{1,9}$' or v_expected_text::bigint <> v_total) then
    raise exception 'The price list or GST has just changed: this sale now comes to Nu. %. Check the ticket and charge again.', v_total;
  end if;
  if v_method not in ('cash', 'mbob', 'bank', 'other', 'credit') then
    raise exception 'Choose how they paid.';
  end if;
  if char_length(v_reference) > 100 then
    raise exception 'Keep the reference under 100 characters.';
  end if;

  -- The member's own name and phone; otherwise what was typed.
  if v_member_text is not null then
    if v_member_text !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
      raise exception 'Choose the member again.';
    end if;
    select m.id, m.full_name, m.phone into v_member, v_customer, v_phone
    from public.gym_members m
    where m.id = v_member_text::uuid and m.venue_id = any (public.organisation_branches(v_venue));
    if v_member is null then
      raise exception 'That member isn''t one of this organisation''s.';
    end if;
  elsif v_phone is not null then
    -- A Bhutan number typed without its country code.
    if v_phone ~ '^[0-9]{8}$' then
      v_phone := '+975' || v_phone;
    elsif v_phone ~ '^975[0-9]{8}$' then
      v_phone := '+' || v_phone;
    end if;
    if v_phone !~ '^\+[0-9]{8,15}$' then
      raise exception 'Enter the customer''s phone number, e.g. 17123456.';
    end if;
  end if;
  if char_length(v_customer) > 100 then
    raise exception 'Keep the customer''s name under 100 characters.';
  end if;
  -- Whoever owes it must be known.
  if v_method = 'credit' and v_customer is null then
    raise exception 'A sale on credit needs the customer: choose the member, or type their name.';
  end if;

  insert into public.payments (venue_id, module_key, reference_id, amount, method, reference, recorded_by, payer_name)
  values (v_venue, 'sales_counter', v_sale, v_total::int, v_method, v_reference, v_me, v_customer)
  returning id, receipt_no into v_payment, v_receipt;

  insert into public.sales (id, venue_id, shift_id, payment_id, receipt_no, customer_name, member_id, customer_phone,
                            subtotal, discount, gst, gst_rate, gst_number, total, method, reference, sold_by)
  values (v_sale, v_venue, v_shift, v_payment, v_receipt, v_customer, v_member, v_phone,
          v_subtotal::int, v_discount, v_gst, v_rate, v_gst_number, v_total::int, v_method, v_reference, v_me);

  insert into public.sale_lines (sale_id, item_id, name, unit_price, quantity, line_total, gst_exempt)
  select v_sale, nullif(r ->> 'item_id', '')::uuid, r ->> 'name', (r ->> 'price')::int, (r ->> 'quantity')::int,
         (r ->> 'price')::int * (r ->> 'quantity')::int, (r ->> 'gst_exempt')::boolean
  from jsonb_array_elements(v_rows) r;

  return v_sale;
end;
$$;

revoke execute on function public.sales_gst(uuid), public.sales_set_gst(uuid, boolean, text, int),
  public.sales_save_item(uuid, uuid, jsonb), public.sales_record_sale(uuid, jsonb) from public, anon;
grant execute on function public.sales_gst(uuid), public.sales_set_gst(uuid, boolean, text, int),
  public.sales_save_item(uuid, uuid, jsonb), public.sales_record_sale(uuid, jsonb) to authenticated;
grant execute on function public.sales_gst_of(bigint, bigint, bigint, int) to authenticated;
