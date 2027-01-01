# Health Pro

One platform for every kind of health business in Bhutan (renamed from SportsHub; the repo folder is still `sporthubs`).
Flutter app for web, Android and iOS. Supabase is the only backend. Gym membership is the main module, and it runs
every organisation type (gym, pool, cycling, wellness...): the `venue_types` master, Admin → Master data → Service types.
Sales & counter runs beside it for every organisation (price list, cash shifts, sales); it serves no venue type.

Dart pub workspace (`flutter pub get` once, at the root):
- `apps/health_pro_app`: thin shell; `lib/main.dart` lists the modules.
- `packages/health_pro_core`: the platform (auth, shell and menu, roles, venues, theme, widgets).
- `packages/gym_membership`: the gym module. Imports only `health_pro_core`.
- `packages/sales_counter`: Sales & counter (`/sales/:id...`). Imports only `health_pro_core`; never the gym module
  (the gym Dashboard reads counter sales from `payments`, `module_key = 'sales_counter'`). Its menu entry Inventory has two tabs,
  Items & stock (`/sales/:id/items`: prices and stock) and Categories (`/sales/:id/categories`); the stock comes from `packages/office` through core's `GoodsStockBook`. What is used up is Office → Supplies stock.
- `packages/office`: Office (`/office/:id...`): bank book per bank account, its reconciliation with the bank's
  statement (statement money is in chhetrum), cash book, accounts (double entry, worked out by
  `office_journal` in SQL from everything recorded), assets, purchases from suppliers, each branch's stock, staff attendance
  and payroll, for the whole organisation. Imports only `health_pro_core`. A trigger files mBoB/bank `payments` and `gym_expenses`
  into a bank account (`bank_account_id`).

## Keep token use low
- Don't explore to get oriented. Use the map below, `grep -rn` for the symbol, then Read only those lines (`offset`/`limit`).
- Never read these whole: `gym_welcome_page.dart` (3.5k lines), `members_screens.dart` (1.6k), and the ~1k-line files
  `dashboard_kit.dart`, `platform_shell.dart`, `auth_layout.dart`, `role_screens.dart`, `user_screens.dart`,
  `my_gyms_screen.dart`, `staff_screens.dart`, `trainer_screens.dart`, `payment_screens.dart`, `gym_repository.dart`.
- Never open: `supabase/migrations/20261108000002_master_locations_data.sql` (village data), `pubspec.lock`, `*.docx`,
  `build/`, `.dart_tool/`, `.wrangler/`, `.github/` (unrelated).
- `README.md` is long: `grep -n '^#' README.md`, then read only the section you need.
- `docs/HEALTH_PRO.md` (~17k tokens) answers most "what exists / what's the rule" questions before any code search.
  Never read it whole: `grep -n '^##' docs/HEALTH_PRO.md`, then Read only that section (`offset`/`limit`).
- Test only what you changed, quietly: `flutter test -r failures-only test/<name>_test.dart` inside that package.
  Run the full suites only before saying a feature is done.
- Trim command output (`| tail -20`, `| grep -E 'FAIL|ERROR'`). Don't re-read a file you just edited.
- No subagents for searches a grep can answer. Screenshots only for visual work or when asked.
- Short replies: what changed and what's left. No recap of the diff.

## Commands (from the repo root)
- Analyze everything (currently 0 issues): `flutter analyze`
- Dart tests: `(cd packages/gym_membership && flutter test -r failures-only)`; same for `packages/health_pro_core`, `packages/sales_counter`, `packages/office`, `apps/health_pro_app`
- Database rules (throwaway local Postgres, applies every migration twice): `scripts/test_database.sh 2>&1 | grep -E 'FAIL|ERROR|PASSED'`
- Edge Functions: `deno test tests/functions/`
- Run the website: `./scripts/run_web.sh` (localhost:3000; needs `apps/health_pro_app/env.json`)
- Release build: `bash scripts/build_web.sh` (PWA install only works on this or the live site, not on `flutter run`)
- Deploys need the user's tokens, so the user runs them: `scripts/deploy_supabase.sh`, `scripts/deploy_web.sh`.

## Map
```
apps/health_pro_app/web/            index.html (PWA install), push_sw.js, flutter_bootstrap.js
packages/health_pro_core/lib/src/
  shell/          platform_shell (side menu), menu_frame (rail, knob, sheet), service_nav, start_page (assignedStart), home/services screens
  module/         health_pro_module.dart: the module contract
  router/         app_router, core_routes, route_guard
  auth/           sign-in (email + own 6-digit code), install_app_button
  access/         roles, permissions (access.can), users, organisations
  venues/         venue model/repository/screens, venue_type (Service types master), profile fields, OSM map,
                  opening hours
  masters/        locations (Master data), service_type_screens (Service types: each card's colour, photo,
                  Coming soon)
  people/         my_qr_screen (My dashboard, /my-qr), person_qr
  theme/          brand.dart (BrandColors, LightColors, Brand.pick), app_theme, theme_mode, phone_size
  sound/          UiSounds (UiSound: tap, toggleOn/Off, select, loading/refresh/loaded, success, error, checkIn, refused,
                  sale, notify), TapSounds (picks the press's sound), LoadingSound; WAVs made by tool/ui_sounds.dart
  widgets/        dashboard_kit, motion (Motion, reduceMotion), common (AsyncValueView), feedback (runAction),
                  shortcuts (PageShortcuts: a page's keyboard shortcuts, ShortcutHint on its buttons),
                  data_grid, serial_row (SerialRow: the serial number every list row has), paging (PagedList, ListPager: ten at a time; read rows with utils/every_row), pinned_header, export_button (Export to Excel), import_dialog (Import from Excel; utils/import_template), app_page, form_fields, searchable_dropdown,
                  art3d (Art3D: 3D icons for search, shortcuts and cards, assets/icons3d/, Fluent Emoji 3D, MIT; every
                  menu entry, space, ServiceAction and SearchHit gets an `art:`; the side menu draws it, the top bar the flat `icon`)
  app_reviews/    Health Pro reviews (members review Health Pro; the team shows them on the Welcome page)
  org_plans/      Organisation plans (the team sets them in Admin → Organisation plans; the Welcome page shows them);
                  subscription_income (what organisations paid Health Pro, split 80% Innovates / 20% developer;
                  Admin → Subscription income; payments are voided, never changed or deleted);
                  organisation_billing (each organisation's plan, invoices INV-0001, reminders; Admin → Plans &
                  invoices, billing_screen in admin/), venue_plan_screen (owner's Plan & billing), invoice_pdf
  assistant/ push/ pwa/ notifications/ payments/ admin/ profiles/ utils/
packages/gym_membership/lib/src/
  gym_routes.dart (every /gyms path), gym_module.dart, gym_permissions.dart
  data/           gym_repository (all Supabase calls), gym_models, member_qr, registered_member (packageEnd,
                  renewalStart), joining, online_payments, trainers, reports/dashboard/ask data,
                  coaching (measurements, readings, plans), nutrition (goals, daily calories, meals, foods, templates)
  screens/        members_screens (Members, RegisterMember, GymMember), check_in, staff_screens (Plans, Income),
                  payment_screens, join_screens (JoinRequests, GymQr), my_gyms_screen (MyGym), trainer_screens,
                  gym_trainer_screens, public_screens (GymList = Find services: type first, then places; GymDetails),
                  reports, ask_screen
  shell/          gym_navigation (the gym's menu section), current_gym
  dashboard/ widgets/
  welcome/        gym_welcome_page (+ parts welcome_map, welcome_places, welcome_polish), bhutan_map_data, town_map
docs/HEALTH_PRO.md      the whole project in one file (checked against the code); docs/archive/ is old, don't use it
supabase/migrations/    YYYYMMDDNNNNNN_name.sql, one per change
supabase/remove_test_services.sql  removes the 39 "(Test)" places of migration 20261128000002 (live for testing), by hand
supabase/remove_sample_reviews.sql  removes the 3 "(Test)" Health Pro reviews of migration 20261202000002 (demo), by hand
supabase/functions/     admin-users, ask-ai, ask-health-pro, delete-account, draft-plan, send-email (class emails, SMTP), send-push, _shared/
tests/database/         *_test.sql, run by scripts/test_database.sh
tests/functions/        Deno tests for the Edge Functions
```

## Rules
- Never run `dart format` on folders or on files you didn't create. The code is hand-formatted with long lines
  (~120-150 columns); match the surrounding style by hand. Lints: single quotes, declared return types, no `print`.
- Never edit an applied migration; add a new one with the next timestamp. Migrations must be safe to re-run.
  Cover DB changes in `tests/database/*_test.sql` (a new test file also goes into `scripts/test_database.sh`).
- Anything new that moves money or stock must also post in `office_journal` (newest migration that defines it), and stock
  changes only through `office_stock_move`; `tests/database/accounts_test.sql` checks the books agree.
- Membership expiry is the same date N months later. Keep `packageEnd`/`renewalStart` (Dart) in step with
  `gym_add_membership`/`gym_renew_member` (SQL).
- Kept as "sportshub" on purpose, never rename: the `sportshub:` QR prefixes (member_qr.dart; cards are printed),
  Supabase `project_id`, `@sportshub.bt` test emails. The website is the Cloudflare Pages project `myhealthpro`
  (https://myhealthpro.pages.dev).
- User-facing name is "Health Pro". Ground booking was removed: don't mention grounds or tournaments.
- People see "organisation" (the business) and "branch" (one of its places), never "venue", in the app and in database
  messages; code, tables, routes and permission keys keep `venue`. Packages and members are the organisation's
  (every branch); payments, visits and receipt numbers are the branch's.
- Never tie gym-module code to the 'gym' type: use `gymModuleRuns(venue)` in Dart and `venues.module_key =
  'gym_membership'` in SQL, so every organisation type works. New types come from the master, not code.
- The menu is service-driven: gym pages go in `gym_navigation.dart`, never straight into the core sidebar. Keep it short: a page that
  belongs with others is a tab of their entry (`NavDestination.tabbed`; `AppPage` draws the tabs). Use standard POS and inventory terms.
  Gate pages and actions with `access.can(...)`.
- Keep the top bar clear: a page's own buttons go in `PageActions` at the top of its content, never
  `AppPage(actions:)`. The gym's New menu shows only on Members and Check-in (`ServiceNav.actionsInBar`).
- Light theme is the default. Light-only colours go through `LightColors` / `Brand.pick(light, dark)`; never change
  dark-mode values. Animations use `Motion` timings and stand still when `reduceMotion(context)`.
  Phone sizing is global (`PhoneSized`); don't shrink sizes per screen.
- No mock data in the app. Don't change routes, permissions, API or database unless asked.
- Mockups from the user are style only: copy the look, keep the existing fields and flow.
- Project doc: `docs/HEALTH_PRO.md` describes the whole project (features by role with Check lines, rules, routes,
  database, functions, deploy). Read only the section you need. Whenever a feature, route, table, permission or rule
  is added, changed or removed, update its section there (short, plain words) and its "Last updated" date.
- When new logos or assets replace old ones, delete the old files. Brand sources are in
  `packages/health_pro_core/tool/brand/`; regenerate with `cd packages/health_pro_core && flutter test tool/brand_images.dart`.
- Never read or print `deploy.local.sh` or `env.json` (secrets).
- Commit or push only when asked. A push to `main` publishes the website (Cloudflare Pages).
