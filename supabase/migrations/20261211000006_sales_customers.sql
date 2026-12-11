-- =====================================================================
-- A counter sale's customer: one of the organisation's members, picked at
-- the till, or anyone with a phone number, so their receipt can be sent to
-- them on WhatsApp.
--   * sales.member_id: the member it was sold to. Their name and phone are
--     copied onto the sale (customer_name, customer_phone) by the
--     database, never taken from the app.
--   * sales.customer_phone: where the receipt goes ('+97517123456').
--   * sales_find_members(venue_id, search): for whoever sells at the
--     counter (sales.counter), a few of the organisation's members (every
--     branch's) by name, phone or card code.
--   * sales_record_sale takes member_id and customer_phone; it is
--     otherwise as in 20261210000001_sales_counter.sql.
-- Safe to re-run.
-- =====================================================================

alter table public.sales add column if not exists member_id uuid
  constraint sales_member_id_fkey references public.gym_members (id) on delete set null;
alter table public.sales add column if not exists customer_phone text;
do $$ begin
  alter table public.sales add constraint sales_customer_phone_valid check (customer_phone ~ '^\+[0-9]{8,15}$');
exception when duplicate_object then null;
end $$;
create index if not exists sales_member on public.sales (member_id) where member_id is not null;

-- Up to 8 members of [venue_id]'s organisation whose name holds [search],
-- whose card code is it, or whose phone holds its digits (3 or more), by
-- name. Nothing for fewer than 2 characters.
create or replace function public.sales_find_members(venue_id uuid, search text)
returns table (id uuid, full_name text, code text, phone text)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_venue uuid := sales_find_members.venue_id;
  v_text text := left(regexp_replace(trim(coalesce(sales_find_members.search, '')), '\s+', ' ', 'g'), 60);
  v_digits text := regexp_replace(v_text, '[\s()+-]', '', 'g');
  v_like text;
begin
  if not public.has_venue_permission(v_venue, 'sales.counter') then
    raise exception 'Your role here doesn''t include the sales counter.';
  end if;
  if char_length(v_text) < 2 then
    return;
  end if;
  v_like := '%' || replace(replace(replace(v_text, '\', '\\'), '%', '\%'), '_', '\_') || '%';
  return query
    select m.id, m.full_name, m.code, m.phone
    from public.gym_members m
    where m.venue_id = any (public.organisation_branches(v_venue))
      and (m.full_name ilike v_like
           or m.code = upper(v_text)
           or (v_digits ~ '^[0-9]{3,}$' and m.phone like '%' || v_digits || '%'))
    order by lower(m.full_name), m.id
    limit 8;
end;
$$;

-- A sale at [venue_id] in the caller's open shift, from [details]:
--   lines           [{item_id, quantity}] from the price list (its price), or
--                   [{name, price, quantity}] for something not on it
--   discount        Ngultrum off the whole sale (0 for none)
--   method          cash, mbob, bank or other
--   reference       e.g. the mBoB journal number
--   member_id       the organisation's member it is sold to: their name and
--                   phone go on the sale
--   customer_name   who bought it, if given (without a member)
--   customer_phone  their phone, for the receipt (without a member)
-- Records its payment (the venue's next receipt number). The sale's id.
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
  v_subtotal bigint := 0;
  v_discount_text text := nullif(trim(coalesce(d ->> 'discount', '')), '');
  v_discount int := 0;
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
    else
      v_name := regexp_replace(trim(coalesce(v_line ->> 'name', '')), '\s+', ' ', 'g');
      if char_length(v_name) not between 1 and 80 then
        raise exception 'Name what is being sold (up to 80 characters).';
      end if;
      if coalesce(v_line ->> 'price', '') !~ '^\d{1,8}$' or (v_line ->> 'price')::int not between 1 and 10000000 then
        raise exception 'Enter a price from Nu. 1 for %.', v_name;
      end if;
      v_price := (v_line ->> 'price')::int;
    end if;
    v_subtotal := v_subtotal + v_price::bigint * v_qty;
    v_rows := v_rows || jsonb_build_object('item_id', v_line ->> 'item_id', 'name', v_name, 'price', v_price, 'quantity', v_qty);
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
  if v_subtotal - v_discount > 10000000 then
    raise exception 'That is more than one sale can take (Nu. 1,00,00,000).';
  end if;
  if v_method not in ('cash', 'mbob', 'bank', 'other') then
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

  insert into public.payments (venue_id, module_key, reference_id, amount, method, reference, recorded_by, payer_name)
  values (v_venue, 'sales_counter', v_sale, (v_subtotal - v_discount)::int, v_method, v_reference, v_me, v_customer)
  returning id, receipt_no into v_payment, v_receipt;

  insert into public.sales (id, venue_id, shift_id, payment_id, receipt_no, customer_name, member_id, customer_phone,
                            subtotal, discount, total, method, reference, sold_by)
  values (v_sale, v_venue, v_shift, v_payment, v_receipt, v_customer, v_member, v_phone,
          v_subtotal::int, v_discount, (v_subtotal - v_discount)::int, v_method, v_reference, v_me);

  insert into public.sale_lines (sale_id, item_id, name, unit_price, quantity, line_total)
  select v_sale, nullif(r ->> 'item_id', '')::uuid, r ->> 'name', (r ->> 'price')::int, (r ->> 'quantity')::int,
         (r ->> 'price')::int * (r ->> 'quantity')::int
  from jsonb_array_elements(v_rows) r;

  return v_sale;
end;
$$;

revoke execute on function public.sales_find_members(uuid, text), public.sales_record_sale(uuid, jsonb) from public, anon;
grant execute on function public.sales_find_members(uuid, text), public.sales_record_sale(uuid, jsonb) to authenticated;
