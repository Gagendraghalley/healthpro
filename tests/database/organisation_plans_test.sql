-- Organisation plans (what Health Pro offers organisations, Admin ->
-- Organisation plans, the Welcome page's section): runs after
-- scenario_test.sql (it uses its t.* helpers). Ama is a super admin, Karma
-- has a team role with only 'plans.manage', Ugyen is anyone signed in, and a
-- visitor isn't signed in.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000cf001', 'plans.ama@x.bt', '{"full_name":"Ama Admin"}'),
  ('00000000-0000-0000-0000-0000000cf002', 'plans.karma@x.bt', '{"full_name":"Karma Team"}'),
  ('00000000-0000-0000-0000-0000000cf003', 'plans.ugyen@x.bt', '{"full_name":"Ugyen Dorji"}');
update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-0000000cf001';

-- The first plans (20261208000002), added once even though every migration runs twice.
select t.eq((select string_agg(name || ':' || coalesce(price::int::text, 'ask') || ':' || featured, ', ' order by sort_order)
             from public.organisation_plans where active),
            'Starter:0:false, Growth:1500:true, Multi-branch:ask:false', 'the first plans show: Starter, Growth (stands out), Multi-branch');
select t.eq((select compare_price::int || '/' || badge || '/' || price_note || '/' || cardinality(features)
             from public.organisation_plans where name = 'Growth'),
            '2000/Most popular/First month free/3', 'Growth was Nu. 2,000, is Most popular, first month free');
select t.eq((select excluded[1] from public.organisation_plans where name = 'Starter'), 'Online payments',
            'Starter leaves out online payments');
select t.eq((select button_label || ' ' || button_link from public.organisation_plans where name = 'Multi-branch'),
            'Talk to us mailto:healthprobhutan@gmail.com', 'Multi-branch''s Talk to us emails the team');
delete from public.organisation_plans;

select t.eq((select count(*) from public.role_permissions rp join public.roles r on r.id = rp.role_id
             where r.key = 'platform_admin' and rp.permission_key = 'plans.manage')::int, 1,
            'the platform admin role can keep the plans');
select t.eq((select visible || '/' || eyebrow || '/' || title || '/' || accent || '/' || button_label from public.organisation_plans_page),
            'true/FOR ORGANISATIONS/Plans for your organisation/your organisation/Register your organisation',
            'the section starts with its own words');

-- ---- Who may change them ------------------------------------------------
select set_config('request.jwt.claim.sub', '', false);
set role anon;
select t.fails($$select public.save_organisation_plan(null, '{"name":"Starter"}')$$, 'permission denied');
select t.fails($$select public.save_organisation_plans_page('{"eyebrow":"X","title":"Hacked"}')$$, 'permission denied');
reset role;

set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000cf003');
select t.fails($$select public.save_organisation_plan(null, '{"name":"Starter"}')$$, 'Only the Health Pro team');
select t.fails($$select public.save_organisation_plans_page('{"eyebrow":"X","title":"Hacked"}')$$, 'Only the Health Pro team');
select t.fails($$select public.set_organisation_plan_order('{}')$$, 'Only the Health Pro team');
select t.fails($$insert into public.organisation_plans (name) values ('Written straight in')$$, 'permission denied');
select t.fails($$update public.organisation_plans_page set title = 'Written straight in'$$, 'permission denied');

select t.as_user('00000000-0000-0000-0000-0000000cf001');
select public.save_role(null, 'platform', 'Plans desk', null, true, array['plans.manage']) as plans_role \gset
select public.set_user_platform_roles('00000000-0000-0000-0000-0000000cf002', array[:'plans_role']::uuid[]);

-- ---- Adding and checking ------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000cf002');
select t.fails($$select public.save_organisation_plan(null, '{"name":" X "}')$$, '2 to 40 letters');
select t.fails($$select public.save_organisation_plan(null, '{"name":"Starter","price":-1}')$$, 'The price is 0');
select t.fails($$select public.save_organisation_plan(null, '{"name":"Starter","billing_period":"week"}')$$, 'each month, 3 months');
select t.fails($$select public.save_organisation_plan(null, '{"name":"Starter","icon":"Bad Icon"}')$$, 'Choose an icon');
select t.fails($$select public.save_organisation_plan(null, jsonb_build_object('name', 'Starter', 'badge', repeat('x', 25)))$$, '24 letters');
select t.fails($$select public.save_organisation_plan(null, '{"name":"Starter","price":1000,"compare_price":900}')$$, 'more than the price');
select t.fails($$select public.save_organisation_plan(null, '{"name":"Starter","compare_price":900}')$$, 'more than the price');
select t.fails($$select public.save_organisation_plan(null, '{"name":"Starter","features":["1","2","3","4","5","6","7","8","9","10","11"]}')$$,
               'Up to 10 points');
select t.fails($$select public.save_organisation_plan(null, jsonb_build_object('name', 'Starter', 'excluded', jsonb_build_array(repeat('x', 101))))$$,
               '100 letters');
select t.fails($$select public.save_organisation_plan(null, '{"name":"Starter","button_link":"javascript:alert(1)"}')$$, 'https://, mailto: or tel:');
select t.fails($$select public.save_organisation_plan(null, '{"name":"Starter","button_link":"http://plain.bt"}')$$, 'https://, mailto: or tel:');

select public.save_organisation_plan(null,
  '{"name":"  Starter   plan ","tagline":" For one small place ","price":0,"features":[" Members and check-in ","",""],
    "excluded":["Online payments"],"sort_order":10}') as starter \gset
select t.eq((select name || '/' || tagline || '/' || price || '/' || billing_period || '/' || array_to_string(features, '|')
             || '/' || array_to_string(excluded, '|') || '/' || featured || '/' || active || '/' || sort_order
             || '/' || coalesce(icon, '-') || '/' || coalesce(badge, '-') || '/' || coalesce(button_label, '-') || '/' || coalesce(button_link, '-')
             from public.organisation_plans where id = :'starter'),
            'Starter plan/For one small place/0.00/month/Members and check-in/Online payments/false/true/10/-/-/-/-',
            'saved, trimmed, empty points dropped, free, shown; no icon, badge or button of its own');
select public.save_organisation_plan(null,
  '{"name":"Standard","icon":"growth","badge":"Most popular","price":1500,"compare_price":2000,"billing_period":"quarter",
    "price_note":"Billed every 3 months","featured":true,"sort_order":20}') as standard \gset
select t.eq((select icon || '/' || badge || '/' || compare_price || '/' || billing_period || '/' || price_note
             from public.organisation_plans where id = :'standard'),
            'growth/Most popular/2000.00/quarter/Billed every 3 months', 'its icon, badge, old price, period and note');
select public.save_organisation_plan(null,
  '{"name":"Multi-branch","price":null,"billing_period":"year","featured":true,"button_label":"Talk to us",
    "button_link":"mailto:hello@healthpro.bt","sort_order":30}') as multi \gset
select t.eq((select string_agg(name, ',' order by sort_order) from public.organisation_plans where featured), 'Multi-branch',
            'making one stand out takes it off the other');
select t.eq((select (price is null) || '/' || button_label || '/' || button_link from public.organisation_plans where id = :'multi'),
            'true/Talk to us/mailto:hello@healthpro.bt', 'no price: "Ask us"; its own button and where it goes');

select public.save_organisation_plan(:'standard', '{"name":"Standard","price":2000,"featured":true,"sort_order":20}');
select t.eq((select price || '/' || coalesce(badge, '-') || '/' || coalesce(compare_price::text, '-')
             from public.organisation_plans where id = :'standard'), '2000.00/-/-', 'a change is saved whole');
select t.eq((select string_agg(name, ',') from public.organisation_plans where featured), 'Standard', 'and standing out moves back');
select t.fails($$select public.save_organisation_plan('00000000-0000-0000-0000-000000000000', '{"name":"Gone"}')$$, 'That plan is gone');

-- Up to 4 show at once; a hidden one doesn't count.
select public.save_organisation_plan(null, '{"name":"Fourth","sort_order":40}') as fourth \gset
select t.fails($$select public.save_organisation_plan(null, '{"name":"Fifth","sort_order":50}')$$, 'Up to 4 plans');
select public.save_organisation_plan(null, '{"name":"Fifth","sort_order":50,"active":false}') as fifth \gset
select t.eq((select count(*) from public.organisation_plans)::int, 5, 'a fifth may wait hidden');

-- The order, as the team drags them.
select public.set_organisation_plan_order(array[:'fourth', :'multi', :'starter', :'standard']::uuid[]);
select t.eq((select string_agg(name, ',' order by sort_order) from public.organisation_plans where active),
            'Fourth,Multi-branch,Starter plan,Standard', 'put in the order given');
select t.eq((select sort_order from public.organisation_plans where id = :'fifth'), 50, 'one left out keeps its place');

-- ---- The section --------------------------------------------------------
select t.fails($$select public.save_organisation_plans_page('{"eyebrow":"","title":"Plans"}')$$, 'small line above the heading');
select t.fails($$select public.save_organisation_plans_page('{"eyebrow":"For you","title":"P"}')$$, 'Enter the heading');
select t.fails($$select public.save_organisation_plans_page('{"eyebrow":"For you","title":"Plans for you","accent":"for us"}')$$,
               'how the heading ends');
select public.save_organisation_plans_page(
  '{"visible":true,"eyebrow":" for gyms ","title":" Grow   with Health Pro ","accent":"Health Pro","intro":"","button_label":""}');
select t.eq((select visible || '/' || eyebrow || '/' || title || '/' || accent || '/' || coalesce(intro, '-') || '/' || coalesce(button_label, '-')
             from public.organisation_plans_page),
            'true/FOR GYMS/Grow with Health Pro/Health Pro/-/-', 'saved, trimmed, the eyebrow in capitals; no line, no button');
select public.save_organisation_plans_page('{"visible":false,"eyebrow":"For gyms","title":"Grow with Health Pro"}');
select t.eq((select visible from public.organisation_plans_page), false, 'the whole section can be hidden');
select t.eq((select count(*) from public.organisation_plans_page)::int, 1, 'still one row');

-- ---- Who sees them ------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000cf003');
select t.eq((select count(*) from public.organisation_plans)::int, 4, 'anyone signed in sees the ones that show');
select t.fails($$select public.delete_organisation_plan((select id from public.organisation_plans limit 1))$$, 'Only the Health Pro team');
reset role;

select set_config('request.jwt.claim.sub', '', false);
set role anon;
select t.eq((select string_agg(name, ',' order by sort_order) from public.organisation_plans),
            'Fourth,Multi-branch,Starter plan,Standard', 'a visitor sees the ones that show, in order');
select t.eq((select title from public.organisation_plans_page), 'Grow with Health Pro', 'and the section''s words');
reset role;

-- ---- Taking one away ----------------------------------------------------
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000cf001');
select t.eq((select count(*) from public.organisation_plans)::int, 5, 'a super admin sees them all, the hidden one too');
select public.delete_organisation_plan(:'fifth');
select t.fails($$select public.delete_organisation_plan('00000000-0000-0000-0000-000000000000')$$, 'That plan is gone');
select t.eq((select count(*) from public.organisation_plans)::int, 4, 'deleted');
reset role;

delete from public.organisation_plans;
update public.organisation_plans_page
  set visible = true, eyebrow = 'FOR ORGANISATIONS', title = 'Plans for your organisation', accent = 'your organisation',
      intro = 'Run your gym, pool, studio or centre on Health Pro: members, packages, check-in and payments in one place.',
      button_label = 'Register your organisation';
do $$ begin raise notice 'ALL ORGANISATION PLAN CHECKS PASSED'; end $$;
