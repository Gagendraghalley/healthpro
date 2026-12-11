-- A counter sale's customer (20261211000006_sales_customers.sql,
-- 20261211000007_sales_member_list.sql): runs after scenario_test.sql (it
-- uses its t.* helpers). Owner Yeshi runs Customer Gym with desk Karma (the
-- counter only); Ugyen runs another place. The desk gets the gym's members
-- for the till's dropdown and sells to one (their name and phone go on the
-- sale), or types a walk-in's name and phone; another place's members are
-- neither listed nor sold to.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000cd001', 'customers.owner@gym.bt', '{"full_name":"Yeshi Owner"}'),
  ('00000000-0000-0000-0000-0000000cd002', 'customers.desk@gym.bt', '{"full_name":"Karma Desk"}'),
  ('00000000-0000-0000-0000-0000000cd003', 'customers.other@gym.bt', '{"full_name":"Ugyen Other"}');
set role authenticated;

select t.as_user('00000000-0000-0000-0000-0000000cd001');
select public.register_venue('{"type":"gym","name":"Customer Gym","dzongkhag":"Thimphu","phone":"+97517310001"}') as gym \gset
select public.add_venue_staff(:'gym', 'customers.desk@gym.bt', 'staff');
select (public.gym_register_member(:'gym', jsonb_build_object('full_name', 'Deki Wangmo', 'phone', '17310011',
          'joined_on', public.bhutan_today())) ->> 'gym_member_id') as deki \gset
select code as deki_code from public.gym_members where id = :'deki' \gset
select public.sales_save_item(:'gym', null, '{"name":"Protein bar","price":80}') as bar \gset
select public.sales_set_pin(:'gym', '00000000-0000-0000-0000-0000000cd002', '4826');

select t.as_user('00000000-0000-0000-0000-0000000cd003');
select public.register_venue('{"type":"gym","name":"Other Customer Gym","dzongkhag":"Thimphu","phone":"+97517310002"}') as other \gset
select (public.gym_register_member(:'other', jsonb_build_object('full_name', 'Deki Other', 'phone', '17310022',
          'joined_on', public.bhutan_today())) ->> 'gym_member_id') as stranger \gset

-- ---- The members for the till's dropdown -------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000cd002');
select t.eq((select string_agg(full_name || ' ' || code || ' ' || phone, ',') from public.sales_members(:'gym')),
            'Deki Wangmo ' || :'deki_code' || ' +97517310011', 'only this organisation''s, with card code and phone');
select t.fails(format($$select * from public.sales_members(%L)$$, :'other'), 'sales counter');
set role anon;
select t.as_user(null);
select t.fails(format($$select * from public.sales_members(%L)$$, :'gym'), 'permission denied');
set role authenticated;
select t.eq((select count(*) from pg_proc where proname = 'sales_find_members')::int, 0, 'the old search is gone');

-- ---- Selling to a member, or to anyone with a phone -------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000cd002');
select public.sales_open_shift(:'gym', 0, '4826') ->> 'shift_id' as shift \gset
select public.sales_record_sale(:'gym', format(
  '{"lines":[{"item_id":"%s","quantity":2}],"member_id":"%s","customer_name":"Typed","customer_phone":"17999999"}',
  :'bar', :'deki')::jsonb) as to_member \gset
select t.eq((select member_id || ' ' || customer_name || ' ' || customer_phone from public.sales where id = :'to_member'),
            :'deki' || ' Deki Wangmo +97517310011', 'the member''s own name and phone, not what was typed');
select public.sales_record_sale(:'gym', format(
  '{"lines":[{"item_id":"%s","quantity":1}],"customer_name":" Pema ","customer_phone":"77 12-34 56"}', :'bar')::jsonb) as walk_in \gset
select t.eq((select coalesce(member_id::text, 'none') || ' ' || customer_name || ' ' || customer_phone from public.sales
             where id = :'walk_in'), 'none Pema +97577123456', 'a walk-in''s phone, with the country code');
select public.sales_record_sale(:'gym', format('{"lines":[{"item_id":"%s","quantity":1}]}', :'bar')::jsonb) as nobody \gset
select t.eq((select customer_phone is null and member_id is null from public.sales where id = :'nobody'), true,
            'a sale needs no customer');
select t.fails(format($$select public.sales_record_sale(%L, '{"lines":[{"item_id":"%s","quantity":1}],"customer_phone":"12ab"}')$$,
                      :'gym', :'bar'), 'phone number');
select t.fails(format($$select public.sales_record_sale(%L, '{"lines":[{"item_id":"%s","quantity":1}],"member_id":"%s"}')$$,
                      :'gym', :'bar', :'stranger'), 'isn''t one of this organisation''s');
select t.fails(format($$select public.sales_record_sale(%L, '{"lines":[{"item_id":"%s","quantity":1}],"member_id":"nope"}')$$,
                      :'gym', :'bar'), 'Choose the member again');

-- ---- A member removed later: the sale keeps the name and phone ---------------------------
reset role;
delete from public.gym_members where id = :'deki';
select t.eq((select coalesce(member_id::text, 'none') || ' ' || customer_name || ' ' || customer_phone from public.sales
             where id = :'to_member'), 'none Deki Wangmo +97517310011', 'the sale keeps who it was sold to');

do $$ begin raise notice 'ALL SALES CUSTOMER CHECKS PASSED'; end $$;
