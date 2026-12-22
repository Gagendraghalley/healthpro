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
select t.eq(public.sales_gst(:'shop'), '{"rate": 0, "gst_rate": 5, "gst_number": null, "registered": false}'::jsonb,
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
select t.eq(public.sales_gst(:'shop'), '{"rate": 5, "gst_rate": 5, "gst_number": "BAB12345", "registered": true}'::jsonb,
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
select t.eq(public.sales_gst(:'shop'), '{"rate": 0, "gst_rate": 7, "gst_number": "BAB12345", "registered": false}'::jsonb,
            'off, the TPN and rate kept');
select t.eq((select gst || ' ' || gst_number from public.sales where id = :'taxed'), '4 BAB12345', 'a sale keeps the GST it was charged');

-- ---- Another organisation sees none of it -----------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000d5003');
select t.fails(format($$select public.sales_gst(%L)$$, :'shop'), 'sales counter');
select t.fails(format($$select public.sales_set_gst(%L, true, 'XYZ99999')$$, :'shop'), 'Only the owner');
select t.eq((public.sales_gst(:'other') ->> 'registered')::boolean, false, 'their own GST is apart');

reset role;
do $$ begin raise notice 'ALL SALES GST CHECKS PASSED'; end $$;
