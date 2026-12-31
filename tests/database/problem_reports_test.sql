-- Problem reports from the QR code on the wall (20261231000008): runs after scenario_test.sql (it uses its t.* helpers).
-- Owner Pema runs Report Gym with manager Sonam and desk Karma; Ugyen runs another place. Anyone reports, only the
-- owner reads, until they give the right to another role.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000c0a01', 'report.owner@gym.bt', '{"full_name":"Pema Owner"}'),
  ('00000000-0000-0000-0000-0000000c0a02', 'report.manager@gym.bt', '{"full_name":"Sonam Manager"}'),
  ('00000000-0000-0000-0000-0000000c0a03', 'report.desk@gym.bt', '{"full_name":"Karma Desk"}'),
  ('00000000-0000-0000-0000-0000000c0a04', 'report.other@gym.bt', '{"full_name":"Ugyen Other"}');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000c0a01');
select public.register_venue('{"type":"gym","name":"Report Gym","dzongkhag":"Thimphu","phone":"+97517400201"}') as gym \gset
select public.add_venue_staff(:'gym', 'report.manager@gym.bt', 'manager');
select public.add_venue_staff(:'gym', 'report.desk@gym.bt', 'staff');
select t.as_user('00000000-0000-0000-0000-0000000c0a04');
select public.register_venue('{"type":"gym","name":"Report Other","dzongkhag":"Haa","phone":"+97517400202"}') as other \gset

-- ---- Not before the team has checked the place ----------------------------------------------------
select set_config('request.jwt.claim.sub', '', false);
set role anon;
select t.fails(format($$select public.gym_report_problem(%L, '{"category":"safety","details":"Wet floor"}')$$, :'gym'), 'isn''t taking reports');
reset role;
update public.venues set verification_status = 'verified' where id in (:'gym', :'other');

-- ---- Anyone reports, with no account --------------------------------------------------------------
set role anon;
select public.gym_report_problem(:'gym', '{"category":"equipment","details":"  The treadmill cable is torn  ","spot":"Upstairs","name":"","phone":""}');
select t.fails(format($$select public.gym_report_problem(%L, '{"category":"nope","details":"Something"}')$$, :'gym'), 'Choose what the problem is about');
select t.fails(format($$select public.gym_report_problem(%L, '{"category":"safety","details":"  a "}')$$, :'gym'), 'Say what happened');
select t.fails(format($$select public.gym_report_problem(%L, '{"category":"safety","details":"Wet floor","phone":"12"}')$$, :'gym'), 'valid phone number');
select t.fails($$select public.gym_report_problem('00000000-0000-0000-0000-000000000099', '{"category":"safety","details":"Wet floor"}')$$, 'isn''t on Health Pro');
select t.fails('select count(*) from public.gym_problem_reports', 'permission denied');

-- ---- A signed-in one leaves only what they typed --------------------------------------------------
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000c0a03');
select public.gym_report_problem(:'gym', '{"category":"behaviour","details":"Shouted at a member","name":"Karma","phone":"17 40 02 03"}');
select t.eq((select count(*) from public.gym_problem_reports), 0::bigint, 'the desk can''t read them, its own included');
select t.as_user('00000000-0000-0000-0000-0000000c0a02');
select t.eq((select count(*) from public.gym_problem_reports), 0::bigint, 'nor the manager, until the owner allows it');
select t.as_user('00000000-0000-0000-0000-0000000c0a04');
select t.eq((select count(*) from public.gym_problem_reports), 0::bigint, 'nor another place''s owner');

-- ---- The owner is told, reads and answers ---------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000c0a01');
select t.eq((select count(*) from public.gym_problem_reports where status = 'new'), 2::bigint, 'the owner sees both');
select t.eq((select details || '|' || spot || '|' || coalesce(reporter_name, '-') || '|' || coalesce(reporter_phone, '-')
             from public.gym_problem_reports where category = 'equipment'),
            'The treadmill cable is torn|Upstairs|-|-', 'trimmed, and nobody named');
select t.eq((select reporter_phone from public.gym_problem_reports where category = 'behaviour'), '+97517400203', 'the phone they left');
select id as report from public.gym_problem_reports where category = 'equipment' \gset
reset role;
select t.eq((select string_agg(distinct p.email, ',') from public.notifications n join auth.users p on p.id = n.user_id
             where n.title = 'New problem report'), 'report.owner@gym.bt', 'only the owner is told');
select t.eq((select count(*) from public.notifications where link = '/gyms/' || :'gym' || '/manage/problems?open=' || :'report'),
            1::bigint, 'the notice opens the report');
set role authenticated;
select public.gym_answer_problem(:'report', 'resolved', ' Cable replaced ');
select t.eq((select status || '|' || note || '|' || handled_by from public.gym_problem_reports where id = :'report'),
            'resolved|Cable replaced|00000000-0000-0000-0000-0000000c0a01', 'resolved, with a note and who did');
select t.fails(format($$select public.gym_answer_problem(%L, 'gone')$$, :'report'), 'Choose where it stands');
select t.fails(format($$update public.gym_problem_reports set status = 'new' where id = %L$$, :'report'), 'permission denied');

select t.as_user('00000000-0000-0000-0000-0000000c0a02');
select t.fails(format($$select public.gym_answer_problem(%L, 'new')$$, :'report'), 'your role can''t answer');
select t.fails(format($$select public.gym_delete_problem(%L)$$, :'report'), 'your role can''t delete');

-- ---- The right, given to the manager's role --------------------------------------------------------
reset role;
insert into public.role_permissions (role_id, permission_key) select id, 'gym.problems' from public.roles where key = 'manager';
set role authenticated;
select t.eq((select count(*) from public.gym_problem_reports), 2::bigint, 'a manager given the right sees them');
select public.gym_delete_problem(:'report');
select t.eq((select count(*) from public.gym_problem_reports), 1::bigint, 'and deletes a prank');
reset role;
delete from public.role_permissions rp using public.roles r where r.id = rp.role_id and r.key = 'manager' and rp.permission_key = 'gym.problems';

-- ---- Nobody floods a branch ------------------------------------------------------------------------
select set_config('request.jwt.claim.sub', '', false);
set role anon;
select public.gym_report_problem(:'gym', '{"category":"other","details":"Again and again"}') from generate_series(1, 19);
select t.fails(format($$select public.gym_report_problem(%L, '{"category":"other","details":"One more"}')$$, :'gym'), 'many reports just now');
select public.gym_report_problem(:'other', '{"category":"other","details":"Another place still takes them"}');

reset role;
do $$ begin raise notice 'ALL PROBLEM REPORT CHECKS PASSED'; end $$;
