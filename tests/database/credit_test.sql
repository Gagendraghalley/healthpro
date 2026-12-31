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
select public.gym_renew_member(:'deki', :'plan', 1, 1500, 'credit', credit => jsonb_build_object('due_on', public.bhutan_today() + 10)) ->> 'payment_id' as owed \gset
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
  '{"lines":[{"item_id":"%s","quantity":1}],"method":"credit","credit":{"due_on":"%s"},"customer_name":"Pema"}', :'water', public.bhutan_today() + 10)::jsonb) as tab \gset
select payment_id as tab_payment from public.sales where id = :'tab' \gset
select public.sales_record_sale(:'gym', format(
  '{"lines":[{"item_id":"%s","quantity":1}],"method":"credit","credit":{"due_on":"%s"},"member_id":"%s"}', :'water', public.bhutan_today() + 10, :'deki')::jsonb) as tab2 \gset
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
  '{"lines":[{"item_id":"%s","quantity":1}],"method":"credit","credit":{"due_on":"%s"},"customer_name":"Sonam"}', :'water', public.bhutan_today() + 10)::jsonb) as tab3 \gset
select payment_id as tab3_payment from public.sales where id = :'tab3' \gset
select t.as_user('00000000-0000-0000-0000-0000000a7c01');
select public.sales_void_sale(:'tab3', 'Rang up by mistake');
select t.as_user('00000000-0000-0000-0000-0000000a7c02');
select t.fails(format($$select public.settle_credit(%L, 'cash')$$, :'tab3_payment'), 'voided');
select t.as_user('00000000-0000-0000-0000-0000000a7c03');
select t.fails(format($$select public.settle_credit(%L, 'cash')$$, :'tab3_payment'), 'sales counter');

-- ---- Split: part now, the rest on credit by a date (20261231000001) ------------------------------
select t.as_user('00000000-0000-0000-0000-0000000a7c02');
select t.fails(format($$select public.gym_renew_member(%L, %L, 1, 1500, 'credit')$$, :'deki', :'plan'), 'to be paid by');
select t.fails(format($$select public.gym_renew_member(%L, %L, 1, 1500, 'credit', credit => jsonb_build_object('due_on', public.bhutan_today() - 1))$$,
                      :'deki', :'plan'), 'before today');
select t.fails(format($$select public.gym_renew_member(%L, %L, 1, 1500, 'credit',
                        credit => jsonb_build_object('due_on', public.bhutan_today(), 'paid_now', 1500, 'paid_now_method', 'cash'))$$,
                      :'deki', :'plan'), 'less than the total');
select t.fails(format($$select public.gym_renew_member(%L, %L, 1, 1500, 'credit',
                        credit => jsonb_build_object('due_on', public.bhutan_today(), 'paid_now', 1000, 'paid_now_method', 'credit'))$$,
                      :'deki', :'plan'), 'part they pay now');
select public.gym_renew_member(:'deki', :'plan', 10, 15000, 'credit', 'Pays on salary day', credit => jsonb_build_object(
  'due_on', public.bhutan_today() + 15, 'paid_now', 10000, 'paid_now_method', 'bank', 'paid_now_reference', 'JRN 77')) as split \gset
reset role;
select t.eq((select string_agg(method || ' ' || amount || ' ' || coalesce((due_on - public.bhutan_today())::text, '-') || ' ' || reference, ', ' order by amount desc)
             from public.payments where reference_id = (:'split'::jsonb ->> 'subscription_id')::uuid),
            'bank 10000 - JRN 77, credit 5000 15 Pays on salary day', '15,000: 10,000 received now, 5,000 on credit with its date');
select t.eq((select price from public.gym_subscriptions where id = (:'split'::jsonb ->> 'subscription_id')::uuid), 15000,
            'the package keeps its whole price');
select t.eq((select count(*) from public.gym_audit_log where venue_id = :'gym' and details like '%Nu. 5,000 on credit, to pay by%')::int,
            1, 'the activity log says by when');
set role authenticated;
select t.eq((select (r ->> 'amount') || ' ' || (r -> 'other_part' ->> 'amount') || ' ' || (r -> 'other_part' ->> 'method')
             from public.gym_payment_receipt((:'split'::jsonb ->> 'payment_id')::uuid) r), '5000 10000 bank',
            'the receipt of what is owed says what was paid');
select public.settle_credit((:'split'::jsonb ->> 'payment_id')::uuid, 'cash');

-- A new member, registered on a split.
select public.gym_register_member(:'gym', jsonb_build_object('full_name', 'Karma Split', 'phone', '17320012', 'joined_on', public.bhutan_today(),
  'credit', jsonb_build_object('due_on', public.bhutan_today() + 5, 'paid_now', 500, 'paid_now_method', 'cash')),
  :'plan', 1, 1500, 'credit') -> 'membership' ->> 'subscription_id' as reg \gset
reset role;
select t.eq((select string_agg(method || ' ' || amount, ', ' order by method) from public.payments where reference_id = :'reg'),
            'cash 500, credit 1000', 'registering takes a split too');
set role authenticated;

-- At the counter, in the drawer opened above with nothing in it.
select id as shift2 from public.sales_shifts where venue_id = :'gym' and closed_at is null \gset
select t.fails(format($$select public.sales_record_sale(%L, '{"lines":[{"item_id":"%s","quantity":1}],"method":"credit","customer_name":"Pema"}')$$,
                      :'gym', :'water'), 'to be paid by');
select public.sales_record_sale(:'gym', format(
  '{"lines":[{"item_id":"%s","quantity":1}],"method":"credit","customer_name":"Pema","credit":{"due_on":"%s","paid_now":50,"paid_now_method":"cash"}}',
  :'water', public.bhutan_today() + 3)::jsonb) as part \gset
select payment_id as part_payment, paid_now_payment_id as part_now from public.sales where id = :'part' \gset
reset role;
select t.eq((select total || ' ' || paid_now || ' ' || paid_now_method from public.sales where id = :'part'), '80 50 cash', 'one sale, part paid');
select t.eq((select string_agg(method || ' ' || amount, ', ' order by method) from public.payments where reference_id = :'part'),
            'cash 50, credit 30', 'its two payments');
select t.eq(public.sales_expected_cash(:'shift2'), 50, 'the cash paid now is in the drawer');
set role authenticated;
select public.settle_credit(:'part_payment', 'cash');
select t.eq((select public.credit_cash(s) from public.sales_shifts s where s.id = :'shift2'), 30, 'only the rest is credit paid in cash');
reset role;
select t.eq(public.sales_expected_cash(:'shift2'), 80, 'and the drawer holds the whole price');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000a7c01');
select public.sales_void_sale(:'part', 'Returned the water');
reset role;
select t.eq((select count(*) from public.payments where id in (:'part_payment', :'part_now') and status = 'refunded')::int, 2,
            'voiding gives both parts back');
select t.eq(public.sales_expected_cash(:'shift2'), 0, 'and the drawer its cash');
set role authenticated;

-- ---- Split by method: 100 by bank, the rest in cash (20261231000003) ---------------------------
select t.as_user('00000000-0000-0000-0000-0000000a7c02');
select t.fails(format($$select public.gym_renew_member(%L, %L, 1, 1500, 'split')$$, :'deki', :'plan'), 'by each method');
select t.fails(format($$select public.gym_renew_member(%L, %L, 1, 1500, 'split', credit => '{"paid":[{"method":"cash","amount":1400},{"method":"bank","amount":200}]}')$$,
                      :'deki', :'plan'), 'more than the total');
select t.fails(format($$select public.gym_renew_member(%L, %L, 1, 1500, 'split', credit => '{"paid":[{"method":"cash","amount":1400}]}')$$,
                      :'deki', :'plan'), 'to be paid by');
select public.gym_renew_member(:'deki', :'plan', 1, 1500, 'split',
  credit => '{"paid":[{"method":"bank","amount":100,"reference":"JRN 5"},{"method":"cash","amount":1400}]}') as two \gset
reset role;
select t.eq((select string_agg(method || ' ' || amount || coalesce(' ' || reference, ''), ', ' order by amount) from public.payments
             where reference_id = (:'two'::jsonb ->> 'subscription_id')::uuid), 'bank 100 JRN 5, cash 1400', 'paid two ways, nothing on credit');
set role authenticated;
select t.eq((select (r ->> 'amount') || ' + ' || (r -> 'other_parts' -> 0 ->> 'amount') from public.gym_payment_receipt((:'two'::jsonb ->> 'payment_id')::uuid) r),
            '1400 + 100', 'its receipt lists the other part');
select public.gym_renew_member(:'deki', :'plan', 1, 1500, 'split', credit => jsonb_build_object('due_on', public.bhutan_today() + 4,
  'paid', '[{"method":"bank","amount":100},{"method":"cash","amount":900}]'::jsonb)) as three \gset
reset role;
select t.eq((select string_agg(method || ' ' || amount, ', ' order by amount) from public.payments
             where reference_id = (:'three'::jsonb ->> 'subscription_id')::uuid), 'bank 100, credit 500, cash 900', 'two ways and the rest on credit');
select public.sales_expected_cash(:'shift2') as before \gset
set role authenticated;
select public.sales_record_sale(:'gym', format(
  '{"lines":[{"item_id":"%s","quantity":1}],"method":"split","credit":{"paid":[{"method":"cash","amount":60},{"method":"bank","amount":20,"reference":"J8"}]}}',
  :'water')::jsonb) as both \gset
select public.sales_record_sale(:'gym', format(
  '{"lines":[{"item_id":"%s","quantity":1}],"method":"split","credit":{"paid":[{"method":"bank","amount":80,"reference":"J9"}]}}', :'water')::jsonb) as one \gset
reset role;
select t.eq((select method || ' ' || total || ' ' || paid_now || ' ' || jsonb_array_length(paid_parts) from public.sales where id = :'both'),
            'cash 80 0 2', 'a counter sale paid two ways, with no customer needed');
select t.eq((select method || ' ' || reference || ' ' || jsonb_array_length(paid_parts) from public.sales where id = :'one'), 'bank J9 0',
            'one part that is all of it is a plain payment');
select t.eq(public.sales_expected_cash(:'shift2') - :'before'::int, 60, 'only its cash is in the drawer');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000a7c01');
select public.sales_void_sale(:'both', 'Returned it');
reset role;
select t.eq((select count(*) from public.payments where reference_id = :'both' and status = 'refunded')::int, 2, 'voiding gives every part back');
set role authenticated;

-- ---- A discount by percentage (20261231000005) ---------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000a7c02');
select t.fails(format($$select public.sales_record_sale(%L, '{"lines":[{"item_id":"%s","quantity":1}],"method":"cash","discount_percent":100}')$$,
                      :'gym', :'water'), '1 to 99');
select public.sales_record_sale(:'gym', format('{"lines":[{"item_id":"%s","quantity":1}],"method":"cash","discount":8,"discount_percent":10,"expected_total":72}',
  :'water')::jsonb) as tenth \gset
select public.sales_record_sale(:'gym', format('{"lines":[{"item_id":"%s","quantity":1}],"method":"cash","discount":8,"discount_percent":0}',
  :'water')::jsonb) as eight \gset
reset role;
select t.eq((select string_agg(discount || ' ' || coalesce(discount_percent::text, '-') || ' ' || total, ', ' order by discount_percent nulls last)
             from public.sales where id in (:'tenth', :'eight')), '8 10 72, 8 - 72', 'the percentage is kept, for its receipt; an amount has none');
set role authenticated;

-- ---- Receivables: each client's credit (20261231000002) -----------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000a7c01');
select t.eq((select sum((e ->> 'amount')::int) || ' of ' || max((e ->> 'total')::int) from jsonb_array_elements(public.gym_receivables(:'gym')) e
             where e ->> 'name' = 'Karma Split' and e ->> 'paid_at' is null), '1000 of 1500', 'what Karma still owes, of the whole package');
select t.eq((select count(distinct e ->> 'client_key') || ' ' || string_agg(distinct e ->> 'module_key', ',')
             from jsonb_array_elements(public.gym_receivables(:'gym')) e where e ->> 'name' = 'Deki Credit'),
            '1 gym_membership,sales_counter', 'a member''s packages and counter sales are one client''s');
select t.eq((select count(*) from jsonb_array_elements(public.gym_receivables(:'gym')) e where e ->> 'name' = 'Sonam')::int, 0,
            'a voided sale is nobody''s debt');
select t.eq((select concat_ws('|', e ->> 'kind', (e -> 'parts' -> 0 ->> 'amount'), (e ->> 'start_date') is not null, (e ->> 'recorded_by') is not null)
             from jsonb_array_elements(public.gym_receivables(:'gym')) e where e ->> 'name' = 'Karma Split' and e ->> 'paid_at' is null limit 1),
            'package|500|t|t', 'a receivable says what was paid then, the package''s days and who sold it');
select t.eq((select bool_and((select sum((i ->> 'amount')::int) from jsonb_array_elements(e -> 'items') i) = (e ->> 'full_price')::int)
             from jsonb_array_elements(public.gym_receivables(:'gym')) e where e ->> 'kind' = 'sale'), true, 'a sale lists every item, coming to its full price');
select t.as_user('00000000-0000-0000-0000-0000000a7c03');
select t.fails(format('select public.gym_receivables(%L)', :'gym'), 'payments and income');

-- ---- Paid off bit by bit (20261231000016) ----------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000a7c02');
select public.gym_renew_member(:'deki', :'plan', 1, 1500, 'credit', credit => jsonb_build_object('due_on', public.bhutan_today() + 10)) as bits \gset
select :'bits'::jsonb ->> 'payment_id' as bit, :'bits'::jsonb ->> 'subscription_id' as bit_sub \gset
select t.fails(format($$select public.settle_credit(%L, 'cash', null, 1501)$$, :'bit'), 'Nu. 1500 is owed');
select t.fails(format($$select public.settle_credit(%L, 'cash', null, 0)$$, :'bit'), 'enter that or less');
select public.settle_credit(:'bit', 'bank', 'JRN 90', 700) as bit_paid \gset
reset role;
select t.eq((select string_agg(amount || ' ' || coalesce(credit_paid_method || ' ' || credit_paid_reference, 'owed') || ' ' || part_paid, ', ' order by amount)
             from public.payments where reference_id = :'bit_sub'), '700 bank JRN 90 0, 800 owed 700', 'half paid: 700 received, 800 still owed');
select t.eq((select count(distinct (created_at, due_on)) || ' ' || count(distinct receipt_no) from public.payments where reference_id = :'bit_sub'),
            '1 2', 'sold and due the same day, a receipt number each');
select t.eq((select string_agg(summary, ', ') from public.gym_audit_log where venue_id = :'gym' and summary like '%(part of a credit)'),
            'Received Nu. 700 from Deki Credit (part of a credit)', 'one line in the activity log');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000a7c01');
select t.eq((select string_agg(concat_ws(' ', e ->> 'total', e ->> 'amount', e ->> 'whole_total', e ->> 'credit_total', jsonb_array_length(e -> 'paid_since')), ', '
                               order by (e ->> 'amount')::int)
             from jsonb_array_elements(public.gym_receivables(:'gym')) e where :'bit' in (e ->> 'payment_id', e ->> 'part_of')),
            '700 700 1500 1500 0, 800 800 1500 1500 1', 'the report''s lines add up to the package, and say what was paid since');
select t.as_user('00000000-0000-0000-0000-0000000a7c02');
select public.settle_credit(:'bit', 'cash', null, 300);
select t.fails(format($$select public.settle_credit(%L, 'cash', null, 800)$$, :'bit'), 'Nu. 500 is owed');
select public.settle_credit(:'bit', 'cash');
select t.fails(format($$select public.settle_credit(%L, 'cash', null, 1)$$, :'bit'), 'already paid');
select t.fails(format($$select public.settle_credit(%L, 'cash', null, 1)$$, :'bit_paid'), 'already paid');
reset role;
select t.eq((select sum(amount) || ' ' || count(*) filter (where credit_paid_at is null) from public.payments where reference_id = :'bit_sub'), '1500 0', 'three goes, all paid');
set role authenticated;

-- At the counter: 80, 20 of it now in cash, then 25 and the last 35.
reset role;
select public.sales_expected_cash(:'shift2') as was \gset
set role authenticated;
select public.sales_record_sale(:'gym', format(
  '{"lines":[{"item_id":"%s","quantity":1}],"method":"credit","customer_name":"Pema","credit":{"due_on":"%s","paid_now":20,"paid_now_method":"cash"}}',
  :'water', public.bhutan_today() + 3)::jsonb) as bs \gset
select payment_id as bsp from public.sales where id = :'bs' \gset
select public.settle_credit(:'bsp', 'cash', null, 25);
select t.eq((select (credit_paid_at is null) || ' ' || jsonb_array_length(credit_parts) || ' ' || (credit_parts -> 0 ->> 'amount') from public.sales where id = :'bs'),
            'true 1 25', 'the sale keeps the part, and is still owed');
reset role;
select t.eq(public.sales_expected_cash(:'shift2') - :was, 45, 'what was paid is in the drawer, no more');
set role authenticated;
select public.settle_credit(:'bsp', 'cash', null, 35);
reset role;
select t.eq(public.sales_expected_cash(:'shift2') - :was, 80, 'then the whole price');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000a7c01');
select t.eq((select sum((e ->> 'total')::int) || ' ' || sum((e ->> 'amount')::int) || ' ' || count(*) filter (where e ->> 'what' = 'Water')
             from jsonb_array_elements(public.gym_receivables(:'gym')) e where :'bsp' in (e ->> 'payment_id', e ->> 'part_of')), '80 60 2', 'both lines are that sale');
select public.sales_void_sale(:'bs', 'Returned it');
reset role;
select t.eq(public.sales_expected_cash(:'shift2') - :was, 0, 'voided: every part goes back');
select t.eq((select count(*) from public.payments where reference_id = :'bs' and status = 'completed')::int, 0, 'and none of its payments stands');

-- A new day for the rest (20261231000017): a package, then a counter sale.
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000a7c02');
select public.gym_renew_member(:'deki', :'plan', 1, 1500, 'credit', credit => jsonb_build_object('due_on', public.bhutan_today() + 10)) ->> 'payment_id' as later \gset
select t.fails(format($$select public.settle_credit(%L, 'cash', null, 500, public.bhutan_today() - 1)$$, :'later'), 'before today');
select t.fails(format($$select public.settle_credit(%L, 'cash', null, 500, public.bhutan_today() + 731)$$, :'later'), 'within two years');
select public.settle_credit(:'later', 'cash', null, 500, public.bhutan_today() + 20) as later_part \gset
reset role;
select t.eq((select string_agg(amount || ' ' || (due_on - public.bhutan_today()), ', ' order by amount) from public.payments where id in (:'later', :'later_part')),
            '500 10, 1000 20', 'the rest has its new day, the part paid keeps its own');
select t.eq((select count(*) from public.gym_audit_log where venue_id = :'gym' and summary like 'Received Nu. 500 from Deki Credit%'
             and details like '%the rest, Nu. 1,000, now due %, not %')::int, 1, 'the activity log says so');
-- Overdue, and no new day agreed: it stays as it was.
update public.payments set due_on = public.bhutan_today() - 3 where id = :'later';
set role authenticated;
select public.settle_credit(:'later', 'cash', null, 100, public.bhutan_today() - 3);
select public.settle_credit(:'later', 'cash', null, 100);
reset role;
select t.eq((select amount || ' ' || (due_on - public.bhutan_today()) from public.payments where id = :'later'), '800 -3', 'an overdue rest stays overdue');
set role authenticated;
select public.sales_record_sale(:'gym', format(
  '{"lines":[{"item_id":"%s","quantity":1}],"method":"credit","customer_name":"Pema","credit":{"due_on":"%s"}}', :'water', public.bhutan_today() + 3)::jsonb) as ls \gset
select payment_id as lsp from public.sales where id = :'ls' \gset
select public.settle_credit(:'lsp', 'bank', null, 30, public.bhutan_today() + 9);
reset role;
select t.eq((select x.due_on - public.bhutan_today() || ' ' || (p.due_on = x.due_on) from public.sales x join public.payments p on p.id = x.payment_id where x.id = :'ls'),
            '9 true', 'a sale and its payment move together');

do $$ begin raise notice 'ALL CREDIT CHECKS PASSED'; end $$;
