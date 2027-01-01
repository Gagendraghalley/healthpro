-- Counter prices with GST in them, if the owner wants it (off until turned on in
-- Sales & counter -> GST -> GST settings, and only while GST is on).
--   * sales_settings.gst_included; sales_set_gst(..., included) (null keeps it);
--     sales_gst says it. The prices in Items & stock are not changed by it.
--   * On: the customer pays the price shown, and the GST is its tax fraction,
--     rate / (100 + rate), of the taxable part after the discount
--     (sales_gst_in; the app's gstInPrice() is the same). Off: added on top, as before.
--   * sales.gst_included: how this sale was priced. total = subtotal - discount,
--     plus the GST only when it isn't in them. Sales already made keep theirs.
--   * sales_gst_lines (20270101000006) and office_stock (20261231000014) leave
--     that GST out of what was sold. sales_record_sale is from 20261231000005.
-- Safe to re-run.

alter table public.sales_settings add column if not exists gst_included boolean not null default false;
alter table public.sales add column if not exists gst_included boolean not null default false;
alter table public.sales drop constraint if exists sales_total_adds_up;
alter table public.sales add constraint sales_total_adds_up check (total = subtotal - discount + case when gst_included then 0 else gst end);
alter table public.sales drop constraint if exists sales_gst_included_valid;
alter table public.sales add constraint sales_gst_included_valid check (not gst_included or gst_rate > 0);

-- The GST inside a sale of [subtotal], [taxable] of it not exempt, with
-- [discount] off the whole sale, at [rate]%: to the nearest Ngultrum, half up.
create or replace function public.sales_gst_in(subtotal bigint, taxable bigint, discount bigint, rate int)
returns int
language sql
immutable
set search_path = ''
as $$
  select case
           when sales_gst_in.rate <= 0 or sales_gst_in.taxable <= 0 or sales_gst_in.subtotal <= 0
                or sales_gst_in.discount >= sales_gst_in.subtotal then 0
           else round(sales_gst_in.taxable::numeric * (sales_gst_in.subtotal - sales_gst_in.discount) * sales_gst_in.rate
                      / ((100 + sales_gst_in.rate) * sales_gst_in.subtotal))::int
         end
$$;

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
  v_included boolean;
begin
  if not (public.has_venue_permission(sales_gst.venue_id, 'sales.counter')
          or public.has_venue_permission(sales_gst.venue_id, 'sales.manage')) then
    raise exception 'Your role here doesn''t include the sales counter.';
  end if;
  select s.gst_registered, s.gst_number, s.gst_rate, s.gst_memberships, s.gst_included into v_on, v_number, v_rate, v_memberships, v_included
  from public.sales_settings s
  join public.venues v on v.organisation_id = s.organisation_id
  where v.id = sales_gst.venue_id;
  return jsonb_build_object(
    'registered', coalesce(v_on, false),
    'gst_number', v_number,
    'gst_rate', coalesce(v_rate, 5),
    'rate', case when coalesce(v_on, false) then v_rate else 0 end,
    'memberships', coalesce(v_memberships, false),
    'included', coalesce(v_included, false));
end;
$$;

drop function if exists public.sales_set_gst(uuid, boolean, text, int, boolean);
create or replace function public.sales_set_gst(venue_id uuid, registered boolean, gst_number text default null,
                                                gst_rate int default null, memberships boolean default null, included boolean default null)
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
  insert into public.sales_settings as s (organisation_id, gst_registered, gst_number, gst_rate, gst_memberships, gst_included, updated_by)
  values (v_org, v_on, v_number, coalesce(sales_set_gst.gst_rate, 5), coalesce(sales_set_gst.memberships, false), coalesce(sales_set_gst.included, false), (select auth.uid()))
  on conflict (organisation_id) do update
    set gst_registered = excluded.gst_registered, gst_number = excluded.gst_number,
        gst_rate = coalesce(sales_set_gst.gst_rate, s.gst_rate),
        gst_memberships = coalesce(sales_set_gst.memberships, s.gst_memberships),
        gst_included = coalesce(sales_set_gst.included, s.gst_included), updated_by = excluded.updated_by;
end;
$$;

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
  v_percent_text text := nullif(trim(coalesce(d ->> 'discount_percent', '')), '');
  v_percent int;
  v_gst_on boolean;
  v_gst_number text;
  v_gst_rate int;
  v_included boolean;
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
  v_terms jsonb;
  v_now int := 0;
  v_now_payment uuid;
  v_part jsonb;
  v_part_id uuid;
  v_parts jsonb := '[]';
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
  if v_percent_text is not null and v_percent_text <> '0' then
    if v_percent_text !~ '^\d{1,2}$' then
      raise exception 'Enter the discount as 1 to 99 percent.';
    end if;
    v_percent := v_percent_text::int;
    v_discount := round(v_subtotal * v_percent / 100.0)::int;
  end if;
  if v_discount >= v_subtotal then
    raise exception 'A discount can''t take the whole price.';
  end if;

  -- GST, when the organisation charges it.
  select s.gst_registered, s.gst_number, s.gst_rate, s.gst_included into v_gst_on, v_gst_number, v_gst_rate, v_included
  from public.sales_settings s
  join public.venues v on v.organisation_id = s.organisation_id
  where v.id = v_venue;
  if coalesce(v_gst_on, false) then
    v_rate := v_gst_rate;
    v_gst := case when v_included then public.sales_gst_in(v_subtotal, v_taxable, v_discount, v_rate)
                  else public.sales_gst_of(v_subtotal, v_taxable, v_discount, v_rate) end;
  else
    v_included := false;
    v_gst_number := null;
  end if;
  v_total := v_subtotal - v_discount + case when v_included then 0 else v_gst end;

  if v_total > 10000000 then
    raise exception 'That is more than one sale can take (Nu. 1,00,00,000).';
  end if;
  if v_expected_text is not null and (v_expected_text !~ '^\d{1,9}$' or v_expected_text::bigint <> v_total) then
    raise exception 'The price list or GST has just changed: this sale now comes to Nu. %. Check the ticket and charge again.', v_total;
  end if;
  if v_method not in ('cash', 'mbob', 'bank', 'other', 'credit', 'split') then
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
  v_terms := public.payment_terms(v_total::int, v_method, d -> 'credit');
  v_method := v_terms ->> 'method';
  v_reference := coalesce(v_terms ->> 'reference', v_reference);
  v_now := (v_terms ->> 'paid_now')::int;
  -- A split with some left is on credit too.
  if v_method = 'credit' and v_customer is null then
    raise exception 'A sale on credit needs the customer: choose the member, or type their name.';
  end if;

  -- A split: each part paid now is a payment of its own. The sale's payment
  -- is the one on credit, or else the largest.
  for v_part in select * from jsonb_array_elements(v_terms -> 'paid') loop
    insert into public.payments (venue_id, module_key, reference_id, amount, method, reference, recorded_by, payer_name)
    values (v_venue, 'sales_counter', v_sale, (v_part ->> 'amount')::int, v_part ->> 'method', v_part ->> 'reference', v_me, v_customer)
    returning id into v_part_id;
    v_now_payment := coalesce(v_now_payment, v_part_id);
    v_parts := v_parts || (v_part || jsonb_build_object('payment_id', v_part_id));
  end loop;
  if v_method = 'split' then
    v_payment := v_now_payment;
    select p.receipt_no into v_receipt from public.payments p where p.id = v_payment;
    v_method := v_parts -> 0 ->> 'method';
    v_reference := null;
    v_now := 0;
    v_now_payment := null;
  else
    insert into public.payments (venue_id, module_key, reference_id, amount, method, reference, recorded_by, payer_name, due_on)
    values (v_venue, 'sales_counter', v_sale, v_total::int - v_now, v_method, v_reference, v_me, v_customer, (v_terms ->> 'due_on')::date)
    returning id, receipt_no into v_payment, v_receipt;
  end if;

  insert into public.sales (id, venue_id, shift_id, payment_id, receipt_no, customer_name, member_id, customer_phone,
                            subtotal, discount, gst, gst_rate, gst_number, total, method, reference, sold_by,
                            due_on, paid_now, paid_now_method, paid_now_reference, paid_now_payment_id, paid_parts, discount_percent, gst_included)
  values (v_sale, v_venue, v_shift, v_payment, v_receipt, v_customer, v_member, v_phone,
          v_subtotal::int, v_discount, v_gst, v_rate, v_gst_number, v_total::int, v_method, v_reference, v_me,
          (v_terms ->> 'due_on')::date, v_now,
          case when v_now > 0 then v_parts -> 0 ->> 'method' end, case when v_now > 0 then v_parts -> 0 ->> 'reference' end,
          v_now_payment, v_parts, case when v_discount > 0 then v_percent end, v_included);

  insert into public.sale_lines (sale_id, item_id, name, unit_price, quantity, line_total, gst_exempt)
  select v_sale, nullif(r ->> 'item_id', '')::uuid, r ->> 'name', (r ->> 'price')::int, (r ->> 'quantity')::int,
         (r ->> 'price')::int * (r ->> 'quantity')::int, (r ->> 'gst_exempt')::boolean
  from jsonb_array_elements(v_rows) r;

  return v_sale;
end;
$$;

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
      select s.*, b.name as place, s.status = 'voided' as is_void, (s.total - s.gst)::bigint as net,
             case when s.gst_rate = 0 then 0
                  else (select coalesce(sum(l.line_total) filter (where not l.gst_exempt), 0) from public.sale_lines l where l.sale_id = s.id) end as with_gst
      from public.sales s join branches b on b.id = s.venue_id
      where s.created_at >= (sales_gst_lines.from_on::timestamp at time zone 'Asia/Thimphu')
        and s.created_at < ((sales_gst_lines.to_on + 1)::timestamp at time zone 'Asia/Thimphu')
    ), split as (
      -- The discount comes off both parts in proportion, as sales_gst_of has it.
      select f.*, round(f.with_gst::numeric * (f.subtotal - f.discount) / f.subtotal)::bigint - case when f.gst_included then f.gst else 0 end as part from found f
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

create or replace function public.office_stock(venue_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_all boolean := public.has_permission_in_organisation(office_stock.venue_id, 'office.assets');
  v_org uuid := case when not v_all and public.has_venue_permission(office_stock.venue_id, 'sales.stock')
    then (select v.organisation_id from public.venues v where v.id = office_stock.venue_id)
    else public.office_check(office_stock.venue_id, 'office.assets') end;
  v_month date := date_trunc('month', public.bhutan_today())::date;
begin
  return jsonb_build_object(
    'items', coalesce((
      select jsonb_agg(to_jsonb(i) || jsonb_build_object('price', p.price, 'sold', coalesce(s.sold, 0), 'cost_sold', coalesce(s.cost, 0),
                                                         'takings', coalesce(t.takings, 0)) order by lower(i.name))
      from public.office_stock_items i
      left join public.sales_items p on p.id = i.sales_item_id
      left join lateral (select -sum(m.change) as sold, -sum(m.value) as cost from public.office_stock_moves m
                         where m.item_id = i.id and m.kind in ('sale', 'sale_void') and m.on_day >= v_month) s on true
      left join lateral (select sum(case when x.gst_included and not l.gst_exempt then round(l.line_total * 100.0 / (100 + x.gst_rate))::bigint
                                      else l.line_total end) as takings
                         from (select distinct m.sale_id from public.office_stock_moves m
                               where m.item_id = i.id and m.kind = 'sale' and m.on_day >= v_month) m
                         join public.sales x on x.id = m.sale_id and x.status = 'completed'
                         join public.sale_lines l on l.sale_id = x.id and l.item_id = i.sales_item_id) t on true
      where i.organisation_id = v_org
        and (v_all or (i.sales_item_id is not null and public.has_venue_permission(i.venue_id, 'sales.stock')))), '[]'::jsonb),
    'price_list', coalesce((
      select jsonb_agg(jsonb_build_object('id', p.id, 'venue_id', p.venue_id, 'name', p.name, 'price', p.price) order by lower(p.name))
      from public.sales_items p join public.venues v on v.id = p.venue_id
      where v.organisation_id = v_org and (v_all or public.has_venue_permission(v.id, 'sales.stock'))
        and not exists (select 1 from public.office_stock_items i where i.sales_item_id = p.id)), '[]'::jsonb));
end;
$$;

revoke all on function public.sales_gst(uuid), public.sales_set_gst(uuid, boolean, text, int, boolean, boolean),
  public.sales_gst_in(bigint, bigint, bigint, int), public.sales_record_sale(uuid, jsonb), public.sales_gst_lines(uuid, date, date),
  public.office_stock(uuid) from public, anon;
grant execute on function public.sales_gst(uuid), public.sales_set_gst(uuid, boolean, text, int, boolean, boolean),
  public.sales_gst_in(bigint, bigint, bigint, int), public.sales_record_sale(uuid, jsonb), public.sales_gst_lines(uuid, date, date),
  public.office_stock(uuid) to authenticated;
