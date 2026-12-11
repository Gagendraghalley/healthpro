-- Subscription income (Admin -> Subscription income: what organisations pay
-- Health Pro for their plans, split 80% Innovates, 20% the developer): runs
-- after scenario_test.sql (it uses its t.* helpers). Ama is a super admin,
-- Karma has a team role with only 'revenue.view' (sees, can't record), Sonam
-- has 'revenue.view' and 'revenue.record', Ugyen is anyone signed in.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000059001', 'income.ama@x.bt', '{"full_name":"Ama Admin"}'),
  ('00000000-0000-0000-0000-000000059002', 'income.karma@x.bt', '{"full_name":"Karma Developer"}'),
  ('00000000-0000-0000-0000-000000059003', 'income.sonam@x.bt', '{"full_name":"Sonam Accounts"}'),
  ('00000000-0000-0000-0000-000000059004', 'income.ugyen@x.bt', '{"full_name":"Ugyen Dorji"}');
update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-000000059001';
insert into public.organisations (id, name) values
  ('00000000-0000-0000-0000-0000000590a1', 'Peak Fitness Pvt Ltd'),
  ('00000000-0000-0000-0000-0000000590a2', 'Blue Lagoon Pool');
insert into public.organisation_plans (id, name, price, billing_period, active)
values ('00000000-0000-0000-0000-0000000590b1', 'Growth', 1500, 'month', false);

select t.eq((select count(*) from public.role_permissions rp join public.roles r on r.id = rp.role_id
             where r.key = 'platform_admin' and rp.permission_key in ('revenue.view', 'revenue.record'))::int, 2,
            'the platform admin role sees the income and records payments');

-- ---- Who may see and record ---------------------------------------------
select set_config('request.jwt.claim.sub', '', false);
set role anon;
select t.fails($$select public.record_subscription_payment('{}')$$, 'permission denied');
select t.fails($$select count(*) from public.subscription_payments$$, 'permission denied');
reset role;

set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000059001');
select public.save_role(null, 'platform', 'Income viewer', null, true, array['revenue.view']) as viewer_role \gset
select public.save_role(null, 'platform', 'Income desk', null, true, array['revenue.view', 'revenue.record']) as desk_role \gset
select public.set_user_platform_roles('00000000-0000-0000-0000-000000059002', array[:'viewer_role']::uuid[]);
select public.set_user_platform_roles('00000000-0000-0000-0000-000000059003', array[:'desk_role']::uuid[]);

select t.as_user('00000000-0000-0000-0000-000000059004');
select t.fails($$select public.record_subscription_payment('{"organisation_id":"00000000-0000-0000-0000-0000000590a1","amount":1500}')$$,
               'Only the Health Pro team');
select t.fails($$select * from public.subscription_organisations()$$, 'Only the Health Pro team');
select t.fails($$insert into public.subscription_payments (receipt_no, organisation_name, billing_period, period_start, amount,
                 innovates_percent, innovates_share, developer_share, paid_on, method)
                 values (1, 'Written straight in', 'once', current_date, 100, 0, 0, 100, current_date, 'cash')$$, 'permission denied');

select t.as_user('00000000-0000-0000-0000-000000059002');
select t.fails($$select public.record_subscription_payment('{"organisation_id":"00000000-0000-0000-0000-0000000590a1","amount":1500}')$$,
               'Only the Health Pro team');
select t.eq((select count(*) from public.subscription_organisations() where name in ('Peak Fitness Pvt Ltd', 'Blue Lagoon Pool'))::int, 2,
            'who sees the income may list the organisations');

-- ---- Checks -------------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-000000059003');
select t.fails($$select public.record_subscription_payment('{"amount":1500}')$$, 'Choose the organisation');
select t.fails($$select public.record_subscription_payment('{"organisation_id":"00000000-0000-0000-0000-0000000590a1"}')$$, 'Enter the amount');
select t.fails($$select public.record_subscription_payment('{"organisation_id":"00000000-0000-0000-0000-0000000590a1","amount":0}')$$, 'Enter the amount');
select t.fails($$select public.record_subscription_payment('{"organisation_id":"00000000-0000-0000-0000-0000000590a1","amount":10000001}')$$,
               'Enter the amount');
select t.fails($$select public.record_subscription_payment('{"organisation_id":"00000000-0000-0000-0000-0000000590a1","amount":1500,"billing_period":"week"}')$$,
               'each month, 3 months');
select t.fails($$select public.record_subscription_payment('{"organisation_id":"00000000-0000-0000-0000-0000000590a1","amount":1500,"method":"gold"}')$$,
               'how it was paid');
select t.fails($$select public.record_subscription_payment(jsonb_build_object('organisation_id', '00000000-0000-0000-0000-0000000590a1',
                 'amount', 1500, 'paid_on', (now() at time zone 'Asia/Thimphu')::date + 1))$$, 'after today');
select t.fails($$select public.record_subscription_payment('{"organisation_id":"00000000-0000-0000-0000-0000000590a1","amount":1500,
                 "paid_on":"2026-06-01","period_start":"2025-01-01"}')$$, 'within a year');
select t.fails($$select public.record_subscription_payment('{"organisation_id":"00000000-0000-0000-0000-0000000590a1","amount":1500,
                 "plan_id":"00000000-0000-0000-0000-000000000000"}')$$, 'That plan is gone');
select t.fails($$select public.record_subscription_payment(jsonb_build_object('organisation_id', '00000000-0000-0000-0000-0000000590a1',
                 'amount', 1500, 'reference', repeat('x', 61)))$$, '60 letters');

-- ---- Recording, numbered and split --------------------------------------
select public.record_subscription_payment('{"organisation_id":"00000000-0000-0000-0000-0000000590a1",
  "plan_id":"00000000-0000-0000-0000-0000000590b1","billing_period":"month","amount":1500,"paid_on":"2026-01-30",
  "period_start":"2026-01-31","method":"mbob","reference":" MB-77821 ","note":"  First month  "}') as first \gset
select t.eq((select receipt_no || '/' || organisation_name || '/' || plan_name || '/' || billing_period || '/' || period_start
             || '/' || period_end || '/' || amount || '/' || innovates_percent || '/' || innovates_share || '/' || developer_share
             || '/' || method || '/' || reference || '/' || note || '/' || recorded_by_name
             from public.subscription_payments where id = :'first'),
            '1/Peak Fitness Pvt Ltd/Growth/month/2026-01-31/2026-02-28/1500.00/80.00/1200.00/300.00/mbob/MB-77821/First month/Sonam Accounts',
            'numbered 1, the plan''s name kept, a month from 31 Jan runs to 28 Feb, split 1,200 and 300');

select public.record_subscription_payment('{"organisation_id":"00000000-0000-0000-0000-0000000590a2","billing_period":"half_year",
  "amount":1501,"paid_on":"2026-03-15","method":"bank"}') as second \gset
select t.eq((select receipt_no || '/' || coalesce(plan_name, '-') || '/' || period_start || '/' || period_end || '/'
             || innovates_share || '/' || developer_share from public.subscription_payments where id = :'second'),
            '2/-/2026-03-15/2026-09-15/1200.80/300.20',
            'a deal of its own: 6 months from the day it was paid, split to the chetrum and adding up');

select public.record_subscription_payment('{"organisation_id":"00000000-0000-0000-0000-0000000590a1","billing_period":"year",
  "amount":15000,"paid_on":"2026-02-28","period_start":"2026-02-28","method":"cash"}') as third \gset
select public.record_subscription_payment('{"organisation_id":"00000000-0000-0000-0000-0000000590a2","billing_period":"once",
  "amount":5000,"paid_on":"2026-04-01","method":"other"}') as fourth \gset
select t.eq((select period_end::text from public.subscription_payments where id = :'third'), '2027-02-28', 'a year runs to the same date');
select t.eq((select coalesce(period_end::text, 'none') from public.subscription_payments where id = :'fourth'), 'none',
            'one time has no end');
select t.eq((select string_agg(receipt_no::text, ',' order by receipt_no) from public.subscription_payments), '1,2,3,4',
            'failed tries take no number: 1 to 4 without a gap');

-- Both sides are told, never the one who recorded it.
reset role;
select t.eq((select count(*) from public.notifications where user_id = '00000000-0000-0000-0000-000000059002'
             and title = 'Subscription payment recorded' and link = '/admin/income')::int, 4, 'the viewer is told of each payment');
select t.eq((select body from public.notifications where user_id = '00000000-0000-0000-0000-000000059002'
             and body like 'HP-0002%'),
            'HP-0002: Blue Lagoon Pool paid Nu. 1,501. Innovates Nu. 1,200.80, developer Nu. 300.20. Recorded by Sonam Accounts.',
            'what they are told: the number, who paid, the amount and both shares');
select t.eq((select count(*) from public.notifications where user_id = '00000000-0000-0000-0000-000000059001'
             and title = 'Subscription payment recorded')::int, 4, 'the super admin is told too');
select t.eq((select count(*) from public.notifications where user_id = '00000000-0000-0000-0000-000000059003'
             and title = 'Subscription payment recorded')::int, 0, 'not the one who recorded them');

-- Who reads them.
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000059002');
select t.eq((select sum(amount)::int || '/' || sum(innovates_share) || '/' || sum(developer_share) from public.subscription_payments),
            '23001/18400.80/4600.20', 'the viewer reads every payment and both shares');
select t.fails(format('select public.void_subscription_payment(%L, %L)', :'first', 'Not mine to void'), 'Only the Health Pro team');
select t.as_user('00000000-0000-0000-0000-000000059004');
select t.eq((select count(*) from public.subscription_payments)::int, 0, 'anyone else reads none');

-- ---- Voiding ------------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-000000059003');
select t.fails(format('select public.void_subscription_payment(%L, %L)', :'third', ' x '), 'Say why');
select public.void_subscription_payment(:'third', '  Paid by bank, not cash:   recorded again  ');
select t.eq((select void_reason || '/' || voided_by_name || '/' || (voided_at is not null) from public.subscription_payments where id = :'third'),
            'Paid by bank, not cash: recorded again/Sonam Accounts/true', 'voided: why, by whom, when; it stays');
select t.fails(format('select public.void_subscription_payment(%L, %L)', :'third', 'Again'), 'already voided');
select t.fails($$select public.void_subscription_payment('00000000-0000-0000-0000-000000000000', 'Gone')$$, 'That payment is gone');
reset role;
select t.eq((select body from public.notifications where user_id = '00000000-0000-0000-0000-000000059002'
             and title = 'Subscription payment voided'),
            'HP-0003: Peak Fitness Pvt Ltd, Nu. 15,000, voided by Sonam Accounts: Paid by bank, not cash: recorded again',
            'both sides are told of a void and why');

-- ---- Never changed, never deleted (not even by hand) -------------------
select t.fails(format('update public.subscription_payments set amount = 1 where id = %L', :'first'), 'never changed');
select t.fails(format('update public.subscription_payments set innovates_share = 1500, developer_share = 0 where id = %L', :'first'),
               'never changed');
select t.fails(format('update public.subscription_payments set organisation_id = %L where id = %L',
                      '00000000-0000-0000-0000-0000000590a2', :'first'), 'never changed');
select t.fails(format('update public.subscription_payments set voided_at = null, void_reason = null where id = %L', :'third'),
               'never changed');
select t.fails(format('update public.subscription_payments set void_reason = %L where id = %L', 'Something else', :'third'),
               'never changed');
select t.fails(format('delete from public.subscription_payments where id = %L', :'first'), 'never deleted');
select t.fails($$insert into public.subscription_payments (receipt_no, organisation_name, billing_period, period_start, period_end,
                 amount, innovates_percent, innovates_share, developer_share, paid_on, method)
                 values (99, 'Bad split', 'month', '2026-01-01', '2026-02-01', 1000, 80, 900, 100, '2026-01-01', 'cash')$$,
               'subscription_payments_split');

-- An organisation, plan or account going away leaves the payment as it was.
delete from public.organisation_plans where id = '00000000-0000-0000-0000-0000000590b1';
delete from public.organisations where id = '00000000-0000-0000-0000-0000000590a1';
select t.eq((select coalesce(organisation_id::text, 'none') || '/' || organisation_name || '/' || coalesce(plan_id::text, 'none')
             || '/' || plan_name || '/' || amount from public.subscription_payments where id = :'first'),
            'none/Peak Fitness Pvt Ltd/none/Growth/1500.00', 'the organisation and plan gone, the payment and their names stay');

-- Cleaning up needs the rules switched off, as only the database's owner can.
set session_replication_role = replica;
delete from public.subscription_payments;
set session_replication_role = default;
delete from public.organisations where id = '00000000-0000-0000-0000-0000000590a2';
delete from public.notifications where title like 'Subscription payment %';
do $$ begin raise notice 'ALL SUBSCRIPTION INCOME CHECKS PASSED'; end $$;
