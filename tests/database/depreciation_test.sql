-- Assets' depreciation (20261231000009): runs after scenario_test.sql (it uses its t.* helpers).
-- Owner Deki runs Worn Fitness with desk Karma; Dorji runs another place.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000d0a01', 'worn.owner@gym.bt', '{"full_name":"Deki Owner"}'),
  ('00000000-0000-0000-0000-0000000d0a02', 'worn.desk@gym.bt', '{"full_name":"Karma Desk"}'),
  ('00000000-0000-0000-0000-0000000d0a03', 'worn.other@gym.bt', '{"full_name":"Dorji Other"}');
select date_trunc('month', public.bhutan_today())::date as this \gset
select (:'this'::date - interval '1 month')::date as last, (:'this'::date - interval '3 months')::date as three \gset
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000d0a01');
select public.register_venue('{"type":"gym","name":"Worn Fitness","dzongkhag":"Thimphu","phone":"+97517600101"}') as gym \gset
select public.add_venue_staff(:'gym', 'worn.desk@gym.bt', 'staff');

-- A month's depreciation at the gym: '1000' or '1000 gone'.
reset role;
create function pg_temp.worn(gym uuid, at date) returns text language sql as $$
  select coalesce(string_agg((m ->> 'amount') || case when (m ->> 'gone')::boolean then ' gone' else '' end, ',' order by m ->> 'asset', (m ->> 'amount')::int), '-')
  from jsonb_array_elements(public.gym_depreciation(gym, (public.bhutan_today() - interval '11 months')::date) -> 'months') m
  where (m ->> 'month')::date = at $$;
grant execute on all functions in schema pg_temp to authenticated;
set role authenticated;

-- ---- The rate ------------------------------------------------------------------------------------
select t.fails(format($$select public.office_save_asset_rated(%L, null, '{"name":"Mill","category":"machine","unit_cost":120000,"depreciation_rate":"10"}')$$,
               :'gym'), 'Give the day it was bought');
select t.fails(format($$select public.office_save_asset_rated(%L, null, '{"name":"Mill","category":"machine","bought_on":"2026-01-01","depreciation_rate":"101"}')$$,
               :'gym'), 'up to 100%');
select t.fails(format($$select public.office_save_asset_rated(%L, null, '{"name":"Mill","category":"machine","bought_on":"2026-01-01","depreciation_rate":"ten"}')$$,
               :'gym'), 'up to 100%');
select public.office_save_asset_rated(:'gym', null, jsonb_build_object('name', 'Mill', 'category', 'machine', 'unit_cost', 120000,
  'bought_on', :'three'::date + 9, 'depreciation_rate', '10', 'record_expense', true, 'method', 'cash')) as mill \gset
select t.eq((select depreciation_rate from public.office_assets where id = :'mill'), 10.00, 'kept with the asset');

-- ---- 10% of 120,000 a year is 1,000 a month, from the month it was bought --------------------------
select t.eq(pg_temp.worn(:'gym', (:'three'::date - interval '1 month')::date), '-', 'nothing before it was bought');
select t.eq(pg_temp.worn(:'gym', :'three'), '1000', 'the month it was bought');
select t.eq(pg_temp.worn(:'gym', :'this'), '1000', 'and this month');
select t.eq(public.gym_depreciation(:'gym', :'three') -> 'bought',
            (select jsonb_agg(id) from public.gym_expenses where venue_id = :'gym' and source = 'asset'), 'its purchase is told apart');
select t.eq((select count(*) from public.gym_expenses where venue_id = :'gym'), 1::bigint, 'no expense line is stored for it');

-- ---- A changed rate puts every month right; none, and it stops -------------------------------------
select public.office_save_asset_rated(:'gym', :'mill', jsonb_build_object('name', 'Mill', 'category', 'machine', 'unit_cost', 120000,
  'bought_on', :'three'::date + 9, 'depreciation_rate', '12.5'));
select t.eq(pg_temp.worn(:'gym', :'three'), '1250', '12.5%');
select public.office_save_asset_rated(:'gym', :'mill', jsonb_build_object('name', 'Mill', 'category', 'machine', 'unit_cost', 120000,
  'bought_on', :'three'::date + 9, 'depreciation_rate', ''));
select t.eq(public.gym_depreciation(:'gym', :'three'), '{"months": [], "bought": [], "purchases": []}'::jsonb, 'no rate: nothing, and its purchase counts whole');
select public.office_delete_asset(:'mill');

-- ---- Never more than it cost, to the last Ngultrum --------------------------------------------------
select public.office_save_asset_rated(:'gym', null, jsonb_build_object('name', 'Mat', 'category', 'equipment', 'unit_cost', 1000,
  'bought_on', (:'this'::date - interval '11 months')::date, 'depreciation_rate', '100')) as mat \gset
select t.eq((select sum((m ->> 'amount')::int) from jsonb_array_elements(
  public.gym_depreciation(:'gym', (:'this'::date - interval '11 months')::date) -> 'months') m), 1000::bigint, 'twelve months at 100% add up to the cost');
select public.office_delete_asset(:'mat');
select public.office_save_asset_rated(:'gym', null, jsonb_build_object('name', 'Mat', 'category', 'equipment', 'unit_cost', 1000,
  'bought_on', (:'this'::date - interval '12 months')::date, 'depreciation_rate', '100')) as mat \gset
select t.eq(pg_temp.worn(:'gym', :'this'), '-', 'all gone: nothing more');
select public.office_delete_asset(:'mat');

-- ---- Two of a set lost: they keep the rate, and what was left goes that month ------------------------
select public.office_save_asset_rated(:'gym', null, jsonb_build_object('name', 'Bells', 'category', 'equipment', 'quantity', 10,
  'unit_cost', 1200, 'bought_on', :'three')) as bells \gset
select public.office_record_asset_event_rated(:'bells', jsonb_build_object('kind', 'lost', 'quantity', 2, 'happened_on', :'last',
  'depreciation_rate', '10', 'amount', 2360));
select t.eq((select string_agg(quantity || ' at ' || depreciation_rate, ',' order by quantity) from public.office_assets where name = 'Bells'),
            '2 at 10.00,8 at 10.00', 'the rate given with the loss is the set''s');
-- 2 × 1,200 = 2,400, less 20 a month for the two months before last month's loss.
select t.eq(pg_temp.worn(:'gym', :'last'), '80,2360 gone', 'the eight go on; the two go whole');
select t.eq(pg_temp.worn(:'gym', :'this'), '80', 'and only the eight after');
-- Found again: as if they never went.
select id as two from public.office_assets where split_from = :'bells' \gset
select public.office_record_asset_event(:'two', '{"kind":"back_in_use"}');
select t.eq(pg_temp.worn(:'gym', :'last'), '20,80', 'found again, they go on by the month');

-- ---- Written off: what it sold for comes off what was left --------------------------------------------
select public.office_record_asset_event_rated(:'two', '{"kind":"disposed","amount":2000}');
select t.eq(pg_temp.worn(:'gym', :'this'), '80,340 gone', '2,400 less 60, sold for 2,000');

-- ---- From Excel (20261231000020): all of the rows or none, by the form's rules, never into Expenses -------
select count(*) as spent from public.gym_expenses where venue_id = :'gym' \gset
select t.eq(public.office_import_assets(:'gym', jsonb_build_array(
  jsonb_build_object('row', 2, 'branch_id', :'gym', 'name', 'Xl Rower', 'category', 'machine', 'quantity', 2, 'unit_cost', 60000,
                     'bought_on', :'this', 'depreciation_rate', '12.5', 'asset_code', 'RW-1', 'record_expense', true, 'method', 'cash'),
  jsonb_build_object('row', 3, 'name', 'Xl Bench', 'category', 'furniture'))), 2, 'two assets');
select t.eq((select string_agg(concat_ws(' ', name, category, quantity, unit_cost, depreciation_rate, asset_code, status), ', ' order by name)
             from public.office_assets where venue_id = :'gym' and name like 'Xl %'),
            'Xl Bench furniture 1 0 in_use, Xl Rower machine 2 60000 12.50 RW-1 in_use', 'as typed');
select t.eq((select count(*) from public.gym_expenses where venue_id = :'gym'), :'spent'::bigint, 'nothing into Expenses');
select t.fails(format($$select public.office_import_assets(%L, '[{"row":2,"name":"Xl New","category":"other"},{"row":7,"name":"Xl Odd","category":"boat"}]')$$, :'gym'),
               'Row 7: Choose what kind');
select t.eq((select count(*) from public.office_assets where name = 'Xl New'), 0::bigint, 'nothing of a file with a wrong row');
select t.fails(format($$select public.office_import_assets(%L, '[]')$$, :'gym'), '1 to 500');
select t.fails(format($$select public.office_import_assets(%L, null)$$, :'gym'), '1 to 500');

-- ---- Who sees it -------------------------------------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000d0a02');
select t.fails(format($$select public.gym_depreciation(%L, '2026-01-01')$$, :'gym'), 'payments and income');
select t.fails(format($$select public.office_record_asset_event_rated(%L, '{"kind":"damaged","depreciation_rate":"5"}')$$, :'bells'), 'isn''t there any more');
select t.as_user('00000000-0000-0000-0000-0000000d0a03');
select t.fails(format($$select public.gym_depreciation(%L, '2026-01-01')$$, :'gym'), 'payments and income');
select t.fails(format($$select public.office_save_asset_rated(%L, null, '{"name":"Mill","category":"machine"}')$$, :'gym'), '');
select t.fails(format($$select public.office_import_assets(%L, '[{"row":2,"name":"Mine","category":"machine"}]')$$, :'gym'), '');

reset role;
do $$ begin raise notice 'ALL DEPRECIATION CHECKS PASSED'; end $$;
