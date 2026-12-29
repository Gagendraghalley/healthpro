-- Every bit of money out is in Expenses (20261228000001): runs after office_test.sql (it uses scenario_test.sql's t.* helpers).
-- Owner Deki runs Outflow Fitness; Ama is a Health Pro super admin; Dorji runs another place.
-- 1. Bank book: bank charges always go in (once, not twice in the book); other money out when it was spending.
-- 2. Assets: what one cost goes in once, as equipment; part of a set doesn't; maintenance says where it came from.
-- 3. Payroll: the net pay and what was withheld (PF, TDS) are both Salaries; undone, both go.
-- 4. Health Pro: what the organisation pays for its plan goes in; voided, it goes.
-- Lines from Payroll, the bank book and Health Pro are changed there, never in Expenses.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000ee001', 'outflow.owner@fitness.bt', '{"full_name":"Deki Owner"}'),
  ('00000000-0000-0000-0000-0000000ee002', 'outflow.ama@healthpro.bt', '{"full_name":"Ama Admin"}'),
  ('00000000-0000-0000-0000-0000000ee003', 'outflow.other@fitness.bt', '{"full_name":"Dorji Other"}');
update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-0000000ee002';
set role authenticated;

select t.as_user('00000000-0000-0000-0000-0000000ee001');
select public.register_venue('{"type":"gym","name":"Outflow Fitness","dzongkhag":"Thimphu","phone":"+97517600001"}') as gym \gset
select organisation_id as org from public.venues where id = :'gym' \gset
reset role;
select t.eq(public.organisation_main_branch(:'org'), :'gym'::uuid, 'the one branch is the main branch');
set role authenticated;
select t.fails(format($$select public.organisation_main_branch(%L)$$, :'org'), 'permission denied');
select public.office_save_bank_account(:'gym', null, jsonb_build_object('bank', 'bob', 'account_name', 'Outflow Fitness',
       'account_number', '200999888777', 'opening_balance', 50000, 'opening_on', public.bhutan_today() - 60)) as bob \gset

-- Two new kinds, typed by hand.
select public.gym_save_expense(:'gym', null, jsonb_build_object('spent_on', public.bhutan_today(), 'category', 'fees',
       'amount', 900, 'method', 'cash', 'paid_to', 'Thimphu Thromde', 'note', 'Trade licence'));
select public.gym_save_expense(:'gym', null, jsonb_build_object('spent_on', public.bhutan_today(), 'category', 'bank_charges',
       'amount', 50, 'method', 'cash'));
select t.eq((select string_agg(category || ':' || coalesce(source, 'typed'), ',' order by category) from public.gym_expenses
             where venue_id = :'gym'), 'bank_charges:typed,fees:typed', 'fees and bank charges can be typed in');
reset role;
delete from public.gym_expenses where venue_id = :'gym';
set role authenticated;

-- ---- 1. Bank book --------------------------------------------------------------------------------
select public.office_save_bank_entry(:'bob', null, jsonb_build_object('entry_on', public.bhutan_today() - 3, 'kind', 'charges',
       'amount', 120, 'description', 'SMS charges', 'reference', 'CHG-11')) as charge \gset
select t.eq((select category || ' ' || amount || ' ' || method || ' ' || (bank_account_id = :'bob'::uuid) || ' ' || source || ' ' || note
             from public.gym_expenses where source_id = :'charge'),
            'bank_charges 120 bank true bank SMS charges · Outflow Fitness 8777 · CHG-11', 'bank charges are an expense out of BoB');
select t.eq((select venue_id from public.gym_expenses where source_id = :'charge'), :'gym'::uuid, 'at the main branch');
select public.office_bank_book(:'bob', public.bhutan_today() - 30, public.bhutan_today()) as book \gset
select t.eq((select string_agg((l ->> 'source') || ':' || (l ->> 'money_out') || ':' || coalesce(l ->> 'expense_category', '-'), ',')
             from jsonb_array_elements(:'book'::jsonb -> 'lines') l), 'entry:120:bank_charges', 'in the book once, as the entry');
select t.fails(format($$select public.gym_save_expense(%L, %L, jsonb_build_object('spent_on', public.bhutan_today(), 'category', 'other',
                      'amount', 1))$$, :'gym', (select id from public.gym_expenses where source_id = :'charge')), 'bank book');
select t.fails(format($$select public.gym_delete_expense(%L)$$, (select id from public.gym_expenses where source_id = :'charge')),
               'bank book');
-- Changed in the book: the expense follows.
select public.office_save_bank_entry(:'bob', :'charge', jsonb_build_object('entry_on', public.bhutan_today() - 2, 'kind', 'charges',
       'amount', 150, 'description', 'SMS charges'));
select t.eq((select amount || ' ' || (spent_on = public.bhutan_today() - 2) from public.gym_expenses where source_id = :'charge'), '150 true',
            'the expense follows the entry');
-- Other money out: spending when said so, else not.
select public.office_save_bank_entry(:'bob', null, jsonb_build_object('entry_on', public.bhutan_today() - 1, 'kind', 'money_out',
       'amount', 8000, 'description', 'Loan repaid')) as loan \gset
select t.eq((select count(*)::int from public.gym_expenses where source_id = :'loan'), 0, 'a loan repaid isn''t spending');
select public.office_save_bank_entry(:'bob', null, jsonb_build_object('entry_on', public.bhutan_today() - 1, 'kind', 'money_out',
       'amount', 15000, 'description', 'December rent', 'expense_category', 'rent')) as rent \gset
select t.eq((select category || ' ' || amount from public.gym_expenses where source_id = :'rent'), 'rent 15000', 'rent paid from the bank');
select t.fails(format($$select public.office_save_bank_entry(%L, null, jsonb_build_object('entry_on', public.bhutan_today(), 'kind',
                      'money_out', 'amount', 10, 'expense_category', 'holiday'))$$, :'bob'), 'what it was spent on');
select public.office_save_bank_entry(:'bob', :'rent', jsonb_build_object('entry_on', public.bhutan_today() - 1, 'kind', 'money_out',
       'amount', 15000, 'description', 'December rent'));
select t.eq((select count(*)::int from public.gym_expenses where source_id = :'rent'), 0, 'not spending any more: out of Expenses');
-- 50,000 - 150 - 8,000 - 15,000.
select t.eq((select (b ->> 'balance')::int from jsonb_array_elements(public.office_bank_balances(:'gym') -> 'accounts') b),
            26850, 'each counted once in the balance');
select public.office_delete_bank_entry(:'charge');
select t.eq((select count(*)::int from public.gym_expenses where source_id = :'charge'), 0, 'the entry removed, its expense goes');

-- ---- 2. Assets -----------------------------------------------------------------------------------
select public.office_save_asset(:'gym', null, jsonb_build_object('name', 'Kettlebells 16 kg', 'category', 'equipment', 'quantity', 5,
       'unit_cost', 2000, 'supplier', 'Druk Sports', 'bought_on', public.bhutan_today() - 5, 'record_expense', true, 'method', 'mbob'))
  as bells \gset
select t.eq((select x.category || ' ' || x.amount || ' ' || x.paid_to || ' ' || x.note || ' ' || (x.bank_account_id = :'bob'::uuid) || ' '
                    || x.source || ' ' || (x.spent_on = public.bhutan_today() - 5)
             from public.office_assets a join public.gym_expenses x on x.id = a.expense_id where a.id = :'bells'),
            'equipment 10000 Druk Sports Bought: 5 × Kettlebells 16 kg true asset true', 'what they cost is equipment, out of BoB');
select public.office_save_asset(:'gym', :'bells', jsonb_build_object('name', 'Kettlebells 16 kg', 'category', 'equipment', 'quantity', 5,
       'unit_cost', 2000, 'record_expense', true));
select t.eq((select count(*)::int from public.gym_expenses where source = 'asset' and source_id = :'bells'), 1, 'once only');
select t.fails(format($$select public.office_save_asset(%L, null, '{"name":"Mat","category":"equipment","record_expense":true}')$$, :'gym'),
               'cost of one');
-- An asset's purchase can be changed in Expenses (it isn't kept in step).
select public.gym_save_expense(:'gym', (select expense_id from public.office_assets where id = :'bells'),
       jsonb_build_object('spent_on', public.bhutan_today() - 5, 'category', 'equipment', 'amount', 9500, 'method', 'mbob'));
-- 1 of 5 lost splits off: its cost went in with the set.
select public.office_record_asset_event(:'bells', '{"kind":"lost","quantity":1}');
select id as lost_bell from public.office_assets where split_from = :'bells' \gset
select t.fails(format($$select public.office_save_asset(%L, %L, '{"name":"Kettlebells 16 kg","category":"equipment","unit_cost":2000,
                      "record_expense":true}')$$, :'gym', :'lost_bell'), 'part of a set');
-- Maintenance says where it came from.
select public.office_record_asset_event(:'bells', '{"kind":"maintenance","amount":400,"record_expense":true,"method":"cash"}') as service \gset
select t.eq((select x.source || ' ' || (x.source_id = :'bells'::uuid) from public.office_asset_events e
             join public.gym_expenses x on x.id = e.expense_id where e.id = :'service'), 'maintenance true', 'maintenance: from the asset');

-- ---- 3. Payroll (October 2026: 31 days) -----------------------------------------------------------
select public.office_save_employee(:'gym', null, '{"full_name":"Sangay Zam","position":"Trainer","joined_on":"2026-09-01",
       "pay":{"basic_pay":31000,"pf_percent":10,"deductions":[{"name":"TDS","amount":400},{"name":"GIS","amount":100}]}}') as sangay \gset
select public.office_prepare_payroll(:'gym', date '2026-10-01');
select id as slip from public.office_payslips where employee_id = :'sangay' \gset
-- An advance taken back is no money out (the advance was when it was given).
select public.office_save_payslip(:'slip', '[{"name":"Advance back","amount":2000,"kind":"deduction"}]');
select t.eq((select gross || ' ' || total_deductions || ' ' || net from public.office_payslips where id = :'slip'), '31000 5600 25400',
            'PF 3,100, TDS 400, GIS 100 and the advance back');
select public.office_pay_payslips(:'gym', array[:'slip']::uuid[], jsonb_build_object('method', 'cash', 'paid_on', public.bhutan_today()));
select t.eq((select string_agg(amount || ' ' || method || ' ' || note, ' | ' order by amount desc) from public.gym_expenses
             where source = 'payroll' and source_id = :'slip'),
            '25400 cash Salary for October 2026 | 3600 other Withheld from the salary for October 2026, to pay over: '
            || 'Provident fund (10%) Nu. 3,100, TDS Nu. 400, GIS Nu. 100', 'the pay and what was withheld, both Salaries');
select t.eq((select count(*)::int from public.gym_expenses where source = 'payroll' and source_id = :'slip' and bank_account_id is null), 2,
            'neither through a bank: cash, and money still to pay over');
select t.fails(format($$select public.gym_delete_expense(%L)$$, (select expense_id from public.office_payslips where id = :'slip')), 'Payroll');
select public.office_unpay_payslip(:'slip');
select t.eq((select count(*)::int from public.gym_expenses where source = 'payroll' and source_id = :'slip'), 0, 'undone: both go');

-- ---- 4. Health Pro plan ----------------------------------------------------------------------------
select t.as_user('00000000-0000-0000-0000-0000000ee002');
select public.record_subscription_payment(jsonb_build_object('organisation_id', :'org', 'amount', 1500, 'method', 'mbob',
       'reference', 'JRN-778', 'billing_period', 'month')) as hp \gset
select t.eq((select category || ' ' || amount || ' ' || paid_to || ' ' || (venue_id = :'gym'::uuid) || ' ' || (bank_account_id = :'bob'::uuid)
             from public.gym_expenses where source = 'health_pro' and source_id = :'hp'),
            'fees 1500 Health Pro true true', 'the plan is a fee, out of the mBoB account');
select t.as_user('00000000-0000-0000-0000-0000000ee001');
select t.fails(format($$select public.gym_delete_expense(%L)$$, (select id from public.gym_expenses where source_id = :'hp')), 'Health Pro');
select t.as_user('00000000-0000-0000-0000-0000000ee002');
select public.void_subscription_payment(:'hp', 'Recorded twice');
select t.eq((select count(*)::int from public.gym_expenses where source = 'health_pro' and source_id = :'hp'), 0, 'voided: it goes');

-- Another organisation sees none of it.
select t.as_user('00000000-0000-0000-0000-0000000ee003');
select t.eq((select count(*)::int from public.gym_expenses where venue_id = :'gym'), 0, 'Dorji sees none of these expenses');

reset role;
do $$ begin raise notice 'ALL EXPENSES CHECKS PASSED'; end $$;
