-- GST at the counter (20261222000001): runs after scenario_test.sql (it uses its t.* helpers).
-- Owner Yeshi runs GST Wellness with desk Karma; Ugyen runs another place. Prices are before GST, and 5% (or the
-- rate the owner sets) is added once the owner turns GST on with the organisation's TPN; an exempt item (a physio
-- session) is left out.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000d5001', 'gst.owner@wellness.bt', '{"full_name":"Yeshi Owner"}'),
  ('00000000-0000-0000-0000-0000000d5002', 'gst.desk@wellness.bt', '{"full_name":"Karma Desk"}'),
  ('00000000-0000-0000-0000-0000000d5003', 'gst.other@wellness.bt', '{"full_name":"Ugyen Other"}');
set role authenticated;

select t.as_user('00000000-0000-0000-0000-0000000d5001');
select public.register_venue('{"type":"gym","name":"GST Wellness","dzongkhag":"Thimphu","phone":"+97517400001"}') as shop \gset
select public.add_venue_staff(:'shop', 'gst.desk@wellness.bt', 'staff');
select public.sales_set_pin(:'shop', '00000000-0000-0000-0000-0000000d5002', '4826');
select public.sales_save_item(:'shop', null, '{"name":"Bottled water","price":30}') as water \gset
select public.sales_save_item(:'shop', null, '{"name":"Physio session","price":500,"gst_exempt":true}') as physio \gset
select t.as_user('00000000-0000-0000-0000-0000000d5003');
select public.register_venue('{"type":"gym","name":"GST Other","dzongkhag":"Thimphu","phone":"+97517400002"}') as other \gset

-- ---- The sum: 5% of what is left to pay of the taxable part, to the nearest Ngultrum (half up) ----
select t.eq(public.sales_gst_of(30, 30, 0, 5), 2, '1.50 rounds up to 2');
select t.eq(public.sales_gst_of(20, 20, 0, 5), 1, 'Nu. 20 takes Nu. 1');
select t.eq(public.sales_gst_of(29, 29, 0, 5), 1, '1.45 rounds down to 1');
select t.eq(public.sales_gst_of(590, 90, 30, 5), 4, 'the discount comes off the taxable part in proportion');
select t.eq(public.sales_gst_of(500, 0, 0, 5), 0, 'nothing taxable, no GST');
select t.eq(public.sales_gst_of(30, 30, 0, 0), 0, 'no GST at 0%');

-- ---- The price list: an item can be left out of GST; an edit without it keeps it ------------
select t.as_user('00000000-0000-0000-0000-0000000d5001');
select t.eq((select string_agg(name || ':' || gst_exempt, ',' order by name) from public.sales_items where venue_id = :'shop'),
            'Bottled water:false,Physio session:true', 'the physio session is exempt');
select public.sales_save_item(:'shop', :'physio', '{"name":"Physio session","price":550}');
select t.eq((select price || ' ' || gst_exempt from public.sales_items where id = :'physio'), '550 true',
            'an edit from an older app keeps it exempt');
select public.sales_save_item(:'shop', :'physio', '{"name":"Physio session","price":500,"gst_exempt":true}');

-- ---- Only the owner turns GST on, and only with the TPN -----------------------------------
select t.as_user('00000000-0000-0000-0000-0000000d5002');
select t.eq(public.sales_gst(:'shop'), '{"rate": 0, "gst_rate": 5, "gst_number": null, "registered": false, "memberships": false, "included": false}'::jsonb,
            'no GST until the owner says so; Bhutan''s 5% ready');
select t.fails(format($$select public.sales_set_gst(%L, true, 'BAB12345')$$, :'shop'), 'Only the owner');
select t.fails('select count(*) from public.sales_settings', 'permission denied');
select public.sales_open_shift(:'shop', 0, '4826')->>'shift_id' as shift \gset
-- Before GST: the price as it is.
select public.sales_record_sale(:'shop', format('{"lines":[{"item_id":"%s","quantity":1}],"method":"cash"}', :'water')::jsonb) as plain \gset
select t.eq((select subtotal || '+' || gst || '=' || total || ' ' || gst_rate || ' ' || coalesce(gst_number, '-')
             from public.sales where id = :'plain'), '30+0=30 0 -', 'no GST, no TPN');

select t.as_user('00000000-0000-0000-0000-0000000d5001');
select t.fails(format($$select public.sales_set_gst(%L, true, null)$$, :'shop'), 'TPN');
select t.fails(format($$select public.sales_set_gst(%L, true, 'B!')$$, :'shop'), 'TPN as on your GST registration');
select t.fails(format($$select public.sales_set_gst(%L, true, 'BAB12345', 0)$$, :'shop'), 'from 1 to 30');
select t.fails(format($$select public.sales_set_gst(%L, true, 'BAB12345', 31)$$, :'shop'), 'from 1 to 30');
select public.sales_set_gst(:'shop', true, ' bab 12345 ');
select t.eq(public.sales_gst(:'shop'), '{"rate": 5, "gst_rate": 5, "gst_number": "BAB12345", "registered": true, "memberships": false, "included": false}'::jsonb,
            'on at 5%, with the TPN tidied');

-- ---- Selling with GST ---------------------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000d5002');
select t.eq((public.sales_gst(:'shop') ->> 'rate')::int, 5, 'the desk sees it too');
-- 3 waters (90, taxable) and a physio session (500, exempt), 30 off: 560 to pay, GST on 90 x 560/590 = 85.42 is 4.27, so 4.
select t.fails(format($$select public.sales_record_sale(%L, '{"lines":[{"item_id":"%s","quantity":3},{"item_id":"%s","quantity":1}],"discount":30,"expected_total":560}')$$,
                      :'shop', :'water', :'physio'), 'now comes to Nu. 564');
select public.sales_record_sale(:'shop', format(
  '{"lines":[{"item_id":"%s","quantity":3},{"item_id":"%s","quantity":1}],"discount":30,"method":"cash","expected_total":564}',
  :'water', :'physio')::jsonb) as taxed \gset
select t.eq((select subtotal || '-' || discount || '+' || gst || '=' || total || ' at ' || gst_rate || '% ' || gst_number
             from public.sales where id = :'taxed'), '590-30+4=564 at 5% BAB12345', 'GST on the taxable part, with the TPN');
select t.eq((select string_agg(name || ':' || gst_exempt, ',' order by name) from public.sale_lines where sale_id = :'taxed'),
            'Bottled water:false,Physio session:true', 'each line says whether it was taxed');
-- Something not on the list: taxed unless marked exempt.
select public.sales_record_sale(:'shop', '{"lines":[{"name":"Consultation","price":200,"quantity":1,"gst_exempt":true}],"method":"mbob"}') as exempt \gset
select public.sales_record_sale(:'shop', '{"lines":[{"name":"Towel","price":100,"quantity":1}],"method":"mbob"}') as towel \gset
select t.eq((select string_agg(subtotal || '+' || gst || '=' || total, ',' order by created_at) from public.sales
             where id in (:'exempt', :'towel')), '200+0=200,100+5=105', 'something else is taxed unless exempt');

-- The owner sets another rate: later sales take it; a change without a rate keeps it.
select t.as_user('00000000-0000-0000-0000-0000000d5001');
select public.sales_set_gst(:'shop', true, 'BAB12345', 7);
select public.sales_set_gst(:'shop', true, 'BAB12345');
select t.eq((public.sales_gst(:'shop') ->> 'rate')::int, 7, 'a change without a rate keeps 7%');
select t.as_user('00000000-0000-0000-0000-0000000d5002');
select public.sales_record_sale(:'shop', '{"lines":[{"name":"Towel","price":100,"quantity":1}],"method":"mbob","expected_total":107}') as at7 \gset
select t.eq((select gst || ' at ' || gst_rate || '% = ' || total from public.sales where id = :'at7'), '7 at 7% = 107', 'charged at 7%');
select t.eq((select gst_rate from public.sales where id = :'towel'), 5, 'the sale before keeps 5%');
select t.fails(format($$select public.sales_record_sale(%L, '{"lines":[{"item_id":"%s","quantity":1}],"discount":30}')$$, :'shop', :'water'),
               'whole price');

reset role;
select t.eq((select p.amount from public.sales s join public.payments p on p.id = s.payment_id where s.id = :'taxed'), 564,
            'the payment is the total with GST');
select t.fails($$update public.sales set gst = gst + 1 where gst > 0$$, 'sales_total_adds_up');
set role authenticated;

-- ---- The drawer expects the GST it took in cash -------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000d5002');
select t.eq((public.sales_close_shift(:'shift', 594, '4826')->>'difference')::int, 0, 'cash 30 + 564 matches');

-- ---- Turning GST off changes later sales only, and keeps the TPN ---------------------------------
select t.as_user('00000000-0000-0000-0000-0000000d5001');
select public.sales_set_gst(:'shop', false, 'BAB12345');
select t.eq(public.sales_gst(:'shop'), '{"rate": 0, "gst_rate": 7, "gst_number": "BAB12345", "registered": false, "memberships": false, "included": false}'::jsonb,
            'off, the TPN and rate kept');
select t.eq((select gst || ' ' || gst_number from public.sales where id = :'taxed'), '4 BAB12345', 'a sale keeps the GST it was charged');

-- ---- The GST report (20270101000005): by rate, a discount split, voided at 0; purchases' GST ---------------
select public.bhutan_today() as today, date_trunc('month', public.bhutan_today())::date as month \gset
select t.eq((select string_agg(rate || '%:' || taxable || '/' || untaxed || '/' || gst || 'x' || count, ' ' order by rate)
             from jsonb_to_recordset(public.sales_gst_report(:'shop', :'month', :'today') -> 'sales') x(rate int, taxable int, untaxed int, gst int, count int)),
            '0%:0/30/0x1 5%:185/675/9x3 7%:100/0/7x1', 'sales with and without GST, by rate');
select t.eq((select sum(taxable + untaxed + gst) from public.sales_gst_lines(:'shop', :'month', :'today')),
            (select sum(total) from public.sales where venue_id = :'shop' and status = 'completed')::numeric, 'the receipts add up to what was taken');
select public.sales_void_sale(:'at7', 'Wrong one');
select t.eq((select voided || ' ' || gst || ' ' || taxable from public.sales_gst_lines(:'shop', :'month', :'today') where ref_id = :'at7'), 'true 0 0', 'a voided one is listed at 0');
select t.fails(format($$select public.sales_save_gst_purchase(%L, null, '{"on_day":"%s","supplier":"Druk","supplier_tpn":"T 1234","invoice_no":"7","amount":100,"gst":5,"claim":6}')$$, :'shop', :'today'), 'claim more');
select t.fails(format($$select public.sales_save_gst_purchase(%L, null, '{"on_day":"%s","supplier":"Druk","supplier_tpn":"T 1234","invoice_no":"7","amount":100,"gst":500}')$$, :'shop', :'today'), 'less than the amount');
select t.fails(format($$select public.sales_save_gst_purchase(%L, null, '{"on_day":"%s","supplier":"Druk","invoice_no":"7","amount":100,"gst":5}')$$, :'shop', :'today'), 'TPN');
select public.sales_save_gst_purchase(:'shop', null, jsonb_build_object('on_day', :'today', 'supplier', 'Druk', 'supplier_tpn', 't 1234', 'invoice_no', 'a7', 'amount', 100, 'gst', 5)) as bill \gset
select t.fails(format($$select public.sales_save_gst_purchase(%L, null, '{"on_day":"%s","supplier":"Druk","supplier_tpn":"T1234","invoice_no":"A7","amount":100,"gst":5}')$$, :'shop', :'today'), 'claimed once');
select public.sales_save_gst_purchase(:'shop', :'bill', jsonb_build_object('on_day', :'today', 'supplier', 'Druk', 'supplier_tpn', 'T1234', 'invoice_no', 'A7', 'amount', 100, 'gst', 5, 'claim', 3));
select t.eq(public.gym_gst(:'shop', :'month'), jsonb_build_array(jsonb_build_object('month', :'month'::date, 'charged', 9, 'claimed', 3)), 'what the profit leaves out');
select t.eq((select (a ->> 'charged') || ' ' || (a ->> 'claimed') || ' ' || (a ->> 'closing') from (select public.sales_gst_report(:'shop', :'month', :'today') -> 'account' as a) x), '9 3 6', 'GST to pay');
select public.sales_delete_gst_purchase(:'bill');

-- ---- Prices with GST in them (20270101000007), put back after ------------------------------------------------
select t.eq(array[public.sales_gst_in(105, 105, 0, 5), public.sales_gst_in(500, 0, 0, 5), public.sales_gst_in(590, 90, 30, 5)], array[5, 0, 4], 'the GST inside a price');
begin;
select public.sales_set_gst(:'shop', true, 'BAB12345', 5, null, true);
select public.sales_set_gst(:'shop', true, 'BAB12345');
select t.eq((public.sales_gst(:'shop') ->> 'included')::boolean, true, 'on, and kept by a change that doesn''t say');
select t.as_user('00000000-0000-0000-0000-0000000d5002');
select public.sales_open_shift(:'shop', 0, '4826');
select public.sales_record_sale(:'shop', '{"lines":[{"name":"Robe","price":1050,"quantity":1}],"method":"cash","expected_total":1050}') as robe \gset
select public.sales_record_sale(:'shop', '{"lines":[{"name":"Robe","price":105,"quantity":2},{"name":"Physio","price":500,"quantity":1,"gst_exempt":true}],"discount":71,"method":"cash","expected_total":639}') as mixed \gset
select t.eq((select string_agg(subtotal || '-' || discount || '=' || total || ' incl ' || gst, ', ' order by total desc) from public.sales where id in (:'robe', :'mixed')),
            '1050-0=1050 incl 50, 710-71=639 incl 9', 'the price is what they pay, the GST in it');
select t.fails($$select public.sales_record_sale('$$ || :'shop' || $$', '{"lines":[{"name":"Robe","price":100,"quantity":1}],"method":"cash","expected_total":105}')$$, 'now comes to Nu. 100');
select t.as_user('00000000-0000-0000-0000-0000000d5001');
select t.eq((select string_agg(taxable || '/' || untaxed || '/' || gst, ', ' order by taxable desc) from public.sales_gst_lines(:'shop', :'month', :'today') where ref_id in (:'robe', :'mixed')),
            '1000/0/50, 180/450/9', 'the report: before GST, and adding up to what was paid');
select t.eq(public.gym_gst(:'shop', :'month') -> 0 ->> 'charged', '68', 'left out of the profit: 9 before, and 59');
rollback;

-- ---- Every price raised by GST (20270101000008), put back after --------------------------------------------------
select t.fails(format('select public.sales_raise_prices_by_gst(%L, 7)', :'shop'), 'Turn on Charge GST');
begin;
select public.sales_set_gst(:'shop', true, 'BAB12345', 5);
select t.eq((select (p ->> 'exempt') || ' ' || (p -> 'items' -> 0 ->> 'name') || ' ' || (p -> 'items' -> 0 ->> 'price') || ' ' || (p -> 'items' -> 0 ->> 'new_price') || ' ' || jsonb_array_length(p -> 'items')
             from public.sales_gst_prices(:'shop') p), '1 Bottled water 30 32 1', 'looked over first: 31.50 is 32');
select t.eq((select price from public.sales_items where id = :'water'), 30, 'looking changes nothing');
select t.fails(format('select public.sales_raise_prices_by_gst(%L, 7)', :'shop'), 'rate has just changed');
select t.eq(public.sales_raise_prices_by_gst(:'shop', 5), 1, 'one raised');
select t.eq((select string_agg(price::text, ' ' order by name) from public.sales_items where venue_id = :'shop'), '32 500', 'the exempt one is left');
select t.eq((public.sales_gst(:'shop') ->> 'included')::boolean, true, 'and the prices include it: nothing is added on top');
select t.fails(format('select public.sales_raise_prices_by_gst(%L, 5, true)', :'shop'), 'already include');
select public.sales_set_gst(:'shop', true, 'BAB12345', 5, null, false);
select t.fails(format('select public.sales_raise_prices_by_gst(%L, 5)', :'shop'), 'already raised');
select t.eq(public.sales_raise_prices_by_gst(:'shop', 5, true), 1, 'a second time only when meant');
rollback;
select t.as_user('00000000-0000-0000-0000-0000000d5002');
select t.fails(format('select public.sales_gst_prices(%L)', :'shop'), 'Only the owner');
select t.fails(format('select public.sales_raise_prices_by_gst(%L, 5)', :'shop'), 'Only the owner');
select t.as_user('00000000-0000-0000-0000-0000000d5001');

-- ---- Membership fees (20270101000006): only once the owner says so, in the fee, kept by each payment -------
create function pg_temp.fee(pay uuid) returns text language sql security definer as $$
  select amount || ':' || gst || '@' || gst_rate || ' ' || coalesce(gst_number, '-') from public.payments where id = pay $$;
grant execute on function pg_temp.fee(uuid) to authenticated;
select public.gym_save_plan(:'shop', null, 'Monthly', null, 30, 1050, true) as plan \gset
select public.gym_register_member(:'shop', jsonb_build_object('full_name', 'Dema Fee', 'phone', '17600771', 'joined_on', :'today'), :'plan', 1, 1050, 'cash', null) -> 'membership' ->> 'payment_id' as before \gset
reset role;
select gym_member_id as member from public.gym_subscriptions where payment_id = :'before' \gset
set role authenticated;
select public.sales_set_gst(:'shop', true, 'BAB12345', 5);
select public.gym_renew_member(:'member', :'plan', 1, 1050, 'cash') ->> 'payment_id' as off \gset
select t.eq(pg_temp.fee(:'before') || ', ' || pg_temp.fee(:'off'), '1050:0@0 -, 1050:0@0 -', 'GST on at the counter leaves the fees alone');
select public.sales_set_gst(:'shop', true, 'BAB12345', 5, true);
select public.sales_set_gst(:'shop', true, 'BAB12345', 5);
select t.eq((public.sales_gst(:'shop') ->> 'memberships')::boolean, true, 'on, and kept by a change that doesn''t say');
select public.gym_renew_member(:'member', :'plan', 1, 1050, 'cash') ->> 'payment_id' as fee \gset
select t.eq(pg_temp.fee(:'fee'), '1050:50@5 BAB12345', 'the fee is the same, 50 of it GST');
select t.eq((select (r ->> 'amount') || ' ' || (r ->> 'gst') || ' ' || (r ->> 'gst_rate') || ' ' || (r ->> 'gst_number') from public.gym_payment_receipt(:'fee') r), '1050 50 5 BAB12345', 'the receipt says so');
-- On credit, then paid in parts: the parts share the 50.
select public.gym_renew_member(:'member', :'plan', 1, 1050, 'credit', null, null, null, jsonb_build_object('due_on', :'today'::date + 9)) ->> 'payment_id' as owed \gset
select public.settle_credit(:'owed', 'cash', null, 333) as part \gset
select t.eq(pg_temp.fee(:'part') || ', ' || pg_temp.fee(:'owed'), '333:16@5 BAB12345, 717:34@5 BAB12345', 'a part takes its share');
-- Turned off again: the part of it paid later still has its GST; a new fee has none.
select public.sales_set_gst(:'shop', true, 'BAB12345', 5, false);
select public.settle_credit(:'owed', 'cash', null, 17) as part2 \gset
select public.settle_credit(:'owed', 'cash');
select t.eq(pg_temp.fee(:'part2') || ', ' || pg_temp.fee(:'owed'), '17:1@5 BAB12345, 700:33@5 BAB12345', 'what was sold with GST keeps it');
select public.gym_renew_member(:'member', :'plan', 1, 1050, 'cash') ->> 'payment_id' as later \gset
select t.eq(pg_temp.fee(:'later'), '1050:0@0 -', 'a later fee has none');
select t.eq((select string_agg(rate || '%:' || taxable || '/' || untaxed || '/' || gst || 'x' || count, ' ' order by rate)
             from jsonb_to_recordset(public.sales_gst_report(:'shop', :'month', :'today') -> 'sales') x(kind text, rate int, taxable int, untaxed int, gst int, count int) where kind = 'membership'),
            '0%:0/3150/0x3 5%:2000/0/100x4', 'the report has the fees, without their GST');
select t.eq(public.gym_gst(:'shop', :'month') -> 0 ->> 'charged', '109', 'the profit leaves it out: 9 at the counter, 100 in the fees');
select t.eq((select (a ->> 'charged') || ' ' || (a ->> 'closing') from (select public.sales_gst_report(:'shop', :'month', :'today') -> 'account' as a) x), '109 109', 'and it is GST to pay');
select t.as_user('00000000-0000-0000-0000-0000000d5002');
select t.fails(format('select public.sales_gst_report(%L, %L, %L)', :'shop', :'month', :'today'), 'managing sales');
select t.fails(format('select public.sales_delete_gst_purchase(%L)', :'bill'), 'isn''t there');
select t.fails('select count(*) from public.gst_purchases', 'permission denied');

-- ---- Another organisation sees none of it -----------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000d5003');
select t.fails(format($$select public.sales_gst(%L)$$, :'shop'), 'sales counter');
select t.fails(format($$select public.sales_set_gst(%L, true, 'XYZ99999')$$, :'shop'), 'Only the owner');
select t.fails(format('select public.sales_gst_report(%L, %L, %L)', :'shop', :'month', :'today'), 'managing sales');
select t.fails(format('select public.gym_gst(%L, %L)', :'shop', :'month'), 'payments and income');
select t.eq((public.sales_gst(:'other') ->> 'registered')::boolean, false, 'their own GST is apart');

reset role;
do $$ begin raise notice 'ALL SALES GST CHECKS PASSED'; end $$;
