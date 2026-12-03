# Gym Membership Service Documentation

## 1. Purpose and Overview

### What the Service Does
The Gym Membership service (`gym_membership`) is the primary and currently only module in Health Pro. It handles the complete lifecycle of member management for health and wellness venues (gyms, pools, cycling clubs, wellness centres, etc.). Despite the name "gym", this module runs **every organisation type** via the `venue_types` master data - the module key is `gym_membership` and venues set `module_key = 'gym_membership'`.

### Why It Exists
- Provides a unified platform for any health/fitness business in Bhutan to manage members, packages, check-ins, classes, trainers, and business operations
- Single QR code per person works across all venues
- Integrated payments (desk + online), reminders, analytics, and AI assistance
- Multi-venue organisations with shared roles and permissions

### Responsibilities & Boundaries
| In Scope | Out of Scope |
|---|---|
| Member registration & profiles | Ground/tournament booking (removed) |
| Package sales, renewals, pauses | Equipment maintenance tracking |
| Check-in (QR, scanner, code) | Staff payroll (only expenses) |
| Class timetable & bookings | Tax/accounting compliance |
| Trainer verification & schedules | Marketing campaigns |
| Owner/manager dashboards & reports | Inventory purchasing (view-only) |
| Online payments via bank QR | Member-to-member messaging |
| WhatsApp reminders & notifications | |
| Ask AI for operational questions | |
| Body measurements, goals, plans | |

## 2. Functional Requirements

### Member-Facing Features
- **Join any venue**: Scan venue QR → choose package → send join request
- **Personal QR code**: Universal `healthpro:member:<token>` works at all joined venues
- **My Dashboard** (`/my-qr`): QR code, details, notifications, joined venues with package status
- **My Services** (`/gyms/my`): Full venue profile + membership details per venue
- **Class booking**: Up to 2 weeks ahead, members-only or open classes
- **Progress tracking**: Weight, measurements, BMI, goals, charts
- **Workout/Diet plans**: From trainer, with AI draft assistance
- **Online payment**: Bank QR + journal number → desk confirms
- **Receipts**: Last 10, print/share/WhatsApp
- **Reviews**: Rate venue and trainers

### Front Desk Features (`gym.members`, `gym.check_in`, `gym.register`, `gym.payments`)
- **Register Member**: Full form (name, contact, address, medical, photo) + package sale
- **Check-in**: Camera QR, USB scanner, manual code → shows photo, days left, medical notes
- **Member Management**: Search, filter (status), sort, table/cards, Excel export
- **Member Page**: Edit details, new QR card, receipts, history, progress, assign trainer
- **Renew**: Starts on expiry date (no drift) or today if expired
- **Pause**: 1-180 days with reason, auto-extends package + renewals
- **Delete Member**: Soft delete (keeps history), red warning if active/paused/future
- **Join Requests**: Approve (pre-filled register) or decline with note
- **Payment Claims**: Verify JRN with bank → confirm/reject
- **Enquiries & Trials**: Log walk-ins, schedule follow-ups, free trials
- **Class Bookings**: View daily bookings, book/remove members
- **Trainer Verification**: Check certificates, verify/decline
- **Gym QR Code**: Print for display
- **Reports & Analytics**: New members, visits by day/hour, renewal rate, package mix, regular members
- **Ask AI**: 25 questions/day (operational, no money data)

### Trainer Features (`gym.trainers`)
- **Profile**: Name, bio, specialties, experience, photo, certificates
- **Apply to venues**: Request verification at gyms
- **Weekly schedule**: Per venue, no overlap across venues
- **Attendance**: QR scan at check-in or "Mark arrived" (1/day/venue)
- **My Members**: Assigned members with package, weight, plans
- **Record progress**: Measurements, goals for assigned members
- **Create plans**: Workout/diet, from templates, AI draft (10/day)
- **Reviews**: Receive star+comment reviews from members

### Manager Features (All front desk + `gym.plans`, `venue.income`, `gym.inventory`)
- **Packages & Prices**: Create/edit plans, see members per plan, times sold
- **Offers & Discounts**: Percentage/amount offers, monthly discount report
- **Class Timetable**: Weekly classes + one-date overrides (change/cancel single date)
- **Payments & Income**: 12 months, by method, every payment with receipt, Excel export
- **Expenses & Profit**: Categories, monthly P&L, 12-month comparison, Excel export
- **Suppliers**: View items/stock from connected systems (DummyJSON test)
- **Staff Management**: Add staff, assign roles, create accounts
- **Gym Settings**: Profile, map, hours, facilities, media, payment QR
- **Membership Settings**: Bank QR, reminder days, join request handler (desk vs owner/managers)
- **Activity Log**: Immutable audit trail (filter by kind/who/name)
- **Ask AI**: Includes money questions (revenue by method, etc.)

### Owner Features (All manager + `venue.roles`, `organisations.manage` at org level)
- **Register New Venue**: Choose service type from master, auto-suggests facilities
- **Roles & Permissions**: Customize platform roles, create organisation roles
- **Getting Started Checklist**: On new venue dashboard
- **Multi-venue**: Switch between venues in menu

### Admin Features (Platform level)
- **Module toggle**: Turn gym_membership on/off
- **Venue verification**: Approve/reject new registrations
- **Service types**: Manage 18+ venue types (icon, color, facilities, order)

## 3. Business Logic

### Core Rules (See COMMON_BUSINESS_RULES.md for full details)
- **Package expiry**: Same date N months later, both ends inclusive
- **Renewal starts on expiry date**: Prevents date drift
- **Pause extends package end**: Renewals after pause also shift
- **Check-in validation**: Active package covering today + not paused
- **QR codes**: Universal person QR + legacy gym/account QR support
- **Receipt numbering**: Sequential per gym (1, 2, 3...)
- **One pending online payment**: Per member per gym
- **JRN uniqueness**: Per gym (desk or online)
- **Class booking**: 2 weeks ahead, before start, max places enforced
- **One-date class overrides**: Change/cancel single occurrence with note
- **Trainer attendance**: 1 record/gym/day, verified trainers ≠ member check-in

### Validation Requirements
- **Register Member**: All form fields required, photo required (webcam/upload), package + months (1-24) + amount paid
- **Renew**: Package selection, months, amount, offer optional with reason
- **Pause**: Start date (today/future), days (1-180), reason required
- **Delete**: Confirmation tick if active/paused/future package; online payment must be resolved first
- **Online Payment**: Package, months, JRN (unique at gym), amount
- **Class Booking**: Package covers date, not paused, places available
- **Trainer Schedule**: No time overlap across venues

### Calculations
- **Package price**: `gym_package_price(plan_id, months)` = `price_per_month × months`
- **Discount amount**: Percentage of list price OR fixed amount
- **Price range**: Min/max of active plan prices (calculated, not typed)
- **BMI**: Weight / (height/100)² with WHO bands
- **Daily calories/protein**: From goal (target weight, date, activity level)

## 4. User Roles and Permissions

### Venue Staff Roles (Default)
| Role | Permissions |
|---|---|
| **Owner** | ALL venue permissions (always, cannot be reduced) |
| **Manager** | `venue.edit`, `venue.staff`, `venue.roles`, `venue.income`, `gym.members`, `gym.payments`, `gym.check_in`, `gym.plans`, `gym.register`, `gym.trainers`, `gym.inventory` |
| **Front Desk** | `gym.check_in`, `gym.members`, `gym.register`, `gym.payments`, `gym.plans` (view), `gym.trainers` (verify) |
| **Trainer** | `gym.check_in`, `gym.members` (view), `gym.trainers` (verify) + `trainer_links` access |

### Role Customization
- **Platform-wide roles**: Apply to all organisations (managed by Health Pro team)
- **Organisation overrides**: Disable platform role, add/remove permissions
- **Organisation roles**: Created by org, only at their venues
- **Permission assignment rule**: Can only grant permissions you have at ALL venues

### Access Control in Code
```dart
// UI gating
if (access.can(GymPermissions.members)) { ... }

// Route guard
RouteGuard(
  requiredPermission: GymPermissions.checkIn,
  venueId: venueId,
  child: CheckInScreen(),
)

// Repository: RPC functions check server-side
await supabase.rpc('gym_register_member', params: {...});
// Function: IF NOT has_venue_permission(p_venue_id, 'gym.register') THEN RAISE...
```

## 5. Workflow

### Member Registration Flow
```
1. Front Desk → Register Member
2. Fill form: Personal details, address (dzongkhag/gewog/village), medical, emergency contact
3. Take photo (webcam/phone) or upload
4. Select package, months (1-24), amount paid
5. Select offer (optional) or enter discount + reason
6. Save → gym_register_member RPC
   - Creates person (if new) or links existing
   - Creates gym_member + gym_subscription + payment
   - Generates member_code (6-char) + QR token
7. Success page: QR card (Download/Share/WhatsApp) + Receipt
```

### Check-In Flow
```
1. Front Desk → Check-in
2. Scan QR (camera/USB) or type 6-char code
3. gym_check_in_member / gym_check_in_by_code RPC
4. Returns:
   - Checked in: photo, days left, medical notes
   - Not checked in: reason (expired, paused, not member, payment pending)
   - Trainer QR: "Trainer arrived" with today's times
5. If not member: "Add to this gym" → Register Member pre-filled
```

### Renewal Flow
```
1. Member page → Renew
2. Select package, months, amount
3. Offer/discount optional
4. gym_renew_member RPC
   - New subscription starts on current end date (or today if expired)
   - Creates payment record
5. Receipt opens automatically
```

### Pause Flow
```
1. Member page → Pause
2. Start date (today/later), days (1-180), reason
3. gym_pause_member RPC
   - Subscription end_date += days
   - Creates gym_membership_pauses record
4. Member notified (if has app)
5. Resume early: gym_resume_member → unused days added back
6. Take back (before start): gym_resume_member → cancels pause
```

### Join Request Flow
```
1. Member scans gym QR → gym page with ?join=1
2. "Ask to join" → package + months + note
4. gym_join_requests created (pending)
5. Notification to desk (or owner/managers per settings)
6. Desk: "Add" → pre-filled Register Member → save = approve
   OR "Decline" with note
7. Member notified; gym appears in My Services
```

### Class Booking Flow
```
1. Member: My Services → Classes → Book (up to 2 weeks ahead)
2. gym_book_class RPC
   - Checks: package covers date, not paused, places < max
   - Creates booking (lock prevents overbooking)
3. Email + notification sent
4. Desk sees booking in Training → Classes
5. Desk can book/remove members
6. Class change/cancel: notification + email to booked members
```

### Online Payment Flow
```
1. Member: My Dashboard → Pay online
2. Select package, months → see gym's bank QR
3. Pay in bank app → enter JRN
4. gym_claim_payment RPC → creates claim (pending)
5. Desk notified → "Payments to confirm"
6. Desk verifies JRN with bank
7. Confirm: gym_confirm_payment_claim → creates subscription + payment (method: bank)
   Reject: gym_reject_payment_claim → member notified with note
```

## 6. Database

### Key Tables (See DATABASE_SCHEMA.md for full schema)
| Table | Purpose |
|---|---|
| `gym_members` | Registered members at a venue |
| `gym_subscriptions` | Member packages (memberships) |
| `gym_plans` | Package definitions (name, price/month) |
| `gym_offers` | Discount offers |
| `gym_check_ins` | Member check-in records |
| `payments` | All payments (desk + online) |
| `gym_payment_claims` | Online payment claims |
| `gym_classes` | Weekly class timetable |
| `gym_class_days` | One-date overrides |
| `gym_class_bookings` | Member class bookings |
| `gym_trainers` | Trainer verification at venue |
| `trainer_slots` | Trainer weekly schedule |
| `trainer_links` | Member ↔ Trainer assignments |
| `trainer_reviews` | Member reviews of trainers |
| `gym_body_measurements` | Weight, height, body fat, tape measurements |
| `gym_member_goals` | Fitness goals (target weight, calories, protein) |
| `gym_member_plans` | Workout/diet plans |
| `gym_foods` | Shared food database |
| `gym_inventory_items` | Gym's own inventory |
| `gym_inventory_moves` | Stock history |
| `inventory_suppliers` | Connected suppliers |
| `gym_enquiries` | Walk-in/call enquiries |
| `gym_join_requests` | App join requests |
| `gym_member_messages` | WhatsApp/message log |
| `gym_activity_log` | Immutable audit trail |
| `gym_membership_pauses` | Pause records |
| `gym_expenses` | Gym expenses |
| `ai_questions` | Ask AI question tracking |

### Important Fields
- `gym_members.member_code`: 6-char code for manual check-in
- `gym_members.person_id`: Links to universal `people` table
- `gym_subscriptions.list_price`: Plan price × months (calculated)
- `gym_subscriptions.discount_amount` + `discount_reason`: For receipts
- `payments.receipt_no`: Sequential per venue
- `gym_class_days`: One-date overrides (cancel/change single occurrence)
- `trainer_slots`: No overlap across venues enforced

### Relationships
- `venues (1) ──< gym_members (>1)`
- `gym_members (1) ──< gym_subscriptions (>1)`
- `gym_subscriptions (1) ──< payments (>1)`
- `gym_subscriptions (1) ──< gym_membership_pauses (>1)`
- `people (1) ──< gym_members (>1)` [person at multiple gyms]
- `gym_trainers (1) ──< trainer_slots (>1)`
- `gym_trainers (1) ──< trainer_links (>1)`
- `gym_classes (1) ──< gym_class_days (>1)`
- `gym_classes (1) ──< gym_class_bookings (>1)`

### Constraints
- RLS on every table
- SECURITY DEFINER functions for all mutations
- Unique JRN per venue (`gym_payment_claims.journal_number` + `payments.journal_number`)
- Class booking places enforced under advisory lock
- Trainer schedule overlap prevented by constraint

## 7. API Specifications

### Database Functions (RPC)
See API_OVERVIEW.md for complete list. Key functions:
- `gym_register_member` - Register + package + payment
- `gym_renew_member` - Renew subscription
- `gym_check_in_member` / `gym_check_in_by_code` - Check-in
- `gym_pause_member` / `gym_resume_member` - Pause management
- `gym_delete_member` - Soft delete
- `gym_save_settings` / `gym_save_offer` / `gym_save_class` - Configuration
- `gym_claim_payment` / `gym_confirm_payment_claim` / `gym_reject_payment_claim` - Online payments
- `gym_decide_trainer` - Trainer verification
- `gym_trainer_check_in` / `gym_mark_trainer_arrived` - Trainer attendance
- `gym_move_stock` - Inventory
- `gym_daily_maintenance` / `gym_birthday_wishes` / `gym_coaching_nudges` - Daily jobs

### Edge Functions
- `ask-ai` - Gym staff questions (25/day)
- `send-push` - Push notifications (triggered by notifications insert)
- `send-email` - Class emails (triggered by email_outbox insert)
- `draft-plan` - AI draft workout/diet (10/day)
- `supplier-catalog` - Supplier API proxy

### Authentication
- All via Supabase anon key (JWT auto-attached)
- RLS enforces data access
- RPC functions check `has_venue_permission()`

## 8. Frontend Implementation

### Key Screens (`packages/gym_membership/lib/src/screens/`)
| Screen | Route | Purpose |
|---|---|---|
| `MembersScreen` | `/gyms/:venueId/members` | List with search, filter, sort, export |
| `RegisterMemberScreen` | `/gyms/:venueId/register` | Full registration form + photo |
| `GymMemberScreen` | `/gyms/:venueId/members/:memberId` | Member details, renew, pause, delete |
| `CheckInScreen` | `/gyms/:venueId/check-in` | QR scan, USB scanner, manual code |
| `JoinRequestsScreen` | `/gyms/:venueId/requests/join` | Approve/decline join requests |
| `PaymentClaimsScreen` | `/gyms/:venueId/requests/payments` | Confirm/reject online payments |
| `EnquiriesScreen` | `/gyms/:venueId/requests/enquiries` | Log enquiries, trials, follow-ups |
| `StaffPlansScreen` | `/gyms/:venueId/manage/plans` | Packages & prices |
| `OffersScreen` | `/gyms/:venueId/manage/offers` | Discount offers |
| `StaffClassesScreen` | `/gyms/:venueId/training/classes` | Timetable + bookings |
| `ClassTimetableScreen` | `/gyms/:venueId/manage/classes` | Weekly + one-date overrides |
| `PaymentsIncomeScreen` | `/gyms/:venueId/manage/income` | 12 months, by method, export |
| `ExpensesProfitScreen` | `/gyms/:venueId/manage/expenses` | Categories, P&L, export |
| `SupplierScreen` | `/gyms/:venueId/manage/inventory/suppliers` | View-only supplier catalog |
| `GymSettingsScreen` | `/gyms/:venueId/manage/settings` | Profile, hours, facilities, media |
| `MembershipSettingsScreen` | `/gyms/:venueId/manage/membership-settings` | Bank QR, reminders, join handler |
| `ActivityLogScreen` | `/gyms/:venueId/manage/activity-log` | Filterable audit trail |
| `ReportsScreen` | `/gyms/:venueId/manage/reports` | Analytics dashboard |
| `AskScreen` | `/gyms/:venueId/manage/ask` | Ask AI chat |
| `TrainerProfileScreen` | `/gyms/trainer` | Trainer's own profile |
| `TrainerWeekScreen` | `/gyms/trainer/week` | Weekly schedule |
| `TrainerMyMembersScreen` | `/gyms/trainer/my-members` | Assigned members + plans |
| `GymTrainerScreen` | `/gyms/:venueId/training/trainers` | Verify trainers, attendance |
| `GymListScreen` | `/gyms` | Public venue list (filter, sort, map) |
| `GymDetailsScreen` | `/gyms/:venueId` | Public venue profile |
| `MyGymScreen` | `/gyms/my` | Member's venue view + membership |
| `MyDashboardScreen` | `/my-qr` | QR code, details, joined venues |

### UI Patterns
- **AppPage** with **PageActions** for top-bar buttons
- **ServiceNav** (`GymNavigation`) builds menu sections with `access.can()` gates
- **AsyncValueView** for loading skeletons (via `LoadingSkeleton`)
- **DashboardKit**: ConsoleCard, ConsoleKpi, ConsoleLineChart, ConsoleBarChart, ConsoleRing
- **runAction** for feedback (success/warning floating bar)
- **Art3D** for menu icons (3D Fluent Emoji)
- **Motion**: FadeSlideIn.staggered, HoverLift, AnimatedCount
- **PhoneSized** for responsive sizing
- **Reduce motion** respected globally

### State Management
- **Riverpod providers** for data (repository → provider → screen)
- **CurrentGym** provider for venue context (switcher in menu)
- **Access** provider for permission checks

## 9. Backend Implementation

### Repository (`packages/gym_membership/lib/src/data/gym_repository.dart`)
- **Single source** for all Supabase calls
- **Methods**: getMembers, registerMember, renewMember, checkIn, pause, resume, delete, getPlans, savePlan, getOffers, saveOffer, getClasses, saveClass, getClassDays, bookClass, getPayments, claimPayment, confirmClaim, rejectClaim, getTrainers, verifyTrainer, trainerCheckIn, getInventory, moveStock, getSuppliers, getEnquiries, saveEnquiry, getJoinRequests, declineJoinRequest, getReports, askAI, draftPlan, getSettings, saveSettings, getActivityLog, getMemberMessages, getMeasurements, saveMeasurement, getGoals, saveGoal, getPlans, saveMemberPlan, getFoods, saveFood, getMealTemplates, saveMealTemplate

### Models (`gym_models.dart`)
- Freezed classes with JSON serialization
- Relations: `GymMember.person`, `GymMember.currentSubscription`, `GymSubscription.plan`, `GymClass.trainer`, etc.

### Module Entry (`gym_module.dart`)
- Implements `HealthProModule`
- `key = 'gym_membership'`
- `basePaths = ['/gyms']`
- `venueKinds` from `service_types` where module supports
- `navigation()` → `GymNavigation`
- `buildOverviewCard()` → stats card (members, ending soon, revenue)
- `managerMenuItems()` → Manage menu items
- `buildWelcome()` → public landing page

### Routes (`gym_routes.dart`)
- All `/gyms/*` routes
- Wrapped in `RouteGuard` with permission checks
- Public routes: `/gyms`, `/gyms/:venueId`, `/trainers/:trainerId`

### Permissions (`gym_permissions.dart`)
- Constant strings matching database `permissions.key`

## 10. Dependencies

### Depends On (health_pro_core)
- `HealthProModule` contract
- `PlatformShell`, `ServiceNav`, `AppPage`, `PageActions`
- `access.can()`, `Access` provider
- `venues` (Venue model, repository)
- `people` (Person QR, `my_person`)
- `auth` (sign-in, account)
- `theme` (BrandColors, AppTheme, PhoneSized)
- `widgets` (DashboardKit, Motion, AsyncValueView, runAction, Art3D, etc.)
- `router` (AppRouter, RouteGuard)
- `notifications` (bell, in-app)
- `push` (push notifications)
- `payments` (payment infrastructure)
- `admin` (admin screens)
- `utils` (helpers)

### Services That Depend On This
- **None currently** (only module)
- Future modules (coaching, etc.) would be independent

### Shared Components
- `people` table (universal person + QR)
- `venues` table (venue profile, module_key)
- `organisations` (multi-venue business)
- `roles`/`permissions` (RBAC)
- `notifications` + `push_devices` (notifications)
- `app_modules` (module registry)

## 11. Notifications and Integrations

### In-App Notifications
- Table: `notifications` (person_id, title, body, data, read_at)
- Bell icon at top of every page
- Types: join request, payment claim, payment confirmed/rejected, package ending, pause/resume, removed, class booking/change/cancel, trainer assigned/changed, review, birthday

### Push Notifications
- Trigger: `AFTER INSERT ON notifications` → `pg_net` → `send-push` Edge Function
- Web Push: VAPID + RFC 8291 (WebCrypto)
- Native: FCM HTTP v1
- Devices: `push_devices` (web endpoint / FCM FID)
- Deduplication: One per 15 min per person

### WhatsApp Integration
- **Reminders**: Button on dashboard "Ending soon" + Members "Ending in 7 days/Ended" + member page
- **Birthdays**: Button on member page (on birthday)
- **Tracking**: `gym_member_messages` logs each send; "Reminded yesterday" for 7 days
- **Mechanism**: Opens WhatsApp with pre-filled message (wa.me link)

### Email Integration (Class Emails)
- Trigger: Class booking/change/cancel → `private.email_outbox` → `send-email` Edge Function
- SMTP: TLS port 465 only
- Template: Class details, gym info, map link, phone
- Recipient: Account email OR member email from desk

### Ask AI (Cloudflare Workers AI)
- **Gym staff**: `ask-ai` Edge Function (25/day)
- **Public**: `ask-health-pro` Edge Function (15/day/account, 150/day visitors)
- **AI role**: Decides which report answers question
- **App executes**: Report runs with user's permissions
- **Privacy**: Only question text sent to Cloudflare

### Draft Plan AI
- `draft-plan` Edge Function (10/day)
- Input: Member measurements + goal (no name/phone/medical)
- Output: Drafted workout/diet plan text

### Supplier Catalog
- `supplier-catalog` Edge Function
- Adapters in `catalog.ts` per supplier API kind
- Currently: DummyJSON test (sports accessories, USD)
- Real suppliers: Add adapter + migration + secret token

### Maps
- **OpenStreetMap**: Free tiles (no key) for venue maps
- **Directions**: Opens Google Maps
- **Note**: For high traffic, migrate to MapTiler/Stadia (change `MapTiles` in `venue_map.dart`)

### External Auth
- **Google OAuth**: Configured in Supabase, same account as email+code

## 12. Edge Cases and Error Handling

### Known Limitations
- **No waitlist** for full classes
- **No recurring payments** (manual renew only)
- **Inventory purchasing** not in Health Pro (view-only supplier catalog)
- **Trainer payroll** not tracked (only expenses category)
- **Multi-language**: UI English only; AI limited Dzongkha
- **Offline**: PWA has no cache (every visit gets latest)

### Failure Scenarios
| Scenario | Handling |
|---|---|
| Check-in with expired package | Refused, shows "ended on [date]", Renew button |
| Check-in with paused membership | Refused, shows "paused until [date]" |
| Check-in with pending online payment | Shows payment pending, desk can confirm/reject |
| Duplicate JRN (desk or online) | Rejected by DB constraint |
| Overbook class | Prevented by advisory lock |
| Pause > 180 days | Validation error |
| Delete member with active package | Red warning, requires confirmation tick |
| Delete member with pending payment | Must confirm/reject payment first |
| Trainer schedule overlap | Prevented by constraint |
| Ask AI rate limit exceeded | "Today's free AI questions are used up" |
| Push notification fails | Logged, doesn't block in-app notification |
| Email send fails | Retried 3x over 2 days, then cleared after 30 days |

### Important Exceptions
- **Owner bypasses all permission checks** at their venues
- **Super admin** bypasses all checks everywhere
- **Legacy account QR** (`sportshub:member:<account_id>`) still works for migrated members
- **Account-created members** (pre-migration) moved via `gym_register_account_members()`
- **Test services**: 39 "(Test)" venues for live testing (removable via SQL)

## 13. Implementation Status

### Implemented Features
✅ Member registration (form, photo, package, QR, receipt)
✅ Check-in (QR, scanner, code, trainer QR)
✅ Renewal (expiry-date-based, no drift)
✅ Pause/Resume/Take back (1-180 days, reason)
✅ Delete member (soft, keeps history, warnings)
✅ Join requests (approve/decline, notifications)
✅ Online payments (bank QR + JRN, desk confirm/reject)
✅ Class timetable (weekly + one-date overrides)
✅ Class booking (2 weeks, max places, notifications)
✅ Trainer profiles, verification, schedule, attendance
✅ Member ↔ Trainer assignment + history
✅ Trainer reviews
✅ Body measurements + BMI + charts
✅ Goals + calorie/protein calculation
✅ Workout/diet plans + templates + AI draft
✅ Food database + meal templates
✅ Offers & discounts (%, amount, monthly report)
✅ Payments & income (12 months, by method, export)
✅ Expenses & profit (categories, P&L, export)
✅ Inventory (stock in/out/recount, history)
✅ Supplier catalog (view-only, DummyJSON test)
✅ Enquiries & trials (follow-ups, trials, register from enquiry)
✅ Activity log (immutable, filterable)
✅ Gym settings (profile, map, hours, facilities, media)
✅ Membership settings (bank QR, reminders, join handler)
✅ Reports & analytics (new members, visits, renewal rate, package mix, regulars)
✅ Ask AI (staff + public, rate limited)
✅ Push notifications (web + native, VAPID + FCM)
✅ Class emails (SMTP, triggers)
✅ Birthday wishes (daily job + push)
✅ Coaching nudges (daily job + push)
✅ Multi-venue organisations + role customization
✅ Service types master (18+ types, dynamic)
✅ Location master (dzongkhag/gewog/village)
✅ PWA install + web push (iOS 16.4+)
✅ Universal QR code (person-based)

### Partially Implemented
⚠️ **Supplier integration**: Real supplier API adapter pattern ready, awaiting API
⚠️ **Coaching module**: Planned as separate module, nutrition data partially in gym_membership
⚠️ **Multi-language**: Only AI has basic Dzongkha; UI English only

### Pending Features
❌ Waitlist for classes
❌ Recurring/subscription payments
❌ Trainer payroll tracking
❌ Member-to-member messaging
❌ Marketing/promotion tools
❌ Advanced analytics (cohort, retention)
❌ Offline PWA support

### Known Issues
- **Large files**: `members_screens.dart` (1.6k), `gym_welcome_page.dart` (3.5k) - hard to navigate
- **Test data**: 39 "(Test)" venues in production (removable via SQL)
- **Map tiles**: OSM free tiles may need migration for scale
- **Email SMTP**: Required for production (Supabase free tier limited)

## 14. Important Development Notes

### Existing Implementation Decisions
1. **Module key is `gym_membership`** - never rename (QR prefixes, Supabase project_id, @sportshub.bt emails)
2. **Never tie code to 'gym' type** - use `gymModuleRuns(venue)` and `venue.module_key = 'gym_membership'`
3. **New venue types from master** - not code changes
4. **Menu is service-driven** - `GymNavigation` builds `ServiceNav`, never direct in core sidebar
5. **Gate with `access.can()`** - both UI and routes
6. **Light theme default** - LightColors/Brand.pick for light-only colors
7. **Top bar clear** - PageActions at content top, not AppPage actions
8. **Receipt numbering** - Sequential per gym, older payments numbered oldest-first
9. **Activity log trigger** - `gym_audit_log` writes every function change
10. **One QR per person** - `healthpro:member:<token>` universal

### Restrictions to Preserve
- Ground booking removed - don't re-add
- Membership expiry calculation - same date N months later
- `packageEnd`/`renewalStart` (Dart) must match `gym_add_membership`/`gym_renew_member` (SQL)
- Owner always has everything
- Nobody gives permission they don't have
- Service role key ONLY in Edge Functions
- Migrations never edited - new timestamp only

### Areas Requiring Caution
- **Large screen files**: `members_screens.dart`, `gym_welcome_page.dart` - edit carefully
- **gym_repository.dart** (~1k lines) - central Supabase access, test thoroughly
- **Migration safety**: All migrations must be idempotent (safe to re-run)
- **RLS policies**: Changes affect all access - test with each role
- **Daily jobs**: pg_cron schedules at UTC equivalents of Bhutan times
- **QR token regeneration**: Invalidates everywhere - "New card" = new token
- **Pause logic**: Affects subscription end_date + future renewals
- **Class one-date overrides**: Don't affect weekly template
- **Trainer schedule**: No overlap across venues constraint

### Testing Notes
- **Test accounts**: `supabase/test_users.sql` (7 roles, code 123456)
- **Test gym**: "Health Pro Test Gym" (verified, 2 packages)
- **Test services**: 39 "(Test)" venues in 13 dzongkhags
- **Database tests**: `scripts/test_database.sh` (local PostgreSQL)
- **Edge Function tests**: `deno test tests/functions/`
- **Flutter tests**: `flutter test -r failures-only` in each package