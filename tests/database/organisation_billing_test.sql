-- Organisation billing (20261211000001: each organisation's plan, reminders
-- before it runs out, invoices): runs after scenario_test.sql (its t.*
-- helpers), last. Sonam has 'revenue.view' and 'revenue.record', Karma only
-- 'revenue.view'; Pema and Dawa own a gym each; Ugyen is anyone signed in.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000005a001', 'billing.ama@x.bt', '{"full_name":"Ama Admin"}'),
  ('00000000-0000-0000-0000-00000005a002', 'billing.sonam@x.bt', '{"full_name":"Sonam Accounts"}'),
  ('00000000-0000-0000-0000-00000005a003', 'billing.karma@x.bt', '{"full_name":"Karma Viewer"}'),
  ('00000000-0000-0000-0000-00000005a004', 'billing.pema@x.bt', '{"full_name":"Pema Owner"}'),
  ('00000000-0000-0000-0000-00000005a005', 'billing.dawa@x.bt', '{"full_name":"Dawa Owner"}'),
  ('00000000-0000-0000-0000-00000005a006', 'billing.ugyen@x.bt', '{"full_name":"Ugyen Dorji"}');
update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-00000005a001';
insert into public.organisation_plans (id, name, price, billing_period, active) values
  ('00000000-0000-0000-0000-00000005ab01', 'Growth (billing)', 1500, 'month', true),
  ('00000000-0000-0000-0000-00000005ab02', 'Starter (billing)', 0, 'month', true),
  ('00000000-0000-0000-0000-00000005ab03', 'Hidden (billing)', 900, 'month', false);
select public.bhutan_today() as today \gset

set role authenticated;
select t.as_user('00000000-0000-0000-0000-00000005a001');
select public.save_role(null, 'platform', 'Billing viewer', null, true, array['revenue.view']) as viewer_role \gset
select public.save_role(null, 'platform', 'Billing desk', null, true, array['revenue.view', 'revenue.record']) as desk_role \gset
select public.set_user_platform_roles('00000000-0000-0000-0000-00000005a002', array[:'desk_role']::uuid[]);
select public.set_user_platform_roles('00000000-0000-0000-0000-00000005a003', array[:'viewer_role']::uuid[]);

-- ---- Choosing the plan when registering ---------------------------------
select t.as_user('00000000-0000-0000-0000-00000005a004');
select t.fails($$select public.register_venue('{"type":"gym","name":"Peak Billing Gym","dzongkhag":"Thimphu","phone":"+97517005001",
                 "plan_id":"00000000-0000-0000-0000-00000005ab03"}')$$, 'isn''t offered now');
select public.register_venue('{"type":"gym","name":"Peak Billing Gym","dzongkhag":"Thimphu","phone":"+97517005001",
                               "plan_id":"00000000-0000-0000-0000-00000005ab01"}') as peak \gset
reset role;
select organisation_id as peak_org from public.venues where id = :'peak' \gset
select t.eq((select concat_ws('|', plan_name, plan_period, plan_price, plan_started_on = public.bhutan_today(), plan_free_until is null)
             from public.organisations where id = :'peak_org'),
            'Growth (billing)|month|1500.00|t|t', 'the new place''s organisation is on the plan it chose, from today');
select t.eq((select body from public.notifications where user_id = '00000000-0000-0000-0000-00000005a002'
             and title = 'New organisation chose a plan'),
            'Peak Billing Gym chose Growth (billing) (Nu. 1,500 each month). Send its first invoice from Plans & invoices once it is verified.',
            'the team is told which plan it chose');
select t.eq((select count(*) from public.notifications where user_id = '00000000-0000-0000-0000-00000005a004'
             and title = 'New organisation chose a plan')::int, 0, 'not the owner who chose it');

set role authenticated;
select t.as_user('00000000-0000-0000-0000-00000005a004');
select t.eq((select public.organisation_plan_of_venue(:'peak') ->> 'standing'), 'not_paid', 'chosen, not paid yet');
select t.fails(format('select public.choose_organisation_plan(%L, %L)', :'peak', '00000000-0000-0000-0000-00000005ab02'),
               'on a plan already');

-- A place registered without a plan; its owner chooses one later, once.
select t.as_user('00000000-0000-0000-0000-00000005a005');
select public.register_venue('{"type":"gym","name":"Lagoon Billing Pool","dzongkhag":"Paro","phone":"+97517005002"}') as lagoon \gset
select t.eq((select public.organisation_plan_of_venue(:'lagoon') ->> 'standing'), 'no_plan', 'no plan yet');
select t.as_user('00000000-0000-0000-0000-00000005a006');
select t.fails(format('select public.choose_organisation_plan(%L, %L)', :'lagoon', '00000000-0000-0000-0000-00000005ab02'),
               'Only an owner');
select t.fails(format('select public.organisation_plan_of_venue(%L)', :'lagoon'), 'Only an owner');
select t.as_user('00000000-0000-0000-0000-00000005a005');
select t.fails(format('select public.choose_organisation_plan(%L, %L)', :'lagoon', '00000000-0000-0000-0000-00000005ab03'),
               'isn''t offered now');
select public.choose_organisation_plan(:'lagoon', '00000000-0000-0000-0000-00000005ab02');
select t.eq((select public.organisation_plan_of_venue(:'lagoon') ->> 'standing'), 'free', 'on the free plan');

-- ---- Who sees and sets plans ----------------------------------------------
select t.as_user('00000000-0000-0000-0000-00000005a006');
select t.fails($$select * from public.organisation_billing()$$, 'Only the Health Pro team');
select t.eq((select count(*) from public.subscription_invoices)::int, 0, 'anyone else reads no invoices');
select t.as_user('00000000-0000-0000-0000-00000005a003');
select t.eq((select concat_ws('|', plan_name, standing, owners, owner_email, phone) from public.organisation_billing() where id = :'peak_org'),
            'Growth (billing)|not_paid|Pema Owner|billing.pema@x.bt|+97517005001', 'the viewer sees each plan, where it stands, its owner');
select t.fails(format('select public.set_organisation_plan(%L, %L)', :'peak_org', '{"plan_id":"00000000-0000-0000-0000-00000005ab02"}'),
               'Only the Health Pro team');

select t.as_user('00000000-0000-0000-0000-00000005a002');
select t.fails(format('select public.set_organisation_plan(%L, %L)', :'peak_org', '{}'), 'Choose how often it pays');
select t.fails(format('select public.set_organisation_plan(%L, %L)', :'peak_org',
                      jsonb_build_object('plan_id', '00000000-0000-0000-0000-00000005ab01', 'started_on', :'today',
                                         'free_until', (:'today'::date - 1)::text)), 'Free time ends after it starts');
select public.set_organisation_plan(:'peak_org', jsonb_build_object(
  'plan_id', '00000000-0000-0000-0000-00000005ab01', 'started_on', (:'today'::date - 30)::text,
  'free_until', (:'today'::date + 14)::text));
select t.eq((select concat_ws('|', standing, paid_until = public.bhutan_today() + 14) from public.organisation_billing() where id = :'peak_org'),
            'ends_soon|t', 'free for its first weeks: paid until then, ending soon');
reset role;
select t.eq((select body from public.notifications where user_id = '00000000-0000-0000-0000-00000005a004'
             and title = 'Your Health Pro plan' order by created_at desc limit 1),
            format('Peak Billing Gym is on Growth (billing) (Nu. 1,500 each month, free until %s).', public.billing_day(public.bhutan_today() + 14)),
            'the owner is told their plan');
select t.eq((select link from public.notifications where user_id = '00000000-0000-0000-0000-00000005a004'
             and title = 'Your Health Pro plan' limit 1), '/manage/' || :'peak' || '/plan', '...and it opens their Plan & billing page');

-- ---- Invoice details ------------------------------------------------------
set role authenticated;
select t.as_user('00000000-0000-0000-0000-00000005a006');
select t.fails($$select public.save_billing_settings('{"issuer_name":"Me"}')$$, 'Only the Health Pro team');
select t.as_user('00000000-0000-0000-0000-00000005a002');
select t.fails($$select public.save_billing_settings('{"issuer_name":"Health Pro","issuer_email":"nope"}')$$, 'real email');
select public.save_billing_settings('{"issuer_name":" Health  Pro ","issuer_email":"Team@HealthPro.bt","how_to_pay":"mBoB 200000000 (Test)","days_to_pay":10}');
select t.eq((select concat_ws('|', issuer_name, issuer_email, how_to_pay, days_to_pay) from public.billing_settings),
            'Health Pro|team@healthpro.bt|mBoB 200000000 (Test)|10', 'the invoice details are kept, tidied');

-- ---- Invoices -------------------------------------------------------------
reset role;
select public.email_configure('https://abc.supabase.co/functions/v1/send-email');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-00000005a003');
select t.fails(format('select public.create_subscription_invoice(%L)', jsonb_build_object('organisation_id', :'peak_org')),
               'Only the Health Pro team');
select t.as_user('00000000-0000-0000-0000-00000005a002');
select t.fails($$select public.create_subscription_invoice('{}')$$, 'Choose the organisation');
select t.fails(format('select public.create_subscription_invoice(%L)', jsonb_build_object('organisation_id', :'peak_org',
                      'due_on', (:'today'::date - 1)::text)), 'It is due on the day');
select public.create_subscription_invoice(jsonb_build_object('organisation_id', :'peak_org', 'send', true)) as inv1 \gset
select t.eq((select concat_ws('|', public.invoice_number(invoice_no), plan_name, billing_period, amount,
                              period_start = public.bhutan_today() + 14, period_end = (public.bhutan_today() + 14 + interval '1 month')::date,
                              due_on = public.bhutan_today() + 10, bill_to_name, bill_to_email, bill_to_phone, sent_count, created_by_name)
             from public.subscription_invoices where id = :'inv1'),
            'INV-0001|Growth (billing)|month|1500.00|t|t|t|Pema Owner|billing.pema@x.bt|+97517005001|1|Sonam Accounts',
            'numbered; its plan, price and next month from where it is paid until; due in the days to pay; for its owner');
select t.fails(format('select public.create_subscription_invoice(%L)', jsonb_build_object('organisation_id', :'peak_org')),
               'INV-0001 is already for that time');
reset role;
select t.eq((select body from public.notifications where user_id = '00000000-0000-0000-0000-00000005a004'
             and title = 'Invoice INV-0001 from Health Pro'),
            format('Nu. 1,500 for Growth (billing), %s to %s. Please pay by %s.', public.billing_day(public.bhutan_today() + 14),
                   public.billing_day((public.bhutan_today() + 14 + interval '1 month')::date), public.billing_day(public.bhutan_today() + 10)),
            'sent: the owner is told what to pay and by when');
select t.eq((select string_agg(to_email || '/' || (data ->> 'number') || '/' || (data ->> 'how_to_pay'), ',')
             from private.email_outbox where kind = 'plan_invoice'),
            'billing.pema@x.bt/INV-0001/mBoB 200000000 (Test)', '...and emailed it, with how to pay');

set role authenticated;
select t.as_user('00000000-0000-0000-0000-00000005a004');
select t.eq((select jsonb_array_length(public.organisation_plan_of_venue(:'peak') -> 'invoices')), 1, 'the owner sees their invoice');
select t.eq((select public.organisation_plan_of_venue(:'peak') -> 'invoices' -> 0 ? 'void_reason'), false, '...not the team''s notes');
select t.eq((select public.organisation_plan_of_venue(:'peak') -> 'billing' ->> 'how_to_pay'), 'mBoB 200000000 (Test)', '...and how to pay');

-- Never changed, never deleted.
reset role;
select t.fails(format('update public.subscription_invoices set amount = 1 where id = %L', :'inv1'), 'never changed');
select t.fails(format('delete from public.subscription_invoices where id = %L', :'inv1'), 'never deleted');

-- ---- Reminders ------------------------------------------------------------
-- The daily job runs as no one.
select t.as_user(null);
select t.eq(public.organisation_plan_reminders(), 1, 'one plan runs out in 14 days; the free plan is never reminded');
select t.eq(public.organisation_plan_reminders(), 0, 'nothing is said twice');
select t.eq((select body from public.notifications where user_id = '00000000-0000-0000-0000-00000005a004' and title = 'Your plan renews soon'),
            format('Growth (billing) plan runs out on %s (in 14 days). Please pay invoice INV-0001 (Nu. 1,500) by %s.',
                   public.billing_day(public.bhutan_today() + 14), public.billing_day(public.bhutan_today() + 10)),
            'the owner is reminded, with the invoice to pay');
select t.eq((select body from public.notifications where user_id = '00000000-0000-0000-0000-00000005a003' and title = 'Plan renews in 14 days'),
            format('Peak Billing Gym: Growth (billing) runs out on %s. Invoice INV-0001 (Nu. 1,500) is open.',
                   public.billing_day(public.bhutan_today() + 14)),
            'the team is told too');
select t.eq((select count(*) from private.email_outbox where kind = 'plan_reminder' and to_email = 'billing.pema@x.bt')::int, 1,
            'the owner is emailed the reminder');

-- ---- Paying an invoice ----------------------------------------------------
select organisation_id as lagoon_org from public.venues where id = :'lagoon' \gset
set role authenticated;
select t.as_user('00000000-0000-0000-0000-00000005a002');
select t.fails(format('select public.record_subscription_payment(%L)', jsonb_build_object('organisation_id', :'peak_org',
                      'invoice_id', :'inv1', 'amount', 1000)), 'less than the invoice');
select t.fails(format('select public.record_subscription_payment(%L)', jsonb_build_object('organisation_id', :'lagoon_org',
                      'invoice_id', :'inv1', 'amount', 1500)), 'for another organisation');
select public.record_subscription_payment(jsonb_build_object(
  'organisation_id', :'peak_org', 'invoice_id', :'inv1', 'plan_id', '00000000-0000-0000-0000-00000005ab01', 'amount', 1500,
  'period_start', (public.bhutan_today() + 14)::text, 'method', 'mbob')) as pay1 \gset
select t.eq((select (payment_id = :'pay1') and paid_at is not null from public.subscription_invoices where id = :'inv1'), true,
            'the invoice is paid by it');
select t.eq((select concat_ws('|', standing, paid_until = (public.bhutan_today() + 14 + interval '1 month')::date)
             from public.organisation_billing() where id = :'peak_org'), 'paid_up|t', 'paid up a month further');
select t.fails(format('select public.send_subscription_invoice(%L)', :'inv1'), 'paid already');
select t.fails(format('select public.void_subscription_invoice(%L, %L)', :'inv1', 'Wrong'), 'void its payment first');
reset role;
select t.eq((select body like 'Health Pro received Nu. 1,500 (HP-%) for invoice INV-0001. Your plan is paid until '
                              || public.billing_day((public.bhutan_today() + 14 + interval '1 month')::date) || '. Thank you.'
             from public.notifications where user_id = '00000000-0000-0000-0000-00000005a004' and title = 'Payment received'),
            true, 'the owner is told it came in, and until when they are paid');

-- Voiding the payment opens the invoice again; then it can be voided.
set role authenticated;
select t.as_user('00000000-0000-0000-0000-00000005a002');
select public.void_subscription_payment(:'pay1', 'Recorded against the wrong place');
select t.eq((select payment_id is null and paid_at is null from public.subscription_invoices where id = :'inv1'), true,
            'its payment voided, the invoice is open again');
select t.fails(format('select public.void_subscription_invoice(%L, %L)', :'inv1', 'x'), 'Say why');
select public.void_subscription_invoice(:'inv1', 'Agreed a discount: sending a new one');
select t.fails(format('select public.void_subscription_invoice(%L, %L)', :'inv1', 'Again'), 'already voided');
select t.fails(format('select public.send_subscription_invoice(%L)', :'inv1'), 'voided');
reset role;
select t.eq((select body from public.notifications where user_id = '00000000-0000-0000-0000-00000005a004' and title = 'Invoice INV-0001 cancelled'),
            'Health Pro cancelled invoice INV-0001 (Nu. 1,500). You don''t need to pay it.', 'the owner is told it is cancelled');

-- ---- Overdue --------------------------------------------------------------
set role authenticated;
select t.as_user('00000000-0000-0000-0000-00000005a002');
select public.create_subscription_invoice(jsonb_build_object('organisation_id', :'peak_org', 'amount', 1200,
  'issued_on', (:'today'::date - 20)::text, 'due_on', (:'today'::date - 1)::text, 'bill_to_email', 'accounts@peak.bt')) as inv2 \gset
select t.eq((select concat_ws('|', public.invoice_number(invoice_no), amount, bill_to_email, sent_count) from public.subscription_invoices where id = :'inv2'),
            'INV-0002|1200.00|accounts@peak.bt|0', 'the next number; made, not sent yet');
select t.eq((select public.send_subscription_invoice(:'inv2')), '{"told": 1, "emailed": 2}'::jsonb,
            'sent: the owner told, and emailed with the invoice''s own address');
reset role;
select t.as_user(null);
select t.eq(public.organisation_plan_reminders(), 1, 'the day after it was due, unpaid');
select t.eq((select body from public.notifications where user_id = '00000000-0000-0000-0000-00000005a004' and title = 'Invoice overdue'),
            format('Invoice INV-0002 (Nu. 1,200) was due on %s. Please pay it to keep your plan.', public.billing_day(public.bhutan_today() - 1)),
            'the owner is told it is overdue');
select t.eq((select count(*) from public.notifications where user_id = '00000000-0000-0000-0000-00000005a002' and title = 'Invoice overdue')::int,
            1, 'and the team');

-- ---- Taking it off its plan -----------------------------------------------
set role authenticated;
select t.as_user('00000000-0000-0000-0000-00000005a002');
select public.set_organisation_plan(:'peak_org', '{"none": true}');
select t.eq((select standing from public.organisation_billing() where id = :'peak_org'), 'no_plan', 'no plan now');

-- ---- Cleaning up ----------------------------------------------------------
reset role;
select public.email_configure(null);
set session_replication_role = replica;
delete from public.subscription_invoices;
delete from public.subscription_payments;
set session_replication_role = default;
delete from private.email_outbox where kind like 'plan_%';
delete from private.organisation_plan_reminders;
delete from public.notifications where user_id::text like '00000000-0000-0000-0000-00000005a%';
update public.organisations set plan_id = null where plan_id::text like '00000000-0000-0000-0000-00000005ab%';
delete from public.organisation_plans where id::text like '00000000-0000-0000-0000-00000005ab%';
do $$ begin raise notice 'ALL ORGANISATION BILLING CHECKS PASSED'; end $$;
