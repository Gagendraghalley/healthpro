# Coding Standards - Health Pro

## Language & Tools
- **Language**: Dart (Flutter)
- **Package Manager**: Dart pub workspace (`flutter pub get` at root)
- **Formatter**: **Never run `dart format` on folders or files you didn't create**. Code is hand-formatted with long lines (~120-150 columns). Match surrounding style by hand.
- **Linter**: `flutter analyze` (currently 0 issues)
- **No `print` statements** - use proper logging

## Code Style Rules

### Quotes
- **Single quotes only** for strings
- Double quotes only when string contains single quotes

### Return Types
- **Always declare return types** on functions and methods

### Naming Conventions
| Element | Convention | Example |
|---|---|---|
| Classes | PascalCase | `GymMember`, `ServiceNav` |
| Files | snake_case | `gym_repository.dart`, `members_screens.dart` |
| Variables/Functions | camelCase | `memberCode`, `registerMember()` |
| Constants | lowerCamelCase or UPPER_SNAKE | `defaultReminderDays`, `VAPID_PUBLIC_KEY` |
| Private | underscore prefix | `_controller`, `_buildCard()` |
| Booleans | `is`, `has`, `can`, `should` prefix | `isActive`, `hasPermission` |

### Imports
```dart
// 1. Dart core
import 'dart:async';

// 2. Flutter
import 'package:flutter/material.dart';

// 3. Packages (alphabetical)
import 'package:supabase_flutter/supabase_flutter.dart';

// 4. Relative (health_pro_core first, then same package)
import 'package:health_pro_core/health_pro_core.dart';
import '../data/gym_models.dart';
import 'member_card.dart';
```

## Project Structure Conventions

### Package Structure
```
packages/health_pro_core/lib/src/
├── shell/          # PlatformShell, ServiceNav, StartPage
├── module/         # HealthProModule contract
├── router/         # AppRouter, CoreRoutes, RouteGuard
├── auth/           # Sign-in, InstallAppButton
├── access/         # Roles, permissions, users, organisations
├── venues/         # Venue model/repository/screens
├── masters/        # Locations, service types
├── people/         # My QR, Person QR
├── theme/          # Brand, AppTheme, ThemeMode, PhoneSized
├── widgets/        # DashboardKit, Motion, Common, Feedback, DataGrid, AppPage, FormFields, SearchableDropdown, Art3D
├── assistant/      # Ask AI integration
├── push/           # Push notifications
├── pwa/            # PWA/Install app
├── notifications/  # In-app notifications
├── payments/       # Payment infrastructure
├── admin/          # Admin screens
├── profiles/       # User profiles
└── utils/          # Utilities

packages/gym_membership/lib/src/
├── data/           # Repository, models, business logic
├── screens/        # All UI screens
├── shell/          # GymNavigation, CurrentGym
├── dashboard/      # Owner dashboard
├── welcome/        # Public welcome page
└── widgets/        # Gym-specific widgets
```

### File Organization
- **One main class per file** (usually)
- **Private helpers** at bottom of file or in separate `_helpers.dart` if many
- **Constants** at top of file or in `constants.dart` if shared

## Flutter/Dart Patterns

### State Management
- **Riverpod** (implied by `ref`, `AsyncValue`, `Provider`)
- Use `AsyncValueView` for loading/error/data states (shows LoadingSkeleton)
- `ref.read()` for one-off, `ref.watch()` for reactive

### Repository Pattern
```dart
// packages/gym_membership/lib/src/data/gym_repository.dart
class GymRepository {
  final SupabaseClient _supabase;
  
  GymRepository(this._supabase);
  
  Future<List<GymMember>> getMembers(String venueId) async {
    final data = await _supabase
        .from('gym_members')
        .select('*, person:people(*)')
        .eq('venue_id', venueId);
    return data.map(GymMember.fromJson).toList();
  }
  
  Future<void> registerMember(RegisterMemberInput input) async {
    await _supabase.rpc('gym_register_member', params: input.toJson());
  }
}
```

### Models (JSON Serializable)
```dart
// packages/gym_membership/lib/src/data/gym_models.dart
@freezed
class GymMember with _$GymMember {
  const factory GymMember({
    required String id,
    required String venueId,
    required String personId,
    required String memberCode,
    required DateTime dateOfJoining,
    // ...
    Person? person,
    GymSubscription? currentSubscription,
  }) = _GymMember;
  
  factory GymMember.fromJson(Map<String, dynamic> json) => _$GymMemberFromJson(json);
}
```

### UI Components

#### AppPage (Standard Page Wrapper)
```dart
AppPage(
  title: 'Members',
  actions: PageActions(  // Page's own buttons at top of content
    children: [
      IconButton(icon: Icon(Icons.add), onPressed: () => _registerMember()),
    ],
  ),
  child: MembersList(),
)
```

#### ServiceNav (Module Menu Section)
```dart
// packages/gym_membership/lib/src/shell/gym_navigation.dart
class GymNavigation extends ServiceNav {
  @override
  List<NavSection> buildSections(BuildContext context, Access access) {
    return [
      NavSection(
        title: 'Front desk',
        destinations: [
          if (access.can(GymPermissions.checkIn))
            NavDestination(
              label: 'Check-in',
              icon: Icons.qr_code_scanner,
              route: '/gyms/$venueId/check-in',
            ),
          // ...
        ],
        actions: [  // Shows in top bar on Members & Check-in only
          ServiceAction(label: 'New member', route: '/gyms/$venueId/register'),
        ],
      ),
      // ...
    ];
  }
}
```

#### DashboardKit Widgets
```dart
ConsoleCard(
  title: 'Today',
  child: ConsoleKpi(
    value: 42,
    label: 'Check-ins',
    trend: +5,
  ),
)

ConsoleLineChart(
  data: [10, 20, 15, 30],
  labels: ['Mon', 'Tue', 'Wed', 'Thu'],
  color: context.brand.primary,
)

ConsoleRing(
  progress: 0.75,
  label: 'Capacity',
  value: '75%',
)
```

### Motion & Animations
```dart
// Use Motion timings
AnimatedCount(
  value: count,
  duration: Motion.medium,
)

// Cards rise on hover (desktop)
HoverLift(child: MyCard())

// Staggered entrance
FadeSlideIn.staggered(
  index: index,
  child: MyCard(),
)

// Respect reduce motion
if (reduceMotion(context)) {
  return Child(); // No animation
}
```

### Theme & Colors
```dart
// Light theme is default
// Light-only colors go through LightColors / Brand.pick(light, dark)
Container(
  color: context.brand.primary,  // Brand.pick handles light/dark
)

// Never change dark-mode values directly
// Use LightColors for light-only: LightColors.surface, LightColors.onSurface
```

### Phone Sizing
```dart
// Global phone sizing via PhoneSized
PhoneSized(
  child: Text('Responsive text'),
)

// Don't shrink sizes per screen
```

## Permission Checks
```dart
// In UI: access.can(permissionKey)
if (access.can(GymPermissions.members)) {
  // Show member management
}

// In repository: RPC functions check permissions server-side
await _supabase.rpc('gym_register_member', params: {...});
// Function has: IF NOT has_venue_permission(p_venue_id, 'gym.register') THEN RAISE...
```

## Constants & Configuration

### Permission Keys (gym_permissions.dart)
```dart
class GymPermissions {
  static const String members = 'gym.members';
  static const String payments = 'gym.payments';
  static const String checkIn = 'gym.check_in';
  static const String plans = 'gym.plans';
  static const String register = 'gym.register';
  static const String trainers = 'gym.trainers';
  static const String inventory = 'gym.inventory';
  static const String income = 'venue.income';
  static const String roles = 'venue.roles';
}
```

### Module Key
```dart
// In gym_module.dart
static const String key = 'gym_membership';
// Matches app_modules.key in database
```

## Testing

### Unit/Widget Tests
```bash
# Run in package directory
cd packages/gym_membership && flutter test -r failures-only test/gym_repository_test.dart
cd packages/health_pro_core && flutter test -r failures-only
cd apps/health_pro_app && flutter test -r failures-only
```

### Database Tests
```bash
# Requires local PostgreSQL
scripts/test_database.sh 2>&1 | grep -E 'FAIL|ERROR|PASSED'
```

### Edge Function Tests
```bash
# Requires Deno
deno test tests/functions/
```

### Test File Naming
- `<name>_test.dart` for Dart tests
- `*_test.sql` for database tests
- `*_test.ts` for Deno tests

## Git & Commits

### Commit Rules
- **Commit or push only when asked**
- **Push to main publishes website** (Cloudflare Pages auto-deploy)
- Write concise commit messages matching repo style
- Inspect `git status`, `git diff`, `git log --oneline -10` before committing
- Stage only intended files
- Never commit secrets (`env.json`, `deploy.local.sh`)

### Branching
- Work on feature branches
- PRs for review (when applicable)
- Main branch = production

## Migrations (Database Changes)

### Rules
1. **Never edit an applied migration**
2. **Add new migration with next timestamp**: `YYYYMMDDNNNNNN_name.sql`
3. **Migrations must be safe to re-run** (idempotent)
4. **Cover DB changes in `tests/database/*_test.sql`**
5. **New test file also goes into `scripts/test_database.sh`**

### Migration Template
```sql
-- supabase/migrations/20261202000001_new_feature.sql
-- Safe to re-run

-- New table
CREATE TABLE IF NOT EXISTS public.new_table (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  venue_id uuid REFERENCES public.venues(id) ON DELETE CASCADE,
  name text NOT NULL,
  created_at timestamptz DEFAULT now()
);

-- RLS
ALTER TABLE public.new_table ENABLE ROW LEVEL SECURITY;

CREATE POLICY "venue_staff_read" ON public.new_table
  FOR SELECT USING (
    venue_id IN (
      SELECT venue_id FROM public.venue_staff
      WHERE person_id = (SELECT id FROM public.people WHERE email = (SELECT email FROM auth.users WHERE id = auth.uid()))
      AND public.has_venue_permission(venue_id, 'gym.some_permission')
    )
  );

-- Function
CREATE OR REPLACE FUNCTION public.new_function(p_venue_id uuid, p_name text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  IF NOT public.has_venue_permission(p_venue_id, 'gym.some_permission') THEN
    RAISE EXCEPTION 'Permission denied';
  END IF;
  
  INSERT INTO public.new_table (venue_id, name)
  VALUES (p_venue_id, p_name)
  RETURNING id;
END;
$$;

-- Grant
GRANT EXECUTE ON FUNCTION public.new_function(uuid, text) TO authenticated;
```

## Common Patterns to Follow

### 1. Module Registration (main.dart)
```dart
// apps/health_pro_app/lib/main.dart
final modules = <HealthProModule>[
  HealthProCoreModule(),
  GymModule(),
  // CoachingModule(), // Future
];
```

### 2. Route Guards
```dart
// packages/health_pro_core/lib/src/router/route_guard.dart
GoRoute(
  path: '/gyms/:venueId',
  builder: (context, state) {
    final venueId = state.pathParameters['venueId']!;
    return RouteGuard(
      requiredPermission: GymPermissions.members,
      venueId: venueId,
      child: GymShell(venueId: venueId),
    );
  },
  routes: gymRoutes, // From gym_membership
)
```

### 3. AsyncValueView for Data Loading
```dart
final membersAsync = ref.watch(membersProvider(venueId));

AsyncValueView(
  value: membersAsync,
  data: (members) => MembersList(members: members),
  empty: EmptyState(
    icon: Icons.people_outline,
    title: 'No members yet',
    action: TextButton(onPressed: registerMember, child: Text('Register member')),
  ),
)
```

### 4. Feedback with runAction
```dart
await runAction(
  context: context,
  future: repository.registerMember(input),
  onSuccess: (result) {
    showFeedback(context, 'Member registered', type: FeedbackType.success);
    Navigator.pop(context);
  },
  onError: (error) {
    showFeedback(context, 'Failed: $error', type: FeedbackType.error);
  },
);
```

## Anti-Patterns to Avoid

| ❌ Don't | ✅ Do |
|---|---|
| `dart format` on existing files | Hand-format to match surrounding style |
| Mock data in app | Use real Supabase data |
| Change routes/permissions/API unless asked | Keep existing contracts |
| Tie gym code to 'gym' type | Use `gymModuleRuns(venue)` and `module_key` |
| Put page buttons in `AppPage(actions:)` | Use `PageActions` at top of content |
| Read entire large files (3.5k+ lines) | `grep` + read offset/limit |
| Create subagents for grep-able searches | Use `grep -rn` directly |
| Edit applied migrations | Add new migration with next timestamp |
| Commit/push without being asked | Wait for explicit request |

## Asset Management
- **Brand sources**: `packages/health_pro_core/tool/brand/` (not in assets/)
- **Regenerate**: `cd packages/health_pro_core && flutter test tool/brand_images.dart`
- **Requires**: `cwebp` (`brew install webp`)
- **Old assets**: Delete when replaced

## Environment & Secrets
- **Never read or print** `deploy.local.sh` or `env.json`
- **Secrets** passed via environment variables to deploy scripts
- **env.json** (gitignored): Supabase URL + anon key for local dev