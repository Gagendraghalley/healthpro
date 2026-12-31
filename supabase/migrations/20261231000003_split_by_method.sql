-- =====================================================================
-- A split payment by method: Nu. 1,500 as 100 by bank transfer and 1,400 in
-- cash, with nothing owed; or any of the ways, and what is left on credit.
--   * method 'split' with credit {paid: [{method, amount, reference}...],
--     due_on}, for gym_renew_member, gym_register_member (in details) and
--     sales_record_sale (in details). due_on only when something is left.
--     payment_terms() checks it. 'credit' with paid_now is taken as before.
--   * Each part is a payment and a receipt of its own, by its method; what
--     is left is the one on credit. 'split' itself is never a payment's
--     method.
--   * A counter sale stays one sale: sales.paid_parts holds every part paid
--     when it was sold, with its payment. Its method is credit when some is
--     left, or else the largest part's.
--   * A package receipt lists every other part (other_parts).
-- Otherwise as in 20261231000001. Safe to re-run.
-- =====================================================================

alter table public.sales add column if not exists paid_parts jsonb not null default '[]';
update public.sales s
   set paid_parts = jsonb_build_array(jsonb_build_object('method', s.paid_now_method, 'amount', s.paid_now,
                                                         'reference', s.paid_now_reference, 'payment_id', s.paid_now_payment_id))
 where s.paid_now > 0 and s.paid_parts = '[]';

-- How [total] is paid, checked: {method, reference, paid_now, due_on, paid:
-- [{method, amount, reference}], the largest first}. The method is 'split'
-- when the parts come to the total, 'credit' when some is left, and the
-- part's own when there is only one and it is all of it.
create or replace function public.payment_terms(total int, method text, terms jsonb)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  v_given jsonb := terms -> 'paid';
  v_terms jsonb;
  v_part jsonb;
  v_paid jsonb := '[]';
  v_sum bigint := 0;
begin
  if payment_terms.method = 'credit' and jsonb_typeof(v_given) is distinct from 'array' then
    v_terms := public.credit_terms(total, terms);
    return jsonb_build_object('method', 'credit', 'due_on', v_terms ->> 'due_on', 'paid_now', v_terms -> 'paid_now',
      'paid', case when (v_terms ->> 'paid_now')::int > 0 then jsonb_build_array(jsonb_build_object(
        'method', v_terms ->> 'paid_now_method', 'amount', v_terms -> 'paid_now', 'reference', v_terms ->> 'paid_now_reference'))
        else '[]'::jsonb end);
  end if;
  if payment_terms.method not in ('credit', 'split') then
    return jsonb_build_object('method', payment_terms.method, 'paid_now', 0, 'paid', v_paid);
  end if;
  if jsonb_typeof(v_given) is distinct from 'array' or jsonb_array_length(v_given) not between 1 and 5 then
    raise exception 'Enter how much is paid by each method.';
  end if;
  for v_part in select * from jsonb_array_elements(v_given) loop
    if coalesce(v_part ->> 'amount', '') !~ '^\d{1,8}$' or (v_part ->> 'amount')::int < 1 then
      raise exception 'Enter each part of the payment in whole Ngultrum.';
    end if;
    if coalesce(v_part ->> 'method', '') not in ('cash', 'bank', 'other') then
      raise exception 'Choose how each part is paid.';
    end if;
    if char_length(v_part ->> 'reference') > 100 then
      raise exception 'Keep the reference under 100 characters.';
    end if;
    v_sum := v_sum + (v_part ->> 'amount')::int;
    v_paid := v_paid || jsonb_build_object('method', v_part ->> 'method', 'amount', (v_part ->> 'amount')::int,
                                           'reference', nullif(trim(coalesce(v_part ->> 'reference', '')), ''));
  end loop;
  if v_sum > total then
    raise exception 'The parts come to Nu. %, more than the total of Nu. %.', v_sum, total;
  end if;
  select jsonb_agg(p order by (p ->> 'amount')::int desc) into v_paid from jsonb_array_elements(v_paid) p;
  if v_sum = total and jsonb_array_length(v_paid) = 1 then
    return jsonb_build_object('method', v_paid -> 0 ->> 'method', 'reference', v_paid -> 0 ->> 'reference', 'paid_now', 0, 'paid', '[]'::jsonb);
  elsif v_sum = total then
    return jsonb_build_object('method', 'split', 'paid_now', v_sum, 'paid', v_paid);
  end if;
  return jsonb_build_object('method', 'credit', 'paid_now', v_sum, 'paid', v_paid,
                            'due_on', public.credit_terms(total, jsonb_build_object('due_on', terms ->> 'due_on')) ->> 'due_on');
end;
$$;
revoke execute on function public.payment_terms(int, text, jsonb) from public, anon, authenticated;

create or replace function public.gym_add_membership(member public.gym_members, plan_id uuid, months integer, start date, amount integer, method text, reference text, discount jsonb default null::jsonb, at_venue uuid default null, credit jsonb default null)
returns jsonb
language plpgsql
set search_path = ''
as $$
#variable_conflict use_column
declare
  p_member public.gym_members := gym_add_membership.member;
  p_months int := gym_add_membership.months;
  p_start date := gym_add_membership.start;
  p_amount int := gym_add_membership.amount;
  p_method text := gym_add_membership.method;
  p_reference text := nullif(trim(gym_add_membership.reference), '');
  v_reason text := nullif(trim(coalesce(gym_add_membership.discount ->> 'reason', '')), '');
  v_offer public.gym_offers;
  v_plan public.gym_plans;
  v_list int;
  v_end date;
  v_status text;
  v_sub uuid;
  v_payment uuid;
  v_at uuid;
  v_terms jsonb;
  v_part jsonb;
  v_part_id uuid;
begin
  v_at := coalesce(gym_add_membership.at_venue, p_member.venue_id);
  if not (v_at = any(public.organisation_branches(p_member.venue_id))) then
    raise exception 'This member belongs to another organisation.';
  end if;
  if not public.has_venue_permission(v_at, 'gym.payments') then
    raise exception 'Your role here can register members but not sell them a package.';
  end if;
  select * into v_plan from public.gym_plans pl where pl.id = gym_add_membership.plan_id and pl.venue_id = any(public.organisation_branches(p_member.venue_id));
  if not found or not v_plan.is_active then
    raise exception 'Choose one of the gym''s packages.';
  end if;
  if p_months is null or p_months not between 1 and 24 then
    raise exception 'Choose how many months (1 to 24).';
  end if;
  if p_amount is null or p_amount < 0 or p_amount > 1000000 then
    raise exception 'Enter the amount received.';
  end if;
  if p_amount > 0 and (p_method is null or p_method not in ('mbob', 'cash', 'bank', 'other', 'credit', 'split')) then
    raise exception 'Choose how they paid.';
  end if;
  if p_amount > 0 then
    v_terms := public.payment_terms(p_amount, p_method, gym_add_membership.credit);
    p_method := v_terms ->> 'method';
    p_reference := coalesce(v_terms ->> 'reference', p_reference);
  end if;
  if nullif(gym_add_membership.discount ->> 'offer_id', '') is not null then
    select * into v_offer from public.gym_offers o
    where o.id = (gym_add_membership.discount ->> 'offer_id')::uuid and o.venue_id = any(public.organisation_branches(p_member.venue_id));
    if not found or not v_offer.is_active then
      raise exception 'That offer isn''t available any more. Choose another, or none.';
    end if;
  end if;
  if char_length(v_reason) > 200 then
    raise exception 'Keep the reason for the discount under 200 characters.';
  end if;
  v_list := public.gym_package_price(v_plan, p_months);
  if p_amount >= v_list then
    v_offer := null;
    v_reason := null;
  end if;
  v_end := (p_start + make_interval(months => p_months))::date;
  v_status := case when v_end < public.bhutan_today() then 'expired' else 'active' end;

  insert into public.gym_subscriptions (venue_id, gym_member_id, plan_id, plan_name, duration_days, price, status,
                                        start_date, end_date, activated_at, activated_by, list_price, offer_id, offer_name,
                                        discount_reason)
  values (p_member.venue_id, p_member.id, v_plan.id, v_plan.name, v_end - p_start + 1, p_amount, v_status,
          p_start, v_end, now(), (select auth.uid()), v_list, v_offer.id, v_offer.name, v_reason)
  returning gym_subscriptions.id into v_sub;

  if p_amount > 0 then
    -- A split: each part paid now is a payment (and receipt) of its own. The
    -- package points to the one on credit, or else to the largest.
    for v_part in select * from jsonb_array_elements(v_terms -> 'paid') loop
      insert into public.payments (venue_id, module_key, reference_id, amount, method, reference, recorded_by, payer_name)
      values (v_at, 'gym_membership', v_sub, (v_part ->> 'amount')::int, v_part ->> 'method', v_part ->> 'reference',
              (select auth.uid()), p_member.full_name)
      returning payments.id into v_part_id;
      v_payment := coalesce(v_payment, v_part_id);
    end loop;
    if p_method <> 'split' then
      insert into public.payments (venue_id, module_key, reference_id, amount, method, reference, recorded_by, payer_name, due_on)
      values (v_at, 'gym_membership', v_sub, p_amount - (v_terms ->> 'paid_now')::int, p_method, p_reference, (select auth.uid()),
              p_member.full_name, (v_terms ->> 'due_on')::date)
      returning payments.id into v_payment;
    end if;
    update public.gym_subscriptions s set payment_id = v_payment where s.id = v_sub;
  end if;

  return jsonb_build_object('subscription_id', v_sub, 'start_date', p_start, 'end_date', v_end, 'status', v_status,
                            'payment_id', v_payment);
end;
$$;

create or replace function public.gym_renew_member(gym_member_id uuid, plan_id uuid, months integer, amount integer, method text default null::text, reference text default null::text, discount jsonb default null::jsonb, at_venue uuid default null, credit jsonb default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_member public.gym_members;
  v_last_end date;
  v_today date := public.bhutan_today();
  v_membership jsonb;
  v_user uuid;
  v_gym text;
  v_plan text;
  v_start date;
  v_runs text;
  v_reference text := nullif(trim(coalesce(gym_renew_member.reference, '')), '');
  v_pay public.payments;
begin
  select * into v_member from public.gym_members g where g.id = gym_renew_member.gym_member_id;
  if not found then
    raise exception 'This member is no longer registered.';
  end if;
  -- Serialises renewals of the same member.
  perform 1 from public.gym_members g where g.id = v_member.id for update;
  select max(s.end_date) into v_last_end from public.gym_subscriptions s
  where s.gym_member_id = v_member.id and s.status = 'active';
  v_membership := public.gym_add_membership(v_member, gym_renew_member.plan_id, gym_renew_member.months,
                                            greatest(v_today, coalesce(v_last_end, v_today)), gym_renew_member.amount,
                                            gym_renew_member.method, gym_renew_member.reference,
                                            gym_renew_member.discount, gym_renew_member.at_venue, gym_renew_member.credit);

  -- They're told, if they have an account.
  select p.user_id into v_user from public.people p where p.id = v_member.person_id;
  if v_user is not null then
    select v.name into v_gym from public.venues v where v.id = coalesce(gym_renew_member.at_venue, v_member.venue_id);
    select s.plan_name into v_plan from public.gym_subscriptions s
    where s.id = (v_membership ->> 'subscription_id')::uuid;
    v_start := (v_membership ->> 'start_date')::date;
    v_runs := v_plan
              || case when v_start > v_today then ' runs from ' || to_char(v_start, 'FMDD Mon YYYY') || ' until '
                      else ' runs until ' end
              || to_char((v_membership ->> 'end_date')::date, 'FMDD Mon YYYY') || '.';
    select * into v_pay from public.payments p where p.id = (v_membership ->> 'payment_id')::uuid;
    if v_pay.method = 'credit' then
      perform public.notify(v_user, 'gym_membership',
        case when v_pay.amount < gym_renew_member.amount then 'Your package was renewed, part on credit'
             else 'Your package was renewed on credit' end,
        v_gym || case when v_pay.amount < gym_renew_member.amount
                      then ' received Nu. ' || (gym_renew_member.amount - v_pay.amount) || ' for your package. Nu. ' || v_pay.amount
                      else ' renewed your package on credit: Nu. ' || v_pay.amount end
          || ' to pay by ' || to_char(v_pay.due_on, 'FMDD Mon YYYY') || '. ' || v_runs,
        '/gyms/my');
    elsif coalesce(gym_renew_member.amount, 0) > 0 then
      perform public.notify(v_user, 'gym_membership', 'Payment confirmed',
        v_gym || ' confirmed your ' || case when gym_renew_member.method = 'cash' then 'cash payment' else 'payment' end
          || ' of Nu. ' || gym_renew_member.amount
          || case when v_reference is null then ''
                  when gym_renew_member.method in ('mbob', 'bank') then ' (JRN ' || v_reference || ')'
                  else ' (ref ' || v_reference || ')' end
          || '. ' || v_runs,
        '/gyms/my');
    else
      perform public.notify(v_user, 'gym_membership', 'Your package was renewed', v_gym || ' renewed your package. ' || v_runs,
                            '/gyms/my');
    end if;
  end if;
  return v_membership;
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
                            due_on, paid_now, paid_now_method, paid_now_reference, paid_now_payment_id, paid_parts)
  values (v_sale, v_venue, v_shift, v_payment, v_receipt, v_customer, v_member, v_phone,
          v_subtotal::int, v_discount, v_gst, v_rate, v_gst_number, v_total::int, v_method, v_reference, v_me,
          (v_terms ->> 'due_on')::date, v_now,
          case when v_now > 0 then v_parts -> 0 ->> 'method' end, case when v_now > 0 then v_parts -> 0 ->> 'reference' end,
          v_now_payment, v_parts);

  insert into public.sale_lines (sale_id, item_id, name, unit_price, quantity, line_total, gst_exempt)
  select v_sale, nullif(r ->> 'item_id', '')::uuid, r ->> 'name', (r ->> 'price')::int, (r ->> 'quantity')::int,
         (r ->> 'price')::int * (r ->> 'quantity')::int, (r ->> 'gst_exempt')::boolean
  from jsonb_array_elements(v_rows) r;

  return v_sale;
end;
$$;

create or replace function public.sales_void_sale(sale_id uuid, reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_sale public.sales;
  v_reason text := nullif(regexp_replace(trim(coalesce(sales_void_sale.reason, '')), '\s+', ' ', 'g'), '');
begin
  select * into v_sale from public.sales s where s.id = sales_void_sale.sale_id for update;
  if v_sale.id is null or not public.has_venue_permission(v_sale.venue_id, 'sales.manage') then
    raise exception 'Only those with Sales management can void a sale.';
  end if;
  if v_sale.status = 'voided' then
    raise exception 'This sale is already voided.';
  end if;
  if char_length(v_reason) not between 3 and 300 then
    raise exception 'Say why it is voided (3 to 300 characters).';
  end if;
  update public.sales s
     set status = 'voided', void_reason = v_reason, voided_by = (select auth.uid()), voided_at = now()
   where s.id = v_sale.id;
  update public.payments p set status = 'refunded' where p.id in (v_sale.payment_id, v_sale.paid_now_payment_id)
     or (p.module_key = 'sales_counter' and p.reference_id = v_sale.id);
end;
$$;

create or replace function public.sales_expected_cash(shift_id uuid)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  select s.opening_cash
         + coalesce((select sum(x.total) from public.sales x
                     where x.shift_id = s.id and x.method = 'cash' and x.paid_parts = '[]' and x.status = 'completed'), 0)::int
         + coalesce((select sum((part ->> 'amount')::int)
                     from public.sales x cross join lateral jsonb_array_elements(x.paid_parts) part
                     where x.shift_id = s.id and part ->> 'method' = 'cash' and x.status = 'completed'), 0)::int
         + coalesce((select sum(x.total - x.paid_now) from public.sales x
                     where x.credit_paid_shift_id = s.id and x.credit_paid_method = 'cash'
                       and x.status = 'completed'), 0)::int
  from public.sales_shifts s where s.id = sales_expected_cash.shift_id
$$;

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
