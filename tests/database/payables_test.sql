-- Payables: spending on credit or split (20261231000004): uses scenario_test.sql's t.* helpers.
-- Owner Pema runs Payable Gym; Nima runs another place.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000fa001', 'pay.owner@gym.bt', '{"full_name":"Pema Owner"}'),
  ('00000000-0000-0000-0000-0000000fa002', 'pay.other@gym.bt', '{"full_name":"Nima Other"}');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-0000000fa001');
select public.register_venue('{"type":"gym","name":"Payable Gym","dzongkhag":"Thimphu","phone":"+97517330001"}') as gym \gset
select public.office_save_bank_account(:'gym', null, jsonb_build_object('bank', 'bob', 'account_name', 'Payable Gym',
       'account_number', '200111222333', 'opening_balance', 50000, 'opening_on', public.bhutan_today() - 30)) as bob \gset

select t.fails(format($$select public.gym_save_expense(%L, null, jsonb_build_object('spent_on', public.bhutan_today(), 'category', 'supplies',
  'amount', 15000, 'method', 'credit', 'credit', jsonb_build_object('due_on', public.bhutan_today() + 5)))$$, :'gym'), 'who is to be paid');
select t.fails(format($$select public.gym_save_expense(%L, null, jsonb_build_object('spent_on', public.bhutan_today(), 'category', 'supplies',
  'amount', 15000, 'method', 'credit', 'paid_to', 'Druk Sports'))$$, :'gym'), 'to be paid by');
select public.gym_save_expense(:'gym', null, jsonb_build_object('spent_on', public.bhutan_today() - 2, 'category', 'supplies',
  'amount', 15000, 'method', 'credit', 'paid_to', 'Druk Sports', 'note', 'Mats', 'credit', jsonb_build_object(
  'due_on', public.bhutan_today() + 5, 'paid_now', 10000, 'paid_now_method', 'bank', 'paid_now_reference', 'JRN 9'))) as owed \gset
select t.eq((select string_agg(voucher_no || ' ' || method || ' ' || amount || ' ' || note, ', ' order by voucher_no) from public.gym_expenses
             where venue_id = :'gym'), '1 bank 10000 Mats · Ref. JRN 9, 2 credit 5000 Mats', 'split: two vouchers, 10,000 paid and 5,000 owed');
select t.eq((select (b ->> 'balance')::int from jsonb_array_elements(public.office_bank_balances(:'gym') -> 'accounts') b), 40000,
            'only what was paid has left the bank');
select t.eq((select (e ->> 'amount') || ' of ' || (e ->> 'total') || ' ' || (e ->> 'name') from jsonb_array_elements(public.gym_payables(:'gym')) e),
            '5000 of 15000 Druk Sports', 'the payables report says who is owed');
reset role;
select t.eq((select count(*) from public.gym_audit_log where venue_id = :'gym' and details like '%Nu. 5,000 on credit, to pay by%')::int, 1,
            'the activity log says it is owed');
set role authenticated;

select t.as_user('00000000-0000-0000-0000-0000000fa002');
select t.fails(format('select public.gym_payables(%L)', :'gym'), 'payments and income');
select t.fails(format($$select public.settle_expense_credit(%L, 'cash')$$, :'owed'), 'isn''t there');
select t.as_user('00000000-0000-0000-0000-0000000fa001');
select t.fails(format($$select public.settle_expense_credit(%L, 'credit')$$, :'owed'), 'Choose how');
-- Changed while owed: same due day kept, amount put right.
select public.gym_save_expense(:'gym', :'owed', jsonb_build_object('spent_on', public.bhutan_today() - 2, 'category', 'supplies',
  'amount', 6000, 'method', 'credit', 'paid_to', 'Druk Sports', 'credit', jsonb_build_object('due_on', public.bhutan_today() + 5)));
select public.settle_expense_credit(:'owed', 'bank', 'JRN 10');
select t.fails(format($$select public.settle_expense_credit(%L, 'cash')$$, :'owed'), 'already paid');
select t.eq((select concat_ws('|', e ->> 'paid_by', e ->> 'paid_reference', e ->> 'bank_account', e -> 'parts' -> 0 ->> 'reference')
             from jsonb_array_elements(public.gym_payables(:'gym')) e), 'Pema Owner|JRN 10|BoB · Payable Gym · 2333|JRN 9',
            'once paid: who paid it, the reference and the bank account');
select t.eq((select (b ->> 'balance')::int from jsonb_array_elements(public.office_bank_balances(:'gym') -> 'accounts') b), 34000,
            'paid off, it leaves the bank');
select t.eq((select (l ->> 'on_day')::date = public.bhutan_today() from jsonb_array_elements(
             public.office_bank_book(:'bob', public.bhutan_today() - 30, public.bhutan_today()) -> 'lines') l where l ->> 'id' = :'owed'), true,
            'in the bank book on the day it was paid');
select t.fails(format($$select public.gym_save_expense(%L, %L, jsonb_build_object('spent_on', public.bhutan_today(), 'category', 'supplies',
  'amount', 1, 'method', 'credit', 'paid_to', 'Druk Sports'))$$, :'gym', :'owed'), 'can''t change');
select public.gym_delete_expense(:'owed');
select t.eq((select count(*) from public.gym_expenses where venue_id = :'gym')::int, 0, 'a split goes whole');

-- An asset bought on a split, and a repair on credit.
select public.office_save_asset(:'gym', null, jsonb_build_object('name', 'Treadmill', 'category', 'machine', 'quantity', 1, 'unit_cost', 90000,
  'supplier', 'Fit Bhutan', 'record_expense', true, 'method', 'credit', 'credit', jsonb_build_object('due_on', public.bhutan_today() + 30,
  'paid_now', 40000, 'paid_now_method', 'cash'))) as mill \gset
select public.office_record_asset_event(:'mill', jsonb_build_object('kind', 'repair', 'amount', 700, 'done_by', 'Karma Repairs',
  'record_expense', true, 'method', 'credit', 'credit', jsonb_build_object('due_on', public.bhutan_today() + 3)));
select t.eq((select string_agg(voucher_no || ' ' || source || ' ' || method || ' ' || amount, ', ' order by voucher_no) from public.gym_expenses
             where venue_id = :'gym'), '3 asset cash 40000, 4 asset credit 50000, 5 maintenance credit 700',
            'assets and repairs too; a removed voucher''s number is not used again');

-- Each payable with all its details (20261231000006).
select t.eq((select concat_ws('|', e ->> 'kind', e ->> 'asset', e ->> 'total', e -> 'parts' -> 0 ->> 'method', e -> 'parts' -> 0 ->> 'amount',
                              e -> 'parts' -> 0 ->> 'receipt_no', e ->> 'recorded_by') from jsonb_array_elements(public.gym_payables(:'gym')) e
             where e ->> 'name' = 'Fit Bhutan'), 'asset|Treadmill|90000|cash|40000|3|Pema Owner', 'a payable says the asset, what was paid then and who recorded it');
select t.eq((select (e ->> 'kind') || ' ' || (e ->> 'asset') || ' ' || jsonb_array_length(e -> 'parts') from jsonb_array_elements(public.gym_payables(:'gym')) e
             where e ->> 'name' = 'Karma Repairs'), 'repair Treadmill 0', 'a repair names the asset');

-- Two methods, nothing owed.
select public.gym_save_expense(:'gym', null, jsonb_build_object('spent_on', public.bhutan_today(), 'category', 'other', 'amount', 1500,
  'method', 'split', 'credit', '{"paid":[{"method":"bank","amount":100,"reference":"J1"},{"method":"cash","amount":1400}]}'::jsonb));
select t.eq((select string_agg(method || ' ' || amount, ', ' order by voucher_no) from public.gym_expenses where venue_id = :'gym' and category = 'other'),
            'cash 1400, bank 100', 'an expense paid two ways, nobody named, nothing owed');

-- ---- By bank account (20261231000007) ------------------------------------------------------------
select public.office_save_bank_account(:'gym', null, jsonb_build_object('bank', 'bnb', 'account_name', 'Gym Shop',
       'account_number', '900011112222', 'opening_balance', 0, 'opening_on', public.bhutan_today() - 30)) as shop \gset
select organisation_id as org from public.venues where id = :'gym' \gset
select t.eq((select (s ->> 'by_account') || ' ' || (s ->> 'can_edit') || ' ' || jsonb_array_length(s -> 'accounts')
             from public.credit_report_settings(:'org') s), 'false true 2', 'together until it is set; the owner may change it');
select t.as_user('00000000-0000-0000-0000-0000000fa002');
select t.fails(format('select public.credit_report_settings(%L)', :'org'), 'payments and income');
select t.fails(format('select public.save_credit_report_settings(%L, ''{"by_account":true}'')', :'org'), 'bank book');
select t.as_user('00000000-0000-0000-0000-0000000fa001');
select t.fails(format('select public.save_credit_report_settings(%L, ''{"sales_account_id":"00000000-0000-0000-0000-000000000009"}'')', :'org'), 'open bank accounts');
select public.save_credit_report_settings(:'org', jsonb_build_object('by_account', true, 'sales_account_id', :'shop',
  'membership_account_id', :'bob', 'expenses_account_id', :'bob'));
select payment_id as repair from jsonb_to_recordset(public.gym_payables(:'gym')) x(payment_id uuid, name text) where name = 'Karma Repairs' \gset
select t.eq((select string_agg(distinct e ->> 'account', ',') from jsonb_array_elements(public.gym_payables(:'gym')) e), 'BoB · Payable Gym · 2333',
            'payables are in the expenses'' account');
select public.credit_set_account(:'repair', :'shop');
select t.eq((select string_agg((e ->> 'name') || ' ' || (e ->> 'account'), ', ' order by e ->> 'name') from jsonb_array_elements(public.gym_payables(:'gym')) e),
            'Fit Bhutan BoB · Payable Gym · 2333, Karma Repairs BNB · Gym Shop · 2222', 'one can have its own');
select public.settle_expense_credit(:'repair', 'bank');
select t.eq((select e ->> 'bank_account' from jsonb_array_elements(public.gym_payables(:'gym')) e where e ->> 'name' = 'Karma Repairs'),
            'BNB · Gym Shop · 2222', 'and is paid from it');
select t.fails(format('select public.credit_set_account(%L, null)', :'repair'), 'still to be paid');
reset role;
insert into public.payments (venue_id, module_key, amount, method, payer_name) values (:'gym', 'sales_counter', 50, 'bank', 'A'), (:'gym', 'gym_membership', 60, 'bank', 'B');
insert into public.payments (venue_id, module_key, amount, method, payer_name, due_on) values (:'gym', 'sales_counter', 70, 'credit', 'C', public.bhutan_today());
select t.eq((select string_agg(p.payer_name || ' ' || a.account_name, ', ' order by p.payer_name) from public.payments p
             join public.office_bank_accounts a on a.id = p.bank_account_id where p.venue_id = :'gym'), 'A Gym Shop, B Payable Gym',
            'transfers go into the account of their business');
set role authenticated;
select t.eq((select e ->> 'account' from jsonb_array_elements(public.gym_receivables(:'gym')) e), 'BNB · Gym Shop · 2222', 'a counter sale on credit too');

-- ---- A payable paid bit by bit (20261231000016) ----------------------------------------------------
select public.gym_save_expense(:'gym', null, jsonb_build_object('spent_on', public.bhutan_today(), 'category', 'rent', 'amount', 1000, 'method', 'credit',
  'paid_to', 'Landlord', 'credit', jsonb_build_object('due_on', public.bhutan_today() + 5))) as rent \gset
select t.fails(format($$select public.settle_expense_credit(%L, 'cash', null, 1001)$$, :'rent'), 'Nu. 1000 is owed');
select public.settle_expense_credit(:'rent', 'bank', 'JRN 5', 400);
select t.eq((select string_agg(concat_ws(' ', e ->> 'total', e ->> 'amount', e ->> 'whole_total', e ->> 'paid_reference', jsonb_array_length(e -> 'parts')), ', '
                               order by (e ->> 'amount')::int)
             from jsonb_array_elements(public.gym_payables(:'gym')) e where e ->> 'name' = 'Landlord'), '400 400 1000 JRN 5 0, 600 600 1000 0',
            '400 paid, 600 still owed');
reset role;
select t.eq((select string_agg(action, ',' order by id) from public.gym_audit_log where venue_id = :'gym' and details like '%Landlord%' or venue_id = :'gym' and summary like '%Landlord%'),
            'expense.added,expense.credit_paid', 'one line in the activity log for it, and no change');
set role authenticated;
select public.settle_expense_credit(:'rent', 'cash', null, 100, public.bhutan_today() + 15);
select t.eq((select amount || ' ' || (due_on - public.bhutan_today()) from public.gym_expenses where id = :'rent'), '500 15', 'the rest has a new day');
reset role;
select t.eq((select count(*) from public.gym_audit_log where venue_id = :'gym' and action = 'expense.credit_paid' and details like '%the rest, Nu. 500, now due %')::int, 1, 'the activity log says so');
set role authenticated;
select public.settle_expense_credit(:'rent', 'cash');
select public.gym_delete_expense(:'rent');
select t.eq((select count(*) from public.gym_expenses where venue_id = :'gym' and paid_to = 'Landlord')::int, 0, 'removed, it goes whole');

do $$ begin raise notice 'ALL PAYABLE CHECKS PASSED'; end $$;
