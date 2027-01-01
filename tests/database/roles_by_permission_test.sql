-- Roles work by what they allow, never by their name (20261211000002):
-- runs after scenario_test.sql (it uses its t.* helpers and super admin A).
-- A makes a Health Pro-wide role, Membership lead, that no code knows of.
-- Owner Tashi runs Lead Gym with Desk Dema (Front desk), Lhamo (Membership
-- lead) and Tandin (Trainer); Pema and Kezang ask to join.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, email_confirmed_at, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000dd001', 'owner.dd@gym.bt', now(), '{"full_name":"Tashi Owner"}'),
  ('00000000-0000-0000-0000-0000000dd002', 'desk.dd@gym.bt', now(), '{"full_name":"Dema Desk"}'),
  ('00000000-0000-0000-0000-0000000dd003', 'lead.dd@gym.bt', now(), '{"full_name":"Lhamo Lead"}'),
  ('00000000-0000-0000-0000-0000000dd004', 'trainer.dd@gym.bt', now(), '{"full_name":"Tandin Trainer"}'),
  ('00000000-0000-0000-0000-0000000dd005', 'pema.dd@x.bt', now(), '{"full_name":"Pema Dd"}'),
  ('00000000-0000-0000-0000-0000000dd006', 'kezang.dd@x.bt', now(), '{"full_name":"Kezang Dd"}');

-- Who was told [title] with [link] (and a body like [body]), whoever is signed in.
create or replace function t.told(title text, link text, body text default '%') returns text
language sql security definer as $$
  select string_agg(n.user_id::text, ',' order by n.user_id) from public.notifications n
  where n.title = told.title and n.link = told.link and n.body like told.body
$$;
grant execute on function t.told(text, text, text) to authenticated;
set role authenticated;

-- ---- The right to approve join requests --------------------------------------
select t.eq((select module_key || ':' || name from public.permissions where key = 'gym.approve_joins'),
            'gym_membership:Approve join requests', 'approving join requests is a right of its own, in the gym module');
select t.eq((select string_agg(r.key, ',' order by r.key) from public.role_permissions rp
             join public.roles r on r.id = rp.role_id
             where rp.permission_key = 'gym.approve_joins' and r.organisation_id is null),
            'manager,owner', '...the Owner and Manager have it to start with, not the front desk or trainers');
select t.eq((select count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
             where n.nspname = 'public' and p.proname in ('notify_venue_staff', 'is_venue_manager'))::int, 0,
            'nothing picks staff by role key any more');

-- ---- A role the team makes works everywhere, like one that comes with Health Pro
select t.as_user('00000000-0000-0000-0000-00000000000a');
select public.save_role(null, 'venue', 'Membership lead', 'Runs memberships', true,
                        array['gym.register', 'gym.approve_joins', 'gym.payments', 'gym.members', 'venue.edit']) as lead_role \gset
select key as lead_key from public.roles where id = :'lead_role' \gset
select t.eq((select organisation_id is null from public.roles where id = :'lead_role'), true,
            'the super admin''s new role is Health Pro-wide: every organisation has it');

select t.as_user('00000000-0000-0000-0000-0000000dd001');
select public.register_venue('{"type":"gym","name":"Lead Gym","dzongkhag":"Paro","phone":"+97517400001"}') as gym \gset
select public.add_venue_staff(:'gym', 'desk.dd@gym.bt', 'staff');
select public.add_venue_staff(:'gym', 'lead.dd@gym.bt', :'lead_key');
select public.add_venue_staff(:'gym', 'trainer.dd@gym.bt', 'trainer');

select t.as_user('00000000-0000-0000-0000-0000000dd003');
select t.eq((select x->>'role_name' from jsonb_array_elements(to_jsonb(public.my_venues())) x
             where x->'venue'->>'id' = :'gym'), 'Membership lead', 'the owner gives it like any other role');

-- ---- Told by right, not by role ------------------------------------------------
select t.as_user('00000000-0000-0000-0000-00000000000a');
select public.review_venue(:'gym', true);
select t.eq(t.told('Lead Gym is live on Health Pro', '/manage/' || :'gym'),
            '00000000-0000-0000-0000-0000000dd001,00000000-0000-0000-0000-0000000dd003',
            'verified: the owner and the lead (they edit the venue) are told, not the desk or the trainer');

select t.as_user('00000000-0000-0000-0000-0000000dd001');
select public.gym_save_plan(:'gym', null, 'Monthly', null, 30, 1500, true) as plan \gset
select public.gym_save_settings(:'gym', 'Bank of Bhutan', '200123456789', 'Lead Gym', null, '{7}', 'managers');

select t.as_user('00000000-0000-0000-0000-0000000dd005');
select public.gym_request_subscription(:'plan') as sub \gset
select t.eq(t.told('New membership request', '/gyms/' || :'gym' || '/manage/requests'),
            '00000000-0000-0000-0000-0000000dd001,00000000-0000-0000-0000-0000000dd002,00000000-0000-0000-0000-0000000dd003',
            'a membership request: everyone who confirms payments, not the trainer');
select public.gym_cancel_subscription(:'sub');
select t.eq(t.told('Request cancelled', '/gyms/' || :'gym' || '/manage/requests'),
            '00000000-0000-0000-0000-0000000dd001,00000000-0000-0000-0000-0000000dd002,00000000-0000-0000-0000-0000000dd003',
            '...and its cancelling');

-- ---- Requests to join, when the gym leaves them to those allowed -------------
select public.gym_request_to_join(:'gym') as pema_req \gset
select t.eq(t.told('New request to join', '/gyms/' || :'gym' || '/manage/requests', 'Pema%'),
            '00000000-0000-0000-0000-0000000dd001,00000000-0000-0000-0000-0000000dd003',
            'only those who approve join requests are told: the owner and the lead');
select t.as_user('00000000-0000-0000-0000-0000000dd002');
select t.eq(public.gym_can_answer_joins(:'gym'), false, 'the front desk can''t answer it');
select t.fails(format($$select public.gym_decline_join_request(%L)$$, :'pema_req'), 'approve join requests');
select t.as_user('00000000-0000-0000-0000-0000000dd003');
select t.eq(public.gym_can_answer_joins(:'gym'), true, '...the lead, with no Manager role, can');
select public.gym_decline_join_request(:'pema_req', 'Full this month');
select t.eq((select status from public.gym_join_requests where id = :'pema_req'), 'declined', '...and answers it');

-- The team takes the right away from the role: the lead no longer answers.
select t.as_user('00000000-0000-0000-0000-00000000000a');
select public.save_role(:'lead_role', null, 'Membership lead', 'Runs memberships', true,
                        array['gym.register', 'gym.payments', 'gym.members', 'venue.edit']);
select t.as_user('00000000-0000-0000-0000-0000000dd003');
select t.eq(public.gym_can_answer_joins(:'gym'), false, 'without the right, the lead can''t answer either');

-- The front desk answers: everyone who registers members is told.
select t.as_user('00000000-0000-0000-0000-0000000dd001');
select public.gym_save_settings(:'gym', 'Bank of Bhutan', '200123456789', 'Lead Gym', null, '{7}', 'desk');
select t.as_user('00000000-0000-0000-0000-0000000dd006');
select public.gym_request_to_join(:'gym') as kezang_req \gset
select t.eq(t.told('New request to join', '/gyms/' || :'gym' || '/manage/requests', 'Kezang%'),
            '00000000-0000-0000-0000-0000000dd001,00000000-0000-0000-0000-0000000dd002,00000000-0000-0000-0000-0000000dd003',
            'the front desk answers: the owner, the desk and the lead are told, not the trainer');
select t.as_user('00000000-0000-0000-0000-0000000dd002');
select public.gym_decline_join_request(:'kezang_req', 'Full this month');
select t.eq((select status from public.gym_join_requests where id = :'kezang_req'), 'declined', '...and the desk answers it');

-- People read "organisation" and "branch" on Roles & permissions, never "venue".
select t.eq((select count(*) from public.permissions where concat_ws(' ', name, description) ~* '\mvenues?\M|\mthe gym\M'), 0::bigint,
            'no permission says venue or the gym');
select t.eq((select count(*) from public.roles where is_system and concat_ws(' ', name, description) ~* '\mvenues?\M'), 0::bigint,
            'no role that comes with Health Pro says venue');

do $$ begin raise notice 'ALL ROLES BY PERMISSION CHECKS PASSED'; end $$;
