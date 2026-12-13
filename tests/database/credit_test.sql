-- Credit: a package or a counter sale paid later (20261213000001_credit_payments.sql): runs after
-- scenario_test.sql (it uses its t.* helpers). Owner Tashi runs Credit Gym with desk Dawa; Chimi runs
-- another place. A package sold on credit is owed until the desk marks it paid (the activity log and
-- the receipt say so); a counter sale on credit needs its customer, and its cash goes into the drawer
-- of whoever takes it.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000a7c01', 'credit.owner@gym.bt', '{"full_name":"Tashi Owner"}'),
  ('00000000-0000-0000-0000-0000000a7c02', 'credit.desk@gym.bt', '{"full_name":"Dawa Desk"}'),
  ('00000000-0000-0000-0000-0000000a7c03', 'credit.other@gym.bt', '{"full_name":"Chimi Other"}');
set role authenticated;

select t.as_user('00000000-0000-0000-0000-0000000a7c01');
select public.register_venue('{"type":"gym","name":"Credit Gym","dzongkhag":"Thimphu","phone":"+97517320001"}') as gym \gset
select public.add_venue_staff(:'gym', 'credit.desk@gym.bt', 'staff');
select public.gym_save_plan(:'gym', null, 'Monthly', null, 30, 1500, true) as plan \gset
select (public.gym_register_member(:'gym', jsonb_build_object('full_name', 'Deki Credit', 'phone', '17320011',
          'joined_on', public.bhutan_today())) ->> 'gym_member_id') as deki \gset
select public.sales_save_item(:'gym', null, '{"name":"Water","price":80}') as water \gset
select public.sales_set_pin(:'gym', '00000000-0000-0000-0000-0000000a7c02', '4826');

-- ---- A package on credit -------------------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000a7c02');
select public.gym_renew_member(:'deki', :'plan', 1, 1500, 'credit') ->> 'payment_id' as owed \gset
reset role;
select t.eq((select method || ' ' || amount || ' ' || coalesce(credit_paid_at::text, 'owed') from public.payments where id = :'owed'),
            'credit 1500 owed', 'the package is sold on credit, and owed');
select t.eq((select count(*) from public.gym_audit_log where venue_id = :'gym' and details like '%Nu. 1,500 on credit, to pay%')::int,
            1, 'the activity log says it is on credit');
set role authenticated;

select t.as_user('00000000-0000-0000-0000-0000000a7c03');
select t.fails(format($$select public.settle_credit(%L, 'cash')$$, :'owed'), 'taking payments');
select t.as_user('00000000-0000-0000-0000-0000000a7c02');
select t.fails(format($$select public.settle_credit(%L, 'credit')$$, :'owed'), 'Choose how they paid');
select t.fails(format($$select public.settle_credit(%L, 'mbob')$$, :'owed'), 'journal number');
select public.settle_credit(:'owed', 'mbob', ' 123456789 ');
reset role;
select t.eq((select credit_paid_method || ' ' || credit_paid_reference from public.payments where id = :'owed'),
            'mbob 123456789', 'paid later, with how and the journal number');
select t.eq((select method from public.payments where id = :'owed'), 'credit', 'the sale itself stays on credit');
set role authenticated;
select t.eq((public.gym_payment_receipt(:'owed') ->> 'credit_paid_method'), 'mbob', 'the receipt says how it was paid');
select t.fails(format($$select public.settle_credit(%L, 'cash')$$, :'owed'), 'already paid');
reset role;
select t.eq((select summary from public.gym_audit_log where venue_id = :'gym' and action = 'payment.credit_paid'),
            'Received Nu. 1,500 from Deki Credit (credit paid)', 'the activity log says the credit was paid');
set role authenticated;

select t.as_user('00000000-0000-0000-0000-0000000a7c02');
select public.gym_renew_member(:'deki', :'plan', 1, 1500, 'cash') ->> 'payment_id' as paid \gset
select t.fails(format($$select public.settle_credit(%L, 'cash')$$, :'paid'), 'wasn''t on credit');

-- ---- A counter sale on credit ------------------------------------------------------------------
select public.sales_open_shift(:'gym', 100, '4826') ->> 'shift_id' as shift \gset
select t.fails(format($$select public.sales_record_sale(%L, '{"lines":[{"item_id":"%s","quantity":1}],"method":"credit"}')$$,
                      :'gym', :'water'), 'needs the customer');
select public.sales_record_sale(:'gym', format(
  '{"lines":[{"item_id":"%s","quantity":1}],"method":"credit","customer_name":"Pema"}', :'water')::jsonb) as tab \gset
select payment_id as tab_payment from public.sales where id = :'tab' \gset
select public.sales_record_sale(:'gym', format(
  '{"lines":[{"item_id":"%s","quantity":1}],"method":"credit","member_id":"%s"}', :'water', :'deki')::jsonb) as tab2 \gset
select payment_id as tab2_payment from public.sales where id = :'tab2' \gset
reset role;
select t.eq(public.sales_expected_cash(:'shift'), 100, 'a sale on credit puts no cash in the drawer');
set role authenticated;
select public.settle_credit(:'tab_payment', 'cash');
reset role;
select t.eq((select credit_paid_method || ' ' || (credit_paid_shift_id = :'shift') from public.sales where id = :'tab'),
            'cash true', 'paid in cash, into the drawer that took it');
select t.eq(public.sales_expected_cash(:'shift'), 180, 'the drawer expects the cash paid for it');
set role authenticated;
select t.eq((select public.credit_cash(s) from public.sales_shifts s where s.id = :'shift'), 80,
            'the app reads the credit paid into the open drawer');
select t.as_user('00000000-0000-0000-0000-0000000a7c03');
select t.eq((select public.credit_cash(s) from public.sales_shifts s where s.id = :'shift'), null::int,
            'nobody else learns it');
select t.as_user('00000000-0000-0000-0000-0000000a7c02');

select public.sales_close_shift(:'shift', 180, '4826');
select t.fails(format($$select public.settle_credit(%L, 'cash')$$, :'tab2_payment'), 'Open your cash drawer');
select public.settle_credit(:'tab2_payment', 'bank', 'JRN 55');
reset role;
select t.eq((select credit_paid_method || ' ' || coalesce(credit_paid_shift_id::text, 'no drawer') from public.sales where id = :'tab2'),
            'bank no drawer', 'paid by bank with no drawer open');
set role authenticated;

-- A voided sale on credit is owed no more.
select public.sales_open_shift(:'gym', 0, '4826');
select public.sales_record_sale(:'gym', format(
  '{"lines":[{"item_id":"%s","quantity":1}],"method":"credit","customer_name":"Sonam"}', :'water')::jsonb) as tab3 \gset
select payment_id as tab3_payment from public.sales where id = :'tab3' \gset
select t.as_user('00000000-0000-0000-0000-0000000a7c01');
select public.sales_void_sale(:'tab3', 'Rang up by mistake');
select t.as_user('00000000-0000-0000-0000-0000000a7c02');
select t.fails(format($$select public.settle_credit(%L, 'cash')$$, :'tab3_payment'), 'voided');
select t.as_user('00000000-0000-0000-0000-0000000a7c03');
select t.fails(format($$select public.settle_credit(%L, 'cash')$$, :'tab3_payment'), 'sales counter');

do $$ begin raise notice 'ALL CREDIT CHECKS PASSED'; end $$;
