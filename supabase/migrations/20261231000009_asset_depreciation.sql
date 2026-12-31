-- Depreciation: an asset may have a rate, so many % of what it cost each year.
-- Every month from the one it was bought in, a twelfth of that is the branch's
-- expense, until nothing is left. Lost or written off, what was left (less
-- what it sold for) is that month's.
--
-- It is worked out when read (gym_depreciation), never stored as an expense:
-- no money moves, so it takes no voucher and stays out of the bank book, and a
-- changed rate puts every month right. The purchase of an asset with a rate is
-- told apart (bought): it is spread over these months, so it isn't counted a
-- second time in the profit. Safe to re-run.

alter table public.office_assets add column if not exists depreciation_rate numeric(5, 2)
  constraint office_assets_depreciation_rate_check check (depreciation_rate > 0 and depreciation_rate <= 100); -- % a year

-- What is gone of [cost] after [months] at [rate]% a year. The app works it out
-- the same way (Asset.depreciatedAfter).
create or replace function public.office_depreciated(cost bigint, rate numeric, months int)
returns bigint
language sql
immutable
set search_path = ''
as $$
  select least(cost, round(cost * rate * greatest(months, 0) / 1200)::bigint);
$$;
revoke all on function public.office_depreciated(bigint, numeric, int) from public, anon, authenticated;

-- Part of a set split off keeps the set's rate.
create or replace function public.office_assets_split_rate()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.split_from is not null and new.depreciation_rate is null then
    new.depreciation_rate := (select a.depreciation_rate from public.office_assets a where a.id = new.split_from);
  end if;
  return new;
end;
$$;
revoke execute on function public.office_assets_split_rate() from public, anon, authenticated;
drop trigger if exists office_assets_split_rate on public.office_assets;
create trigger office_assets_split_rate before insert on public.office_assets
  for each row execute function public.office_assets_split_rate();

-- [text] as a rate: null when empty.
create or replace function public.office_rate_of(rate text)
returns numeric
language plpgsql
immutable
set search_path = ''
as $$
declare
  v text := nullif(btrim(coalesce(rate, '')), '');
begin
  if v is null then
    return null;
  end if;
  if v !~ '^[0-9]{1,3}(\.[0-9]{1,2})?$' or v::numeric <= 0 or v::numeric > 100 then
    raise exception 'Depreciation is more than 0%% and up to 100%% a year.';
  end if;
  return v::numeric;
end;
$$;
revoke all on function public.office_rate_of(text) from public, anon, authenticated;

-- office_save_asset, with the asset's depreciation_rate in [details].
create or replace function public.office_save_asset_rated(venue_id uuid, asset_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_rate numeric := public.office_rate_of(office_save_asset_rated.details ->> 'depreciation_rate');
  v_id uuid;
begin
  if v_rate is not null and nullif(office_save_asset_rated.details ->> 'bought_on', '') is null then
    raise exception 'Give the day it was bought: depreciation starts then.';
  end if;
  v_id := public.office_save_asset(office_save_asset_rated.venue_id, office_save_asset_rated.asset_id, office_save_asset_rated.details);
  update public.office_assets a set depreciation_rate = v_rate where a.id = v_id and a.depreciation_rate is distinct from v_rate;
  return v_id;
end;
$$;
revoke all on function public.office_save_asset_rated(uuid, uuid, jsonb) from public, anon;
grant execute on function public.office_save_asset_rated(uuid, uuid, jsonb) to authenticated;

-- office_record_asset_event, setting the asset's depreciation_rate first when
-- it is given in [details] (damaged or lost: its value is worked out with it).
create or replace function public.office_record_asset_event_rated(asset_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_rate numeric := public.office_rate_of(office_record_asset_event_rated.details ->> 'depreciation_rate');
  v_asset public.office_assets;
begin
  if v_rate is not null then
    select * into v_asset from public.office_assets a where a.id = office_record_asset_event_rated.asset_id for update;
    if v_asset.id is null or not public.office_can(v_asset.organisation_id, 'office.assets') then
      raise exception 'This asset isn''t there any more.';
    end if;
    if v_asset.bought_on is null then
      raise exception 'Give the day it was bought first (Change details): depreciation starts then.';
    end if;
    update public.office_assets a set depreciation_rate = v_rate, updated_by = (select auth.uid())
    where a.id = v_asset.id and a.depreciation_rate is distinct from v_rate;
  end if;
  return public.office_record_asset_event(office_record_asset_event_rated.asset_id, office_record_asset_event_rated.details);
end;
$$;
revoke all on function public.office_record_asset_event_rated(uuid, jsonb) from public, anon;
grant execute on function public.office_record_asset_event_rated(uuid, jsonb) to authenticated;

-- A branch's depreciation, month by month from [since] to this month:
--   months: [{month, asset, quantity, rate, amount, gone}], gone when it was
--           lost or written off that month (the amount is all that was left);
--   bought: the expenses that are purchases of assets with a rate.
create or replace function public.gym_depreciation(venue_id uuid, since date)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_venue uuid := gym_depreciation.venue_id;
  v_this date := date_trunc('month', public.bhutan_today())::date;
  v_since date := date_trunc('month', gym_depreciation.since)::date;
begin
  if not public.has_venue_permission(v_venue, 'venue.income') then
    raise exception 'Your role here doesn''t include payments and income.';
  end if;
  return jsonb_build_object(
    'months', coalesce((
      with assets as (
        select a.id, a.name, a.quantity, a.depreciation_rate as rate, a.unit_cost::bigint * a.quantity as cost,
               date_trunc('month', a.bought_on)::date as first,
               -- The month it went: when it was last marked lost or written off without coming back.
               case when a.status in ('lost', 'disposed') then
                 greatest(date_trunc('month', a.bought_on), date_trunc('month', (
                   select min(e.happened_on) from public.office_asset_events e
                   where e.asset_id = a.id and e.status_after in ('lost', 'disposed')
                     and not exists (select 1 from public.office_asset_events x
                                     where x.asset_id = a.id and x.created_at > e.created_at
                                       and x.status_after not in ('lost', 'disposed')))))::date
               end as gone,
               (select coalesce(sum(e.amount), 0) from public.office_asset_events e
                where e.asset_id = a.id and e.kind = 'disposed') as recovered
        from public.office_assets a
        where a.venue_id = v_venue and a.depreciation_rate is not null and a.bought_on is not null and a.unit_cost > 0
      ), charged as (
        select s.*, m.month::date as month,
               ((extract(year from m.month) - extract(year from s.first)) * 12
                 + extract(month from m.month) - extract(month from s.first))::int as before
        from assets s
        cross join lateral generate_series(greatest(s.first, v_since)::timestamp, least(v_this, coalesce(s.gone, v_this))::timestamp,
                                           interval '1 month') as m(month)
      ), amounts as (
        select c.*,
               case when c.month = c.gone
                 then greatest(c.cost - public.office_depreciated(c.cost, c.rate, c.before) - c.recovered, 0)
                 else public.office_depreciated(c.cost, c.rate, c.before + 1) - public.office_depreciated(c.cost, c.rate, c.before)
               end as amount
        from charged c
      )
      select jsonb_agg(jsonb_build_object('month', x.month, 'asset', x.name, 'quantity', x.quantity, 'rate', x.rate,
                                          'amount', x.amount, 'gone', x.month is not distinct from x.gone)
                       order by x.month desc, x.amount desc, x.name)
      from amounts x where x.amount > 0), '[]'::jsonb),
    'bought', coalesce((
      select jsonb_agg(e.id)
      from public.gym_expenses e
      where e.venue_id = v_venue and e.source = 'asset'
        and exists (select 1 from public.office_assets a
                    where a.id = e.source_id and a.depreciation_rate is not null and a.bought_on is not null)), '[]'::jsonb));
end;
$$;
revoke all on function public.gym_depreciation(uuid, date) from public, anon;
grant execute on function public.gym_depreciation(uuid, date) to authenticated;
