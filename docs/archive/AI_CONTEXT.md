# AI Context - Health Pro Documentation

## Project Overview
Health Pro is a multi-service health and wellness platform for Bhutan. Built as a Flutter app (web, Android, iOS) with Supabase as the only backend. Currently has one module: **Gym Membership** (`gym_membership`), which runs every organisation type (gym, pool, cycling, wellness, etc.) via the `venue_types` master.

## Technology Stack
- **Frontend**: Flutter (Dart)
- **Backend**: Supabase (PostgreSQL, Auth, Storage, Edge Functions, pg_cron)
- **Architecture**: Dart pub workspace with modules
- **Deployment**: Cloudflare Pages (web), native Android/iOS builds
- **AI**: Cloudflare Workers AI (Llama 3.3 70B) for Ask AI feature

## Overall Architecture
```
pubspec.yaml (workspace root)
├── apps/health_pro_app          # Thin shell; main.dart lists modules
├── packages/health_pro_core     # Platform: auth, shell, roles, venues, theme, widgets
└── packages/gym_membership      # Gym module (imports only health_pro_core)
```

**Module Contract** (`HealthProModule` in health_pro_core):
- Each module defines: `key`, `name`, `icon`, `color`, `basePaths`, `routes`, `publicPaths`, `venueKinds`
- Navigation, overview cards, menu items via `navigation()`, `buildOverviewCard()`, `managerMenuItems()`, `buildWelcome()`
- Side menu is service-driven, not feature-driven

## Main Development Rules
1. **Token efficiency**: Use `grep -rn` to find symbols, read only relevant lines with offset/limit
2. **Never read whole large files**: `gym_welcome_page.dart` (3.5k), `members_screens.dart` (1.6k), ~1k-line files
3. **Test only what you changed**: `flutter test -r failures-only test/<name>_test.dart` in that package
4. **No mock data**: Don't change routes, permissions, API or database unless asked
5. **Migrations**: Never edit applied migrations; add new ones with next timestamp
6. **Membership expiry**: Same date N months later; keep `packageEnd`/`renewalStart` in step with SQL functions
7. **Naming**: Keep as "sportshub" (QR prefixes, Supabase project_id, @sportshub.bt emails)
8. **Module independence**: Modules import only `health_pro_core`, never each other
9. **Menu**: Service-driven via `gym_navigation.dart`; gate with `access.can(...)`
10. **UI**: Light theme default; top bar clear (PageActions, not AppPage actions)

## Important Restrictions
- Ground booking removed; don't mention grounds or tournaments
- Never tie gym-module code to 'gym' type; use `gymModuleRuns(venue)` and `venues.module_key = 'gym_membership'`
- New venue types come from master data, not code
- Owner always has everything everywhere
- Nobody can give a permission they don't have

## Documentation Directory Structure
```
docs/
├── AI_CONTEXT.md                 # This file - entry point for AI
├── PROJECT_OVERVIEW.md           # High-level project description
├── ARCHITECTURE.md               # System architecture details
├── DATABASE_SCHEMA.md            # Database tables and relationships
├── API_OVERVIEW.md               # API/Edge Functions overview
├── CODING_STANDARDS.md           # Code style and conventions
├── SECURITY_GUIDELINES.md        # Security practices
├── COMMON_BUSINESS_RULES.md      # Shared business logic
│
├── services/
│   ├── GYM_MEMBERSHIP.md         # Gym membership service
│   └── CORE_PLATFORM.md          # health_pro_core platform
│
├── integrations/
│   ├── AUTHENTICATION.md         # Auth system (email codes, Google)
│   ├── NOTIFICATIONS.md          # Push notifications (web + native)
│   ├── EMAIL.md                  # Class emails, SMTP
│   ├── EXTERNAL_INTEGRATIONS.md  # Suppliers, AI, maps
│   └── PAYMENTS.md               # Online payments, QR codes
│
└── development/
    ├── DEVELOPMENT_GUIDELINES.md # Local dev, testing, commands
    ├── DEPLOYMENT_GUIDELINES.md  # Supabase, web, mobile deploy
    └── TESTING_GUIDELINES.md     # Test structure and practices
```

## How AI Should Load Documentation

**DO NOT automatically read every service documentation file.**

Instead:
1. **Identify the service** relevant to the assigned task
2. **Read its individual documentation** (e.g., `services/GYM_MEMBERSHIP.md`)
3. **Read only necessary shared documentation** (e.g., `DATABASE_SCHEMA.md` for DB work)
4. **Inspect relevant source code** before implementation
5. **Read additional service documentation** only when dependencies require it

## Service Index

| Service | Documentation | Main Responsibility |
|---|---|---|
| Gym Membership | services/GYM_MEMBERSHIP.md | Member registration, check-in, packages, classes, trainers, inventory |
| Core Platform | services/CORE_PLATFORM.md | Auth, shell/menu, roles, venues, theme, module contract |

## Quick Reference - Key Files to Know
- **Module entry**: `apps/health_pro_app/lib/main.dart`
- **Core module contract**: `packages/health_pro_core/lib/src/module/health_pro_module.dart`
- **Gym module**: `packages/gym_membership/lib/src/gym_module.dart`
- **Routes**: `packages/gym_membership/lib/src/gym_routes.dart`
- **Permissions**: `packages/gym_membership/lib/src/gym_permissions.dart`
- **Repository**: `packages/gym_membership/lib/src/data/gym_repository.dart`
- **Migrations**: `supabase/migrations/` (core first, then module)
- **Edge Functions**: `supabase/functions/` (ask-ai, send-push, send-email, etc.)