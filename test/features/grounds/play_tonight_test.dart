import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/strings/app_strings.dart';
import 'package:sports_services/core/utils/bhutan_time.dart';
import 'package:sports_services/core/utils/price_utils.dart';
import 'package:sports_services/shared/models/ground.dart';
import 'package:sports_services/shared/models/regular_booking.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

// Play tonight (supabase/updates.sql, section 21): every time still free
// today, or tomorrow, at the grounds in the chosen area, a tap from booking.
// On a phone-sized screen, as the Android and iPhone apps show it.

/// [label]'s chip on [venueName]'s card.
Finder timeAt(String venueName, String label) => find.descendant(
      of: find.ancestor(of: find.text(venueName), matching: find.byType(Card)),
      matching: find.widgetWithText(ActionChip, label),
    );

/// A free time's chip: '8 – 10 pm · Nu. 3,000'.
String free(int start, int end, int price) => AppStrings.freeTimeLabel(start, end, price);

void main() {
  final changli = venue();
  final babesa = venue(id: 'venue-babesa', name: 'Babesa Futsal');
  final paro = venue(id: 'venue-paro', name: 'Paro Arena', dzongkhag: 'Paro');
  final tomorrow = BhutanTime.weekdayOf(BhutanTime.today().add(const Duration(days: 1)));

  /// Tomorrow at Changli, 6-8 pm is booked (so 7-9 pm, which runs into it, isn't
  /// free either); at Babesa a team holds 4-6 pm every week.
  Future<Fakes> openPlayerHome(WidgetTester tester, {bool loggedIn = true}) => pumpApp(
        tester,
        role: UserRole.player,
        loggedIn: loggedIn,
        hasPassword: true,
        venues: [changli, babesa, paro],
        grounds: [ground(), ground(id: 'ground-babesa', venueId: babesa.id), ground(id: 'ground-paro', venueId: paro.id)],
        bookings: [
          groundBooking(
              venue: changli, ground: ground(), start: tomorrowAt(18), hours: 2, bookedBy: 'karma', status: BookingStatus.confirmed),
        ],
        regularBookings: [
          RegularBooking(
              id: 'regular-1', groundId: 'ground-babesa', weekday: tomorrow, startHour: 16, endHour: 18, name: 'Sonam'),
        ],
      );

  Future<void> openPlayTonight(WidgetTester tester) async {
    await scrollAndTap(tester, find.text(AppStrings.playTonight));
    await tapAndSettle(tester, AppStrings.tomorrow);
  }

  testWidgets('every time still free tomorrow, by ground, with its price', (tester) async {
    await openPlayerHome(tester);
    await openPlayTonight(tester);

    // Changli: 8-10 am, 4-6 pm and 8-10 pm. Babesa: all but 4-6 pm. Paro is in another dzongkhag.
    expect(find.text(AppStrings.freeTimesSummary(7, 2)), findsOneWidget);
    expect(timeAt('Changli Futsal', free(8, 10, 2000)), findsOneWidget);
    expect(timeAt('Changli Futsal', free(16, 18, 2500)), findsOneWidget); // 4 pm at the day price, 5 pm at night's
    expect(timeAt('Changli Futsal', free(18, 20, 3000)), findsNothing);
    expect(timeAt('Changli Futsal', free(19, 21, 3000)), findsNothing);
    expect(timeAt('Changli Futsal', free(20, 22, 3000)), findsOneWidget);
    expect(timeAt('Babesa Futsal', free(16, 18, 2500)), findsNothing);
    expect(timeAt('Babesa Futsal', free(18, 20, 3000)), findsOneWidget);
    expect(find.text('Paro Arena'), findsNothing);
  });

  testWidgets('a tap on a time opens the booking form with it chosen, to book it', (tester) async {
    final fakes = await openPlayerHome(tester);
    await openPlayTonight(tester);
    await scrollAndTap(tester, timeAt('Changli Futsal', free(20, 22, 3000)));

    expect(find.text(AppStrings.bookGround), findsOneWidget);
    expect(find.text(AppStrings.bookingTime(tomorrowAt(20), tomorrowAt(22))), findsOneWidget); // chosen
    expect(find.text(PriceUtils.nu(3000)), findsOneWidget);
    await enterField(tester, AppStrings.jobPhone, '17999999');
    await tester.pumpAndSettle();
    await scrollAndTap(tester, find.text(AppStrings.sendBookingRequest));

    final sent = fakes.bookings.booked.single;
    expect((sent.groundId, sent.start, sent.hours), ('ground-1', tomorrowAt(20), 2));
  });

  testWidgets('a time booked meanwhile is let go on the booking form, saying so', (tester) async {
    final fakes = await openPlayerHome(tester);
    await openPlayTonight(tester);
    // Someone books it while the list is open.
    fakes.venues.bookings.add(groundBooking(
        id: 'booking-pema', venue: changli, ground: ground(), start: tomorrowAt(20), hours: 2, bookedBy: 'pema'));
    await scrollAndTap(tester, timeAt('Changli Futsal', free(20, 22, 3000)));

    expect(find.text(AppStrings.chosenTimeTaken), findsOneWidget);
    expect(find.text(AppStrings.bookingTime(tomorrowAt(20), tomorrowAt(22))), findsNothing);
  });

  testWidgets('with nothing left today, it offers tomorrow', (tester) async {
    // A ground whose only time is midnight to 1 am: always started today.
    final late = [for (var d = 0; d < 7; d++) TimeSlot(weekday: d, startHour: 0, endHour: 1)];
    await pumpApp(
      tester,
      role: UserRole.player,
      loggedIn: true,
      hasPassword: true,
      venues: [changli],
      grounds: [ground(slots: late)],
    );
    await scrollAndTap(tester, find.text(AppStrings.playTonight));
    expect(find.text(AppStrings.nothingFree(today: true, everywhere: false)), findsOneWidget);

    await tapAndSettle(tester, AppStrings.seeTomorrow);
    expect(timeAt('Changli Futsal', free(0, 1, 1000)), findsOneWidget);
  });

  testWidgets('a visitor who has not logged in sees the free times, and logs in to book the one chosen', (tester) async {
    await openPlayerHome(tester, loggedIn: false);
    await scrollAndTap(tester, find.text(AppStrings.browseGrounds));
    await openPlayTonight(tester);
    await scrollAndTap(tester, timeAt('Babesa Futsal', free(18, 20, 3000)));

    expect(find.text(AppStrings.bookingTime(tomorrowAt(18), tomorrowAt(20))), findsOneWidget);
    expect(find.text(AppStrings.createAccountToBook), findsOneWidget);
  });
}
