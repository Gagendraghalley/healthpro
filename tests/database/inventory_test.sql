-- The test supplier integration is gone (20261231000010): its table and its
-- right; the old stock tables are kept. Runs after scenario_test.sql (its t.* helpers).
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
select t.eq(to_regclass('public.inventory_suppliers')::text, null::text, 'no connected suppliers');
select t.eq((select count(*) from public.permissions where key = 'gym.inventory'), 0::bigint, 'nor the right to see them');
select t.eq((select count(*) from public.role_permissions where permission_key = 'gym.inventory'), 0::bigint, 'in no role');
select t.eq(to_regclass('public.gym_inventory_items')::text, 'gym_inventory_items', 'the old stock tables are kept');
