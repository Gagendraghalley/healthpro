-- The cash book and the accounts (20261231000012): runs after scenario_test.sql (it uses its t.* helpers).
-- Owner Tandin runs Books Fitness (two branches) with desk Choki; Karma runs another place.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000e0c01', 'books.owner@gym.bt', '{"full_name":"Tandin Owner"}'),
  ('00000000-0000-0000-0000-0000000e0c02', 'books.desk@gym.bt', '{"full_name":"Choki Desk"}'),
  ('00000000-0000-0000-0000-0000000e0c03', 'books.other@gym.bt', '{"full_name":"Karma Other"}');
select public.bhutan_today() as today, date_trunc('year', public.bhutan_today())::date as year \gset
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000e0c03');
select public.register_venue('{"type":"gym","name":"Books Other","dzongkhag":"Thimphu","phone":"+97517600402"}') as other \gset
select t.as_user('00000000-0000-0000-0000-0000000e0c01');
select public.register_venue('{"type":"gym","name":"Books Fitness","dzongkhag":"Thimphu","phone":"+97517600401"}') as gym \gset
reset role;
select organisation_id as org from public.venues where id = :'gym' \gset
insert into public.venues (organisation_id, type, module_key, name, dzongkhag, phone)
select organisation_id, type, module_key, 'Books Fitness Two', dzongkhag, phone from public.venues where id = :'gym' returning id as two \gset
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000e0c01');
select public.add_venue_staff(:'gym', 'books.desk@gym.bt', 'staff');
select public.sales_set_pin(:'gym', '00000000-0000-0000-0000-0000000e0c02', '4826');
select public.office_save_bank_account(:'gym', null, jsonb_build_object('bank', 'bob', 'account_name', 'Books', 'account_number', '555000222',
  'opening_balance', 200000, 'opening_on', :'today'::date - 60, 'receives_transfers', true)) as bob \gset

-- An account's balance (debit less credit) to today.
create function pg_temp.acc(gym uuid, c text) returns bigint language sql as $$
  select (x ->> 'opening')::bigint + (x ->> 'debit')::bigint - (x ->> 'credit')::bigint
  from jsonb_array_elements(public.office_accounts(gym, date_trunc('year', public.bhutan_today())::date, public.bhutan_today())) x where x ->> 'code' = c $$;
create function pg_temp.cash(gym uuid, b uuid) returns bigint language sql as $$
  select (x ->> 'balance')::bigint from jsonb_array_elements(public.office_cash_book(gym, null, public.bhutan_today(), public.bhutan_today()) -> 'branches') x where x ->> 'id' = b::text $$;
-- The books agree: debits are credits; cash, bank and stock are what their own pages say.
create function pg_temp.agree(gym uuid, what text) returns void language plpgsql as $$
begin
  perform t.eq((select sum((x ->> 'opening')::bigint + (x ->> 'debit')::bigint - (x ->> 'credit')::bigint)
                from jsonb_array_elements(public.office_accounts(gym, public.bhutan_today(), public.bhutan_today())) x), 0::numeric, what || ': it balances');
  perform t.eq(pg_temp.acc(gym, '1000'), (select sum((x ->> 'balance')::bigint)::bigint
    from jsonb_array_elements(public.office_cash_book(gym, null, public.bhutan_today(), public.bhutan_today()) -> 'branches') x), what || ': cash');
  perform t.eq((select sum(pg_temp.acc(gym, '1010:' || (a -> 'account' ->> 'id'))) from jsonb_array_elements(public.office_bank_balances(gym) -> 'accounts') a),
               (select sum((a ->> 'balance')::bigint) from jsonb_array_elements(public.office_bank_balances(gym) -> 'accounts') a), what || ': bank');
  perform t.eq(pg_temp.acc(gym, '1200'), (select coalesce(sum((i ->> 'value')::bigint), 0)::bigint from jsonb_array_elements(public.office_stock(gym) -> 'items') i), what || ': stock');
end $$;
grant execute on all functions in schema pg_temp to authenticated;
select pg_temp.agree(:'gym', 'empty');
select t.eq(pg_temp.acc(:'gym', '3000'), -200000::bigint, 'the bank''s opening balance is capital');

-- ---- Cash at the start, and entries ----------------------------------------------------------------------
select public.office_save_cash_opening(:'gym', :'gym', :'today'::date - 30, 5000);
select t.fails(format($$select public.office_save_cash_entry(%L, null, '{"branch_id":"%s","kind":"owner_in","amount":10,"on_day":"%s"}')$$, :'gym', :'gym', :'today'::date - 31), 'before the cash book starts');
select public.office_save_cash_entry(:'gym', null, jsonb_build_object('branch_id', :'gym', 'kind', 'owner_in', 'amount', 1000, 'on_day', :'today'));
select public.office_save_cash_entry(:'gym', null, jsonb_build_object('branch_id', :'gym', 'kind', 'branch_out', 'to_branch_id', :'two', 'amount', 700, 'on_day', :'today')) as move \gset
select t.fails(format($$select public.office_save_cash_entry(%L, null, '{"branch_id":"%s","to_branch_id":"%s","kind":"branch_out","amount":10,"on_day":"%s"}')$$, :'gym', :'gym', :'gym', :'today'), 'other branch');
select t.eq(pg_temp.cash(:'gym', :'gym') || ' ' || pg_temp.cash(:'gym', :'two'), '5300 700', 'each branch its own cash');
select public.office_save_cash_entry(:'gym', null, jsonb_build_object('branch_id', :'gym', 'kind', 'count', 'amount', 5250, 'on_day', :'today'));
select t.eq(pg_temp.cash(:'gym', :'gym'), 5250::bigint, 'counted 50 short');
select t.eq(public.office_save_cash_entry(:'gym', null, jsonb_build_object('branch_id', :'gym', 'kind', 'count', 'amount', 5250, 'on_day', :'today')), null::uuid, 'nothing to put right');
select t.eq(pg_temp.acc(:'gym', '5960'), 50::bigint, 'in cash short or over');
select pg_temp.agree(:'gym', 'cash entries');

-- ---- Bank and cash -----------------------------------------------------------------------------------------
select public.office_save_bank_entry(:'bob', null, jsonb_build_object('kind', 'deposit', 'entry_on', :'today', 'amount', 250));
select public.office_save_bank_entry(:'bob', null, jsonb_build_object('kind', 'withdrawal', 'entry_on', :'today', 'amount', 300, 'cash_branch_id', :'two'));
select t.eq(pg_temp.cash(:'gym', :'gym') || ' ' || pg_temp.cash(:'gym', :'two'), '5000 1000', 'the main branch''s cash, or the one chosen');
select public.office_save_bank_entry(:'bob', null, jsonb_build_object('kind', 'charges', 'entry_on', :'today', 'amount', 40));
select public.office_save_bank_entry(:'bob', null, jsonb_build_object('kind', 'money_in', 'entry_on', :'today', 'amount', 9000, 'against', 'loan'));
select public.office_save_bank_entry(:'bob', null, jsonb_build_object('kind', 'money_in', 'entry_on', :'today', 'amount', 60)) as unsorted \gset
select t.eq(pg_temp.acc(:'gym', '3900'), -60::bigint, 'to be sorted');
select public.office_save_bank_entry(:'bob', :'unsorted', jsonb_build_object('kind', 'money_in', 'entry_on', :'today', 'amount', 60, 'against', 'other_income'));
select t.fails(format($$select public.office_save_bank_entry(%L, null, '{"kind":"money_in","entry_on":"%s","amount":60,"against":"x"}')$$, :'bob', :'today'), 'what it was for');
select t.eq(pg_temp.acc(:'gym', '3900') || ' ' || pg_temp.acc(:'gym', '2300') || ' ' || pg_temp.acc(:'gym', '4020') || ' ' || pg_temp.acc(:'gym', '5180'), '0 -9000 -60 40', 'sorted; a loan; bank charges once');
select pg_temp.agree(:'gym', 'bank entries');

-- ---- Counter: GST, credit, split, a void, stock and the drawer -----------------------------------------------
select public.sales_set_gst(:'gym', true, 'TPN00123');
select public.sales_save_item(:'gym', null, '{"name":"Shake","price":100}') as shake \gset
select public.office_save_stock_item(:'gym', null, jsonb_build_object('name', 'Shake', 'sales_item_id', :'shake', 'opening_quantity', 20, 'opening_cost', 40)) as st \gset
select t.as_user('00000000-0000-0000-0000-0000000e0c02');
select public.sales_open_shift(:'gym', 500, '4826') ->> 'shift_id' as shift \gset
select public.sales_record_sale(:'gym', format('{"lines":[{"item_id":"%s","quantity":2}],"method":"cash"}', :'shake')::jsonb);
select public.sales_record_sale(:'gym', format('{"lines":[{"item_id":"%s","quantity":1}],"method":"bank","reference":"J1"}', :'shake')::jsonb);
select public.sales_record_sale(:'gym', format('{"lines":[{"item_id":"%s","quantity":1}],"method":"cash"}', :'shake')::jsonb) as void \gset
select t.fails(format('select public.office_cash_book(%L, null, %L, %L)', :'gym', :'today', :'today'), 'bank book');
select t.as_user('00000000-0000-0000-0000-0000000e0c01');
select public.sales_void_sale(:'void', 'Wrong one');
select t.eq(pg_temp.acc(:'gym', '4010') || ' ' || pg_temp.acc(:'gym', '2100') || ' ' || pg_temp.acc(:'gym', '5000'), '-300 -15 120', 'sales without GST, GST to pay, what they cost');
select pg_temp.agree(:'gym', 'counter');

-- ---- A purchase: on credit, paid out of the drawer --------------------------------------------------------------
select public.office_save_supplier(:'gym', null, '{"name":"Books Traders"}') as sup \gset
select public.office_save_purchase_order(:'gym', null, jsonb_build_object('supplier_id', :'sup', 'category', 'supplies', 'ordered_on', :'today', 'lines',
  '[{"name":"Shake","quantity":5,"unit_price":30,"to_stock":true},{"name":"Bags","quantity":1,"unit_price":50}]'::jsonb)) as po \gset
create function pg_temp.line(gym uuid, po uuid, pos int) returns text language sql as $$
  select x -> 'lines' -> (pos - 1) ->> 'id' from jsonb_array_elements(public.office_purchases(gym) -> 'orders') x where x ->> 'id' = po::text $$;
select pg_temp.line(:'gym', :'po', 1) as l1, pg_temp.line(:'gym', :'po', 2) as l2 \gset
select public.office_confirm_purchase(:'po', jsonb_build_object('confirmed_on', :'today', 'lines', jsonb_build_array(
  jsonb_build_object('line_id', :'l1', 'quantity', 5, 'unit_price', 30), jsonb_build_object('line_id', :'l2', 'quantity', 1, 'unit_price', 50))));
select public.office_receive_purchase(:'po', jsonb_build_object('on_day', :'today', 'person', 'Choki', 'lines', jsonb_build_array(jsonb_build_object('line_id', :'l1', 'quantity', 3))));
select t.eq(pg_temp.acc(:'gym', '2050'), -90::bigint, 'received before its invoice');
select public.office_invoice_purchase(:'po', jsonb_build_object('invoiced_on', :'today', 'invoice_no', 'B-1', 'method', 'credit', 'credit', jsonb_build_object('due_on', :'today'::date + 9)));
select t.eq(pg_temp.acc(:'gym', '2050') || ' ' || pg_temp.acc(:'gym', '2000') || ' ' || pg_temp.acc(:'gym', '5160'), '60 -200 50', 'two on the way, 200 owed, the bags an expense');
select public.office_receive_purchase(:'po', jsonb_build_object('on_day', :'today', 'person', 'Choki', 'lines', jsonb_build_array(
  jsonb_build_object('line_id', :'l1', 'quantity', 2), jsonb_build_object('line_id', :'l2', 'quantity', 1))));
select t.eq(pg_temp.acc(:'gym', '2050'), 0::bigint, 'all here: nothing on the way');
select pg_temp.agree(:'gym', 'purchase');
select id as exp from public.gym_expenses where source_id = :'po' \gset
select t.eq(public.office_open_drawers(:'gym') -> 0 ->> 'cash', '710', 'the drawer: 500 + 210');
select t.fails(format('select public.office_pay_expense(%L, ''bank'', null, %L)', :'exp', :'shift'), 'paid in cash');
-- Half first (20261231000016), put back after to pay it all.
begin;
select public.office_pay_expense(:'exp', 'cash', null, :'shift', 80, :'today'::date + 30);
select t.eq((select due_on from public.gym_expenses where id = :'exp'), :'today'::date + 30, 'the rest has a new day');
select t.eq(public.office_open_drawers(:'gym') -> 0 ->> 'cash', '630', 'only the 80 paid leaves the drawer');
select t.eq(pg_temp.acc(:'gym', '2000') || ' ' || pg_temp.acc(:'gym', '2050'), '-120 0', '120 still owed, nothing else moved');
select pg_temp.agree(:'gym', 'part paid');
rollback;
select public.office_pay_expense(:'exp', 'cash', null, :'shift');
select t.eq(public.office_open_drawers(:'gym') -> 0 ->> 'cash', '510', '200 paid out of it');
select t.eq((select public.cash_paid_out(s) from public.sales_shifts s where s.id = :'shift'), 200, 'the counter sees it');
select public.office_pay_from_drawer(:'exp', null);
select public.office_pay_from_drawer(:'exp', :'shift');
select t.fails(format($$select public.office_record_stock(%L, '{"kind":"bought","quantity":1,"amount":511,"method":"cash","drawer_id":"%s","on_day":"%s"}')$$, :'st', :'shift', :'today'), 'not enough');
select t.eq(pg_temp.cash(:'gym', :'gym'), 5010::bigint, '5,000 + 210 - 200');
select t.as_user('00000000-0000-0000-0000-0000000e0c02');
select t.eq(public.sales_close_shift(:'shift', 500, '4826') ->> 'difference', '-10', 'closed 10 short');
select t.as_user('00000000-0000-0000-0000-0000000e0c01');
select t.eq(pg_temp.cash(:'gym', :'gym'), 5000::bigint, 'the cash book too');
select t.fails(format('select public.office_pay_from_drawer(%L, null)', :'exp'), 'closed and counted');
select pg_temp.agree(:'gym', 'drawer');

-- ---- Sent back after it was paid: the refund into the bank ----------------------------------------------------------
select public.office_return_purchase(:'po', jsonb_build_object('on_day', :'today', 'person', 'Choki', 'note', 'Bad', 'lines', jsonb_build_array(jsonb_build_object('line_id', :'l1', 'quantity', 1)))) as pr \gset
select public.office_credit_purchase_return(:'pr', jsonb_build_object('credited_on', :'today', 'amount', 30, 'refund_method', 'bank'));
select t.eq(pg_temp.acc(:'gym', '1300') || ' ' || pg_temp.acc(:'gym', '2050') || ' ' || pg_temp.acc(:'gym', '3900'), '0 0 0', 'the refund came in');
select pg_temp.agree(:'gym', 'refund');

-- ---- Assets: with a rate on the balance sheet; sold --------------------------------------------------------------------
select public.office_save_asset_rated(:'gym', null, jsonb_build_object('name', 'Bike', 'category', 'machine', 'quantity', 1, 'unit_cost', 12000,
  'bought_on', :'today'::date - 20, 'depreciation_rate', '10', 'record_expense', true, 'method', 'bank')) as bike \gset
select t.eq(pg_temp.acc(:'gym', '1500') || ' ' || pg_temp.acc(:'gym', '5130'), '12000 0', 'an asset, not an expense');
select t.eq(pg_temp.acc(:'gym', '1590'), -pg_temp.acc(:'gym', '5900'), 'what it lost');
select public.office_save_asset_rated(:'gym', null, jsonb_build_object('name', 'Old bench', 'category', 'machine', 'quantity', 1, 'unit_cost', 2400,
  'bought_on', :'today'::date - 400, 'depreciation_rate', '10'));
select pg_temp.agree(:'gym', 'assets');
select public.office_record_asset_event(:'bike', jsonb_build_object('kind', 'disposed', 'happened_on', :'today', 'amount', 13000, 'note', 'Sold'));
select t.eq(pg_temp.acc(:'gym', '1500') || ' ' || pg_temp.acc(:'gym', '1300'), '2400 13000', 'it left; its price is to come in');
select public.office_save_cash_entry(:'gym', null, jsonb_build_object('branch_id', :'gym', 'kind', 'asset_sale_in', 'amount', 13000, 'on_day', :'today'));
select t.eq(pg_temp.acc(:'gym', '1300'), 0::bigint, 'it came in');
select pg_temp.agree(:'gym', 'asset sold');

-- Assets sent back to the supplier are not sold (20270101000009): one with a rate, and part of a set without.
select pg_temp.acc(:'gym', '4020') as other_before, pg_temp.acc(:'gym', '1500') as assets_before, pg_temp.acc(:'gym', '5130') as spent_before \gset
select public.office_save_purchase_order(:'gym', null, jsonb_build_object('supplier_id', :'sup', 'category', 'equipment', 'ordered_on', :'today', 'lines',
  '[{"name":"Rower","asset_category":"machine","quantity":1,"unit_price":6000,"depreciation_rate":"10"},{"name":"Pad","asset_category":"equipment","quantity":4,"unit_price":100}]'::jsonb)) as po2 \gset
select pg_temp.line(:'gym', :'po2', 1) as r1, pg_temp.line(:'gym', :'po2', 2) as r2 \gset
select public.office_confirm_purchase(:'po2', jsonb_build_object('confirmed_on', :'today', 'lines', jsonb_build_array(
  jsonb_build_object('line_id', :'r1', 'quantity', 1, 'unit_price', 6000), jsonb_build_object('line_id', :'r2', 'quantity', 4, 'unit_price', 100))));
select public.office_invoice_purchase(:'po2', jsonb_build_object('invoiced_on', :'today', 'invoice_no', 'B-2', 'method', 'bank'));
select public.office_receive_purchase(:'po2', jsonb_build_object('on_day', :'today', 'person', 'Choki', 'lines', jsonb_build_array(
  jsonb_build_object('line_id', :'r1', 'quantity', 1), jsonb_build_object('line_id', :'r2', 'quantity', 4))));
select public.office_return_purchase(:'po2', jsonb_build_object('on_day', :'today', 'person', 'Choki', 'note', 'Faulty', 'lines', jsonb_build_array(
  jsonb_build_object('line_id', :'r1', 'quantity', 1), jsonb_build_object('line_id', :'r2', 'quantity', 2)))) as pr2 \gset
select public.office_credit_purchase_return(:'pr2', jsonb_build_object('credited_on', :'today', 'amount', 6200, 'refund_method', 'bank'));
select t.eq(pg_temp.acc(:'gym', '4020') - :other_before || ' ' || pg_temp.acc(:'gym', '1300'), '0 0', 'sent back: no income, nothing more to come in');
select t.eq(pg_temp.acc(:'gym', '1500') - :assets_before || ' ' || pg_temp.acc(:'gym', '5130') - :spent_before || ' ' || pg_temp.acc(:'gym', '2050'), '0 200 0', 'only the two pads kept cost anything');
select pg_temp.agree(:'gym', 'assets sent back');
-- One of those kept, sold later, is still income.
select public.office_record_asset_event((select id from public.office_assets where purchase_line_id = :'r2' and status = 'in_use'),
  jsonb_build_object('kind', 'disposed', 'happened_on', :'today', 'quantity', 1, 'amount', 50, 'note', 'Sold'));
select t.eq(pg_temp.acc(:'gym', '4020') - :other_before || ' ' || pg_temp.acc(:'gym', '1300'), '-50 50', 'a kept one sold is income');
select public.office_save_cash_entry(:'gym', null, jsonb_build_object('branch_id', :'gym', 'kind', 'asset_sale_in', 'amount', 50, 'on_day', :'today'));

-- One without a rate was an expense; what it is sold for is income (20270101000005).
select public.office_save_asset_rated(:'gym', null, jsonb_build_object('name', 'Table', 'category', 'machine', 'quantity', 1, 'unit_cost', 5000,
  'bought_on', :'today'::date - 20, 'record_expense', true, 'method', 'bank')) as tbl \gset
select pg_temp.acc(:'gym', '4020') as other_before \gset
select public.office_record_asset_event(:'tbl', jsonb_build_object('kind', 'disposed', 'happened_on', :'today', 'amount', 3000, 'note', 'Sold'));
select t.eq(pg_temp.acc(:'gym', '4020') - :other_before || ' ' || pg_temp.acc(:'gym', '1300'), '-3000 3000', 'sold without a rate: income, to come in');
select public.office_save_cash_entry(:'gym', null, jsonb_build_object('branch_id', :'gym', 'kind', 'asset_sale_in', 'amount', 3000, 'on_day', :'today'));
select t.eq(pg_temp.acc(:'gym', '1300'), 0::bigint, 'its money came in');
select pg_temp.agree(:'gym', 'asset without a rate sold');

-- ---- GST: the report is the account; a purchase's GST comes off; paid over (20270101000005) --------------------------------------
create function pg_temp.gst(gym uuid) returns jsonb language sql as $$
  select public.sales_gst_report(gym, date_trunc('month', public.bhutan_today())::date, public.bhutan_today()) $$;
grant execute on function pg_temp.gst(uuid) to authenticated;
select t.eq((pg_temp.gst(:'gym') -> 'account') - 'lines', '{"opening":0,"charged":15,"claimed":0,"paid":0,"closing":15}'::jsonb, 'GST charged is GST to pay');
select public.sales_save_gst_purchase(:'gym', null, jsonb_build_object('on_day', :'today', 'supplier', 'Books  Traders', 'supplier_tpn', 'tac 0001', 'invoice_no', 'B-1',
  'amount', 200, 'gst', 10, 'claim', 8)) as gp \gset
select t.eq(pg_temp.acc(:'gym', '2100') || ' ' || pg_temp.acc(:'gym', '5970'), '-7 -8', 'claimed: less to pay, less spent');
select public.office_save_cash_entry(:'gym', null, jsonb_build_object('branch_id', :'gym', 'kind', 'gst_out', 'amount', 5, 'on_day', :'today'));
select t.eq((pg_temp.gst(:'gym') -> 'account') - 'lines', '{"opening":0,"charged":15,"claimed":8,"paid":5,"closing":2}'::jsonb, 'and what is paid over');
select t.eq(pg_temp.acc(:'gym', '2100'), -2::bigint, 'as in the accounts');
select pg_temp.agree(:'gym', 'GST');
-- A membership fee with GST in it (20270101000006), put back after.
begin;
select public.sales_set_gst(:'gym', true, 'TPN00123', 5, true);
select pg_temp.acc(:'gym', '4000') as fees_before \gset
select public.gym_save_plan(:'gym', null, 'Fee with GST', null, 30, 2100, true) as fee_plan \gset
select public.gym_register_member(:'gym', jsonb_build_object('full_name', 'Books Fee', 'phone', '17600772', 'joined_on', :'today'), :'fee_plan', 1, 2100, 'cash', null);
select t.eq(pg_temp.acc(:'gym', '4000') - :fees_before || ' ' || pg_temp.acc(:'gym', '2100'), '-2000 -102', 'a fee of 2,100: 2,000 earned, 100 to pay over');
select t.eq((pg_temp.gst(:'gym') -> 'account') - 'lines', '{"opening":0,"charged":115,"claimed":8,"paid":5,"closing":102}'::jsonb, 'the report has it');
select pg_temp.agree(:'gym', 'a fee with GST');
rollback;
-- A counter price with GST in it (20270101000007), put back after.
begin;
select public.sales_set_gst(:'gym', true, 'TPN00123', 5, null, true);
select pg_temp.acc(:'gym', '4010') as sales_before \gset
select (i ->> 'takings')::bigint as takings_before from jsonb_array_elements(public.office_stock(:'gym') -> 'items') i where i ->> 'id' = :'st' \gset
select t.as_user('00000000-0000-0000-0000-0000000e0c02');
select public.sales_open_shift(:'gym', 0, '4826');
select public.sales_record_sale(:'gym', format('{"lines":[{"item_id":"%s","quantity":1}],"method":"cash","expected_total":100}', :'shake')::jsonb);
select t.as_user('00000000-0000-0000-0000-0000000e0c01');
select t.eq(pg_temp.acc(:'gym', '4010') - :sales_before || ' ' || pg_temp.acc(:'gym', '2100'), '-95 -7', 'a price of 100: 95 earned, 5 to pay over');
select t.eq((select (i ->> 'takings')::bigint from jsonb_array_elements(public.office_stock(:'gym') -> 'items') i where i ->> 'id' = :'st') - :takings_before, 95::bigint, 'the stock''s sales leave it out');
select pg_temp.agree(:'gym', 'a price with GST');
rollback;

-- ---- The ledger and the accountant's entries -------------------------------------------------------------------------------
select t.fails(format($$select public.office_save_journal_entry(%L, '{"on_day":"%s","debit":"1000","credit":"3100","amount":5,"note":"Test"}')$$, :'gym', :'today'), 'changed in the Cash book');
select t.fails(format($$select public.office_save_journal_entry(%L, '{"on_day":"%s","debit":"5110","credit":"9","amount":5,"note":"Test"}')$$, :'gym', :'today'), 'Choose the account');
select public.office_save_journal_entry(:'gym', jsonb_build_object('on_day', :'today', 'debit', '5110', 'credit', '2000', 'amount', 900, 'note', 'Rent not billed yet')) as je \gset
select t.eq(pg_temp.acc(:'gym', '5110'), 900::bigint, 'an entry of the accountant''s own');
select t.eq((select sum(case when x ->> 'debit' = '1000' then (x ->> 'amount')::bigint else -(x ->> 'amount')::bigint end)
             from jsonb_array_elements(public.office_ledger(:'gym', '1000', '1900-01-01', :'today')) x), pg_temp.acc(:'gym', '1000')::numeric, 'the ledger adds up to the account');
select pg_temp.agree(:'gym', 'journal');
select public.office_delete_journal_entry(:'je');

-- ---- Nobody else's -----------------------------------------------------------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000e0c02');
select t.fails(format('select public.office_accounts(%L, %L, %L)', :'gym', :'today', :'today'), 'given the accounts');
select t.fails(format('select public.office_open_drawers(%L)', :'gym'), 'Only the owner');
select t.as_user('00000000-0000-0000-0000-0000000e0c03');
select t.fails(format('select public.office_ledger(%L, null, %L, %L)', :'gym', :'today', :'today'), 'given the accounts');
select t.fails(format('select public.office_delete_cash_entry(%L)', :'move'), 'isn''t there');
select t.fails(format('select public.office_pay_from_drawer(%L, null)', :'exp'), 'isn''t there');
select t.fails(format('select public.office_journal(%L)', :'org'), 'permission denied');

-- ---- Every organisation the other tests made ------------------------------------------------------------------------------------
reset role;
select t.eq((select count(*) from public.organisations o cross join lateral public.office_journal(o.id) j
             where j.on_day is null or j.venue_id is null or j.amount is null
                or not exists (select 1 from public.office_chart(o.id) c where c.code = j.debit)
                or not exists (select 1 from public.office_chart(o.id) c where c.code = j.credit)), 0::bigint, 'every entry has its day, branch and accounts');
select t.eq((select count(*) from public.office_bank_accounts a
             where a.opening_balance + (select coalesce(sum(l.money_in - l.money_out), 0) from public.office_bank_lines(a.id) l where l.on_day >= a.opening_on)
                <> (select coalesce(sum(case when j.debit = '1010:' || a.id then j.amount else -j.amount end), 0)
                    from public.office_journal(a.organisation_id) j where '1010:' || a.id in (j.debit, j.credit))), 0::bigint, 'every bank book is its account');
do $$ begin raise notice 'ALL ACCOUNTS CHECKS PASSED'; end $$;
