import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_membership/gym_membership.dart';
import 'package:gym_membership/src/data/money.dart' show GstMonth, gymGstProvider;
import 'package:gym_membership/src/data/reports_data.dart';
import 'package:gym_membership/src/screens/check_in_screen.dart';
import 'package:gym_membership/src/screens/members_screens.dart';
import 'package:gym_membership/src/screens/reports_screen.dart';
import 'package:gym_membership/src/screens/staff_screens.dart';
import 'package:gym_membership/src/data/follow_ups.dart';
import 'package:gym_membership/src/data/receivables.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

final gym = Venue.fromJson({
  'id': 'g1',
  'type': gymVenueType,
  'name': 'Peak Fitness',
  'dzongkhag': 'Thimphu',
  'verification_status': 'verified',
  'created_at': '2026-11-01T00:00:00Z',
});

DateTime day(int offset) {
  final t = BhutanTime.today();
  return DateTime(t.year, t.month, t.day + offset);
}

/// A check-in at [hour] (Bhutan) [daysAgo] days ago.
GymCheckIn visit(String member, int daysAgo, int hour) => GymCheckIn(
      id: '$member-$daysAgo-$hour',
      venueId: 'g1',
      memberId: member,
      gymMemberId: member,
      memberName: 'Member $member',
      checkedInAt: bhutanMidnightUtc(day(-daysAgo)).add(Duration(hours: hour)),
    );

GymSubscription sub(String member, String plan, int from, int to, {String status = SubscriptionStatus.active, int price = 1500}) =>
    GymSubscription(
      id: '$member-$plan-$from',
      venueId: 'g1',
      memberId: member,
      gymMemberId: member,
      planId: plan == 'Gym' ? 'p1' : 'p2',
      planName: plan,
      durationDays: 30,
      price: price,
      status: status,
      startDate: day(from),
      endDate: day(to),
      requestedAt: DateTime.now().toUtc(),
    );

final plans = const [
  GymPlan(id: 'p1', venueId: 'g1', name: 'Gym', durationDays: 30, price: 1500, isActive: true),
  GymPlan(id: 'p2', venueId: 'g1', name: 'Gym + Aerobics', durationDays: 30, price: 2200, isActive: true),
  GymPlan(id: 'p3', venueId: 'g1', name: 'Old plan', durationDays: 30, price: 900, isActive: false),
];

final subs = [
  sub('a', 'Gym', -20, 10),
  sub('b', 'Gym', -40, -10, status: SubscriptionStatus.expired),
  sub('b', 'Gym', -10, 20),
  sub('c', 'Gym + Aerobics', -60, -30, status: SubscriptionStatus.expired, price: 2200),
];

final visits = [visit('a', 0, 18), visit('a', 1, 18), visit('b', 1, 7), visit('a', 7, 18), visit('c', 2, 18)];

/// The team's services list (Master data -> Services offered): one group of two.
const fitness = ServiceCategory(id: 'fit', name: 'Fitness & Gyms', offerings: [
  ServiceOffering(id: 'strength', categoryId: 'fit', name: 'Gym & Strength Training', description: 'Weights and cardio'),
  ServiceOffering(id: 'personal', categoryId: 'fit', name: 'Personal Training', description: '1-on-1 coaching'),
]);

/// [userId]: who is signed in (the remembered gym is forgotten on sign-out).
/// [venues]: the places they run (by default [gym], with [role]).
/// [rights]: what someone who isn't the owner was given. [todays]: today's
/// check-ins, newest first (else those of [visits] from today).
List<Override> overrides(
        {String role = VenueRole.owner, String? userId = 'u1', List<MyVenue>? venues, Set<String> rights = const {}, List<GymCheckIn>? todays}) =>
    [
      currentUserIdProvider.overrideWithValue(userId),
      venueAccessProvider.overrideWith((ref, id) async => VenueAccess(gym, role, permissions: rights)),
      myVenuesProvider.overrideWith((ref) async => venues ?? [MyVenue(gym, role, permissions: rights)]),
      serviceCatalogueProvider.overrideWith((ref) async => const [fitness]),
      venueServicesProvider.overrideWith((ref, id) async => {'strength'}),
      gymPlansProvider.overrideWith((ref, q) async => q.all ? plans : plans.where((p) => p.isActive).toList()),
      gymSubscriptionsProvider.overrideWith((ref, id) async => subs),
      gymGstProvider.overrideWith((ref, id) async => const <GstMonth>[]),
      gymMembersProvider.overrideWith((ref, id) async => const <GymMember>[]),
      gymCheckInsSinceProvider.overrideWith((ref, q) async => visits),
      gymCheckInsTodayProvider.overrideWith((ref, id) async => todays ?? visits.where((v) => v.id.contains('-0-')).toList()),
      venuePaymentsProvider.overrideWith((ref, q) async => [
            for (var i = 0; i < 6; i++)
              Payment.fromJson({
                'id': 'pay$i',
                'venue_id': 'g1',
                'module_key': gymModuleKey,
                'amount': 1500,
                'method': i.isEven ? 'cash' : 'mbob',
                'status': 'completed',
                'payer_name': 'Member $i',
                'created_at': bhutanMidnightUtc(day(-i * 20)).add(const Duration(hours: 5)).toIso8601String(),
              }),
          ]),
      unreadCountProvider.overrideWithValue(0),
    ];

/// [f] in the details dialog a table row's Open shows.
Finder inDialog(Finder f) => find.descendant(of: find.byType(Dialog), matching: f);

Future<void> show(WidgetTester tester, Widget page, {Size size = const Size(1440, 1000), bool dark = false, List<Override>? with_}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: with_ ?? overrides(),
    child: MaterialApp(theme: dark ? AppTheme.dark : AppTheme.light, home: page),
  ));
}

class FakeRepo extends Fake implements GymRepository {
  @override
  Future<CheckInResult> checkIn(String venueId, MemberRef member, {bool asMember = false}) async {
    // As the database refuses it (raise exception: P0001).
    if (member.code == 'ENDED1') {
      throw const PostgrestException(message: "Karma's package ended on 7 Feb 2027. Renew it on their page.", code: 'P0001');
    }
    return CheckInResult(memberName: 'Karma Wangmo', memberCode: member.code, planName: 'Gym', endDate: day(30), daysLeft: 31, earlierToday: 0);
  }
}

void main() {
  group('reports, from the records', () {
    test('visits by weekday and hour, and the busiest hour as a span', () {
      final byHour = checkInsByHour(visits);
      expect(byHour.first.label, '6a');
      expect(byHour.last.label, '9p');
      expect(byHour.firstWhere((p) => p.label == '6p').value, 4);
      expect(checkInsByWeekday(visits).fold<num>(0, (s, p) => s + p.value), visits.length);
      expect(hourSpan('6p'), '6–7 pm');
      expect(hourSpan('11a'), '11 am–12 pm');
      expect(hourSpan('12p'), '12–1 pm');
    });

    test('renewals: of those whose package ended, who has another after it', () {
      final r = renewals(subs, day(-30), day(0));
      expect(r.ended, 2, reason: 'b and c');
      expect(r.renewed, 1, reason: 'b renewed; c did not');
      // The same members, named: the latest to end first.
      final cases = renewalCases(subs, day(-30), day(0));
      expect([for (final c in cases) (c.ended.memberId, c.next?.id)], [('b', 'b-Gym--10'), ('c', null)]);
    });

    test('package mix today, and the most regular members', () {
      expect(packageMix(subs, day(0)), [(name: 'Gym', members: 2)]);
      expect(regulars(visits).first, (name: 'Member a', gymMemberId: 'a', visits: 3));
    });

    test('insights say it in words', () {
      final notes = insights(
        byWeekday: checkInsByWeekday(visits),
        byHour: checkInsByHour(visits),
        renewal: (renewed: 1, ended: 2),
        endingSoon: 1,
      );
      expect(notes.first, contains('6–7 pm'));
      expect(notes[1], contains('50%'));
      expect(notes.last, contains('1 package ends this week'));
    });
  });

  for (final (name, size) in [('computer', const Size(1440, 1000)), ('phone', const Size(390, 844))]) {
    for (final dark in [false, true]) {
      final look = '$name, ${dark ? 'dark' : 'light'}';
      testWidgets('Packages fit a $look', (tester) async {
        await show(tester, const PlansScreen(venueId: 'g1'), size: size, dark: dark);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Best seller'), findsWidgets);
      });
      testWidgets('Income fits a $look', (tester) async {
        await show(tester, const IncomeScreen(venueId: 'g1'), size: size, dark: dark);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.descendant(of: find.byType(PosStat), matching: find.text('Received')), findsOneWidget);
      });
      testWidgets('Reports fit a $look', (tester) async {
        await show(tester, const ReportsScreen(venueId: 'g1'), size: size, dark: dark);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.descendant(of: find.byType(PosStat), matching: find.text('Joined')), findsOneWidget);
      });
    }
  }

  for (final (name, size) in [('computer', const Size(1440, 1000)), ('phone', const Size(390, 844))]) {
    testWidgets("each Reports card opens all that's behind it ($name)", (tester) async {
      Future<void> open(String card, List<String> shows) async {
        // Centred, clear of the frosted top bar.
        final tile = find.descendant(of: find.byType(PosStat), matching: find.text(card));
        await Scrollable.ensureVisible(tester.element(tile), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(find.byType(DetailsDialog), findsOneWidget, reason: card);
        for (final text in shows) {
          expect(find.descendant(of: find.byType(DetailsDialog), matching: find.text(text)), findsWidgets, reason: '$card: $text');
        }
        expect(tester.takeException(), isNull, reason: card);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.byType(DetailsDialog), findsNothing, reason: card);
      }

      await show(tester, const ReportsScreen(venueId: 'g1'), size: size);
      await tester.pumpAndSettle();
      // What the figures say, and a chart with nothing to draw says so.
      // (a phone builds it only once scrolled to).
      if (name == 'computer') expect(find.text('Nobody joined in the last 30 days.', skipOffstage: false), findsOneWidget);
      expect(find.widgetWithText(PosSection, 'What this says', skipOffstage: false), findsOneWidget);
      await open('Joined', ['WEEK BY WEEK']);
      await open('Check-ins', ['BUSIEST DAYS', 'Member a', '3 visits']);
      // In the last 30 days only b's package ended (c's a day before), and b renewed.
      await open('Renewal rate', ['PACKAGE BY PACKAGE', 'RENEWED', 'Gym → Gym']);
      await open('Revenue', ['HOW IT WAS PAID', 'WHO PAID MOST', 'Cash  ·  3 payments']);
      // The desk sees what is ending in place of revenue.
      await show(tester, const ReportsScreen(venueId: 'g1'), size: size, with_: overrides(role: VenueRole.staff, rights: {GymPermission.members}));
      await tester.pumpAndSettle();
      await open('Ending', ['DAY BY DAY']);
    });

    testWidgets("each Income card opens all that's behind it ($name)", (tester) async {
      Future<void> open(String card, List<String> shows, {bool close = true}) async {
        // Centred, clear of the frosted top bar.
        final tile = find.descendant(of: find.byType(PosStat), matching: find.text(card));
        await Scrollable.ensureVisible(tester.element(tile), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(find.byType(DetailsDialog), findsOneWidget, reason: card);
        for (final text in shows) {
          expect(find.descendant(of: find.byType(DetailsDialog), matching: find.text(text)), findsWidgets, reason: '$card: $text');
        }
        expect(tester.takeException(), isNull, reason: card);
        if (!close) return;
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.byType(DetailsDialog), findsNothing, reason: card);
      }

      final today = day(0);
      final before = DateTime(today.year, today.month - 1);
      await show(tester, const IncomeScreen(venueId: 'g1'), size: size);
      await tester.pumpAndSettle();
      await open('Received', ['DAY BY DAY', 'HOW IT WAS PAID', 'EVERY PAYMENT']);
      await open('Payments', ['BY SIZE', 'THE LARGEST']);
      await open('This year so far', ['MONTH BY MONTH', 'EACH MONTH']);
      await open('Month before', ['THE LAST 12 MONTHS'], close: false);
      // Its button shows the month before on the page.
      await tester.tap(find.text('Show ${formatMonth(before)}'));
      await tester.pumpAndSettle();
      expect(find.byType(DetailsDialog), findsNothing);
      expect(find.text(formatMonth(before)), findsWidgets);
      // A day: bank transfers and cash in place of the months (the chips are at the top).
      await tester.scrollUntilVisible(find.text('Daily'), -200, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(tester.element(find.text('Daily')), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Daily'));
      await tester.pumpAndSettle();
      await open('Bank transfer', []);
      await open('Cash received', ['HOUR BY HOUR', 'EACH ONE']);
    });

    testWidgets("each Packages card opens all that's behind it ($name)", (tester) async {
      await show(tester, const PlansScreen(venueId: 'g1'), size: size);
      await tester.pumpAndSettle();
      Future<void> open(String card, List<String> shows) async {
        final tile = find.descendant(of: find.byType(PosStat), matching: find.text(card)).first;
        await Scrollable.ensureVisible(tester.element(tile), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(find.byType(DetailsDialog), findsOneWidget, reason: card);
        for (final text in shows) {
          expect(find.descendant(of: find.byType(DetailsDialog), matching: find.text(text)), findsWidgets, reason: '$card: $text');
        }
        expect(tester.takeException(), isNull, reason: card);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.byType(DetailsDialog), findsNothing, reason: card);
      }

      await open('On sale', ['HIDDEN', 'Old plan']);
      await open('Members on a package', ['BY PACKAGE', 'EVERYONE COVERED TODAY']);
      await open('Best seller', ['EVERY PACKAGE, BY TIMES SOLD', 'ITS LATEST SALES']);
      await open('Package sales', ['MONTH BY MONTH', 'BY PACKAGE', 'THE LATEST SALES']);
    });
  }

  testWidgets('Packages: how each is doing, from the memberships', (tester) async {
    await show(tester, const PlansScreen(venueId: 'g1'), size: const Size(1440, 1400));
    await tester.pumpAndSettle();
    // Gym: a and b on it today, sold 3 times.
    expect(find.text('2 now'), findsOneWidget);
    expect(find.text('3 sold'), findsWidgets, reason: 'on its card, and as the best seller');
    expect(find.text('Hidden'), findsWidgets);
    await tester.tap(find.byWidgetPredicate((w) => w is PosCategoryTab && w.label == 'Hidden' && w.count == 1));
    await tester.pumpAndSettle();
    expect(find.text('Old plan'), findsOneWidget);
    expect(find.text('Gym + Aerobics'), findsNothing);
  });

  for (final (name, size, dark) in [('computer', const Size(1440, 1000), false), ('laptop', const Size(1100, 900), true), ('phone', const Size(390, 1200), false), ('phone, dark', const Size(390, 1201), true)]) {
    testWidgets('Members: cards with their details, tabs and search ($name)', (tester) async {
      GymMember member(String id, String who, int joined) => GymMember.fromJson({
            'id': id, 'venue_id': 'g1', 'code': 'ABC23$id', 'qr_token': 't$id', 'full_name': who, 'phone': '+9751750000${id.codeUnitAt(0) % 10}',
            'joined_on': isoDate(day(joined)), 'created_at': '2026-01-01T00:00:00Z',
          });
      await show(tester, const MembersScreen(venueId: 'g1'), size: size, dark: dark, with_: [
        ...overrides(),
        gymMembersProvider.overrideWith((ref, id) async =>
            [member('a', 'Dorji Wangdi', 0), member('b', 'Pema Lhamo', -200), member('c', 'Sonam Tobgay', -300), member('d', 'Karma Yangzom', -400)]),
        gymSubscriptionsProvider.overrideWith((ref, id) async =>
            [sub('a', 'Gym', -20, 10), sub('b', 'Gym', -28, 3), sub('c', 'Gym + Aerobics', -60, -30, status: SubscriptionStatus.expired, price: 2200)]),
        gymOpenPausesProvider.overrideWith((ref, id) async => const <GymPause>[]),
      ]);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      Finder stat(String label, int n) => find.byWidgetPredicate((w) => w is PosStat && w.label == label && w.count == n);
      for (final (label, n, title, who) in [
        ('Active', 2, 'Active members', 'Every active member'),
        ('Ending', 1, 'Ending this week', 'Who to remind'),
        ('Ended', 1, 'Packages ended', 'Who to win back'),
        ('Joined', 1, 'Joined this month', 'Everyone who joined'),
      ]) {
        await tester.tap(stat(label, n));
        await tester.pumpAndSettle();
        final dialog = find.byType(DetailsDialog);
        expect(find.descendant(of: dialog, matching: find.text(title)), findsWidgets);
        expect(find.descendant(of: dialog, matching: find.textContaining(RegExp(who, caseSensitive: false))), findsOneWidget);
        expect(find.text('Open the register'), findsNothing, reason: 'it is behind the dialog');
        expect(tester.takeException(), isNull);
        Navigator.of(tester.element(dialog)).pop();
        await tester.pumpAndSettle();
      }
      await tester.enterText(find.byType(TextField), 'pema');
      await tester.pumpAndSettle();
      expect(find.text('Pema Lhamo'), findsOneWidget);
      expect(find.text('Dorji Wangdi'), findsNothing);
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear the search'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Sort'));
      await tester.pumpAndSettle();
      await tester.tap(find.ancestor(of: find.text('Newest first'), matching: find.byWidgetPredicate((w) => w is PopupMenuItem)));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Pema Lhamo')).dy, lessThan(tester.getTopLeft(find.text('Karma Yangzom')).dy), reason: 'by name Karma comes first');
      await tester.tap(find.byWidgetPredicate((w) => w is PosCategoryTab && w.label == 'Active' && w.count == 2));
      await tester.pumpAndSettle();
      expect(find.text('Sonam Tobgay'), findsNothing);
      expect(find.byTooltip('Export members').evaluate().length + find.text('Export members').evaluate().length, greaterThan(0));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a member opens beside the list on a wide window, and another takes their place', (tester) async {
    GymMember member(String id, String who) => GymMember.fromJson({
          'id': id, 'venue_id': 'g1', 'code': 'ABC23$id', 'qr_token': 't$id', 'full_name': who, 'phone': '+97517500001',
          'joined_on': isoDate(day(-90)), 'created_at': '2026-01-01T00:00:00Z',
        });
    for (final (size, dark) in [(const Size(1280, 900), false), (const Size(980, 800), true)]) {
      await show(tester, const MembersScreen(venueId: 'g1'), size: size, dark: dark, with_: [
        ...overrides(),
        gymMembersProvider.overrideWith((ref, id) async => [
              for (var i = 0; i < 6; i++) member('x$i', 'Chimi $i'),
              member('a', 'Dorji Wangdi'), member('b', 'Pema Lhamo'), member('c', 'Sonam Tobgay'),
            ]),
        gymSubscriptionsProvider.overrideWith((ref, id) async => [sub('a', 'Gym', -20, 10), sub('b', 'Gym + Aerobics', -28, 3)]),
        gymOpenPausesProvider.overrideWith((ref, id) async => const <GymPause>[]),
        gymMemberPausesProvider.overrideWith((ref, id) async => const <GymPause>[]),
        gymMemberCheckInsProvider.overrideWith((ref, id) async => const <GymCheckIn>[]),
        gymReceivablesProvider.overrideWith((ref, id) async => const []),
        gymMemberMessagesProvider.overrideWith((ref, id) async => const <MemberMessage>[]),
        gymMemberClaimsProvider.overrideWith((ref, id) async => const []),
      ]);
      await tester.pumpAndSettle();
      Finder row(String who) => find.descendant(of: find.byType(DataGrid<({GymMember member, GymPause? pause, List<GymSubscription> subs})>), matching: find.text(who));
      Finder inPanel(Finder f) => find.descendant(of: find.byType(AppDialog), matching: f);
      await tester.ensureVisible(row('Pema Lhamo'));
      await tester.pumpAndSettle();
      final at = tester.getTopLeft(row('Pema Lhamo')).dy;
      await tester.tap(row('Pema Lhamo'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(inPanel(find.text('Pema Lhamo')), findsOneWidget);
      expect(inPanel(find.text('Gym + Aerobics')), findsWidgets);
      expect(inPanel(find.text('Full page')), findsOneWidget);
      expect(inPanel(find.text('Renew')), findsOneWidget);
      expect(tester.getTopLeft(row('Pema Lhamo')).dy, closeTo(at, 40), reason: 'the row stays by the mouse');
      expect(tester.takeException(), isNull, reason: '$size');
      await tester.ensureVisible(row('Sonam Tobgay'));
      await tester.pumpAndSettle();
      await tester.tap(row('Sonam Tobgay'));
      await tester.pumpAndSettle();
      expect(inPanel(find.text('Sell a package')), findsOneWidget, reason: 'with no package yet');
      // The list changes under it: the same member stays open.
      Scrollable.of(tester.element(row('Sonam Tobgay')), axis: Axis.vertical).position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'dorji');
      await tester.pumpAndSettle();
      expect(inPanel(find.text('Sonam Tobgay')), findsOneWidget);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(AppDialog), findsNothing);
      expect(tester.takeException(), isNull, reason: '$size');
    }
  });

  testWidgets('Income: twelve months as bars; tapping a month opens it', (tester) async {
    await show(tester, const IncomeScreen(venueId: 'g1'), size: const Size(1440, 1400));
    await tester.pumpAndSettle();
    expect(find.text(formatMonth(DateTime(day(0).year, day(0).month))), findsWidgets);
    expect(find.text('How they paid'), findsOneWidget);
  });

  testWidgets('Register a member: Tab stays in the form, not the summary beside it', (tester) async {
    // Beside the app's sidebar, as in the app: the form is narrower, so its
    // fields sit two to a row and Email starts the next row.
    await show(
      tester,
      const Row(children: [SizedBox(width: 340), Expanded(child: RegisterMemberScreen(venueId: 'g1'))]),
      with_: [...overrides(), dzongkhagsProvider.overrideWith((ref) async => const <LocationItem>[])],
    );
    await tester.pumpAndSettle();
    expect(find.text('Summary'), findsOneWidget, reason: 'on a computer the summary is beside the form');
    // The summary column is the right-most 360px.
    const summaryLeft = 1440 - 360;
    FocusNode fieldFocus(String label) => tester
        .widget<EditableText>(find.descendant(of: find.widgetWithText(TextFormField, label), matching: find.byType(EditableText)))
        .focusNode;

    // As on the screenshot: scroll the form until Phone is level with the
    // summary's Address link, the case where Tab used to jump across to it.
    final phone = find.widgetWithText(TextFormField, 'Phone *');
    // The summary comes after the form, so its 'Address' is the last one.
    final addressLink = find.ancestor(of: find.text('Address').last, matching: find.byType(InkWell)).first;
    final form = tester.state<ScrollableState>(find.ancestor(of: phone, matching: find.byType(Scrollable)).first);
    form.position.jumpTo(form.position.pixels + tester.getCenter(phone).dy - tester.getCenter(addressLink).dy);
    await tester.pumpAndSettle();
    expect(tester.getCenter(phone).dy, moreOrLessEquals(tester.getCenter(addressLink).dy, epsilon: 1));
    expect(tester.getTopLeft(addressLink).dx, greaterThanOrEqualTo(summaryLeft));
    expect(tester.getSize(addressLink).height, lessThan(60), reason: 'the link, not the whole summary card');
    expect(tester.getTopLeft(find.widgetWithText(TextFormField, 'Email')).dy, greaterThan(tester.getBottomLeft(phone).dy),
        reason: 'two fields to a row: Email is below Phone');

    await tester.tap(phone);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(fieldFocus('Email').hasFocus, isTrue, reason: 'Phone, then Email: not Address in the summary');

    // The last health field: Tab goes on to the package, still in the form.
    await tester.ensureVisible(find.widgetWithText(TextFormField, 'Any medical issues'));
    await tester.tap(find.widgetWithText(TextFormField, 'Any medical issues'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus!.rect.right, lessThanOrEqualTo(summaryLeft));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Check-in: a valid card checks in; an ended package is refused, with why', (tester) async {
    await show(
      tester,
      const CheckInScreen(venueId: 'g1'),
      with_: [...overrides(), gymRepositoryProvider.overrideWithValue(FakeRepo())],
    );
    // The scan line sweeps for ever: pump, don't settle.
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Ready to scan'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '4K7P9Q');
    await tester.tap(find.text('Check in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('CHECKED IN'), findsOneWidget);
    expect(find.text('Karma Wangmo'), findsOneWidget);
    expect(find.text('Checked in'), findsOneWidget, reason: 'the viewfinder says so too');

    await tester.enterText(find.byType(TextField), 'ENDED1');
    await tester.tap(find.text('Check in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('NOT CHECKED IN'), findsOneWidget);
    expect(find.textContaining('package ended on'), findsOneWidget);
    expect(find.text('Not checked in'), findsOneWidget);
    // Back to ready after a moment.
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Ready to scan'), findsOneWidget);
  });

  for (final (name, size) in [('computer', const Size(1440, 1000)), ('phone', const Size(390, 844))]) {
    testWidgets("Check-in: each number opens all that's behind it ($name)", (tester) async {
      // a three times (scanned again?) and b once, newest first.
      await show(tester, const CheckInScreen(venueId: 'g1'), size: size, with_: overrides(todays: [visit('a', 0, 18), visit('b', 0, 9), visit('a', 0, 8), visit('a', 0, 7)]));
      // The scan line sweeps for ever: pump, don't settle.
      await tester.pump(const Duration(milliseconds: 500));
      Future<void> open(String number, List<String> shows) async {
        final card = find.byWidgetPredicate((w) => w is PosStat && w.label == number);
        await Scrollable.ensureVisible(tester.element(card), alignment: 0.5);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(card);
        await tester.pump(const Duration(milliseconds: 600));
        // Members today reads the packages as it opens.
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(DetailsDialog), findsOneWidget, reason: number);
        for (final text in shows) {
          expect(find.descendant(of: find.byType(DetailsDialog), matching: find.text(text)), findsWidgets, reason: '$number: $text');
        }
        expect(tester.takeException(), isNull, reason: number);
        await tester.tap(find.byTooltip('Close'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.byType(DetailsDialog), findsNothing, reason: number);
      }

      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 700));
      // The latest first, by the hour.
      expect(find.text('6 PM to 7 PM'), findsOneWidget);
      expect(find.text('1 check-in'), findsNWidgets(4));
      expect(find.text('Here today, 1 came again'), findsOneWidget);
      await open('Check-ins', ['HOUR BY HOUR', 'CHECKED IN MORE THAN ONCE', '3 times', 'EVERY CHECK-IN TODAY']);
      await open('Members', ['THE PACKAGES THEY ARE ON', 'EVERYONE HERE TODAY', 'Member a']);
    });
  }
}
