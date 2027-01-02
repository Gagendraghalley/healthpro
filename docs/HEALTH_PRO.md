# Health Pro: the whole project in one file

One file that describes the whole of Health Pro: what it does, how it is built, its rules, its database, its
server functions, and how to run, test and ship it. Every fact here was checked against the code on 2 December 2026
(routes, menu, permissions, tables, cron jobs, buckets, Edge Functions, secrets, tests and scripts).

- **Read only the section you need.** Use the table of contents; each section stands on its own.
- **The code wins.** If this file and the code disagree, the code is right: fix this file in the same change.
- **Keep it current.** When a feature, route, table, permission or rule changes, update its section here and the
  "Last updated" line below.

Last updated: 2 January 2027

## Contents

1. [What Health Pro is](#1-what-health-pro-is)
2. [Tech stack and repository layout](#2-tech-stack-and-repository-layout)
3. [Architecture](#3-architecture)
4. [Organisations, venues and service types](#4-organisations-venues-and-service-types)
5. [Accounts, people, roles and permissions](#5-accounts-people-roles-and-permissions)
6. [Every route](#6-every-route)
7. [Features by role](#7-features-by-role)
8. [Business rules](#8-business-rules)
9. [Database](#9-database)
10. [Edge Functions and secrets](#10-edge-functions-and-secrets)
11. [Integrations](#11-integrations)
12. [Design system and UI rules](#12-design-system-and-ui-rules)
13. [Development: setup, commands, tests](#13-development-setup-commands-tests)
14. [Deploying and releasing](#14-deploying-and-releasing)
15. [Rules for every change](#15-rules-for-every-change)
16. [Adding a new module](#16-adding-a-new-module)
17. [Migration index](#17-migration-index)
18. [Known gaps and stale documents](#18-known-gaps-and-stale-documents)

---

## 1. What Health Pro is

Health Pro is one platform for every kind of health and wellness business in Bhutan: gyms, swimming pools, cycling
clubs, fitness centres, sports facilities, wellness centres, yoga, martial arts, physiotherapy and more. It runs on the
website (installable on a phone as a web app) and as Android and iOS apps. People sign up once and join any number of
places with the same account and the same personal QR code.

- **One module runs everything.** Gym membership (`gym_membership`) runs every organisation type the same way:
  packages, members, check-in, classes, trainers, coaching, money. Wherever this file says "gym", it also means a
  pool, a cycling club or any other type.
- **Sales & counter (`sales_counter`) comes with every organisation**, whatever its type: a price list of products
  and services, sales at the counter from a cash drawer, voids and sales reports (8.14). It runs beside the gym module,
  never in its place: a venue's home stays the gym Dashboard.
- **Office (`office`) comes with every organisation** too, for the owner and whoever they give it to: a bank book
  for each bank account (BoB, BNB, T-Bank...), an asset register with maintenance, damage and loss reports, and staff
  attendance and payroll (8.15).
- **Types are data, not code.** The kinds of service come from the `venue_types` master (Admin → Master data → Service types).
  Adding a type needs no app update.
- **Supabase is the only backend.** Database, security rules, server functions, daily jobs and Edge Functions.
  There is no other server.
- **Renamed from SportsHub.** The user-facing name is "Health Pro". The repo folder is still `sporthubs`, and a few
  technical names stay "sportshub" on purpose (see [Rules](#15-rules-for-every-change)).
- **Ground booking was removed.** Its two old migrations stay in history only. Never mention grounds or tournaments.
- **Website:** https://myhealthpro.pages.dev (Cloudflare Pages project `myhealthpro`).
- **Supabase project:** "SportsHub", ref `iagqntjaywpdxvoxgfhl` (Singapore).
- **App id (Android and iOS):** `bt.healthpro.app`.

Who uses it:

| Who | What they do |
|---|---|
| Visitor (no account) | Welcome page, find services, a place's page, trainer profiles, sign up |
| Member | Personal QR code, join places, pay online, book classes, choose a trainer, log progress, read plans |
| Trainer | Trainer profile, get verified by gyms, weekly times, attendance, coach their members |
| Front desk | Check-in, register members, requests, classes, trainers |
| Manager | Everything the desk does, plus packages, offers, money, staff, settings |
| Owner | Everything at their organisation, always; register new places; roles & permissions |
| Health Pro admin | Users, roles, venue verification, master data (places, service types, organisations, organisation plans), modules, app errors |

---

## 2. Tech stack and repository layout

| Part | Technology |
|---|---|
| App | Flutter (Dart), one app for web, Android and iOS |
| State | Riverpod (`Ref`, `WidgetRef`, providers) |
| Routing | GoRouter, URLs with `/#/` (no server rewrites needed) |
| Backend | Supabase: PostgreSQL with Row Level Security, Auth, Storage, Edge Functions (Deno), pg_cron, pg_net |
| AI | Cloudflare Workers AI, `@cf/meta/llama-3.3-70b-instruct-fp8-fast` in JSON mode |
| Push | Web Push (VAPID, WebCrypto only) for the website; Firebase Cloud Messaging HTTP v1 for the phone apps |
| Email | SMTP from the `send-email` Edge Function (TLS, port 465) |
| Maps | OpenStreetMap tiles (no key), Google Maps for Directions |
| Sounds | Our own WAVs (`assets/sounds/`, made by `tool/ui_sounds.dart`); Web Audio on the website, `audioplayers` on Android and iOS |
| Website hosting | Cloudflare Pages, built on every push to `main` |

Dart pub workspace: run `flutter pub get` once, at the root.

```
pubspec.yaml                      workspace root
apps/health_pro_app/              thin shell; lib/main.dart lists the modules (today: GymModule())
  web/                            index.html (PWA install), push_sw.js (own service worker), flutter_bootstrap.js
packages/health_pro_core/lib/src/ the platform
  shell/          platform_shell (side menu), menu_frame (its rail, knob and sheet), service_nav, start_page (assignedStart), home and services screens
  module/         health_pro_module.dart: the module contract
  router/         app_router, core_routes, route_guard
  auth/           sign-in (email + own 6-digit code), install_app_button
  access/         roles, permissions (access.can), users, organisations
  venues/         venue model, repository and screens, venue_type (Service types master), profile fields,
                  OSM map, opening hours
  masters/        locations (Master data), service_type_screens (each type's colour, photo, Coming soon), master_tabs
                  (Master data's tabs)
  people/         my_qr_screen (My dashboard, /my-qr), person_qr
  theme/          brand.dart (BrandColors, LightColors, Brand.pick), app_theme, theme_mode, phone_size
  sound/          ui_sounds (UiSound, UiSounds: on/off, play), tap_sounds (TapSounds round the app, PlaySound),
                  loading_sounds (LoadingSound, in HealthProLoader and LoadingSkeleton)
  widgets/        dashboard_kit, pos_list (back-office lists: PosStat, PosFinder, PosCategoryTab, PosSection, PosIconMark, PosTable: bands, sorting, ten at a time), motion, common (AsyncValueView), feedback (runAction), data_grid, app_page,
                  page_actions, form_fields, searchable_dropdown, art3d (3D icons for the menu, search and cards)
  assistant/ push/ pwa/ notifications/ payments/ admin/ profiles/ legal/ utils/
packages/health_pro_core/tool/brand/   brand sources (logo); images regenerated by tool/brand_images.dart
packages/health_pro_core/tool/ui_sounds.dart   makes assets/sounds/*.wav (`dart run tool/ui_sounds.dart`)
packages/sales_counter/lib/src/   Sales & counter (imports only health_pro_core): sales_module, sales_routes,
                  sales_permissions, data/ (sales_models: cart, totals; sales_repository: all Supabase calls),
                  shell/sales_navigation (menu, SalesStaffPage, Overview card), screens/ (counter, sales overview,
                  sales history, cash drawer, price list; pos_kit: the till's look, its keys and display)
packages/office/lib/src/          Office (imports only health_pro_core): office_module, office_routes,
                  office_permissions, data/ (office_models, office_repository: all Supabase calls),
                  shell/office_navigation (menu, OfficePage gate, Overview card), widgets/office_widgets (date and
                  amount fields, pay lines editor, A4 print page), screens/ (bank, asset, staff (+ attendance), payroll)
packages/gym_membership/lib/src/  the gym module (imports only health_pro_core)
  gym_routes.dart, gym_module.dart, gym_permissions.dart
  data/           gym_repository (all Supabase calls), gym_models, member_qr, registered_member, joining,
                  online_payments, trainers, reports/dashboard/ask data, coaching, nutrition
  screens/        members, check_in, staff (Plans, Income), payment, join (JoinRequests, GymQr), my_gyms,
                  trainer, gym_trainer, public (GymList = Find services, GymDetails), reports, ask
  shell/          gym_navigation (the gym's menu section), current_gym
  dashboard/ welcome/ (public landing page) widgets/
supabase/
  migrations/     YYYYMMDDNNNNNN_name.sql, one per change (68 today; see section 17)
  functions/      admin-users, ask-ai, ask-health-pro, delete-account, draft-plan, send-email, send-push,
                  _shared/ (fcm.ts, smtp.ts, web_push.ts, workers_ai.ts)
  config.toml     auth settings (email codes, redirect URLs) and function settings
  templates/code.html             the sign-in email with the 6-digit code
  test_users.sql / test_users_remove.sql   test accounts, one per role
  default_code_for_old_users.sql  run once: old accounts start on code 123456
  remove_test_services.sql        removes the 39 "(Test)" places, by hand
  remove_sample_reviews.sql       removes the 3 "(Test)" Health Pro reviews, by hand
tests/database/   *_test.sql, run by scripts/test_database.sh
tests/functions/  Deno tests for the Edge Functions
scripts/          run_web.sh, build_web.sh, deploy_web.sh, deploy_supabase.sh, backup_supabase.sh,
                  check_email.sh, make_push_keys.ts, test_database.sh
```

**Large files: never read them whole** (grep, then read only the lines you need): `gym_welcome_page.dart` (3.5k lines),
`members_screens.dart` (1.6k), and the ~1k-line `dashboard_kit.dart`, `platform_shell.dart`, `auth_layout.dart`,
`role_screens.dart`, `user_screens.dart`, `my_gyms_screen.dart`, `staff_screens.dart`, `trainer_screens.dart`,
`payment_screens.dart`, `gym_repository.dart`.

**Never open:** `supabase/migrations/20261108000002_master_locations_data.sql` (village data), `pubspec.lock`, `*.docx`,
`build/`, `.dart_tool/`, `.wrangler/`, `.github/`. **Never read or print:** `deploy.local.sh`, `env.json` (secrets).

---

## 3. Architecture

### 3.1 The platform owns the frame; a module describes itself

`health_pro_core` owns sign-in, the shell and side menu, roles, venues, theme, widgets and the router. A module
(`gym_membership`, `sales_counter`, `office`) plugs in by implementing `HealthProModule` and being listed in `main.dart`. Modules
import only `health_pro_core`, never each other.

### 3.2 Module contract (`HealthProModule`, `module/health_pro_module.dart`)

| Member | Purpose |
|---|---|
| `key` | matches `app_modules.key` (`gym_membership`) |
| `name`, `description`, `icon`, `color` | how the service appears: menu section, cards, accents |
| `basePaths` | its pages, e.g. `['/gyms']`; closed while the module is off |
| `routes`, `fullScreenRoutes` | its GoRoutes, inside the platform's frame or full screen |
| `publicPaths` | pages visitors can open without an account |
| `venueKinds` | the venue types it serves (offered on Register your organisation) |
| `navigation(ref, location)` | its section of the side menu (`ServiceNav`): scope (the gym), `NavSection`s of `NavDestination`s gated by `access.can(...)` (each may carry a count `badge` or a `NavStatus`: a dot and a word), shortcuts (`ServiceAction`), a set-up entry when there is nothing yet |
| `buildOverviewCard()` | its card on Overview and My services (`ServiceCard`, `ServiceStats`) |
| `buildMemberDashboard()` | what it shows on a member's My dashboard |
| `memberHomeRoute` | where someone who runs no service starts after signing in (gym: My services, `/gyms/my`) |
| `playerMenuItems()`, `accountRoles()` | menu items for members; the person's roles in it |
| `managerMenuItems(venue, access)`, `buildManagerSection()`, `managerHomeRoute()` | a venue's Manage page |
| `search(ref, query)` | records for the top bar's "Search anything…" |
| `buildWelcome()` | the visitors' Welcome page |
| `buildAssistant`, `hidesAssistantButton`, `assistantLinks`, `publicVenueRoute` | which Ask AI opens where, and where the button hides |
| `trainerSignUpRoute` | where "Work as a trainer" on sign-up goes (null: the choice isn't offered) |
| `ownsPath`, `servesVenueType`, `servesVenue` | helpers: a venue is served when `venue.moduleKey == key` or its type is in `venueKinds` |

### 3.3 Side menu: service-driven, not feature-driven (`PlatformShell`)

Soft-paper look (the user's video, 22 Dec 2026; `shell/menu_frame.dart`): a **rail** of spaces floats on a sage
ground; the open space's 3D icon sits in a raised **knob** that swells out of the rail's edge, and the **sheet**
holding the panel and the page curves away round it. Choosing another space, the knob glides there (squeezing a
little on the way) and the curve follows, while its panel opens out of the knob as a circle (`KnobReveal`): a
soft-edged disc of the sheet's colour wipes over the old panel, a wave of the space's colour in its rim. Signing in, the rail comes in as a soft drop that stretches long, then
its icons, the knob and the sheet (once per visit; still with reduced motion).

Premium finish, in light and dark (`SideInk.mix` gives each theme its strength; glows read stronger on the navy):
daylight from the top left of the ground (a faint cool glow in the dark), wide soft shadows under the rail and
sheet, the rail's rim lit along its top and shaded underneath, the knob tinted and glowing in the space's colour
with a bright inner ring; a soft well under the mouse in the rail; the role in a
chip of the space's colour; the branch's initials on a glossy tile of that colour, the card lifting under the
mouse; the open page's pill with a short bar of the colour at its left edge; an open group's chevron in a tinted
well.

The rail, top to bottom: **Home**, each service, **Administration**, each with its 3D icon and a short name under
it (`ServiceNav.shortName`: Manage, Sales, Admin). Choosing one goes to its first page (`ServiceNav.startRoute`)
and lists its pages in the **panel** beside the rail: its name and the person's role, what it's working on (a
switcher for people at several gyms), its pages under group headings that open one at a time (a closed group
shows its counts), the company at the foot. The open page is a raised pill, marked by a bar in its colour.
The open space is the one listing the page, else the service whose path it is, else Home. A space's counts show
on its rail icon. More spaces than fit in the rail wait under **More**; the open one is always shown.

1. **Home** (`homeNav`): the super admin's **Overview** (`/home`) and **Modules** (`/services`), then everyone's
   own pages. Notifications are the bell in the top bar, not a menu entry.
2. **Services:** one space per service: its pages as their roles allow.
3. **Administration** for the Health Pro team. **Master data** is one entry with a tab for each master: Places,
   Service types, Services offered, Organisations, Organisation plans (`masters/master_tabs.dart`). Each tab is its own page and route
   with its own permission; a tab shows only to people who may open it, and the entry opens the first of them.
4. The signed-in person: account, light/dark, sign out.

Under **Home** the menu has only **My services** (first) and **Services** (Find services), and a trainer's
own pages. An owner (of any branch) gets no **Services** there (client's call, 13 Dec 2026): their My services is
where they register what their place offers (7.7), and My dashboard shows them no link to Find services (no
Services link, no "Find a place to join"). Managers and desk staff keep it.
**My dashboard** (`/my-qr`) is not in the menu (the user's call, 10 Dec 2026); the page and its route stay.

Folded on a computer, the menu is the rail alone (a space opens its pages in a menu beside it); on a phone it is a
drawer of the rail and its panel, which stays open when a space is chosen. Every service page shows the service and its gym
over the title. The service's **New** menu shows only on Members and Check-in (`ServiceNav.actionsInBar`).

**The gym's menu section** (`shell/gym_navigation.dart`), in order, with the permission each entry needs. Three
groups, with related pages as tabs of one entry: daily operations, billing & finance, team & settings.
A closed group shows its pages' counts together.

| Heading | Entry | Needs |
|---|---|---|
| (top) | Dashboard: Dashboard, Reports | Reports `gym.members` |
| Daily operations | Check-in | `gym.check_in` |
| Daily operations | Members: Members, Register, Join requests (count), Enquiries (count) | `gym.members`; `gym.register`; answers join requests (see 8.5); `gym.register` |
| Daily operations | Classes | `gym.classes` |
| Daily operations | QR code & problems: Service QR code, Problem reports (count of new ones) | `gym.register`; `gym.problems` |
| Billing & finance | Payments: Payments, To confirm (count), Receivables | `venue.income`; `gym.payments`; `venue.income` |
| Billing & finance | Expenses: Expenses, Payables | `venue.income` |
| Billing & finance | Packages & offers: Packages, Offers | `gym.plans` |
| Team & settings | Team: App access, Trainers (count), Roles | `venue.staff`; `gym.trainers`; `venue.roles` |
| Team & settings | Settings: Service, Membership, Activity log, Plan & billing | `venue.edit`; `venue.edit`; `gym.activity`; the owner |

**Tabs:** `Entry: A, B` is one menu entry (`NavDestination.tabbed`) whose pages are tabs under the top bar (`PageTabs`, drawn by `AppPage`).
Each tab keeps its own route, right and count; the entry shows the counts together. With only one of the tabs allowed, the entry is that
page under its own name. A page under a tab (one member) shows no tabs. The search still finds every page by its full name.

Shortcuts (New menu): Check in a member, Register a member, New package, Add staff.

**Sales & counter's menu section** (`shell/sales_navigation.dart`): only for someone with a Sales right at some
organisation (members never see it); a switcher for someone at several.

Laid out as a POS, in the order of the day, with no headings. Sales opens on Point of sale for anyone with `sales.counter`
(owners too), on Sales reports for someone with only `sales.manage`, on Items & stock with only `sales.stock`.
Cash drawer ends with the person's own drawer: a green dot and Open, or a grey dot and Closed.

| Entry | Needs |
|---|---|
| Point of sale (the counter) | `sales.counter` |
| Cash drawer | `sales.counter` or `sales.manage` |
| Sales: Receipts, Sales reports | either right (at the counter: their own); `sales.manage` |
| Inventory: Items & stock, Categories | `sales.manage` (prices), `sales.stock` or `office.assets` (stock); `sales.manage`. With stock only, the entry is Items & stock |
| GST: GST report, GST settings | `sales.manage` |

Shortcuts: New sale (`sales.counter`), Add an item (`sales.manage`).

**Office's menu section** (`packages/office`, `shell/office_navigation.dart`): only for someone with an Office right
at some organisation (owners have all four); a switcher for someone at several. It covers the whole organisation (every
branch). Office opens on Bank book, else Attendance, Payroll, then Asset register, then Accounts.

| Entry | Needs |
|---|---|
| Finance: Bank, Cash, Accounts | `office.bank`; `office.bank`; `office.accounts` |
| Purchasing: Purchases, Supplies stock | `office.assets` |
| Assets: Register, Reports | `office.assets` |
| Staff & payroll: Attendance, Payroll, Staff list | `office.attendance`; `office.payroll`; either right |

Shortcuts: Mark attendance, Add an employee, Add an asset.

### 3.4 Data access

- **Reads:** the app queries tables directly; Row Level Security decides what each person sees.
- **Writes that matter** (money, membership status, roles, master data) go only through `security definer`
  functions that check the caller's permissions (`has_permission`, `has_venue_permission`). About 220 functions exist.
- **Edge Functions** do what the database can't: AI calls, push, email, account admin. The
  service-role key lives only there.
- **Triggers + pg_net** call `send-push` and `send-email` after a commit; **pg_cron** runs the daily jobs.
- All gym data calls go through `gym_repository.dart`.

### 3.5 Routing and start pages

GoRouter in `router/app_router.dart`, guarded by `route_guard`. Public paths: `/welcome`, `/sign-in`, `/sign-up`,
`/verify`, `/register-venue`, `/privacy`, `/terms`, plus each module's `publicPaths`. Signed-in people are sent away
from `/welcome`, `/sign-in`, `/sign-up`. Each person lands on their assigned start page (`start_page.dart`,
`assignedStart`): the super admin on Overview; an owner, manager or front desk on their business's Dashboard (the first
service they work in); the Health Pro team on Administration; everyone else (members) on My services (`/gyms/my`, the
module's `memberHomeRoute`; My dashboard `/my-qr` only with no module offering one). It waits until their places have
loaded afresh after signing in, so an owner never lands on My services.

### 3.6 Ask AI (two assistants)

Signed-in people have an Ask AI button in the top bar of every page except the full Ask AI page. Visitors don't: no
Ask AI on the public pages (Welcome, find services, a place's page, sign in/up).

| Where | Assistant | Who | Edge Function |
|---|---|---|---|
| A gym's staff pages | Ask AI for that gym (members, visits, packages, money, how-tos); full page `/gyms/:id/manage/ask` | that gym's staff | `ask-ai` |
| Everywhere else | Health Pro assistant (finding and joining, checking in, putting a place on Health Pro, accounts) | signed in | `ask-health-pro` |

The AI never sees records. It only picks **which report** answers a question (and the period, or a name to look
for), or writes a short how-to from a guide in `supabase/functions/*/reply.ts`. The app then computes the answer
itself, so numbers are always Health Pro's own and follow the person's role (no money answers for the front desk).
Suggested questions are answered by the app without the AI and don't count.

---

## 4. Organisations, venues and service types

- **Organisation** (`organisations`): the business behind one or more venues (its branches). Every venue belongs to
  one (`venues.organisation_id`); a new venue gets its own, named after it. Each organisation has a **service type**
  (required). The team (`organisations.manage`) renames, creates and moves venues between organisations.
- **Venue** (`venues`): one place. Has a type (`venues.type`) and a module (`venues.module_key = 'gym_membership'`).
  Unverified venues are hidden from everyone but their staff, admins and venue verifiers. A newly registered one shows
  "Being verified" until Admin → Organisations to verify approves it or sends it back.
- **Venue profile** (Service settings; `register_venue`, `update_venue`): name, place (dzongkhag/gewog/village),
  phone, WhatsApp, email, contact person, map location (must be in Bhutan; tap the map or "Use where I'm standing"),
  opening hours per day (closed, or one or two time ranges), facilities (the type's suggested ones plus its own),
  video links (YouTube/Facebook, up to 10), one promotional video (MP4/MOV/WebM, up to 20 MB), up to 30 photos, bank
  payment details. Changing photos, videos, facilities or hours doesn't send a sent-back venue for checking again.
- **Price range** is computed from the organisation's packages on sale (`gym_price_ranges()`), never typed.
- **Packages and members are the organisation's**, not one branch's (migration 20261211000004). One package list
  (and offers) for every branch: each branch shows and sells it, and whoever has `gym.plans` at any branch changes
  it. A member is registered once, at their **home branch** (`gym_members.venue_id`, also on their packages and
  pauses), and checks in, renews, pauses and books classes at any branch; every branch's staff see them as their role
  there allows. Visits stay with the branch they came to, payments (income, receipt numbers) with the branch that took
  them. Trainers, settings, classes, enquiries and expenses stay per branch; a member's trainer is from their home
  branch. Helpers: `organisation_branches(venue)`, `has_permission_in_organisation(venue, perm)`,
  `is_staff_in_organisation(venue)`, `gym_organisation_member(venue, person)`; Dart `organisationBranchesProvider`.
  People registered at two branches before this keep both; check-in uses the one whose package covers today.
- **Wording:** people see **organisation** (the business) and **branch** (one of its places), never "venue", in the
  app and in the database's messages (migration 20261211000005). Code, tables, routes and permission keys keep
  `venue`.
- **Service types** (`venue_types`, Admin → Master data → Service types): key, module, name, description, icon, colour, cover
  photo (`service-type-photos` bucket; picked as a cover: at most 1200 across, and on the website a PNG is made a JPEG,
  `PhotoJpeg`, since the browser keeps a PNG as PNG: one came to 2.6 MB), suggested facilities, order on Services, "Show before there are any"
  (`show_when_empty`: card says Coming soon, or stays hidden until one place is verified), on/off. A type in use
  can't be deleted; a turned-off type is not offered for new venues or organisations (existing ones keep it).
  Changes show at once.
- **Services offered** (migration 20261213000002; `service_categories`, `service_offerings`, `venue_services`; Admin
  → Master data → Services offered, `masters.manage`): groups (e.g. Fitness & Gyms) and the services in each (Gym &
  Strength Training, Personal Training...), each with a description, order and on/off. Only the Health Pro team adds
  or renames them, so the team knows what is offered around the country; owners only tick them. A service in use can't
  be deleted or moved to another group (turn it off instead); a turned-off one stays ticked where it was. Seeded with
  the client's 5 groups and 19 services. A branch's ticks show on its public page as **Services offered**.
- **The 18 seeded types** (all run by `gym_membership`): Gym, Fitness Centre, Swimming Pool, Cycling, Sports
  Facility, Wellness Centre, Yoga & Meditation, Archery, Martial Arts, Trekking & Hiking, Climbing, Racquet Sports,
  Golf, Sports Academy, Running Club, Physiotherapy & Rehab, Hot Stone Bath, Nutrition & Diet.
- **Never tie gym code to the 'gym' type.** Dart: `gymModuleRuns(venue)` (`gym_repository.dart`). SQL:
  `venues.module_key = 'gym_membership'`.
- **Test data live for now:** 39 verified "(Test)" places in 13 dzongkhags (migration 20261128000002; remove with
  `supabase/remove_test_services.sql`), and four real biking businesses waiting in Organisations to verify (20261128000003).
  Verify one only after it agrees to join. Three shown "(Test)" Health Pro reviews, with no member behind them, for the
  Welcome page's quote card (migration 20261202000002; remove with `supabase/remove_sample_reviews.sql`).

**Location master** (`dzongkhags` → `gewogs` (incl. thromdes) → `villages`: 20, 216, 4,499 rows from BRECSA).
Everyone reads rows that are on; `masters.manage` adds, renames and turns rows off. Rows are never deleted. Forms use
`LocationFields` (dzongkhag, then gewog, then village).

---

## 5. Accounts, people, roles and permissions

### 5.1 Accounts and people

- **Account** (`auth.users` + `profiles`): email plus a 6-digit code the person chooses (no passwords), or Google.
  `profiles.role = 'admin'` is a **super admin** (can do everything).
- **Person** (`people`): everyone Health Pro knows, with an account or not. Each has **one personal QR code**
  (`healthpro:member:<random token>`) that works at every gym. A member (`gym_members`) is a person in an
  organisation (`person_id`), registered at one branch and a member at all of them; one person can be in many
  organisations, each package running to its own end.
- **Accounts join their person by confirmed email only** (`my_person`), never by phone: nobody has proved a phone
  number is theirs.

### 5.2 Permissions (fixed keys, in migrations)

| Scope | Key | Allows |
|---|---|---|
| Team | `users.manage` | make accounts, give team roles, turn accounts off |
| Team | `roles.manage` | Health Pro-wide roles and any organisation's |
| Team | `masters.manage` | dzongkhags, gewogs, villages, service types, services offered (and who offers what) |
| Team | `venues.verify` | approve or send back new venues |
| Team | `modules.manage` | turn modules on/off; see modules while off |
| Team | `organisations.manage` | create, rename, move venues between organisations |
| Team | `errors.view` | Admin → App errors |
| Team | `reviews.manage` | Admin → Health Pro reviews: show members' reviews of Health Pro on the Welcome page, or hide |
| Team | `plans.manage` | Admin → Organisation plans: the Welcome page's plans for organisations and their section |
| Team | `revenue.view` | Admin → Subscription income: every payment organisations made for their plans, the 80/20 split, the reports; Admin → Plans & invoices (each organisation's plan, its invoices) |
| Team | `revenue.record` | record a subscription payment, or void a wrong one (with a reason); set an organisation's plan; make, send and void invoices; the invoice details. The pages themselves need `revenue.view` |
| Venue | `venue.edit` | Service settings, Membership settings |
| Venue | `venue.staff` | App access: add staff, make their accounts, choose their roles |
| Venue | `venue.roles` | Roles & permissions |
| Venue | `venue.income` | Payments & income, Expenses & profit, money answers in Ask AI |
| Venue (gym) | `gym.register` | Register member, Service QR code, Enquiries & trials, Delete member |
| Venue (gym) | `gym.approve_joins` | answer requests to join when Membership settings leave them to those allowed (with `gym.register`) |
| Venue (gym) | `gym.members` | Members, member pages, Reports & analytics, WhatsApp reminders |
| Venue (gym) | `gym.payments` | take payments at the desk, renew, pause, confirm online payments |
| Venue (gym) | `gym.check_in` | Check-in |
| Venue (gym) | `gym.plans` | packages and prices, offers, class timetable |
| Venue (gym) | `gym.classes` | Classes (bookings) |
| Venue (gym) | `gym.trainers` | verify trainers, mark arrived |
| Venue (gym) | `gym.activity` | Activity log |
| Venue (gym) | `gym.problems` | Problem reports and their QR code (the owner only, until given to a role) |
| Venue (sales) | `sales.counter` | Counter: sell, open and close their own cash drawer; their own sales and cash drawers |
| Venue (sales) | `sales.manage` | Sales overview, Items & stock, every sale and cash drawer, void a sale, close a cash drawer left open |
| Venue (sales) | `sales.stock` | Stock of what is sold, at that branch only: add, buy, use, count, and see its cost and profit; never supplies, assets or purchases |
| Venue (office) | `office.bank` | Bank book: bank accounts, their books, deposits and withdrawals, move a payment to another account; Bank reconciliation; Cash book: every branch's cash, entries, counts, an expense out of a cash drawer |
| Venue (office) | `office.accounts` | Accounts: profit & loss, balance sheet, trial balance, journal and ledger, journal entries (the owner only, until given to a role) |
| Venue (office) | `office.assets` | Asset register, Purchases, Supplies stock, Asset reports and Sales & counter's Stock: add assets, buy from suppliers, record maintenance, damage, loss and disposal |
| Venue (office) | `office.attendance` | Attendance register, Staff list (no pay) |
| Venue (office) | `office.payroll` | Payroll, payslips, pay, Staff list with pay; pay goes into Expenses |

Gym keys live in `gym_permissions.dart` (`GymPermission`), sales keys in `sales_permissions.dart` (`SalesPermission`),
office keys in `office_permissions.dart` (`OfficePermission`); core venue keys in `VenuePermission`. A right given at
any branch counts for the whole organisation's office.

### 5.3 Roles that come with Health Pro (defaults; an organisation can change them)

| Role | Default rights |
|---|---|
| Administrator (team) | every team permission |
| Owner (`owner`) | everything, always, everywhere; can't be reduced |
| Manager (`manager`) | everything the desk has, plus `gym.plans`, `gym.approve_joins`, `venue.income`, `venue.edit`, `gym.inventory`, `gym.activity`, `sales.manage`, `sales.stock` (no staff/roles by default) |
| Front desk (`staff`) | `gym.check_in`, `gym.members`, `gym.register`, `gym.payments`, `gym.classes`, `gym.trainers`, `sales.counter` |
| Trainer (`trainer`) | `gym.check_in`, `gym.members` (so Reports too), `gym.classes`; a trainer verified at the gym also gets My members |

### 5.4 How roles work

- A **role** is a named set of permissions (`roles`, `role_permissions`). Team roles go in `user_roles`; venue roles
  in `venue_staff.role`.
- **Health Pro-wide** venue roles (`roles.organisation_id` null) apply to every organisation. An organisation can
  **change** one for its venues or turn it off there (`organisation_role_settings`, `organisation_role_permissions`);
  "Use Health Pro's" goes back. An organisation can also have **its own** roles (`organisation_id` set).
- The team manages roles under Admin → Roles and permissions ("Whose roles"). An organisation's people manage its
  roles from a venue's Roles & permissions page if they have `venue.roles` at **every** one of its venues.
- A role's page (`role_editor_kit.dart`): its details and an Access summary (how many permissions, by area; an area goes
  to its card) stay in sight beside the permissions. Each permission is a switch; Allow all / Clear all per area; search
  and All / Allowed / Not allowed. The bottom bar counts what isn't saved, with Discard.
- The database works out what a role allows (`has_venue_permission`, `role_permission_keys`); the app reads it
  through `my_venues()` and `organisation_roles()`, and checks with `access.can(...)`.
- **Roles go by their rights, never their name.** Only the Owner is special. Nothing checks for Manager, Front desk or
  Trainer: a role the team makes in Admin → Roles and permissions (Health Pro-wide, so every organisation has it) works
  exactly like one that comes with Health Pro. Staff notices go to whoever has the right they're about
  (`notify_venue_permission`): new membership requests and cancels `gym.payments`; new reviews and the venue verified or
  sent back `venue.edit`; requests to join, whoever may answer them (§8.5). New code checks a permission, never
  `venue_staff.role` (the Owner aside).

**Hard rules:**
- Owner always has everything. A venue always keeps an Owner. Only super admins and user managers make someone Owner.
- Nobody can give, change or take away a permission (or a role containing one) they don't have themselves.
- Only a super admin makes or unmakes another super admin; nobody unmakes themselves. Users can't change their own role.
- A turned-off role gives nothing. A turned-off account loses every role and can't sign in (`admin-users` blocks it)
  until turned on; memberships and history stay.
- One person can own a gym and be a member at another.

---

## 6. Every route

All URLs are under `/#/`.

**Core (`core_routes.dart`)**

| Path | Page |
|---|---|
| `/welcome` | Welcome page (public; the module's `buildWelcome`) |
| `/sign-in`, `/sign-up`, `/verify`, `/set-code`, `/add-phone` | sign-in flow (side panel on a computer) |
| `/privacy`, `/terms` | legal pages (public) |
| `/home` | Overview |
| `/services` | My services (platform: every service) |
| `/account`, `/account/edit` | account, My details |
| `/notifications` | notifications and push on/off for this device |
| `/my-qr` | My dashboard (not in the menu; start page only with no module's My services) |
| `/register-venue`, `/register-venue/:type` | choose a type (a grid of cards in each type's colour and 3D picture; Back goes to the start when opened from a link), then register a place and choose its plan; `?plan=<id>` (from a Welcome page plan card) has that plan chosen already |
| `/manage`, `/manage/:id`, `/manage/:id/edit`, `/manage/:id/staff`, `/manage/:id/roles`, `/manage/:id/roles/new`, `/manage/:id/roles/:roleId` | a venue's Manage, settings, staff, roles |
| `/manage/:id/plan` | Plan & billing: the venue's organisation's plan, invoices and how to pay (owners only) |
| `/admin` | Admin home |
| `/admin/venues` | Organisations to verify |
| `/admin/modules` | Modules (services on/off) |
| `/admin/users`, `/admin/users/:id` | users |
| `/admin/roles`, `/admin/roles/new`, `/admin/roles/:id` | roles and permissions |
| `/admin/masters` | Master data: Places tab (locations) |
| `/admin/service-types` | Master data: Service types tab |
| `/admin/services-offered` | Master data: Services offered tab (groups and services; who offers what) |
| `/admin/organisations`, `/admin/organisations/:id` | Master data: Organisations tab; an organisation |
| `/admin/errors` | app errors |
| `/admin/reviews` | Health Pro reviews (members' reviews of Health Pro: show or hide) |
| `/admin/plans` | Master data: Organisation plans tab (the Welcome page's plans for organisations, and their section) |
| `/admin/income` | Subscription income (what organisations paid Health Pro, split 80% Innovates, 20% the developer) |
| `/admin/billing` | Plans & invoices (each organisation's plan and where it stands, and the invoices Health Pro sends) |

**Gym module (`gym_routes.dart`)**

| Path | Page |
|---|---|
| `/gyms` | Find services (type first, then places); `/gyms?near=1` near me |
| `/gyms/:id` | a place's public page (`?join=1` opens Ask to join) |
| `/trainers`, `/trainers/:id` | public trainer profiles |
| `/gyms/my` | member's My services (`?gym=<id>` opens one) |
| `/gyms/my/:id/pay` | Pay online |
| `/gyms/my/:id/trainer` | Choose / change trainer |
| `/gyms/trainer`, `/gyms/trainer/profile` | trainer home and profile |
| `/gyms/trainer/members`, `/gyms/trainer/members/:memberId` | My members (trainer) |
| `/gyms/:id/manage` | gym Dashboard |
| `/gyms/:id/manage/check-in` | Check-in |
| `/gyms/:id/manage/members` (`/new`, `/:memberId`, `/:memberId/edit`, `/:memberId/registered`) | members, register, member page, edit, after-register card |
| `/gyms/:id/manage/plans` | Memberships & packages |
| `/gyms/:id/manage/offers` | Offers & discounts |
| `/gyms/:id/manage/income` | Payments & income |
| `/gyms/:id/manage/receivables` | Receivables (what each client owes, and each client's report) |
| `/gyms/:id/manage/payables` | Payables (what the organisation owes each supplier, and each one's report) |
| `/gyms/:id/manage/expenses` | Expenses & profit |
| `/gyms/:id/manage/reports` | Reports & analytics |
| `/gyms/:id/manage/ask` | Ask AI, full page |
| `/gyms/:id/manage/requests` | Join requests |
| `/gyms/:id/manage/payments` | Payments to confirm |
| `/gyms/:id/manage/enquiries` | Enquiries & trials |
| `/gyms/:id/manage/qr` | Service QR code |
| `/gyms/:id/report` | Report a problem (public, no account; what the report QR code opens) |
| `/gyms/:id/manage/problems` (`?open=<id>`), `/gyms/:id/manage/problems/qr` | Problem reports; the report QR code to print |
| `/gyms/:id/manage/classes` | Classes |
| `/gyms/:id/manage/trainers`, `/gyms/:id/manage/trainers/new` | Trainers, add a trainer |
| `/gyms/:id/manage/settings` | Membership settings |
| `/gyms/:id/manage/activity` | Activity log |
| `/sales/:id` | Sales reports |
| `/sales/:id/counter` | Point of sale (the counter) |
| `/sales/:id/history` | Receipts (the sales history) |
| `/sales/:id/shifts` | Cash drawer (route name kept from "shifts") |
| `/sales/:id/categories` | Inventory: Categories |
| `/sales/:id/items` (`?new=1` opens the form, `?category=Drinks` shows one category) | Inventory: Items & stock |
| `/sales/:id/stock` | Opens Items & stock (kept for old links and notifications) |
| `/sales/:id/gst` | GST: GST report, what a GST return needs, a month, quarter or year at a time |
| `/sales/:id/settings` | GST: GST settings (Back office; only the owner changes them) |
| `/office/:id` | Office: opens the first page the person may use |
| `/office/:id/bank` | Bank book: every account, its balance, payments not yet in an account |
| `/office/:id/bank/:accountId` | One account's book (a month or dates; Excel, Print) |
| `/office/:id/reconciliation` (`?account=` opens one) | Bank reconciliation: the bank's statement beside an account's book, a month at a time (Excel, Print) |
| `/office/:id/cash` | Cash book (a branch or every one, a month; Excel, Print) |
| `/office/:id/accounts` | Accounts: profit & loss, balance sheet, trial balance, journal (month, year, last year or dates; Excel, Print) |
| `/office/:id/assets` (`?new=1` opens the form) | Asset register |
| `/office/:id/assets/reports` | Asset reports (a month or a year) |
| `/office/:id/assets/purchases` (`?new=1` opens the form) | Purchases (order, sales order, invoice, received vouchers, returns) |
| `/office/:id/assets/stock` (`?new=1` opens the form) | Supplies stock, a branch at a time |
| `/office/:id/staff` (`?new=1` opens the form) | Staff list |
| `/office/:id/attendance` | Attendance register (a day; a month's grid) |
| `/office/:id/payroll` | Payroll (a month's payslips) |

---

## 7. Features by role

Short and plain. Each "Check" line is what a tester should confirm. Gym roles show default rights.

### 7.1 Everyone (no account)

- **Welcome page** (`/welcome`, `welcome/gym_welcome_page.dart`), in the user's design
  (`docs/reference/system_design.png`, refined to the user's brief of 3 Dec 2026: a premium finish, for every kind
  of service, real counts only). **Since 8 Dec 2026 (`main`)** it follows the user's forest-green design (second version,
  4 Dec 2026; the first, teal one is `packages/health_pro_core/assets/green-theme/green-theme-system.png`), which
  overrides the look described below where they differ: one deep forest green (`WelcomeColors`, `LightColors.logo*`)
  for the main and dark buttons, the search arrow, the frame and icons; "Stronger body." running from the deepest
  green into a bright one; a fresh leaf green for ticks; near-white paper (`LightColors.cream` `#F7FAF8`), slate body
  text; gold only for review stars and the Recommended badge; section headings in a semibold serif (Source Serif 4,
  `serifFont`) all in one ink. Photos in `assets/welcome/` (PHOTO_CREDITS.md). The hero is one still photo, the user's own
  (`_HeroPhoto`, `hero_bhutan.jpg`, 1376 x 768, meditating before a dzong; the user's call, 5 Dec 2026: it replaced the
  design's blurry cut-out, and the slider of kinds, its dots, its other photos and the kind's name on it were
  removed), with nothing over it; a pale cloud sky (`_HeroPhoto.sky`) runs on above it. Full bleed on the
  right from under the bar, the photo standing at the
  foot of the room beside the words with its sky running on above it, melting into the page towards the words and at
  its foot (eased fades, no line where they start; on a phone edge to edge under the words). In the dark (22 Dec
  2026) it is graded to dusk (its sky deep, she and the dzong only a little dimmed), a little bigger where the side is
  wide, with no sky box behind it: the night above it has a green dawn glow, a teal corner and a few fine stars that
  twinkle with the page's beat (`_HeroGlow._nightSky`); the search bar and badge get a fine glass edge. The service cards keep their old photos (the one the team set
  in Service types, else `gym.jpg` for Gym, else the kind's 3D picture; the design's cut-outs were too blurry), with
  the design's six kinds shown first, in its order (`_Services.designKinds`; counts still real; the user's call); the last call over the user's photo (`last_call.jpg`, `_LastCall.photo`; 5 Dec 2026, replacing the hills and
  Bhutanese clouds drawn in code): misty hills with Bhutanese clouds at both corners and a fine gold line at its foot,
  standing at the band's foot so the line meets the footer, its peaks melting into the page at the top, under a light
  forest-green veil that clears to the right so both corners' clouds show (deeper from the top down on a phone, where
  the words run over the sky); the footer deep green with faint Bhutanese clouds in fine lines rising from both bottom
  corners (`_Clouds`), as the design has them. The counts plain icons with fine rules (no pane); service cards show their photo with only a
  soft shade at the foot and the name on a frosted glass pill; Why choose us a soft green band with a deeper sage
  side and four plain points between fine rules; the steps on one white card,
  mint icon discs, green for the lit step; the Recommended plan a deep green card, its button lime into soft gold
  and its badge gold; questions with mint number chips and a plus that turns to a cross; Contact a service pale
  mint; the footer deepest green (`#013527`), a touch deeper at its foot, under a lit hairline, a soft glow behind the
  logo, small spaced headings in pale mint each over a short light rule, links that brighten with a short rule drawing
  in before them, and "Health Pro" set huge and faint in the serif italic at its foot (pale orange in the dark); the map deep green with sage roads. Original look: all the new logo's
  colours on cream (`LightColors.cream`): navy for the frame, the cross's blue (`logoCrossBlue`) for what can be pressed
  (main buttons run navy into blue, the search arrow, the lit step, the open question), gold for highlights (each
  heading's last words, ticks, rings, the plan picked). Always the light theme. Headings in the app's own sans, extra
  bold and set a little tight (the user's call: a standard type, no serif), in sentence case with no full stop (the user's call, 3 Dec 2026; the
  slogan "Better mind. Stronger body." keeps its full stops), polished with a sheen (`_Sheen`: each line lit at the
  top, deeper at its foot), their last two words kept together (no word alone on a line; not a two-word heading,
  which wraps freely, so "Have questions?" never leaves its "?" alone). No gym-only words: the page
  is for every kind of service. Any screen size: phone, tablet and computer layouts; wider than 1440 the page grows a
  little (40% of the extra width, at most 1.5 times; `_FitWide`) and its content runs wider (up to 1680), without big
  type (the user's calls). Everything that reacts to the mouse reacts the same to the keyboard's focus (buttons,
  counts, cards, the area, questions, step numbers, footer links).
  Top bar: just the logo (the whole logo, a little smaller on a phone) and Log in / Sign up (the user's call: no
  section links up there, they are in the footer); clear at the top, solid cream once scrolled (never see-through),
  and then a little lower (66 on a computer, 60 narrower), the logo a touch smaller.
  Hero (words and photo side by side from 768 wide, `_Layout.heroBeside`; on a phone the photo under them, smaller):
  "Your wellness, our priority" badge, "Better mind. Stronger body." (the second line running navy into blue),
  "Where are you looking?" (their dzongkhag once known) over the search pill (no search by service: the user's call):
  **Area** (a quiet outline pin, the chevron on a pale blue disc at its end; as the page opens, the browser's or
  phone's own location question, each visit until answered; nothing after a no; picks the nearest area, marked Near
  you; Thimphu always lists Babesa, Changzamtog, Motithang; new areas appear as places register), **Use my location**
  ("Near me" beside it from a tablet's width; pale blue once found, never solid; press again to look again) and the
  round arrow, the bar's one strong button, which scrolls to the services. Under it **Jump to**: the three dzongkhags
  with the most places and their counts (a tap picks one; choices, not a guess at where they are). Picking an area,
  a Jump to dzongkhag or finding them (Near me / Use my location) scrolls straight down to that area's map
  (Organisations near you). Then, as wide as the search, a frosted
  row of real counts, big even-width figures counting up (Verified places only, organisations, dzongkhags, kinds of service; only counts above 1, and the
  row only once all three are, so a new site never shows a row of ones; two by two on a phone), each with a tooltip,
  each opening its details (`welcome_stats.dart`, only what the page shows anyway): Verified (how a place comes to be
  here, the newest), Organisations (by kind, every one A to Z, each to its page; button: every place), Dzongkhags
  (places and areas in each, a tap to its map; button: the area picker), Kinds of service (each and where, a tap to
  Find services for it; button: scroll to the services). And the photo (`assets/welcome/calm.jpg`) in a circle with a
  blue-and-gold ring, a gold orbit with two beads and blue dots (the user's call: no gold waves or grey arcs), on a
  soft blue and gold glow; no second, smaller photo beside it (the user's call). Nothing covers the photo.
  **Explore our services**: six leaning photo cards (kinds with places first, then Coming soon ones, each in the team's
  order; six three across are one leaning mosaic: three columns of two whose heights interlock, the featured first card
  the largest at the top left, the block leaning as one so its gaps run straight; fewer, rows of three, the first wider
  and standing taller; on a phone two even; the type's photo, fading in
  over its colour and 3D picture, the gym photo for gyms, else its 3D picture; deep navy along the foot and a light navy
  veil over the rest, so photos from anywhere look like one set; under the mouse it lifts, the photo draws closer and
  brightens, the edge lights gold and the icon's disc turns gold), each saying on navy glass with a gold light how many places are in the
  chosen area, else in its dzongkhag, else in Bhutan (never "none"; shrinking a little rather than cut off), a long
  name a little smaller rather than broken inside a word; soft shapes stand in until the kinds and the places have both
  loaded; **View all services** opens Find services, which has every kind.
  **Organisations near you** (`welcome_map.dart`, 24 Dec 2026, replacing the night-time town map): Bhutan's 20
  dzongkhags (Natural Earth admin-1, public domain, made into `assets/welcome/bhutan_map.json` by
  `tool/bhutan_map.py`; about 5 KB) in explicit deep greens for light and dark, never near-black, beside a list of the
  places (from 1000 wide; under the map below that). Low and wide (about 430 high on a computer). On frosted glass
  over the map: tabs for All Bhutan and the busiest dzongkhags (4 on a computer, 2 on a phone; the rest under More),
  and the key (gold pin: joins online; white: call or WhatsApp). The list follows the map: with a dzongkhag chosen (a
  tab, its bubble, the dzongkhag, or the flight by itself) it shows only that dzongkhag's places, with "All Bhutan" to
  go back; at Bhutan every place by dzongkhag. When at least half the map is on screen the
  dzongkhags rise in from the west, then it flies to the visitor's dzongkhag (else the busiest): the width eases on a
  log scale and the centre follows the width, so the target stays in view; a far jump goes out first, then in. A
  closeness value (0 Bhutan, 1 the town) fades the names and counts out, the town's streets in (the OpenStreetMap
  layer of `townRoadsProvider`, inside a soft round mask) and drops the chosen dzongkhag's pins in one by one (only
  its own; places on one spot stand side by side). Out at Bhutan each dzongkhag with places shows a gold bubble with
  its count (its name on hover; a tap flies there); one without says "No places in X yet · Run one here?"
  with Register it. Each pin's card: photo, name, kind, "from Nu. X" (the cheapest package) and how to join. List
  rows: photo, name, kind and area, the price and how to join at the right; a row and its pin light together under
  the mouse or the keyboard's focus; Enter opens the place. Picking an area or Jump to flies there.
  "© OpenStreetMap" (bottom right) links to their copyright page; it fades in and out with the town's streets, and is
  gone over all of Bhutan (the dzongkhags are Natural Earth's, public domain). With Reduce motion it opens on the town, no flight.
  Then **Why choose us** (sand band, four alike white cards, each with an outlined icon in navy on a white disc ringed in
  gold, the steps' look (`_IconBadge`; no 3D emoji), lit navy into blue under the mouse, and a line on what it means),
  **How it works** (for every kind of service: Sign up, Find a service, Reach your goals;
  one deep green panel (the Recommended plan's green, soft glows in two corners): the heading (white, "3 simple steps"
  in lime) and a line on the left; the three steps down a line on the right,
  each its icon in a glass ring, "STEP 01", title and line; all down the panel on a phone; the light
  walks one every 2 s, tap a step to move it (lit: the ring fills lime and glows, its words brighten; passed: ring and
  line lime)), **Packages and plans** (members' plans: hidden for now, kept in the code, `_showMemberPlans`; each
  place's own: Try it first, a free trial of up to 30 days where a place offers one; Monthly, 1 to 3 months, navy into
  blue with a gold button; Long term, 6 to 24 months; no prices; each button "Find a service"; under them what each
  place's page shows: packages and prices, opening hours, classes, trainers), **Plans for organisations** (in its
  place, all as the team sets it in Admin → Organisation plans: the eyebrow, heading with its end in colour, a line and
  a button to Register your organisation (or none); up to 4 plan cards in their order, the members' plans' look: icon,
  name, who it's for, a badge on the top edge (gold on the one that stands out, mint on a white one), the price
  (Nu. and per month / 3 months / 6 months / year / one time, Free, or Ask us; a price it was struck through with
  "Save N%"; a note), ticks for what it includes and crossed-out lines for what it doesn't, and its button (Get started
  to Register your organisation, or the team's words and https / email / phone link); the one that stands out deep
  green with a lime button; left out when the team hides it or no plan shows), **FAQs** (numbered, one open at a time,
  the first open to begin with, the open one on a soft cream panel, its answer fading in) with **What members say** beside
  them, at their top and only as tall as the review: a compact quote card of members' reviews of Health Pro that the
  team has shown (newest first, up to six; stars, the quote, a hairline, then initials, first name and initial, "Member ·"
  the month; a slider: each review slides in from its side by ‹ ›, a dot, a swipe, or by itself every 7 s, held under
  the mouse and still when the device asks for less motion; the "(Test)" samples show for now, named without "(Test)",
  until `supabase/remove_sample_reviews.sql` is run), or the "Still have
  a question?" card until there are some (with what each place's page has: how to contact it, directions, hours); the
  navy-to-blue "Ready to start your wellness journey?" band, a mountain trail (`journey.jpg`) showing through the navy at
  its right (Join now, white / Register your organisation, a white outline), the navy footer under a fine gold rule (the
  logo, "All your well-being, all in one place." in the serif with its accent words, a line on what Health Pro is;
  Quick links, Support, Get started) and a back-to-top button.
  Motion: as the page opens the bar slides down, the headline rises line by line, and the photo swells in while its
  orbit, ring and dots draw in (the photo fades in and drifts a little slower than the page). Then, on the page's 2 s beat (resting a moment between beats and while scrolled away),
  the glow drifts, the touches float round the still photo (it never moves), the beads glide round the orbit and the
  search arrow ripples every 4 s. Accent words ("Stronger body.", "your needs", "your town's map", "wellness
  journey?") are set in Instrument Serif Italic (`accentSerifFont`, OFL) in a green-to-bronze gradient (gold to rose in
  the dark and on the last call) that a light crosses once as they come into view (`_Em`, `welcome_polish.dart`). A
  faint film grain lies over the whole page (`_Grain`). Behind the last call a tilted wall of the places' photos
  drifts slowly, faded under the veil (`_PhotoWall`); it stops off screen. Sections rise into view as their
  gold rules draw out, Why choose us and plan cards lift under the mouse.
  - Check: real numbers only (no ratings or member counts); quotes only from real members' reviews the team has shown
    (never the "(Test)" samples); the map's counts are every place in the dzongkhag, its pins only those with a spot; at most six kinds of service; a type with no places says Coming soon,
    and no card or pill says "none"; the area carries over to Services; the browser asks for location as the page
    opens, never after a no; nothing moves with Reduce motion; the keyboard reaches everything the mouse does. Only the
    logo and Log in / Sign up in its bar: no section links, theme switch, search or Ask AI.
- **Find services** (`/gyms`), in the Welcome page's look (`WelcomeTheme`; light only): its top is the Welcome hero
  (eyebrow, "Find your service" ending in gold, counts on frosted white, a photo in a blue-and-gold ring on a
  computer, the filters on a white card). Once a service is chosen, that photo is the service's own cover photo
  (Admin → Service types); without one, the gym photo for gyms, else the service's colour and 3D picture. The
  choose-a-service step keeps the gym photo. Choose a service (only types with places), then its places. Location: places within
  25 km (5, 10, 50 km or Anywhere), nearest first; without location, all. Each place: cover photo, price range, Open
  now (Bhutan time), distance. Filter by name/town, service offered, dzongkhag and area, budget; sort by price or name.
  - Check: only verified places; a turned-off type isn't offered; Open now matches the hours.
- **A place's page** (`/gyms/:id`): photos, videos, facilities, week's hours, contact, packages and prices, trainers,
  classes with places left, reviews, map with Directions (Google Maps).
- **Trainer profile** (`/trainers/:id`): about, specialties, experience, certificates, gyms and weekly times,
  reviews. Check: only trainers verified by at least one gym are public.
- No Ask AI on the public pages (the user's call): the Health Pro assistant is for signed-in people only.
- **Sign up / sign in**: one account for everyone, in plain words for any user. Sign-up has two parts: **How will you
  use Health Pro?** (Member: "I want to join a gym, pool, studio or wellness centre"; Trainer: "I coach or train
  people"; Organisation: "I run a gym, pool, studio or centre"; "You can do the others later") and **Your details**
  (name, email, phone), then **What happens next** in three numbered lines, the last for their choice. The choice
  only decides where they go next (where they were going, if anywhere; else Become a trainer or Register your
  organisation; coming from Register your organisation, that's already chosen). Then a 6-digit code emailed to
  confirm → choose your own 6-digit code (or keep using emailed codes). Sign-in says "Sign in to your Health Pro
  account"; sign-up "Create your account"; the side panel: one account for members, trainers and organisations. Sign in with email + code; "Forgot code?" (emails a
  code; the choose-a-code page after it can be skipped to keep signing in with emailed codes, so there is no
  separate "Email me a code" button).
  Continue with Google when switched on (asks for a phone once, skippable). On a computer it opens as a side panel: a bar with
  the logo and a round Close (Back on later steps), then the form under a plain title (the app's own font, 24) and
  its line; no icon over the title, none on the Sign in or Sign up buttons. The page beside the panel is blurred and
  dimmed, both coming in with the panel; a tap on it closes the panel.
  Reloaded or opened from a link on a computer, the Welcome page opens under it and the panel slides in over it
  (`AuthSheetPage.under`); on a phone it is the whole page.
  The code (sign-in and the emailed one) goes in six rounded boxes on a card of their own (`CodeBoxes(card: true)`,
  "Forgot code?" or the spam hint and Send a new code at its foot; on sign-in no title or hint line, the code shown at
  first and the show/hide eye at the end of the boxes' line). Over the boxes, a small safe dial (`CodeDial`, the user's video, in the theme's
  colours): each digit typed spins its face (blurred while fast) to that digit under the pointer, shows it big in the
  middle (a faint 0 before any) and lights a segment of its ring; hidden, it spins back to 0 and a dot shows; red when
  refused. The set-code page keeps plain boxes. The sixth digit checks it (`CodeCheck`, over the
  page so it stays as the app moves on): the page frosts, the card glides to the middle of the screen, and the digits
  fly up, spin round and fall into a ring (a lock in its middle, risen to just under the title) under a SECURE SIGN-IN
  label and "Verifying…"; let in, a green tick bursts out under **Login
  successful** with a VERIFIED badge while the next page opens behind, then it fades away. A wrong code: the card
  goes back, the digits fly back into the boxes and the message shows.
  Reduce motion: none of it, just the check.
  Back from Google, the same check plays in the middle of the page they go to (`CodeCheck.showAlone`): "Signing you
  in…" with Google's G in the ring, then Login successful. The website notes Google's `?code=` before Supabase clears
  it (`SignInReturn.noteStart` in main.dart); the apps when Google opens; a code sign-in meanwhile cancels it.
  In the light, the Welcome page's look (`WelcomeTheme`): cream fading into the photo, the logo in its own colours,
  the headline as its hero (eyebrow, last line in gold), the steps on a frosted-glass pane (each number in a mint
  chip, hairlines between), a frosted-glass card with a gold top line, navy into blue pill buttons with an arrow
  (a soft mint pill until the code is complete), blue focus with a soft glow round the field being typed in
  (`_GlowBorder`; it grows in and fades with the border), Back in a white glass disc. The dark theme is as before,
  but its fields glow orange while typed in.
  Under every sign-in form (a band across the card's foot on a computer): a lock with "Secure sign-in" and Privacy ·
  Terms, which open over the page (`showLegal`). Sign in and the code pages never scroll: compact sizes, the dial
  smaller on a shorter screen, and the form shrinks a little as a whole where the window is still too short
  (`_OneScreen`, `_ShrinkToFit`); on a phone the photo banner takes what room the form leaves (its headline only
  where it fits). While a phone keyboard is up the page scrolls, so the field stays in view. Sign up is long, so it
  stays at full size and scrolls (`AuthLayout(scrolls: true)`).
- **Install app**: at the foot of the sign-in card, under the other ways in, as a quiet tile (icon, one line, arrow). Android/Chrome/Edge open the install
  window; iPhone shows Share → Add to Home Screen. Hidden once installed.

### 7.2 Every signed-in person

- **Notifications**: bell in the top bar. "Turn on notifications?" once a session after sign-in ("Not now" waits two
  weeks). Signing out turns push off on that device. iPhone needs the installed app (iOS 16.4+).
- **Search anything…** in the top bar: pages, shortcuts and records, as the role allows.
- **Account menu** (photo, top right): who is signed in (name, email, Health Pro role), "Your places" (each place
  with their role there, the first three then "and N more"), then Account and Sign out. Light/Dark is the switch at
  the side.
- **Light/Dark**: one small frosted round button at the right edge, half way down (`ThemeSideSwitch` in
  `theme_mode.dart`): one icon at a time, the mode a press brings (the moon by day, the sun at night); each press switches, the icon
  sinking out as the other drops in. Pressed, the new theme sweeps across the whole app from the button
  (`ThemeReveal` in `theme_reveal.dart`, round HealthProApp): the dark grows out of it as a great soft-edged round
  with gold light on its edge, the light it covers dimming; back to light, the dark draws in again to the button.
  1.6 s; the app's cross-fade stands aside meanwhile (`themeRevealingProvider`). Changed in Account → Appearance it
  still fades; with Reduce motion it changes at once. In the app's frame (`PlatformShell`), on
  visitors' pages (`AppPage` outside the frame) and on the Welcome page; not in the top bar. Each person's own,
  kept on their account (`profiles.theme_mode`: 'light', 'dark', or null before they choose) so every device they
  sign in on opens in it, and on the device under their account (`app_theme_mode.<user id>`) so it opens without
  waiting; the account's answer wins. The next person to sign in on a device doesn't get it. Light until they
  choose dark. A visitor (signed out) picks too, kept on the device only (`app_theme_mode.visitor`), apart from
  every account's. Every page follows it, the Welcome page included (its own palette, `_C` in
  `gym_welcome_page.dart`; in the dark it wears the app's dark: the navy night, slate cards and orange where the
  light page has green: buttons with navy words, the chosen chip, ticks, lights, the map's chosen dzongkhag, back to
  top; How it works and the chosen plan a lighter navy, the footer a deeper one; the user's call, 24 Dec 2026). The
  splash follows it too (see Logo, splash, loader).
  Check: the button at the side, not in the bar, one icon at a time; press it → the dark sweeps out from it across
  the page, press again → it draws back in; signed out, Welcome → moon → the whole page dark, reload → still
  dark; sign in → the account's own; another account on the device opens light; sign in on another device → dark.
- **Side menu**: a rail of spaces (Home, each service, Admin) with the open one's pages beside it; the rail alone
  when folded, a drawer on a phone; each service shows your role; a gym switcher.
- **Sounds** (everyone, signed in or not): pressing anything pressable (whatever shows the hand pointer; not text
  fields, turned-off buttons, drags, long holds or right clicks) sounds by what it is: a button a soft tick, a
  switch or tick box a latch up (on) or down (off), and so does a setting row read out with its switch; a tab, menu
  or list row, chip or radio a soft pop. Waiting for data more than 0.15 s (`LoadingSound`: every AsyncValueView
  while it loads, HealthProLoader, LoadingSkeleton, the splash's bar as the app starts): a soft rising breath for a
  first load, a soft swish when data already showing loads again as they asked (pull to refresh, Try again, a key
  or touch in the 2 s before; not a reload nobody asked for, nor one just after a save, check-in or sale); then a
  bubble when the last wait on the page ends (one pair for the whole page; a quick load is silent; "Could not load
  this" has the error sound instead). On the website a reload is heard where the browser lets a page sound before a
  touch (the installed app, a site used a lot, Firefox says); elsewhere sound starts at the first touch. A
  chime when a bar says it worked and a low two-note one when it says it didn't (`feedbackBar`), a bell climbing /
  a low "uh-uh" at Check-in for let in / refused, coins for a counter sale, a "ding-dong" for a new notification
  (the bell, and a push while the app is open; not for the ones there when it opens). On until they turn **Sounds** off (Account → Preferences), at the
  volume of the slider under it (10–100%, a chime plays at the new level when let go; greyed while off; a slider
  makes no tap); both kept on the device (`ui_sounds`, `ui_sounds_volume`). Our own sounds, no licence. Quiet on a silent phone, mixed with their music. The
  website starts sound on their first touch (browsers ask for one). Check: tap a button → tick; a switch → latch; a tab → pop;
  open a page that loads → breath, then bubble; pull to refresh → swish, then bubble; save → chime; volume to 10% → quieter after a reload; Sounds off
  → silence after a reload.

### 7.3 Member

- **My dashboard** (`/my-qr`, not in the menu; members now start on My services): My roles (beyond member), Latest updates, My services (each place, package, days left, visits in last 7 days, requests; a new account with
  nothing yet sees only **Get started**, no row of zeros: Member → Find a place to join, Trainer → Make my trainer
  profile until they have one, Organisation → Register my organisation until they work at one), what needs attention
  (package ended or ending within a week, payment waiting or not found). The QR code and their details are on
  their profile, not here.
- **Profile** (`/account`): their details, then their personal QR code (Enlarge, Copy, Share, Save picture) and how
  it works. **Get a new QR code** stops the old one at every gym. **Review Health Pro** (members only: a package at a place now or before): stars and 10 to 500
  characters; it waits for the Health Pro team, then shows on the Welcome page as their first name and initial, or is
  hidden; change it (it waits again) or delete it.
- **Join a place**: scan its QR code or open its page → Ask to join, with a package and a note. Told when added or
  declined. Requests close by themselves after 30 days. If the desk registered you with the same email, your account
  picks up that membership once the email is confirmed.
- **My services** (`/gyms/my`): a card for every place joined (type icon and colour, package standing); tap one for
  the full place beside your membership (package, days left, member code, trainer). Paused: "Paused until …".
  On My dashboard the four numbers open their details: My services (each place and where it stands, requests to join,
  declined ones), Active packages (what's left of each), Days left (the package that ends first, what you paid for it;
  Renew), Visits in 7 days (day by day, by place, every visit). A place's row opens it.
- **Pay online**: package and months → scan the gym's bank QR → pay → enter the journal number (JRN). The gym confirms
  (package starts) or marks Not found. Check: one payment waits at a time; a JRN is refused a second time at a gym.
- **Receipts**: last 10, to print or share.
- **Classes**: book up to two weeks ahead, before it starts; cancel your own before it starts. Members-only classes
  need a package covering that day and no pause. Email + notification on booking, changes and cancellation by the gym.
  Check: full class can't be booked; a cancelled date shows Cancelled.
- **My trainer**: choose one per gym (old and new trainer told); review a trainer once they have trained you.
- **Progress, goals, plans**: log weight and measurements; My progress (weight, change, BMI band, chart); goal
  (target weight and date, activity level → daily calories and protein); My plans from the trainer or gym; a reminder
  after 30 days without logging.
- **Notifications received**: join answered, payment confirmed/not found, package ending, pause/resume, removed from a
  gym, class bookings and changes, plans, trainer changes, birthday wish.

### 7.4 Trainer (account)

- **Trainer profile** (Me → Trainer profile): display name, what you do, about, specialties, years, photo,
  certificates (a photo each).
- **Train at a place** (any type): on its page, Apply as a trainer (sign in or sign up first); it verifies or
  declines with a note. One gym declining doesn't affect others. You or the gym can make you inactive there; the gym
  can reactivate.
- **My week**: days and times at each gym, no overlaps across gyms. Check: a gym sees your other times only as
  "Not available", never the other gym's name.
- **Attendance**: the desk scans your QR or taps Mark arrived; one record per gym per day ("Already marked today").
  You see all gyms; each gym sees only its own.
- **My training**: the four numbers open their details: Active services (where you train, your times and members
  there; waiting and not active), Attendance days (the last 30 days, how often you came for each weekly time, every
  arrival), Current members (each one, since when, by place), Pending requests (waiting, and not verified with the note).
- **My members**: each member you train (package, latest weight, plans), searched by name, member code or phone; record measurements, set goals, give workout
  or diet plans (shared food list), start from or save gym templates, **Draft with AI** (10 a day). Told about new
  members, trainer changes, and a member's weight not moving toward the goal for 3 weeks.

### 7.5 Front desk (`staff`)

- **Dashboard** (the owner's desk, the same for every organisation type): the greeting, the place and whether it's
  verified; **shortcut tiles** with 3D pictures, as the role allows (New sale, Check in, Register member, Packages,
  Income, Reports; one row on a computer, 3 or 4 to a row on a phone); **Needs your attention**, each a tap from its
  page (being verified, packages ending in 3 days, requests to join, payments to confirm, enquiries due, members with
  no package; "You're all caught up" when none; a new service's checklist instead); a deep band with the money for
  those with `venue.income` (sales today "vs yesterday", the last 7 days, this month "vs last month" (same days), a
  week of bars with their amounts, this month by source: memberships and the counter, and by payment method; each
  figure opens its span, today, the 7 days or the month: the total against before, the days as bars, by source, how
  people paid and every payment, a membership one opening its receipt), then
  four tiles (Active, Check-ins, Joined, Ending: the names the Members and Check-in pages use), each opening its details
  (where members stand and every active one; 7 days of check-ins, today by hour, most visits; 6 months of joins and
  who joined; ending day by day and who to remind, with WhatsApp); or for the desk the day at the
  door (check-ins today, active, ending this week, new this month; each opens the same details as those tiles);
  **Members**: lists Ending soon (30 days), Ended, Joined (this month), All, found by name, phone or member code, each
  row to the member's page (renew there) with a WhatsApp renewal reminder; Membership health (paid up, ending this
  week, ended, no package); packages sold this month (takings only with `venue.income`); check-ins over the week;
  birthdays in the next 7 days (WhatsApp wish on the day); Latest sales (memberships and the counter, refunds struck
  through; `venue.income`); Recent activity. Counter sales count only when Sales & counter is on. Members are counted as the Members page lists them, by registration (also
  in Reports and Ask AI); a package left on an account alone (never moved into the register) isn't counted.
- **Counter** (`sales.counter`): open their cash drawer with the cash counted in it, ring up items from the price list
  (or something not on it), a discount, the customer (a member from a dropdown, or a walk-in's name and phone), how
  they paid, then **Charge**: a numbered receipt to print or send on WhatsApp. Close the cash drawer with
  the cash counted: matches, short or over. Their own sales and cash drawers only.
- **Check-in**: camera, USB scanner or the 6-character member code. Checked in (a `SuccessBurst` on its line): photo,
  days left, medical notes. Not
  checked in: the reason and a Renew button. Paused members refused. Not a member here yet: **Add to this gym**. A
  verified trainer's QR records **Trainer arrived**. Today's check-ins are listed by the hour, latest first. The two numbers (Check-ins, Members) open their details: Check-ins today (hour by hour,
  anyone scanned more than once, every check-in) and Members today (whose package ends within 7 days, to remind while
  they're here; the packages they're on; everyone, each opening their page). Check: an ended package is refused; one
  ending today is let in; a waiting online payment shows here.
- **Register member**: name, phone, email, dzongkhag/gewog/village, occupation, emergency contact, blood group, date
  of birth, date of joining, medical issues; photo (webcam/camera, Retake, Upload); package, months (1–24), amount
  paid, offer or lower price with a reason. Expiry computed. After saving (the tick bursts in on their photo): QR card
  (Download, Share, WhatsApp) and receipt. Check: joining 8 Nov 2026 for 3 months expires 8 Feb 2027.
- **Members**: figure cards (Active, Ending in the next 7 days, Ended, Joined this month) that open the Dashboard's details, counted the same way;
  search, status filters with counts, sort, table or cards, Export to Excel; "Ending in 7 days" and
  "Ended" lists with WhatsApp reminders ("Reminded yesterday" for a week). Each row with a paid package has its
  invoice (the receipt opens, Send invoice on WhatsApp). On a page 960 px wide or more a member opens in a panel beside the list (2 Jan 2027): standing and
  what they owe, days left, paid until, visits, package, medical issues, Call `C`, WhatsApp `W`, Pause `P`, Receivable report `B`, Edit details `E`, Renew `R`,
  packages (each opens its receipt) and details; Full page `O` opens the member's page, which has the rest (card, trainer, progress, plans, history, Delete).
- **A member's page** (its top `MemberHero`, 22 Dec 2026): their photo in a ring of their standing's colour, name, member
  code and standing chips, Call / WhatsApp / Edit details / Delete member, a ring of the days their package has left
  (its share of the paid stretch; or paused, starts soon, ended, no package), and visits in the last 30 days, the last
  visit and paid until, on a faint wash of that colour. Each of the three figures opens its details: Visits (the last
  12 weeks, the days and times they come, every visit), Last visit (how long ago, the usual and longest gaps, the
  latest days; Open Check-in), Paid until (what they paid and the discounts, every package with its receipt, pauses;
  Renew or Sell a package). Then: edit, New card, receipts, history, progress and plans, assign trainer, birthday wish, Renew,
  Pause / Resume / Take back, Delete member. Each paid package: its receipt, and **Send invoice on WhatsApp** in one
  tap (the package invoice, paid, as a message to the member's phone).
- **Requests**: Join requests (Add = filled form, saving approves; Decline with a note), Payments to confirm (Confirm or
  Not found; a confirmed one says so in the middle of the screen, `showSuccessMoment`), Enquiries & trials.
- **Classes**: who's booked each day; book members in, take them out (not after the class), register a newcomer.
  Registered: the four numbers open their details: Places booked (by class, by weekday, members' and non-members',
  who books the most), People (members or not, new ones month by month, everyone), Members (the classes they book,
  each opening their page for who has Members) and Non-members (the classes they book, each opening Register for who
  registers). Check: a member's row opens their page; a non-member's opens Register with their name and phone.
- **Trainers**: verify or don't (with a note); times here, days here in the last 30, recent arrivals, Mark arrived,
  make inactive. A trainer's three numbers open their details: Days attended (the last 30 days, each weekly time and how
  often they came for it, every arrival), Members (their members here now, read from `trainer_links`; each opens the
  member's page for who has Members), Today (arrived or not, their times today, this week day by day).
- **Service QR code**: print it; scanning opens the place's page to Ask to join.
- **Reports & analytics**: new members, visits by day and hour, renewal rate, package mix, most regular members, a
  summary; Export to Excel. Each card at the top opens its details for the period: Joined (week by week, the
  packages they took first, everyone who joined), Check-ins (busiest days and hours, how often members came, the most
  regular, the latest), Renewal rate (package by package, who renewed and who didn't), Revenue (what it paid for, how
  it was paid, who paid most, every payment; Open Income) or, for those who don't see income, Ending (the next 7 days).
- **Ask AI**: charts, lists or a link to the page; no money answers for the desk; 25 questions a day.

### 7.6 Manager

Everything the desk does, plus: **Memberships & packages** (make and price packages; members on each, times sold;
each card opens its details: On sale (on sale and hidden, each opening to edit), Members on a package (by package,
whose ends this week, everyone covered today), Best seller (every package by times sold, its year month by month, its
latest sales; Edit), Package sales (month by month, by package, discounts given, the latest sales); a member opens their
page for who has Members),
**Offers & discounts**, **Class timetable** (weekly classes and one-date changes), **Payments & income** (12 months, by
method, every receipt, Excel; with Sales & counter on, counter sales too: Together in one book, or Memberships and
Counter sales each on its own, the owner's choice kept for the organisation; each card opens its details: Received
(over the period, where from, what it paid for, how, who paid most, every payment), Payments (by size, day of the
week, the largest, credit still owed), by month Month before (side by side, by the same day, Show that month) and
This year so far (each month opens it), by day or dates Bank transfer and Cash received (each one, Show only);
a payment opens its receipt), **Expenses & profit** (Excel), **Service settings**,
**Membership settings** (bank payment QR, reminder days, who answers join requests), **Activity log**, and money
answers in Ask AI. In **Sales & counter**: the Sales overview (takings by day against the period before, best
sellers, how people paid, who is at the counter now, latest sales; each of its four cards opens its details: Takings
(how it adds up, day by day, how paid, who sold), Sales (by weekday and hour, every sale up to 200), Average sale
(sale sizes, by method and seller, the largest), Discounts given (who gave them, every discounted sale)), the Price
list, every sale (void with a reason)
and every cash drawer (close one left open; short and over totals).

**App access** (add staff, make their account) needs `venue.staff` and **Roles & permissions** needs `venue.roles`. The
seeded Manager role has neither (only the Owner does), although the old features doc listed it for managers. An
organisation can give them to its managers under Roles & permissions.

### 7.7 Owner

Everything, always, plus: **Set up your service / Register another** (choose the type first, then the form, which
suggests that type's facilities, and ends with **Your Health Pro plan**: one of the plans shown on the Welcome page,
required while any show; a Welcome page plan card's button comes with its plan chosen; "Being verified" until
approved; a getting-started checklist on the new dashboard) and **Roles & permissions** for the organisation.
**Plan & billing** (`/manage/:id/plan`; gym menu → Team & settings, or Manage): the plan card (its price, where it
stands: Paid up, Ends soon, Lapsed, Not paid yet, Free, No plan; billing cycle, paid until, customer since; a bar of
the paid stretch with the days left; Contact the team by email); **Amount due** (the open total, by when, View
invoice, how to pay); **Billing history** (a table on a wide screen: invoice, period, issued, due, amount, status, PDF
and WhatsApp on the row; rows on a phone). An invoice opens as paper (`org_plans/invoice_view.dart`), as a receipt
does: Print (this device's receipt printer: an A4 invoice on a normal printer, the till layout on a roll), Download
PDF (Share PDF on a phone) and Share on WhatsApp (the invoice as a message, to a chat they pick). With no plan yet (an organisation from before plans), the owner
chooses one there, once; after that only the team changes it. Owners are told (bell, push and email): their plan when
the team sets it, each invoice sent or cancelled, each payment received (and until when they're paid), 14, 7, 3 and 1
days before the plan runs out, the day it does, a week after, and the day after an invoice was due unpaid.
**Register your services** (top of My services, for whoever may edit a branch, `venue.edit`; `RegisterServicesCard`):
choose a group (dropdown), then the place (their branch, with its town; no choice with one), then tick the services
it provides from that group and Save services (`set_venue_services`). Below, what each branch offers, by group (tap a
group to change it). A service that isn't listed is asked of the team, who add it (4). An owner's menu has no
Services (Find services) and their My services doesn't show how to join a gym.
Check: nobody can give a permission they don't have; a gym always keeps an owner; only owners see Plan & billing;
desk staff can't tick a branch's services.
**Office** (side menu → Office; 8.15): Bank book, Bank reconciliation, Attendance, Payroll, Staff list, Asset register, Purchases and Asset reports,
for the whole organisation. The owner can give any of its four rights to a manager under Roles & permissions.
Check: the desk sees no Office; a manager with only Attendance sees no pay.

**Problem reports** (Daily operations; 8.16): print the report QR code, put it on the wall, and see what people report.
Check: a manager and the desk don't see it until the owner gives their role Problem reports.

### 7.8 Health Pro admin (menu → Administration)

Admin home, Overview and Modules (each module and its numbers; each number on a service card opens the same details
as its page: the gym's Active members, Check-ins and Ending this week as on its Dashboard and Received this month as on
Income; Office's In the bank and Working here; Sales' Sales and Takings for today); **Users** (new user, team roles, turn off);
**Roles & permissions** (Health Pro-wide and "Whose roles"); **Organisations to verify**; **Master data**, a tab each for
**Places** (dzongkhags, gewogs, villages), **Service types**, **Services offered**, **Organisations** (service type
required; move venues) and **Organisation plans**, each tab shown only with its permission; **Services on/off**; **App errors** (page, count, last seen);
**Health Pro reviews** (members' reviews of Health Pro, waiting first, with who wrote them: Show on welcome page or
Hide; the "(Test)" samples say "sample, no member"). Everyone with `reviews.manage` is notified (bell and push, opens
this page) of a new review, or a change to one already shown or hidden; not again while it still waits.
**Services offered** (Master data tab, `masters.manage`, `/admin/services-offered`): **Groups and services** (each group
as a card with its services and how many places offer each; add, rename, describe, order, turn off; delete only what
no place ticks) and **Who offers what** (every branch's ticks: service, group, branch, organisation, town, "Being
verified" until approved; a dzongkhag filter; `service_providers`).
**Organisation plans** (Master data tab, `plans.manage`): the Welcome page's section for organisations. The section (show it or not,
eyebrow, heading and the words of it in colour, line, button or none) and the plans in order (up/down arrows: the
card glides over its neighbour, which takes its place, the rest stay still, and the order saves behind them; if it can't be saved they go back), each
with name, who it's for, icon (or by its place), badge, price (amount and how often, Free, or Ask us), a price it was,
a note, up to 10 points included and 10 not, its button's words and where it goes, stands out (one at most), and on
the welcome page or hidden. Up to 4 show at once; nothing is billed in the app. It starts with three plans (added only
when there are none): Starter (Free while we launch), Growth (Nu. 1,500 a month, was Nu. 2,000, first month free, Most
popular, stands out) and Multi-branch (Ask us, Talk to us emails healthprobhutan@gmail.com).
**Subscription income** (`revenue.view`; recording `revenue.record`): what organisations paid Health Pro for their
plans (each month, 3 months, 6 months, year, or once), so Innovates and the developer see the same figures. The app
takes no money: the team records what came in (organisation, plan or a deal of its own, amount, paid on, the period it
covers, which starts where the organisation is paid until, mBoB/cash/bank/other, reference, note). The database splits
each payment when recorded, 80% Innovates and 20% the developer, to the chetrum, and keeps the split (and its percent)
on it. Payments are numbered HP-0001, 2, 3... without gaps; nothing is changed or deleted (not even by hand in the
database): a wrong one is voided with a reason and stays in the list, struck through and not counted. Everyone with
`revenue.view` is told (bell and push) of each payment recorded or voided, never the one who did it. The page: a
period (Month, Year, 12M, All) and an organisation to show alone; totals (received, Innovates 80%, developer 20%,
organisations paid); income by month (12 months); the split; by organisation (payments, shares, paid until, and now:
Paid up, Ends soon (14 days), Lapsed, Paid once, Not paid yet; tap one to show only it); by month; every payment (tap
for its details and Void). Export to Excel gives every payment in the period, voided ones marked. Each total opens
its details: Received (month by month, how it was paid, for which plan, every payment), Innovates' and the developer's
share (month by month, from which organisation, each payment's share), Organisations paid (how they stand today; each
one shows only it on the page) or, with one shown, Paid until (its payments and the periods they cover).
**Plans & invoices** (`/admin/billing`, `revenue.view`; changes `revenue.record`): every organisation with its plan
(a plan, or a deal of its own; price, Free, or to agree; since; free until), until when it's paid (the latest end of
what it paid for, voided payments aside, or its free time) and where it stands; Needs attention (ending within 14
days, lapsed, not paid yet, or owing), All, On a plan, No plan; totals; every invoice. Each total opens its details: On a plan (by
plan, how they stand, each one), Ending soon (the soonest first), Lapsed or not paid (each, with what's owed), Open
invoices (who owes it, overdue first); an organisation's row opens it, an invoice's the invoice, and the filter the
card used to set is the details' footer button. An organisation: Set/Change plan
(or take it off its plan), New invoice, its invoices. **Invoices** are numbered INV-0001, 2, 3... without gaps; a new
one fills in the plan, price, the next stretch from where it's paid until, the day it's due (Invoice details' days to
pay), and who it's for (its first owner, their email, its first place's phone); one invoice per stretch. Send (or
Make and send) tells the owners (bell, push) and emails them and the invoice's own address; Download PDF gives a
one-page invoice to send by hand; View & print opens it as paper to print; WhatsApp sends it to the invoice's phone; Record payment records the payment against it (at least its amount) and it is paid;
voiding that payment opens it again; Void (with a reason; not a paid one) tells owners who were sent it. Never changed
or deleted. **Invoice details**: name, address, email, phone, TPN, how to pay, a note at the foot, days to pay. The
team (`revenue.view`) is told when an organisation chooses a plan, when one's plan is set, 14 days before a plan runs
out, the day it does, a week after, and the day after an invoice was due unpaid. **Organisations**: New organisation
offers the plan it goes on (with `revenue.record`); each organisation shows its plan, with Set plan.
Check: only a super admin makes another super admin; nobody removes their own super admin.
Check: a payment's shares always add up to its amount; a voided payment is in no total.
Check: an invoice keeps its number and amount for ever; a paid invoice can't be voided; reminders are sent once.
Check: Master data shows only the tabs the person may open; with one, no tabs; Organisations and Organisation plans
are not menu entries of their own.

### 7.9 Turning the gym module on

It starts off (`app_modules.is_enabled = false`). While off, only super admins and `modules.manage` holders see its
pages (others are sent home), so it can be tested in production. Register a place, add packages, verify it, pilot,
then Admin → Modules → on.

---

## 8. Business rules

All dates are Bhutan dates (Asia/Thimphu), both ends included.

### 8.1 Packages and expiry
- **Expiry is the same date N months later** (8 Nov + 3 months = 8 Feb). The member can still come in on the last
  day. Months: 1 to 24. Never typed by staff.
- Keep the Dart `packageEnd` / `renewalStart` (`registered_member.dart`) **in step** with SQL `gym_add_membership` /
  `gym_renew_member`.
- **Renew** starts on the day the current package ends (dates don't drift: 8 Feb, 8 May, 8 Aug), or today if it has
  already ended. The receipt opens straight after.
- The daily job ends packages past their date.
- **One package list per organisation:** a branch sells any of them; a sale or renewal at a branch is that branch's
  payment (`gym_renew_member(..., at_venue)`), while the package stays on the member's home branch.
- Old account-based memberships (`gym_subscriptions.member_id`) still work underneath; migration 20261118000015 moved
  them into the desk register (`gym_register_account_members()`).

### 8.2 Pause
- 1 to 180 days, from today or later, with a reason (travel, illness, injury). Needs `gym.payments`.
- The running package (and any renewal after it) ends that many days later; nothing paid for is lost.
- One pause at a time. Check-in refuses a paused member ("…'s membership is paused until …").
- **Resume** early gives unused days back; **Take back** undoes a pause that hasn't started. Members with an account
  are told both times.

### 8.3 Delete member
- Needs `gym.register`; if a membership is still running, paused or to come, also `gym.payments`, a red warning
  ("still active until …, N days left") and a tick before **Delete anyway** (the database refuses it unconfirmed).
- An online payment waiting must be confirmed or rejected first.
- Removes them from the organisation (every branch) with everything there (packages, visits, pause, trainer,
  progress, plans, goals, class bookings, follow-ups). Their account and other organisations stay; payments stay in income and receipts; the activity log
  keeps the name. A person with no account and no other gym is forgotten, and their photo file removed.

### 8.4 Check-in and QR codes
- Recorded at the branch they came to, only if a package in that organisation covers today and the member isn't
  paused. Any branch of the organisation checks them in.
- Any QR works at the desk: the personal one (`healthpro:member:<token>`), an old gym card
  (`sportshub:gym-member:<token>`) or an old account code (`sportshub:member:<account id>`). **Never rename the
  `sportshub:` prefixes**: cards are printed.
- Or type the 6-character member code (USB scanners type into the same box).
- Cards hold only the token: no phone, birthday or medical notes. New card / Get a new QR code stops the old one.
- At an organisation where the person isn't a member: Not a member here yet → Add to this gym (form filled from their last gym
  or account, `gym_person_details`); the photo is taken again (each gym's photos are private).
- Trainers: one attendance record per gym per Bhutan day.

### 8.5 Join requests
- From the place's page (or its QR with `?join=1`): package and a note (`gym_request_to_join`).
- Who answers is a Membership setting: the front desk (anyone with `gym.register`) or **only those who approve join
  requests** (`gym.register` and `gym.approve_joins`; Owner and Manager to start with, any role can be given it). Then
  the others aren't told, don't see the menu entry, and a trigger on `gym_join_requests` refuses their answers.
- Add (filled form; saving approves) or Decline with a note. The member is told either way. Unanswered requests close
  after 30 days.

### 8.6 Payments
- **At the desk:** cash, bank transfer, other, **Credit** or **Split payment**, recorded with the sale (`gym.payments`).
  mBoB is no longer offered (31 Dec 2026): it is a bank transfer. Payments recorded by it before keep `method = 'mbob'`
  in the database and read as Bank transfer in the app.
- **Split payment** (migrations 20261231000001 and 20261231000003): how much by each method, cash, bank transfer and
  other. The parts can be the whole amount (Nu. 1,500: 100 by bank, 1,400 in cash; nothing on credit, no date asked), or
  less, with what is left on credit (Nu. 15,000: 10,000 now, 5,000 later). "The rest" fills in what is left. Each part is
  a payment with its own receipt number; each receipt shows the package total and the other parts. The app sends
  `method: 'split'` with `credit: {paid: [{method, amount, reference}], due_on}`; `payment_terms` checks it. `split` is
  never stored as a method. The same form (`SplitPaymentFields`, core) is used for packages, counter sales, expenses and
  assets. Check: parts over the total are refused; the drawer counts only the cash part.
- **Due date:** every new credit (all of it, or a split's rest) needs the day it is to be paid by (`payments.due_on`,
  today to two years on; `credit_terms` checks it). Lists say "Credit · due 15 Jan", then "overdue 15 Jan". Credits from
  before have no date and read "owed".
- **Receivables** (Money → Receivables; `venue.income`; `gym_receivables`, migration 20261231000002): every client who
  took a package or counter sale on credit, at the organisation's branches whose income they see: paid back, next due,
  overdue, outstanding. Filter by All, Owing, Overdue, Settled, by the day sold (Today, 7D, Month, Year, All, or dates),
  by name or mobile; Export to Excel. A client opens their own **receivable report** (also a button on the member's
  page): each credit, its due date, what is paid; Mark as paid, Excel, Print (website), WhatsApp. A member's packages
  and counter sales are one client; a walk-in is told by phone, else by name. There are no credit limits.
  Each credit prints a voucher (website): a receivable voucher while owed, a receipt voucher once paid.
  **By client** or **Every credit** (a line each). A credit opens **all its details** (migration 20261231000006): who, what
  (items, package days, asset), full price, discount, what was paid at the time and how, due date and days late, and once
  paid the day, method, reference, bank account and who marked it. Excel has a column for each. The four figures open
  theirs: how late it is, by client, every credit. The Dashboard has a To receive and to pay card; a member's page says
  what they owe (`venue.income`).
- **Payables** (Money → Payables; `venue.income`; `gym_payables`, migration 20261231000004): the same report for what
  the organisation owes: expenses, assets bought and repairs taken on credit or split, by supplier (told apart by name).
  Mark as paid (`settle_expense_credit`) says how it was paid. Prints a payable voucher while owed, a payment voucher
  once paid.
- **Receivables and payables by bank account** (migration 20261231000007): shown **together** (the default) or
  **separately**, a list and a total for each account. Set per organisation in Admin → Organisations → the organisation
  (`organisations.manage`), or with Bank accounts on either report (`office.bank`): `organisation_credit_settings`. It also
  says which account counter sales, memberships and expenses use; bank transfers from then on go into that account in the
  bank book too (none chosen: the account that takes the transfers). A payable can have its own account: in the expense
  form, or Change account in its details (`credit_set_account`). A credit paid by bank is in the account it went through.
  Check: money already in the bank book doesn't move; an account of another organisation is refused.
- **Credit** (pay later; migration 20261213000001): a package (new, added or renewed) or a counter sale can be taken on
  credit. It is recorded and numbered like any payment (`payments.method = 'credit'`) and counted in income, but shows
  as **owed** (Payments & income: "Credit · due 15 Jan", the owed total under How they paid) until someone opens its receipt
  and taps **Mark as paid** (`settle_credit`: how much and how they paid, `gym.payments`, or
  `sales.counter`/`sales.manage` for a sale). The receipt then reads "Credit paid: date, by method (reference)". The
  member is told of a package on credit and of the payment. Check: a credit can be marked paid once; a voided or
  refunded one can't; the audit log shows both steps.
- **Part of a credit paid** (migrations 20261231000016 and 20261231000017): Mark as paid, and Pay supplier on a purchase, start at all that is
  owed; the amount can be less (Half, or typed), as many times as it takes. Each part is a paid credit of its own
  (`part_of`; `part_paid` on the one it came off) with its receipt or voucher number, method, reference and bank account;
  the rest stays owed, due the same day unless staff choose a new one there (today to two years on; the activity log says
  so for packages and expenses). Receivables and Payables have a line for each part and one for the rest, which add
  up to the sale; a counter sale's receipt lists them (`sales.credit_parts`), and cash goes into the drawer that took it.
  Check: more than is owed is refused; voiding the sale or removing the expense takes every part.
- **Online (member):** package + months → bank QR → JRN (`gym_claim_payment`). One claim waits at a time; a JRN pays
  once per gym (nor one the desk already recorded). Staff with `gym.payments` are told; **Confirm** starts the
  package like a desk renewal and records a bank payment with the JRN; **Not found** needs a note. An ended package
  can't check in until a payment is confirmed. Online payments get no discounts.
- **Receipts:** every payment gets the next number of the branch that took it (1, 2, 3… per branch, `payments.receipt_no`,
  `venue_receipt_counters`). Print (this device's receipt printer), Save picture, Share, Send invoice on WhatsApp
  (`gym_payment_receipt`; a package's message reads "Package invoice No. 000012", Status: Paid).
- **Receipt printer** (each device's own, kept on it: `receiptPrinterProvider`, `widgets/receipt_printer.dart`): Normal
  printer (a page, the default), Thermal 58 mm or Thermal 80 mm. Every receipt prints as a till receipt (`receiptHtml`,
  `utils/receipt_print.dart`): the place and contact, its title (SALES RECEIPT, PACKAGE INVOICE), Receipt No., Date and
  details, an item table (Qty, Rate, Amount; on 58 mm the rate goes under the name), sums, the total between double
  rules, the payment, a thank-you. A thermal receipt is black only, in fixed type sizes (8.5 pt on 58 mm, 10 pt on
  80 mm), at the roll's print width (48 or 72 mm), on a page as wide as the roll and as long as the receipt (measured
  before the print window opens), so no blank paper feeds. It goes through the browser's print window: the printer is
  connected to the device (USB or Bluetooth) with its driver; in the print window choose it, Margins None, no headers.
  Chosen from the gear beside every Print, or the Counter's cash drawer menu → Receipt printer; Print a test. Website
  only (the phone apps share the picture). The print window waits for the page (and its logo) to load, then prints.
- **Health Pro's logo heads every bill**: receipts (gym, Sales & counter, the customer's bill), invoices on screen,
  printed (page and roll; in greys on a roll) and in the PDF. Always the app's own picture (`HealthProLogo`); printed
  pages get it inside the page (`PrintLogo`, `widgets/print_logo.dart`, read as a receipt shows).
- **Invoices look like receipts**: on screen (the team's details and View & print, the owner's paper), the A4 page and
  the PDF all use one layout: the logo with the status (Open, Overdue, Paid, Voided) beside it, `INVOICE INV-0001` and its
  date in a ruled bar, a line each, the amount under a heavy rule, how to pay while open. The lines and colours come from
  `invoicePaperLines` (`org_plans/invoice_print.dart`), so the three can't drift apart.
- **Offers & discounts** (`gym.plans`): percentage or amount off (e.g. Student 10%, Couple Nu. 500). The desk picks an
  offer or takes less **with a reason**. Every sale keeps its full price (`gym_subscriptions.list_price`, from
  `gym_package_price`) and the discount; receipts show both; the month's discounts are listed and those without a
  reason flagged.
- **Direct and indirect** (Expenses & profit; `ExpenseCategory.kind`): direct is Salaries, Equipment, Repairs &
  maintenance and Supplies; indirect is Rent, Electricity/water/internet, Marketing, Bank charges, Fees, Other and
  **Depreciation** (one line a month from the assets' rates, 8.15; it opens on each asset). The list, what it went on, the
  Expenses and Profit details (with what's left after direct expenses) and the Excel follow the two. Assets bought with a
  rate show apart, not counted. A band under the cards says how much of the expenses took no money out (depreciation, cost
  of stock), and **How it is counted** explains it all in plain words. A depreciation opens on its total, what it means and
  each asset, the largest first, ten at a time. Check: a treadmill of Nu. 120,000 at 10% adds Nu. 1,000 a month, not Nu. 120,000 at once.
- **Expenses & profit** (`venue.income`): rent, salaries, equipment, repairs, utilities, supplies, marketing, bank
  charges, fees & subscriptions, other; money in, out and profit by month, last 12 months. Each of the three cards
  opens its details: Payments in (where from, how paid, every payment), Expenses (by category, how paid, every
  expense, which opens to change it), Profit (how it adds up, the 12 months as bars, best month). Payments in are the
  branch's memberships and, when Sales & counter is on, its counter sales (voided ones left out). **Every bit of money out is
  in it** (20261228000001), not only what is typed: salaries and what payslips withhold (Payroll), bank charges and
  other money out that was spending (Bank book), assets bought and their maintenance (Assets), and the Health Pro plan
  (paid to Health Pro, recorded by the team). Each such line says where it came from (`gym_expenses.source`); lines
  from Payroll, the bank book and Health Pro open read-only and change only there (`gym_save_expense`/
  `gym_delete_expense` refuse them). Money of the whole organisation (bank book, Health Pro) goes into the **main
  branch**'s Expenses: the first branch that runs the membership module (`organisation_main_branch`). An expense can be
  on **Credit** (who it is owed to and a due date are needed) or a **Split payment** (8.6): a line per method and one for
  what is left, sharing `split_id`; removing one removes them all. It counts as spent on the day it was bought, and is
  a payable until paid. Every expense has a **voucher number** per branch (`voucher_no`, never reused) and prints its
  voucher. Payroll, bank book and Health Pro lines are paid in full, never on credit. **Stock** isn't an expense when it is
  bought but when it is sold, used or lost: one line a month, Cost of goods sold & used (direct, no money out), opens on
  each item (`gym_stock_costs`); the purchase shows under Assets and stock bought, outside the profit. Check: a
  locked line can't be changed or removed in Expenses; nothing is counted twice in the bank book.

### 8.7 Enquiries and trials
- Walk-ins and calls (`gym_enquiries`, `gym_save_enquiry`, `gym.register`): how they heard, what they want, an
  optional **free trial (first day, 1 to 30 days)**, a follow-up day and notes. A trial is part of the enquiry, not a
  package.
- The menu counts follow-ups due today or missed, and trials that have ended.
- Register fills in name and phone; registering anyone with that phone marks the enquiry joined.

### 8.8 Classes
- Weekly timetable (`gym_classes`, `gym_save_class`, set by `gym.plans`): day, time, length, trainer, places, open
  to everyone or members only. Public to read.
- Booking (`gym_book_class`): up to two weeks ahead, before it starts, never over the places (counted under a lock).
  Members-only needs a package covering that day and no pause.
- Desk books people in and takes them out (`gym_cancel_class_booking`), not once a class is over. Members cancel their
  own before it starts (no notice sent).
- Removing a class or moving its day cancels bookings to come and tells those booked.
- **One date only** (`gym_class_days`, read through `gym_class_on`): change time, length, trainer or places (never
  below those booked) or cancel that date, with a note; Back to the timetable undoes it. Editing the class changes
  every week but not a date changed on its own. Booking a cancelled date is refused.
- Everyone booked on a day to come is emailed and notified of any change, and when the gym cancels their place.

### 8.9 Trainers
- Profile is public once any gym verifies them. Each gym verifies separately (`gym_trainers`, `gym_decide_trainer`).
- Inactive at a gym: public listing, schedule and active member links there are removed; gym, trainer and members
  told.
- Weekly slots (`trainer_slots`) never overlap across gyms; other gyms see only "Not available".
- Member ↔ trainer links (`trainer_links`, with history): chosen by the member or assigned by the desk; old and new
  trainer told.
- Reviews (`trainer_reviews`) only by members who have had them as trainer; no replies.

### 8.10 Coaching and nutrition (built, inside the gym module)
- Measurements (`gym_body_measurements`): weight, height, body fat, chest, waist, hips, arm, thigh. Recorded by staff
  who see members, the member's trainer, or the member (only their own). BMI from latest height (WHO bands).
- Goals (`gym_member_goals`): target weight and date, activity level → daily calories and protein.
- Plans (`gym_member_plans`): workout or diet, written for one member; old ones are put away, not lost. Gym templates
  (`gym_plan_templates`). Diet plans use the shared food list (`diet_foods`).
- **Draft with AI** (`draft-plan`): uses only numbers and goal (never name, phone, medical notes), fills the form for
  the coach to check; 10 drafts a day per person.

### 8.11 Reminders, wishes and nudges (pg_cron, Bhutan time)

| Time | Function | Does |
|---|---|---|
| 00:05 (`5 18 * * *` UTC) | `gym_daily_maintenance()` | ends packages past their date; package-ending reminders on the gym's reminder days (1, 3, 7, 14, 30; default 3) and on the last day; closes requests left 30 days |
| 08:05 (`5 2 * * *` UTC) | `gym_birthday_wishes()` | birthday wish to members with the app and a running package, once a year (29 Feb → 28 Feb) |
| 08:15 (`15 2 * * *` UTC) | `gym_coaching_nudges()` | remind to log weight after 30 days (once per 30); tell the trainer when weight hasn't moved toward the goal for 3 weeks (once per 21) |
| 08:30 (`30 2 * * *` UTC) | `organisation_plan_reminders()` | paid plans running out: owners 14, 7, 3, 1 days before, the day, a week after; the team 14 days before, the day, a week after; both the day after an invoice was due unpaid. Once each (`private.organisation_plan_reminders`) |

Members are told only if they have an account. WhatsApp reminders and wishes from the desk are free, open WhatsApp on
the desk's phone, and are noted (`gym_note_message`, `gym_member_messages`).

### 8.12 Activity log
- `gym_audit_log`, written by triggers: register, edit, new card, sell, renew, payments (JRN, receipt), online payment
  answers, pause/resume/cancel, price changes, discounts (with reason or "no reason given"), staff added, expenses.
- One action = one line. Nobody can change or delete it, the owner included. The daily job's changes aren't in it.
- Filter by kind, person or name; a member's page shows their own history.

### 8.13 Suppliers (test integration removed)
- The connected-supplier page (a test API), its Edge Function, table and right (`gym.inventory`) were **removed** on
  31 Dec 2026 (migration 20261231000010). Buying from suppliers is Office → Assets → **Purchases** (8.15).
- The gym's old stock tables (`gym_inventory_items`, `gym_inventory_moves`) are kept, unused.

### 8.14 Sales & counter (`sales_counter`, every organisation)
- **Items & stock** (`sales_items`; Items & prices and Stock were two pages until 1 Jan 2027): everything the counter sells, its price and how many are left, on
  one page. An item: name (unique per branch), category, whole-Ngultrum price (before GST, or with it: GST settings), on sale or not, No GST or not (shown only where GST is charged).
  - **Categories** (`sales_categories`, each branch its own; migration 20270101000004) are a list, picked from on the item's form, where New adds one. **Inventory → Categories**
    (`sales.manage`), the tab after Items & stock, lists each with its items and stock value (Other: items with none), opens its items, and adds, renames (its items follow) and removes them (only an empty one; `sales_save_category`, `sales_delete_category`). Items keep the name; a trigger
    spells it as the list does and adds one from Excel that isn't there.
  - Figures (with the right to stock, `sales.stock` or `office.assets`): Stock value, Low stock, Sales and Gross profit of tracked items; each opens its items.
  - Tabs: All, Low stock, Not tracked (services, and goods not counted), Not on sale; beside them the search and a category filter. One plain table, A to Z: category, status, on hand (its
    reorder level under it), selling price (with GST under it), stock value, and **Stock in** (more came in) on what is tracked; **Start tracking** shows on the Not tracked tab.
    Unit cost and gross profit are in the item's details, the figures and Excel. A column name sorts; ten at a time. `sales.manage` alone sees no costs.
  - **Add item is the one place to add what is sold** (the counter's Add an item opens it too). **Track stock** (on for a new item, off for a service) keeps its stock:
    quantity now and unit cost the first time, unit and reorder level (`sales_save_item`: `track_stock`, `opening_quantity`, `opening_cost`, `unit`, `low_at`; migrations
    20270101000001 to 3). Turned off, it isn't counted and its movements are kept. Refused when the name is in Supplies stock.
  - A tracked item opens in a panel beside the list (960 px wide or more, else a window; 2 Jan 2027): on hand, costs, price, movements, and what to record (8.15 Stock); Change item is the same form; Move to supplies (`office.assets`).
  - With `sales.stock` only: no prices or categories to change; an untracked item opens a form to start tracking it.
  - Import: one template (price, on sale, Track stock, quantity, cost, unit, reorder level). An item that is there and isn't tracked starts being when its row has a Quantity.
  - Removing an item keeps its sales (lines copy the name and price); what is left of it goes to Supplies stock. The counter shows how many are left
    (`sales_items.in_stock`) and never refuses a sale for want of stock.
  - Built in `sales_counter`; the stock comes from Office through core's `GoodsStockBook` (`HealthProModule.goodsStock`), so neither imports the other.
- **A sale needs the seller's open cash drawer.** One open cash drawer per person per organisation. List items are priced by the
  database, never the app; a line not on the list has its own name and price. A discount is an amount or a percentage
  of the subtotal (1 to 99%; `sales.discount_percent`, 20261231000005; receipts say "Discount (10%)") and can't take the whole price. A customer or discount forgotten on the ticket
  is added on Take payment; credit asks for the customer there.
  Every sale is a `payments` row (`module_key = 'sales_counter'`) with the venue's next receipt number.
- **The Counter is a till** (a POS). At a computer: the search (Enter rings up the one it finds) beside the cash
  drawer button (the till's icon with its green light, open since, cash in it, sales; its menu has the figures, All
  cash drawers and Close cash drawer), category tabs (outlines with a count, the chosen one filled in the theme's
  colour), and the price list as rows to press: the item's initials, its name with its category (under All) and stock
  below it, its price and an add sign; on the ticket, outlined in the theme's colour, the initials lit and ×N in place
  of the add sign. "Something else" is a dashed row at the end. The ticket is a full-height
  panel at the right: Add customer and Add discount keys (each opens its field), the lines with steppers, the subtotal,
  the total on the till's display, and Charge always in sight. On a phone: the same rows, and a bar with the item
  count and Charge; tapping the bar shows the ticket. Charge opens **Take payment**: at a computer the till's display
  down the left (To pay, big, and the ticket's lines), and at the right small keys for Cash, Bank transfer, Credit, Split payment, Other
  in a row, with Complete sale always in sight at the bottom; on a phone To pay on the display at the top and the keys two a row. Cash: a display with the cash received and the change to give (or still to
  pay) side by side, Exact or the next Nu. 50/100/500/1,000, and a number pad (at a computer the keyboard types too,
  Enter completes). Bank shows the QR to pay. Then **Sale recorded**: a banner with the change to give, the
  receipt (torn paper), and Next sale (Enter presses it). The change is only shown, never stored.
  **Keyboard** (1 Jan 2027; 12 Keyboard shortcuts): `/` find an item, `F2` Charge, `F4` Something else, `F8` the customer's bill, `+` and `-`
  one more or less of the last item (never below 1); on Take payment `Alt 1` to `Alt 5` the ways to pay, `Ctrl Enter` Complete sale, `Esc` back
  (Take payment's show on hover, `KeyOnHover`, and in the `?` list, not on its keys, to keep the window clean).
  Clear and Close cash drawer have none, on purpose.
- **The till's look** (`screens/pos_kit.dart`, 11 Dec 2026, the user's call: premium, like a POS): one colour, the
  theme's (the one they picked), never one per category or per figure. The main keys (Charge, Complete sale, Next sale,
  Open cash drawer) are that colour, lighter to deeper, with a soft glow; the **till's display** (the total, To pay, the
  locked counter, a drawer's "should be in the drawer") is its deepest shade with white figures in the light, a quiet
  well in the dark. A locked counter shows the display with a lock, the three steps (count the cash, type your PIN,
  start selling) and Open cash drawer. **Its dialogs** (`PosDialog`, built on the app's `AppDialog` (12): open and close a cash drawer, set a PIN, Drawer
  PINs, an item on the price list, something else) share one frame: the icon on the theme's colour (an item shows its
  initials, changing as its name is typed), title and a line under it, the form, and a footer bar with the main key
  last. Opening is numbered (1 count the cash, big figures; 2 your PIN). Closing shows the drawer's sum, what should be
  in it on the till's display, and as the cash counted is typed a banner: the cash matches (green), short (red) or
  over (amber). Drawer PINs puts a light on each person (green set, red locked, grey none) and says how many are ready.
  Something else has minus and plus either side of How many. Figures elsewhere are white tiles (a grey icon in a small square, the label, the
  value big) on the Sales overview, Receipts and Cash drawer; red only for voided and short. How a sale was paid is a
  grey chip; the overview's chart and bars are all the theme's one colour. The overview's parts are cards with a title
  bar: Takings by day (total, daily average and best day over the chart), Best sellers (the top 5, how many sold), How
  people paid (amount and share), At the counter now, and Latest sales as the Receipts table. Receipts has All, Paid and Voided tabs with
  their counts beside the search, then one table (receipt no., time, items, sold by, paid with, total), each day a band
  with its sales and its takings in line under Total; on a phone the columns fold under the items. Cash drawer: open ones with a green light, their figures
  and Close cash drawer; closed ones with All, Matched, Short and Over tabs, a search (person or note) and one table
  (opened, closed, expected, counted, matches/short/over), each month a band with what was short and over in it. The tiles open their details: on
  Receipts (for the period and search) Sales, Taken and Discounts as on the overview, and Voided (why, who sold them,
  each one); on Cash drawer Open now (each drawer, what it started with), Closed (week by week, who ran them, each
  count), Short and Over (by person, the largest first).
- **QR to pay**: the organisation's bank-issued QR image and account from Membership settings (`gym_settings`, read
  only; image in the public `gym-payment-qr` bucket) with the amount, for the customer to type into the bank app. The
  ticket's QR button shows the customer their bill and that QR. Without a QR set, it says where to add one.
- **Receipt**: after a sale (and in Receipts) the sale shows as a till receipt (`SaleReceipt`): the place, its address
  and phone, SALES RECEIPT, Receipt No., Date, Cashier, Customer and Phone, the items in columns (Qty, Rate, Amount;
  the rate under the name when narrow), subtotal and discount, the TOTAL between double rules, how it was paid (cash
  received and change just after a cash sale) and a thank-you. No QR on it: the customer keeps the bill by WhatsApp
  or print, and paying by QR always uses the bank's own image (the ticket's QR button).
- **The customer** (20261211000006, 20261211000007): Add customer on the ticket opens a **Member** dropdown of the
  organisation's members (every branch's; `sales_members`, `sales.counter`), searched by name, card code or phone;
  picking one puts them on the sale (`sales.member_id`), and the database copies their name and phone. Otherwise, "or a
  walk-in customer": a name and a phone, both optional (17123456 becomes +97517123456; `sales.customer_phone`). Check:
  another organisation's members are neither listed nor sold to; a removed member's sale keeps the name and phone.
- **Sending and printing a receipt**: Sale recorded (and any sale in Receipts) has Print (this device's receipt
  printer, 8.6; its settings in the square key beside it) and **WhatsApp**, two equal buttons under the receipt.
  WhatsApp goes straight to the sale's phone; with no phone on the sale, it asks for the customer's number first (or
  Choose in WhatsApp). The message is laid out as the receipt
  (number, date, customer, lines, discount, TOTAL, how it was paid, a thank-you). Not for a voided sale.
- **Credit** (Take payment → Credit, 20261213000001): needs the customer (a member, or a typed name; on the ticket or in Take payment),
  since someone must owe it; the key reads Complete sale on credit, with the day it is to be paid by and an optional
  note. **Split payment** (8.6) takes some by each method; only when something is left does it need the customer and
  a date. One sale (`sales.paid_parts`), a payment for each part; its cash part counts in the drawer, and voiding gives
  every part back. The sale shows "Credit ·
  owed" (red) in Receipts and the overview's owed total until **Mark as paid** on the sale (8.6). Paid in cash, it goes
  into the cash drawer of whoever takes it, which must be open; that drawer's expected cash counts it (`credit_cash`,
  Credit paid in cash on closing). The WhatsApp and printed receipts say what is still to pay.
- **Voids**, not deletes: `sales.manage` only, with a reason (3 to 300 characters); the payment becomes `refunded` and
  leaves every total.
- **Cash drawer PINs** (20261210000002): each person opens and closes a cash drawer with their own 4-digit PIN; a sale
  needs none. Only the owner sets them (their own too): Cash drawer → Drawer PINs lists everyone who sells, set or not,
  with Set PIN / Change / Remove. Not one digit four times or a run (1111, 1234). Only a bcrypt hash is kept, in
  `private.sales_pins`; the app never reads it. Five wrong PINs in a row lock that person's PIN for 15 minutes (a new
  PIN from the owner unlocks it). Someone without a PIN is told to ask the owner; the owner gets Set my PIN. Closing a
  drawer someone left open takes the closer's own PIN. Check: a wrong PIN opens or closes nothing and says the tries
  left; the desk can't set PINs or read the table.
- **Closing a cash drawer** (a `sales_shifts` row): expected cash = opening cash + its cash sales not voided − bills the office paid
  out of it (`gym_expenses.drawer_id`, shown as "Bills paid out of it"); the closer enters what they counted
  (counted − expected: 0 matches, below 0 short). Its opener closes it, or anyone with `sales.manage` (left open).
  Refusals name the right (Sales management), never a role.
- **GST report** (`/sales/:id/gst`, `sales.manage`; migration 20270101000005): what Bhutan's GST return asks for a tax period (GST on sales less GST on
  purchases, GST Act 2020 s. 44; filed and paid within 30 days of its end, s. 38), by month or quarter, or a year to look back. Tabs, each with its own Excel; Print has it all:
  - **GST return**: sales with and without GST (before GST, after discounts), GST on sales by rate, GST claimed, and what to pay or carry forward; by month and branch.
  - **Sales**: every counter receipt and membership payment with its taxed and untaxed part (`sales_gst_lines`; a voided or refunded one is listed at 0).
  - **Purchases**: suppliers' tax invoices (`gst_purchases`), typed in with **Add purchase**: supplier, TPN, invoice number, amount, GST, and how much is claimed. An invoice
    can be claimed once in the organisation. The purchase itself stays in Expenses or Purchases with GST in its price: this doesn't add an expense.
  - **Paid over** and **Still to pay** (only with `office.accounts`): the organisation's, the same as GST to pay in Accounts. Paid in Office (Bank book or Cash book, for GST).
  - It covers the branches where the person manages sales, and says so when that isn't all. Membership fees are in it where the person also sees payments and income
    (`venue.income`), and it says when some are left out, or when fees have no GST in them.
  Check: GST on sales less claimed less paid is Still to pay, and Accounts agrees.
- **GST** (20261222000001; Bhutan's GST is 5% from 1 January 2026, and only a registered business charges it): Back
  office → **GST settings** (`/sales/:id/settings`), one setting for every branch of the organisation
  (`sales_settings`): GST on or off, its rate in whole percent (5 until changed; 1 to 30) and the TPN (needed to turn
  it on). One card holds the switch, the rate, the TPN and a bar that says whether it is saved, with Save;
  beside it (under it on a phone) an example bill on the till's display (a Nu. 1,000 sale + GST = to pay), as typed, and How it works. Managers see it; only the owner changes it (`sales_set_gst`). Prices in Items & stock are **before GST**
  and the till adds the rate on top (the revenue department's way: the base price, then 5% of it). An item can be
  **No GST** (exempt, e.g. medical treatment; `sales_items.gst_exempt`), and so can Something else. The GST is the
  rate of what is left to pay of the taxable lines (a discount comes off them in proportion), rounded to the nearest
  Ngultrum, half up (`sales_gst_of`; the app's `gstOn` the same). A sale keeps its `gst`, `gst_rate` and
  `gst_number` (`total = subtotal - discount + gst`); a change of setting touches only later sales. The ticket, Take
  payment and the customer's bill show the GST line; the receipt (on screen, printed, WhatsApp) becomes a **TAX
  INVOICE** with the TPN, Subtotal, Discount, Before GST, GST n% and the TOTAL, exempt lines marked "no GST". The
  overview's Takings and Receipts' Taken say the GST in them. The app sends the total it showed (`expected_total`);
  if the price list or GST changed meanwhile, the sale is refused with the new total and the ticket is repriced.
  **Counter prices include GST** (20270101000007; optional, off at first, only while GST is on; `sales_settings.gst_included`): the customer pays the price shown and
  the GST is the tax fraction of it, rate / (100 + rate), of the taxable lines after the discount (`sales_gst_in`; the app's `gstInPrice`). Turning it on changes no price in Items &
  stock by itself: **Raise prices** under it (20270101000008; the owner only; there until prices include GST) adds the rate to every price at every branch, to the nearest Ngultrum, and
  turns the switch on with it, both or neither (`sales_gst_prices` shows the new prices first, `sales_raise_prices_by_gst` does it). No GST items, packages and earlier sales are left
  alone; doing it a second time is warned about. Each sale keeps how it was priced (`sales.gst_included`; then `total = subtotal - discount`), so earlier ones stay as they were. Its receipt
  shows Subtotal, Before GST, GST and the TOTAL; the GST report, Accounts, profit and a stock item's sales leave the GST out.
  **GST in membership fees** (20270101000006; optional, off at first, only while GST is on; `sales_settings.gst_memberships`): the GST is **inside** the fee (1,050 at 5%
  is 1,000 + 50), so the member pays the price shown: the GST Act doesn't allow quoting a price without GST, and GST Rules 2026 rule 48 keeps fitness training out of the
  medical exemption. Each membership payment keeps its own `payments.gst`, `gst_rate`, `gst_number`, set by the trigger `payments_set_gst` when it is taken, at the desk or online;
  a change of setting touches only later payments, and a credit paid in parts shares its GST among them. All of it counts the day of the sale (Act s. 81). Its receipt becomes a TAX INVOICE with TPN, Before GST and GST.
  Check: the desk and managers can't change GST; another organisation can't read it; a voided sale leaves its GST
  out of every total.
- The gym module reads counter sales from the shared `payments` (it never imports this module): the owner Dashboard,
  Payments in on Expenses & profit and Payments & income count them, beside Sales overview. On Payments & income the
  owner keeps them **Together** with memberships (one book, the default) or picks **Memberships** or **Counter sales**
  to see that book alone; the totals, how they paid and the Excel follow the choice. The owner's pick is kept for the
  whole organisation (`gym_income_settings`, 20261229000001) and the page opens on it for everyone with
  `venue.income`; a manager may look at another book, for now only. A counter row opens the counter's Receipts; a
  voided sale is left out (Excel: "Voided"). Check: another organisation sees none of it; the desk can't void or
  change prices, nor read the book; only the owner changes it.

### 8.15 Office (`office`, every organisation)

Organisation-wide (every branch). A right at any branch opens it; the owner has all five (5.2).

**Bank book.** The owner adds the organisation's bank accounts: bank (BoB, BNB, T-Bank, DPNB, BDBL, DK Bank or
another; each chip has its small logo, `packages/office/assets/banks/`), account name and number (unique in the organisation), branch, the balance on a starting day. One account
can be marked "takes bank transfers".
- Money lands in an account by itself (a trigger on `payments` and `gym_expenses`): a bank transfer goes to the
  account marked for them (else the only account). Cash never does.
  A credit sale, or an expense on credit, lands when it is paid, by how it was paid. The desk doesn't pick an account.
- What couldn't be placed waits under "Not in a bank account yet" on the Bank book; the owner files each one, or
  moves any payment or expense line to another account. Saving an account files what now fits it.
- The owner adds deposits, withdrawals, bank charges and interest, and transfers between two accounts (one pair of
  lines, removed together). A deposit or withdrawal also moves a branch's cash (the main branch's unless chosen). Money
  in or out that is no expense says what for (the owner's, a loan, other income, an asset sold, a supplier's refund,
  withheld pay, GST; `office_bank_entries.against`); left empty it waits in Accounts under To be sorted. Bank charges go into Expenses (Bank charges) by themselves; **Other money out** goes in
  when "Add to Expenses" is on, as what it was spent on (off for a loan repaid, the owner's drawings, PF or TDS paid
  over). The expense follows the entry (changed or removed with it) and shows in the book once, as the entry.
- Each account's book: the balance brought forward, every line with In, Out and the running balance; a month or
  any dates; Excel and an A4 print (the whole period, whatever the tab or search). All, Money in and Money out tabs beside the search; one table
  (core's `PosTable`), each month a band with the balance it ended at. The accounts are a table too, open then closed. An account with lines can't be removed, only turned off.
- Each card opens its details. Bank book: In the bank (each account, its share), Money in and Money out this month
  (by account, what it was, every line). An account's book: Opening (brought forward) and Balance (the sum, day-by-day balance,
  lowest and highest), Money in and Money out (what it was, by branch, day by day, every line). A line opens as on the page.
Check: the desk can't read the bank book; a cash payment never lands in a bank; another organisation sees nothing.

**Bank reconciliation** (Finance → Reconciliation, `office.bank`; migration 20261231000019). The bank's own statement beside an
account's bank book, a month at a time.
- **Start**: the first month to reconcile (the account's opening month checks everything). Book lines from before it count as
  already at the bank, unless they are matched or noted. It can move until a month is finished.
- **Statement**: Import statement (Excel template: date, particulars, reference, cheque, money out, money in, balance, type; 500 lines
  a time) or Add line. A line already there isn't added again, so statements may overlap. The type (cash deposit, cheque
  payment, mobile banking, charges, reversal... 14 and Other) comes from the particulars when left empty. mPay and mBoB are types, not accounts.
- **Money**: the statement is in chhetrum, the book in whole Ngultrum. Lines under Nu. 1 apart match; what is left shows as Rounding.
- **Matching**: by itself after an import (and by the Match button) when the amount and the reference or cheque number agree, or the
  amount agrees within 3 days and there is nothing else it could be. Within 10 days it is only suggested. By hand: one line to one, to
  several that add up, or to its own reversal. If a matched payment or entry changes, the match no longer counts.
- **On one side only**: a statement line is added to the book (the Bank book's own entry form; charges and interest in one tap, all together
  if wanted) or noted; a book line is noted (cheque not presented, deposit not credited). Possible duplicates and the same number with
  another amount are pointed out.
- **Finish**: once the month is over, the statement's balance is given, nothing is unexplained, and every line on the statement only is
  noted. Months finish in order. Finishing locks the month's statement, matches and bank entries; only the last finished month reopens. A
  payment or expense changed elsewhere afterwards isn't stopped: the month says the books changed since.
- **Reports** (Excel and print): Bank Reconciliation Statement, Bank Transaction Statement, Cash Book Statement (the Bank book's own export),
  Matched, Unmatched, Bank Charges, Monthly Reconciliation Summary, Bank Balance Difference, and Reconciliation Audit (who did what).
Check: a finished month refuses a new or changed bank entry; adding a charge puts it in Expenses once; the desk and other organisations can't open it.

**Depreciation.** An asset may have a rate, **% of its cost a year** (more than 0, up to 100; needs the day it was bought),
set in its form or while recording it damaged or lost, where it works out the value lost (what it was still worth; a
value typed by hand stays). Each month from the one it was bought in, cost × rate ÷ 12 is its branch's expense, until
nothing is left; lost or written off, what was left (less what it sold for) goes that month. It is worked out when read
(`gym_depreciation`), never stored: no voucher, not in the bank book, and a changed rate corrects past months. Its
purchase stays in Expenses but isn't counted in the profit as well. `Asset.depreciatedAfter` (Dart) and
`office_depreciated` (SQL) must stay in step.

**Import assets** (beside Add asset; `asset_import.dart`, migration 20261231000020) works like Stock's Import below, for up to 500 assets at any of
the organisation's branches (Branch empty: the one opened). The cost is kept in the register and never goes into Expenses. `office_import_assets` saves all of
them or none, by the form's rules. An asset already held with the same name, branch, tag and serial number is refused, so a file can't go in twice.
Check: 10% typed as a percentage in Excel is refused (write 10); one wrong row and nothing is added.

**Assets.** Name, category, code, serial number, how many, cost each, bought on, supplier, warranty, next service,
branch. Condition: In use, Under maintenance, Damaged, Lost, Disposed (final). Recording what happened (maintenance,
repair, damaged, lost, disposed, back in use) keeps a history; for part of a quantity (2 of 20 lost) the part becomes
its own asset. Damaged and Lost pick Reported by from the staff working now and the organisation's members (searchable;
only those the person may see: staff need attendance or payroll rights, members `gym.members`; with nobody to list, the
name is typed). Maintenance and repair can go into Expenses (Maintenance); **what an asset cost** (each × how many) can
go into Expenses as Equipment, once, at its branch, on the day it was bought (today if not given), paid by the method
chosen (bank: so into the bank book), on credit or split (then Bought from, or Done by for a repair, is needed: Payables). On for a new asset; for one already in the register only when asked;
never for part of a set split off. Changed afterwards in Expenses (`office_assets.expense_id`). A loss is valued at cost
each × how many unless typed. Asset reports: a month or a year: serviced and its cost, damaged, lost and its value, written off;
service due in 2 weeks; what needs attention; Excel and print.
- The register looks like Stock and Purchases (core's `PosTable`): All held, In use, Need attention, Lost and Written off tabs beside
  the search, then one table in bands by category, each with its cost; a service due stands out, on a phone too.
- Keyboard on the register (1 Jan 2027; 12 Keyboard shortcuts): `/` search, `N` Add asset, `R` Reports; `E` Change details with an asset open;
  `Ctrl Enter` saves its forms, `Esc` closes. Remove has none, on purpose.
- Asset reports has the same look: a month or a year, the figures, All, Maintenance & repairs, Damaged, Lost and Written off tabs beside the
  search, one table in bands by what happened, then Service due (overdue says so) and Needs attention. Print and Excel follow the tab, not the search.
- Each card opens its details: Items held, Cost (by category, branch, condition), Attention, Service
  due (every asset, which opens as on the page); on Asset reports, Serviced (maintenance and repairs), Damaged, Lost and Written
  off (what happened, to what, its cost or value), with a button to show those in the report's list.
Check: a disposed asset can't change; maintenance only for one in use or under maintenance.

**Purchases** (Assets → Purchases; `office.assets`; migration 20261231000010): a purchase from start to end, on one page:
1. **Purchase order** (PO-0001 per organisation): supplier (kept in Suppliers), what for (Assets, Supplies, Repairs &
   services, Other), branch, items with quantity and price. The form is in three parts (Supplier, Items, Delivery), its total
   always in sight beside the buttons. Print, or send on WhatsApp. Changed or cancelled until confirmed.
2. **Supplier's sales order**: how many of each they agree to and at what price (0: can't supply). Changed until the invoice.
3. **Purchase invoice**: all that was agreed, plus transport and tax, less discount; **on credit** (the default, due date),
   paid, or split. One invoice an order. It goes into Expenses (`source = 'purchase'`, locked there), so into Payables
   while owed and the bank book when paid by bank. Pay supplier needs `venue.income`; Payables can pay it too. The same
   invoice number of a supplier is refused twice.
4. **Received vouchers** (GRN-0001): the supplier's delivery voucher number and who received it here, all at once or in
   parts, before or after the invoice. Assets go into the register by themselves, with their supplier, price and rate.
5. **Purchase returns** (PR-0001): what goes back and why; assets are written off the register. Then the **supplier's
   sales return** (credit note): what they credit comes off what is owed; what was already paid is a refund (cash, bank,
   other; by bank into the bank book as money in), kept on the expense (`gym_expenses.returned`) so it costs less.
An open purchase shows its steps on a line (Ordered, Confirmed, Invoiced, Received, Paid): those done are filled in, the next one glows.
A purchase opens in a panel beside the list where the page is 960 px wide or more, else in a window (2 Jan 2027). Another row takes its place;
Close or Esc closes it. Its forms are still windows.
A wrong invoice or received voucher can be removed until it is paid (credit), or something went back or happened to its
assets. Depreciation: only what the invoice's assets with a rate cost is spread (`gym_depreciation` → `purchases`).
The page looks like Stock: figures (To come, Owed, Returns, Bought this year) that open their details, Open, Completed, Cancelled and All
tabs beside the search, then one table, each month a band with its total (cancelled orders left out). On a computer a column name sorts;
ten at a time. Excel has a row an item. Check: the desk and other organisations see nothing;
more than ordered can't be received, nor more than received sent back; an asset from a purchase isn't added to Expenses again.

**Stock** (`office.assets` for all of it; `sales.stock` for what is sold, a branch at a time; migrations 20261231000011, 13 and 14), on two pages: what is sold (linked to a price-list item) in Sales & counter →
Items & stock (8.14), what is used up in Office → Supplies stock. Change item → Sold at the counter? moves a supply there; Move to supplies
moves it back. "Running low" opens the item's own page. Each branch keeps its own. An item has a unit, how many
are left, what those cost (average cost: value ÷ quantity) and a number at which those with the right are told it runs low.
- In: what there was when added; a purchase's received voucher (Supplies & goods to sell, each line **To use**, **To sell** or
  **Don't count**; migration 20261231000015: into the branch's item of that name, or a new one; To sell links it to the price-list item
  of that name, made at the order's selling price when there is none; what is sold already goes to the goods either way); bought without an order (goes into Expenses, `source = 'stock'`; undone on the item
  until its credit is paid).
- Out: a counter sale of the price-list item it is linked to; used; damaged; sent back to the supplier. A voided sale puts it
  back at what it cost. A count sets how many there are; what is missing counts as lost.
- Selling more than there is goes below 0 at the last cost; when more come, what those sold really cost is put right.
- Every change is a line in `office_stock_moves` (never changed). Only `office_stock_move` changes a quantity.
- Figures: Stock value, Low stock; for what is sold (on Items & stock) also Sales (this month), Gross profit (sold, before discounts and GST, less what they cost).
- The list looks like Sales' other pages (core's `pos_list.dart`): All, Low stock and Inactive tabs beside the search, then one table in bands,
  Out of stock, Low stock, In stock, each with its value. On a computer a column name sorts (up, down, back to the bands); ten at a time.
- **Import** (beside Add item, on Supplies stock and Items & stock; core's `ImportTemplate` and `ImportDialog`) adds many new
  items from Excel: download the page's template, fill in a row an item (500 at most), choose it. Only that template is read: a hidden
  sheet says which page and version it is, and the heading row, sheet name and columns must be as they were; any other file is refused.
  Wrong rows are listed by number and nothing is saved until all are right; the database (`office_import_stock`, `sales_import_items`)
  then saves all of them or none, by the forms' own rules. It never changes an item that is there, but can start
  tracking it. Someone with `sales.stock` only has the stock's own template.
  Check: another Excel file with the same headings is refused; one wrong row and nothing is added.
  The Asset register has its own (see Assets above).
Check: another branch's stock doesn't move; more than is in stock can't be used or sent back; the moves add up to the value.

**Cash book** (`office.bank`; migration 20261231000012): a branch's cash or every branch's, by month. Cash payments, sales, credit paid in cash,
cash expenses, suppliers' cash refunds, bank deposits and withdrawals, and drawers closed short or over come in by themselves.
Typed in: the owner's money, loans, other income, an asset sold, withheld pay or GST paid over, cash to another branch.
**Starting cash** is set per branch with its day; nothing before that day is in the book (not set: everything, from 0). **Count** enters
what differs from the book as short or over. The lines have tabs (All, Cash in, Cash out) and a search, like a bank account's book;
Excel and Print always have the whole month. A cash expense at a branch can be **paid out of an open cash drawer** there (when
paying, or later on its line): not more than the drawer holds, and not changed once the drawer is closed.

**Accounts** (`office.accounts`; same migration): double entry, worked out when read by `office_journal(org)` from what is
recorded everywhere, never stored, so every entry balances and the accounts can't differ from the pages. Profit & loss,
balance sheet, trial balance, journal; an account opens its ledger. The organisation's, all branches; the year is the calendar
year; past days aren't locked (a late change shows in them).
- **Chart** (on Profit & loss): income beside expenses by day, week, month or year, as long as the days chosen are, added up from the
  journal (`Accounts.through`), so it comes to what the cards say. A tap opens that time's accounts; All figures lists every one. Not for one day.
- Income counts the day it was sold (on credit: Owed by customers until paid), without GST (GST to pay). GST claimed on
  purchases comes off GST to pay and off the expenses (GST claimed back on purchases, 5970). Expenses & profit leaves GST out of the profit too (`gym_gst`: counter and fees), but its Payments in has it. Voided and refunded payments are left out.
- An asset with a depreciation rate is on the balance sheet and wears off; one without is an expense, as in Expenses & profit,
  and what it is sold for is Other income. One sent back to its supplier isn't sold: only the supplier's refund counts
  (migration 20270101000009).
- Stock is on the balance sheet until sold or used (Cost of goods). Received before the invoice is owed; invoiced and not
  yet received is Goods paid for, on the way.
- A bank's opening balance, starting cash, opening stock and assets with no expense are Capital. Money before a book's first day is too.
- **Journal entries**: a debit and a credit account, day, amount, what for. Never on cash, a bank or stock.
  The journal has tabs (All, Automatic, Typed in) and a search by entry, account or branch; the trial balance is grouped by kind and says
  whether both sides agree.
- A new kind of money or stock record must be added to `office_journal`; `accounts_test.sql` checks that cash, banks and stock agree.
Check: total owned = owed + capital; debits = credits; the front desk sees none of it.

**Staff, attendance and payroll.** One staff list. Everyone on a branch's team (Team & settings → App access), owners
aside, is on Office → Staff list by themselves (`office_employees.user_id`, a trigger on `venue_staff`): from the day
they were added, their role as position; someone added by hand before with the same phone or email is linked, not
added twice. Taken off every branch's team, the day they left is set; put back, it is cleared. While on the team they
can't be removed in Office. Workers without the app are added in Office: name, position, branch, phone, CID
(11 digits), joined (and left) on. Their pay (basic, allowances, deductions such as TDS and GIS, PF %, bank) is in
`office_employee_pay`, read only with `office.payroll`.
- Payroll has tabs (All, To pay, Paid) and the Staff list (Working here, Have left), each with a search; staff are listed by branch.
- Attendance: a day's register (Present, Absent, Half day, Leave, Off), marked by someone with `office.attendance`;
  "Mark the others present"; a month's grid. Not before joining or after leaving, nor in a paid month.
- Payroll for a month ("Work out"): paid days = days employed − absent − ½ × half days (unmarked days and leave
  are paid); basic and allowances × paid days / days in the month; PF on the earned basic; the deductions as set.
  Extras (bonus, advance) per payslip. Working out again keeps extras and leaves paid payslips alone.
- Pay one or several payslips (date, how, account, reference): each goes into Expenses (Salaries), and so into the
  bank book; **what it withholds** (its deductions: PF, TDS, GIS...; not an extra taken off such as an advance paid
  back) goes in as a second Salaries line ("Withheld ... to pay over", paid with Other, in no bank), so Salaries is the
  full cost. Undo payment removes both. Payslips paid before 28 Dec 2026 got their withheld line then. Payslips and the month's register print on A4; Excel.
- Each card opens its details. Staff list: Working here (by branch, position, how long), Pay a month (how basic,
  allowances, PF and deductions add up to take-home; each person), Have left (how long they stayed). Payroll: Gross pay,
  Deductions (by name), Net pay (how it was paid) and Paid (still to pay, with Pay); a person or payslip opens as on the page.
Check: an attendance-only manager sees no pay; a paid payslip can't change; someone with paid payslips can't be removed;
the team shows in attendance without being typed again, and no one is on the list twice.

### 8.16 Problem reports
- The owner prints a branch's **report QR code** (Problem reports → QR code to print) and puts it on the wall. Any phone
  camera opens `/gyms/:id/report`: what it's about (safety or injury, broken equipment, cleanliness, someone's
  behaviour, lost or stolen, something else), what happened, where, and a name and phone if they want an answer.
- No account needed. The sender's account is never kept, even when signed in; the form says so.
- A report may be about the staff, so only the **owner** sees and is told of them (bell and push, naming only the
  category), until they give a role `gym.problems`. Health Pro super admins can open them, as every branch page.
- The owner marks each New, In progress or Resolved with a private note, calls or WhatsApps back when a phone was left,
  or deletes a prank. The menu counts the new ones.
- Reports are the branch's. They start once the team has verified the place; a branch takes 20 an hour and 60 a day.
- No photos yet. Print the poster from the live website: the code carries the address it was made on.

---

## 9. Database

PostgreSQL on Supabase, `public` and `private` schemas. Row Level Security is on for every table.

### 9.1 Tables by area

| Area | Tables |
|---|---|
| Accounts and people | `profiles`, `people`, `push_devices`, `push_subscriptions`, `notifications` |
| Access | `permissions`, `roles`, `role_permissions`, `user_roles`, `organisation_role_settings`, `organisation_role_permissions` |
| Organisations and venues | `organisations`, `venues`, `venue_staff`, `venue_types`, `venue_receipt_counters`, `reviews` |
| Master data | `dzongkhags`, `gewogs`, `villages`, `service_categories`, `service_offerings`, `venue_services` (a branch's ticks) |
| Platform | `app_modules`, `app_errors`, `app_reviews`, `organisation_plans`, `organisation_plans_page`, `subscription_payments`, `subscription_invoices`, `billing_settings`, `payments` (each organisation's plan is on `organisations.plan_*`) |
| AI | `ai_questions`, `ai_public_questions`, `ai_plan_drafts` |
| Gym: members | `gym_members`, `gym_plans`, `gym_subscriptions`, `gym_membership_pauses`, `gym_check_ins`, `gym_settings`, `gym_member_messages`, `gym_reminders_sent`, `gym_birthday_wishes_sent` |
| Gym: requests and money | `gym_join_requests`, `gym_payment_claims`, `gym_offers`, `gym_expenses`, `gym_voucher_numbers` (the last voucher number per branch), `gym_enquiries`, `gym_problem_reports` (from the QR code on the wall), `gym_income_settings` (the payments book, one row per organisation) |
| Gym: classes | `gym_classes`, `gym_class_bookings`, `gym_class_days` |
| Gym: coaching | `gym_body_measurements`, `gym_member_goals`, `gym_member_plans`, `gym_plan_templates`, `gym_coaching_nudges`, `diet_foods` |
| Gym: audit | `gym_audit_log` |
| Sales & counter | `sales_items`, `sales_shifts`, `sales`, `sale_lines`, `sales_settings` (GST, one row per organisation), `gst_purchases` (suppliers' tax invoices) |
| Bank reconciliation | `office_bank_statement_lines` (chhetrum), `office_bank_matches`, `office_bank_match_lines`, `office_bank_remarks`, `office_bank_reconciliations` (a month's balance and finish), `office_bank_audit`; reached only through their functions; `office_bank_accounts.reconcile_from` |
| Office | `office_bank_accounts`, `office_bank_entries` (plus `bank_account_id` on `payments` and `gym_expenses`; `source`/`source_id` on `gym_expenses` say which payslip, asset, entry or Health Pro payment a line came from), `office_assets` (`expense_id`: its purchase), `office_asset_events`, `office_employees`, `office_employee_pay`, `office_attendance`, `office_payslips` |
| Trainers | `trainer_profiles`, `trainer_certificates`, `gym_trainers`, `trainer_slots`, `trainer_check_ins`, `trainer_links`, `trainer_reviews` |
| Stock and books | `office_stock_items`, `office_stock_moves`, `office_cash_settings` (each branch's starting cash), `office_cash_entries`, `office_journal_entries` (all read only through their functions); `sales_items.in_stock`, `gym_expenses.drawer_id`, `office_bank_entries.against`/`cash_venue_id` |
| Purchases | `office_suppliers`, `office_purchase_orders`, `office_purchase_lines`, `office_purchase_vouchers` (read only through `office_purchases`); old stock, unused: `gym_inventory_items`, `gym_inventory_moves` |
| Private | `private.email_outbox`, `private.settings`, `private.sales_pins` (cash drawer PIN hashes), `private.organisation_plan_reminders` |

### 9.2 Key relationships
- `organisations 1–n venues`; `venues.type → venue_types.key`; `venues.module_key → app_modules.key`.
- `venues 1–n venue_staff (user, role)`; `roles n–n permissions` via `role_permissions`.
- `people 1–n gym_members` (one per organisation, at their home branch); `gym_members 1–n gym_subscriptions`, `gym_check_ins`,
  `gym_membership_pauses`, `gym_class_bookings`, measurements, goals, plans.
- `payments.receipt_no` unique per venue (from `venue_receipt_counters`).
- `trainer_profiles 1–n gym_trainers (per gym)`, `trainer_slots`, `trainer_check_ins`; `trainer_links` member ↔ trainer.

### 9.3 Main functions (`security definer`, permission-checked)

| Area | Functions |
|---|---|
| Members | `gym_register_member`, `gym_add_membership` and `gym_renew_member` (`at_venue`: the branch paid), `gym_organisation_member`, `gym_pause_member`, `gym_resume_member`, `gym_delete_member`, `gym_person_details`, `gym_register_account_members`, `gym_activate_subscription`, `gym_package_price` |
| Check-in | `gym_check_in_member`, `gym_check_in_by_code`, `gym_check_in_account` |
| Joining | `gym_request_to_join`, `gym_decline_join_request`, `my_gyms`, `my_person` |
| Payments | `gym_claim_payment`, `gym_confirm_payment_claim`, `gym_reject_payment_claim`, `gym_payment_receipt`, `settle_credit` (gym and counter), `gym_receivables`, `gym_payables`, `settle_expense_credit` (`venue.income`), `credit_report_settings`, `save_credit_report_settings`, `credit_set_account`, `credit_terms`, `payment_terms`, `expense_add` (internal) |
| Services offered | `save_service_category`, `save_service_offering`, `delete_service_category`, `delete_service_offering`, `set_venue_services` (`venue.edit`), `service_providers` (`masters.manage`) |
| Settings and money | `gym_save_settings`, `gym_save_offer`, `gym_save_expense`, `gym_price_ranges`, `gym_income_book` (`venue.income`), `gym_set_income_book` (owner) |
| Enquiries and messages | `gym_save_enquiry`, `gym_note_message` |
| Depreciation | `gym_depreciation` (`venue.income`), `office_save_asset_rated`, `office_import_assets` (from Excel), `office_record_asset_event_rated` (what the app calls; they set `office_assets.depreciation_rate` around `office_save_asset` and `office_record_asset_event`) |
| Problem reports | `gym_report_problem` (anyone, no account), `gym_answer_problem`, `gym_delete_problem` (`gym.problems`) |
| Classes | `gym_save_class`, `gym_book_class`, `gym_cancel_class_booking`, `gym_class_on` |
| Trainers | `gym_decide_trainer`, `trainer_timings`, `gym_trainers_overview`, `trainer_my_members` |
| Coaching | `gym_save_measurement`, `gym_save_member_plan` |
| Venues | `register_venue`, `update_venue` |
| Access | `has_permission`, `has_venue_permission`, `role_permission_keys`, `can_give_role`, `my_venues`, `organisation_roles` |
| AI and errors | `ai_take_question`, `ai_take_public_question`, `report_app_error` |
| Health Pro reviews | `can_review_app`, `save_app_review` (notifies the team through `notify_platform_permission`), `delete_my_app_review`, `set_app_review_status`, `shown_app_reviews` (for visitors: what the page quotes, not who wrote it) |
| Organisation plans | `save_organisation_plan` (up to 4 shown, one stands out), `set_organisation_plan_order`, `delete_organisation_plan`, `save_organisation_plans_page`; visitors read the shown plans and the section straight from the tables |
| Subscription income | `record_subscription_payment` (numbers it, splits it 80/20, tells `revenue.view` and the owners; `invoice_id` pays that invoice), `void_subscription_payment` (reason required, once; its invoice opens again), `subscription_organisations`; a trigger (`subscription_payments_kept`) refuses every other change and every delete |
| Organisation billing | `register_venue` (`plan_id`), `choose_organisation_plan` (owner, while none), `set_organisation_plan`, `organisation_billing`, `organisation_plan_of_venue`, `create_subscription_invoice`, `send_subscription_invoice`, `void_subscription_invoice`, `save_billing_settings`, `organisation_plan_reminders`; helpers `organisation_paid_until`, `organisation_plan_standing`, `notify_organisation_owners`; a trigger (`subscription_invoices_kept`) refuses other changes and every delete |
| Push | `push_claim_notification` |
| Sales & counter | `sales_save_item`, `sales_import_items` (from Excel), `sales_delete_item`, `sales_open_shift`, `sales_close_shift` (both take the PIN), `sales_record_sale` (member or phone, GST, `expected_total`), `sales_members`, `sales_gst`, `sales_set_gst` (owner), `sales_gst_of`, `sales_gst_report`, `sales_gst_lines`, `sales_save_gst_purchase`, `sales_delete_gst_purchase`, `gym_gst` (for Expenses & profit), `sales_void_sale`, `sales_set_pin`, `sales_remove_pin`, `sales_drawer_pins`, `sales_my_pin` |
| Purchases | `office_purchases` (reads all), `office_save_supplier`, `office_save_purchase_order`, `office_cancel_purchase`, `office_confirm_purchase` (sales order), `office_invoice_purchase`, `office_remove_purchase_invoice`, `office_receive_purchase`, `office_remove_purchase_receipt`, `office_return_purchase`, `office_credit_purchase_return` (sales return) |
| Stock | `office_stock` (reads all), `office_stock_moves_of`, `office_save_stock_item`, `office_import_stock` (from Excel), `office_record_stock`, `office_undo_stock_bought`, `gym_stock_costs` (`venue.income`); internal `office_stock_move`; triggers `office_stock_on_sale`, `office_stock_on_void`, `office_stock_on_voucher`, `office_stock_on_price` |
| Cash book | `office_cash_book`, `office_save_cash_opening`, `office_save_cash_entry` (kind `count` too), `office_delete_cash_entry`, `office_open_drawers`, `office_pay_from_drawer`, `office_pay_expense` (a payable, out of a drawer if given), `cash_paid_out(shift)` for the counter |
| Accounts | `office_accounts`, `office_ledger`, `office_save_journal_entry`, `office_delete_journal_entry`; internal `office_journal`, `office_chart`, `office_wear` (what assets lose, shared with `gym_depreciation`) |
| Bank reconciliation | `office_bank_reconciliation` (a month), `office_bank_months`, `office_bank_audit_log`, `office_bank_start`, `office_bank_import`, `office_bank_save_line`, `office_bank_delete_line`, `office_bank_set_balance`, `office_bank_match`, `office_bank_unmatch`, `office_bank_add_to_book`, `office_bank_note`, `office_bank_finish`, `office_bank_reopen`; a trigger (`office_bank_entries_locked`) keeps a finished month's entries |
| Office | `office_save_bank_account`, `office_delete_bank_account`, `office_bank_balances`, `office_bank_book`, `office_unfiled_bank_lines`, `office_move_bank_line`, `office_save_bank_entry`, `office_delete_bank_entry`, `office_save_asset`, `office_delete_asset`, `office_record_asset_event`, `office_save_employee`, `office_delete_employee`, `office_mark_attendance`, `office_prepare_payroll`, `office_save_payslip`, `office_pay_payslips`, `office_unpay_payslip`, `office_delete_payslip`; triggers `office_tag_bank_account` (files mBoB and bank money into an account), `office_follow_team` (the team onto the staff list), `office_asset_events_expense` (marks maintenance lines) and `subscription_payments_expense` (the Health Pro plan into Expenses; voided, out) |
| Daily | `gym_daily_maintenance`, `gym_birthday_wishes`, `gym_coaching_nudges` |

### 9.4 Security patterns
- Members see only their own memberships, check-ins and payments. Staff see the members and packages of their whole organisation, as their role at their branch allows (`has_permission_in_organisation`).
- Owners pass every venue check; super admins and team permission holders pass platform checks.
- Unverified venues are hidden from all but their staff, admins and verifiers.
- Money, status, roles and master data change only through the functions above.
- The service-role key is only in Edge Functions.

### 9.5 Storage buckets

`gym-member-photos` (private to the gym), `profile-photos`, `venue-photos`, `venue-videos`, `trainer-media`
(public: certificates and photos), `gym-payment-qr` (public: bank QR), `service-type-photos`.

### 9.6 Retention
- AI staff questions: who/where/when (not the text) kept 90 days. Public AI: address only as a keyed hash, 30 days.
- App errors not seen for 90 days are cleared. Emails over a month old are cleared from the outbox.

---

## 10. Edge Functions and secrets

| Function | Who calls it | What it does |
|---|---|---|
| `ask-ai` | gym staff | counts the question (`ai_take_question`, 25/day/person, must work there), asks Workers AI which report or how-to answers it, checks the reply against its lists |
| `ask-health-pro` | anyone | public assistant; `ai_take_public_question`: 15/day per account or address, 150/day all anonymous visitors together (signed-in members don't count toward the 150) |
| `draft-plan` | member's trainer or staff who see members | drafts a workout or diet plan from numbers and goal; 10/day |
| `send-push` | database trigger (pg_net) | sends one notification (made in the last 15 min) to its own person's devices; Web Push + FCM; forgets dead devices |
| `send-email` | database trigger (pg_net) | sends waiting emails from `private.email_outbox` (class emails; plan invoices and plan reminders, `plan_emails.ts`) over one SMTP connection; 3 tries over 2 days |
| `admin-users` | admins and owners | makes accounts (start code 123456), turns accounts off/on and blocks their sign-in; role changes run as the caller |
| `delete-account` | the signed-in person | deletes their own account |

Shared code in `_shared/`: `fcm.ts`, `smtp.ts`, `web_push.ts`, `workers_ai.ts`.

**Secrets** (set by `scripts/deploy_supabase.sh` from environment variables; never in the app):

| Secret | Used by |
|---|---|
| `CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_AI_TOKEN`, optional `CLOUDFLARE_AI_MODEL` | ask-ai, ask-health-pro, draft-plan |
| `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT` | send-push (web) |
| `FCM_SERVICE_ACCOUNT` (from `FCM_SERVICE_ACCOUNT_FILE` at deploy) | send-push (phones) |
| `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASS`, `SMTP_FROM`, `SITE_URL` | send-email |
| `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY` | provided by Supabase |

Without a feature's secrets, that feature stays off quietly (no Google button, push stays in-app, no emails, "Ask AI
isn't set up yet"). That isn't a bug.

---

## 11. Integrations

### 11.1 Sign-in
- Email + a 6-digit code the person chooses. Sign-up and "Forgot code?" use an emailed 6-digit code
  (`supabase/templates/code.html`). Accounts made by an admin or owner start on `123456` and must choose their own
  at first sign-in.
- **Session:** signed out after 8 hours without use (`[auth.sessions] inactivity_timeout` in `supabase/config.toml`,
  sent by the deploy's `config push`). No fixed limit while in use; the 1-hour token renews itself.
- Supabase's built-in email is for testing only (a few an hour, team addresses). Before launch set SMTP under
  Authentication → Emails. Check with `scripts/check_email.sh [email]`.
- **Google:** shown once Google is on for the project. Same account as email (matched by Gmail). Asks for a phone once
  (`/add-phone`, remembered as `phone_asked`). Returns to `/#/sign-in?next=...`; apps return via
  `bt.healthpro.app://login-callback`. Needs `GOOGLE_CLIENT_ID` and `GOOGLE_CLIENT_SECRET` on every deploy. iOS will
  need **Sign in with Apple** for App Store approval.

### 11.2 Notifications and push
- Every notification is kept in the app (bell) and also pushed to devices where push is on. Tapping opens its page.
- **Website:** Web Push with VAPID; Health Pro's own service worker (`web/push_sw.js`), **no offline cache** on
  purpose so every visit gets the newest app. Keys from `deno run scripts/make_push_keys.ts`; never change them.
- **Phone apps:** FCM HTTP v1 to each phone's Firebase Installation ID (`push_devices`). `env.json` needs
  `FIREBASE_PROJECT_ID`, `FIREBASE_SENDER_ID`, `FIREBASE_ANDROID_API_KEY`, `FIREBASE_ANDROID_APP_ID`,
  `FIREBASE_IOS_API_KEY`, `FIREBASE_IOS_APP_ID` (no google-services files). Android channel `health_pro`; iOS 15+,
  APNs key uploaded to Firebase.
- Status: native push code is built; the Firebase/APNs setup and a device test are still to do.

### 11.3 Email (class and plan emails)
- Triggers queue emails in `private.email_outbox`; `send-email` sends over SMTP (TLS 465; 587/25 become 465). Sent to
  the account's email, else the email the desk keeps. Plan invoices and plan reminders go to the organisation's
  owners (and an invoice's own email), linking to Plan & billing; the PDF is downloaded from the app. Gmail with an app password works for ~500/day; use a provider
  beyond that.

### 11.4 AI (Cloudflare Workers AI)
- Free tier: 10,000 neurons/day shared by everyone, reset 00:00 UTC (06:00 Bhutan). A question uses a few dozen
  neurons. Over the limit: "Today's free AI questions are used up". Workers Paid is $0.011 per 1,000 neurons above.
- Only question text leaves Health Pro; never members' details, medical notes or photos.

### 11.5 Maps
- The Welcome page's map of Bhutan: Natural Earth admin-1 regions (public domain), simplified by
  `packages/gym_membership/tool/bhutan_map.py` into `assets/welcome/bhutan_map.json` (rerun it to change the shapes;
  it caches the download in `tool/.cache/`, ignored by git). Its streets come from OpenStreetMap (credited on the map).
- OpenStreetMap free tiles (`MapTiles` in `venue_map.dart`). For heavy traffic move to MapTiler or Stadia. Directions
  open Google Maps. Location permission: `AndroidManifest.xml`, `Info.plist`, browser prompt. `currentLocation()`
  says which problem it hit: blocked (allow it beside the web address / in phone settings), not found (on a Mac,
  Location Services off for the browser), too slow, or location off. On the web the browser asks as it looks
  (geolocator_web's `requestPermission` takes any failure for a no, so it isn't used there).

### 11.6 Suppliers
No supplier system is connected (the test one was removed, 8.13).

### 11.7 Install app (PWA)
`web/index.html` keeps the browser's `beforeinstallprompt`. PWA install only works on a release build
(`scripts/build_web.sh`) or the live site, not `flutter run`.

---

## 12. Design system and UI rules

- **Font:** Inter everywhere (`brandFont`, `assets/fonts/Inter-*.ttf`, OFL; 22 Dec 2026, replaced Plus Jakarta Sans for
  a crisper, more professional look; the invoice PDF uses it too). Headings and big figures, 18 px and up, use Inter
  Display (`displayFont`, `InterDisplay-SemiBold/Bold.ttf`, Inter's large-size cut) with half the negative letter
  spacing; the theme's display, headline and titleLarge styles and `WelcomeHeading` (18 px up) carry it. Spaced-out
  codes stay in Inter (check-in code, GSTIN, PIN, member code). The Welcome page's section headings use
  Source Serif 4 Semibold (`serifFont`, `assets/fonts/SourceSerif4-SemiBold.ttf`, OFL), as the green design has them.
- **Type scale** (`AppTheme`, both themes, 13 Dec 2026): headings Bold (700) in Inter Display, drawn tighter as they
  grow (-0.15 to -0.6); body text a touch tighter (-0.15 to 0), as Inter is set; labels and buttons SemiBold (600). Buttons are 48 tall, 15 SemiBold.
  KPI numbers Bold with even-width figures. Bold (700) is the heaviest bundled: 800 and 900 draw as Bold.
- **Light greys are cool mint** (13 Dec 2026): off switches, checkbox edges, outlines and hints carry no sand from the
  old cream theme. Card shadows are a hairline plus a wide faint lift, never a grey lip under the card.
- **One height in a row** (13 Dec 2026): fields and buttons are 48 tall, so a search, its sort or filter box
  (Members, Activity log, the Counter's drawer) and its buttons line up; a field with bigger letters (Check-in's
  code) trims its padding to stay 48. In the light the old `BrandColors.blue` always goes through `themeTone`
  (member initials, `ServiceStat`, Check-in's cards), so no stray blue shows in the green theme.
- **Counter, light theme** (13 Dec 2026): the ticket's total is a quiet mint well with dark figures, so the Charge
  key under it is the one dark bar (the dark theme keeps the till display, `PosDisplay`); a picked key's edge is
  softer; the ticket panel lifts off the keys with a soft green shadow.
- **Colours** (`theme/brand.dart`): `BrandColors` (navy, orange, blue, green, amber, red; the dark theme) and
  `WelcomeColors`, the green logo's look (4 Dec 2026, on `main` since 8 Dec 2026, from the user's green design; the names are
  still the navy logo's: `cream` is the mint-white `#F4F9F3`, `navy` the sage forest green `#3A6B4F`, `navyDeep` the
  deepest `#174230`, `blue` the teal of the logo's "Pro" `#2196A2`, `gold` the cross's leaf green `#2FA14F`, `goldDeep`
  a teal for "Stronger body.", `star` gold for review stars). **The whole light theme is the Welcome page's look** (the user's
  call, 3 Dec 2026): `LightColors` is mint-white pages, white cards, soft green edges, the Welcome page's ink;
  Health Pro's own colours (Account → Appearance, ids kept) are "Logo teal" (the logo's "Pro": what's active, main
  actions, focus) and "Logo forest" (buttons), with leaf-green highlights (`Brand.highlight`, so a service's orange
  shows leaf green) and soft green glows; buttons and chips are pills. Picked colours still replace the two.
  The light theme shows the green logo (see Logo below). The side menu is soft paper on a sage ground (3.3). The old green
  `logoGreen` and blue `logoBlue`
  are no longer used by default. Choose light/dark with `Brand.pick(light, dark)` or `context.brand`.
- **Welcome look** (`theme/welcome_theme.dart`): `WelcomeTheme` shows Health Pro's own light theme
  (`AppTheme.welcome`) whatever colours they picked, on the sign-in pages (`AuthSheetRoute`, Set code, Add phone) and
  Find services (`GymListScreen`), as on the Welcome page; the dark theme is untouched. Its parts: `WelcomeEyebrow`
  (capitals between gold rules), `WelcomeHeading` (last words in gold, polished), `WelcomeGlow`.
  `WelcomeTheme.on(context)` says whether a page is in the cream look (`GymListHeader` turns into the Welcome hero).
- **Light theme is the default** on every device. Light-only colours go through `LightColors` / `Brand.pick`.
  **Never change dark-mode values.**
- **Motion** (`widgets/motion.dart`): `Motion` timings, `AnimatedCount`, `HoverLift` (figure cards give it a `tone`; `HoverPop`, `HoverArrow`, `HoverLine`, `HoverReplay` answer inside it), `FadeSlideIn` / `staggered`,
  `LoadingSkeleton` (via `AsyncValueView`), page transitions. The rail's knob glides from space to space (`MenuRail`,
  `Motion.slide`) and the panel's open-page pill glides from the old line to the new one (`SideNavTile`): it stretches out to the new line, front edge first, and its
  back edge catches up; a bar chart's bars grow in one after another, left to right
  (`ConsoleBarChart`). Each page builds itself up (`PageReveal`: every shell page, and Welcome, set code, add phone,
  privacy and terms; the sign-in panels slide in on their own): the whole page shows from the top down over
  `Motion.reveal`, and for that long after it opens, its data arrives (`AsyncValueView`) or another tab is picked
  (`ViewTabs`), its `StepIn` blocks (`SectionCard`, `ConsoleCard`, `PosStat`, `PageActions`, `SectionTitle`,
  `MenuTile`, `SettingRow`, `InfoRow`, `DataGrid` rows) fade and rise in one after another, top to bottom and left to
  right by where they sit; not again inside a page's own `FadeSlideIn` / `staggered`. Arrivals (`StepIn`,
  `FadeSlideIn`) are quick off the mark with a long soft settle (`Motion.rise`, 600 ms, `Motion.arrive` = expo out,
  50 ms apart). After another tab is picked, the new view's blocks slide in from that tab's side instead
  (`PageReveal.restart(side:)`), and the tabs' pill glides to the tab picked (`ViewTabs`, pill track). As the shell
  opens, the side menu's lines come in from the left one after another (`PageReveal(sweep: false)` + `StepIn(fromLeft:)`).
  Dialogs (`showAppDialog`) drop in from a little above and land with a touch of give (`Motion.drop`), and leave
  quicker (`Motion.modalOut`). Everything
  stands still when `reduceMotion(context)`.
- **Phone sizing is global** (`PhoneSized`); don't shrink sizes per screen.
- **Keyboard shortcuts** (`widgets/shortcuts.dart`, 1 Jan 2027; buttons' keys on the Counter, and Office's Asset register, Stock, Supplies stock, Purchases, Bank book, Cash book and Accounts; tabs' keys everywhere): `PageShortcuts` round a page or a
  dialog, with its `PageShortcut`s (null while the button is off). They work only while nothing is open over it; plain characters not in a text
  field (`Esc` leaves the field). `?` or `ShortcutsButton` opens the list. Each button shows its key (`ShortcutHint`, `ShortcutLabel`,
  `shortcutTip`) in windows 1000 px wide and up; only Take payment says it on hover instead (`KeyOnHover`). Keys are always drawn with `Keycaps` (one raised key cap each, the same on every surface). A Mac shows ⌘ and ⌥. Never the browser's keys (Ctrl N, T, W, F5).
  Office's keys are the same everywhere (`OfficeKeys`): `/` search, `N` the page's Add or New (the gym's Register member on Members, Add expense on Expenses and Add package on Memberships & packages too, `gymAddKey`; Admin's Add a plan). On Classes `N` is New class and `/` the search on Registered; in a class's window `B` is Book a member, `E` Change this date, `Del` Cancel this date (which asks first) and `T` Back to the timetable. A trainer's My members: `/` search (`gymFindKey`), `1` to `9` open the members shown, `Shift 1` to `Shift 9` those of a second gym. On a member's page, the gym's and their trainer's: `C` calls their number (`gymCallKey`), `W` is WhatsApp (on the gym's, the reminder or birthday wish when one is due), `M` is Add measurement, `T` sets or changes the goal, `G` is Give a plan, and, for the plan opened last, `H` is Change, `A` Put away or Use again and `V` Remove (which asks first); on the gym's too, `R` is Renew (or Sell a package; in the Paid until window too, `gymRenewKey`) and `P` is Pause, or Resume or Take back while there is a pause (`gymPauseKey`), `E` is Edit details (`gymEditKey`), `B` is Receivable report (`gymBalanceKey`), and `Del` is Delete member, which asks first. Check-in has `Enter` in its box, which keeps the cursor, and `/` to go back to it; no letters there, since a USB scanner types them, `E` change what is open, `Ctrl Enter` save a form
  (every `OfficeFormState` form), `P` print (Payroll and Asset reports too). `X` is Export to Excel on every page and window that has it, the gym's and Admin's too (`ExportButton`; not the rows of the reconciliation's reports), `I` Import (`ImportButton`, and Import statement on Bank reconciliation); in the import window `D` downloads the template and `F` chooses the file. Also `C` count the cash (Cash book), `1` to `4` the statements (Accounts, where `/` opens the journal), `R` asset reports, `S` suppliers (Purchases), `G` goods to sell (Supplies stock).
  **Every other page** (1 Jan 2027): a page's or window's own button takes `ButtonShortcut('N', label:, child: the button)` (`ButtonShortcut.remove` for Del, only when it
  asks first), with `ShortcutLabel` on it; any `PosFinder` answers `/` by itself, another search field through `FindShortcut`. `N` is the page's New or Add everywhere: Enquiries, Offers,
  Trainers, Employees, Bank reconciliation (Add line), and Admin's Users, Organisations, Roles, Locations, Services, Service types, Plans & invoices and Subscription income. Also:
  Trainers' window `V` Verify, `D` Don't verify, `T` times, `R` Reactivate; a member's page `S` trainer, and their card `Q` copy the QR, `D` WhatsApp message, `K` New card; just
  registered `N` another, `O` their page, `L` all members, `R` receipt; Join requests and Problem reports `Q` QR code (its page `D` download, `L` copy link); Expenses `H` how it is counted;
  Receivables `B` bank accounts, and a credit `R` report, `P` print, `A` account; `Y` Mark as paid wherever it is; a receipt `S` Save picture; Activity log `O` Show older; Ask AI `N` Start
  again. Sales overview `O` the counter; Cash shifts `O` Open my drawer, `D` Drawer PINs. Payroll `W` Work out again, `Y` Pay; Attendance `A` Mark the others present, `U` Undo; Bank
  reconciliation `R` Reports, `F` Finish, `O` Reopen; Bank `F` File them; Cash book `S` Set it; a stock item `M` Move to supplies. An organisation in Admin `E`, `Del`, `N` Add a branch,
  `L` its plan, `I` invoices; an invoice `D` PDF, `P` print, `W` WhatsApp, `Y` Record payment, `Del` Void; App errors and Reviews `R` Refresh; Notifications `R` Mark all read.
  None for: what a list's rows repeat, pickers in a form, signing in, and what acts at once without asking (Mark arrived, Send to owners, clearing an app error).
  **Tabs, on every page** (1 Jan 2027): `Alt 1` to `Alt 9` (⌥ on a Mac) go to the pages side by side at the top (`PageTabs`, `MasterTabs`), `1` to `9`
  open the tabs on the page (`PosFinder`, `ViewTabs`, and any other row of `PosCategoryTab`s put in `TabKeys`). Where a page has two rows, the second
  takes `Shift 1` to `Shift 9` (`secondTabs`, `TabKeys(second: true)`): the Accounts journal, Classes, and Receivables by bank account. Only the tabs to
  move to show their key, never the open one. Every `AppPage` answers `?` with its tabs' keys at least. Date and period pickers have none.
  **Buttons of a window** (1 Jan 2027): `Esc` Close or Cancel in every window (`WindowKeys.close`); `P` Print and `W` WhatsApp, in every window that has them (`WindowKeys.print`, `.whatsApp`); `Del` Remove, Cancel order, Undo payment, Undo match or Void sale, which always asks
  first (`RemoveButton`; Delete on a Mac); `Ctrl Enter` the main button (`SubmitButton`, `PosPrimaryButton(submits: true)`) of every form
  and confirmation, the gym's and Admin's too, and of the form pages (Register member, Membership settings, a role, your profile) and cards (Save services, your review of Health Pro, the day's attendance). Only one on a page at a
  time: never in a list's rows. An asset: `R` Record what happened. A stock item: `1` to `4` bought, used, damaged, count. A purchase: `P` print, `S` sales order,
  `I` invoice, `Y` pay, `R` received, `B` send back, `T` the sales return of the first
  one still waiting,
  `Del` cancel the order or, once invoiced, remove the invoice; its vouchers are numbered down the window: `1` to `9` print one, `Shift 1` to `Shift 9` remove it. A payslip: `P` print, `Y` pay. A statement line: `E` change, `N` add to the book, `Ctrl S` save the note (while typing it too).
- **Top bar stays clear:** a page's own buttons go in `PageActions` at the top of its content, never
  `AppPage(actions:)`.
  Its text goes above the buttons where it would get under 240 px (the side menu open), and buttons that don't fit one line wrap.
- **Bands only on dashboards:** the deep green `WelcomeBand` is for the dashboards (Overview, My dashboard, the
  gym's Dashboard). Work pages (Members, Payments to confirm, Payments & income, Activity log...) open with a
  `PageActions` line (a short note, then their buttons): the bar already names the page and the gym (7 Dec 2026).
- **Dashboard kit** (`dashboard_kit.dart`): `ConsoleCard`, `ConsoleLineChart`, `ConsoleBarChart`,
  `ConsoleRing`, `ConsoleShareRow`, `ConsoleRangePicker`.
- **Feedback:** `runAction` / `showFeedback` (tick or warning bar; a bar that worked is the footer's deepest green in the light, `feedbackDone`, navy in the dark); `EmptyState` says what to do next.
- **It worked** (22 Dec 2026): `SuccessBurst` (`widgets/success_burst.dart`) plays once: a disc pops in, its tick draws
  itself, a ring ripples and bits fly off; still with Reduce motion. `showSuccessMoment` shows it on a card in the
  middle of the screen with a title, a line and the success chime for about two seconds, never taking a tap (payment
  confirmed, salaries paid, a month of bank reconciliation finished). Check-in's let-in line and the registered member's photo use the burst; everyday saves keep the bar.
- **Empty and loading** (22 Dec 2026): a page with nothing to show has `EmptyState` (its 3D `art` popping in inside two
  soft rings); a card or part of a page has `EmptyNote` (a soft panel of the theme's colour, the 3D picture on a tinted
  disc, the words, an optional action), never a bare grey "No ..." line. While data loads, its shape shimmers
  (`LoadingSkeleton`, `.rows` for a list, `.section` for tiles and cards under a page's own toolbar; on a deep band,
  `SkeletonBox(color:)` in a `Shimmer(onDark: true)`), never a bare spinner. A spinner is only a button's or chip's
  busy sign while it saves or sends.
- **Dialogs** (`AppDialog`, `widgets/app_dialog.dart`, 22 Dec 2026, the user's call: one premium frame everywhere, the
  Counter's look): a header with the dialog's icon on a tile of the theme's colour (red for what can't be undone:
  `danger`, e.g. delete, void, remove), the title, an optional line under it and a round Close; a faint wash of the
  tile's colour across the header in the light; the content; a tinted footer bar with the actions, the main one last.
  Built like `AlertDialog` (title, content, actions), as wide as its content or `width`. Every dialog uses it, shown
  with `showAppDialog` (never a plain `AlertDialog`, `SimpleDialog` or `showDialog`); `confirmAction` and `askText`
  take an `icon`; the Counter's `PosDialog` and the tables' `showRowDetails` are built on it.
- **A phone's bottom bar** (2 Jan 2027, `PhoneMenuBar`, `shell/phone_menu_bar.dart`): under 1100 px, for whoever works in a service: Dashboard,
  Members, Check-in, Counter and More, which opens the whole menu (the top bar's menu button goes). Each service names its pages in
  `ServiceNav.phonePages`; `phoneBarPages` picks four: the first service's, the first of each other's, then what fits. So someone without
  Members or Check-in gets Receipts, Cash drawer or Stock. Only on the menu's own pages: one further in (a member, a form) has the whole
  screen, and it is away while the keyboard is up. Members and visitors have none.
  Check: on a phone, open Members; tap Counter, the pill glides to it; tap More, the menu opens.
- **Money fields** (2 Jan 2027): every one uses `MoneyController` (`utils/money_input.dart`), which puts the commas in as it is typed.
  Read it with `.amount` or `parseMoney`, never `int.parse`.
- **Trends on figure cards** (2 Jan 2027): `PosStat(trailing: ConsoleTrend.between(now, before), spark: [...])`: a % against the days before, and
  a small line (windows 1000 px wide and up). On Accounts (the same days of the month or year before), Sales reports and Expenses & profit; more
  expenses is red (`moreIsWorse`). Nothing before, no trend.
- **Side panel** (2 Jan 2027, `SidePanelLayout`, `widgets/side_panel.dart`; Purchases, Supplies stock, Items & stock, Members): a row's details beside its list, in place of a
  window over it, from 960 px. The panel is an ordinary `AppDialog`, which fills it by itself; its Close is `SidePanel.close`. The list lays
  itself out for the width left, the open row is lit (`PosTable.selected`) and stays where it was on the screen (`keepInPlace`). While it is
  open its keys go before the page's, and only they are shown. A row tapped in a figure's window closes that window first.
  Its deep green header (navy in the dark), outline and shadow get it noticed (`SidePanel.header`, `outline`); its cards are raised on a near-white ground.
  The side menu is folded to its rail while a panel is open and opens again when it closes (`sideMenuFoldProvider`); `[`, shown by its fold button,
  folds it or opens it out on any page. Its one Close is at the top with its key, its figures are one card (`DetailFacts`), what can be done is an even grid (`DetailActions`, in windows too), and
  it stands clear of the light and dark button.
- **Choosing days** (2 Jan 2027): from one day to another is asked in a small calendar window (`pickDayRange`, `widgets/day_range_picker.dart`),
  never Flutter's `showDateRangePicker`, which fills the screen. Used by Accounts, a bank account's book, Receivables and Payments & income.
- **Status colours** (22 Dec 2026): in the light the dark palette's green, amber and red show as the theme's own
  success, warning and danger, and its blue as the theme's deep colour (`Brand.themed`, `themeTone` in `brand.dart`),
  so figures, chips (`StatusChip`), badges (`ToneBadge`), tiles, charts and the menu read as one family. Pass colours
  through `themeTone` before painting them; never paint a `BrandColors` value straight in the light. Payment methods
  (`methodColor`) are each their own tone of that family. The dark theme keeps its palette.
- **One look for lists** (31 Dec 2026; `pos_list.dart`): every page's figures are `PosStat` (it replaced `ConsoleKpi`), its tabs
  `PosCategoryTab` (with a count where it is known) beside the search in a `PosFinder`, its period a `ConsoleRangePicker`, and its
  list a `PosTable` (Sales & counter, Office: bands with a total) or a `DataGrid` (the gym, Admin: numbered, a page at a time), both
  the same card with small capital column names and an arrow at a row's end. Choice chips are for forms only.
- **Long lists** (31 Dec 2026): ten rows at a time everywhere, with first, previous, next and last page (`ListPager`; 10, 25, 50 or 100 a page
  where there is room). Tables and `DetailRows` do it themselves; any other list goes in a `PagedList`. The server sends 1,000 rows at most in
  one answer whatever a query's limit says, so a list is read with `everyRow` (up to `maxListRows`, 10,000, where it only shows the latest).
  A table's column names stay under the page's bar while it scrolls (`PinnedHeader`). Check: a search goes back to page 1.
- **Serial numbers**: every list of records numbers its rows from 1, on across pages and bands, in the order shown, once it is
  480 wide (never on a phone). `DataGrid`, `PosTable` and `DetailRows` do it themselves; any other list wraps its rows in
  `SerialRow` (`serial_row.dart`), and a `PosTable` row uses `PosTable.rowPadding`, which leaves the room. Not numbered: figures
  that add up, cards, notifications, form lines, printed receipts.
- **Tables** (`DataGrid`): the serial column ("Sl. No.", plain numbers in light) only where it's wide; a phone's rows
  start with what they show. Phone numbers are shown in pairs with `formatPhone` ('+975 17 51 17 43'); calls and
  WhatsApp use the stored number. An empty chart says so in words, not an empty grid (7 Dec 2026).
- **Icons:** the 3D art (`Art3D`, Fluent Emoji 3D, MIT, `assets/icons3d/`) in the side menu (rail, pages, group
  headings; the user's call, 22 Dec 2026), search results, shortcuts and cards: every menu entry, space
  (`ServiceNav.art`), `ServiceAction` and `SearchHit` gets an `art:`, its flat `icon` (Material rounded) the
  fallback. The top bar's page mark stays flat.
- **Logo, splash, loader:** `HealthProLogo` (`onDark: true` on navy), `HealthProSplash`, `HealthProLoader`. One logo
  in both themes (the user's call, 8 Dec 2026): the green 3D picture the splash shows
  (`tool/brand/health-pro-logo-green.png`: green heart and cross, green "Health", teal "Pro"; `assets/images/`), on
  every screen and the Welcome page, in light and dark. Never redraw it in code (a flat copy was removed). On dark
  (`logo_on_dark`, `mark_on_dark` for the folded menu's heart, `bar_logo_on_dark`) it must read as clearly as in
  light: the heart's outline and "Health" pure white, "Pro" a lighter teal, the cross lifted to a bright green
  (it sank into the navy; the user's call, 24 Dec 2026) with its white shine, firmer edges, and no shadows (they
  made it muddy on navy). The tool's `whiteGreen` makes them.
  `HealthProBarLogo` is the same logo made at its exact pixels (150 x 48, 1x to 3x). The original logo
  (`tool/brand/health-pro-logo.png`: navy heart, blue cross, gold "Pro") is left only on the app icons, the favicon
  and Android's notification icon. 3D on paper, no tagline; the tool lifts it off. The splash follows the theme the
  app last opened in (the user's call, 24 Dec 2026): the logo on white with a green running bar, or in the dark
  `logo_on_dark` on the app's navy with an orange bar; the same on the web's launch screen (`web/index.html` reads
  `flutter.app_theme_mode` before anything shows; `web/splash/logo.webp`, `logo_on_dark.webp`) and
  `HealthProSplash`. The phones' launch screens stay white (they can't know the app's choice). The logo's light
  (`LogoBeam`, the user's call, 25 Dec 2026, replacing the heart-run and the shine): one light runs clockwise round
  the heart, a lap every 3s at a steady pace, never stopping: a white head, a tail fading over a third of the way
  round, a close and a wide glow; it fades out where the tube goes behind the cross and is hidden there for about a
  quarter of each lap. Mint and green on the light logo, orange on the dark one. On the splash (web and Flutter)
  the Welcome page's top bar and the side menu's heart (2 Jan 2027, `markOnly`); the footer's logo stays still; gone (not frozen) with less motion. The web's is
  pure CSS (`.logo-beam`: a conic gradient turning behind a mask of the heart's tube). The heart's curve, the turn's
  centre (203, 151) and the end fades are in both `LogoBeam` and `web/index.html`; keep them in step. Widget tests
  that `pumpAndSettle` a page showing it need `debugLogoBeamStill` (each package's `test/flutter_test_config.dart` sets it). Every splash runs on one clock
  (`HealthProSplash.phaseOf`; the web page tells it how long its own has run, `healthProSplashTime`), so the web's
  handing over to Flutter's carries on rather than starting again, and the Welcome page's splash is never swept in
  by `PageReveal` (only the page is): on a reload it looked like loading twice. Images are WebP made from
  `packages/health_pro_core/tool/brand/` by `cd packages/health_pro_core && flutter test tool/brand_images.dart`
  (needs `cwebp`). If the logo changes, update the web, Android and iOS launch screens too, and
  delete replaced files. The same tool makes `web/share.png` (the green logo on the mint-white, 1200 x 630): the picture a shared link
  shows, from the Open Graph tags in `web/index.html`.
- **Browser bar:** once the app runs, `HealthProApp`'s `color` sets the page's theme-color: cream in the light theme
  (white during the splash, navy when it opens in the dark; the dark theme as before).
- **Mockups from the user are style only:** copy the look, keep the existing fields and flow.

---

## 13. Development: setup, commands, tests

**Setup:** `flutter pub get` at the root. `apps/health_pro_app/env.json` (gitignored; written by the Supabase deploy,
or copy `env.example.json` and fill in the Project URL and anon key).

| Task | Command (from the repo root) |
|---|---|
| Run the website | `./scripts/run_web.sh` (localhost:3000; `3001` as an argument; `SERVE_ONLY=1` to just serve; opens your own Chrome, since on a Mac Flutter's Chrome window (`FLUTTER_CHROME=1`) can never get a location) |
| Run on a phone | `cd apps/health_pro_app && flutter run --dart-define-from-file=env.json` |
| Analyze (0 issues today) | `flutter analyze` |
| Dart tests, one package | `(cd packages/gym_membership && flutter test -r failures-only)`; same for `packages/health_pro_core`, `packages/sales_counter`, `apps/health_pro_app` |
| One test file | `flutter test -r failures-only test/<name>_test.dart` inside the package |
| Database rules | `scripts/test_database.sh 2>&1 \| grep -E 'FAIL\|ERROR\|PASSED'` (throwaway local Postgres; applies every migration twice) |
| Edge Functions | `deno test tests/functions/` |
| Release web build | `bash scripts/build_web.sh` |

VS Code launch configs: "Health Pro (website)", "Health Pro (website, port 3001)", "Health Pro (phone)".

**Database tests** (`tests/database/`): access, ai, app_errors, class_days, class_emails, coaching, delete_member,
follow_ups, inventory, money, organisation_types, organisations, pauses_receipts, payments, people, profile_photo,
profile, push, registration, sales_counter, scenario (memberships end to end), theme, trainers (+ `supabase_stub.sql`). A new test
file must be added to `scripts/test_database.sh`.

**Function tests** (`tests/functions/`): ask_ai, ask_health_pro, class_emails, draft_plan, fcm, smtp,
web_push (checked against RFC 8291's example), workers_ai.

Test only what you changed while working; run the full suites before calling a feature done.

---

## 14. Deploying and releasing

Deploys need the user's tokens, so **the user runs them**.

- **Supabase:** `SUPABASE_ACCESS_TOKEN=sbp_... SUPABASE_DB_PASSWORD=... scripts/deploy_supabase.sh`. Applies new
  migrations, deploys Edge Functions, pushes `config.toml` auth settings, writes `env.json`. Add the feature env vars
  (Google, VAPID, FCM, SMTP, Cloudflare AI) to turn those on. Uses the Session pooler (works without IPv6). The auth
  step fails on the free tier until SMTP is set up; migrations and functions go first anyway.
- **Website:** Cloudflare Pages project `myhealthpro`. Every push to `main` builds and publishes it (build command
  `bash scripts/build_web.sh`, output `apps/health_pro_app/build/web`, env `SUPABASE_URL`, `SUPABASE_ANON_KEY`,
  optional `VAPID_PUBLIC_KEY`). From a computer: `CLOUDFLARE_API_TOKEN=... scripts/deploy_web.sh`, on `main` only (it
  publishes the live site, so it stops on any other branch). Other branches get
  preview URLs (`<branch>.myhealthpro.pages.dev`, same database; sign-in works there through the
  `*.myhealthpro.pages.dev` redirect URLs; Cloudflare Access asks for a login code). The green theme is on `main`
  since 8 Dec 2026; the navy-and-gold look before it is kept on branch `original-theme`. While the green theme was on
  its own branch it got its own site, https://myhealthpro-green.pages.dev (Cloudflare Pages project `myhealthpro-green`,
  production branch `new-theme`, the same database). A new
  domain must also go into `site_url` or `additional_redirect_urls` in `supabase/config.toml`, the same on every
  branch (`scripts/deploy_supabase.sh` sends the list of the branch it runs on).
- **Backups:** `scripts/backup_supabase.sh [folder]` (read-only; `database.dump`, `accounts.sql`, `files/`; needs
  `postgresql@17`). Weekly and before every migration. Restore: accounts, then `pg_restore`, then redeploy, then
  upload files, then point `env.json` at the new project.
- **First admin:** sign up, then in the SQL editor `update public.profiles set role = 'admin' where email = '...';`.
- **Test accounts:** run `supabase/test_users.sql` (all code `123456`): `test.superadmin@`, `test.admin@`,
  `test.owner@`, `test.manager@`, `test.frontdesk@`, `test.trainer@`, `test.member@example.com`, plus
  `test.<role key>@example.com` per custom role; "Health Pro Test Gym". Remove before launch with
  `supabase/test_users_remove.sql`.
- **Old accounts without a code:** run `supabase/default_code_for_old_users.sql` once.
- **Daily jobs missing?** `select * from cron.job;` and re-schedule with the cron lines in 8.11.
- **Android/iOS:** id `bt.healthpro.app`; add a release signing key (Android) and set the team in Xcode (iOS).
- **Legal:** `/#/privacy` and `/#/terms`. Set `LegalInfo.contactEmail` in `legal/legal_pages.dart` before
  publishing; update them and `LegalInfo.updated` when data collection changes.
- **App errors:** release builds report unhandled errors (`report_app_error` → `app_errors`); once per kind per run,
  ten at most; lost connections aren't sent.

---

## 15. Rules for every change

- **Token use:** don't explore to get oriented; use the map in section 2, `grep -rn` for the symbol, then read only
  those lines. Trim command output. Don't re-read a file you just edited. No subagents for what a grep answers.
- **Formatting:** never run `dart format` on folders or files you didn't create. Hand-formatted, long lines (~120–150
  columns). Lints: single quotes, declared return types, no `print`.
- **Migrations:** never edit an applied one; add a new file with the next timestamp; safe to re-run. Cover DB changes
  in `tests/database/*_test.sql`.
- **Membership expiry:** same date N months later; keep Dart and SQL in step (8.1).
- **Never rename:** the `sportshub:` QR prefixes, the Supabase `project_id`, the `@sportshub.bt` test emails.
- **Naming:** user-facing name is "Health Pro". No grounds, no tournaments. People see "organisation" (and "branch"
  for one of its places), never "venue"; code and the database keep `venue`.
- **Generic types:** `gymModuleRuns(venue)` / `venues.module_key = 'gym_membership'`, never the 'gym' type. New types
  come from the master, not code.
- **Menu:** gym pages go in `gym_navigation.dart`, never straight into the core sidebar. Gate pages and actions with
  `access.can(...)`.
- **No mock data** in the app. Don't change routes, permissions, API or database unless asked.
- **Assets:** when new logos or assets replace old ones, delete the old files.
- **Secrets:** never read or print `deploy.local.sh` or `env.json`.
- **Git:** commit or push only when asked. A push to `main` publishes the website.
- **Docs:** update this file whenever a feature, route, table, permission or rule changes.

---

## 16. Adding a new module

1. `packages/<module>` depending only on `health_pro_core`; add it to the root workspace list and the app's
   `pubspec.yaml`.
2. `class XModule extends HealthProModule` with `key`, `name`, `icon`, `color`, `navigation`, routes, and optionally
   `buildOverviewCard`; add one line to `apps/health_pro_app/lib/main.dart`. Menu, Overview and My services pick it up.
3. A migration: its tables (linked to `venues`), RLS, functions, permissions, and
   `insert into public.app_modules (key, name, is_enabled, sort_order) values ('<key>', '<Name>', false, 30);`
4. Point service types at it (`venue_types.module_key`), test as an admin, then turn it on.

Note: coaching (measurements, goals, plans, nutrition) is already built **inside** the gym module. A separate
coaching module does not exist.

---

## 17. Migration index

All in `supabase/migrations/`, applied in order.

| Date | Migrations |
|---|---|
| 7 Nov | `core`, `ground_booking` (removed later), `gym_membership` |
| 8 Nov | `masters_and_access`, `master_locations_data` (never open), `gym_permissions`, `gym_registration`, `gym_package_expiry` |
| 9 Nov | `gym_check_in_by_phone`, `gym_unique_active_phone` |
| 11 Nov | `organisations_and_roles` |
| 14 Nov | `ai_assistant`, `ai_public_assistant`, `ai_public_cap` |
| 15 Nov | `people_and_join_requests`, `gym_payments_and_settings`, `venue_profile`, `trainers`, `push_notifications`, `health_pro_names_and_desk_payments` |
| 16 Nov | `remove_ground_booking`, `bank_account_and_gym_trainers`, `gym_payment_qr`, `public_trainer_profiles`, `trainer_schedule_conflicts`, `once_daily_trainer_attendance`, `gym_trainer_inactive`, `trainer_leave_gym_notifies`, `public_gym_added_trainers`, `venue_promo_video` |
| 17 Nov | `profile_theme_colours` |
| 18 Nov | `profile_photos`, `app_errors`, `gym_membership_pauses`, `payment_receipts`, `my_gyms_pauses_receipts`, `gym_audit_log`, `gym_enquiries`, `gym_follow_ups`, `gym_inventory`, `gym_discounts`, `gym_expenses`, `gym_progress_and_plans`, `gym_classes`, `gym_class_account_members`, `gym_account_members_to_register`, `gym_open_classes`, `my_class_bookings`, `gym_classes_permission`, `ai_public_per_account`, `gym_sample_suppliers` |
| 19 Nov | `class_emails`, `class_change_notices` |
| 21 Nov | `profile_photos_in_lists`, `gym_classes_right_keeps_timetable`, `gym_classes_book_and_register` |
| 22 Nov | `native_push`, `class_booking_tells_desk`, `gym_goals_and_diet`, `coaching_nudges_and_plan_drafts`, `gym_delete_member` |
| 23 Nov | `gym_class_days` |
| 27 Nov | `organisation_types`, `service_type_display`, `organisation_service_type` |
| 28 Nov | `more_service_types`, `test_services`, `biking_organisations_to_verify` |
| 2 Dec | `health_pro_reviews`, `sample_app_reviews` |
| 7 Dec | `notify_team_of_reviews` |
| 8 Dec | `organisation_plans`, `first_organisation_plans`, `profile_theme_mode` |
| 10 Dec | `sales_counter`, `sales_drawer_pins`, `subscription_income` |
| 11 Dec | `organisation_billing`, `roles_by_permission`, `sales_messages_by_right`, `organisation_members`, `organisation_wording`, `sales_customers`, `sales_member_list` |
| 13 Dec | `credit_payments`, `service_catalogue` |
| 22 Dec | `sales_gst` |
| 24 Dec | `office`, `office_team` |
| 28 Dec | `expenses_every_money_out` |
| 29 Dec | `income_book` |
| 31 Dec | `split_payments`, `receivables`, `split_by_method`, `payables`, `discount_percent`, `credit_details`, `credit_by_account`, `problem_reports`, `asset_depreciation`, `purchases`, `stock`, `accounts`, `stock_pages`, `goods_stock_right`, `purchases_to_sell`, `part_payments`, `part_payment_due`, `excel_import`, `asset_import`, `app_access_name`, `app_access_permission`, `long_lists` |
| 1 Jan 2027 | `items_track_stock`, `items_unit_and_reorder`, `items_and_stock`, `sales_categories`, `gst_reports`, `gst_memberships`, `gst_in_prices`, `raise_prices_by_gst`, `returned_assets_not_sold` |

123 files. The next one takes the next timestamp after `20270101000009`.

---

## 18. Known gaps and stale documents

**Open items**
- Native push: Firebase project, APNs key upload and a real-device test are still to do.
- Sign in with Apple is needed before the iOS app can be approved.
- SMTP, Google sign-in, VAPID keys and Cloudflare AI must be switched on for the live project (see 10 and 14).
- Before launch: remove test accounts and the 39 "(Test)" places; set `LegalInfo.contactEmail`; add signing keys.
- UI is English only; the AI understands little Dzongkha.

**Answered questions** (left open in the older split docs)
- Free trials are part of an enquiry (`gym_enquiries`, 1–30 days), not a package or a separate table.
- No offline PWA cache: intentional, so every visit gets the newest app.
- Web Push encryption is tested against RFC 8291's own example in `tests/functions/web_push_test.ts`.
- Coaching and nutrition are built inside the gym module.

**Other documents**
- `README.md` keeps the step-by-step setup and deploy guides; its stale parts (Cloudflare project name, inventory,
  colours, menu names) were fixed on 2 December 2026.
- `docs/archive/` holds the older split docs generated before this file. They are out of date (they list inventory as
  a gym feature and call coaching "planned but not built"): don't use them.
- `docs/features.md`, `docs/Health_Pro_Features.docx` and the script that built it were removed; section 7 here
  replaces them.
