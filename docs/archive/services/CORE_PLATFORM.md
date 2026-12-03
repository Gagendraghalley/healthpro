# Core Platform Service Documentation

## 1. Purpose and Overview

### What the Service Does
The Core Platform (`health_pro_core`) is the foundational module that provides the platform infrastructure for Health Pro. It owns the application frame, authentication, navigation, roles/permissions, venues, theming, and the module contract that allows other services to plug in.

### Why It Exists
- **Single platform, many services**: Health Pro is a multi-service platform where each service is a module
- **Platform owns the frame**: Shell, menu, auth, roles, venues, theme - services only describe themselves
- **Service-driven menu**: Side menu builds dynamically from registered modules
- **Shared infrastructure**: Avoids duplication across modules

### Responsibilities & Boundaries
| In Scope (Platform) | Out of Scope (Modules) |
|---|---|
| Authentication (email+code, Google, install app) | Business logic (members, packages, classes) |
| Side menu (PlatformShell, ServiceNav) | Module-specific screens |
| Module contract (HealthProModule) | Module-specific data models |
| Router & route guards | Module-specific permissions |
| Roles & permissions (platform + venue) | Module-specific RPC functions |
| Venues (model, repository, screens) | Module-specific Edge Functions |
| Master data (locations, service types) | Module-specific reports |
| Theming (BrandColors, AppTheme, PhoneSized) | Module-specific widgets |
| Core widgets (DashboardKit, Motion, Art3D) | |
| Notifications (in-app + push infrastructure) | |
| Cross-cutting: Assistant, PWA, Payments infra | |

## 2. Functional Requirements

### Authentication
- **Email + 6-digit code**: User chooses code on sign-up; emailed via Edge Function
- **Forgot code**: Sends new code to email; user chooses new code
- **Admin-created accounts**: Start with `123456`; must change on first sign-in
- **Google OAuth**: Enabled via config; same account as email; phone asked once
- **Install App (PWA)**: Android/Chrome/Edge → browser install; iOS → manual steps
- **Session**: Supabase Auth JWT; auto-refresh; sign-out clears push tokens

### Platform Shell & Navigation
- **PlatformShell**: Main layout with side menu + content area
- **Side Menu Structure**:
  1. **Platform pages**: Overview (`/home`), My Services (`/services`)
  2. **Services**: One collapsible section per enabled module (icon, color, role, venue switcher, pages)
  3. **Administration**: Health Pro team section (like a service)
  4. **Account**: My details, theme, delete account, sign out
- **Responsive**: Icons-only on desktop (folded), drawer on mobile
- **ServiceNav**: Each module provides its menu section via `navigation()`
- **Notifications**: Bell at top (not in menu); push opt-in prompt after sign-in

### Module System
- **HealthProModule contract**: Defines how modules integrate
- **Registration**: Modules listed in `apps/health_pro_app/lib/main.dart`
- **Auto-discovery**: Menu, Overview, My Services pick up modules automatically
- **Module key**: Matches `app_modules.key` in database
- **Enabled/disabled**: `app_modules.is_enabled` gates module routes

### Routing
- **AppRouter**: GoRouter with platform + module routes
- **CoreRoutes**: `/`, `/sign-in`, `/sign-up`, `/home`, `/services`, `/my-qr`, `/admin/*`
- **Module routes**: Prefixed by `basePaths` (e.g., `/gyms/*`)
- **RouteGuard**: Checks auth + module enabled + permission + venue access
- **Public paths**: Module-defined `publicPaths` (no auth required)

### Roles & Permissions
- **Two scopes**: Health Pro team (`user_roles`) + Venue staff (`venue_staff`)
- **Permissions table**: Fixed keys defined in migrations
- **Roles table**: Named permission sets (platform-wide or organisation-specific)
- **Role hierarchy**: Platform roles → Org customizations → Org roles
- **Owner bypass**: Always everything at their venues
- **Super admin**: `profiles.role = 'admin'` (everything everywhere)
- **Access control**: `has_permission()` (team), `has_venue_permission()` (venue)
- **UI gating**: `access.can(permissionKey)` provider

### Venues
- **Venue model**: Profile, map location, hours, facilities, media, price range
- **Service types**: Master list (18+ types with icon, color, facilities, order)
- **Verification**: New venues "Being verified" until admin approves
- **Unverified venues**: Hidden from public (RLS)
- **Organisations**: Business entities owning venues; roles can be org-wide

### Master Data
- **Locations**: Dzongkhag (20) → Gewog/Thromde (216) → Village (4,499) from BRECSA
- **Service Types**: 18+ types, each with icon, color, cover photo, suggested facilities
- **Never deleted**: Turned off only (addresses keep pointing)
- **Managed by**: `masters.manage` permission (Admin → Master data / Service types)

### Theming
- **Font**: Plus Jakarta Sans everywhere (`brandFont`)
- **Colors**: Navy, orange, blue from logo (`BrandColors`, `LightColors`, `Brand.pick`)
- **Light theme default**: Dark only after user chooses
- **PhoneSized**: Global responsive sizing
- **Motion**: `Motion` timings; `reduceMotion(context)` respected

### Core Widgets
- **DashboardKit**: ConsoleCard, ConsoleKpi, ConsoleLineChart, ConsoleBarChart, ConsoleRing, ConsoleRangePicker, ConsoleShareRow
- **Motion**: AnimatedCount, HoverLift, FadeSlideIn/staggered, LoadingSkeleton, SoftRiseTransitionsBuilder
- **Feedback**: runAction/showFeedback (floating success/warning), EmptyState
- **DataGrid**: Sortable, filterable tables
- **AppPage**: Standard page wrapper with title, PageActions
- **FormFields**: Custom form inputs
- **SearchableDropdown**: Search + dropdown combo
- **Art3D**: 3D Fluent Emoji icons for menu entries, ServiceActions, SearchHits

### Notifications
- **In-app**: `notifications` table + bell icon
- **Push**: `send-push` Edge Function (Web Push + FCM)
- **Trigger**: `AFTER INSERT ON notifications` → pg_net → function
- **Devices**: `push_devices` (web endpoint / FCM FID)
- **Opt-in**: Prompt after sign-in (once/session, "Not now" = 2 weeks)

### Assistant (Ask AI)
- **Floating button**: Bottom-right (hidden on Welcome, auth, Save-bar pages)
- **Two assistants**: Gym staff (`ask-ai`) + Public (`ask-health-pro`)
- **Module integration**: `buildAssistant`, `hidesAssistantButton`, `assistantLinks`, `publicVenueRoute`

## 3. Business Logic

### Module Lifecycle
1. Module added to `main.dart` → appears in menu/Overview/Services
2. `app_modules` row with `is_enabled = false` → module hidden, routes blocked
3. Admin enables via Admin → Modules → module becomes accessible
4. Module's `navigation()` builds its menu section dynamically

### Permission Resolution
```
User requests action
    ↓
UI: access.can(permission) → show/hide
    ↓
Route: RouteGuard(requiredPermission) → allow/deny
    ↓
RPC: has_venue_permission(venue_id, permission) → allow/deny
    ↓
RLS: Policies use same functions → allow/deny
```

### Venue Access
- **Team members**: `my_venues()` returns venues where they have permissions
- **Venue staff**: `venue_staff` with active role at venue
- **Owner**: Always included
- **Unverified**: Only staff + admins + verifiers see

### Organisation Roles
- **Platform roles**: `organisation_id = null` → apply everywhere
- **Org settings**: `organisation_role_settings` (disable) + `organisation_role_permissions` (override)
- **Org roles**: `roles.organisation_id` set → only at that org's venues
- **Management**: Team manages all; org staff manage if `venue.roles` at ALL venues

## 4. User Roles and Permissions

### Platform Permissions (Health Pro Team)
| Permission | Description |
|---|---|
| `users.manage` | Create users, assign team roles, disable accounts |
| `roles.manage` | Manage roles & permissions (platform + org) |
| `masters.manage` | Manage locations, service types |
| `venues.verify` | Approve/reject venue registrations |
| `modules.manage` | Turn modules on/off |
| `organisations.manage` | Create/edit orgs, move venues between orgs |
| `errors.view` | View app errors |

### Default Team Roles
| Role | Permissions |
|---|---|
| **Administrator** | All 6 platform permissions |
| **Custom** | Any subset (created by team) |

### Venue Permissions (Gym Module)
| Permission | Description |
|---|---|
| `venue.edit` | Edit venue profile, settings |
| `venue.staff` | Manage staff at venue |
| `venue.roles` | Manage roles at venue (org-wide) |
| `venue.income` | View payments, income, expenses, profit |
| `gym.members` | Register, edit, delete members |
| `gym.payments` | Take payments, confirm/reject claims |
| `gym.check_in` | Check-in members |
| `gym.plans` | Create/edit packages, offers |
| `gym.register` | Register members (includes payments) |
| `gym.trainers` | Verify trainers, manage attendance |
| `gym.inventory` | Manage inventory, view suppliers |

### Default Venue Roles
| Role | Permissions |
|---|---|
| **Owner** | ALL (always, cannot be reduced) |
| **Manager** | All except `venue.roles` (org-wide) |
| **Front Desk** | `gym.check_in`, `gym.members`, `gym.register`, `gym.payments`, `gym.plans` (view), `gym.trainers` (verify) |
| **Trainer** | `gym.check_in`, `gym.members` (view), `gym.trainers` (verify) + trainer_links access |

## 5. Workflow

### User Sign-Up Flow
```
1. Welcome page → "Sign up"
2. Choose: "Join as Member" or "Join as Trainer"
3. Enter email → 6-digit code emailed
4. Enter code → account created
5. Choose personal 6-digit code for future sign-ins (or skip)
6. Profile created in `profiles` + `people` (if new)
7. Redirect to intended page or /home
```

### User Sign-In Flow
```
1. Email + 6-digit code
2. OR "Email me a code instead" → code emailed
3. OR "Forgot code?" → new code emailed → choose new code
4. OR "Continue with Google" → OAuth flow
5. JWT stored → auto-attached to Supabase client
6. Push opt-in prompt (once/session)
7. Redirect to intended page or /home
```

### Module Registration Flow (Developer)
```
1. Create package (e.g., packages/coaching)
2. Implement HealthProModule
3. Add to root pubspec.yaml workspace + app pubspec.yaml
4. Add one line in apps/health_pro_app/lib/main.dart
5. Create migration: tables + app_modules insert
6. Test as admin → enable module
```

### Venue Registration Flow
```
1. Owner: "Register your venue" → choose service type
2. Fill profile: name, place, contact, map, hours, facilities, media
3. Venue created with verified=false, module_key from service type
4. Admin → Venues to verify → Approve or Send back
5. If approved: visible on Services, module routes accessible
```

## 6. Database

### Core Tables
| Table | Purpose |
|---|---|
| `profiles` | User profiles (extends auth.users) |
| `people` | Every person (with/without account) + universal QR |
| `push_devices` | Push notification device tokens |
| `permissions` | Fixed permission keys |
| `roles` | Named permission sets |
| `role_permissions` | Role ↔ Permission |
| `user_roles` | Team role assignments |
| `venue_staff` | Staff roles at venues |
| `organisations` | Business entities |
| `venues` | Individual locations |
| `service_types` | Master service kinds |
| `dzongkhags`/`gewogs`/`villages` | Location hierarchy |
| `app_modules` | Registered modules |
| `notifications` | In-app notifications |
| `email_outbox` | Queued emails (private schema) |
| `app_errors` | Client error reports |

### Key Relationships
- `organisations (1) ──< venues (>1)`
- `venues (1) ──< venue_staff (>1)`
- `people (1) ──< profiles (0..1)`
- `people (1) ──< push_devices (>1)`
- `roles (1) ──< role_permissions (>1)`
- `roles (1) ──< user_roles (>1)`
- `roles (1) ──< venue_staff (>1)`

### Important Functions
- `has_permission(key)` - Team permission check
- `has_venue_permission(venue_id, key)` - Venue permission check
- `role_permission_keys(role_id)` - All permissions for role (with org overrides)
- `my_venues()` - Venues current user accesses
- `organisation_roles(org_id)` - Roles for organisation

## 7. API Specifications

### Auth (Supabase Auth)
- **Sign up**: `supabase.auth.signUpWithEmail(email)` + custom code flow
- **Sign in**: `supabase.auth.signInWithEmail(email, code)`
- **Google**: `supabase.auth.signInWithOAuth(Provider.google)`
- **Session**: Auto-managed by Supabase client

### Database (Supabase Client)
- **Tables**: Direct CRUD with RLS
- **RPC**: `supabase.rpc('function_name', params)` for SECURITY DEFINER functions
- **Realtime**: Not currently used (except notifications trigger)

### Edge Functions (Platform)
- `send-push` - Push notifications
- `send-email` - Class emails
- `delete-account` - Account deletion
- `admin-users` - Team user management
- `ask-health-pro` - Public AI assistant
- `draft-plan` - AI draft plans (shared)

### Module Contract (HealthProModule)
```dart
abstract class HealthProModule {
  String get key;
  String get name;
  String get description;
  String get icon;      // Art3D icon name
  Color get color;      // Theme color
  List<String> get basePaths;
  List<RouteBase> get routes;
  List<String> get publicPaths;
  List<VenueKind> get venueKinds;
  Widget navigation(WidgetRef ref, String location);
  Widget? buildOverviewCard();
  List<Widget> playerMenuItems();
  List<Widget> managerMenuItems(Venue venue, Access access);
  Widget? buildManagerSection();
  Widget? buildWelcome();
  // Assistant integration
  Widget? buildAssistant();
  bool get hidesAssistantButton;
  List<AssistantLink> get assistantLinks;
  String? get publicVenueRoute;
}
```

## 8. Frontend Implementation

### Key Files (`packages/health_pro_core/lib/src/`)
| File | Purpose |
|---|---|
| `shell/platform_shell.dart` | Main layout, side menu |
| `shell/service_nav.dart` | Service menu section builder |
| `shell/start_page.dart` | Assigned start page logic |
| `module/health_pro_module.dart` | Module contract |
| `router/app_router.dart` | GoRouter configuration |
| `router/route_guard.dart` | Auth + permission guard |
| `auth/sign_in_screen.dart` | Email+code, Google, install app |
| `access/access.dart` | `access.can()`, permission provider |
| `access/roles.dart` | Role management screens |
| `access/users.dart` | User management screens |
| `access/organisations.dart` | Organisation management |
| `venues/venue.dart` | Venue model |
| `venues/venue_repository.dart` | Venue data access |
| `venues/venue_screens.dart` | Venue profile, registration |
| `masters/locations.dart` | Dzongkhag/gewog/village |
| `masters/service_type_screens.dart` | Service type management |
| `people/my_qr_screen.dart` | `/my-qr` personal QR |
| `people/person_qr.dart` | QR code widget |
| `theme/brand.dart` | BrandColors, LightColors, Brand.pick |
| `theme/app_theme.dart` | ThemeData light/dark |
| `theme/theme_mode.dart` | ThemeMode provider |
| `theme/phone_size.dart` | PhoneSized widget |
| `widgets/dashboard_kit.dart` | ConsoleCard, KPIs, Charts, Rings |
| `widgets/motion.dart` | Animations, LoadingSkeleton |
| `widgets/common.dart` | AsyncValueView, etc. |
| `widgets/feedback.dart` | runAction, showFeedback, EmptyState |
| `widgets/data_grid.dart` | Sortable/filterable table |
| `widgets/app_page.dart` | AppPage, PageActions |
| `widgets/form_fields.dart` | Custom form inputs |
| `widgets/searchable_dropdown.dart` | Search + dropdown |
| `widgets/art3d.dart` | 3D Fluent Emoji icons |
| `assistant/assistant.dart` | Ask AI floating button |
| `push/push.dart` | Push notification setup |
| `pwa/pwa.dart` | PWA install prompt |
| `notifications/notifications.dart` | In-app notification bell |
| `payments/payments.dart` | Payment infrastructure |
| `admin/admin.dart` | Admin screens |
| `profiles/profiles.dart` | User profile management |

### UI Patterns
- **PlatformShell**: Scaffold with side menu (NavigationRail/drawer) + content
- **ServiceNav**: Builds NavSections with NavDestinations gated by `access.can()`
- **AppPage**: Consistent page wrapper with title + PageActions
- **AsyncValueView**: LoadingSkeleton → data/error/empty
- **DashboardKit**: Data visualization components
- **Motion**: Staggered entrances, hover lift, animated counts
- **Art3D**: Every menu entry, ServiceAction, SearchHit gets an `art:` icon

## 9. Backend Implementation

### Repository Pattern
- `VenueRepository` for venue data
- `AuthRepository` for auth operations
- `AccessRepository` for roles/permissions
- Direct Supabase client for simple queries

### Edge Functions (Platform)
- `send-push`: Web Push (VAPID) + FCM
- `send-email`: SMTP (port 465)
- `delete-account`: Cascading user deletion
- `admin-users`: Team user CRUD + role assignment
- `ask-health-pro`: Public AI (rate limited)
- `draft-plan`: AI draft (shared with gym module)

### Migrations
- Core migrations first: auth, profiles, roles, permissions, venues, master data
- Module migrations after: module-specific tables
- `app_modules` insert for each module

## 10. Dependencies

### Internal Dependencies
- **None** (foundational module)
- All other modules depend on this

### External Dependencies
| Package | Purpose |
|---|---|
| `supabase_flutter` | Backend client |
| `flutter_riverpod` | State management |
| `go_router` | Routing |
| `freezed_annotation` | Data models |
| `json_annotation` | JSON serialization |
| `intl` | Date/number formatting |
| `url_launcher` | External links |
| `share_plus` | Native sharing |
| `qr_flutter` | QR code generation |
| `mobile_scanner` | QR code scanning |
| `flutter_svg` | SVG icons |
| `lucide_icons` | Icon set |
| `web` | push_sw.js, flutter_bootstrap.js |

### Shared With Modules
- Module contract (`HealthProModule`)
- Navigation (`ServiceNav`, `PlatformShell`)
- Auth, Access, Venues, Theme, Widgets
- Router (`AppRouter`, `RouteGuard`)
- Notifications, Push, Assistant, PWA, Payments infra

## 11. Notifications and Integrations

### Push Notifications
- **Web Push**: VAPID keys + RFC 8291 encryption (WebCrypto)
- **Native**: FCM HTTP v1 API
- **Service Worker**: Custom `push_sw.js` (no offline cache)
- **Trigger**: `notifications` insert → pg_net → `send-push`
- **Deduplication**: One per 15 min per person
- **Device cleanup**: Removed when push service returns "gone"

### Email
- **SMTP**: TLS port 465 only (Supabase Edge Functions limitation)
- **Queue**: `private.email_outbox` (triggered by class bookings)
- **Function**: `send-email` (retries 3x over 2 days)

### Ask AI (Platform Integration)
- **Floating button**: `AssistantButton` in `PlatformShell`
- **Visibility**: Module-controlled via `hidesAssistantButton`, `buildAssistant`
- **Two functions**: `ask-ai` (gym staff) + `ask-health-pro` (public)
- **Rate limits**: Enforced in database functions

### Google OAuth
- Configured in Supabase Auth settings
- Web client used for all platforms (no Android/iOS clients)
- Deep link: `bt.healthpro.app://login-callback`

### Maps
- **OpenStreetMap**: Free tiles (no key)
- **Directions**: Google Maps links
- **Note**: May need tile service (MapTiler/Stadia) for scale

## 12. Edge Cases and Error Handling

### Auth Edge Cases
- **Legacy accounts** (pre-6-digit-code): Run `default_code_for_old_users.sql` → starts on `123456`
- **Google users**: No 6-digit code until "Forgot code?"
- **Phone verification**: Asked once for Google sign-up (skippable)
- **Install app**: iOS requires manual steps; web push needs installed app (iOS 16.4+)

### Permission Edge Cases
- **Owner**: Bypasses all permission checks at their venues
- **Super admin**: Bypasses all checks everywhere
- **Disabled role**: Gives nobody anything
- **Disabled account**: Loses all roles, blocked from sign-in
- **Org role overrides**: "Use Health Pro's" reverts to platform role

### Notification Edge Cases
- **Push opt-in**: Once per session after sign-in; "Not now" = 2 weeks
- **Sign out**: Removes push tokens for that device
- **Shared device**: Push off on sign-out prevents cross-user leaks
- **iOS web push**: Only works in installed PWA (iOS 16.4+)

### Module Edge Cases
- **Module disabled**: Routes blocked, menu hidden, Overview shows plain card
- **Module not in main.dart**: Won't appear anywhere
- **basePaths conflict**: Should be unique per module

## 13. Implementation Status

### Implemented
✅ Authentication (email+code, Google, install app)
✅ PlatformShell with service-driven side menu
✅ Module contract (HealthProModule)
✅ Router with RouteGuard
✅ Roles & permissions (team + venue + org customization)
✅ Venues (profile, map, hours, facilities, media, verification)
✅ Master data (locations, service types)
✅ Theming (BrandColors, LightColors, PhoneSized, Motion)
✅ DashboardKit (Cards, KPIs, Charts, Rings)
✅ Core widgets (AppPage, FormFields, DataGrid, Art3D, etc.)
✅ In-app notifications (bell)
✅ Push notifications (Web Push + FCM)
✅ Class emails (SMTP)
✅ Ask AI integration (floating button, two assistants)
✅ PWA install prompt
✅ Admin screens (users, roles, orgs, venues, masters, modules, errors)
✅ App error reporting
✅ People/QR system (universal person QR)

### Partially Implemented
⚠️ **Payment infrastructure**: Basic structure in `payments/`, used by gym module
⚠️ **Assistant integration**: Module hooks exist, only gym module implements

### Pending
❌ Additional modules (coaching, etc.) - platform ready
❌ Advanced analytics dashboard for platform
❌ Multi-language support (UI)

## 14. Important Development Notes

### Key Conventions
1. **Module contract is the extension point** - don't modify core for module features
2. **Service-driven menu** - modules build their own `ServiceNav` section
3. **Permission keys in constants** - `GymPermissions`, etc. (not magic strings)
4. **Light theme default** - never change dark values directly
5. **PhoneSized for responsive** - don't shrink per screen
6. **Motion timings** - use `Motion` constants
7. **Art3D for icons** - every menu entry, ServiceAction, SearchHit gets `art:`

### Restrictions to Preserve
- **Never edit applied migrations** - new timestamp only
- **Service role key ONLY in Edge Functions**
- **Owner always has everything**
- **Nobody gives permission they don't have**
- **Ground booking removed** - don't reference
- **QR prefixes**: `healthpro:member:`, `sportshub:gym-member:`, `sportshub:member:`

### Areas Requiring Caution
- **PlatformShell** (~1k lines) - central layout, changes affect all modules
- **RouteGuard** - permission logic, test with all roles
- **Access provider** - `access.can()` used everywhere
- **Theme/brand** - changes affect entire app
- **Migrations** - core first, then modules; idempotent
- **Push keys** - never rotate (all devices would need re-opt-in)

### Testing
- **Test accounts**: `supabase/test_users.sql` (team + venue roles)
- **Admin flows**: Users, Roles, Organisations, Venues, Masters, Modules
- **Module enable/disable**: Admin → Modules toggle
- **Push notifications**: Requires VAPID/FCM secrets deployed
- **Email**: Requires SMTP secrets deployed
- **Ask AI**: Requires Cloudflare AI secrets deployed