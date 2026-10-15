import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/strings/app_strings.dart';
import 'package:sports_services/core/utils/bhutan_time.dart';
import 'package:sports_services/core/utils/price_utils.dart';
import 'package:sports_services/features/grounds/logic/booking_insights.dart';
import 'package:sports_services/features/grounds/widgets/phone_booking_sheet.dart';
import 'package:sports_services/shared/models/ground.dart';
import 'package:sports_services/shared/models/ground_booking.dart';
import 'package:sports_services/shared/models/income.dart';
import 'package:sports_services/shared/models/regular_booking.dart';
import 'package:sports_services/shared/models/venue.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

// Running a ground, the smart way (its manager, and admins alike): Bookings
// with today at a glance, days, and one-tap answers; Income that compares,
// shows what's in and marks paid; Booking records found, sorted and booked
// again. On a phone-sized screen.

typedef Seed = GroundBooking Function(Venue v, Ground g);

final today = BhutanTime.today();
DateTime at(int daysFromToday, int hour) => BhutanTime.at(today.add(Duration(days: daysFromToday)), hour);

/// Changli Futsal, run by the test user, with [seeds] booked there.
Future<Fakes> openHome(WidgetTester tester, {List<Seed> seeds = const []}) {
  final v = venue(manager: me);
  final g = ground();
  return pumpApp(
    tester,
    role: UserRole.groundManager,
    loggedIn: true,
    hasPassword: true,
    venues: [v],
    grounds: [g],
    bookings: [for (final seed in seeds) seed(v, g)],
  );
}

Future<void> tapAt(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> open(WidgetTester tester, String page) => scrollAndTap(tester, find.text(page));

void main() {
  group('Bookings', () {
    testWidgets('a request says how long is left, and is confirmed with one tap', (tester) async {
      final fakes = await openHome(tester, seeds: [
        (v, g) => groundBooking(
            venue: v, ground: g, start: at(1, 18), hours: 2, bookedBy: 'karma', contactName: 'Karma Wangdi',
            team: 'Changzamtog FC'),
      ]);
      await open(tester, AppStrings.bookings);

      expect(find.textContaining('Answer within'), findsOneWidget);
      // The count on its tab.
      expect(find.descendant(of: find.byType(SegmentedButton<String>), matching: find.text('1')), findsOneWidget);

      await tapAt(tester, find.byTooltip(AppStrings.confirmBooking));
      expect(find.text(AppStrings.confirmBookingTitle), findsOneWidget); // a message, if they like
      await tapAt(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text(AppStrings.confirmBooking)));
      expect(fakes.bookings.bookings.single.status, BookingStatus.confirmed);
      expect(find.text(AppStrings.bookingStatusChanged(BookingStatus.confirmed, byOwner: true)), findsOneWidget);

      // Nothing left to answer: what's coming is a tap away, by day.
      await tapAt(tester, find.text(AppStrings.seeUpcoming(1)));
      final price = fakes.bookings.bookings.single.priceNu;
      expect(find.text(AppStrings.bookingDay(today.add(const Duration(days: 1)), 1, price)), findsOneWidget);
      expect(find.text('Karma Wangdi · Changzamtog FC'), findsOneWidget);
    });

    testWidgets("today at a glance: who's playing now, and a game played marked paid in one tap", (tester) async {
      final hour = BhutanTime.of(DateTime.now()).hour;
      final fakes = await openHome(tester, seeds: [
        (v, g) => groundBooking(
            venue: v, ground: g, start: at(0, hour), bookedBy: 'pema', contactName: 'Pema', team: 'Druk FC',
            status: BookingStatus.confirmed),
      ]);
      await open(tester, AppStrings.bookings);

      final booking = fakes.bookings.bookings.single;
      expect(find.text(AppStrings.todayAtGround), findsOneWidget);
      expect(
          find.text([AppStrings.bookingCount(1), AppStrings.hoursCount(1), AppStrings.expectedToday(booking.priceNu)]
              .join(' · ')),
          findsOneWidget);
      expect(find.text(AppStrings.playingNow('Pema · Druk FC', booking.endsAt)), findsOneWidget);

      // Under way and not paid: the money, a tap away.
      await tapAt(tester, find.text(AppStrings.upcoming));
      await tapAt(tester, find.text(AppStrings.markPaidShort));
      expect(fakes.bookings.bookings.single.paymentStatus, PaymentStatus.paid);
      expect(find.text(AppStrings.paymentChanged(paid: true)), findsOneWidget);
    });

    testWidgets('a long list can be searched', (tester) async {
      await openHome(tester, seeds: [
        for (var i = 0; i < 7; i++)
          (v, g) => groundBooking(
              id: 'b$i', venue: v, ground: g, start: at(1 + i % 3, 8 + i), bookedBy: 'p$i',
              contactName: i == 3 ? 'Sonam Choden' : 'Player $i', status: BookingStatus.confirmed),
      ]);
      await open(tester, AppStrings.bookings);
      await tapAt(tester, find.text(AppStrings.upcoming));
      await tester.enterText(find.widgetWithText(TextField, AppStrings.searchBookings), 'sonam');
      await tester.pumpAndSettle();
      expect(find.text('Sonam Choden'), findsOneWidget);
      expect(find.text('Player 0'), findsNothing);
      await tester.enterText(find.widgetWithText(TextField, AppStrings.searchBookings), 'nobody');
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.noBookingsMatch), findsOneWidget);
    });
  });

  group('Income', () {
    testWidgets('how today compares with the day before, how much is in, and Mark paid right there', (tester) async {
      final fakes = await openHome(tester, seeds: [
        (v, g) => groundBooking(
            id: 'yesterday', venue: v, ground: g, start: at(-1, 8), bookedBy: 'pema', contactName: 'Pema',
            status: BookingStatus.completed, paymentStatus: PaymentStatus.paid),
        (v, g) => groundBooking(
            id: 'karma', venue: v, ground: g, start: at(0, 8), hours: 2, bookedBy: 'karma', contactName: 'Karma Wangdi',
            status: BookingStatus.completed, paymentStatus: PaymentStatus.paid),
        (v, g) => groundBooking(
            id: 'dorji', venue: v, ground: g, start: at(0, 10), bookedBy: me, kind: BookingKind.phone,
            contactName: 'Dorji', status: BookingStatus.confirmed),
      ]);
      await open(tester, AppStrings.income);

      // Nu. 2,000 today against Nu. 1,000 the day before; 2,000 of 3,000 in.
      expect(find.text(AppStrings.incomeChange(1000, IncomePeriod.daily)), findsOneWidget);
      expect(find.text(AppStrings.collectedShare(2 / 3)), findsOneWidget);

      await tapAt(tester, find.text(AppStrings.markPaidShort));
      expect(fakes.bookings.bookings.firstWhere((b) => b.id == 'dorji').paymentStatus, PaymentStatus.paid);
      expect(find.text(PriceUtils.nu(3000)), findsOneWidget); // the total now
      expect(find.text(AppStrings.markPaidShort), findsNothing);
      expect(find.text(AppStrings.incomeChange(2000, IncomePeriod.daily)), findsOneWidget);
    });

    testWidgets('the best day of the week, and the way back to now', (tester) async {
      await openHome(tester, seeds: [
        (v, g) => groundBooking(
            venue: v, ground: g, start: at(0, 8), hours: 2, bookedBy: 'karma', contactName: 'Karma Wangdi',
            status: BookingStatus.completed, paymentStatus: PaymentStatus.paid),
      ]);
      await open(tester, AppStrings.income);
      expect(find.text(AppStrings.backToNow(IncomePeriod.daily)), findsNothing); // already today

      await tapAt(tester, find.text(AppStrings.incomePeriodLabel(IncomePeriod.weekly)));
      expect(find.textContaining(AppStrings.bestPart(IncomePeriod.daily, today, 2000)), findsOneWidget);

      await tapAt(tester, find.byTooltip(AppStrings.earlier));
      await tapAt(tester, find.byTooltip(AppStrings.earlier));
      await tapAt(tester, find.text(AppStrings.backToNow(IncomePeriod.weekly)));
      final monday = IncomePeriod.weekly.startOf(today);
      expect(find.text(AppStrings.incomeDates(IncomePeriod.weekly, monday, monday.add(const Duration(days: 6)))),
          findsOneWidget);
      expect(find.text(AppStrings.backToNow(IncomePeriod.weekly)), findsNothing);
    });
  });

  group('Booking records', () {
    // Each person their own number (records tell people apart by it).
    const names = ['Karma Wangdi', 'Pema', 'A1', 'B22', 'C333', 'D4444', 'E55555'];
    List<Seed> bookingsOf(String name, int n, {String status = BookingStatus.completed, bool paid = false}) => [
          for (var i = 0; i < n; i++)
            (v, g) => groundBooking(
                id: '$name-$status-$i', venue: v, ground: g, start: at(-(i + 2), 8), bookedBy: name,
                contactName: name, contactPhone: '+9751700000${names.indexOf(name) + 1}', status: status,
                paymentStatus: paid ? PaymentStatus.paid : PaymentStatus.unpaid),
        ];

    testWidgets('who comes back, what they spent and what to know; sorted, searched, and booked again',
        (tester) async {
      await openHome(tester, seeds: [
        ...bookingsOf('Karma Wangdi', 5, paid: true), // loyal, Nu. 5,000
        ...bookingsOf('Pema', 2),
        ...bookingsOf('Pema', 1, status: BookingStatus.noShow),
        for (final name in ['A1', 'B22', 'C333', 'D4444', 'E55555']) ...bookingsOf(name, 1),
      ]);
      await open(tester, AppStrings.bookingRecords);

      // 7 people, 2 came back.
      expect(find.text(AppStrings.recordsPeople), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text(AppStrings.loyal), findsOneWidget);
      expect(find.text(AppStrings.noShowsCount(1)), findsOneWidget);

      // The most spent first.
      await tester.tap(find.text(AppStrings.sortTopSpenders));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Karma Wangdi')).dy, lessThan(tester.getTopLeft(find.text('Pema')).dy));
      expect(find.text(PriceUtils.nu(5000)), findsOneWidget);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 600)); // back to the top
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, AppStrings.searchRecords), 'pema');
      await tester.pumpAndSettle();
      expect(find.text('Karma Wangdi'), findsNothing);
      await tester.enterText(find.widgetWithText(TextField, AppStrings.searchRecords), 'karma');
      await tester.pumpAndSettle();

      // Book again: their details already filled in.
      await tapAt(tester, find.text('Karma Wangdi'));
      expect(find.text(AppStrings.spentLabel), findsOneWidget);
      await tapAt(tester, find.text(AppStrings.bookAgain));
      final sheet = find.byType(PhoneBookingSheet);
      expect(find.descendant(of: sheet, matching: find.text('Karma Wangdi')), findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('17000001')), findsOneWidget);
    });
  });

  group('BookingInsights', () {
    final now = DateTime.utc(2026, 10, 15, 6); // noon in Bhutan
    final v = venue(manager: me);
    final g = ground();
    GroundBooking b(String id, DateTime start, {String status = BookingStatus.confirmed, DateTime? created}) =>
        created == null
            ? groundBooking(id: id, venue: v, ground: g, start: start, bookedBy: 'x', status: status)
            : GroundBooking(
                id: id,
                groundId: g.id,
                bookedBy: 'x',
                startsAt: start,
                endsAt: start.add(const Duration(hours: 1)),
                status: status,
                createdAt: created,
                groundName: g.name,
                venueId: v.id,
                venueName: v.name,
              );

    test('by day, the soonest first (or the latest, for the past)', () {
      final day = DateTime.utc(2026, 10, 15);
      final bookings = [
        b('c', BhutanTime.at(day.add(const Duration(days: 1)), 9)),
        b('a', BhutanTime.at(day, 18)),
        b('b', BhutanTime.at(day, 8)),
      ];
      final days = BookingInsights.byDay(bookings);
      expect(days.map((d) => d.day), [day, day.add(const Duration(days: 1))]);
      expect(days.first.bookings.map((x) => x.id), ['b', 'a']);
      expect(BookingInsights.byDay(bookings, latestFirst: true).first.bookings.map((x) => x.id), ['c']);
    });

    test('a request lapses 12 hours after it was made, or when it starts', () {
      final made = b('r', now.add(const Duration(days: 2)), status: BookingStatus.pending,
          created: now.subtract(const Duration(hours: 3)));
      expect(BookingInsights.answerWithin(made, now: now), const Duration(hours: 9));
      final soon = b('s', now.add(const Duration(hours: 2)), status: BookingStatus.pending, created: now);
      expect(BookingInsights.answerWithin(soon, now: now), const Duration(hours: 2));
      expect(BookingInsights.answerWithin(b('c', now.add(const Duration(days: 1))), now: now), isNull);
    });

    test("today: its bookings, hours and money, and who's next", () {
      final todayOf = BhutanTime.today(now: now);
      final summary = TodayAtGround.of([
        b('done', BhutanTime.at(todayOf, 8), status: BookingStatus.completed),
        b('next', BhutanTime.at(todayOf, 18)),
        b('waiting', BhutanTime.at(todayOf, 20), status: BookingStatus.pending),
        b('tomorrow', BhutanTime.at(todayOf.add(const Duration(days: 1)), 18)),
      ], now: now);
      expect((summary.count, summary.hours, summary.next?.id, summary.nextIsNow, summary.requests),
          (2, 2, 'next', false, 1));
    });

    test('income: the change, what is in, the best day and the average', () {
      expect(IncomeInsights.change(const Income(collectedNu: 3000), const Income(collectedNu: 1000)), 2000);
      expect(IncomeInsights.change(Income.zero, Income.zero), isNull);
      expect(IncomeInsights.collectedShare(const Income(collectedNu: 1000, unpaidNu: 3000)), 0.25);
      final week = IncomeReport(period: IncomePeriod.weekly, start: DateTime.utc(2026, 10, 12), days: {
        DateTime.utc(2026, 10, 12): const Income(collectedNu: 1000, paidCount: 1),
        DateTime.utc(2026, 10, 14): const Income(collectedNu: 4000, paidCount: 2),
      });
      expect(IncomeInsights.best(week)?.start, DateTime.utc(2026, 10, 14));
      // Mon 12 to Thu 15 Oct so far: Nu. 5,000 over 4 days.
      expect(IncomeInsights.perDay(week, now: now), 1250);
    });

    test('records: found by name, phone or team, and sorted', () {
      final records = [
        const BookerRecord(name: 'Karma', phone: '+97517111111'),
        BookerRecord(name: 'Pema', bookings: [
          b('p1', now).copyWith(paymentStatus: PaymentStatus.paid),
          b('p2', now),
        ]),
      ];
      expect(RecordsSummary.arrange(records, query: '1711').map((r) => r.name), ['Karma']);
      expect(RecordsSummary.arrange(records, sort: RecordSort.mostBookings).map((r) => r.name), ['Pema', 'Karma']);
      expect(RecordsSummary.of(records).returning, 1);
    });
  });
}
