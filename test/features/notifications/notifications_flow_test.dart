import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/strings/app_strings.dart';
import 'package:sports_services/shared/models/app_notification.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

// Notifications: the bell on each home screen, and what tapping one opens.

Finder bellCount(String count) => find.descendant(of: find.byType(Badge), matching: find.text(count));

Future<void> openBell(WidgetTester tester) async {
  await tester.tap(find.byTooltip(AppStrings.notifications));
  await tester.pumpAndSettle();
}

String title(String type, [Map<String, dynamic> data = const {}]) =>
    AppStrings.notificationTitle(type, data);

void main() {
  testWidgets('the bell shows how many are unread, and lists them', (tester) async {
    await pumpApp(tester, loggedIn: true, hasPassword: true, notifications: [
      notice(NotificationTypes.welcome, data: {'role': UserRole.player}),
      notice(NotificationTypes.accountReactivated, read: true),
    ]);
    expect(bellCount('1'), findsOneWidget);

    await openBell(tester);
    expect(find.text(title(NotificationTypes.welcome)), findsOneWidget);
    expect(find.text('Find a sports ground near you, choose a free time and book it.'), findsOneWidget);
    expect(find.text(title(NotificationTypes.accountReactivated)), findsOneWidget);
    expect(find.text('5 min ago'), findsNWidgets(2));
  });

  testWidgets("a new ground manager's welcome says how to start, not how to book", (tester) async {
    await pumpApp(tester, role: UserRole.groundManager, loggedIn: true, hasPassword: true, notifications: [
      notice(NotificationTypes.welcome, data: {'role': UserRole.groundManager}),
    ]);
    await openBell(tester);
    expect(find.text('You run a ground on Kuzu Help. Set its timings, so players can book it.'), findsOneWidget);
    expect(find.text('Find a sports ground near you, choose a free time and book it.'), findsNothing);
  });

  testWidgets('admins see a manager they added joined as a ground manager', (tester) async {
    await pumpApp(tester, role: UserRole.admin, loggedIn: true, notifications: [
      notice(NotificationTypes.newUser,
          data: {'name': 'Pema Lhamo', 'email': 'pema@example.com', 'role': UserRole.groundManager}),
    ]);
    await openBell(tester);
    expect(find.text('Pema Lhamo joined as a ground manager'), findsOneWidget);
  });

  testWidgets('with none, the bell has no number and the list says so', (tester) async {
    await pumpApp(tester, loggedIn: true, hasPassword: true);
    expect(find.descendant(of: find.byTooltip(AppStrings.notifications), matching: find.byType(Badge)), findsOneWidget);
    expect(bellCount('0'), findsNothing);

    await openBell(tester);
    expect(find.text(AppStrings.noNotifications), findsOneWidget);
    expect(find.text(AppStrings.markAllRead), findsNothing);
  });

  testWidgets('a new one shows on the bell straight away', (tester) async {
    final fakes = await pumpApp(tester, loggedIn: true, hasPassword: true);

    fakes.notifications.arrive(notice(NotificationTypes.bookingRejected,
        data: {'venue_name': 'Changli Futsal', 'note': 'We are closed for repairs.'}));
    await tester.pumpAndSettle();
    expect(bellCount('1'), findsOneWidget);

    await openBell(tester);
    // In the list, and on the alert that came with it while the app was open.
    expect(find.text(title(NotificationTypes.bookingRejected, {'venue_name': 'Changli Futsal'})), findsWidgets);
    expect(find.text('We are closed for repairs.'), findsWidgets);
  });

  testWidgets('Mark all as read empties the bell', (tester) async {
    final fakes = await pumpApp(tester, loggedIn: true, hasPassword: true, notifications: [
      notice(NotificationTypes.welcome),
      notice(NotificationTypes.accountReactivated),
    ]);
    expect(bellCount('2'), findsOneWidget);

    await openBell(tester);
    await tapAndSettle(tester, AppStrings.markAllRead);
    expect(fakes.notifications.notifications.every((n) => n.isRead), isTrue);
    expect(find.text(AppStrings.markAllRead), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(bellCount('2'), findsNothing);
  });

  group('push notifications', () {
    testWidgets("a logged-in user's phone is registered, and logging out unregisters it", (tester) async {
      final fakes = await pumpApp(tester, loggedIn: true, hasPassword: true);
      expect(fakes.push.registrations, 1);

      await tester.tap(find.byTooltip(AppStrings.settings));
      await tester.pumpAndSettle();
      await tapAndSettle(tester, AppStrings.logout);
      await tester.tap(find.widgetWithText(FilledButton, AppStrings.logout));
      await tester.pumpAndSettle();
      expect(fakes.push.unregistrations, 1);
      expect(fakes.auth.isLoggedIn, isFalse);
    });

    testWidgets('tapping a push notification opens what it is about', (tester) async {
      final fakes = await pumpApp(tester, loggedIn: true, hasPassword: true);

      fakes.push.tap({
        'notification_id': 'n1',
        'type': NotificationTypes.bookingConfirmed,
        'payload': '{"venue_name": "Changli Futsal"}',
      });
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.myBookings), findsWidgets); // the screen's title
    });

    testWidgets("the app icon shows the bell's number", (tester) async {
      final fakes = await pumpApp(tester, loggedIn: true, hasPassword: true, notifications: [
        notice(NotificationTypes.welcome),
        notice(NotificationTypes.accountReactivated),
        notice(NotificationTypes.bookingConfirmed, read: true),
      ]);
      expect(fakes.push.iconNumber, 2);

      fakes.notifications.arrive(notice(NotificationTypes.bookingReminder));
      await tester.pumpAndSettle();
      expect(fakes.push.iconNumber, 3);

      await openBell(tester);
      await tapAndSettle(tester, AppStrings.markAllRead);
      expect(fakes.push.iconNumber, 0);
    });

    test("reads a push notification's data, and ignores other apps' pushes", () {
      final n = AppNotification.fromPush({
        'notification_id': 'n1',
        'type': NotificationTypes.venueReviewNew,
        'payload': '{"venue_id": "v1", "rating": 4}',
      })!;
      expect((n.id, n.type, n.venueId, n.data['rating']), ('n1', NotificationTypes.venueReviewNew, 'v1', 4));
      expect(title(n.type, n.data), 'A player rated your ground 4 stars');
      expect(AppNotification.fromPush({'from': 'someone-else'}), isNull);
    });
  });

  group('wording', () {
    test('uses what the database saved, with fallbacks for missing names', () {
      expect(title(NotificationTypes.newUser, {'name': ' '}), 'Someone joined as a player');
      expect(title(NotificationTypes.venueReviewUpdated, {'rating': 1}),
          'A player changed their rating of your ground to 1 star');
      expect(title('something_new'), AppStrings.appName);
    });

    test("a deactivation shows the admin's note when there is one", () {
      expect(AppStrings.notificationBody(NotificationTypes.accountDeactivated, {'reason': 'Fake bookings.'}),
          'Fake bookings.');
      expect(AppStrings.notificationBody(NotificationTypes.accountDeactivated, {'reason': null}),
          AppStrings.deactivatedMessage);
    });

    test('says how long ago', () {
      final now = DateTime(2026, 9, 29, 12);
      expect(AppStrings.timeAgo(now.subtract(const Duration(seconds: 20)), now: now), 'Just now');
      expect(AppStrings.timeAgo(now.subtract(const Duration(minutes: 5)), now: now), '5 min ago');
      expect(AppStrings.timeAgo(now.subtract(const Duration(hours: 1)), now: now), '1 hour ago');
      expect(AppStrings.timeAgo(now.subtract(const Duration(days: 3)), now: now), '3 days ago');
      expect(AppStrings.timeAgo(DateTime(2026, 9, 1), now: now), '1 Sep 2026');
    });
  });
}
