-- =====================================================================
-- Stock on two pages: what is sold (linked to the price list) in Sales &
-- counter -> Stock, what is used up in Office -> Supplies stock. The records
-- are the same; "Running low" opens the item's own page, and a message says
-- where to look. Both functions are otherwise as in 20261231000011. Safe to
-- re-run.
-- =====================================================================

create or replace function public.gym_expense_kept_by(source text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case source
    when 'payroll' then 'This salary was paid in Office → Payroll: undo the payment there to change it.'
    when 'bank' then 'This came from the bank book: change or remove the entry there.'
    when 'health_pro' then 'This is what was paid to Health Pro for the plan: it goes only if Health Pro voids the payment.'
    when 'purchase' then 'This is a supplier''s invoice: change it in Office → Purchases.'
    when 'stock' then 'This was bought for stock: undo it on the item in Sales → Stock or Office → Supplies stock.'
  end
$$;

create or replace function public.office_stock_move(item uuid, kind text, change int, val bigint, on_day date, note text default null,
                                                    sale uuid default null, ord uuid default null, voucher uuid default null,
                                                    move_id uuid default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_variable
declare
  i public.office_stock_items;
  v_n int := abs(change);
  v_value bigint := val;
  v_id uuid := coalesce(move_id, gen_random_uuid());
  v_left bigint;
begin
  select s.* into i from public.office_stock_items s where s.id = item for update;
  if i.id is null then
    return null;
  end if;
  if v_value is null then
    v_value := case
      when change >= 0 then v_n::bigint * case when i.quantity > 0 then round(i.value::numeric / i.quantity)::bigint else i.last_cost end
      when i.quantity > v_n then -round(i.value::numeric * v_n / i.quantity)::bigint
      when i.quantity = v_n then -i.value
      when i.quantity > 0 then -(i.value + (v_n - i.quantity)::bigint * i.last_cost)
      else -(v_n::bigint * i.last_cost)
    end;
  end if;
  update public.office_stock_items s
     set quantity = i.quantity + change, value = i.value + v_value,
         last_cost = case when kind in ('opening', 'purchase', 'bought') and change > 0 then round(v_value::numeric / change)::int else s.last_cost end
   where s.id = i.id;
  insert into public.office_stock_moves (id, item_id, venue_id, on_day, kind, change, value, quantity_after, note, sale_id, order_id, voucher_id, created_by)
  values (v_id, i.id, i.venue_id, on_day, kind, change, v_value, i.quantity + change, left(note, 300), sale, ord, voucher, (select auth.uid()));
  -- None left, or sold before they were received: what those sold really cost
  -- is known now, so the rest is put right (what is left keeps its own cost).
  v_left := case
    when i.quantity + change = 0 then 0
    when i.quantity < 0 and i.quantity + change > 0 then round((i.quantity + change)::numeric * v_value / v_n)::bigint
    else i.value + v_value end;
  if v_left <> i.value + v_value then
    update public.office_stock_items s set value = v_left where s.id = i.id;
    insert into public.office_stock_moves (item_id, venue_id, on_day, kind, change, value, quantity_after, note, created_by)
    values (i.id, i.venue_id, on_day, 'count', 0, v_left - (i.value + v_value), i.quantity + change, 'What those sold really cost', (select auth.uid()));
  end if;
  update public.sales_items p set in_stock = i.quantity + change where p.id = i.sales_item_id and i.is_active;
  if i.low_at is not null and change < 0 and i.quantity > i.low_at and i.quantity + change <= i.low_at then
    insert into public.notifications (user_id, module_key, title, body, link)
    select distinct s.user_id, 'office', 'Running low: ' || i.name,
           (i.quantity + change) || ' left at ' || (select v.name from public.venues v where v.id = i.venue_id) || '.',
           case when i.sales_item_id is null then '/office/' || i.venue_id || '/assets/stock' else '/sales/' || i.venue_id || '/stock' end
    from public.venue_staff s
    where s.venue_id = i.venue_id and public.user_has_venue_permission(s.user_id, i.venue_id, 'office.assets');
  end if;
  return v_id;
end;
$$;

revoke all on function public.office_stock_move(uuid, text, int, bigint, date, text, uuid, uuid, uuid, uuid) from public, anon, authenticated;
