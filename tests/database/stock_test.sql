-- Stock (20261231000011): runs after scenario_test.sql (it uses its t.* helpers).
-- Owner Dema runs Stock Fitness with desk Norbu; Sangay runs another place.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000e0b01', 'stock.owner@gym.bt', '{"full_name":"Dema Owner"}'),
  ('00000000-0000-0000-0000-0000000e0b02', 'stock.desk@gym.bt', '{"full_name":"Norbu Desk"}'),
  ('00000000-0000-0000-0000-0000000e0b03', 'stock.other@gym.bt', '{"full_name":"Sangay Other"}');
select public.bhutan_today() as today \gset
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000e0b03');
select public.register_venue('{"type":"gym","name":"Stock Other","dzongkhag":"Thimphu","phone":"+97517600302"}') as other \gset
select t.as_user('00000000-0000-0000-0000-0000000e0b01');
select public.register_venue('{"type":"gym","name":"Stock Fitness","dzongkhag":"Thimphu","phone":"+97517600301"}') as gym \gset
select public.add_venue_staff(:'gym', 'stock.desk@gym.bt', 'staff');
select public.sales_set_pin(:'gym', '00000000-0000-0000-0000-0000000e0b02', '4826');
select public.sales_save_item(:'gym', null, '{"name":"Water","price":30}') as water \gset

create function pg_temp.i(gym uuid, nm text) returns jsonb language sql as $$
  select x from jsonb_array_elements(public.office_stock(gym) -> 'items') x where x ->> 'name' = nm $$;
create function pg_temp.have(gym uuid, nm text) returns text language sql as $$ select (pg_temp.i(gym, nm) ->> 'quantity') || ' cost ' || (pg_temp.i(gym, nm) ->> 'value') $$;
create function pg_temp.sell(gym uuid, item uuid, n int) returns uuid language sql as $$
  select public.sales_record_sale(gym, format('{"lines":[{"item_id":"%s","quantity":%s}],"method":"cash"}', item, n)::jsonb) $$;
grant execute on all functions in schema pg_temp to authenticated;

-- ---- An item, linked to the price list ---------------------------------------------------------------
select public.office_save_stock_item(:'gym', null, jsonb_build_object('name', 'Water', 'unit', 'bottle', 'low_at', 5, 'sales_item_id', :'water',
  'opening_quantity', 10, 'opening_cost', 10)) as w \gset
select t.eq(pg_temp.have(:'gym', 'Water'), '10 cost 100', 'ten there already');
select t.fails(format($$select public.office_save_stock_item(%L, null, '{"name":" water "}')$$, :'gym'), 'already in this branch');
select t.fails(format($$select public.office_save_stock_item(%L, null, '{"name":"Water 2","sales_item_id":"%s"}')$$, :'gym', :'water'), 'takes from another');
select t.eq(jsonb_array_length(public.office_stock(:'gym') -> 'price_list'), 0, 'nothing left to link');
select t.eq((select in_stock from public.sales_items where id = :'water'), 10, 'the counter sees ten');

-- ---- Bought without an order: the average cost, and an expense ----------------------------------------
select public.office_record_stock(:'w', jsonb_build_object('kind', 'bought', 'quantity', 10, 'amount', 200, 'method', 'cash', 'paid_to', 'Shop', 'on_day', :'today')) as bought \gset
select t.eq(pg_temp.have(:'gym', 'Water'), '20 cost 300', 'twenty at 15 each');
select id as exp from public.gym_expenses where venue_id = :'gym' and source = 'stock' \gset
select t.fails(format('select public.gym_delete_expense(%L)', :'exp'), 'Office → Supplies stock');
select t.eq(public.gym_stock_costs(:'gym', :'today') -> 'bought' ->> 0, :'exp', 'not an expense when bought');

-- ---- The counter takes it out; a voided sale puts it back -----------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000e0b02');
select public.sales_open_shift(:'gym', 0, '4826');
select pg_temp.sell(:'gym', :'water', 4) as s1 \gset
select pg_temp.sell(:'gym', :'water', 2) as s2 \gset
select t.fails(format('select public.office_stock(%L)', :'gym'), '');
select t.eq((select in_stock from public.sales_items where id = :'water'), 14, 'fourteen left at the counter');
select t.as_user('00000000-0000-0000-0000-0000000e0b01');
select t.eq(pg_temp.have(:'gym', 'Water'), '14 cost 210', 'six went at 15');
select public.sales_void_sale(:'s2', 'Wrong item');
select t.eq(pg_temp.have(:'gym', 'Water'), '16 cost 240', 'two back at what they cost');
select t.eq((select (x ->> 'sold') || ' ' || (x ->> 'takings') || ' ' || (x ->> 'cost_sold') from pg_temp.i(:'gym', 'Water') x), '4 120 60', 'sold 4: 120 less 60');
select t.eq((select string_agg((x ->> 'kind') || ' ' || (x ->> 'quantity') || ' ' || (x ->> 'amount'), ', ')
             from jsonb_array_elements(public.gym_stock_costs(:'gym', :'today') -> 'months') x), 'sold 4 60', 'cost of goods sold');

-- ---- Used, damaged, counted ----------------------------------------------------------------------------
select t.fails(format($$select public.office_record_stock(%L, '{"kind":"used","quantity":17,"on_day":"%s"}')$$, :'w', :'today'), 'Only 16 of Water');
select public.office_record_stock(:'w', jsonb_build_object('kind', 'used', 'quantity', 1, 'on_day', :'today'));
select public.office_record_stock(:'w', jsonb_build_object('kind', 'damaged', 'quantity', 1, 'on_day', :'today'));
select public.office_record_stock(:'w', jsonb_build_object('kind', 'count', 'quantity', 6, 'on_day', :'today'));
select t.eq(pg_temp.have(:'gym', 'Water'), '6 cost 90', 'six counted');
select t.fails(format($$select public.office_record_stock(%L, '{"kind":"sale","quantity":1,"on_day":"%s"}')$$, :'w', :'today'), 'Choose what happened');

-- ---- Sold below nothing: never refused; put right when more come ------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000e0b02');
select pg_temp.sell(:'gym', :'water', 8);
select t.as_user('00000000-0000-0000-0000-0000000e0b01');
select t.eq((select title from public.notifications where user_id = '00000000-0000-0000-0000-0000000e0b01' and title like 'Running low%' limit 1), 'Running low: Water', 'the owner is told');
select t.eq((select link from public.notifications where user_id = '00000000-0000-0000-0000-0000000e0b01' and title = 'Running low: Water' limit 1), '/sales/' || :'gym' || '/stock', 'what is sold opens in Sales');
select t.eq(pg_temp.have(:'gym', 'Water'), '-2 cost -40', 'two short, at the last cost');
select public.office_record_stock(:'w', jsonb_build_object('kind', 'bought', 'quantity', 5, 'amount', 125, 'method', 'cash', 'on_day', :'today')) as b2 \gset
select t.eq(pg_temp.have(:'gym', 'Water'), '3 cost 75', 'three left at 25 each');
select t.eq((select sum(value) from jsonb_to_recordset(public.office_stock_moves_of(:'w')) x (value bigint)), 75::numeric, 'the moves add up to what is held');
select public.office_undo_stock_bought(:'b2');
select t.fails(format('select public.office_undo_stock_bought(%L)', :'b2'), 'already undone');
select t.eq((select count(*) from public.gym_expenses where source = 'stock' and venue_id = :'gym'), 1::bigint, 'its expense went too');
select public.office_record_stock(:'w', jsonb_build_object('kind', 'count', 'quantity', 0, 'on_day', :'today'));
select t.eq(pg_temp.have(:'gym', 'Water'), '0 cost 0', 'none left, nothing left of the cost');

-- ---- From a purchase order ------------------------------------------------------------------------------
select public.office_save_supplier(:'gym', null, '{"name":"Stock Traders"}') as sup \gset
select public.office_save_purchase_order(:'gym', null, jsonb_build_object('supplier_id', :'sup', 'category', 'supplies', 'ordered_on', :'today', 'lines',
  '[{"name":"water","quantity":10,"unit_price":12,"to_stock":true},{"name":"Soap","quantity":4,"unit_price":50,"to_stock":true},{"name":"Bags","quantity":1,"unit_price":30}]'::jsonb)) as po \gset
select x -> 'lines' -> 0 ->> 'id' as l1, x -> 'lines' -> 1 ->> 'id' as l2, x -> 'lines' -> 2 ->> 'id' as l3
from jsonb_array_elements(public.office_purchases(:'gym') -> 'orders') x \gset
select public.office_confirm_purchase(:'po', jsonb_build_object('confirmed_on', :'today', 'lines', jsonb_build_array(
  jsonb_build_object('line_id', :'l1', 'quantity', 10, 'unit_price', 12), jsonb_build_object('line_id', :'l2', 'quantity', 4, 'unit_price', 50),
  jsonb_build_object('line_id', :'l3', 'quantity', 1, 'unit_price', 30))));
select public.office_invoice_purchase(:'po', jsonb_build_object('invoiced_on', :'today', 'invoice_no', 'S-1', 'method', 'cash'));
select t.eq((select p ->> 'amount' from jsonb_array_elements(public.gym_depreciation(:'gym', :'today') -> 'purchases') p), '320', 'on the way: all but the bags');
select public.office_receive_purchase(:'po', jsonb_build_object('on_day', :'today', 'person', 'Norbu', 'lines', jsonb_build_array(
  jsonb_build_object('line_id', :'l1', 'quantity', 10), jsonb_build_object('line_id', :'l2', 'quantity', 3), jsonb_build_object('line_id', :'l3', 'quantity', 1)))) as grn \gset
select t.eq(pg_temp.have(:'gym', 'Water') || ', ' || pg_temp.have(:'gym', 'Soap'), '10 cost 120, 3 cost 150', 'into the item of that name, and a new one');
select t.eq((select p ->> 'amount' from jsonb_array_elements(public.gym_depreciation(:'gym', :'today') -> 'purchases') p), '320', 'in stock or on the way: still not an expense');
select public.office_return_purchase(:'po', jsonb_build_object('on_day', :'today', 'person', 'Norbu', 'note', 'Leaking', 'lines',
  jsonb_build_array(jsonb_build_object('line_id', :'l1', 'quantity', 2)))) as pr \gset
select t.eq(pg_temp.have(:'gym', 'Water'), '8 cost 96', 'two sent back');
select public.office_record_stock((pg_temp.i(:'gym', 'Water') ->> 'id')::uuid, jsonb_build_object('kind', 'used', 'quantity', 5, 'on_day', :'today'));
select t.fails(format($$select public.office_return_purchase(%L, '{"on_day":"%s","person":"Norbu","note":"Bad","lines":[{"line_id":"%s","quantity":4}]}')$$, :'po', :'today', :'l1'), 'Only 3 of water');

-- ---- Bought to sell: into the goods, on the price list -----------------------------------------------------
create function pg_temp.buy(gym uuid, sup uuid, line jsonb, n int) returns uuid language plpgsql as $$
declare v uuid; l uuid; today date := public.bhutan_today();
begin
  v := public.office_save_purchase_order(gym, null, jsonb_build_object('supplier_id', sup, 'category', 'supplies', 'ordered_on', today,
    'lines', jsonb_build_array(jsonb_build_object('quantity', 5, 'unit_price', 20, 'to_stock', true) || line)));
  select (x -> 'lines' -> 0 ->> 'id')::uuid into l from jsonb_array_elements(public.office_purchases(gym) -> 'orders') x where x ->> 'id' = v::text;
  perform public.office_confirm_purchase(v, jsonb_build_object('confirmed_on', today, 'lines', jsonb_build_array(jsonb_build_object('line_id', l, 'quantity', 5, 'unit_price', 20))));
  perform public.office_receive_purchase(v, jsonb_build_object('on_day', today, 'person', 'Norbu', 'lines', jsonb_build_array(jsonb_build_object('line_id', l, 'quantity', n))));
  return v;
end $$;
grant execute on function pg_temp.buy(uuid, uuid, jsonb, int) to authenticated;
select t.fails(format($$select pg_temp.buy(%L, %L, '{"name":"Shake","to_sell":true}', 5)$$, :'gym', :'sup'), 'What Shake sells for');
select pg_temp.buy(:'gym', :'sup', '{"name":"Shake","to_sell":true,"sell_price":90}', 3);
select t.eq(pg_temp.have(:'gym', 'Shake') || ' at ' || (pg_temp.i(:'gym', 'Shake') ->> 'price'), '3 cost 60 at 90', 'new: received into the goods, on the price list');
select t.eq((select in_stock from public.sales_items where venue_id = :'gym' and name = 'Shake'), 3, 'the counter sees them');
select pg_temp.buy(:'gym', :'sup', '{"name":"shake"}', 2);
select t.eq(pg_temp.have(:'gym', 'Shake'), '5 cost 100', 'sold already: into the goods either way');
select public.sales_save_item(:'gym', null, '{"name":"Gum","price":15}');
select pg_temp.buy(:'gym', :'sup', '{"name":"Gum","to_sell":true}', 5);
select t.eq(pg_temp.i(:'gym', 'Gum') ->> 'price', '15', 'on the price list already: linked to it, at its price');
select pg_temp.buy(:'gym', :'sup', '{"name":"Rag"}', 5);
select t.eq(pg_temp.i(:'gym', 'Rag') ->> 'sales_item_id', null, 'to use: with the supplies');
select pg_temp.buy(:'gym', :'sup', '{"name":"Rag","to_sell":true,"sell_price":40}', 5);
select t.eq(pg_temp.have(:'gym', 'Rag') || ' at ' || (pg_temp.i(:'gym', 'Rag') ->> 'price'), '10 cost 200 at 40', 'then to sell: what there was moves too');
select public.sales_save_item(:'gym', null, '{"name":"Cold tea","price":25}') as tea \gset
select public.office_save_stock_item(:'gym', null, jsonb_build_object('name', 'Tea bottles', 'sales_item_id', :'tea')) as teas \gset
select pg_temp.buy(:'gym', :'sup', '{"name":"Cold tea","to_sell":true}', 4);
select t.eq(pg_temp.have(:'gym', 'Tea bottles'), '4 cost 80', 'into the stock that price-list item takes from');

-- ---- A manager: the goods of their own branch (sales.stock), nothing else of the office --------------------
reset role;
insert into auth.users (id, email, raw_user_meta_data) values ('00000000-0000-0000-0000-0000000e0b04', 'stock.manager@gym.bt', '{"full_name":"Tashi Manager"}');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000e0b01');
select public.register_venue('{"type":"gym","name":"Stock Two","dzongkhag":"Paro","phone":"+97517600303"}') as two \gset
reset role;
update public.venues set organisation_id = (select organisation_id from public.venues where id = :'gym') where id = :'two';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000e0b01');
select public.office_save_stock_item(:'gym', null, jsonb_build_object('branch_id', :'two', 'name', 'Two bar', 'selling_price', '50', 'opening_quantity', 2)) as two_bar \gset
select pg_temp.i(:'gym', 'Soap') ->> 'id' as soap \gset
select public.add_venue_staff(:'gym', 'stock.manager@gym.bt', 'manager');
select t.as_user('00000000-0000-0000-0000-0000000e0b04');
select t.eq((select string_agg(x ->> 'name', ', ') from jsonb_array_elements(public.office_stock(:'gym') -> 'items') x where x ->> 'name' in ('Water', 'Soap', 'Bags', 'Two bar') or x ->> 'sales_item_id' is null), 'Water', 'a manager sees the goods of their branch: no supplies, no other branch');
select public.office_save_stock_item(:'gym', null, '{"name":"Juice","selling_price":"60","low_at":2,"opening_quantity":5,"opening_cost":20}') as juice \gset
select public.office_record_stock(:'juice', jsonb_build_object('kind', 'bought', 'quantity', 5, 'amount', 100, 'method', 'cash', 'on_day', :'today')) as jb \gset
select t.eq(pg_temp.have(:'gym', 'Juice'), '10 cost 200', 'adds and buys goods');
select public.office_undo_stock_bought(:'jb');
select t.eq(jsonb_array_length(public.office_stock_moves_of(:'juice')), 3, 'sees what happened to them');
select t.eq(jsonb_array_length(public.office_open_drawers(:'gym')), 1, 'the drawers of their branch');
select public.office_record_stock(:'juice', jsonb_build_object('kind', 'used', 'quantity', 4, 'on_day', :'today'));
select t.eq((select link from public.notifications where user_id = '00000000-0000-0000-0000-0000000e0b04' and title = 'Running low: Juice'), '/sales/' || :'gym' || '/stock', 'is told when goods run low');
select t.fails(format($$select public.office_save_stock_item(%L, null, '{"name":"Mop"}')$$, :'gym'), 'Choose the item it is sold as');
select t.fails(format($$select public.office_save_stock_item(%L, %L, '{"name":"Juice"}')$$, :'gym', :'juice'), 'Choose the item it is sold as');
select t.fails(format($$select public.office_save_stock_item(%L, null, '{"name":"Soap","selling_price":"10"}')$$, :'gym'), 'supplies stock');
select t.fails(format($$select public.office_save_stock_item(%L, null, '{"branch_id":"%s","name":"Gum","selling_price":"10"}')$$, :'gym', :'two'), 'at that branch');
select t.fails(format($$select public.office_save_stock_item(%L, %L, '{"name":"Soap","selling_price":"10"}')$$, :'gym', :'soap'), 'isn''t there');
select t.fails(format($$select public.office_record_stock(%L, '{"kind":"used","quantity":1,"on_day":"%s"}')$$, :'soap', :'today'), 'isn''t there');
select t.fails(format($$select public.office_record_stock(%L, '{"kind":"used","quantity":1,"on_day":"%s"}')$$, :'two_bar', :'today'), 'isn''t there');
select t.fails(format('select public.office_stock_moves_of(%L)', :'soap'), 'isn''t there');
select t.fails(format('select public.office_stock(%L)', :'two'), 'given the assets');
select t.fails(format('select public.office_purchases(%L)', :'gym'), '');
select t.fails(format($$select public.office_save_supplier(%L, null, '{"name":"Mine"}')$$, :'gym'), '');

-- ---- Nobody else's ----------------------------------------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000e0b03');
select t.fails(format('select public.office_stock(%L)', :'gym'), '');
select t.fails(format('select public.office_stock_moves_of(%L)', :'w'), 'isn''t there');
select t.fails(format($$select public.office_record_stock(%L, '{"kind":"used","quantity":1,"on_day":"%s"}')$$, :'w', :'today'), 'isn''t there');
select t.fails('select * from public.office_stock_items', 'permission denied');
select t.as_user('00000000-0000-0000-0000-0000000e0b01');
select public.office_save_stock_item(:'gym', :'w', jsonb_build_object('name', 'Water', 'sales_item_id', :'water', 'is_active', false));
select t.eq((select in_stock from public.sales_items where id = :'water'), null::int, 'turned off: the counter shows no count');

-- ---- From Excel (20261231000018): all of the rows or none, by the same rules --------------------------------
select t.eq(public.sales_import_items(:'gym', '[{"row":2,"name":"Xl Tea","category":"Drinks","price":40,"is_active":true,"gst_exempt":false},{"row":3,"name":"Xl Cap","price":120,"is_active":false,"gst_exempt":true}]'), 2, 'two items');
select t.eq((select string_agg(name || ' ' || price || ' ' || is_active || ' ' || gst_exempt, ', ' order by price) from public.sales_items where venue_id = :'gym' and name like 'Xl %'),
            'Xl Tea 40 true false, Xl Cap 120 false true', 'as typed');
select t.fails(format($$select public.sales_import_items(%L, '[{"row":2,"name":"Xl New","price":10},{"row":5,"name":"xl tea","price":10}]')$$, :'gym'), 'Row 5: There is already an item');
select t.eq((select count(*) from public.sales_items where venue_id = :'gym' and name = 'Xl New'), 0::bigint, 'nothing of a file with a wrong row');
select id as xl_tea from public.sales_items where venue_id = :'gym' and name = 'Xl Tea' \gset
select t.eq(public.office_import_stock(:'gym', jsonb_build_array(
  jsonb_build_object('row', 2, 'branch_id', :'gym', 'name', 'Xl Tea', 'unit', 'cup', 'low_at', '5', 'opening_quantity', '10', 'opening_cost', '20', 'sales_item_id', :'xl_tea'),
  jsonb_build_object('row', 3, 'branch_id', :'gym', 'name', 'Xl Bar', 'low_at', '', 'opening_quantity', '0', 'opening_cost', '0', 'selling_price', '90'),
  jsonb_build_object('row', 4, 'branch_id', :'gym', 'name', 'Xl Mop', 'low_at', '', 'opening_quantity', '3', 'opening_cost', '150'))), 3, 'goods and a supply');
select t.eq(pg_temp.have(:'gym', 'Xl Tea') || ', ' || pg_temp.have(:'gym', 'Xl Mop'), '10 cost 200, 3 cost 450', 'opening stock at its cost');
select t.eq((select in_stock from public.sales_items where id = :'xl_tea'), 10, 'the counter sees ten');
select t.fails(format($$select public.office_import_stock(%L, '[{"row":2,"name":"Xl Rope"},{"row":3,"name":"xl mop"}]')$$, :'gym'), 'Row 3: xl mop is already');
select t.eq(pg_temp.i(:'gym', 'Xl Rope'), null::jsonb, 'nor the row before it');
select t.fails(format($$select public.office_import_stock(%L, '[]')$$, :'gym'), '1 to 500');
select t.fails(format($$select public.sales_import_items(%L, null)$$, :'gym'), '1 to 500');
select t.as_user('00000000-0000-0000-0000-0000000e0b03');
select t.fails(format($$select public.sales_import_items(%L, '[{"row":2,"name":"Mine","price":10}]')$$, :'gym'), 'Sales management');
select t.fails(format($$select public.office_import_stock(%L, '[{"row":2,"name":"Mine"}]')$$, :'gym'), '');

-- ---- A new price-list item starts its stock (20270101000001) ---------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000e0b01');
select public.sales_save_item(:'gym', null, '{"name":"Cola","price":60,"track_stock":true,"opening_quantity":24,"opening_cost":35}') as cola \gset
select t.eq(pg_temp.have(:'gym', 'Cola'), '24 cost 840', 'in stock at its cost');
select t.eq((select in_stock from public.sales_items where id = :'cola'), 24, 'linked: the counter sees it');
select public.sales_save_item(:'gym', null, '{"name":"Lemonade","price":50,"track_stock":true}') as lemonade \gset
select t.eq((select in_stock from public.sales_items where id = :'lemonade'), 0, 'counted from none');
select public.sales_save_item(:'gym', null, '{"name":"Iced tea","price":50,"track_stock":true,"unit":"bottle","low_at":5}');
select t.eq((pg_temp.i(:'gym', 'Iced tea') ->> 'unit') || ' ' || (pg_temp.i(:'gym', 'Iced tea') ->> 'low_at') || ', ' || (pg_temp.i(:'gym', 'Lemonade') ->> 'unit'), 'bottle 5, piece', 'its unit and reorder level');
select public.sales_save_item(:'gym', null, '{"name":"Massage","price":900}') as massage \gset
select t.eq((select in_stock from public.sales_items where id = :'massage'), null::int, 'a service keeps no stock');
select public.sales_save_item(:'gym', :'cola', '{"name":"Cola","price":65,"track_stock":true,"opening_quantity":9}');
select t.eq(pg_temp.have(:'gym', 'Cola'), '24 cost 840', 'changing it doesn''t touch its stock');
select t.fails(format($$select public.sales_save_item(%L, null, '{"name":"xl mop","price":60,"track_stock":true}')$$, :'gym'), 'already in Office → Supplies stock');
select t.eq((select count(*) from public.sales_items where venue_id = :'gym' and name = 'xl mop'), 0::bigint, 'nor is its price added');
select t.eq(public.sales_import_items(:'gym', '[{"row":2,"name":"Xl Soda","price":40,"track_stock":true,"opening_quantity":6,"opening_cost":20}]'), 1, 'from Excel too');
select t.eq(pg_temp.have(:'gym', 'Xl Soda'), '6 cost 120', 'with its stock');

-- ---- One form for an item's price and its stock (20270101000003) ------------------------------------------------
select public.sales_save_item(:'gym', :'cola', '{"name":"Cola can","price":65,"track_stock":true,"unit":"can","low_at":"6"}');
select t.eq(pg_temp.have(:'gym', 'Cola can') || ' ' || (pg_temp.i(:'gym', 'Cola can') ->> 'unit') || ' ' || (pg_temp.i(:'gym', 'Cola can') ->> 'low_at'), '24 cost 840 can 6', 'its name, unit and reorder level; how many as it was');
select public.sales_save_item(:'gym', :'cola', '{"name":"Cola","price":65}');
select t.eq((pg_temp.i(:'gym', 'Cola') ->> 'unit') || ' ' || (pg_temp.i(:'gym', 'Cola') ->> 'low_at'), 'can 6', 'saved without its stock: only the name follows');
select public.sales_save_item(:'gym', :'cola', '{"name":"Cola","price":65,"track_stock":false}');
select t.eq((select in_stock from public.sales_items where id = :'cola'), null::int, 'no longer tracked');
select t.eq(pg_temp.have(:'gym', 'Cola') || ' ' || (pg_temp.i(:'gym', 'Cola') ->> 'unit'), '24 cost 840 can', 'what there was is kept');
select public.sales_save_item(:'gym', :'cola', '{"name":"Cola","price":65,"track_stock":true,"opening_quantity":99,"low_at":""}');
select t.eq((select in_stock from public.sales_items where id = :'cola'), 24, 'tracked again, from what there was');
select t.eq(pg_temp.i(:'gym', 'Cola') ->> 'low_at', null, 'an empty reorder level clears it');
select public.sales_save_item(:'gym', :'massage', '{"name":"Massage","price":900,"track_stock":false}');
select t.eq(pg_temp.i(:'gym', 'Massage'), null::jsonb, 'off for what never was: nothing');
select public.sales_import_items(:'gym', jsonb_build_array(jsonb_build_object('row', 2, 'item_id', :'massage', 'name', 'Massage', 'price', 900, 'track_stock', true, 'opening_quantity', 3, 'opening_cost', 10)));
select t.eq(pg_temp.have(:'gym', 'Massage'), '3 cost 30', 'an item that is there, tracked from Excel');

-- ---- Categories (20270101000004) -----------------------------------------------------------------------------------
create function pg_temp.cats(gym uuid) returns text language sql as $$ select string_agg(name, ', ' order by name) from public.sales_categories where venue_id = gym $$;
grant execute on function pg_temp.cats(uuid) to authenticated;
select t.eq(pg_temp.cats(:'gym'), 'Drinks', 'one typed in Excel is in the list');
select public.sales_save_category(:'gym', null, '  Cold   drinks ') as cold \gset
select public.sales_save_item(:'gym', :'cola', '{"name":"Cola","price":65,"category":"cold DRINKS"}');
select t.eq((select category from public.sales_items where id = :'cola'), 'Cold drinks', 'spelled as the list has it');
select t.fails(format($$select public.sales_save_category(%L, null, 'drinks')$$, :'gym'), 'already a category');
select t.fails(format($$select public.sales_save_category(%L, null, 'Other')$$, :'gym'), 'under Other already');
select t.fails(format('select public.sales_delete_category(%L)', :'cold'), 'has 1 item');
select public.sales_save_category(:'gym', :'cold', 'Soft drinks');
select t.eq((select category from public.sales_items where id = :'cola'), 'Soft drinks', 'its items follow a new name');
select public.sales_save_item(:'gym', :'cola', '{"name":"Cola","price":65,"category":""}');
select public.sales_delete_category(:'cold');
select t.eq(pg_temp.cats(:'gym'), 'Drinks', 'an empty one goes');
select t.as_user('00000000-0000-0000-0000-0000000e0b02');
select t.fails(format($$select public.sales_save_category(%L, null, 'Mine')$$, :'gym'), 'Sales management');
select t.as_user('00000000-0000-0000-0000-0000000e0b03');
select t.eq(pg_temp.cats(:'gym'), null, 'nor does another organisation see them');
do $$ begin raise notice 'ALL STOCK CHECKS PASSED'; end $$;
