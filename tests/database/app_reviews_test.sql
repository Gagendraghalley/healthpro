-- Health Pro reviews (members' reviews of Health Pro itself, Admin -> Health
-- Pro reviews, the Welcome page's quotes): runs after scenario_test.sql (it
-- uses its t.* helpers and its first place). Dechen is a member (a package),
-- Tashi has only asked to join (a request waiting), Ugyen has no package,
-- Ama is a super admin, Karma has a team role with only 'reviews.manage',
-- and a visitor isn't signed in.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000be001', 'reviews.ama@x.bt', '{"full_name":"Ama Admin"}'),
  ('00000000-0000-0000-0000-0000000be002', 'reviews.karma@x.bt', '{"full_name":"Karma Team"}'),
  ('00000000-0000-0000-0000-0000000be003', 'reviews.dechen@x.bt', '{"full_name":"  Dechen   Wangmo  "}'),
  ('00000000-0000-0000-0000-0000000be004', 'reviews.tashi@x.bt', '{"full_name":"Tashi"}'),
  ('00000000-0000-0000-0000-0000000be005', 'reviews.ugyen@x.bt', '{"full_name":"Ugyen Dorji"}');
update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-0000000be001';

-- ---- The "(Test)" samples (20261202000002) ----------------------------------
select set_config('request.jwt.claim.sub', '', false);
set role anon;
create temp table samples as select * from public.shown_app_reviews();
reset role;
select t.eq((select count(*) from samples where short_name like '% (Test)')::int, 3,
            'three samples are shown, each marked (Test) where visitors see it');
select t.eq((select count(*) from public.app_reviews where user_id is null)::int, 3, 'no member is behind them');
drop table samples;
\i supabase/remove_sample_reviews.sql
select t.eq((select count(*) from public.app_reviews)::int, 0, 'remove_sample_reviews.sql takes them all away');

delete from public.app_reviews;
select id as venue_id from public.venues order by created_at limit 1 \gset
insert into public.gym_subscriptions (venue_id, member_id, plan_name, duration_days, price, status, start_date, end_date)
values (:'venue_id', '00000000-0000-0000-0000-0000000be003', 'Monthly', 30, 1500, 'active',
        public.bhutan_today() - 5, public.bhutan_today() + 25);
insert into public.gym_subscriptions (venue_id, member_id, plan_name, duration_days, price, status, requested_at)
values (:'venue_id', '00000000-0000-0000-0000-0000000be004', 'Monthly', 30, 1500, 'pending', now());

select t.eq((select count(*) from public.role_permissions rp join public.roles r on r.id = rp.role_id
             where r.key = 'platform_admin' and rp.permission_key = 'reviews.manage')::int, 1,
            'the platform admin role can show and hide reviews');

-- ---- Writing ------------------------------------------------------------
select set_config('request.jwt.claim.sub', '', false);
set role anon;
select t.fails($$select public.save_app_review(5, 'Visitors cannot review it')$$, 'permission denied');
reset role;

set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000be005');
select t.eq(public.can_review_app(), false, 'no package: may not review');
select t.fails($$select public.save_app_review(5, 'I have no package anywhere')$$, 'Only members');
select t.as_user('00000000-0000-0000-0000-0000000be004');
select t.eq(public.can_review_app(), false, 'a request still waiting is not a membership');
select t.fails($$select public.save_app_review(5, 'Still waiting to join')$$, 'Only members');

select t.as_user('00000000-0000-0000-0000-0000000be003');
select t.eq(public.can_review_app(), true, 'a member may review');
select t.fails($$select public.save_app_review(6, 'Six stars is too many')$$, '1 to 5 stars');
select t.fails($$select public.save_app_review(5, '  short  ')$$, '10 to 500');
select t.fails($$select public.save_app_review(5, repeat('x', 501))$$, '10 to 500');
select public.save_app_review(5, '  Finding a gym near me is so easy now.  ');
select t.eq((select short_name || '/' || rating || '/' || comment || '/' || status from public.app_reviews),
            'Dechen W./5/Finding a gym near me is so easy now./waiting',
            'saved, trimmed, named by first name and initial, waiting');
select t.fails($$insert into public.app_reviews (user_id, short_name, rating, comment)
                 values ((select auth.uid()), 'Me', 5, 'Written straight in')$$, 'permission denied');
select t.fails($$update public.app_reviews set status = 'shown'$$, 'permission denied');
select t.fails($$select public.set_app_review_status((select id from public.app_reviews limit 1), 'shown')$$,
               'Only the Health Pro team');
select t.eq((select count(*) from public.shown_app_reviews())::int, 0, 'nothing is quoted until the team shows it');
reset role;
select t.eq((select count(*) from public.notifications where user_id = '00000000-0000-0000-0000-0000000be001'
               and title = 'New Health Pro review' and link = '/admin/reviews'
               and body = 'Dechen W. gave 5 stars: "Finding a gym near me is so easy now.". Show it on the welcome page or hide it.')::int,
            1, 'a super admin is told of a new review');
select t.eq((select count(*) from public.notifications where link = '/admin/reviews' and user_id in
               ('00000000-0000-0000-0000-0000000be002', '00000000-0000-0000-0000-0000000be003', '00000000-0000-0000-0000-0000000be005'))::int,
            0, 'not the member who wrote it, nor anyone without reviews.manage');
set role authenticated;

select t.as_user('00000000-0000-0000-0000-0000000be005');
select t.eq((select count(*) from public.app_reviews)::int, 0, 'another member sees none of it');

-- ---- Showing ------------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000be001');
select t.eq((select count(*) from public.app_reviews)::int, 1, 'a super admin sees it');
select public.save_role(null, 'platform', 'Reviews desk', null, true, array['reviews.manage']) as reviews_role \gset
select public.set_user_platform_roles('00000000-0000-0000-0000-0000000be002', array[:'reviews_role']::uuid[]);

select t.as_user('00000000-0000-0000-0000-0000000be002');
select t.eq((select count(*) from public.app_reviews)::int, 1, 'someone with reviews.manage sees it');
select t.fails($$select public.set_app_review_status((select id from public.app_reviews limit 1), 'waiting')$$,
               'shown or hidden');
select public.set_app_review_status((select id from public.app_reviews limit 1), 'shown');
reset role;

select set_config('request.jwt.claim.sub', '', false);
set role anon;
select t.fails($$select count(*) from public.app_reviews$$, 'permission denied');
reset role;
set role anon;
create temp table quoted as select * from public.shown_app_reviews();
reset role;
select t.eq((select short_name || '/' || rating || '/' || comment from quoted),
            'Dechen W./5/Finding a gym near me is so easy now.', 'a visitor gets a shown one: what the page quotes');
select t.eq((select count(*) from information_schema.columns where table_name = 'quoted' and column_name = 'user_id')::int, 0,
            'and not who wrote it');
drop table quoted;

-- ---- Changing and taking down ---------------------------------------------
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000be003');
select public.save_app_review(4, 'Changed my mind a little: still very good.');
select t.eq((select rating || '/' || status from public.app_reviews), '4/waiting', 'a change waits for the team again');
select t.eq((select count(*) from public.shown_app_reviews())::int, 0, 'and is off the Welcome page meanwhile');
select t.eq((select count(*) from public.app_reviews)::int, 1, 'still one review each');
reset role;
select t.eq((select count(*) from public.notifications where title = 'Health Pro review changed' and user_id in
               ('00000000-0000-0000-0000-0000000be001', '00000000-0000-0000-0000-0000000be002'))::int,
            2, 'a change to a shown review tells the team, a reviews.manage role included');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000be003');
select public.save_app_review(4, 'Changed my mind a little: still very good, really.');
reset role;
select t.eq((select count(*) from public.notifications where title = 'Health Pro review changed' and user_id in
               ('00000000-0000-0000-0000-0000000be001', '00000000-0000-0000-0000-0000000be002'))::int,
            2, 'changed again while it still waits: no second message');
set role authenticated;

select t.as_user('00000000-0000-0000-0000-0000000be002');
select public.set_app_review_status((select id from public.app_reviews limit 1), 'hidden');
select t.as_user('00000000-0000-0000-0000-0000000be003');
select t.eq((select status from public.app_reviews), 'hidden', 'the member sees the team hid it');
select public.delete_my_app_review();
select t.eq((select count(*) from public.app_reviews)::int, 0, 'and can take it down');
reset role;

delete from public.gym_subscriptions
where member_id in ('00000000-0000-0000-0000-0000000be003', '00000000-0000-0000-0000-0000000be004');
do $$ begin raise notice 'ALL HEALTH PRO REVIEW CHECKS PASSED'; end $$;
