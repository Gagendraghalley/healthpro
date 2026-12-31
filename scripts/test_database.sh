#!/usr/bin/env bash
# Checks the database end to end on a throwaway local Postgres: applies
# supabase/migrations to a stand-in for Supabase (tests/database/
# supabase_stub.sql), then plays an admin, a gym owner, front-desk staff and
# members through tests/database/scenario_test.sql, which checks every rule,
# then master data, roles and permissions through access_test.sql, and
# organisations and their own roles through organisations_test.sql, and Ask
# AI's daily question allowance through ai_test.sql, and one QR code per
# person and joining a gym by its QR code through people_test.sql, and
# paying online, the gym's settings and reminders through payments_test.sql,
# a venue's profile, prices and reviews through profile_test.sql, and
# trainers (verification, timings, attendance, reviews) through trainers_test.sql,
# and push notifications through push_test.sql, and each person's app colours
# through theme_test.sql, and their profile photo (and it in the gym's lists) through profile_photo_test.sql, and
# errors the app reports through app_errors_test.sql, and pausing memberships and
# numbered receipts through pauses_receipts_test.sql, and the activity log,
# enquiries, WhatsApp reminders and birthday wishes through follow_ups_test.sql, and
# the supplier test being gone through inventory_test.sql, and
# discounts, offers and expenses through money_test.sql, and body progress,
# workout and diet plans and group classes through coaching_test.sql, and the
# emails about classes through class_emails_test.sql, and one date of a class changed or
# cancelled on its own through class_days_test.sql, and organisation types (a pool or a
# yoga studio run like a gym) through organisation_types_test.sql, and members' reviews of Health Pro
# (shown or hidden by the team) through app_reviews_test.sql, and the plans for organisations on the
# Welcome page through organisation_plans_test.sql, and the Sales & counter module (price list, cash shifts,
# sales and voids) through sales_counter_test.sql, and a sale's customer (a member picked at the till, or a
# walk-in's phone, for the receipt on WhatsApp) through sales_customers_test.sql, and what organisations pay Health Pro for their plans (split
# 80% Innovates, 20% the developer; voided, never changed) through subscription_income_test.sql, and each organisation's
# plan, its invoices and the reminders before it runs out through organisation_billing_test.sql, and roles working by
# their rights, never their names (a role the team makes answers join requests and is told like Manager), through
# roles_by_permission_test.sql, and packages and counter sales on credit (owed until paid, cash into the taker's
# drawer) through credit_test.sql, and the services organisations offer (the team's lists, each branch's ticks)
# through service_catalogue_test.sql, and GST at the counter (5% on top, the owner's TPN, exempt items) through
# sales_gst_test.sql, and the Office module (bank book, assets, staff attendance and payroll) through office_test.sql, and
# every bit of money out in Expenses (bank charges, assets bought, what payslips withhold, the Health Pro plan) through
# expenses_all_test.sql, and how an organisation keeps its payments book (memberships and counter sales together, or
# each on its own; the owner chooses) through income_book_test.sql, and the problems anyone reports from the QR code on
# the wall (only the owner reads them) through problem_reports_test.sql, and what assets lose in value each month
# through depreciation_test.sql, and buying from suppliers (order, sales order, invoice, received vouchers, returns)
# through purchases_test.sql, and each branch's stock and what goods sold cost through stock_test.sql, and the cash book, cash
# paid out of a drawer and the accounts (every book agrees, debits equal credits) through accounts_test.sql,
# and the bank's statement beside the bank book through bank_reconciliation_test.sql.
# Needs PostgreSQL 14+ installed (brew install postgresql). Touches nothing else.
#
#   scripts/test_database.sh
set -euo pipefail
cd "$(dirname "$0")/.."

port="${PGTEST_PORT:-54329}"
dir="$(mktemp -d)"
cleanup() { pg_ctl -D "$dir/data" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$dir"; }
trap cleanup EXIT

initdb -D "$dir/data" -U postgres --auth=trust -E UTF8 --locale=C >/dev/null
pg_ctl -D "$dir/data" -o "-p $port -c listen_addresses=127.0.0.1 -c unix_socket_directories=''" \
  -l "$dir/log.txt" -w start >/dev/null
db() { psql -h 127.0.0.1 -p "$port" -U postgres -d postgres -v ON_ERROR_STOP=1 -q "$@"; }

db -f tests/database/supabase_stub.sql 2>/dev/null
for migration in supabase/migrations/*.sql; do
  echo "Applying $(basename "$migration")"
  db -f "$migration" 2>&1 | grep -E "ERROR" && exit 1 || true
done
echo "Applying them again (they must be safe to re-run)"
for migration in supabase/migrations/*.sql; do db -f "$migration" >/dev/null 2>&1; done
# The tests start without the live test places (20261128000002); organisation_types_test.sql adds them back.
db -f supabase/remove_test_services.sql
db -f tests/database/scenario_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/access_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/organisations_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/registration_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/people_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/payments_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/profile_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/trainers_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/push_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/ai_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/theme_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/profile_photo_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/app_errors_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/pauses_receipts_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/follow_ups_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/inventory_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/money_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/coaching_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/class_emails_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/class_days_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/delete_member_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/organisation_types_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/app_reviews_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/organisation_plans_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/sales_counter_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/sales_customers_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/subscription_income_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/organisation_billing_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/organisation_members_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/roles_by_permission_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/credit_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/service_catalogue_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/sales_gst_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/office_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/expenses_all_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/income_book_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/problem_reports_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/depreciation_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/payables_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/purchases_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/stock_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/accounts_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
db -f tests/database/bank_reconciliation_test.sql 2>&1 | grep -E "ok  |FAIL|ERROR|PASSED" | sed 's/^.*NOTICE:  //'
echo "Applying supabase/seed.sql (local test data)"
db -f supabase/seed.sql
