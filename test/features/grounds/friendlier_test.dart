import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/router/route_names.dart';
import 'package:sports_services/core/strings/app_strings.dart';
import 'package:sports_services/core/utils/bhutan_time.dart';
import 'package:sports_services/shared/models/ground_booking.dart';

import '../../helpers/fakes.dart';

// Easier again: once booked, what to do next (tell the team, find an
// opponent); the phone and team filled in from last time; and a manager
// answering new requests on their home, with who plays next today.

void main() {
  final changli = venue();
  final court = ground();
  final paro = venue(id: 'venue-paro', name: 'Paro Futsal', dzongkhag: 'Paro');
  final paroCourt = ground(id: 'ground-paro', venueId: 'venue-paro');

  String times(int start, int end) => AppStrings.hoursRange(start, end);
  String fieldText(WidgetTester tester, String label) =>
      tester.widget<TextFormField>(find.widgetWithText(TextFormField, label)).controller!.text;

  /// From the player's home: Changli's booking form, tomorrow 8 to 10 am.
  Future<void> chooseTomorrowMorning(WidgetTester tester) async {
    await tapAndSettle(tester, 'Changli Futsal');
    await scrollAndTap(tester, find.text(AppStrings.book).last);
    await tapAndSettle(tester, AppStrings.tomorrow);
    await scrollAndTap(tester, find.text(times(8, 10)));
  }

  Future<void> send(WidgetTester tester) async {
    await tester.pumpAndSettle(); // the page stops scrolling to the field typed in
    await scrollAndTap(tester, find.text(AppStrings.sendBookingRequest));
  }

  group('Once booked', () {
    testWidgets('the player sees what happened, and can tell their team or find an opponent', (tester) async {
      final fakes = await pumpApp(tester,
          role: UserRole.player, loggedIn: true, hasPassword: true, venues: [changli], grounds: [court]);
      await chooseTomorrowMorning(tester);
      await enterField(tester, bookingPhone, '17999999');
      await send(tester);

      expect(fakes.bookings.booked, hasLength(1));
      expect(find.text(AppStrings.bookingDoneTitle(confirmed: false)), findsOneWidget);
      expect(find.text('Changli Futsal · ${AppStrings.bookingTime(tomorrowAt(8), tomorrowAt(10))}'), findsOneWidget);
      expect(find.text(AppStrings.bookingRequestSent), findsOneWidget);

      // The team hears of it on WhatsApp, with the ground's page to book their own.
      await tapAndSettle(tester, AppStrings.tellYourTeam);
      expect(find.textContaining("We're playing at Changli Futsal"), findsOneWidget);
      expect(find.text(AppStrings.shareOnWhatsapp), findsOneWidget);
      await tester.tapAt(const Offset(20, 20)); // closes the sheet
      await tester.pumpAndSettle();

      // No one to play: the game posted for other teams.
      await tapAndSettle(tester, AppStrings.findUsOpponent);
      expect(find.text(AppStrings.postMyGame), findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      // Done: back to the ground.
      await scrollAndTap(tester, find.text(AppStrings.done));
      expect(find.text(AppStrings.bookGround), findsNothing);
      expect(find.text(AppStrings.book), findsOneWidget);
    });

    testWidgets('a ground that confirms at once says so', (tester) async {
      await pumpApp(tester,
          role: UserRole.player,
          loggedIn: true,
          hasPassword: true,
          venues: [venue(autoConfirm: true)],
          grounds: [court]);
      await chooseTomorrowMorning(tester);
      await enterField(tester, bookingPhone, '17999999');
      await tester.pumpAndSettle();
      await scrollAndTap(tester, find.text(AppStrings.bookFor(court.priceOf(court.slotsOn(tomorrowAt(8)).first))));

      expect(find.text(AppStrings.bookingDoneTitle(confirmed: true)), findsOneWidget);
      expect(find.text(AppStrings.bookedNow), findsOneWidget);
    });

    testWidgets('My bookings opens in place of the form, so back leads to the ground', (tester) async {
      await pumpApp(tester,
          role: UserRole.player, loggedIn: true, hasPassword: true, venues: [changli], grounds: [court]);
      await chooseTomorrowMorning(tester);
      await enterField(tester, bookingPhone, '17999999');
      await send(tester);

      await scrollAndTap(tester, find.text(AppStrings.myBookings));
      expect(find.text(AppStrings.bookingDoneTitle(confirmed: false)), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.bookGround), findsNothing); // not the form again
      expect(find.text(AppStrings.book), findsOneWidget); // the ground's page
    });
  });

  testWidgets('the next booking has the phone and team from last time', (tester) async {
    final yesterday = BhutanTime.at(BhutanTime.today().subtract(const Duration(days: 1)), 18);
    final fakes = await pumpApp(tester,
        role: UserRole.player,
        loggedIn: true,
        hasPassword: true,
        venues: [changli, paro],
        grounds: [court, paroCourt],
        bookings: [
          groundBooking(
              venue: changli, ground: court, start: yesterday, status: BookingStatus.completed, team: 'Druk FC'),
        ]);
    await chooseTomorrowMorning(tester);
    expect(fieldText(tester, AppStrings.teamName), 'Druk FC'); // the team that booked last
    expect(fieldText(tester, bookingPhone), isEmpty); // no phone yet
    await enterField(tester, bookingPhone, '17999999');
    await send(tester);
    expect(fakes.profile.profile.phone, '+97517999999'); // kept, as book_ground does

    // Another ground: both filled in already.
    GoRouter.of(tester.element(find.text(AppStrings.whatsNext))).push(Routes.bookGroundFor('venue-paro', 'ground-paro'));
    await tester.pumpAndSettle();
    expect(fieldText(tester, bookingPhone), '17999999');
    expect(fieldText(tester, AppStrings.teamName), 'Druk FC');
  });

  group("On the manager's home", () {
    final mine = venue(manager: me);

    GroundBooking request(String id, String name, int hour) => groundBooking(
        id: id, venue: mine, ground: court, start: tomorrowAt(hour), bookedBy: id, contactName: name, team: 'FC $name');

    Future<Fakes> openAsManager(WidgetTester tester, List<GroundBooking> bookings) => pumpApp(tester,
        role: UserRole.groundManager,
        loggedIn: true,
        hasPassword: true,
        venues: [mine],
        grounds: [court],
        bookings: bookings);

    testWidgets('a new request is answered right there', (tester) async {
      final fakes = await openAsManager(tester, [request('karma', 'Karma', 18)]);
      expect(find.text(AppStrings.waitingForYou), findsOneWidget);
      expect(find.text('Karma · FC Karma'), findsOneWidget);
      expect(find.textContaining('Answer within'), findsOneWidget);

      await tester.tap(find.byTooltip(AppStrings.confirmBooking));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text(AppStrings.confirmBooking)));
      await tester.pumpAndSettle();

      expect(fakes.bookings.bookings.single.status, BookingStatus.confirmed);
      expect(find.text(AppStrings.bookingStatusChanged(BookingStatus.confirmed, byOwner: true)), findsOneWidget);
      expect(find.text(AppStrings.waitingForYou), findsNothing); // nothing left to answer
    });

    testWidgets('the soonest few show, and the way to the rest', (tester) async {
      await openAsManager(tester, [
        request('a', 'Pema', 20),
        request('b', 'Karma', 8),
        request('c', 'Sonam', 12),
        request('d', 'Dorji', 16),
      ]);
      expect(find.text('Karma · FC Karma'), findsOneWidget); // 8 am, the soonest
      expect(find.text('Pema · FC Pema'), findsNothing); // 8 pm, the fourth
      await scrollAndTap(tester, find.text(AppStrings.seeAllRequests(4)));
      expect(find.byType(SegmentedButton<String>), findsOneWidget); // Bookings
      await tester.dragUntilVisible(find.text('Pema · FC Pema'), find.byType(Scrollable).last, const Offset(0, -250));
      expect(find.text('Pema · FC Pema'), findsOneWidget); // all four
    });

    testWidgets('nothing waiting: no requests, and the Bookings card says how today looks', (tester) async {
      await openAsManager(tester, []);
      expect(find.text(AppStrings.waitingForYou), findsNothing);
      expect(find.text(AppStrings.requestsToAnswer(0)), findsOneWidget);
      expect(find.text(AppStrings.nothingBookedToday), findsOneWidget);
    });

    testWidgets("the Bookings card says who's playing next today", (tester) async {
      final later = (BhutanTime.of(DateTime.now()).hour + 1).clamp(0, 23);
      final today = BhutanTime.at(BhutanTime.today(), later);
      await openAsManager(tester, [
        groundBooking(
            venue: mine, ground: court, start: today, contactName: 'Tashi', team: 'Druk FC', status: BookingStatus.confirmed),
      ]);
      final line = today.isAfter(DateTime.now())
          ? AppStrings.nextUp(today, 'Tashi · Druk FC')
          : AppStrings.playingNow('Tashi · Druk FC', today.add(const Duration(hours: 1)));
      expect(find.text(line), findsOneWidget);
    });
  });
}
