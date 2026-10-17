import 'package:flutter_test/flutter_test.dart';
import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/strings/app_strings.dart';
import 'package:sports_services/shared/models/ground.dart';

import '../../helpers/fakes.dart';

// Easier for players: the other ways to play in view above the grounds, the
// next booking on My bookings, the booking form opening on a day with times
// left, and teams with a booking shown how to find an opponent.

void main() {
  final changli = venue();
  final court = ground();

  testWidgets('Play tonight, Find a match and Tournaments sit above the grounds', (tester) async {
    await pumpApp(tester,
        role: UserRole.player, loggedIn: true, hasPassword: true, venues: [changli], grounds: [court], opponentPosts: [opponentPost()]);
    for (final shortcut in [AppStrings.playTonight, AppStrings.findMatch, AppStrings.tournaments]) {
      final top = tester.getTopLeft(find.text(shortcut)).dy;
      expect(top, lessThan(tester.getTopLeft(find.text(AppStrings.sportsGrounds)).dy), reason: shortcut);
    }
    expect(find.text(AppStrings.findMatchShort(1)), findsOneWidget);

    await tapAndSettle(tester, AppStrings.tournaments);
    expect(find.text(AppStrings.organizeTournament), findsOneWidget);
  });

  testWidgets('My bookings says when the next game is', (tester) async {
    await pumpApp(tester, role: UserRole.player, loggedIn: true, hasPassword: true, venues: [changli], grounds: [court], bookings: [
      groundBooking(id: 'later', venue: changli, ground: court, start: tomorrowAt(20), status: BookingStatus.confirmed),
      groundBooking(id: 'sooner', venue: changli, ground: court, start: tomorrowAt(8), status: BookingStatus.confirmed),
    ]);
    expect(
      find.text(AppStrings.nextBooking(AppStrings.bookingTime(tomorrowAt(8), tomorrowAt(9)), 'Changli Futsal')),
      findsOneWidget,
    );
  });

  testWidgets('the booking form opens on the first day with a time still to come', (tester) async {
    // The only time is midnight to 1 am: always started today.
    final late = ground(slots: [for (var d = 0; d < 7; d++) TimeSlot(weekday: d, startHour: 0, endHour: 1)]);
    final fakes = await pumpApp(tester, role: UserRole.player, loggedIn: true, hasPassword: true, venues: [changli], grounds: [late]);
    await tapAndSettle(tester, 'Changli Futsal');
    await scrollAndTap(tester, find.text(AppStrings.book).last);
    expect(find.text(AppStrings.noFreeTimes), findsNothing); // not today's dead end
    await scrollAndTap(tester, find.text(AppStrings.hoursRange(0, 1)));

    // The phone is needed, and says so.
    await scrollAndTap(tester, find.text(AppStrings.sendBookingRequest));
    expect(find.text(AppStrings.enterMobile), findsOneWidget);
    await enterField(tester, bookingPhone, '17999999');
    await tester.pumpAndSettle(); // the page stops scrolling to the field typed in
    await scrollAndTap(tester, find.text(AppStrings.sendBookingRequest));
    expect(fakes.bookings.booked.single.start, tomorrowAt(0));
  });

  testWidgets('Find a match shows a team with a booking how to find its own opponent', (tester) async {
    await pumpApp(tester, role: UserRole.player, loggedIn: true, hasPassword: true, venues: [changli], grounds: [court], bookings: [
      groundBooking(venue: changli, ground: court, start: tomorrowAt(18), hours: 2, status: BookingStatus.confirmed),
    ]);
    await tapAndSettle(tester, AppStrings.findMatch);
    expect(find.text(AppStrings.postYourGameHint), findsOneWidget);
    await tapAndSettle(tester, AppStrings.needAnOpponent);
    expect(find.text(AppStrings.myBookings), findsOneWidget); // its bar
    expect(find.text('Changli Futsal'), findsOneWidget); // the booking, to post from
  });
}
