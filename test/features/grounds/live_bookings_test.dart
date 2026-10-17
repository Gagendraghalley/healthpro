import 'package:flutter_test/flutter_test.dart';
import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/strings/app_strings.dart';
import 'package:sports_services/shared/models/app_notification.dart';

import '../../helpers/fakes.dart';

// While the app is open, a new booking shows at once: the manager's lists
// load again by themselves, and an alert with View shows on any screen.
// The website has no push notifications, so this is how it hears.

final _venue = venue(manager: me);
final _ground = ground();

/// Karma's request for tomorrow, 6 to 8 pm, made just now.
final _karmas = groundBooking(
  venue: _venue,
  ground: _ground,
  start: tomorrowAt(18),
  hours: 2,
  bookedBy: 'karma',
  contactName: 'Karma Wangdi',
  team: 'Changzamtog FC',
);

/// What the database tells the manager about [_karmas], [minutesAgo] ago.
AppNotification _newBooking({String id = 'n-new', int minutesAgo = 0}) => AppNotification(
      id: id,
      type: NotificationTypes.bookingNew,
      data: {
        'booking_id': _karmas.id,
        'venue_id': _venue.id,
        'venue_name': _venue.name,
        'ground_name': _ground.name,
        'customer_name': 'Karma Wangdi',
        'starts_at': _karmas.startsAt.toUtc().toIso8601String(),
        'hours': 2,
        'status': BookingStatus.pending,
      },
      createdAt: DateTime.now().subtract(Duration(minutes: minutesAgo)),
    );

Future<Fakes> openAsManager(WidgetTester tester, {List<AppNotification> notifications = const []}) => pumpApp(
      tester,
      role: UserRole.groundManager,
      loggedIn: true,
      hasPassword: true,
      venues: [_venue],
      grounds: [_ground],
      notifications: notifications,
    );

/// Someone books: the booking is saved and its notification arrives.
Future<void> karmaBooks(WidgetTester tester, Fakes fakes) async {
  fakes.bookings.bookings.add(_karmas);
  fakes.notifications.arrive(_newBooking());
  await tester.pumpAndSettle();
}

void main() {
  final alert = AppStrings.notificationTitle(NotificationTypes.bookingNew, _newBooking().data);

  testWidgets('a booking made while the manager has Bookings open shows there at once, with an alert',
      (tester) async {
    final fakes = await openAsManager(tester);
    await tapAndSettle(tester, AppStrings.bookings);
    expect(find.text('Karma Wangdi · Changzamtog FC'), findsNothing);

    await karmaBooks(tester, fakes);
    expect(find.text('Karma Wangdi · Changzamtog FC'), findsOneWidget); // without pulling the list down
    expect(find.text(alert), findsOneWidget);
    expect(find.text(AppStrings.viewIt), findsOneWidget);
  });

  testWidgets("on the manager's home, the alert's View opens the bookings", (tester) async {
    final fakes = await openAsManager(tester);
    await karmaBooks(tester, fakes);
    expect(find.text(alert), findsOneWidget);

    await tapAndSettle(tester, AppStrings.viewIt);
    expect(find.text('Karma Wangdi · Changzamtog FC'), findsOneWidget);
    expect(fakes.notifications.notifications.first.isRead, isTrue);
  });

  testWidgets('what was there already when the app opened brings no alert', (tester) async {
    await openAsManager(tester, notifications: [_newBooking(id: 'n-old', minutesAgo: 30)]);
    expect(find.text(AppStrings.viewIt), findsNothing);
  });

  testWidgets("a player hears their booking's answer at once", (tester) async {
    final fakes = await pumpApp(tester,
        role: UserRole.player, loggedIn: true, hasPassword: true, venues: [venue()], grounds: [ground()]);
    final data = {'venue_id': 'venue-1', 'venue_name': 'Changli Futsal', 'booking_id': 'booking-1'};
    fakes.notifications.arrive(AppNotification(
      id: 'n-confirmed',
      type: NotificationTypes.bookingConfirmed,
      data: data,
      createdAt: DateTime.now(),
    ));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.notificationTitle(NotificationTypes.bookingConfirmed, data)), findsOneWidget);
  });

  testWidgets('other news brings no alert: it waits under the bell', (tester) async {
    final fakes = await openAsManager(tester);
    fakes.notifications.arrive(AppNotification(
      id: 'n-review',
      type: NotificationTypes.venueReviewNew,
      data: {'venue_id': _venue.id, 'rating': 5},
      createdAt: DateTime.now(),
    ));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.viewIt), findsNothing);
  });
}
