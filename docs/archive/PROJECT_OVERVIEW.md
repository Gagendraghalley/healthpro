# Project Overview - Health Pro

## What is Health Pro?
Health Pro is a multi-service health and wellness platform for Bhutan. It provides a single Flutter application (web, Android, iOS) where people sign up once and can join any health/wellness business (gyms, swimming pools, cycling clubs, wellness centres, sports facilities, etc.) with the same account.

## Current State
- **Only module built**: Gym Membership (`gym_membership`)
- **Module runs all organisation types**: Gym, Pool, Cycling, Wellness, etc. via `venue_types` master data
- **Backend**: Supabase only (database, auth, storage, Edge Functions, pg_cron)
- **No other servers** exist

## Core Concept
**One platform, many services.** Health Pro is a platform where each service is a module:
- Platform owns the frame (shell, menu, auth, roles, venues, theme)
- A service only describes itself via the `HealthProModule` contract
- Side menu is **service-driven**, not feature-driven

## Key Features (Gym Membership Module)

### For Members
- Personal QR code works at every gym
- Join any gym via QR code or "Ask to join"
- Book classes up to 2 weeks ahead
- Log weight, body measurements, track progress
- Set goals (daily calories, protein calculated)
- Receive workout/diet plans from trainers
- Pay online via bank QR code + journal number
- View receipts, get WhatsApp reminders
- Review gyms and trainers

### For Front Desk Staff
- Register members (form + webcam photo + package sale)
- Check-in via QR scan, USB scanner, or member code
- Manage join requests, payment confirmations, enquiries
- View dashboard with ending packages, birthdays
- WhatsApp reminders for renewals/birthdays
- Export members, payments, visits to Excel
- Ask AI for operational questions (25/day)

### For Trainers
- Public profile with certificates
- Weekly schedule per gym (no overlap across gyms)
- Attendance tracking via QR scan
- Manage assigned members: measurements, goals, plans
- Draft plans with AI (10 drafts/day)
- Receive reviews from members

### For Managers
- All front desk features plus:
- Create/edit packages and prices
- Offers & discounts (percentage or amount)
- Class timetable (weekly + one-date overrides)
- Payments & income (12 months, by method)
- Expenses & profit tracking
- Supplier catalog (view-only, connected systems)
- Staff management, gym settings, membership settings
- Activity log (immutable audit trail)
- Ask AI for money questions

### For Owners
- All manager features plus:
- Register new venues (choose service type from master)
- Roles & permissions per organisation
- Organisation-wide role customization
- Getting-started checklist on dashboard

### For Health Pro Admins
- User management (create, assign team roles, disable accounts)
- Roles & permissions (platform-wide + per organisation)
- Organisations (create, edit, move venues between)
- Venues to verify (approve/reject new registrations)
- Master data (dzongkhags, gewogs, villages)
- Service types (18+ types: Gym, Pool, Cycling, Yoga, etc.)
- Modules on/off switch
- App errors monitoring

## Automated Daily Jobs (pg_cron)
- **00:05** (Bhutan time): Expire packages, send reminders, close old requests
- **08:05**: Birthday wishes to members with app + active package
- **08:15**: Weight logging reminders (30 days), trainer nudges (3 weeks no progress)

## Design System
- **Font**: Plus Jakarta Sans everywhere
- **Colors**: Navy, orange, blue from logo (BrandColors, LightColors, Brand.pick)
- **Dashboard Kit**: ConsoleCard, ConsoleKpi, ConsoleLineChart, ConsoleBarChart, ConsoleRing, ConsoleRangePicker
- **Motion**: AnimatedCount, HoverLift, FadeSlideIn, LoadingSkeleton, SoftRiseTransitionsBuilder
- **Respects**: Reduce motion, phone sizing (PhoneSized)
- **Service Cards**: ServiceCard, ServiceStat, QuickActionTile

## Organisations & Venues
- **Organisation** = business running one or more venues (branches)
- **Venue** = individual location (gym, pool, etc.), belongs to one organisation
- New venue gets its own organisation named after it
- Health Pro team manages organisations; owners manage roles at their venues

## Roles & Permissions
Two scopes:
1. **Health Pro Team** (`user_roles`): users.manage, roles.manage, masters.manage, venues.verify, modules.manage, organisations.manage
2. **Venue Staff** (`venue_staff.role`): venue.edit, venue.staff, venue.roles, venue.income, gym.members, gym.payments, gym.check_in, gym.plans, gym.register

**Role hierarchy**:
- Health Pro-wide roles (org_id = null) apply everywhere
- Organisations can customize or disable platform roles
- Organisations can create their own roles
- Owner always has everything everywhere
- Super admins (profile.role = 'admin') can do everything

## Master Data
- **Locations**: dzongkhags → gewogs → villages (20, 216, 4,499 rows from BRECSA)
- **Service Types**: 18+ types, each with icon, color, facilities, order
- Rows never deleted (addresses keep pointing); can be turned off

## Security
- Row Level Security (RLS) on every table
- Members see only their own data
- Staff see only what permissions allow at their venue
- Money, membership status, roles, master data change only through SECURITY DEFINER functions
- Unverified venues hidden from public
- Service-role key only in Edge Functions

## Deployment
- **Web**: Cloudflare Pages (project `myhealthpro`), auto-deploys on push to main
- **Mobile**: Flutter build with release signing (Android) / Xcode (iOS)
- **Supabase**: `scripts/deploy_supabase.sh` applies migrations, deploys functions, pushes auth config
- **Environment**: `env.json` (gitignored) with Supabase URL and anon key

## Test Accounts
Available via `supabase/test_users.sql`:
- Super admin, Administrator, Owner, Manager, Front desk, Trainer, Member
- All code: `123456`
- Test gym: "Health Pro Test Gym" (verified, 2 packages)
- 39 test services (marked "(Test)") in 13 dzongkhags for live testing