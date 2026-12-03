# Development Guidelines

## Prerequisites

### Required Tools
| Tool | Version | Install |
|---|---|---|
| Flutter SDK | 3.24+ | `flutter --version` |
| Dart | 3.5+ | Included with Flutter |
| PostgreSQL | 16+ | `brew install postgresql@17` |
| Deno | 2.0+ | `brew install deno` |
| cwebp | Latest | `brew install webp` (for brand images) |
| pg_dump/pg_restore | 17+ | `brew install postgresql@17` |

### Optional (for deploy)
- Supabase CLI (or use deploy scripts)
- Cloudflare Wrangler (or API token)
- Firebase service account key
- Google Cloud Console access
- Apple Developer account (iOS)

## Project Setup

### Clone & Install
```bash
cd /path/to/myHealthPro
flutter pub get  # Runs at root (pub workspace)
```

### Environment Configuration
```bash
# Copy example env
cp apps/health_pro_app/env.example.json apps/health_pro_app/env.json

# Edit env.json with your Supabase credentials:
{
  "SUPABASE_URL": "https://your-project.supabase.co",
  "SUPABASE_ANON_KEY": "your-anon-key",
  "VAPID_PUBLIC_KEY": "optional-for-push"
}
```

### Supabase Local Development (Optional)
```bash
# Supabase CLI for local development
supabase start
supabase db reset
# Update env.json with local URLs
```

## Running the App

### Web (Development)
```bash
# From repo root
./scripts/run_web.sh              # Opens Chrome on http://localhost:3000
./scripts/run_web.sh 3001         # Custom port
SERVE_ONLY=1 ./scripts/run_web.sh # Just serve, open manually
```

### Manual Web Run
```bash
cd apps/health_pro_app
flutter run -d chrome --web-port 3000 --dart-define-from-file=env.json
```

### Mobile (Development)
```bash
# Android
flutter run --dart-define-from-file=env.json

# iOS (requires Xcode)
flutter run --dart-define-from-file=env.json -d ios
```

### VS Code Launch Configurations
- "Health Pro (website)" - port 3000
- "Health Pro (website, port 3001)" - port 3001
- "Health Pro (phone)" - mobile device/simulator

## Project Structure

### Dart Pub Workspace
```
pubspec.yaml (root)
├── apps/health_pro_app/           # Flutter app (web, Android, iOS)
├── packages/health_pro_core/      # Platform module
└── packages/gym_membership/       # Gym module
```

### Key Directories
```
apps/health_pro_app/
├── lib/main.dart                  # Module registration
├── web/
│   ├── index.html                 # PWA entry, install prompt
│   ├── push_sw.js                 # Custom service worker (push)
│   └── flutter_bootstrap.js       # Loads app without Flutter SW
├── env.json                       # Gitignored, Supabase config
└── env.example.json               # Template

packages/health_pro_core/lib/src/
├── shell/           # PlatformShell, ServiceNav, StartPage
├── module/          # HealthProModule contract
├── router/          # AppRouter, RouteGuard
├── auth/            # Sign-in, InstallAppButton
├── access/          # Roles, permissions, users, orgs
├── venues/          # Venue model, repository, screens
├── masters/         # Locations, service types
├── people/          # My QR, Person QR
├── theme/           # Brand, AppTheme, PhoneSized
├── widgets/         # DashboardKit, Motion, Art3D, etc.
├── assistant/       # Ask AI integration
├── push/            # Push notifications
├── pwa/             # PWA install
├── notifications/   # In-app notifications
├── payments/        # Payment infrastructure
├── admin/           # Admin screens
├── profiles/        # User profiles
└── utils/           # Helpers

packages/gym_membership/lib/src/
├── gym_module.dart                # HealthProModule impl
├── gym_routes.dart                # All /gyms routes
├── gym_permissions.dart           # Permission keys
├── data/
│   ├── gym_repository.dart        # All Supabase calls
│   ├── gym_models.dart            # Freezed models
│   ├── member_qr.dart             # QR logic
│   ├── registered_member.dart     # packageEnd, renewalStart
│   ├── joining.dart               # Join requests
│   ├── online_payments.dart       # Payment claims
│   ├── trainers.dart              # Trainer profiles
│   ├── suppliers.dart             # Supplier catalog
│   ├── reports/                   # Dashboard/ask data
│   ├── coaching/                  # Measurements, plans
│   └── nutrition/                 # Goals, foods, meals
├── screens/                       # All UI screens
├── shell/                         # GymNavigation, CurrentGym
├── dashboard/                     # Owner dashboard
├── welcome/                       # Public landing
└── widgets/                       # Gym-specific widgets

supabase/
├── migrations/                    # SQL migrations (YYYYMMDDNNNNNN_name.sql)
├── functions/                     # Edge Functions (Deno)
│   ├── ask-ai/
│   ├── ask-health-pro/
│   ├── send-push/
│   ├── send-email/
│   ├── delete-account/
│   ├── admin-users/
│   ├── draft-plan/
│   ├── supplier-catalog/
│   └── _shared/
├── config.toml                    # Auth settings
├── templates/code.html            # Sign-in code email template
├── test_users.sql                 # Test accounts
├── test_users_remove.sql          # Remove test accounts
├── default_code_for_old_users.sql # Legacy account migration
└── remove_test_services.sql       # Remove 39 test venues

tests/
├── database/                      # SQL tests (run via test_database.sh)
└── functions/                     # Deno tests for Edge Functions

scripts/
├── build_web.sh                   # Release web build
├── deploy_supabase.sh             # Supabase deploy
├── deploy_web.sh                  # Cloudflare Pages deploy
├── test_database.sh               # Local DB tests
├── backup_supabase.sh             # Backup script
├── check_email.sh                 # Email test
└── make_push_keys.ts              # Generate VAPID keys
```

## Development Workflow

### Code Changes
1. **Find symbol**: `grep -rn 'symbol_name' packages/`
2. **Read relevant lines**: `read` with offset/limit (don't read whole large files)
3. **Make changes**: Match surrounding style (hand-formatted, ~120-150 cols)
4. **Test**: `flutter test -r failures-only test/<name>_test.dart` in package
5. **Analyze**: `flutter analyze` (must be 0 issues)
6. **Format**: **NEVER** run `dart format` on existing files

### Database Changes
1. **Create migration**: `supabase/migrations/YYYYMMDDNNNNNN_name.sql`
2. **Make idempotent**: Safe to re-run (IF NOT EXISTS, etc.)
3. **Add test**: `tests/database/name_test.sql`
4. **Add to test runner**: `scripts/test_database.sh`
5. **Test locally**: `scripts/test_database.sh`
6. **Deploy**: `scripts/deploy_supabase.sh` (after review)

### Adding a Module
1. Create package: `packages/new_module` (depends on `health_pro_core`)
2. Add to root `pubspec.yaml` workspace + app `pubspec.yaml`
3. Implement `HealthProModule` in `new_module.dart`
4. Add migration: tables + `INSERT INTO app_modules ...`
5. Register in `apps/health_pro_app/lib/main.dart`
6. Test as admin → enable in Admin → Modules

## Code Navigation Tips

### Large Files (Read Selectively)
```bash
# These files are 1k-3.5k lines - use grep + offset/limit
grep -n 'class MembersScreen' packages/gym_membership/lib/src/screens/members_screens.dart
# Read around line 100: read file with offset=90, limit=50
```

### Key Search Patterns
```bash
# Permission checks
grep -rn 'access\.can' packages/

# RPC calls
grep -rn '\.rpc(' packages/

# Route definitions
grep -rn 'GoRoute' packages/

# Module registration
cat apps/health_pro_app/lib/main.dart

# Database functions
grep -rn 'CREATE.*FUNCTION' supabase/migrations/

# Edge Functions
ls supabase/functions/
```

## Testing

### Flutter Tests
```bash
# Core package
cd packages/health_pro_core && flutter test -r failures-only

# Gym module
cd packages/gym_membership && flutter test -r failures-only

# App
cd apps/health_pro_app && flutter test -r failures-only

# Specific test
flutter test -r failures-only test/gym_repository_test.dart
```

### Database Tests
```bash
# Requires local PostgreSQL (brew install postgresql@17)
scripts/test_database.sh 2>&1 | grep -E 'FAIL|ERROR|PASSED'

# Runs: scenario_test.sql, access_test.sql, people_test.sql, payments_test.sql,
# profile_test.sql, trainers_test.sql, inventory_test.sql, class_emails_test.sql,
# push_test.sql, ai_test.sql, app_errors_test.sql, organisations_test.sql, registration_test.sql
```

### Edge Function Tests
```bash
# Requires Deno
deno test tests/functions/
```

### Test Accounts
```bash
# In Supabase SQL Editor
\i supabase/test_users.sql
```
Creates 7 test accounts (all code: 123456):
- Super admin, Admin, Owner, Manager, Front desk, Trainer, Member

## Debugging

### Common Issues
| Issue | Solution |
|---|---|
| `env.json` not found | Copy `env.example.json` → `env.json`, fill credentials |
| Supabase connection failed | Check `SUPABASE_URL` and `SUPABASE_ANON_KEY` in `env.json` |
| RLS blocking queries | Check `has_venue_permission` / `has_permission` in SQL |
| Migration failed | Ensure idempotent; check `tests/database/` |
| Push not working | Deploy VAPID/FCM secrets; rebuild web with `VAPID_PUBLIC_KEY` |
| Email not sending | Deploy SMTP secrets; check `send-email` logs |
| Ask AI not working | Deploy Cloudflare AI secrets; check function logs |

### Logging
```dart
// In Flutter: use debugPrint (not print)
debugPrint('Debug info: $variable');

// Supabase errors: check Supabase Dashboard → Logs
// Edge Functions: Supabase Dashboard → Edge Functions → [name] → Logs
// Database: Supabase Dashboard → Database → Logs
```

### Hot Reload
- **Web**: `r` in terminal (hot reload), `R` (hot restart), `q` (quit)
- **Mobile**: Same in terminal or VS Code debug toolbar

## Code Style Enforcement

### flutter analyze
```bash
flutter analyze  # Must pass with 0 issues
```

### Lint Rules (from analysis_options.yaml)
- Single quotes
- Declared return types
- No `print` (use `debugPrint`)
- No unused imports
- Prefer `const` constructors
- And more...

### Hand Formatting
- **NEVER** run `dart format` on folders or files you didn't create
- Code uses long lines (~120-150 columns)
- Match surrounding style by hand

## Git Workflow

### Branching
- Feature branches from `main`
- PRs for review (when applicable)
- `main` = production (auto-deploys web)

### Commits
- **Commit only when asked**
- **Push to main publishes website** (Cloudflare Pages)
- Inspect: `git status`, `git diff`, `git log --oneline -10`
- Stage only intended files
- Never commit secrets (`env.json`, `deploy.local.sh`)

### Conventional Commits (Preferred)
```
feat: add trainer attendance tracking
fix: handle pause edge case on renewal
docs: update API_OVERVIEW.md
refactor: extract repository method
test: add gym_repository_test.dart
```

## Performance Considerations

### Token Efficiency (AI-Assisted Development)
- Use `grep -rn` to find symbols
- Read only relevant lines (offset/limit)
- Don't explore to get oriented - use the map in CLAUDE.md
- No subagents for searches a grep can answer

### App Performance
- **Lazy loading**: Module routes loaded on demand
- **Pagination**: Not yet implemented (small datasets)
- **Caching**: Riverpod providers cache; `AsyncValueView` shows skeleton
- **Images**: WebP (brand), compressed uploads
- **Bundle size**: Tree-shaking, deferred components

## Accessibility
- Semantic widgets
- Contrast ratios (light theme default)
- Reduce motion respected (`reduceMotion(context)`)
- Screen reader labels on interactive elements
- Touch targets minimum 48x48dp

## Internationalization
- **Currently**: English only (UI)
- **AI**: Basic Dzongkha support (limited)
- **Dates**: Bhutan timezone (Asia/Thimphu)
- **Numbers**: Western numerals
- **Future**: Add `intl` translations for Dzongkha

## Related Documentation
- `CODING_STANDARDS.md` - Detailed code style
- `ARCHITECTURE.md` - System architecture
- `API_OVERVIEW.md` - API/Database functions
- `DEPLOYMENT_GUIDELINES.md` - Deployment procedures
- `SECURITY_GUIDELINES.md` - Security practices