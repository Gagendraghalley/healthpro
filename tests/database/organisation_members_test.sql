-- Packages and members belong to the organisation: runs after scenario_test.sql
-- (it uses its t.* helpers and super admin A). Owner Ugyen runs Org Gym
-- Thimphu and Org Gym Paro, one organisation; Dawa is the front desk at
-- Thimphu only, Bumpa at Paro only. Olo owns Other Gym, another organisation.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000e00001', 'orgm.owner@gym.bt', '{"full_name":"Ugyen Owner"}'),
  ('00000000-0000-0000-0000-000000e00002', 'orgm.thimphu@gym.bt', '{"full_name":"Dawa Desk"}'),
  ('00000000-0000-0000-0000-000000e00003', 'orgm.paro@gym.bt', '{"full_name":"Bumpa Desk"}'),
  ('00000000-0000-0000-0000-000000e00004', 'orgm.other@gym.bt', '{"full_name":"Olo Other"}');
set role authenticated;

select t.as_user('00000000-0000-0000-0000-000000e00001');
select public.register_venue('{"type":"gym","name":"Org Gym Thimphu","dzongkhag":"Thimphu","phone":"+97517000601"}') as thimphu \gset
select public.register_venue('{"type":"gym","name":"Org Gym Paro","dzongkhag":"Paro","phone":"+97517000602"}') as paro \gset
select t.as_user('00000000-0000-0000-0000-000000e00004');
select public.register_venue('{"type":"gym","name":"Other Gym","dzongkhag":"Haa","phone":"+97517000603"}') as other \gset
select t.as_user('00000000-0000-0000-0000-00000000000a');
select public.review_venue(:'thimphu', true);
select public.review_venue(:'paro', true);
select public.review_venue(:'other', true);
reset role;
-- Paro joins Thimphu's organisation (the team does this in Organisations).
update public.venues set organisation_id = (select organisation_id from public.venues where id = :'thimphu')
where id = :'paro';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000e00001');
select public.add_venue_staff(:'thimphu', 'orgm.thimphu@gym.bt', 'staff');
select public.add_venue_staff(:'paro', 'orgm.paro@gym.bt', 'staff');
select t.eq(cardinality(public.organisation_branches(:'paro')), 2, 'Paro''s branches: itself and Thimphu');
select t.eq(public.organisation_branches(:'other'), array[:'other'::uuid], 'Other Gym: only itself');

-- ---- One package list for the organisation ------------------------------------
select public.gym_save_plan(:'thimphu', null, 'Monthly', null, 30, 1500, true) as plan \gset
select public.gym_save_plan(:'paro', :'plan', 'Monthly', 'Every branch', 30, 1500, true);
select t.eq((select description from public.gym_plans where id = :'plan'), 'Every branch',
            'a package made at Thimphu is changed from Paro');
select t.as_user('00000000-0000-0000-0000-000000e00004');
select t.fails(format($$select public.gym_save_plan(%L, %L, 'Mine', null, 30, 1, true)$$, :'other', :'plan'),
               'no longer exists');
select t.as_user('00000000-0000-0000-0000-000000e00003');
select t.eq((select count(*) from public.gym_plans where id = :'plan')::int, 1, 'Paro''s desk sees it');
select t.eq((select lowest from public.gym_price_ranges() where venue_id = :'paro'), 1500,
            'Paro''s price range is the organisation''s');
reset role;
set role anon;
select t.eq((select count(*) from public.gym_plans where venue_id = any(public.organisation_branches(:'paro')))::int, 1,
            'visitors see it on Paro''s page');
reset role;
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000e00001');
select public.gym_save_offer(:'thimphu', null, 'Student', 'percent', 10, true) as offer \gset
select t.as_user('00000000-0000-0000-0000-000000e00003');
select t.eq((select count(*) from public.gym_offers where id = :'offer')::int, 1, 'offers are the organisation''s too');

-- ---- One membership, every branch -------------------------------------------
select t.as_user('00000000-0000-0000-0000-000000e00002');
select public.gym_register_member(:'thimphu', jsonb_build_object('full_name', 'Sonam Org', 'phone', '17600001',
  'joined_on', public.bhutan_today()), :'plan', 1, 1500, 'cash') as reg \gset
select (:'reg'::jsonb ->> 'gym_member_id') as sonam \gset
select (:'reg'::jsonb ->> 'qr_token') as sonam_qr \gset
select code as sonam_code from public.gym_members where id = :'sonam' \gset

select t.as_user('00000000-0000-0000-0000-000000e00003');
select t.eq((select count(*) from public.gym_members where id = :'sonam')::int, 1, 'Paro''s desk sees a Thimphu member');
select t.eq((select count(*) from public.gym_subscriptions where gym_member_id = :'sonam')::int, 1, '...and their package');
select t.eq(public.gym_check_in_by_code(:'paro', :'sonam_code') ->> 'member_name', 'Sonam Org',
            'their member code checks them in at Paro');
select t.eq(public.gym_check_in_member(:'paro', :'sonam_qr') ->> 'member_name', 'Sonam Org', '...and so does their QR code');
select t.eq((select count(*) from public.gym_check_ins where gym_member_id = :'sonam' and venue_id = :'paro')::int, 2,
            'the visits are Paro''s');
select t.eq((public.gym_person_details(:'paro', :'sonam_qr') ->> 'gym_member_id'), :'sonam',
            'Register member at Paro finds them registered already');
select t.fails(format($$select public.gym_register_member(%L, %L::jsonb, null, null, null, null, null, %L)$$, :'paro',
                      jsonb_build_object('full_name', 'Sonam Org', 'phone', '17600001', 'joined_on', public.bhutan_today()),
                      :'sonam_qr'), 'registered here already');
select t.fails(format($$select public.gym_register_member(%L, %L::jsonb)$$, :'paro',
                      jsonb_build_object('full_name', 'Someone Else', 'phone', '17600001', 'joined_on', public.bhutan_today())),
               'belongs to Sonam Org');
select t.eq((public.gym_dashboard(:'paro') ->> 'active')::int, 1, 'Paro''s dashboard counts them');

-- Renewed at Paro: the money is Paro's, the membership stays one.
select t.fails(format($$select public.gym_renew_member(%L, %L, 1, 1500, 'cash')$$, :'sonam', :'plan'),
               'not sell them a package');
select public.gym_renew_member(:'sonam', :'plan', 1, 1500, 'cash', null, null, :'paro') as renewed \gset
reset role;
select t.eq((select venue_id from public.payments where id = (:'renewed'::jsonb ->> 'payment_id')::uuid), :'paro'::uuid,
            'the payment is Paro''s, with Paro''s receipt number');
select t.eq((select venue_id from public.gym_subscriptions where id = (:'renewed'::jsonb ->> 'subscription_id')::uuid),
            :'thimphu'::uuid, 'the package stays on their home branch');
select t.eq((:'renewed'::jsonb ->> 'start_date')::date, (public.bhutan_today() + interval '1 month')::date,
            'it starts when the Thimphu one ends');
set role authenticated;
select public.gym_pause_member(:'sonam', public.bhutan_today() + 40, 3, 'Travel');
select t.eq((select venue_id from public.gym_membership_pauses where gym_member_id = :'sonam'), :'thimphu'::uuid,
            'Paro pauses them; the pause is on their home branch');
select public.gym_set_member_photo(:'sonam', :'paro' || '/sonam.jpg');
select t.fails(format($$select public.gym_set_member_photo(%L, %L)$$, :'sonam', :'other' || '/sonam.jpg'), 'this gym''s folder');

-- An online payment sent to Paro is Paro's when confirmed.
reset role;
insert into public.gym_payment_claims (venue_id, gym_member_id, user_id, plan_id, plan_name, months, amount, jrn)
values (:'paro', :'sonam', null, :'plan', 'Monthly', 1, 1500, 'ORG12345')
returning id as claim \gset
set role authenticated;
select public.gym_confirm_payment_claim(:'claim') as confirmed \gset
reset role;
select t.eq((select venue_id from public.payments where id = (:'confirmed'::jsonb ->> 'payment_id')::uuid), :'paro'::uuid,
            'a confirmed online payment is the branch''s it was sent to');
set role authenticated;

-- ---- Another organisation sees none of it ------------------------------------
select t.as_user('00000000-0000-0000-0000-000000e00004');
select t.eq((select count(*) from public.gym_members where id = :'sonam')::int, 0, 'Other Gym doesn''t see them');
select t.fails(format($$select public.gym_check_in_by_code(%L, %L)$$, :'other', :'sonam_code'), 'registered at another gym');
select t.eq(public.gym_check_in_member(:'other', :'sonam_qr') ->> 'not_member', 'true', 'their QR code: not a member there');
select t.fails(format($$select public.gym_renew_member(%L, %L, 1, 1500, 'cash', null, null, %L)$$, :'sonam', :'plan', :'other'),
               'another organisation');

reset role;
do $$ begin raise notice 'ALL ORGANISATION MEMBERS CHECKS PASSED'; end $$;
