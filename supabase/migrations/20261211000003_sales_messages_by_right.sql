-- =====================================================================
-- Sales & counter's refusals name the right, not a role (as
-- 20261211000002_roles_by_permission.sql): changing the price list and
-- voiding a sale need Sales management (sales.manage), which any role can
-- be given, not "the owner and managers". What they check is unchanged.
-- Safe to re-run.
-- =====================================================================

-- From 20261210000001_sales_counter.sql; the words follow the right.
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
    insert into public.sales_items (venue_id, name, category, price, is_active, created_by, updated_by)
    values (v_venue, v_name, v_category, v_price, v_active, (select auth.uid()), (select auth.uid()))
    returning id into v_id;
    return v_id;
  end if;
  update public.sales_items i
     set name = v_name, category = v_category, price = v_price, is_active = v_active, updated_by = (select auth.uid())
   where i.id = sales_save_item.item_id;
  return sales_save_item.item_id;
end;
$$;

-- From 20261210000001_sales_counter.sql: voids [sale_id] (Sales
-- management), with [reason]: it stays in the history, its payment marked
-- refunded, and it leaves the totals.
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
  update public.payments p set status = 'refunded' where p.id = v_sale.payment_id;
end;
$$;
