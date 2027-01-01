-- Raise every counter price by GST, for an owner whose prices are before GST
-- and who wants them to include it (20270101000007).
--   * sales_gst_prices(venue_id): what it would do, to look over first: each
--     item of every branch with its price now and after; how many are marked
--     No GST (left alone); and the day it was last done, if ever.
--   * sales_raise_prices_by_gst(venue_id, rate, again): raises them, to the
--     nearest Ngultrum (half up), and turns Counter prices include GST on, both
--     or neither: never raised prices with GST added on top. [rate] is the one
--     looked at; [again] says yes to doing it a second time. Packages' prices
--     and sales already made are not touched.
--   * sales_settings.gst_prices_raised_at: when.
-- The owner only. Safe to re-run.

alter table public.sales_settings add column if not exists gst_prices_raised_at timestamptz;

create or replace function public.sales_gst_prices(venue_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_org uuid;
  v_set public.sales_settings;
begin
  if not public.is_venue_owner(sales_gst_prices.venue_id) then
    raise exception 'Only the owner raises the prices by GST.';
  end if;
  select v.organisation_id into v_org from public.venues v where v.id = sales_gst_prices.venue_id;
  select * into v_set from public.sales_settings s where s.organisation_id = v_org;
  return jsonb_build_object(
    'rate', coalesce(v_set.gst_rate, 5),
    'raised_at', v_set.gst_prices_raised_at,
    'exempt', (select count(*) from public.sales_items i join public.venues v on v.id = i.venue_id where v.organisation_id = v_org and i.gst_exempt),
    'items', coalesce((
      select jsonb_agg(jsonb_build_object('name', i.name, 'branch', v.name, 'price', i.price,
                                          'new_price', round(i.price::numeric * (100 + coalesce(v_set.gst_rate, 5)) / 100)::int) order by lower(v.name), lower(i.name))
      from public.sales_items i join public.venues v on v.id = i.venue_id where v.organisation_id = v_org and not i.gst_exempt), '[]'::jsonb));
end;
$$;

-- How many prices it raised.
create or replace function public.sales_raise_prices_by_gst(venue_id uuid, rate int, again boolean default false)
returns int
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_org uuid;
  v_set public.sales_settings;
  v_count int;
begin
  if not public.is_venue_owner(sales_raise_prices_by_gst.venue_id) then
    raise exception 'Only the owner raises the prices by GST.';
  end if;
  select v.organisation_id into v_org from public.venues v where v.id = sales_raise_prices_by_gst.venue_id;
  -- One at a time: a second press finds it done.
  select * into v_set from public.sales_settings s where s.organisation_id = v_org for update;
  if not coalesce(v_set.gst_registered, false) then
    raise exception 'Turn on Charge GST first.';
  end if;
  if v_set.gst_included then
    raise exception 'Counter prices already include GST.';
  end if;
  if v_set.gst_rate is distinct from sales_raise_prices_by_gst.rate then
    raise exception 'The GST rate has just changed. Look at the new prices again.';
  end if;
  if v_set.gst_prices_raised_at is not null and not coalesce(sales_raise_prices_by_gst.again, false) then
    raise exception 'The prices were already raised by GST on %.', to_char(v_set.gst_prices_raised_at at time zone 'Asia/Thimphu', 'FMDD Mon YYYY');
  end if;
  if exists (select 1 from public.sales_items i join public.venues v on v.id = i.venue_id
             where v.organisation_id = v_org and not i.gst_exempt and round(i.price::numeric * (100 + v_set.gst_rate) / 100) > 10000000) then
    raise exception 'A price would be over Nu. 1,00,00,000. Change that one first.';
  end if;
  update public.sales_items i
     set price = round(i.price::numeric * (100 + v_set.gst_rate) / 100)::int, updated_by = (select auth.uid())
   where i.venue_id in (select v.id from public.venues v where v.organisation_id = v_org) and not i.gst_exempt;
  get diagnostics v_count = row_count;
  update public.sales_settings s set gst_included = true, gst_prices_raised_at = now(), updated_by = (select auth.uid()) where s.organisation_id = v_org;
  return v_count;
end;
$$;

revoke all on function public.sales_gst_prices(uuid), public.sales_raise_prices_by_gst(uuid, int, boolean) from public, anon;
grant execute on function public.sales_gst_prices(uuid), public.sales_raise_prices_by_gst(uuid, int, boolean) to authenticated;
