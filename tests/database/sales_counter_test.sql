-- Sales & counter: runs after scenario_test.sql (it uses its t.* helpers).
-- Owner Sonam runs Counter Pool with manager Pema and desk Dawa (staff: the
-- counter, not management); Kinley runs another place and must see none of it.
-- Each opens and closes a cash drawer with their own PIN, which only Sonam
-- sets; a sale needs none.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000cc001', 'sales.owner@pool.bt', '{"full_name":"Sonam Owner"}'),
  ('00000000-0000-0000-0000-0000000cc002', 'sales.manager@pool.bt', '{"full_name":"Pema Manager"}'),
  ('00000000-0000-0000-0000-0000000cc003', 'sales.desk@pool.bt', '{"full_name":"Dawa Desk"}'),
  ('00000000-0000-0000-0000-0000000cc004', 'sales.other@pool.bt', '{"full_name":"Kinley Other"}');
set role authenticated;

select t.as_user('00000000-0000-0000-0000-0000000cc001');
select public.register_venue('{"type":"gym","name":"Counter Pool","dzongkhag":"Thimphu","phone":"+97517300001"}') as pool \gset
select public.add_venue_staff(:'pool', 'sales.manager@pool.bt', 'manager');
select public.add_venue_staff(:'pool', 'sales.desk@pool.bt', 'staff');
select t.as_user('00000000-0000-0000-0000-0000000cc004');
select public.register_venue('{"type":"gym","name":"Other Counter","dzongkhag":"Thimphu","phone":"+97517300002"}') as other \gset

-- ---- The module and its rights ------------------------------------------------
select t.eq((select is_enabled from public.app_modules where key = 'sales_counter'), true, 'the module is on');
select t.eq((select string_agg(r.key || ':' || rp.permission_key, ',' order by r.key, rp.permission_key)
             from public.role_permissions rp join public.roles r on r.id = rp.role_id
             where rp.permission_key like 'sales.%' and r.organisation_id is null),
            'manager:sales.counter,manager:sales.manage,manager:sales.stock,owner:sales.counter,owner:sales.manage,owner:sales.stock,staff:sales.counter',
            'owner and manager both, the desk the counter');
set role anon;
select t.as_user(null);
select t.fails('select count(*) from public.sales', 'permission denied');
select t.fails('select count(*) from public.sales_items', 'permission denied');
set role authenticated;

-- ---- The price list ------------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000cc001');
select public.sales_save_item(:'pool', null, '{"name":"  Bottled   water ","category":"Drinks","price":30}') as water \gset
select public.sales_save_item(:'pool', null, '{"name":"Day pass","category":"Services","price":250}') as pass \gset
select t.eq((select name || '|' || category || '|' || price from public.sales_items where id = :'water'),
            'Bottled water|Drinks|30', 'an item, tidied');
select t.fails(format($$select public.sales_save_item(%L, null, '{"name":"bottled water","price":40}')$$, :'pool'), 'already an item');
select t.fails(format($$select public.sales_save_item(%L, null, '{"name":"Towel","price":0}')$$, :'pool'), 'from Nu. 1');
select t.fails(format($$select public.sales_save_item(%L, null, '{"name":"Towel","price":"12.5"}')$$, :'pool'), 'whole Ngultrum');
select t.fails(format($$select public.sales_save_item(%L, null, '{"name":"T","price":10}')$$, :'pool'), 'Give the item a name');

select t.as_user('00000000-0000-0000-0000-0000000cc003');
select t.eq((select count(*) from public.sales_items where venue_id = :'pool')::int, 2, 'the desk sees the price list');
select t.fails(format($$select public.sales_save_item(%L, null, '{"name":"Towel","price":50}')$$, :'pool'), 'Sales management');

-- ---- Cash drawer PINs: each person's own, set by the owner only ---------------------
select t.eq(public.sales_open_shift(:'pool', 500, '4826')->>'error', 'no_pin', 'no drawer opens without a PIN');
select t.eq(public.sales_my_pin(:'pool')->>'set', 'false', 'the desk has none yet');
select t.fails(format($$select public.sales_set_pin(%L, '00000000-0000-0000-0000-0000000cc003', '4826')$$, :'pool'), 'Only the owner');
select t.fails(format($$select * from public.sales_drawer_pins(%L)$$, :'pool'), 'Only the owner');
select t.fails('select count(*) from private.sales_pins', 'permission denied');
select t.as_user('00000000-0000-0000-0000-0000000cc002');
select t.fails(format($$select public.sales_set_pin(%L, '00000000-0000-0000-0000-0000000cc003', '4826')$$, :'pool'), 'Only the owner');
select t.as_user('00000000-0000-0000-0000-0000000cc001');
select t.fails(format($$select public.sales_set_pin(%L, '00000000-0000-0000-0000-0000000cc003', '482')$$, :'pool'), '4 digits');
select t.fails(format($$select public.sales_set_pin(%L, '00000000-0000-0000-0000-0000000cc003', '48a6')$$, :'pool'), '4 digits');
select t.fails(format($$select public.sales_set_pin(%L, '00000000-0000-0000-0000-0000000cc003', '1234')$$, :'pool'), 'harder to guess');
select t.fails(format($$select public.sales_set_pin(%L, '00000000-0000-0000-0000-0000000cc003', '7777')$$, :'pool'), 'harder to guess');
select t.fails(format($$select public.sales_set_pin(%L, '00000000-0000-0000-0000-0000000cc003', '6543')$$, :'pool'), 'harder to guess');
select t.fails(format($$select public.sales_set_pin(%L, '00000000-0000-0000-0000-0000000cc004', '4826')$$, :'pool'), 'don''t sell');
select public.sales_set_pin(:'pool', '00000000-0000-0000-0000-0000000cc003', '4826');
select public.sales_set_pin(:'pool', '00000000-0000-0000-0000-0000000cc002', '7391');
select t.eq((select string_agg(full_name || ':' || (pin_set_at is not null), ',') from public.sales_drawer_pins(:'pool')),
            'Sonam Owner:false,Dawa Desk:true,Pema Manager:true', 'the owner sees who sells and whose PIN is set');
reset role;
select t.eq((select count(*) from private.sales_pins where pin_hash like '$2%' and pin_hash not like '%4826%' and pin_hash not like '%7391%')::int,
            2, 'only bcrypt hashes are kept');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000cc003');
select t.eq(public.sales_my_pin(:'pool')->>'set', 'true', 'the desk''s PIN is set');

-- ---- Shifts and sales at the counter ---------------------------------------------
select t.fails(format($$select public.sales_record_sale(%L, '{"lines":[{"item_id":"%s","quantity":1}]}')$$, :'pool', :'water'),
               'Open your cash drawer first');
select t.eq(public.sales_open_shift(:'pool', 500, '0000')->>'error', 'wrong_pin', 'a wrong PIN opens nothing');
select t.eq((public.sales_open_shift(:'pool', 500, '1111')->>'tries_left')::int, 3, 'and counts down the tries');
select public.sales_open_shift(:'pool', 500, '4826')->>'shift_id' as shift \gset
select t.fails(format($$select public.sales_open_shift(%L, 0, '4826')$$, :'pool'), 'already open');
select t.fails(format($$select public.sales_record_sale(%L, '{"lines":[]}')$$, :'pool'), 'Add something');
select t.fails(format($$select public.sales_record_sale(%L, '{"lines":[{"item_id":"%s","quantity":0}]}')$$, :'pool', :'water'),
               'quantity from 1');
select t.fails(format($$select public.sales_record_sale(%L, '{"lines":[{"item_id":"%s","quantity":1}],"discount":30}')$$,
                      :'pool', :'water'), 'whole price');

-- 3 waters and a day pass (340), 40 off, in cash; the price comes from the list.
select public.sales_record_sale(:'pool', format(
  '{"lines":[{"item_id":"%s","quantity":3,"price":1},{"item_id":"%s","quantity":1}],"discount":40,"method":"cash","customer_name":" Tashi "}',
  :'water', :'pass')::jsonb) as sale1 \gset
select t.eq((select subtotal || '-' || discount || '=' || total || ' ' || method || ' ' || customer_name from public.sales where id = :'sale1'),
            '340-40=300 cash Tashi', 'the sale adds up, priced from the list');
select t.eq((select string_agg(name || ' ' || quantity || 'x' || unit_price || '=' || line_total, ', ' order by name)
             from public.sale_lines where sale_id = :'sale1'),
            'Bottled water 3x30=90, Day pass 1x250=250', 'its lines');
-- Something not on the list, by mBoB.
select public.sales_record_sale(:'pool', '{"lines":[{"name":"Swim cap","price":120,"quantity":1}],"method":"mbob","reference":"J123"}') as sale2 \gset

reset role;
select t.eq((select p.amount || ' ' || p.module_key || ' ' || p.status || ' ' || (p.receipt_no = s.receipt_no)
             from public.sales s join public.payments p on p.id = s.payment_id where s.id = :'sale1'),
            '300 sales_counter completed true', 'each sale is a payment with its receipt number');
set role authenticated;

-- The desk sees their own sales; not the payments (that's income).
select t.as_user('00000000-0000-0000-0000-0000000cc003');
select t.eq((select count(*) from public.sales where venue_id = :'pool')::int, 2, 'the desk sees their sales');
select t.eq((select count(*) from public.sale_lines)::int, 3, 'and their lines');
select t.fails(format($$select public.sales_void_sale(%L, 'Wrong item')$$, :'sale2'), 'Sales management');

-- ---- Voids ----------------------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000cc002');
select t.fails(format($$select public.sales_void_sale(%L, 'x')$$, :'sale1'), 'Say why');
select public.sales_void_sale(:'sale2', 'Rang up by mistake');
select t.fails(format($$select public.sales_void_sale(%L, 'Again')$$, :'sale2'), 'already voided');
select t.eq((select status || ' ' || void_reason from public.sales where id = :'sale2'), 'voided Rang up by mistake', 'voided, with why');
reset role;
select t.eq((select p.status from public.sales s join public.payments p on p.id = s.payment_id where s.id = :'sale2'),
            'refunded', 'its payment is refunded');
set role authenticated;

-- ---- Closing the shift --------------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000cc003');
select t.fails(format($$select public.sales_close_shift(%L, -5, '4826')$$, :'shift'), 'cash you counted');
select t.eq(public.sales_close_shift(:'shift', 780, '0000')->>'error', 'wrong_pin', 'closing needs the PIN too');
select t.eq((select closed_at is null from public.sales_shifts where id = :'shift'), true, 'a wrong PIN leaves it open');
-- Expected: 500 to start + 300 cash (the mBoB sale isn't cash) = 800; 780 counted is 20 short.
select t.eq((public.sales_close_shift(:'shift', 780, '4826', 'Gave change from my pocket')->>'difference')::int, -20, 'counted less expected');
select t.eq((select expected_cash || '/' || counted_cash from public.sales_shifts where id = :'shift'), '800/780', 'the shift keeps both');
select t.fails(format($$select public.sales_close_shift(%L, 800, '4826')$$, :'shift'), 'already closed');
select t.fails(format($$select public.sales_record_sale(%L, '{"lines":[{"name":"Cap","price":10,"quantity":1}]}')$$, :'pool'),
               'Open your cash drawer first');

-- ---- A manager closes a shift left open --------------------------------------------
select public.sales_open_shift(:'pool', 0, '4826')->>'shift_id' as shift2 \gset
select t.as_user('00000000-0000-0000-0000-0000000cc002');
select t.eq(public.sales_close_shift(:'shift2', 0, '4826')->>'error', 'wrong_pin', 'a manager closes with their own PIN, not the opener''s');
select t.eq((public.sales_close_shift(:'shift2', 0, '7391')->>'difference')::int, 0, 'a manager closes a shift someone left open');

-- ---- Five wrong PINs lock it for 15 minutes; the owner's new PIN unlocks it ----------
select count(*) from (select public.sales_open_shift(:'pool', 0, '0000') from generate_series(1, 4)) wrong;
select t.eq(public.sales_open_shift(:'pool', 0, '0000')->>'error', 'locked', 'the fifth wrong PIN locks it');
select t.eq(public.sales_open_shift(:'pool', 0, '7391')->>'error', 'locked', 'even the right PIN waits out the lock');
select t.eq(public.sales_my_pin(:'pool')->>'locked_until' is not null, true, 'the manager sees it''s locked');
select t.as_user('00000000-0000-0000-0000-0000000cc001');
select t.eq((select locked_until is not null from public.sales_drawer_pins(:'pool') where full_name = 'Pema Manager'), true,
            'the owner sees the lock');
select public.sales_set_pin(:'pool', '00000000-0000-0000-0000-0000000cc002', '5082');
select public.sales_remove_pin(:'pool', '00000000-0000-0000-0000-0000000cc003');
select t.as_user('00000000-0000-0000-0000-0000000cc002');
select t.eq(public.sales_open_shift(:'pool', 0, '7391')->>'error', 'wrong_pin', 'the old PIN is gone');
select t.eq(public.sales_open_shift(:'pool', 0, '5082') ? 'shift_id', true, 'the owner''s new PIN opens it');
select t.as_user('00000000-0000-0000-0000-0000000cc003');
select t.eq(public.sales_open_shift(:'pool', 0, '4826')->>'error', 'no_pin', 'a removed PIN opens nothing');

-- ---- Other places see nothing -----------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000cc004');
select t.eq((select count(*) from public.sales where venue_id = :'pool')::int, 0, 'another place sees no sales');
select t.eq((select count(*) from public.sales_items where venue_id = :'pool')::int, 0, 'nor the price list');
select t.eq((select count(*) from public.sales_shifts where venue_id = :'pool')::int, 0, 'nor the shifts');
select t.fails(format($$select public.sales_void_sale(%L, 'Not mine')$$, :'sale1'), 'Sales management');
select t.fails(format($$select public.sales_delete_item(%L)$$, :'water'), 'isn''t there any more');
select t.fails(format($$select public.sales_save_item(%L, %L, '{"name":"Mine now","price":1}')$$, :'other', :'water'),
               'isn''t there any more');

-- ---- Removing an item keeps the sales -------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000cc001');
select public.sales_delete_item(:'water');
select t.eq((select count(*) from public.sale_lines where sale_id = :'sale1' and name = 'Bottled water' and item_id is null)::int, 1,
            'the sale keeps the removed item''s name and price');

reset role;
do $$ begin raise notice 'ALL SALES COUNTER CHECKS PASSED'; end $$;
