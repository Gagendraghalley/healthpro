# Architecture - Health Pro

## High-Level Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                    Flutter App (Web/Android/iOS)            │
│  ┌─────────────────────────────────────────────────────┐    │
│  │                  apps/health_pro_app                 │    │
│  │  - Thin shell, main.dart lists modules              │    │
│  └─────────────────────────────────────────────────────┘    │
│                          │                                   │
│         ┌────────────────┼────────────────┐                  │
│         ▼                ▼                ▼                  │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐          │
│  │ health_pro_ │  │  gym_       │  │  (future    │          │
│  │    core     │  │ membership  │  │   modules)  │          │
│  │  (platform) │  │   (module)  │  │             │          │
│  └─────────────┘  └─────────────┘  └─────────────┘          │
│         │                │                │                   │
│         └────────────────┴────────────────┘                   │
│                          │                                   │
│                          ▼                                   │
│  ┌─────────────────────────────────────────────────────┐    │
│  │                    Supabase Backend                  │    │
│  │  PostgreSQL  │  Auth  │  Storage  │  Edge Functions │  │
│  │  pg_cron     │  RLS   │  Buckets  │  (Deno)         │  │
│  └─────────────────────────────────────────────────────┘    │
└─────────────────────────────────────────────────────────────┘
```

## Module System

### Platform Module (`health_pro_core`)
**Location**: `packages/health_pro_core/lib/src/`

**Responsibilities**:
- **Authentication**: Email + 6-digit code sign-in, Google OAuth, Install app button
- **Shell & Navigation**: PlatformShell (side menu), ServiceNav, StartPage, Home/Services screens
- **Module Contract**: `HealthProModule` abstract class
- **Router**: AppRouter, CoreRoutes, RouteGuard
- **Access Control**: Roles, permissions (`access.can`), Users, Organisations
- **Venues**: Venue model/repository/screens, venue_type master, profile fields, OSM map, opening hours
- **Master Data**: Locations (dzongkhag/gewog/village), Service types (colour, photo, facilities, order)
- **People**: My QR screen (/my-qr), Person QR
- **Theme**: BrandColors, LightColors, Brand.pick, AppTheme, ThemeMode, PhoneSized
- **Widgets**: DashboardKit, Motion, Common (AsyncValueView), Feedback (runAction), DataGrid, AppPage, FormFields, SearchableDropdown, Art3D
- **Cross-cutting**: Assistant, Push, PWA, Notifications, Payments, Admin, Profiles, Utils

### Module Contract (`HealthProModule`)
Each module implements:
| Member | Purpose |
|---|---|
| `key` | Matches `app_modules.key` |
| `name`, `description`, `icon`, `color` | Menu section, cards, accents |
| `basePaths` | Module's paths (e.g., `['/gyms']`) |
| `routes` | GoRoutes in platform's frame |
| `publicPaths` | Pages visitors can open without account |
| `venueKinds` | Venue types it serves (shown on Register) |
| `navigation(ref, location)` | Side menu section (`ServiceNav`): scope, pages in NavSections, shortcuts (ServiceAction) |
| `buildOverviewCard()` | Card on Overview/My Services (ServiceCard, ServiceStats) |
| `playerMenuItems()` | For players/members (pages or external links) |
| `managerMenuItems(venue, access)` | On venue's Manage page |
| `buildManagerSection()`, `buildWelcome()` | Optional manage widget, visitor Welcome page |

### Gym Module (`gym_membership`)
**Location**: `packages/gym_membership/lib/src/`

**Structure**:
```
gym_membership/
├── gym_module.dart          # HealthProModule implementation
├── gym_routes.dart          # All /gyms paths
├── gym_permissions.dart     # Permission keys
├── data/
│   ├── gym_repository.dart  # All Supabase calls
│   ├── gym_models.dart      # Data models
│   ├── member_qr.dart       # QR code logic
│   ├── registered_member.dart # packageEnd, renewalStart
│   ├── joining.dart         # Join requests
│   ├── online_payments.dart # Payment claims
│   ├── trainers.dart        # Trainer profiles, verification
│   ├── suppliers.dart       # Supplier catalog
│   ├── reports/             # Dashboard/ask data
│   ├── coaching/            # Measurements, readings, plans
│   └── nutrition/           # Goals, calories, meals, foods, templates
├── screens/
│   ├── members_screens.dart      # Members, RegisterMember, GymMember
│   ├── check_in.dart             # Check-in screen
│   ├── staff_screens.dart        # Plans, Income
│   ├── payment_screens.dart      # Payments
│   ├── join_screens.dart         # JoinRequests, GymQr
│   ├── my_gyms_screen.dart       # MyGym
│   ├── trainer_screens.dart      # Trainer profile, week, members
│   ├── gym_trainer_screens.dart  # Trainer verification, attendance
│   ├── public_screens.dart       # GymList, GymDetails
│   ├── reports.dart              # Reports & analytics
│   ├── ask_screen.dart           # Ask AI
│   └── supplier_screens.dart     # Supplier catalog (view only)
├── shell/
│   ├── gym_navigation.dart   # Gym's menu section (ServiceNav)
│   └── current_gym.dart      # Current gym context
├── dashboard/                # Owner dashboard
├── welcome/                  # Public landing page
└── widgets/                  # Gym-specific widgets
```

## Data Flow

### Supabase as Single Backend
- **Database**: PostgreSQL with RLS on every table
- **Auth**: Email + 6-digit code (chosen by user), Google OAuth
- **Storage**: Buckets for photos, certificates, payment QR, trainer media
- **Edge Functions** (Deno): `ask-ai`, `ask-health-pro`, `send-push`, `send-email`, `delete-account`, `admin-users`, `draft-plan`, `supplier-catalog`, `_shared/`
- **pg_cron**: Daily maintenance jobs

### Database Access Pattern
1. **App** → Supabase client (anon key) → PostgreSQL (RLS enforces access)
2. **Privileged operations** → SECURITY DEFINER functions (`has_permission`, `has_venue_permission`)
3. **Server-only** → Edge Functions (service role key)

### Real-time
- Notifications via `notifications` table + `send-push` trigger
- No other real-time subscriptions currently used

## Frontend Architecture

### Routing
- **Platform routes**: `/`, `/sign-in`, `/sign-up`, `/home`, `/services`, `/my-qr`, `/admin/*`
- **Module routes**: Prefixed by `basePaths` (e.g., `/gyms/*`)
- **Route guards**: `RouteGuard` checks auth + module enabled + permissions

### State Management
- **Riverpod** (implied by `AsyncValueView`, `ref` usage)
- **Repository pattern**: `GymRepository` for all Supabase calls
- **Models**: Freezed/JSON serializable data classes

### UI Patterns
- **AppPage**: Standard page wrapper with title, actions
- **ServiceNav**: Module's menu section with NavSections, NavDestinations
- **DashboardKit**: ConsoleCard, KPIs, Charts, Rings
- **AsyncValueView**: LoadingSkeleton → data/error
- **runAction**: Floating feedback (success/warning)
- **Art3D**: 3D icons for menu entries, ServiceActions, SearchHits

## Backend Architecture

### Migrations
- **Core first**: Auth, profiles, roles, permissions, venues, master data
- **Module migrations**: One per feature area (gym_payments, trainers, inventory, etc.)
- **Naming**: `YYYYMMDDNNNNNN_name.sql`
- **Rules**: Never edit applied; add new with next timestamp; safe to re-run

### Edge Functions
| Function | Purpose |
|---|---|
| `ask-ai` | Gym staff questions → chart/list/how-to |
| `ask-health-pro` | Public questions → gym lists, how-tos |
| `send-push` | Push notifications (Web Push + FCM) |
| `send-email` | Class emails via SMTP |
| `delete-account` | Account deletion |
| `admin-users` | Admin user management |
| `draft-plan` | AI-drafted workout/diet plans |
| `supplier-catalog` | Proxy to supplier APIs |

### Database Functions (SECURITY DEFINER)
- `gym_register_member`, `gym_renew_member`, `gym_check_in_member`
- `gym_pause_member`, `gym_resume_member`, `gym_delete_member`
- `gym_add_membership`, `gym_save_settings`, `gym_save_offer`
- `has_permission`, `has_venue_permission`, `role_permission_keys`
- `gym_daily_maintenance`, `gym_birthday_wishes`, `gym_coaching_nudges`

### RLS Policies
- Every table has RLS enabled
- Policies use `has_permission()` / `has_venue_permission()`
- Members: own memberships, check-ins, payments only
- Staff: only what role permissions allow at their venue
- Unverified venues hidden from non-staff/non-admins

## Cross-Module Communication
- **Modules don't import each other** - only `health_pro_core`
- **Shared via platform**: `HealthProModule` contract, `access.can()`, venues, organisations
- **Database**: Module tables linked to `venues` (via `venue_id` or `organisation_id`)
- **Events**: Notifications table triggers `send-push` Edge Function

## Scalability Considerations
- **Module isolation**: New modules add tables, functions, Edge Functions independently
- **Venue-centric**: All data scoped to venue/organisation
- **RLS**: Enforces access at database level
- **Daily jobs**: pg_cron runs at Bhutan timezone (00:05, 08:05, 08:15)
- **AI limits**: Cloudflare Workers AI 10k neurons/day shared across all gyms

## Deployment Architecture
```
┌─────────────┐     ┌─────────────┐     ┌─────────────┐
│   Local     │     │  Supabase   │     │ Cloudflare  │
│   Dev       │────▶│  (DB, Auth, │────▶│  Pages      │
│             │     │  Functions) │     │  (Web)      │
└─────────────┘     └─────────────┘     └─────────────┘
                           │
                           ▼
                    ┌─────────────┐
                    │  App Stores │
                    │ (Android/iOS)│
                    └─────────────┘
```

- **Supabase deploy**: `scripts/deploy_supabase.sh` (migrations → functions → auth config → env.json)
- **Web deploy**: `scripts/deploy_web.sh` (Cloudflare Pages) or auto on push to main
- **Mobile**: Manual build with release keys (Android) / Xcode (iOS)