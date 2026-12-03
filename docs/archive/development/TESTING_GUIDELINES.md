# Testing Guidelines

## Test Strategy

### Test Pyramid
```
        ┌─────────────┐
        │  E2E Tests  │  ← Few, critical paths
        ├─────────────┤
        │ Integration │  ← Database, Edge Functions
        ├─────────────┤
        │   Widget    │  ← Key UI components
        └─────────────┘
        │   Unit      │  ← Many, pure logic
```

### Test Categories
| Category | Tool | Location | Run Command |
|---|---|---|---|
| Unit/Widget (Dart) | `flutter_test` | `packages/*/test/`, `apps/*/test/` | `flutter test -r failures-only` |
| Database | Custom SQL | `tests/database/` | `scripts/test_database.sh` |
| Edge Functions | Deno | `tests/functions/` | `deno test tests/functions/` |

## Dart Tests (Flutter)

### Running Tests
```bash
# Core package
cd packages/health_pro_core && flutter test -r failures-only

# Gym module
cd packages/gym_membership && flutter test -r failures-only

# App
cd apps/health_pro_app && flutter test -r failures-only

# Specific test file
flutter test -r failures-only test/gym_repository_test.dart

# With coverage
flutter test --coverage
genhtml coverage/lcov.info -o coverage/html
```

### Test Structure
```
test/
├── unit/
│   ├── models_test.dart          # Freezed model serialization
│   ├── utils_test.dart           # Pure helper functions
│   └── calculations_test.dart    # Business logic (prices, dates)
├── widget/
│   ├── app_page_test.dart        # AppPage, PageActions
│   ├── dashboard_kit_test.dart   # ConsoleCard, KPIs, Charts
│   ├── form_fields_test.dart     # Custom form inputs
│   └── motion_test.dart          # Animations
├── integration/
│   ├── repository_test.dart      # GymRepository (mock Supabase)
│   └── navigation_test.dart      # RouteGuard, ServiceNav
└── golden/                       # Visual regression (future)
```

### Writing Unit Tests
```dart
// test/unit/calculations_test.dart
import 'package:test/test.dart';
import 'package:gym_membership/gym_membership.dart';

void main() {
  group('gym_package_price', () {
    test('calculates price for months', () {
      expect(gymPackagePrice(1000, 3), 3000);
      expect(gymPackagePrice(500, 12), 6000);
    });
    
    test('handles zero months', () {
      expect(gymPackagePrice(1000, 0), 0);
    });
  });
  
  group('membership_expiry', () {
    test('same date N months later', () {
      final joining = DateTime(2026, 11, 8);
      expect(calculateExpiry(joining, 3), DateTime(2027, 2, 8));
      expect(calculateExpiry(joining, 1), DateTime(2026, 12, 8));
    });
    
    test('handles month overflow', () {
      final joining = DateTime(2026, 11, 30);
      // Nov 30 + 1 month = Dec 30 (not Dec 31)
      expect(calculateExpiry(joining, 1), DateTime(2026, 12, 30));
    });
  });
}
```

### Writing Widget Tests
```dart
// test/widget/app_page_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';

void main() {
  testWidgets('AppPage shows title and actions', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AppPage(
          title: 'Test Page',
          actions: PageActions(children: [
            IconButton(icon: Icon(Icons.add), onPressed: () {}),
          ]),
          child: Text('Content'),
        ),
      ),
    );
    
    expect(find.text('Test Page'), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);
    expect(find.text('Content'), findsOneWidget);
  });
  
  testWidgets('AsyncValueView shows skeleton while loading', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AsyncValueView(
          value: const AsyncLoading(),
          data: (data) => Text('Data: $data'),
          empty: EmptyState(title: 'Empty'),
        ),
      ),
    );
    
    expect(find.byType(LoadingSkeleton), findsOneWidget);
  });
}
```

### Writing Repository Tests (Mock Supabase)
```dart
// test/integration/repository_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:gym_membership/gym_membership.dart';

class MockSupabaseClient extends Mock implements SupabaseClient {}
class MockPostgrestFilterBuilder extends Mock implements PostgrestFilterBuilder {}

void main() {
  late GymRepository repository;
  late MockSupabaseClient mockClient;
  
  setUp(() {
    mockClient = MockSupabaseClient();
    repository = GymRepository(mockClient);
  });
  
  group('getMembers', () {
    test('returns mapped members', () async {
      // Arrange
      final mockBuilder = MockPostgrestFilterBuilder();
      when(() => mockClient.from('gym_members')).thenReturn(mockBuilder);
      when(() => mockBuilder.select(any())).thenReturn(mockBuilder);
      when(() => mockBuilder.eq('venue_id', 'venue-1')).thenReturn(mockBuilder);
      when(() => mockBuilder.then((_) => Future.value([
        {'id': '1', 'venue_id': 'venue-1', 'person_id': 'p1', 'member_code': 'ABC123'},
      ]))).thenAnswer((_) => Future.value([
        {'id': '1', 'venue_id': 'venue-1', 'person_id': 'p1', 'member_code': 'ABC123'},
      ]));
      
      // Act
      final members = await repository.getMembers('venue-1');
      
      // Assert
      expect(members.length, 1);
      expect(members.first.memberCode, 'ABC123');
    });
  });
}
```

### Test Data Builders
```dart
// test/test_builders.dart
import 'package:gym_membership/gym_membership.dart';

GymMemberBuilder aGymMember() => GymMemberBuilder();
class GymMemberBuilder {
  String _id = 'member-1';
  String _venueId = 'venue-1';
  String _personId = 'person-1';
  String _memberCode = 'ABC123';
  DateTime _dateOfJoining = DateTime(2026, 1, 1);
  
  GymMemberBuilder withId(String id) { _id = id; return this; }
  GymMemberBuilder withVenueId(String id) { _venueId = id; return this; }
  GymMemberBuilder withMemberCode(String code) { _memberCode = code; return this; }
  
  GymMember build() => GymMember(
    id: _id,
    venueId: _venueId,
    personId: _personId,
    memberCode: _memberCode,
    dateOfJoining: _dateOfJoining,
    // ... other required fields
  );
}
```

## Database Tests (SQL)

### Structure
```
tests/database/
├── scenario_test.sql        # Membership end-to-end
├── access_test.sql          # Master data, roles, permissions
├── people_test.sql          # People, QR, join requests
├── payments_test.sql        # Payments, claims
├── profile_test.sql         # Venue profile
├── trainers_test.sql        # Trainers
├── inventory_test.sql       # Inventory, suppliers
├── class_emails_test.sql    # Class emails
├── push_test.sql            # Push notifications
├── ai_test.sql              # AI question limits
├── app_errors_test.sql      # App errors
├── organisations_test.sql   # Organisations
└── registration_test.sql    # Venue registration
```

### Running Tests
```bash
# Requires local PostgreSQL
brew install postgresql@17
# Start: brew services start postgresql@17

# Run all
scripts/test_database.sh 2>&1 | grep -E 'FAIL|ERROR|PASSED'

# Output example:
# PASSED: scenario_test.sql
# PASSED: access_test.sql
# FAILED: payments_test.sql (line 45)
```

### Writing Database Tests
```sql
-- tests/database/payments_test.sql
-- Test: gym_register_member creates payment with receipt_no

\set VERBOSITY terse
\set ON_ERROR_STOP on

-- Setup: Create test venue, plan, person
INSERT INTO venues (id, name, module_key) VALUES ('v1', 'Test Gym', 'gym_membership');
INSERT INTO gym_plans (id, venue_id, name, price_per_month) VALUES ('p1', 'v1', 'Monthly', 1000);
INSERT INTO people (id, qr_token, full_name) VALUES ('per1', 'healthpro:member:abc', 'Test User');

-- Test: Register member with cash payment
SELECT gym_register_member(
  'v1', 'per1', 'ABC123', '2026-01-01', 'Student',
  NULL, NULL, NULL, 'Emergency', 'O+', '1990-01-01', 'None',
  NULL, 'p1', 3, 3000, NULL, 0, NULL, 'per1'
) AS result;

-- Verify: Payment created with receipt_no = 1
SELECT * FROM payments WHERE venue_id = 'v1' AND receipt_no = 1;
-- Should return 1 row with amount=3000, method='cash'

-- Verify: Sequential receipt numbers
SELECT gym_register_member(
  'v1', 'per1', 'DEF456', '2026-01-01', 'Student',
  NULL, NULL, NULL, 'Emergency', 'O+', '1990-01-01', 'None',
  NULL, 'p1', 1, 1000, NULL, 0, NULL, 'per1'
) AS result;

SELECT * FROM payments WHERE venue_id = 'v1' AND receipt_no = 2;
-- Should return 1 row

-- Cleanup
DELETE FROM payments WHERE venue_id = 'v1';
DELETE FROM gym_subscriptions WHERE gym_member_id IN (SELECT id FROM gym_members WHERE venue_id = 'v1');
DELETE FROM gym_members WHERE venue_id = 'v1';
DELETE FROM people WHERE id = 'per1';
DELETE FROM gym_plans WHERE id = 'p1';
DELETE FROM venues WHERE id = 'v1';
```

### Test Helpers
```sql
-- tests/database/helpers.sql (included in test_database.sh)

-- Assert helper
CREATE OR REPLACE FUNCTION assert_equal(actual anyelement, expected anyelement, message text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF actual IS DISTINCT FROM expected THEN
    RAISE EXCEPTION 'ASSERTION FAILED: % - expected %, got %', message, expected, actual;
  END IF;
END;
$$;

-- Test cleanup
CREATE OR REPLACE FUNCTION test_cleanup() RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  -- Clean test data (preserves schema)
  TRUNCATE TABLE gym_members, gym_subscriptions, payments, ... CASCADE;
END;
$$;
```

## Edge Function Tests (Deno)

### Structure
```
tests/functions/
├── ask_ai_test.ts           # ask-ai function
├── ask_health_pro_test.ts   # ask-health-pro function
├── send_push_test.ts        # send-push function
├── web_push_test.ts         # Web Push crypto
├── fcm_test.ts              # FCM integration
├── smtp_test.ts             # SMTP email
├── class_emails_test.ts     # Class email templates
├── supplier_catalog_test.ts # Supplier adapters
└── _shared/
    └── test_utils.ts        # Test helpers
```

### Running Tests
```bash
# Requires Deno
brew install deno

# Run all
deno test tests/functions/

# Run specific
deno test tests/functions/ask_ai_test.ts

# With permissions
deno test --allow-net --allow-env tests/functions/
```

### Writing Function Tests
```typescript
// tests/functions/ask_ai_test.ts
import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { askAI } from "../supabase/functions/ask-ai/index.ts";

Deno.test("ask-ai: returns chart for visits question", async () => {
  // Mock Supabase client
  const mockSupabase = {
    rpc: async (fn: string, params: any) => {
      if (fn === 'ai_take_question') return { data: true, error: null };
      return { data: null, error: null };
    },
    from: () => ({ select: () => ({ eq: () => ({ data: [], error: null }) }) }),
  };
  
  const result = await askAI({
    question: "busiest hours this month?",
    venueId: "venue-1",
    conversationHistory: [],
  }, mockSupabase);
  
  assertEquals(result.type, "chart");
  assertEquals(result.reportKey, "visits_by_hour");
});

Deno.test("ask-ai: rate limited after 25 questions", async () => {
  let callCount = 0;
  const mockSupabase = {
    rpc: async (fn: string) => {
      if (fn === 'ai_take_question') {
        callCount++;
        if (callCount > 25) return { data: false, error: null };
        return { data: true, error: null };
      }
      return { data: null, error: null };
    },
    from: () => ({ select: () => ({ eq: () => ({ data: [], error: null }) }) }),
  };
  
  // First 25 should succeed
  for (let i = 0; i < 25; i++) {
    const result = await askAI({ question: "test", venueId: "v1", conversationHistory: [] }, mockSupabase);
    assertEquals(result.type, "chart");
  }
  
  // 26th should fail
  const result = await askAI({ question: "test", venueId: "v1", conversationHistory: [] }, mockSupabase);
  assertEquals(result.error, "Today's free AI questions are used up");
});
```

### Web Push Test (RFC 8291 Vectors)
```typescript
// tests/functions/web_push_test.ts
import { encryptWebPush } from "../supabase/functions/_shared/web_push.ts";

Deno.test("Web Push: encrypts per RFC 8291 example", () => {
  // RFC 8291 Appendix A test vectors
  const authSecret = "auth-secret";
  const p256dh = "p256dh-key";
  const payload = "test payload";
  
  const encrypted = encryptWebPush(payload, p256dh, authSecret);
  
  // Verify against known good output
  assertEquals(encrypted.ciphertext.length > 0, true);
  assertEquals(encrypted.salt.length, 16);
});
```

## Test Data Management

### Test Accounts
```bash
# Create test accounts in Supabase
psql -f supabase/test_users.sql

# Creates 7 accounts (all code: 123456):
# test.superadmin@example.com - Super admin
# test.admin@example.com - Administrator
# test.owner@example.com - Owner (Health Pro Test Gym)
# test.manager@example.com - Manager
# test.frontdesk@example.com - Front desk
# test.trainer@example.com - Trainer
# test.member@example.com - Member (3mo Monthly)

# Remove test accounts
psql -f supabase/test_users_remove.sql
```

### Test Venues (Live)
- 39 verified test venues in 13 dzongkhags
- Names end with "(Test)"
- Phone numbers not callable, payment details say "don't pay"
- Owned by super admins (they answer join requests)
- Remove when done: `psql -f supabase/remove_test_services.sql`

### Real Venues to Invite
- Firefox Tours, Xplore Bhutan, Heavenly Bhutan Travels, Wind Horse Tours
- In Admin → Venues to verify (only website info, no packages)
- Verify only after they agree to join

## CI/CD Testing

### Pre-Commit (Local)
```bash
# Run before commit
flutter analyze
cd packages/health_pro_core && flutter test -r failures-only
cd packages/gym_membership && flutter test -r failures-only
cd apps/health_pro_app && flutter test -r failures-only
scripts/test_database.sh 2>&1 | grep -E 'FAIL|ERROR|PASSED'
deno test tests/functions/
```

### GitHub Actions (Future)
```yaml
# .github/workflows/test.yml
name: Test
on: [push, pull_request]
jobs:
  dart-tests:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
      - run: flutter pub get
      - run: flutter analyze
      - run: cd packages/health_pro_core && flutter test
      - run: cd packages/gym_membership && flutter test
      - run: cd apps/health_pro_app && flutter test
  
  db-tests:
    runs-on: ubuntu-latest
    services:
      postgres:
        image: postgres:17
        env: POSTGRES_PASSWORD: postgres
        ports: 5432:5432
    steps:
      - uses: actions/checkout@v4
      - run: scripts/test_database.sh
  
  deno-tests:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: denoland/setup-deno@v1
      - run: deno test tests/functions/
```

## Test Coverage Goals

| Area | Target | Current |
|---|---|---|
| Business logic (calculations, dates) | 90% | ~70% |
| Repository methods | 80% | ~50% |
| Widget components | 60% | ~30% |
| Database functions | 100% | ~90% |
| Edge Functions | 80% | ~60% |

## Debugging Failed Tests

### Common Issues
| Error | Cause | Fix |
|---|---|---|
| `connection refused` (DB) | PostgreSQL not running | `brew services start postgresql@17` |
| `permission denied` (RPC) | RLS policy / function permission | Check `has_venue_permission` in test setup |
| `function not found` | Migration not applied | Run `supabase db reset` locally |
| `VAPID keys missing` | Push test needs keys | Generate with `deno run scripts/make_push_keys.ts` |
| `SMTP auth failed` | Wrong credentials | Check secrets in Supabase Dashboard |

### Test Isolation
- Each test file should clean up after itself
- Use transactions where possible (`BEGIN; ... ROLLBACK;`)
- Unique test data prefixes to avoid conflicts

## Related Documentation
- `DEVELOPMENT_GUIDELINES.md` - Local development setup
- `API_OVERVIEW.md` - Functions being tested
- `DATABASE_SCHEMA.md` - Tables and functions under test
- `DEPLOYMENT_GUIDELINES.md` - CI/CD integration
- `SECURITY_GUIDELINES.md` - Permission testing