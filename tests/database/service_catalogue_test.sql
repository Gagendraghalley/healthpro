-- The services organisations offer (20261213000002_service_catalogue.sql): runs after scenario_test.sql
-- (it uses its t.* helpers). Admin Sangay keeps the lists; owner Nima ticks what Catalogue Gym offers;
-- desk Kinley can't; Jigme runs another place. Only the team adds services; a branch ticks from them,
-- one group at a time, and the team sees what is offered where.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000a7d01', 'catalogue.admin@gym.bt', '{"full_name":"Sangay Admin"}'),
  ('00000000-0000-0000-0000-0000000a7d02', 'catalogue.owner@gym.bt', '{"full_name":"Nima Owner"}'),
  ('00000000-0000-0000-0000-0000000a7d03', 'catalogue.desk@gym.bt', '{"full_name":"Kinley Desk"}'),
  ('00000000-0000-0000-0000-0000000a7d04', 'catalogue.other@gym.bt', '{"full_name":"Jigme Other"}');
update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-0000000a7d01';
set role authenticated;

-- ---- The seeded lists ------------------------------------------------------------------------
set role anon;
select t.as_user(null);
select t.eq((select count(*) from public.service_categories)::int, 5, 'five groups, for visitors too');
select t.eq((select count(*) from public.service_offerings)::int, 19, 'nineteen services');
select t.eq((select string_agg(o.name, ', ' order by o.sort_order) from public.service_offerings o
             join public.service_categories c on c.id = o.category_id where c.name = 'Fitness & Gyms'),
            'Gym & Strength Training, Personal Training, Combat & Martial Arts, Group Classes', 'Fitness & Gyms has its four');
set role authenticated;
select id as fitness from public.service_categories where name = 'Fitness & Gyms' \gset
select id as mind from public.service_categories where name = 'Mind & Mental Wellness' \gset
select id as strength from public.service_offerings where name = 'Gym & Strength Training' \gset
select id as personal from public.service_offerings where name = 'Personal Training' \gset
select id as yoga from public.service_offerings where name = 'Yoga' \gset

-- ---- Only the team keeps them ----------------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000a7d02');
select t.fails($$select public.save_service_category(null, '{"name":"Mine"}')$$, 'master data');
select t.fails(format($$select public.save_service_offering(null, '{"category_id":"%s","name":"Mine"}')$$, :'fitness'),
               'master data');
select t.fails($$select * from public.service_providers()$$, 'master data');

select t.as_user('00000000-0000-0000-0000-0000000a7d01');
select public.save_service_category(null, '{"name":" Water  Sports ","description":"Pools and rivers","sort_order":"60"}') as water \gset
select t.eq((select name || ' ' || sort_order from public.service_categories where id = :'water'), 'Water Sports 60',
            'a new group, its name tidied');
select t.fails($$select public.save_service_category(null, '{"name":"fitness & gyms"}')$$, 'already a group');
select public.save_service_offering(null, format('{"category_id":"%s","name":"Swimming Lessons"}', :'water')::jsonb) as swim \gset
select t.fails(format($$select public.save_service_offering(null, '{"category_id":"%s","name":"swimming lessons"}')$$, :'water'),
               'already has');
select t.fails($$select public.save_service_offering(null, '{"name":"Nowhere"}')$$, 'Choose the group');
select t.fails(format($$select public.delete_service_category(%L)$$, :'water'), 'has services');
select public.delete_service_offering(:'swim');
select public.delete_service_category(:'water');
select t.eq((select count(*) from public.service_categories where id = :'water')::int, 0, 'an empty group is deleted');

-- ---- A branch ticks what it offers -----------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000a7d02');
select public.register_venue('{"type":"gym","name":"Catalogue Gym","dzongkhag":"Thimphu","town":"Thimphu","phone":"+97517330001"}') as gym \gset
select public.add_venue_staff(:'gym', 'catalogue.desk@gym.bt', 'staff');
select t.eq(public.set_venue_services(:'gym', :'fitness', array[:'strength', :'personal']::uuid[]), 2, 'two ticked');
select t.eq(public.set_venue_services(:'gym', :'mind', array[:'yoga']::uuid[]), 1, 'and one in another group');
select t.eq(public.set_venue_services(:'gym', :'fitness', array[:'strength']::uuid[]), 1, 'unticking one in the group');
select t.eq((select count(*) from public.venue_services where venue_id = :'gym')::int, 2, 'the other group is untouched');
select t.fails(format($$select public.set_venue_services(%L, %L, array[%L]::uuid[])$$, :'gym', :'fitness', :'yoga'),
               'isn''t offered in this group');

select t.as_user('00000000-0000-0000-0000-0000000a7d03');
select t.fails(format($$select public.set_venue_services(%L, %L, '{}')$$, :'gym', :'fitness'), 'keep this branch''s details');
select t.as_user('00000000-0000-0000-0000-0000000a7d04');
select t.fails(format($$select public.set_venue_services(%L, %L, '{}')$$, :'gym', :'fitness'), 'keep this branch''s details');

-- ---- In use: turned off, never deleted -------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000a7d01');
select t.fails(format($$select public.delete_service_offering(%L)$$, :'strength'), 'Turn it off');
select t.fails(format($$select public.save_service_offering(%L, '{"category_id":"%s","name":"Gym & Strength Training"}')$$,
                      :'strength', :'mind'), 'stays in its group');
select public.save_service_offering(:'strength', format('{"category_id":"%s","name":"Gym & Strength Training","active":false}',
                                    :'fitness')::jsonb);
select t.eq((select string_agg(venue_name || ' ' || town || ', ' || dzongkhag, '; ') from public.service_providers()
             where offering_id = :'strength'), 'Catalogue Gym Thimphu, Thimphu', 'the team sees who offers what, and where');
select t.as_user('00000000-0000-0000-0000-0000000a7d02');
select t.eq(public.set_venue_services(:'gym', :'fitness', '{}'), 1, 'a turned-off service the branch has stays');
select t.fails(format($$select public.set_venue_services(%L, %L, array[%L]::uuid[])$$, :'gym', :'fitness', :'strength'),
               'isn''t offered in this group');

do $$ begin raise notice 'ALL SERVICE CATALOGUE CHECKS PASSED'; end $$;
