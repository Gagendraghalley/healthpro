-- Purchases (20261231000010): runs after scenario_test.sql (it uses its t.* helpers).
-- Owner Pem runs Buy Fitness with desk Lhab; Rinzin runs another place.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000e0a01', 'buy.owner@gym.bt', '{"full_name":"Pem Owner"}'),
  ('00000000-0000-0000-0000-0000000e0a02', 'buy.desk@gym.bt', '{"full_name":"Lhab Desk"}'),
  ('00000000-0000-0000-0000-0000000e0a03', 'buy.other@gym.bt', '{"full_name":"Rinzin Other"}');
select public.bhutan_today() as today \gset
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000e0a01');
select public.register_venue('{"type":"gym","name":"Buy Fitness","dzongkhag":"Thimphu","phone":"+97517600201"}') as gym \gset
select public.add_venue_staff(:'gym', 'buy.desk@gym.bt', 'staff');
select public.office_save_bank_account(:'gym', null, jsonb_build_object('bank', 'bob', 'account_name', 'Buy Fitness', 'account_number', '555000111',
  'opening_balance', 100000, 'opening_on', :'today'::date - 30, 'receives_transfers', true)) as bob \gset

create function pg_temp.o(gym uuid, no int) returns jsonb language sql as $$
  select x from jsonb_array_elements(public.office_purchases(gym) -> 'orders') x where (x ->> 'order_no')::int = no $$;
create function pg_temp.line(gym uuid, no int, pos int) returns text language sql as $$
  select pg_temp.o(gym, no) -> 'lines' -> (pos - 1) ->> 'id' $$;
grant execute on all functions in schema pg_temp to authenticated;

-- ---- Supplier and purchase order --------------------------------------------------------------------
select public.office_save_supplier(:'gym', null, '{"name":"Druk  Sports","phone":"+97517111111"}') as sup \gset
select t.fails(format($$select public.office_save_supplier(%L, null, '{"name":"druk sports"}')$$, :'gym'), 'already one of your suppliers');
select t.fails(format($$select public.office_save_purchase_order(%L, null, '{"category":"equipment","ordered_on":"2026-01-01"}')$$, :'gym'), 'Choose the supplier');
select t.fails(format($$select public.office_save_purchase_order(%L, null, '{"category":"equipment","ordered_on":"2026-01-01","supplier_id":"%s","lines":[]}')$$, :'gym', :'sup'),
               'Add what is being bought');
select public.office_save_purchase_order(:'gym', null, jsonb_build_object('supplier_id', :'sup', 'category', 'equipment', 'ordered_on', :'today'::date - 5,
  'lines', jsonb_build_array(
    jsonb_build_object('name', 'Treadmill', 'asset_category', 'machine', 'quantity', 2, 'unit_price', 60000, 'depreciation_rate', '10'),
    jsonb_build_object('name', 'Mat', 'asset_category', 'equipment', 'quantity', 10, 'unit_price', 1000)))) as po \gset
select t.eq(pg_temp.o(:'gym', 1) ->> 'id', :'po', 'the first order is number 1');
select t.fails(format($$select public.office_invoice_purchase(%L, '{"invoiced_on":"%s","invoice_no":"9"}')$$, :'po', :'today'), 'sales order first');
select t.fails(format($$select public.office_receive_purchase(%L, '{"on_day":"%s","person":"Pem"}')$$, :'po', :'today'), 'sales order first');

-- ---- The supplier's sales order: 8 mats, not 10 -----------------------------------------------------
select pg_temp.line(:'gym', 1, 1) as mill, pg_temp.line(:'gym', 1, 2) as mat \gset
select public.office_confirm_purchase(:'po', jsonb_build_object('confirmed_on', :'today'::date - 4, 'sales_order_no', 'SO-77', 'lines',
  jsonb_build_array(jsonb_build_object('line_id', :'mill', 'quantity', 2, 'unit_price', 60000),
                    jsonb_build_object('line_id', :'mat', 'quantity', 8, 'unit_price', 1000))));
select t.fails(format($$select public.office_save_purchase_order(%L, %L, '{"supplier_id":"%s","category":"equipment","ordered_on":"2026-01-01","lines":[{"name":"Mat"}]}')$$,
               :'gym', :'po', :'sup'), 'supplier has confirmed');

-- ---- The invoice, on credit: a payable --------------------------------------------------------------
select t.fails(format($$select public.office_invoice_purchase(%L, '{"invoiced_on":"%s","invoice_no":"INV-9"}')$$, :'po', :'today'), 'to be paid by');
select public.office_invoice_purchase(:'po', jsonb_build_object('invoiced_on', :'today'::date - 3, 'invoice_no', 'INV-9', 'extra', 3000, 'discount', 1000,
  'method', 'credit', 'credit', jsonb_build_object('due_on', :'today'::date + 30)));
select t.eq((select (p ->> 'name') || ' ' || (p ->> 'amount') from jsonb_array_elements(public.gym_payables(:'gym')) p), 'Druk Sports 130000', 'a payable of 128,000 + 3,000 - 1,000');
select t.eq((select category || ' ' || source from public.gym_expenses where venue_id = :'gym'), 'equipment purchase', 'in Expenses, from Purchases');
select id as exp from public.gym_expenses where venue_id = :'gym' \gset
select t.fails(format('select public.gym_delete_expense(%L)', :'exp'), 'Office → Purchases');
select t.fails(format($$select public.office_invoice_purchase(%L, '{"invoiced_on":"%s","invoice_no":"INV-9"}')$$, :'po', :'today'), 'already in');
select t.fails(format('select public.office_cancel_purchase(%L)', :'po'), 'purchase return instead');

-- ---- Received in two parts --------------------------------------------------------------------------
select public.office_receive_purchase(:'po', jsonb_build_object('on_day', :'today'::date - 2, 'person', 'Lhab', 'supplier_ref', 'DN-5', 'lines',
  jsonb_build_array(jsonb_build_object('line_id', :'mill', 'quantity', 2), jsonb_build_object('line_id', :'mat', 'quantity', 5)))) as grn \gset
select t.fails(format($$select public.office_receive_purchase(%L, '{"on_day":"%s","person":"Pem","lines":[{"line_id":"%s","quantity":4}]}')$$, :'po', :'today', :'mat'),
               'Only 3 of Mat');
select public.office_receive_purchase(:'po', jsonb_build_object('on_day', :'today', 'person', 'Lhab', 'lines',
  jsonb_build_array(jsonb_build_object('line_id', :'mat', 'quantity', 3)))) as grn2 \gset
select t.eq((select string_agg(name || ' ' || quantity || ' ' || unit_cost, ', ' order by name, quantity) from public.office_assets where supplier = 'Druk Sports'),
            'Mat 3 1000, Mat 5 1000, Treadmill 2 60000', 'in the asset register');
select t.fails(format($$select public.office_save_asset_rated(%L, (select id from public.office_assets where name = 'Treadmill' and supplier = 'Druk Sports'),
  '{"name":"Treadmill","category":"machine","quantity":2,"unit_cost":60000,"bought_on":"2026-01-01","record_expense":true}')$$, :'gym'), 'came with a purchase');
select public.office_remove_purchase_receipt(:'grn2');
select t.eq(pg_temp.o(:'gym', 1) -> 'lines' -> 1 ->> 'received', '5', 'a wrong voucher taken out');
select t.eq((select count(*) from public.office_assets where name = 'Mat' and supplier = 'Druk Sports'), 1::bigint, 'and its assets');

-- ---- Depreciation: only the treadmills of the invoice are spread ------------------------------------
select t.eq(public.gym_depreciation(:'gym', :'today') -> 'purchases' -> 0 ->> 'amount', '120000', '120,000 of the 130,000');

-- ---- Sent back while owed: comes off the payable -----------------------------------------------------
select public.office_return_purchase(:'po', jsonb_build_object('on_day', :'today', 'person', 'Lhab', 'note', 'Torn', 'lines',
  jsonb_build_array(jsonb_build_object('line_id', :'mat', 'quantity', 2)))) as pr \gset
select t.eq((select string_agg(status || ' ' || quantity, ', ' order by quantity) from public.office_assets where name = 'Mat' and supplier = 'Druk Sports'),
            'disposed 2, in_use 3', 'two mats leave the register');
select t.eq((select amount from public.gym_expenses where id = :'exp'), 130000, 'nothing off until the supplier credits it');
select t.fails(format($$select public.office_credit_purchase_return(%L, '{"credited_on":"%s","amount":130001}')$$, :'pr', :'today'), 'more than what is left');
select public.office_credit_purchase_return(:'pr', jsonb_build_object('credited_on', :'today', 'supplier_ref', 'CN-1', 'amount', 2000));
select t.eq((select amount from public.gym_expenses where id = :'exp'), 128000, 'off what is owed');
select t.fails(format($$select public.office_credit_purchase_return(%L, '{"credited_on":"%s","amount":1}')$$, :'pr', :'today'), 'already recorded');
select t.fails(format('select public.office_remove_purchase_invoice(%L)', :'po'), 'sent back');

-- ---- Paid, then a treadmill sent back: a refund into the bank ----------------------------------------
select public.settle_expense_credit(:'exp', 'bank', 'JRN1');
select public.office_return_purchase(:'po', jsonb_build_object('on_day', :'today', 'person', 'Lhab', 'note', 'Faulty', 'lines',
  jsonb_build_array(jsonb_build_object('line_id', :'mill', 'quantity', 1)))) as pr2 \gset
select t.fails(format($$select public.office_credit_purchase_return(%L, '{"credited_on":"%s","amount":60000}')$$, :'pr2', :'today'), 'choose how the supplier pays it back');
select public.office_credit_purchase_return(:'pr2', jsonb_build_object('credited_on', :'today', 'amount', 60000, 'refund_method', 'bank', 'refund_reference', 'JRN2'));
select t.eq((select amount || ' ' || returned from public.gym_expenses where id = :'exp'), '128000 60000', 'it cost 68,000 in the end');
select t.eq((select (a ->> 'balance')::int from jsonb_array_elements(public.office_bank_balances(:'gym') -> 'accounts') a), 32000, '100,000 - 128,000 + 60,000 in the bank');
select t.eq(public.gym_depreciation(:'gym', :'today') -> 'purchases' -> 0 ->> 'amount', '60000', 'one treadmill still spread');
select t.eq(jsonb_array_length(public.gym_depreciation(:'gym', :'today') -> 'months'), 1, 'and only it wears');

-- ---- Supplies, split: no assets; an order cancelled ---------------------------------------------------
select public.office_save_purchase_order(:'gym', null, jsonb_build_object('supplier_id', :'sup', 'category', 'supplies', 'ordered_on', :'today',
  'lines', '[{"name":"Towels","quantity":10,"unit_price":100}]'::jsonb)) as po2 \gset
select public.office_confirm_purchase(:'po2', jsonb_build_object('confirmed_on', :'today', 'lines',
  jsonb_build_array(jsonb_build_object('line_id', pg_temp.line(:'gym', 2, 1), 'quantity', 10, 'unit_price', 100))));
select t.fails(format($$select public.office_invoice_purchase(%L, '{"invoiced_on":"%s","invoice_no":"inv-9","method":"cash"}')$$, :'po2', :'today'), 'already recorded');
select public.office_invoice_purchase(:'po2', jsonb_build_object('invoiced_on', :'today', 'invoice_no', 'INV-10', 'method', 'split', 'credit',
  jsonb_build_object('due_on', :'today'::date + 5, 'paid', '[{"method":"cash","amount":400}]'::jsonb)));
select t.eq(jsonb_array_length(pg_temp.o(:'gym', 2) -> 'payments'), 2, 'part paid, the rest owed');
select public.office_receive_purchase(:'po2', jsonb_build_object('on_day', :'today', 'person', 'Lhab', 'lines',
  jsonb_build_array(jsonb_build_object('line_id', pg_temp.line(:'gym', 2, 1), 'quantity', 10))));
select t.eq((select count(*) from public.office_assets where name = 'Towels'), 0::bigint, 'supplies are no assets');
select public.office_return_purchase(:'po2', jsonb_build_object('on_day', :'today', 'person', 'Lhab', 'note', 'Wrong colour', 'lines',
  jsonb_build_array(jsonb_build_object('line_id', pg_temp.line(:'gym', 2, 1), 'quantity', 8)))) as pr3 \gset
select public.office_credit_purchase_return(:'pr3', jsonb_build_object('credited_on', :'today', 'amount', 800, 'refund_method', 'cash'));
select t.eq((select string_agg(amount || ' ' || returned, ', ') from public.gym_expenses where source_id = :'po2'), '400 200', '600 off what is owed, 200 paid back');
select public.office_save_purchase_order(:'gym', null, jsonb_build_object('supplier_id', :'sup', 'category', 'other', 'ordered_on', :'today',
  'lines', '[{"name":"Banner","quantity":1,"unit_price":100}]'::jsonb)) as po3 \gset
select public.office_cancel_purchase(:'po3');
select t.fails(format('select public.office_cancel_purchase(%L)', :'po3'), 'was cancelled');

-- ---- Who ----------------------------------------------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000e0a02');
select t.fails(format('select public.office_purchases(%L)', :'gym'), 'given the assets');
select t.as_user('00000000-0000-0000-0000-0000000e0a03');
select t.fails(format('select public.office_purchases(%L)', :'gym'), 'given the assets');
select t.fails(format('select public.office_cancel_purchase(%L)', :'po2'), 'isn''t there any more');
select t.fails('select count(*) from public.office_purchase_orders', 'permission denied');
reset role;
do $$ begin raise notice 'ALL PURCHASE CHECKS PASSED'; end $$;
