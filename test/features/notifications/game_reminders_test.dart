import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/strings/app_strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

// Game reminders (supabase/updates.sql, section 20): about 2 hours before
// each game the player who booked, a team chosen to play and tournament
// teams are reminded, and a ground's manager hears about a request that's
// about to lapse. What they say, and what tapping one opens.

void main() {
  final start = tomorrowAt(18);
  final when = {
    'starts_at': start.toIso8601String(),
    'hours': 2,
    'ground_name': 'Court A',
    'venue_name': 'Changli Futsal',
  };
  final time = AppStrings.bookingTime(start, start.add(const Duration(hours: 2)));

  group('what they say', () {
    test('a booking: when, where, and the opponent once there is one', () {
      expect(AppStrings.notificationTitle(NotificationTypes.bookingReminder, when),
          'Your game at Changli Futsal starts at 6 pm');
      expect(AppStrings.notificationBody(NotificationTypes.bookingReminder, when), 'Court A · $time');
      expect(AppStrings.notificationBody(NotificationTypes.bookingReminder, {...when, 'opponent_team': 'Dragons'}),
          'Court A · $time · vs Dragons');
    });

    test('a team chosen to play, and a tournament match', () {
      expect(AppStrings.notificationTitle(NotificationTypes.opponentReminder, {...when, 'team_name': 'Karma FC'}),
          'You play Karma FC at 6 pm');
      expect(AppStrings.notificationBody(NotificationTypes.opponentReminder, when), 'Changli Futsal · Court A · $time');
      final match = {
        'starts_at': tomorrowAt(9).add(const Duration(minutes: 30)).toIso8601String(), // 9:30 am
        'match_number': 7,
        'home_name': 'Karma FC',
        'away_name': 'Druk Stars',
        'ground_name': 'Court A',
        'tournament_name': 'Thimphu Cup',
      };
      expect(AppStrings.notificationTitle(NotificationTypes.tournamentMatchReminder, match), 'Match 7 starts at 9:30 am');
      expect(AppStrings.notificationBody(NotificationTypes.tournamentMatchReminder, match),
          'Karma FC v Druk Stars · Court A · Thimphu Cup');
    });

    test('a request about to lapse, for the manager', () {
      final data = {...when, 'customer_name': 'Pema', 'lapses_at': tomorrowAt(16).toIso8601String()};
      expect(AppStrings.notificationTitle(NotificationTypes.bookingRequestExpiring, data), "Answer Pema's request");
      expect(AppStrings.notificationBody(NotificationTypes.bookingRequestExpiring, data),
          "Court A · $time · Unanswered, it's cancelled at 4 pm.");
    });

    test('without a time, they still read', () {
      expect(AppStrings.notificationTitle(NotificationTypes.bookingReminder, const {}), 'Your game at the ground starts soon');
    });
  });

  group('tapping one', () {
    testWidgets('a player\'s booking reminder opens My bookings', (tester) async {
      final v = venue();
      final g = ground();
      await pumpApp(
        tester,
        role: UserRole.player,
        loggedIn: true,
        hasPassword: true,
        venues: [v],
        grounds: [g],
        bookings: [groundBooking(venue: v, ground: g, start: start, hours: 2, status: BookingStatus.confirmed)],
        notifications: [notice(NotificationTypes.bookingReminder, data: {...when, 'venue_id': v.id})],
      );
      await tester.tap(find.byTooltip(AppStrings.notifications));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.alarm_rounded), findsOneWidget);

      await tester.tap(find.text('Your game at Changli Futsal starts at 6 pm'));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.myBookings), findsOneWidget);
      expect(find.text(time), findsOneWidget);
    });

    testWidgets('a manager\'s reminder about a request opens the ground\'s bookings, to answer it', (tester) async {
      final v = venue(manager: me);
      final g = ground();
      await pumpApp(
        tester,
        role: UserRole.groundManager,
        loggedIn: true,
        hasPassword: true,
        venues: [v],
        grounds: [g],
        bookings: [
          groundBooking(venue: v, ground: g, start: start, hours: 2, bookedBy: 'pema', contactName: 'Pema'),
        ],
        notifications: [
          notice(NotificationTypes.bookingRequestExpiring,
              data: {...when, 'venue_id': v.id, 'customer_name': 'Pema', 'lapses_at': tomorrowAt(16).toIso8601String()}),
        ],
      );
      await tester.tap(find.byTooltip(AppStrings.notifications));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Answer Pema's request"));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.bookings), findsOneWidget);
      expect(find.byTooltip(AppStrings.confirmBooking), findsOneWidget); // its quick answer
    });
  });
}
