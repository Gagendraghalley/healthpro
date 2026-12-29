-- How an organisation keeps its payments book (20261229000001): runs after scenario_test.sql (it uses its t.* helpers).
-- Owner Pema runs Book Gym Thimphu and Book Gym Paro (one organisation) with manager Sonam and desk Karma; Ugyen runs
-- another place. Together until the owner chooses; the owner's choice holds at every branch.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000b0a01', 'book.owner@gym.bt', '{"full_name":"Pema Owner"}'),
  ('00000000-0000-0000-0000-0000000b0a02', 'book.manager@gym.bt', '{"full_name":"Sonam Manager"}'),
  ('00000000-0000-0000-0000-0000000b0a03', 'book.desk@gym.bt', '{"full_name":"Karma Desk"}'),
  ('00000000-0000-0000-0000-0000000b0a04', 'book.other@gym.bt', '{"full_name":"Ugyen Other"}');
set role authenticated;

select t.as_user('00000000-0000-0000-0000-0000000b0a01');
select public.register_venue('{"type":"gym","name":"Book Gym Thimphu","dzongkhag":"Thimphu","phone":"+97517400101"}') as thimphu \gset
select public.register_venue('{"type":"gym","name":"Book Gym Paro","dzongkhag":"Paro","phone":"+97517400102"}') as paro \gset
select public.add_venue_staff(:'thimphu', 'book.manager@gym.bt', 'manager');
select public.add_venue_staff(:'thimphu', 'book.desk@gym.bt', 'staff');
select t.as_user('00000000-0000-0000-0000-0000000b0a04');
select public.register_venue('{"type":"gym","name":"Book Other","dzongkhag":"Haa","phone":"+97517400103"}') as other \gset
reset role;
-- Paro joins Thimphu's organisation (the team does this in Organisations).
update public.venues set organisation_id = (select organisation_id from public.venues where id = :'thimphu')
where id = :'paro';
set role authenticated;

-- ---- Together until the owner chooses -----------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000b0a02');
select t.eq(public.gym_income_book(:'thimphu'), 'together', 'one book until the owner says otherwise');

-- ---- Only the owner chooses, and only one of the three --------------------------------------------
select t.fails(format($$select public.gym_set_income_book(%L, 'counter')$$, :'thimphu'), 'Only the owner');
select t.fails('select count(*) from public.gym_income_settings', 'permission denied');
select t.as_user('00000000-0000-0000-0000-0000000b0a01');
select t.fails(format($$select public.gym_set_income_book(%L, 'cash')$$, :'thimphu'), 'Choose Together, Memberships or Counter sales');
select t.fails(format($$select public.gym_set_income_book(%L, null)$$, :'thimphu'), 'Choose Together, Memberships or Counter sales');
select public.gym_set_income_book(:'thimphu', 'counter');
select public.gym_set_income_book(:'thimphu', 'memberships');
select t.eq(public.gym_income_book(:'thimphu'), 'memberships', 'a change replaces the one before');

-- ---- It is the organisation's: every branch, everyone who sees income --------------------------------
select t.eq(public.gym_income_book(:'paro'), 'memberships', 'the other branch keeps the same book');
select t.as_user('00000000-0000-0000-0000-0000000b0a02');
select t.eq(public.gym_income_book(:'thimphu'), 'memberships', 'the manager opens on the owner''s choice');
select t.as_user('00000000-0000-0000-0000-0000000b0a03');
select t.fails(format($$select public.gym_income_book(%L)$$, :'thimphu'), 'payments and income');

-- ---- Another organisation sees none of it ------------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000b0a04');
select t.fails(format($$select public.gym_income_book(%L)$$, :'thimphu'), 'payments and income');
select t.fails(format($$select public.gym_set_income_book(%L, 'together')$$, :'thimphu'), 'Only the owner');
select t.eq(public.gym_income_book(:'other'), 'together', 'their own book is apart');

reset role;
do $$ begin raise notice 'ALL INCOME BOOK CHECKS PASSED'; end $$;
