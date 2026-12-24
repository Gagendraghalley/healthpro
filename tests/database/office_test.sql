-- Office (20261224000001, 20261224000002): runs after scenario_test.sql (it uses its t.* helpers).
-- Owner Sonam runs Office Fitness with desk Pema (no Office rights); Dorji runs another place.
-- 1. Bank book: mBoB and bank money files itself into the account marked for it (mBoB the only BoB account),
--    the owner's own entries and transfers, moving a line, and the running balance.
-- 2. Assets: part of a set lost splits off; maintenance cost into Expenses; a write-off is final.
-- 3. Staff and payroll: October 2026 (31 days) worked out from the register, extras, paying it into Expenses
--    and the bank book, the paid month's register kept, undoing a payment.
-- 4. The team (Staff page) flows into the staff list: linked, not twice; taken off, they left.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000ff001', 'office.owner@fitness.bt', '{"full_name":"Sonam Owner"}'),
  ('00000000-0000-0000-0000-0000000ff002', 'office.desk@fitness.bt', '{"full_name":"Pema Desk"}'),
  ('00000000-0000-0000-0000-0000000ff003', 'office.other@fitness.bt', '{"full_name":"Dorji Other"}');
set role authenticated;

select t.as_user('00000000-0000-0000-0000-0000000ff001');
select public.register_venue('{"type":"gym","name":"Office Fitness","dzongkhag":"Thimphu","phone":"+97517500001"}') as gym \gset
select public.add_venue_staff(:'gym', 'office.desk@fitness.bt', 'staff');
select public.sales_set_pin(:'gym', '00000000-0000-0000-0000-0000000ff001', '4826');
select public.sales_open_shift(:'gym', 0, '4826') ->> 'shift_id' as shift \gset
select t.as_user('00000000-0000-0000-0000-0000000ff003');
select public.register_venue('{"type":"gym","name":"Office Other","dzongkhag":"Paro","phone":"+97517500002"}') as other \gset

-- ---- Only the owner (or someone given it) keeps the books --------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000ff002');
select t.fails(format($$select public.office_bank_balances(%L)$$, :'gym'), 'given the bank book');
select t.fails(format($$select public.office_save_asset(%L, null, '{"name":"Bench","category":"equipment"}')$$, :'gym'),
               'given the assets');
select t.fails(format($$select public.office_prepare_payroll(%L, date '2026-10-01')$$, :'gym'), 'given payroll');
select t.fails(format($$select public.office_save_employee(%L, null, '{"full_name":"Someone","joined_on":"2026-01-01"}')$$, :'gym'),
               'attendance or payroll');

-- ---- 1. Bank book --------------------------------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000ff001');
-- Before any account: an mBoB sale is in no book yet.
select public.sales_record_sale(:'gym', '{"lines":[{"name":"Day pass","price":300,"quantity":1}],"method":"mbob","reference":"111222"}')
  as sale1 \gset
select payment_id as pay1 from public.sales where id = :'sale1' \gset
select t.eq((public.office_bank_balances(:'gym') ->> 'unfiled')::int, 1, 'the mBoB sale waits to be filed');

select t.fails(format($$select public.office_save_bank_account(%L, null, '{"bank":"bob","account_name":"Office Fitness","account_number":"12"}')$$,
                      :'gym'), 'account number');
select t.fails(format($$select public.office_save_bank_account(%L, null, '{"bank":"other","account_name":"Office Fitness","account_number":"123456"}')$$,
                      :'gym'), 'bank''s name');
select t.fails(format($$select public.office_save_bank_account(%L, null, jsonb_build_object('bank','bob','account_name','Office Fitness',
                      'account_number','123456','opening_on', public.bhutan_today() + 1))$$, :'gym'), 'today or a day before');
-- The only BoB account takes mBoB, and the waiting sale is filed into it.
select public.office_save_bank_account(:'gym', null, jsonb_build_object('bank', 'bob', 'account_name', 'Office Fitness',
       'account_number', '2001 2345 6789', 'branch', 'Thimphu', 'opening_balance', 10000, 'opening_on', public.bhutan_today() - 10))
  as bob \gset
select t.eq((select account_number from public.office_bank_accounts where id = :'bob'), '200123456789', 'the number without spaces');
select t.eq((select bank_account_id from public.payments where id = :'pay1'), :'bob'::uuid, 'the earlier mBoB sale is filed into BoB');
select t.eq((public.office_bank_balances(:'gym') ->> 'unfiled')::int, 0, 'nothing left to file');
select t.fails(format($$select public.office_save_bank_account(%L, null, '{"bank":"bnb","account_name":"Another","account_number":"200123456789"}')$$,
                      :'gym'), 'already in the bank book');

-- A BNB account for transfers: a bank sale goes there; cash goes nowhere.
select public.office_save_bank_account(:'gym', null, jsonb_build_object('bank', 'bnb', 'account_name', 'Office Fitness',
       'account_number', '110022003300', 'opening_balance', 0, 'opening_on', public.bhutan_today() - 10, 'receives_transfers', true))
  as bnb \gset
select public.sales_record_sale(:'gym', '{"lines":[{"name":"Shake","price":250,"quantity":2}],"method":"bank","reference":"777888"}')
  as sale2 \gset
select payment_id as pay2 from public.sales where id = :'sale2' \gset
select public.sales_record_sale(:'gym', '{"lines":[{"name":"Water","price":30,"quantity":1}],"method":"cash"}') as sale3 \gset
select t.eq((select bank_account_id from public.payments where id = :'pay2'), :'bnb'::uuid, 'a bank transfer goes into the BNB account');
select t.eq((select bank_account_id from public.payments p join public.sales s on s.payment_id = p.id where s.id = :'sale3'), null::uuid,
            'cash is in no bank');
select public.sales_record_sale(:'gym', '{"lines":[{"name":"Day pass","price":300,"quantity":1}],"method":"mbob","reference":"333444"}');

-- An expense paid by mBoB comes out of BoB.
select public.gym_save_expense(:'gym', null, jsonb_build_object('spent_on', public.bhutan_today(), 'category', 'utilities',
       'amount', 1200, 'method', 'mbob', 'paid_to', 'Bhutan Power')) as power \gset
select t.eq((select bank_account_id from public.gym_expenses where id = :'power'), :'bob'::uuid, 'the mBoB expense is out of BoB');

-- The owner's own entries: a deposit and a transfer (both sides).
select t.fails(format($$select public.office_save_bank_entry(%L, null, jsonb_build_object('entry_on', public.bhutan_today() - 20,
                      'kind','deposit','amount',100))$$, :'bob'), 'from the opening balance');
select t.fails(format($$select public.office_save_bank_entry(%L, null, jsonb_build_object('entry_on', public.bhutan_today(),
                      'kind','transfer_out','amount',100))$$, :'bob'), 'the account it went to');
select public.office_save_bank_entry(:'bob', null, jsonb_build_object('entry_on', public.bhutan_today() - 2, 'kind', 'deposit',
       'amount', 5000, 'reference', 'DEP-1')) as deposit \gset
select public.office_save_bank_entry(:'bob', null, jsonb_build_object('entry_on', public.bhutan_today() - 1, 'kind', 'transfer_out',
       'amount', 2000, 'to_account_id', :'bnb')) as transfer \gset
select t.eq((select string_agg(kind || ':' || amount || ':' || description, ',' order by kind) from public.office_bank_entries
             where transfer_id is not null), 'transfer_in:2000:Transfer from Office Fitness 6789,transfer_out:2000:Transfer to Office Fitness 3300',
            'a transfer writes both sides');

-- BoB's book: 10000 brought forward, +300 +300 +5000 -1200 -2000.
select public.office_bank_book(:'bob', public.bhutan_today() - 30, public.bhutan_today()) as book \gset
select t.eq((:'book'::jsonb ->> 'opening')::int, 10000, 'the opening balance is brought forward');
select t.eq((select sum((l ->> 'money_in')::int - (l ->> 'money_out')::int) from jsonb_array_elements(:'book'::jsonb -> 'lines') l)::int,
            2400, 'the lines add up');
select t.eq((select string_agg(l ->> 'source', ',' order by (l ->> 'on_day'), (l ->> 'at')) from jsonb_array_elements(:'book'::jsonb -> 'lines') l),
            'entry,entry,payment,payment,expense', 'oldest first: the deposit, the transfer, two sales, the power bill');
select t.eq((select (b ->> 'balance')::int from jsonb_array_elements(public.office_bank_balances(:'gym') -> 'accounts') b
             where b -> 'account' ->> 'id' = :'bob'), 12400, 'BoB stands at Nu. 12,400');
-- From yesterday: what came before is brought forward.
select t.eq((public.office_bank_book(:'bob', public.bhutan_today() - 1, public.bhutan_today()) ->> 'opening')::int, 15000,
            'the deposit is in the balance brought forward');

-- Moving the bank sale into BoB; BNB keeps only the transfer.
select t.fails(format($$select public.office_move_bank_line(%L, 'payment', %L, %L)$$, :'gym',
                      (select payment_id from public.sales where id = :'sale3'), :'bob'), 'by mBoB or bank');
select public.office_move_bank_line(:'gym', 'payment', :'pay2', :'bob');
select t.eq((select (b ->> 'balance')::int from jsonb_array_elements(public.office_bank_balances(:'gym') -> 'accounts') b
             where b -> 'account' ->> 'id' = :'bnb'), 2000, 'BNB has the transfer alone');
select t.eq((public.office_bank_balances(:'gym') -> 'accounts' -> 0 -> 'account' ->> 'bank'), 'bnb', 'accounts by bank');
-- A transfer is deleted as the pair; an account with lines stays.
select public.office_delete_bank_entry(:'transfer');
select t.eq((select count(*)::int from public.office_bank_entries where transfer_id is not null), 0, 'both sides of the transfer go');
select t.fails(format($$select public.office_delete_bank_account(%L)$$, :'bob'), 'Turn it off instead');

-- Others see none of it.
select t.as_user('00000000-0000-0000-0000-0000000ff002');
select t.eq((select count(*)::int from public.office_bank_accounts), 0, 'the desk sees no bank accounts');
select t.as_user('00000000-0000-0000-0000-0000000ff003');
select t.fails(format($$select public.office_bank_book(%L, public.bhutan_today() - 1, public.bhutan_today())$$, :'bob'), 'isn''t there');
select t.fails(format($$select public.office_move_bank_line(%L, 'payment', %L, %L)$$, :'other', :'pay2', :'bob'), 'open bank accounts');

-- ---- 2. Assets ---------------------------------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000ff001');
select public.office_save_asset(:'gym', null, '{"name":"Dumbbells 10 kg","category":"equipment","quantity":20,"unit_cost":1500}')
  as dumbbells \gset
select public.office_save_asset(:'gym', null, jsonb_build_object('name', 'Treadmill', 'category', 'machine', 'unit_cost', 120000,
       'bought_on', public.bhutan_today() - 300)) as treadmill \gset
select t.fails(format($$select public.office_save_asset(%L, null, '{"name":"X","category":"equipment"}')$$, :'gym'), '2 characters');
select t.fails(format($$select public.office_save_asset(%L, null, jsonb_build_object('name','Bench','category','equipment','branch_id',%L))$$,
                      :'gym', :'other'), 'organisation''s branches');
-- 2 of 20 lost: they split off, at their cost.
select t.fails(format($$select public.office_record_asset_event(%L, '{"kind":"lost","quantity":21}')$$, :'dumbbells'), '1 to 20');
select public.office_record_asset_event(:'dumbbells', '{"kind":"lost","quantity":2,"note":"Not found after the stock check"}') as lost \gset
select t.eq((select quantity || ' ' || status from public.office_assets where id = :'dumbbells'), '18 in_use', '18 still in use');
select t.eq((select a.quantity || ' ' || a.status || ' ' || e.amount from public.office_asset_events e join public.office_assets a on a.id = e.asset_id
             where e.id = :'lost'), '2 lost 3000', 'the 2 lost are their own line, Nu. 3,000 lost');
select t.fails(format($$select public.office_record_asset_event(%L, '{"kind":"back_in_use"}')$$, :'dumbbells'), 'already in use');
-- Maintenance with its cost into Expenses (by mBoB, so out of BoB); still with the repairer.
select public.office_record_asset_event(:'treadmill', jsonb_build_object('kind', 'maintenance', 'amount', 800, 'done_by', 'Druk Fitness Repairs',
       'working', false, 'record_expense', true, 'method', 'mbob', 'next_service_on', public.bhutan_today() + 90)) as service \gset
select t.eq((select status from public.office_assets where id = :'treadmill'), 'under_maintenance', 'with the repairer');
select t.eq((select x.category || ' ' || x.amount || ' ' || (x.bank_account_id = :'bob'::uuid)
             from public.office_asset_events e join public.gym_expenses x on x.id = e.expense_id where e.id = :'service'),
            'maintenance 800 true', 'the cost is a maintenance expense, out of BoB');
select public.office_record_asset_event(:'treadmill', '{"kind":"repair","amount":0,"working":true}');
select public.office_record_asset_event(:'treadmill', '{"kind":"disposed","amount":20000}');
select t.fails(format($$select public.office_record_asset_event(%L, '{"kind":"back_in_use"}')$$, :'treadmill'), 'written off');
select t.as_user('00000000-0000-0000-0000-0000000ff002');
select t.eq((select count(*)::int from public.office_assets), 0, 'the desk sees no assets');
select t.as_user('00000000-0000-0000-0000-0000000ff001');

-- ---- 3. Staff and payroll (October 2026: 31 days) ---------------------------------------------
select t.fails(format($$select public.office_save_employee(%L, null, '{"full_name":"Tashi","joined_on":"2026-09-01","cid":"123"}')$$, :'gym'),
               '11 digits');
select public.office_save_employee(:'gym', null, '{"full_name":"Tashi Dema","position":"Trainer","cid":"11504001234","joined_on":"2026-09-01",
       "pay":{"basic_pay":31000,"pf_percent":10,"allowances":[{"name":"House rent","amount":3100}],"deductions":[{"name":"TDS","amount":500}]}}')
  as tashi \gset
select public.office_save_employee(:'gym', null, '{"full_name":"Kinley Wangmo","position":"Cleaner","joined_on":"2026-10-16",
       "pay":{"basic_pay":15500}}') as kinley \gset
select t.fails(format($$select public.office_mark_attendance(%L, date '2026-10-10', jsonb_build_array(jsonb_build_object('employee_id',%L,'status','present')))$$,
                      :'gym', :'kinley'), 'didn''t work here');
select public.office_mark_attendance(:'gym', date '2026-10-05', jsonb_build_array(jsonb_build_object('employee_id', :'tashi', 'status', 'absent')));
select public.office_mark_attendance(:'gym', date '2026-10-06', jsonb_build_array(jsonb_build_object('employee_id', :'tashi', 'status', 'half_day')));
select public.office_mark_attendance(:'gym', date '2026-10-07', jsonb_build_array(jsonb_build_object('employee_id', :'tashi', 'status', 'leave'),
       jsonb_build_object('employee_id', :'tashi', 'status', 'present')));
select t.eq((select status from public.office_attendance where employee_id = :'tashi' and day = '2026-10-07'), 'present', 'the last mark stands');
select t.eq(public.office_prepare_payroll(:'gym', date '2026-10-01'), 2, 'two payslips for October');
-- Tashi: 31 - 1 absent - half a day = 29.5 paid days. Basic 29,500, rent 2,950; PF 10% 2,950 and TDS 500.
select t.eq((select paid_days || ' ' || earned_basic || ' ' || gross || ' ' || total_deductions || ' ' || net || ' ' || unmarked
             from public.office_payslips where employee_id = :'tashi'), '29.5 29500 32450 3450 29000 28', 'Tashi''s October');
select t.eq((select deductions -> 0 ->> 'name' from public.office_payslips where employee_id = :'tashi'), 'Provident fund (10%)', 'the PF line');
-- Kinley joined on the 16th: 16 of 31 days.
select t.eq((select employed_days || ' ' || earned_basic || ' ' || net from public.office_payslips where employee_id = :'kinley'),
            '16 8000 8000', 'Kinley from the 16th');
-- A bonus this month only, kept when the month is worked out again.
select id as slip from public.office_payslips where employee_id = :'tashi' \gset
select t.fails(format($$select public.office_save_payslip(%L, '[{"name":"Bonus","amount":1000}]')$$, :'slip'), 'paid or taken off');
select public.office_save_payslip(:'slip', '[{"name":"Bonus","amount":1000,"kind":"earning"}]', 'Well done');
select t.eq((select net from public.office_payslips where id = :'slip'), 30000, 'the bonus is paid');
select public.office_prepare_payroll(:'gym', date '2026-10-01');
select t.eq((select net || ' ' || note from public.office_payslips where id = :'slip'), '30000 Well done', 'worked out again, the bonus stays');
select t.as_user('00000000-0000-0000-0000-0000000ff002');
select t.eq((select count(*)::int from public.office_payslips), 0, 'the desk sees no payslips');
select t.eq((select count(*)::int from public.office_employee_pay), 0, 'nor anyone''s pay');
select t.as_user('00000000-0000-0000-0000-0000000ff001');

-- Paid by bank from BoB: into Expenses (salaries) and out of BoB.
select t.fails(format($$select public.office_pay_payslips(%L, array[%L]::uuid[], '{"method":"cheque"}')$$, :'gym', :'slip'), 'how it was paid');
select t.eq(public.office_pay_payslips(:'gym', array[:'slip']::uuid[], jsonb_build_object('method', 'bank', 'reference', 'SAL-OCT',
            'bank_account_id', :'bob', 'paid_on', public.bhutan_today())), 1, 'one paid');
select t.eq((select x.category || ' ' || x.amount || ' ' || x.paid_to || ' ' || (x.bank_account_id = :'bob'::uuid) || ' ' || x.note
             from public.office_payslips s join public.gym_expenses x on x.id = s.expense_id where s.id = :'slip'),
            'salaries 30000 Tashi Dema true Salary for October 2026 · SAL-OCT', 'the salary is an expense out of BoB');
select t.fails(format($$select public.office_save_payslip(%L, '[]')$$, :'slip'), 'Undo the payment');
select t.fails(format($$select public.office_mark_attendance(%L, date '2026-10-08', jsonb_build_array(jsonb_build_object('employee_id',%L,'status','absent')))$$,
                      :'gym', :'tashi'), 'stays as it was paid');
select t.eq(public.office_prepare_payroll(:'gym', date '2026-10-01'), 1, 'a paid payslip is left as it is');
select t.fails(format($$select public.office_delete_employee(%L)$$, :'tashi'), 'Set the day they left');
-- Undone: a draft again, its expense gone.
select expense_id as salary from public.office_payslips where id = :'slip' \gset
select public.office_unpay_payslip(:'slip');
select t.eq((select status from public.office_payslips where id = :'slip'), 'draft', 'a draft again');
select t.eq((select count(*)::int from public.gym_expenses where id = :'salary'), 0, 'its expense is removed');
select t.fails(format($$select public.office_prepare_payroll(%L, date_trunc('month', public.bhutan_today())::date + 31)$$, :'gym'),
               'this month or one before');
-- Someone with only draft payslips can be removed.
select public.office_delete_employee(:'kinley');
select t.eq((select count(*)::int from public.office_payslips where employee_id = :'kinley'), 0, 'their draft goes with them');

-- ---- 4. The team flows into the staff list (20261224000002) ----------------------------------------
-- Pema, on the team (the desk), is on the list by herself from the day she was added; Sonam, the owner, isn't.
select t.eq((select full_name || ' · ' || position || ' · ' || (joined_on = public.bhutan_today())
             from public.office_employees where user_id = '00000000-0000-0000-0000-0000000ff002'),
            'Pema Desk · Front desk · true', 'the desk is on the staff list');
select t.eq((select count(*)::int from public.office_employees where user_id = '00000000-0000-0000-0000-0000000ff001'), 0,
            'the owner isn''t');
-- Karma was added by hand; given the app and put on the team, the same record is linked, not a second one.
select public.office_save_employee(:'gym', null, '{"full_name":"Karma Guard","position":"Guard","email":"Office.Karma@fitness.bt",
       "joined_on":"2026-03-01"}') as karma \gset
reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000ff004', 'office.karma@fitness.bt', '{"full_name":"Karma W"}');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000ff001');
select public.add_venue_staff(:'gym', 'office.karma@fitness.bt', 'staff');
select t.eq((select count(*)::int || ' ' || min(full_name) || ' ' || min(joined_on)::text from public.office_employees
             where user_id = '00000000-0000-0000-0000-0000000ff004'), '1 Karma Guard 2026-03-01', 'linked to the hand-made record');
select t.eq((select (user_id = '00000000-0000-0000-0000-0000000ff004')::text from public.office_employees where id = :'karma'), 'true',
            'the same one');
select t.fails(format($$select public.office_delete_employee(%L)$$, :'karma'), 'on the team');
-- Taken off the team: the day he left is today. Put back: working again.
select public.remove_venue_staff(:'gym', '00000000-0000-0000-0000-0000000ff004');
select t.eq((select left_on = public.bhutan_today() from public.office_employees where id = :'karma'), true, 'left when taken off the team');
select public.add_venue_staff(:'gym', 'office.karma@fitness.bt', 'manager');
select t.eq((select left_on is null from public.office_employees where id = :'karma'), true, 'back on the team, working again');
select t.eq((select count(*)::int from public.office_employees where organisation_id = (select organisation_id from public.venues where id = :'gym')),
            3, 'Tashi, Pema and Karma: no one twice');

-- Another organisation sees none of it.
select t.as_user('00000000-0000-0000-0000-0000000ff003');
select t.eq((select count(*)::int from public.office_employees), 0, 'Dorji sees no one else''s staff');
select t.fails(format($$select public.office_save_payslip(%L, '[]')$$, :'slip'), 'isn''t there');

reset role;
do $$ begin raise notice 'ALL OFFICE CHECKS PASSED'; end $$;
