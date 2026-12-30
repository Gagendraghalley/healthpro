import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_membership/gym_membership.dart';
import 'package:gym_membership/src/data/reports_data.dart';
import 'package:gym_membership/src/screens/check_in_screen.dart';
import 'package:gym_membership/src/screens/members_screens.dart';
import 'package:gym_membership/src/screens/reports_screen.dart';
import 'package:gym_membership/src/screens/staff_screens.dart';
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
        expect(find.text('RECEIVED'), findsOneWidget);
      });
      testWidgets('Reports fit a $look', (tester) async {
        await show(tester, const ReportsScreen(venueId: 'g1'), size: size, dark: dark);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('NEW MEMBERS'), findsOneWidget);
      });
    }
  }

  for (final (name, size) in [('computer', const Size(1440, 1000)), ('phone', const Size(390, 844))]) {
    testWidgets("each Reports card opens all that's behind it ($name)", (tester) async {
      Future<void> open(String card, List<String> shows) async {
        // Centred, clear of the frosted top bar.
        final tile = find.text(card);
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
      await open('NEW MEMBERS', ['WEEK BY WEEK']);
      await open('CHECK-INS', ['BUSIEST DAYS', 'Member a', '3 visits']);
      // In the last 30 days only b's package ended (c's a day before), and b renewed.
      await open('RENEWAL RATE', ['PACKAGE BY PACKAGE', 'RENEWED', 'Gym → Gym']);
      await open('REVENUE', ['HOW IT WAS PAID', 'WHO PAID MOST', 'Cash  ·  3 payments']);
      // The desk sees what is ending in place of revenue.
      await show(tester, const ReportsScreen(venueId: 'g1'), size: size, with_: overrides(role: VenueRole.staff, rights: {GymPermission.members}));
      await tester.pumpAndSettle();
      await open('ENDING THIS WEEK', ['DAY BY DAY']);
    });

    testWidgets("each Income card opens all that's behind it ($name)", (tester) async {
      Future<void> open(String card, List<String> shows, {bool close = true}) async {
        // Centred, clear of the frosted top bar.
        final tile = find.text(card);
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
      await open('RECEIVED', ['DAY BY DAY', 'HOW IT WAS PAID', 'EVERY PAYMENT']);
      await open('PAYMENTS', ['BY SIZE', 'THE LARGEST']);
      await open('THIS YEAR SO FAR', ['MONTH BY MONTH', 'EACH MONTH']);
      await open('MONTH BEFORE', ['THE LAST 12 MONTHS'], close: false);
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
      await open('BANK TRANSFER', []);
      await open('CASH RECEIVED', ['HOUR BY HOUR', 'EACH ONE']);
    });

    testWidgets("each Packages card opens all that's behind it ($name)", (tester) async {
      await show(tester, const PlansScreen(venueId: 'g1'), size: size);
      await tester.pumpAndSettle();
      Future<void> open(String card, List<String> shows) async {
        final tile = find.text(card).first;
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

      await open('ON SALE', ['HIDDEN', 'Old plan']);
      await open('MEMBERS ON A PACKAGE', ['BY PACKAGE', 'EVERYONE COVERED TODAY']);
      await open('BEST SELLER', ['EVERY PACKAGE, BY TIMES SOLD', 'ITS LATEST SALES']);
      await open('PACKAGE SALES', ['MONTH BY MONTH', 'BY PACKAGE', 'THE LATEST SALES']);
    });
  }

  testWidgets('Packages: how each is doing, from the memberships', (tester) async {
    await show(tester, const PlansScreen(venueId: 'g1'), size: const Size(1440, 1400));
    await tester.pumpAndSettle();
    // Gym: a and b on it today, sold 3 times.
    expect(find.text('2 now'), findsOneWidget);
    expect(find.text('3 sold'), findsWidgets, reason: 'on its card, and as the best seller');
    expect(find.text('Hidden'), findsWidgets);
    await tester.tap(find.text('Hidden 1'));
    await tester.pumpAndSettle();
    expect(find.text('Old plan'), findsOneWidget);
    expect(find.text('Gym + Aerobics'), findsNothing);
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
      // a twice (a second scan?) and b once, newest first.
      await show(tester, const CheckInScreen(venueId: 'g1'), size: size, with_: overrides(todays: [visit('a', 0, 18), visit('b', 0, 9), visit('a', 0, 7)]));
      // The scan line sweeps for ever: pump, don't settle.
      await tester.pump(const Duration(milliseconds: 500));
      Future<void> open(String number, List<String> shows) async {
        await Scrollable.ensureVisible(tester.element(find.text(number)), alignment: 0.5);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text(number));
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

      await open('Check-ins today', ['HOUR BY HOUR', 'CHECKED IN MORE THAN ONCE', '2 times', 'EVERY CHECK-IN TODAY']);
      await open('Members today', ['THE PACKAGES THEY ARE ON', 'EVERYONE HERE TODAY', 'Member a']);
    });
  }
}
