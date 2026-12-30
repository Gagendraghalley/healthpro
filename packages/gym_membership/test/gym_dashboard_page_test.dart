import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_membership/gym_membership.dart';
import 'package:gym_membership/src/dashboard/gym_dashboard_page.dart';
import 'package:gym_membership/src/data/follow_ups.dart';
import 'package:health_pro_core/health_pro_core.dart';

/// Sales & counter, turned on (its own package; only its key matters here).
class _Counter extends HealthProModule {
  const _Counter();
  @override
  String get key => 'sales_counter';
  @override
  String get name => 'Sales & counter';
  @override
  String get description => 'The counter';
  @override
  IconData get icon => Icons.point_of_sale_rounded;
}

/// A gym with four registered members (one package ending in 3 days, one in
/// 20, one ended, one with only a request), a week of check-ins, membership
/// payments and a sale at the counter, as the database would give them: no
/// Supabase needed.
List<Override> sampleGym({required String role, bool newGym = false}) {
  final today = BhutanTime.today();
  DateTime day(int offset) => DateTime(today.year, today.month, today.day + offset);
  final venue = Venue.fromJson({
    'id': 'g1',
    'type': gymVenueType,
    'name': 'Druk Fitness Club',
    'dzongkhag': 'Thimphu',
    'verification_status': 'verified',
    'created_at': '2026-11-01T00:00:00Z',
  });
  GymSubscription sub(String id, String member, String name, String status, int? from, int? to, {int activatedDaysAgo = 0}) =>
      GymSubscription(
        id: id,
        venueId: 'g1',
        memberId: member,
        gymMemberId: member,
        memberName: name,
        memberPhone: '+9751712345${id.substring(1)}',
        planName: 'Monthly',
        durationDays: 30,
        price: 1500,
        status: status,
        startDate: from == null ? null : day(from),
        endDate: to == null ? null : day(to),
        requestedAt: DateTime.now().toUtc().subtract(Duration(days: activatedDaysAgo + 1)),
        activatedAt: status == SubscriptionStatus.pending ? null : DateTime.now().toUtc().subtract(Duration(days: activatedDaysAgo)),
      );
  final subs = [
    sub('s1', 'm1', 'Tshering Wangchuk', SubscriptionStatus.active, -10, 19),
    sub('s2', 'm2', 'Pema Dema', SubscriptionStatus.active, -27, 2),
    sub('s3', 'm3', 'Karma Lhamo', SubscriptionStatus.expired, -60, -31, activatedDaysAgo: 60),
    sub('s4', 'm4', 'Sonam Choden', SubscriptionStatus.pending, null, null),
  ];
  GymMember member(String id, String name, String joined) => GymMember.fromJson({
        'id': id, 'venue_id': 'g1', 'code': 'C$id', 'qr_token': '0123456789abcdef0123456789abcdef', 'full_name': name,
        'phone': '+97517000$id'.replaceAll('m', '0'), 'joined_on': joined, 'created_at': '2026-10-01T04:00:00Z',
      });
  final checkIns = [
    for (var i = 0; i < 5; i++)
      GymCheckIn(
        id: 'c$i',
        venueId: 'g1',
        memberId: 'm1',
        memberName: 'Tshering Wangchuk',
        checkedInAt: DateTime.now().toUtc().subtract(Duration(hours: 3 + 20 * i)),
      ),
  ];
  Payment pay(String id, String module, int amount, int daysAgo, String method, {String? payer}) => Payment.fromJson({
        'id': id,
        'venue_id': 'g1',
        'module_key': module,
        'amount': amount,
        'method': method,
        'status': 'completed',
        'receipt_no': int.parse(id.substring(1)) + 1,
        'payer_name': payer,
        'created_at': bhutanMidnightUtc(day(-daysAgo)).add(const Duration(hours: 4)).toIso8601String(),
      });
  final payments = [
    // Today 1,500; yesterday 3,000; the 7 days 19,500.
    for (var i = 0; i < 7; i++) pay('p$i', gymModuleKey, 1500 * (i % 3 + 1), i, i.isEven ? 'mbob' : 'cash', payer: 'Tshering Wangchuk'),
    pay('p9', 'sales_counter', 250, 0, 'cash'),
  ];
  // Front desk's default permissions (20261108000003_gym_permissions.sql,
  // gym.register from 20261108000004, sales.counter from 20261210000001);
  // the owner has everything.
  final permissions = role == VenueRole.staff
      ? const {GymPermission.register, GymPermission.members, GymPermission.payments, GymPermission.checkIn, 'sales.counter'}
      : const <String>{};
  final manages = VenueAccess(venue, role, permissions: permissions).can(VenuePermission.income);
  return [
    currentUserIdProvider.overrideWithValue('u1'),
    venueAccessProvider.overrideWith((ref, id) async => VenueAccess(venue, role, permissions: permissions)),
    myVenuesProvider.overrideWith((ref) async => [MyVenue(venue, role, permissions: permissions)]),
    myProfileProvider.overrideWith((ref) async => Profile.fromJson({'id': 'u1', 'full_name': 'Kinley Dorji'})),
    enabledModulesProvider.overrideWith((ref) async => const [_Counter()]),
    gymSubscriptionsProvider.overrideWith((ref, id) async => newGym ? const <GymSubscription>[] : subs),
    gymDashboardProvider.overrideWith((ref, id) async => GymDashboard(
          pending: 1,
          active: 2,
          expiringSoon: 1,
          checkInsToday: 4,
          incomeThisMonth: manages ? 13500 : null,
        )),
    gymRecentCheckInsProvider.overrideWith((ref, id) async => checkIns),
    venuePaymentsProvider.overrideWith((ref, q) async => [for (final p in payments) if (p.moduleKey == q.moduleKey) p]),
    gymMembersProvider.overrideWith((ref, id) async => [
          if (!newGym) ...[
            member('m1', 'Tshering Wangchuk', '2026-10-01'),
            member('m2', 'Pema Dema', '2026-10-01'),
            member('m3', 'Karma Lhamo', '2026-09-01'),
            member('m4', 'Sonam Choden', BhutanTime.formatIsoDate(today)),
          ],
        ]),
    gymPlansProvider.overrideWith((ref, q) async => newGym
        ? const <GymPlan>[]
        : const [GymPlan(id: 'p1', venueId: 'g1', name: 'Monthly', durationDays: 30, price: 1500, isActive: true)]),
    venueStaffProvider.overrideWith((ref, id) async => [
          VenueStaffMember(venueId: 'g1', userId: 'u1', role: 'owner', name: 'Kinley Dorji'),
          if (!newGym) VenueStaffMember(venueId: 'g1', userId: 'u2', role: 'staff', name: 'Pema'),
        ]),
    unreadCountProvider.overrideWithValue(0),
    // Two people waiting to join and an online payment to confirm.
    gymWaitingRequestsProvider.overrideWith((ref, id) async => newGym ? 0 : 2),
    gymWaitingPaymentsProvider.overrideWith((ref, id) async => newGym ? 0 : 1),
    gymEnquiriesProvider.overrideWith((ref, id) async => const <GymEnquiry>[]),
  ];
}

Future<void> showDashboard(WidgetTester tester, Size size,
    {String role = VenueRole.owner, bool dark = false, bool newGym = false}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    // A new scope each time: its overrides are the ones that count.
    key: UniqueKey(),
    overrides: sampleGym(role: role, newGym: newGym),
    child: MaterialApp(theme: dark ? AppTheme.dark : AppTheme.light, home: const GymDashboardPage(venueId: 'g1')),
  ));
  await tester.pumpAndSettle();
}

void main() {
  const computer = Size(1440, 1000);
  const tablet = Size(820, 1180);
  const phone = Size(390, 844);
  // Tall enough that the cards far down the page are built.
  const tall = Size(1440, 2600);

  for (final (name, size) in [('computer', computer), ('tablet', tablet), ('phone', phone)]) {
    for (final dark in [false, true]) {
      testWidgets("an owner's dashboard fits a $name, ${dark ? 'dark' : 'light'}", (tester) async {
        await showDashboard(tester, size, dark: dark);
        expect(tester.takeException(), isNull);
        expect(find.textContaining('Kinley'), findsWidgets);
        // On a phone the shortcuts and what needs attention come first.
        await tester.scrollUntilVisible(find.text('SALES TODAY'), 300, scrollable: find.byType(Scrollable).first);
        await tester.scrollUntilVisible(find.text('Members'), 300, scrollable: find.byType(Scrollable).first);
        await tester.scrollUntilVisible(find.text('Latest sales'), 300, scrollable: find.byType(Scrollable).first);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('sales come from the records: memberships and the counter together', (tester) async {
    await showDashboard(tester, tall);
    // 1,500 in memberships and 250 at the counter today; 3,000 yesterday.
    expect(find.text('Nu. 1,750'), findsOneWidget);
    expect(find.text('2 payments today · memberships and the counter'), findsOneWidget);
    expect(find.text('Nu. 19,750'), findsWidgets, reason: 'the last 7 days');
    expect(find.text('Counter sales'), findsOneWidget);
    expect(find.text('Latest sales'), findsOneWidget);
    expect(find.text('Walk-in'), findsOneWidget, reason: 'the counter sale, with no name');
    expect(find.textContaining('Counter · Receipt 10'), findsOneWidget);
  });

  testWidgets('members to act on: ending soon first, then ended, new and everyone', (tester) async {
    await showDashboard(tester, tall);
    // Pema's package ends in 3 days, Tshering's in 20.
    expect(find.text('3 days left'), findsOneWidget);
    expect(find.text('20 days left'), findsOneWidget);
    expect(find.text('Karma Lhamo'), findsNothing, reason: 'ended: on its own list');
    expect(find.textContaining("Pema Dema's package ends"), findsOneWidget);
    await tester.tap(find.text('Expired'));
    await tester.pumpAndSettle();
    expect(find.text('Karma Lhamo'), findsOneWidget);
    expect(find.text('Ended 31 days ago'), findsOneWidget);
    await tester.tap(find.text('New this month'));
    await tester.pumpAndSettle();
    expect(find.text('Sonam Choden'), findsOneWidget);
    expect(find.text('No package'), findsWidgets);
    await tester.tap(find.text('All members'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Find by name, phone or member code'), 'pema');
    await tester.pumpAndSettle();
    expect(find.text('Pema Dema'), findsOneWidget);
    expect(find.text('20 days left'), findsNothing, reason: "Tshering's row is filtered out (his name stays under Latest sales)");
    // Membership health: 2 of 4 active, 1 ending this week, 1 ended, 1 with no package.
    expect(find.text('active of 4 members'), findsOneWidget);
    expect(find.text('Packages sold this month'), findsOneWidget);
    expect(find.text('Monthly · 2 sold'), findsOneWidget);
    expect(find.text('1 member has no package yet'), findsOneWidget);
  });

  testWidgets('the day at the door', (tester) async {
    await showDashboard(tester, tall);
    expect(find.text('At the door'), findsOneWidget);
    expect(find.text('4 today · 5 in the last 7 days'), findsOneWidget);
  });

  testWidgets("the page's own shortcuts, as the role allows; the gym's pages stay in the platform's menu", (tester) async {
    await showDashboard(tester, computer);
    for (final button in ['New sale', 'Check in', 'Register member', 'Income', 'Reports']) {
      expect(find.text(button), findsOneWidget, reason: button);
    }
    expect(find.text('Plans and prices'), findsOneWidget, reason: 'Packages, with its hint');
    expect(find.byType(PlatformSidebar), findsNothing, reason: 'no menu of its own');
  });

  testWidgets('what needs attention, each a tap from the page that deals with it; the members at a glance', (tester) async {
    await showDashboard(tester, tall);
    expect(find.text('Needs your attention'), findsOneWidget);
    expect(find.text('4 things to do'), findsOneWidget);
    expect(find.text('2 requests to join'), findsOneWidget);
    expect(find.text('1 payment to confirm'), findsOneWidget);
    expect(find.text("You're all caught up"), findsNothing);
    expect(find.textContaining('vs yesterday'), findsOneWidget, reason: "today's trend says what it's against");
    for (final kpi in ['ACTIVE MEMBERS', 'CHECK-INS TODAY', 'JOINED THIS MONTH']) {
      expect(find.text(kpi), findsOneWidget, reason: kpi);
    }
    expect(find.text('of 4 registered'), findsOneWidget);
  });

  testWidgets('each card at the top opens all that is behind it', (tester) async {
    await showDashboard(tester, tall);
    Future<void> open(String card, List<String> parts) async {
      await tester.ensureVisible(find.text(card).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(card).first);
      await tester.pumpAndSettle();
      for (final part in parts) {
        expect(find.text(part), findsOneWidget, reason: '$card shows $part');
      }
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
    }

    await open('ACTIVE MEMBERS', ['WHERE THE MEMBERS STAND', 'THE PACKAGES THEY ARE ON', 'EVERY ACTIVE MEMBER']);
    await open('CHECK-INS TODAY', ['MOST VISITS THIS WEEK']);
    await open('JOINED THIS MONTH', ['THE LAST 6 MONTHS']);
    await open('ENDING THIS WEEK', ['DAY BY DAY', 'WHO TO REMIND']);
  });

  testWidgets('a new gym: getting it ready, step by step, from its own records', (tester) async {
    await showDashboard(tester, computer, newGym: true);
    expect(find.text('Get your service ready'), findsOneWidget);
    expect(find.text('0 of 3 done'), findsOneWidget);
    expect(find.text('Create your first membership package'), findsOneWidget);
    expect(find.text('Register your first member'), findsOneWidget);
    expect(find.text('Add your service staff'), findsOneWidget);
    // An established gym: nothing left to set up.
    await showDashboard(tester, computer);
    expect(find.text('Get your service ready'), findsNothing);
  });

  testWidgets('front desk staff see the door, not the money', (tester) async {
    await showDashboard(tester, tall, role: VenueRole.staff);
    expect(tester.takeException(), isNull);
    expect(find.text('SALES TODAY'), findsNothing);
    expect(find.text('Latest sales'), findsNothing);
    expect(find.text('Payments & income'), findsNothing);
    expect(find.text('TODAY AT THE DOOR'), findsOneWidget);
    expect(find.text('Active members'), findsOneWidget);
    expect(find.text('Monthly · 2 sold'), findsOneWidget);
    expect(find.text('Nu. 3,000'), findsNothing, reason: 'package counts, not takings');
    for (final button in ['New sale', 'Register member', 'Check in']) {
      expect(find.text(button), findsOneWidget, reason: button);
    }
    for (final shortcut in ['Income', 'Plans and prices']) {
      expect(find.text(shortcut), findsNothing, reason: '$shortcut: not theirs');
    }
    expect(find.text('Joined this month'), findsNothing, reason: 'the band has the members');
  });

  test('chart steps are round numbers', () {
    expect([for (final max in [0, 4500, 13500, 999]) 4 * niceStep(max / 4)], [1000, 6000, 16000, 1000]);
    expect(compactNu(1500), '1.5k');
    expect(compactNu(16000), '16k');
  });
}
