import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/strings/app_strings.dart';
import 'package:sports_services/core/utils/bhutan_time.dart';
import 'package:sports_services/core/utils/geo_utils.dart';
import 'package:sports_services/shared/models/contact_activity.dart';

import '../../helpers/fakes.dart';

// Getting in touch through Kuzu Help (supabase/updates.sql, section 24):
// each tap on a ground's Call or WhatsApp is kept, with where the player
// is, roughly; admins see who, and a ground's manager how many.

/// The links the app opens, standing in for url_launcher.
List<String> catchLinks(WidgetTester tester) {
  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  final opened = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
    opened.add((call.arguments as Map)['url'] as String);
    return true;
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
  return opened;
}

void main() {
  testWidgets("a visitor's call to a ground is kept, with the area they're looking at", (tester) async {
    final fakes = await pumpApp(tester, venues: [venue()], grounds: [ground()]);
    await scrollAndTap(tester, find.text(AppStrings.browseGrounds));
    await scrollAndTap(tester, find.text('Changli Futsal'));

    await scrollAndTap(tester, find.text(AppStrings.call));
    expect(fakes.contacts.recordedVenues.single,
        (venueId: 'venue-1', method: ContactMethod.call, area: (dzongkhag: 'Thimphu', town: null)));
  });

  testWidgets("WhatsApp says they found the ground on Kuzu Help; the phone's dzongkhag is kept", (tester) async {
    final opened = catchLinks(tester);
    final fakes = await pumpApp(
      tester,
      roles: const [UserRole.player],
      loggedIn: true,
      hasPassword: true,
      venues: [venue(whatsapp: '+97517222222')],
      grounds: [ground()],
      myPosition: const GeoPoint(27.3833, 89.2833), // in Haa (not open yet), looking at Thimphu's grounds
      locationAllowed: true,
    );
    await tester.tap(find.text(AppStrings.sportsGrounds).first);
    await tester.pumpAndSettle();
    await scrollAndTap(tester, find.text('Changli Futsal'));

    await scrollAndTap(tester, find.text(AppStrings.whatsapp));
    expect(opened.single, startsWith('https://wa.me/97517222222?text='));
    expect(Uri.decodeComponent(opened.single.split('text=').last), AppStrings.venueGreeting('Changli Futsal'));
    expect(fakes.contacts.recordedVenues.single,
        (venueId: 'venue-1', method: ContactMethod.whatsapp, area: (dzongkhag: 'Haa', town: null)));
  });

  group('Settings -> Contacts and bookings', () {
    final now = DateTime.now();
    ContactActivity atChangli(String id, String method, Duration ago,
            {String? user, String? name, String? phone, String? visitor, String? dzongkhag, String? town}) =>
        ContactActivity(
          id: id,
          method: method,
          venueId: 'venue-1',
          placeName: 'Changli Futsal',
          userId: user,
          visitorId: visitor,
          userName: name,
          userPhone: phone,
          dzongkhag: dzongkhag,
          town: town,
          bookingStatus: method == ContactMethod.booking ? BookingStatus.confirmed : null,
          createdAt: now.subtract(ago),
        );
    final activity = [
      atChangli('c1', ContactMethod.whatsapp, const Duration(hours: 2),
          user: 'karma', name: 'Karma Wangdi', phone: '+97517123456', dzongkhag: 'Thimphu', town: 'Babesa'),
      atChangli('c2', ContactMethod.call, const Duration(days: 3), visitor: 'visitor-1', dzongkhag: 'Paro'),
      atChangli('c3', ContactMethod.booking, const Duration(days: 10),
          user: 'karma', name: 'Karma Wangdi', phone: '+97517123456'),
      ContactActivity(
        id: 'c4',
        method: ContactMethod.call,
        workerId: 'pema',
        placeName: 'Pema Dorji',
        userId: 'sonam',
        userName: 'Sonam Choden',
        createdAt: now.subtract(const Duration(days: 12)),
      ),
      atChangli('c5', ContactMethod.whatsapp, const Duration(days: 40), user: 'dorji', name: 'Dorji Wangchuk'),
    ];

    testWidgets('admins see who got in touch, with their phone and area', (tester) async {
      await pumpApp(tester, role: UserRole.admin, loggedIn: true, contactActivity: activity);
      await tester.tap(find.byTooltip(AppStrings.settings));
      await tester.pumpAndSettle();
      await scrollAndTap(tester, find.text(AppStrings.contactActivity));

      // The last 30 days: four, from three people (Karma twice).
      expect(find.text(AppStrings.contactTotals(calls: 2, whatsapps: 1, bookings: 1)), findsOneWidget);
      expect(find.text(AppStrings.peopleCount(3)), findsOneWidget);
      expect(find.text('Karma Wangdi'), findsNWidgets(2));
      expect(find.text('+97517123456'), findsNWidgets(2));
      expect(find.text('Babesa, Thimphu'), findsOneWidget);
      expect(find.text(AppStrings.visitorNotLoggedIn), findsOneWidget);
      expect(find.text('Dorji Wangchuk'), findsNothing); // 40 days ago

      await tapAndSettle(tester, AppStrings.workersLabel);
      expect(find.text('Sonam Choden'), findsOneWidget);
      expect(find.text('Karma Wangdi'), findsNothing);

      await tapAndSettle(tester, AppStrings.filterAll);
      await tapAndSettle(tester, AppStrings.allTime);
      expect(find.text(AppStrings.peopleCount(4)), findsOneWidget);
    });
  });

  testWidgets("a ground's manager sees how many got in touch this month and last, never who", (tester) async {
    final today = BhutanTime.today();
    DateTime thisMonth(int minutes) =>
        BhutanTime.at(DateTime.utc(today.year, today.month), 0).add(Duration(minutes: minutes));
    final lastMonth = BhutanTime.at(DateTime.utc(today.year, today.month - 1, 15), 12);
    ContactActivity contact(String id, String method, DateTime at, {String venueId = 'venue-1', String? dzongkhag}) =>
        ContactActivity(
            id: id, method: method, venueId: venueId, userId: 'karma', userName: 'Karma Wangdi',
            dzongkhag: dzongkhag, createdAt: at);
    await pumpApp(
      tester,
      role: UserRole.groundManager,
      loggedIn: true,
      hasPassword: true,
      venues: [venue(manager: me)],
      grounds: [ground()],
      contactActivity: [
        contact('a', ContactMethod.call, thisMonth(1), dzongkhag: 'Thimphu'),
        contact('b', ContactMethod.whatsapp, thisMonth(2), dzongkhag: 'Paro'),
        contact('c', ContactMethod.booking, thisMonth(3), dzongkhag: 'Thimphu'),
        contact('d', ContactMethod.call, lastMonth),
        contact('e', ContactMethod.call, thisMonth(4), venueId: 'venue-paro'), // another ground's
      ],
    );
    // Last of the cards on the ground's home.
    await tester.dragUntilVisible(
        find.text(AppStrings.contactsThisMonth(3)), find.byType(Scrollable).first, const Offset(0, -250));
    expect(find.text(AppStrings.contactsThisMonth(3)), findsOneWidget);

    await scrollAndTap(tester, find.text(AppStrings.throughKuzuHelp));
    expect(find.text('${AppStrings.callsLabel}: 1'), findsOneWidget);
    expect(find.text('${AppStrings.whatsappMessages}: 1'), findsOneWidget);
    expect(find.text('${AppStrings.bookingsInApp}: 1'), findsOneWidget);
    expect(find.text('Thimphu: 2'), findsOneWidget);
    expect(find.text('Paro: 1'), findsOneWidget);
    expect(find.text('Karma Wangdi'), findsNothing); // never who

    await tapAndSettle(tester, AppStrings.lastMonth);
    expect(find.text('${AppStrings.callsLabel}: 1'), findsOneWidget);
    expect(find.text('${AppStrings.whatsappMessages}: 0'), findsOneWidget);
    expect(find.text(AppStrings.whereTheyAreFrom), findsNothing); // its area wasn't known
  });
}
