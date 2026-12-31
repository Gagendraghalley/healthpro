-- =====================================================================
-- A counter sale's discount given as a percentage keeps it, for its receipt:
--   * sales.discount_percent (1 to 99), null for one given as an amount.
--     sales.discount is still what came off, in Ngultrum.
--   * sales_record_sale's details take discount_percent, and work the amount
--     out from the subtotal, rounded to the nearest.
-- Otherwise as in 20261231000003. Safe to re-run.
-- =====================================================================

alter table public.sales add column if not exists discount_percent int
  constraint sales_discount_percent_valid check (discount_percent between 1 and 99);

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
                            due_on, paid_now, paid_now_method, paid_now_reference, paid_now_payment_id, paid_parts, discount_percent)
  values (v_sale, v_venue, v_shift, v_payment, v_receipt, v_customer, v_member, v_phone,
          v_subtotal::int, v_discount, v_gst, v_rate, v_gst_number, v_total::int, v_method, v_reference, v_me,
          (v_terms ->> 'due_on')::date, v_now,
          case when v_now > 0 then v_parts -> 0 ->> 'method' end, case when v_now > 0 then v_parts -> 0 ->> 'reference' end,
          v_now_payment, v_parts, case when v_discount > 0 then v_percent end);

  insert into public.sale_lines (sale_id, item_id, name, unit_price, quantity, line_total, gst_exempt)
  select v_sale, nullif(r ->> 'item_id', '')::uuid, r ->> 'name', (r ->> 'price')::int, (r ->> 'quantity')::int,
         (r ->> 'price')::int * (r ->> 'quantity')::int, (r ->> 'gst_exempt')::boolean
  from jsonb_array_elements(v_rows) r;

  return v_sale;
end;
$$;
