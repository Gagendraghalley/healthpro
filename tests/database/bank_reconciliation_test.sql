-- Bank reconciliation (20261231000019): runs after scenario_test.sql (it uses its t.* helpers).
-- Owner Dawa reconciles Recon Fitness's BoB account over two past months; desk Sonam and another owner can't.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000e0d01', 'recon.owner@gym.bt', '{"full_name":"Dawa Owner"}'),
  ('00000000-0000-0000-0000-0000000e0d02', 'recon.desk@gym.bt', '{"full_name":"Sonam Desk"}'),
  ('00000000-0000-0000-0000-0000000e0d03', 'recon.other@gym.bt', '{"full_name":"Karma Other"}');
-- m1 and m2: the two full months before this one; m0 the one before them.
select public.bhutan_today() as today, (date_trunc('month', public.bhutan_today()) - interval '3 months')::date as m0,
       (date_trunc('month', public.bhutan_today()) - interval '2 months')::date as m1,
       (date_trunc('month', public.bhutan_today()) - interval '1 month')::date as m2 \gset
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000e0d03');
select public.register_venue('{"type":"gym","name":"Recon Other","dzongkhag":"Thimphu","phone":"+97517600502"}') as other \gset
select t.as_user('00000000-0000-0000-0000-0000000e0d01');
select public.register_venue('{"type":"gym","name":"Recon Fitness","dzongkhag":"Thimphu","phone":"+97517600501"}') as gym \gset
select public.add_venue_staff(:'gym', 'recon.desk@gym.bt', 'staff');
select public.office_save_bank_account(:'gym', null, jsonb_build_object('bank', 'bob', 'account_name', 'Recon', 'account_number', '555000333',
  'opening_balance', 1000, 'opening_on', :'m0')) as bob \gset
create function pg_temp.entry(acc uuid, k text, d date, a int, r text default null) returns uuid language sql as $$
  select public.office_save_bank_entry(acc, null, jsonb_build_object('kind', k, 'entry_on', d, 'amount', a, 'reference', r)) $$;
create function pg_temp.fig(acc uuid, m date, k text) returns bigint language sql as $$
  select (public.office_bank_reconciliation(acc, m) -> 'figures' ->> k)::bigint $$;
create function pg_temp.said(acc uuid, m date, d text) returns uuid language sql as $$
  select (x ->> 'id')::uuid from jsonb_array_elements(public.office_bank_reconciliation(acc, m) -> 'statement') x where x ->> 'description' = d limit 1 $$;
grant execute on all functions in schema pg_temp to authenticated;

-- The book: an old cheque (m0), then m1: a deposit, a cheque the bank shows in m2, two deposits it shows as one.
select pg_temp.entry(:'bob', 'withdrawal', :'m0'::date + 5, 200, 'CHQ 77') as old \gset
select pg_temp.entry(:'bob', 'deposit', :'m1'::date + 2, 500, 'J500') as dep \gset
select pg_temp.entry(:'bob', 'withdrawal', :'m1'::date + 20, 300, '000123') as chq \gset
select pg_temp.entry(:'bob', 'deposit', :'m1'::date + 9, 100) as a1 \gset
select pg_temp.entry(:'bob', 'deposit', :'m1'::date + 9, 150) as a2 \gset

-- ---- Starting, and the statement ---------------------------------------------------------------------------
select t.fails(format($$select public.office_bank_import(%L, '[{"row":2,"on_day":"%s","money_in":100}]')$$, :'bob', :'m1'), 'first month');
select t.fails(format('select public.office_bank_start(%L, %L)', :'bob', :'m0'::date - 40), 'Choose a month');
select public.office_bank_start(:'bob', :'m1');
select t.fails(format($$select public.office_bank_import(%L, '[{"row":7,"on_day":"%s","money_in":100}]')$$, :'bob', :'m0'), 'Row 7: Choose a day');
select t.fails(format($$select public.office_bank_import(%L, '[{"row":2,"on_day":"%s","money_in":100,"money_out":5}]')$$, :'bob', :'m1'), 'not both');
select jsonb_build_array(
  jsonb_build_object('row', 2, 'on_day', :'m1'::date + 2, 'money_in', 50000, 'description', 'JRNL J500', 'reference', 'J500', 'kind', 'cash_deposit'),
  jsonb_build_object('row', 3, 'on_day', :'m1'::date + 4, 'money_out', 20000, 'description', 'old cheque', 'cheque_no', '77', 'kind', 'cheque_payment'),
  jsonb_build_object('row', 4, 'on_day', :'m1'::date + 10, 'money_in', 25000, 'description', 'both'),
  jsonb_build_object('row', 5, 'on_day', :'m1'::date + 12, 'money_out', 1050, 'description', 'sms', 'kind', 'charges'),
  jsonb_build_object('row', 6, 'on_day', :'m1'::date + 12, 'money_out', 1050, 'description', 'sms', 'kind', 'charges'),
  jsonb_build_object('row', 7, 'on_day', :'m1'::date + 14, 'money_in', 7000, 'description', 'in error'),
  jsonb_build_object('row', 8, 'on_day', :'m1'::date + 15, 'money_out', 7000, 'description', 'reversed', 'kind', 'reversal')) as lines \gset
select t.eq(public.office_bank_import(:'bob', :'lines')::text, '{"added": 7, "skipped": 0}', 'two alike in one statement are both kept');
select t.eq(public.office_bank_import(:'bob', :'lines')::text, '{"added": 0, "skipped": 7}', 'imported again: nothing twice');
-- 1000 + 500 - 200 (the old cheque) + 250 - 21 = 1529, in chhetrum with the opening 1000 the bank still held.
select public.office_bank_set_balance(:'bob', :'m1', 152900);
select t.eq(pg_temp.fig(:'bob', :'m1', 'book'), 125000::bigint, 'the book: 1000 - 200 + 500 - 300 + 250');

-- ---- Matching ----------------------------------------------------------------------------------------------
create function pg_temp.pair(acc uuid, m date, d text, variadic e uuid[]) returns int language sql as $$
  select public.office_bank_match(acc, jsonb_build_array(jsonb_build_object('statement', jsonb_build_array(pg_temp.said(acc, m, d)),
    'book', (select jsonb_agg(jsonb_build_object('source', 'entry', 'id', x)) from unnest(e) x))), 'manual') $$;
grant execute on all functions in schema pg_temp to authenticated;
select t.fails(format('select pg_temp.pair(%L, %L, %L, %L)', :'bob', :'m1', 'both', :'a1'), 'Nu. 150 apart');
select t.eq(pg_temp.pair(:'bob', :'m1', 'JRNL J500', :'dep'), 1, 'one to one');
select t.eq(pg_temp.pair(:'bob', :'m1', 'both', :'a1', :'a2'), 1, 'one to two');
select t.fails(format('select pg_temp.pair(%L, %L, %L, %L)', :'bob', :'m1', 'JRNL J500', :'dep'), 'already matched');
select t.eq(pg_temp.pair(:'bob', :'m1', 'old cheque', :'old'), 1, 'a cheque from before the start');
select t.eq(public.office_bank_match(:'bob', jsonb_build_array(jsonb_build_object('statement',
  jsonb_build_array(pg_temp.said(:'bob', :'m1', 'in error'), pg_temp.said(:'bob', :'m1', 'reversed')))), 'manual'), 1, 'a line and its reversal');
select t.eq(pg_temp.fig(:'bob', :'m1', 'unexplained'), 0::bigint, 'explained: the cheque not presented and the charges');
select t.eq(pg_temp.fig(:'bob', :'m1', 'book_out') || ' ' || pg_temp.fig(:'bob', :'m1', 'bank_out'), '30000 2100', 'each on its side');
select t.fails(format('select public.office_bank_finish(%L, %L)', :'bob', :'m1'), '2 lines are on the statement only');
select t.fails(format($$select public.office_bank_add_to_book(%L, '{"kind":"interest"}')$$, pg_temp.said(:'bob', :'m1', 'sms')), 'money out');
select pg_temp.said(:'bob', :'m1', 'sms') as sms \gset
select public.office_bank_add_to_book(:'sms', '{"kind":"charges"}') as charge \gset
select t.fails(format($$select public.office_bank_add_to_book(%L, '{"kind":"charges"}')$$, :'sms'), 'already matched');
select public.office_bank_note(:'bob', null, (select (x ->> 'id')::uuid from jsonb_array_elements(public.office_bank_reconciliation(:'bob', :'m1') -> 'statement') x
  where x ->> 'description' = 'sms' and x ->> 'match_id' is null), 'Charged twice, the bank will give it back');
select t.eq(pg_temp.fig(:'bob', :'m1', 'rounding') || ' ' || pg_temp.fig(:'bob', :'m1', 'unexplained'), '50 0', 'Nu. 10.50 booked as 11: 50 chhetrum of rounding');
reset role;
select t.eq((select count(*) from public.gym_expenses e where e.source = 'bank' and e.source_id = :'charge' and e.category = 'bank_charges' and e.amount = 11), 1::bigint, 'the charge is in Expenses');
set role authenticated;

-- A match whose line changed doesn't count any more.
select public.office_save_bank_entry(:'bob', :'dep', jsonb_build_object('kind', 'deposit', 'entry_on', :'m1'::date + 2, 'amount', 510));
select t.eq(pg_temp.fig(:'bob', :'m1', 'bank_in'), 50000::bigint, 'changed in the book: open again');
select public.office_save_bank_entry(:'bob', :'dep', jsonb_build_object('kind', 'deposit', 'entry_on', :'m1'::date + 2, 'amount', 500));
select t.eq(pg_temp.fig(:'bob', :'m1', 'bank_in'), 0::bigint, 'and put right');

-- ---- Finishing -----------------------------------------------------------------------------------------------
select t.fails(format('select public.office_bank_finish(%L, %L)', :'bob', :'m2'), 'Finish ' || to_char(:'m1'::date, 'FMMonth'));
select t.fails(format('select public.office_bank_finish(%L, (date_trunc(''month'', public.bhutan_today()) + interval ''1 month'')::date)', :'bob'), 'isn''t over');
select public.office_bank_set_balance(:'bob', :'m1', 152800);
select t.fails(format('select public.office_bank_finish(%L, %L)', :'bob', :'m1'), 'Nu. 1 is still unexplained');
select public.office_bank_set_balance(:'bob', :'m1', 152900);
select public.office_bank_finish(:'bob', :'m1');
select t.fails(format('select public.office_bank_set_balance(%L, %L, 5)', :'bob', :'m1'), 'reconciled and finished');
select t.fails(format('select public.office_delete_bank_entry(%L)', :'dep'), 'reconciled and finished');
select t.fails(format('select pg_temp.entry(%L, %L, %L, 5)', :'bob', 'deposit', :'m1'::date + 3), 'reconciled and finished');
select t.fails(format('select public.office_bank_delete_line(%L)', :'sms'), 'reconciled and finished');
select t.fails(format($$select public.office_bank_import(%L, '[{"row":2,"on_day":"%s","money_in":100}]')$$, :'bob', :'m1'), 'reconciled and finished');
select t.fails(format('select public.office_bank_start(%L, %L)', :'bob', :'m0'), 'already finished');

-- The cheque clears the month after: the finished month stays as it was.
select public.office_bank_import(:'bob', jsonb_build_array(jsonb_build_object('row', 2, 'on_day', :'m2'::date + 1, 'money_out', 30000, 'description', 'chq', 'cheque_no', '123')));
select t.eq(pg_temp.pair(:'bob', :'m2', 'chq', :'chq'), 1, 'cleared a month later');
select t.eq((public.office_bank_reconciliation(:'bob', :'m1') ->> 'changed') || ' ' || pg_temp.fig(:'bob', :'m1', 'book_out'), 'false 30000', 'still not presented in its own month');
select public.office_bank_set_balance(:'bob', :'m2', 122900);
select public.office_bank_finish(:'bob', :'m2');
select t.eq((select string_agg((x ->> 'finished_by') || ' ' || (x -> 'figures' ->> 'unexplained'), ', ') from jsonb_array_elements(public.office_bank_months(:'bob')) x where x ->> 'finished_at' is not null),
  'Dawa Owner 0, Dawa Owner 0', 'the months, each with its figures');
select t.fails(format('select public.office_bank_reopen(%L, %L)', :'bob', :'m1'), 'Only the last');
select public.office_bank_reopen(:'bob', :'m2');
select t.eq((select x ->> 'action' from jsonb_array_elements(public.office_bank_audit_log(:'bob')) x limit 1), 'reopened', 'the audit says who and what');

-- ---- Who may ---------------------------------------------------------------------------------------------------
select t.fails('select 1 from public.office_bank_statement_lines', 'permission denied');
select t.fails(format('select public.office_bank_figures(%L, %L)', :'bob', :'m1'), 'permission denied');
select t.as_user('00000000-0000-0000-0000-0000000e0d02');
select t.fails(format('select public.office_bank_reconciliation(%L, %L)', :'bob', :'m1'), 'isn''t there');
select t.as_user('00000000-0000-0000-0000-0000000e0d03');
select t.fails(format('select public.office_bank_audit_log(%L)', :'bob'), 'isn''t there');
select t.fails(format('select public.office_bank_add_to_book(%L, ''{"kind":"charges"}'')', :'sms'), 'isn''t there');
select t.fails(format('select public.office_bank_reopen(%L, %L)', :'bob', :'m1'), 'isn''t there');

-- The lock doesn't keep an account from going with its organisation.
reset role;
begin;
delete from public.office_bank_accounts a where a.id = :'bob';
select t.eq((select count(*) from public.office_bank_entries x where x.account_id = :'bob') + (select count(*) from public.office_bank_matches m where m.account_id = :'bob'), 0::bigint, 'its entries and matches go too');
rollback;
do $$ begin raise notice 'ALL BANK RECONCILIATION CHECKS PASSED'; end $$;
