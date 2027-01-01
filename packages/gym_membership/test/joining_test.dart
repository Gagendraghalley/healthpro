import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_membership/gym_membership.dart';
import 'package:gym_membership/src/data/joining.dart';
import 'package:gym_membership/src/data/receipts.dart';
import 'package:gym_membership/src/data/trainers.dart';
import 'package:gym_membership/src/screens/check_in_screen.dart';
import 'package:gym_membership/src/screens/join_screens.dart';
import 'package:gym_membership/src/screens/members_screens.dart';
import 'package:gym_membership/src/screens/my_gyms_screen.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'gym_screens_test.dart' show day, gym, inDialog, overrides, plans, show;

// One QR code per person at every gym, and joining a gym by its QR code
// (the database side: tests/database/people_test.sql).

const sonamQr = '0123456789abcdef0123456789abcdef';

class _FakeRepo extends Fake implements GymRepository {
  @override
  Future<CheckInResult> checkIn(String venueId, MemberRef member, {bool asMember = false}) async =>
      throw NotMemberHere(name: 'Sonam Choden', personToken: member.cardToken);
}

final _sonam = PersonDetails.fromJson({
  'person_id': 'p1',
  'full_name': 'Sonam Choden',
  'details': {'full_name': 'Sonam Choden', 'phone': '+97517700777', 'email': 'sonam@x.bt', 'blood_group': 'O+'},
  'plan_id': 'p2',
  'message': 'Mornings, please',
});

MyMemberships _mine({bool member = false, bool waiting = false}) => MyMemberships(
      gyms: [
        if (member)
          MyGym(venueId: 'g1', venueName: 'Peak Fitness', place: 'Thimphu', planName: 'Gym', startDate: day(-5), endDate: day(25)),
      ],
      requests: [
        if (waiting)
          MyJoinRequest(
            id: 'r1',
            venueId: 'g1',
            venueName: 'Peak Fitness',
            status: JoinRequestStatus.pending,
            createdAt: DateTime.now().toUtc(),
          ),
      ],
    );

void main() {
  test('a member\'s gyms, requests and visits, from my_gyms()', () {
    final m = MyMemberships.fromJson({
      'gyms': [
        {
          'venue_id': 'g1', 'venue_name': 'Alpha Gym', 'dzongkhag': 'Thimphu', 'town': 'Changzamtog',
          'member_code': '4K7P9Q', 'plan_name': 'Monthly', 'start_date': '2026-11-01', 'end_date': '2026-12-01',
          'last_visit': '2026-11-14T02:00:00Z',
        },
        {'venue_id': 'g2', 'venue_name': 'Beta Gym', 'dzongkhag': 'Paro'},
      ],
      'requests': [
        {'id': 'r1', 'venue_id': 'g3', 'venue_name': 'Gamma Gym', 'status': 'pending', 'created_at': '2026-11-15T00:00:00Z'},
      ],
      'visits': [
        {'venue_name': 'Alpha Gym', 'checked_in_at': '2026-11-14T02:00:00Z'},
      ],
    });
    expect(m.gyms.first.place, 'Changzamtog, Thimphu');
    expect(m.gyms.first.isActiveOn(DateTime(2026, 12, 1)), isTrue, reason: 'valid on its end date');
    expect(m.gyms.first.hasEndedBy(DateTime(2026, 12, 2)), isTrue);
    expect(m.at('g2')!.endDate, isNull, reason: 'registered, no package yet');
    expect(m.waitingAt('g3')!.id, 'r1');
    expect(m.waitingAt('g1'), isNull);
    expect(m.visits.single.gym, 'Alpha Gym');
  });

  testWidgets("Check-in: someone on Health Pro who isn't a member here: the desk adds them", (tester) async {
    await show(tester, const CheckInScreen(venueId: 'g1'),
        with_: [...overrides(), gymRepositoryProvider.overrideWithValue(_FakeRepo())]);
    await tester.pump(const Duration(milliseconds: 500));
    // A USB scanner types the QR code into the box.
    await tester.enterText(find.byType(TextField), 'healthpro:member:$sonamQr');
    await tester.tap(find.text('Check in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Not a member here yet'), findsOneWidget);
    expect(find.text('Sonam Choden'), findsOneWidget);
    expect(find.text('Add to this service'), findsOneWidget);
  });

  testWidgets('...the front desk without registering can only say who to ask', (tester) async {
    await show(tester, const CheckInScreen(venueId: 'g1'), with_: [
      ...overrides(),
      // Checks members in, doesn't register them.
      venueAccessProvider.overrideWith((ref, id) async => VenueAccess(gym, 'door', permissions: {GymPermission.checkIn})),
      gymRepositoryProvider.overrideWithValue(_FakeRepo()),
    ]);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.enterText(find.byType(TextField), 'healthpro:member:$sonamQr');
    await tester.tap(find.text('Check in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Not a member here yet'), findsOneWidget);
    expect(find.text('Add to this gym'), findsNothing);
  });

  testWidgets('Register member for someone on Health Pro: filled in, with the package they asked for', (tester) async {
    await show(
      tester,
      const RegisterMemberScreen(venueId: 'g1', requestId: 'r1'),
      with_: [
        ...overrides(),
        dzongkhagsProvider.overrideWith((ref) async => const <LocationItem>[]),
        gymPersonDetailsProvider.overrideWith((ref, q) async => _sonam),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.text('Add Sonam Choden'), findsOneWidget);
    expect(find.text('Sonam Choden asked to join'), findsOneWidget);
    expect(find.text('"Mornings, please"'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Sonam Choden'), findsOneWidget, reason: 'their name, filled in');
    expect(find.widgetWithText(TextFormField, '+97517700777'), findsOneWidget, reason: 'their phone');
    expect(find.textContaining('Gym + Aerobics'), findsWidgets, reason: 'the package they asked for, chosen');
    expect(tester.takeException(), isNull);
  });

  testWidgets('...and someone registered here already: their page instead', (tester) async {
    final here = PersonDetails.fromJson({'person_id': 'p1', 'full_name': 'Sonam Choden', 'details': {}, 'gym_member_id': 'm1'});
    await show(tester, const RegisterMemberScreen(venueId: 'g1', personQr: sonamQr),
        with_: [...overrides(), gymPersonDetailsProvider.overrideWith((ref, q) async => here)]);
    await tester.pumpAndSettle();
    expect(find.text('Sonam Choden is a member here already'), findsOneWidget);
    expect(find.text('Open their page'), findsOneWidget);
  });

  testWidgets('Join requests: who is waiting, what they want; and what was answered', (tester) async {
    final requests = [
      JoinRequest.fromJson({
        'id': 'r1', 'venue_id': 'g1', 'status': 'pending', 'created_at': DateTime.now().toUtc().toIso8601String(),
        'message': 'Mornings, please', 'person': {'full_name': 'Sonam Choden', 'phone': '+97517700777'},
        'plan_id': 'p1', 'plan': {'name': 'Gym', 'price': 1500},
      }),
      JoinRequest.fromJson({
        'id': 'r2', 'venue_id': 'g1', 'status': 'declined', 'created_at': '2026-11-01T00:00:00Z',
        'decided_at': '2026-11-02T00:00:00Z', 'decision_note': 'Full until March', 'person': {'full_name': 'Tashi Lhamo'},
      }),
    ];
    for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
      await show(tester, const JoinRequestsScreen(venueId: 'g1'),
          size: size, with_: [...overrides(), gymJoinRequestsProvider.overrideWith((ref, id) async => requests)]);
      await tester.pumpAndSettle();
      expect(find.text('Waiting (1)'), findsOneWidget);
      expect(find.text('Sonam Choden'), findsOneWidget);
      expect(find.byTooltip('Open'), findsOneWidget, reason: 'the waiting one opens from its arrow');
      await tester.tap(find.byTooltip('Open'));
      await tester.pumpAndSettle();
      expect(inDialog(find.text('Would like Gym (Nu. 1,500)')), findsOneWidget);
      expect(inDialog(find.text('Add to service')), findsOneWidget);
      expect(inDialog(find.text('Decline')), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Tashi Lhamo'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('Declined'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('The gym QR code: its page, to print', (tester) async {
    await show(tester, const GymQrScreen(venueId: 'g1'), size: const Size(390, 844), with_: overrides());
    await tester.pumpAndSettle();
    expect(find.text('Peak Fitness'), findsWidgets);
    expect(find.text('SCAN TO JOIN'), findsOneWidget);
    expect(find.text('Download to print'), findsOneWidget);
    expect(gymJoinLink('g1'), endsWith('#/gyms/g1?join=1'));
    // A clean code: M (not crowded) and whole-pixel modules (crisp, no seams).
    final size = tester.getSize(find.bySemanticsLabel('QR code to join the service')).width;
    final modules = QrImage(QrCode.fromData(data: gymJoinLink('g1'), errorCorrectLevel: QrErrorCorrectLevel.M)).moduleCount;
    expect(size % modules, 0);
    expect(size, inInclusiveRange(190, 228));
    expect(tester.takeException(), isNull);
  });

  group('Joining from the gym page', () {
    Future<void> showCard(WidgetTester tester, {String? user, MyMemberships? mine}) => show(
          tester,
          Scaffold(body: ListView(children: [JoinGymCard(gym: gym, plans: plans, highlight: true)])),
          size: const Size(390, 844),
          with_: [
            ...overrides(userId: user),
            myMembershipsProvider.overrideWith((ref) async => mine ?? MyMemberships.none),
          ],
        );

    testWidgets('a visitor signs in first', (tester) async {
      await showCard(tester);
      await tester.pumpAndSettle();
      expect(find.text('Join Peak Fitness'), findsOneWidget);
      expect(find.text('Sign in to ask to join'), findsOneWidget);
    });

    testWidgets('signed in: ask to join, with the package they would like', (tester) async {
      await showCard(tester, user: 'u1');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ask to join'));
      await tester.pumpAndSettle();
      expect(find.text('Ask to join Peak Fitness'), findsOneWidget);
      expect(find.text("Package you'd like (optional)"), findsOneWidget);
      expect(find.text('Send request'), findsOneWidget);
    });

    testWidgets('asked already: waiting, and can take it back', (tester) async {
      await showCard(tester, user: 'u1', mine: _mine(waiting: true));
      await tester.pumpAndSettle();
      expect(find.text('Request sent'), findsOneWidget);
      expect(find.text('Take my request back'), findsOneWidget);
    });

    testWidgets('a member: their membership, and their QR code', (tester) async {
      await showCard(tester, user: 'u1', mine: _mine(member: true));
      await tester.pumpAndSettle();
      expect(find.text('Your membership'), findsOneWidget);
      expect(find.textContaining("You're a member here, until"), findsOneWidget);
      expect(find.text('Show my QR code'), findsOneWidget);
    });
  });

  testWidgets('My gyms on the dashboard: how things stand, each gym with its package, requests', (tester) async {
    for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
      await show(tester, const Scaffold(body: SingleChildScrollView(child: MyGymsDashboard())), size: size, with_: [
        ...overrides(),
        myMembershipsProvider.overrideWith((ref) async => _mine(member: true, waiting: true)),
      ]);
      await tester.pumpAndSettle();
      for (final label in ['My services', 'Active packages', 'Days left', 'Visits in 7 days']) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(find.text('1 request waiting'), findsOneWidget);
      expect(find.text('Peak Fitness'), findsWidgets);
      expect(find.text('Active until ${formatDate(day(25))}'), findsOneWidget);
      expect(find.text('26 days left'), findsOneWidget, reason: 'the last day counts');
      expect(find.text('Take back'), findsOneWidget, reason: 'their request elsewhere, waiting');
      expect(find.widgetWithText(ConsoleLink, 'Services'), findsNothing, reason: 'an owner: no link to Find services');
      expect(tester.takeException(), isNull);
      // Each number opens all that's behind it.
      for (final (i, shows) in [
        ['JOINED', 'Peak Fitness', 'ASKED TO JOIN'],
        ["WHAT'S LEFT OF EACH", 'EACH ONE'],
        ['THIS PACKAGE', 'Left'],
        ['DAY BY DAY', 'EVERY VISIT'],
      ].indexed) {
        final tile = find.byType(PosStat).at(i);
        await Scrollable.ensureVisible(tester.element(tile), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(find.byType(DetailsDialog), findsOneWidget, reason: '$i');
        for (final text in shows) {
          expect(find.descendant(of: find.byType(DetailsDialog), matching: find.text(text)), findsWidgets, reason: '$i: $text');
        }
        expect(tester.takeException(), isNull, reason: '$i');
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets('My gyms on the dashboard, with no gym yet: the ways to get started', (tester) async {
    await show(tester, const Scaffold(body: SingleChildScrollView(child: MyGymsDashboard())), with_: [
      ...overrides(),
      myMembershipsProvider.overrideWith((ref) async => MyMemberships.none),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Get started'), findsOneWidget);
    expect(find.text('Member'), findsNothing, reason: 'an owner is not sent to Find services');
    expect(find.text('Find a place to join'), findsNothing);
    expect(find.text('Make my trainer profile'), findsOneWidget);
    expect(find.text('Register my organisation'), findsNothing, reason: 'they run one already');
    expect(find.text('No active package'), findsNothing, reason: 'no row of zeros before they have anything');
    expect(tester.takeException(), isNull);
  });

  testWidgets('My gym: the gym in full (facilities, trainers) beside their membership there', (tester) async {
    for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
      await show(tester, const MyGymScreen(), size: size, with_: [
        ...overrides(),
        venueProvider.overrideWith((ref, id) async => gym),
        gymVerifiedTrainersProvider.overrideWith((ref, id) async => const <TrainerProfile>[]),
        myMembershipsProvider.overrideWith((ref) async => _mine(member: true)),
      ]);
      await tester.pumpAndSettle();
      expect(find.text(gym.name), findsWidgets);
      for (final label in ['My membership', 'Facilities', 'Trainers']) {
        await tester.scrollUntilVisible(find.text(label), 200, scrollable: find.byType(Scrollable).first);
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets("My services: every service they've joined as a card, the one chosen in full", (tester) async {
    final pool = Venue.fromJson({
      'id': 'p1', 'type': 'swimming', 'name': 'Blue Lane Pool', 'dzongkhag': 'Thimphu',
      'verification_status': 'verified', 'created_at': '2026-11-01T00:00:00Z',
    });
    final both = MyMemberships(gyms: [
      MyGym(venueId: 'g1', venueName: 'Peak Fitness', place: 'Thimphu', planName: 'Gym', startDate: day(-5), endDate: day(24)),
      MyGym(venueId: 'p1', venueName: 'Blue Lane Pool', place: 'Thimphu', planName: 'Monthly swim', startDate: day(-1), endDate: day(28)),
    ], requests: const []);
    for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
      await show(tester, const MyGymScreen(), size: size, with_: [
        ...overrides(),
        venueProvider.overrideWith((ref, id) async => id == 'p1' ? pool : gym),
        venueTypesProvider.overrideWith((ref) async => const [
              VenueType(key: 'gym', moduleKey: 'gym_membership', name: 'Gym', color: 'orange'),
              VenueType(key: 'swimming', moduleKey: 'gym_membership', name: 'Swimming Pool', icon: 'pool', color: 'blue'),
            ]),
        gymVerifiedTrainersProvider.overrideWith((ref, id) async => const <TrainerProfile>[]),
        myMembershipsProvider.overrideWith((ref) async => both),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('My services'), findsWidgets, reason: 'the page');
      expect(find.text("Services you've joined (2)"), findsOneWidget);
      expect(find.text('Gym · Thimphu'), findsOneWidget);
      expect(find.text('Swimming Pool · Thimphu'), findsOneWidget);
      expect(find.text('25 days left · Gym'), findsOneWidget);
      expect(find.text('29 days left · Monthly swim'), findsOneWidget);
      expect(find.text('Blue Lane Pool'), findsOneWidget, reason: 'the first one is shown in full; the pool only as its card');
      await tester.tap(find.text('Blue Lane Pool'));
      await tester.pumpAndSettle();
      expect(find.text('Blue Lane Pool').evaluate().length, greaterThan(1), reason: 'now the pool in full too');
      expect(tester.takeException(), isNull);
    }
  });

  group('their pause and receipts', () {
    final paused = MyMemberships.fromJson({
      'gyms': [
        {
          'venue_id': 'g1', 'venue_name': 'Peak Fitness', 'dzongkhag': 'Thimphu', 'gym_member_id': 'm1',
          'plan_name': 'Gym', 'start_date': isoDate(day(-5)), 'end_date': isoDate(day(39)),
          'pause': {
            'id': 'pz', 'venue_id': 'g1', 'gym_member_id': 'm1', 'start_date': isoDate(day(-2)),
            'end_date': isoDate(day(11)), 'reason': 'Travelling',
          },
          'receipts': [
            {'payment_id': 'pay2', 'receipt_no': 2, 'amount': 1500, 'method': 'mbob', 'status': 'completed',
             'paid_at': '2026-11-18T04:30:00Z', 'plan_name': 'Gym'},
            {'payment_id': 'pay1', 'receipt_no': 1, 'amount': 4500, 'method': 'cash', 'status': 'refunded',
             'paid_at': '2026-10-18T04:30:00Z', 'plan_name': 'Gym'},
          ],
        },
      ],
    });
    final receipt = Receipt.fromJson({
      'payment_id': 'pay2', 'receipt_no': 2, 'paid_at': '2026-11-18T04:30:00Z', 'amount': 1500, 'method': 'mbob',
      'status': 'completed', 'gym_name': 'Peak Fitness', 'member_name': 'Karma Wangmo', 'member_phone': '+97517123456',
    });

    test('read from my_gyms()', () {
      final g = paused.gyms.single;
      expect(g.isPausedOn(day(0)), isTrue);
      expect(g.isPausedOn(day(12)), isFalse);
      expect(g.pause!.reason, 'Travelling');
      expect(g.receipts.map((r) => r.receiptNo), [2, 1]);
      expect(g.receipts.last.isRefunded, isTrue);
      expect(MyMemberships.fromJson({'gyms': [{'venue_id': 'g2', 'venue_name': 'Beta', 'dzongkhag': 'Paro'}]})
          .gyms.single.receipts, isEmpty);
    });

    testWidgets('on the dashboard: paused until when, and why they can\'t check in', (tester) async {
      await show(tester, const Scaffold(body: SingleChildScrollView(child: MyGymsDashboard())), with_: [
        ...overrides(),
        myMembershipsProvider.overrideWith((ref) async => paused),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Membership paused at Peak Fitness'), findsOneWidget);
      expect(find.text('Paused until ${formatDate(day(11))}'), findsOneWidget);
      expect(find.textContaining('you can check in again from ${formatDate(day(12))}'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('on My gym: their receipts, each opening (no WhatsApp to themselves)', (tester) async {
      for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
        await show(tester, const MyGymScreen(), size: size, with_: [
          ...overrides(),
          venueProvider.overrideWith((ref, id) async => gym),
          gymVerifiedTrainersProvider.overrideWith((ref, id) async => const <TrainerProfile>[]),
          myMembershipsProvider.overrideWith((ref) async => paused),
          gymReceiptProvider.overrideWith((ref, id) async => receipt),
        ]);
        await tester.pumpAndSettle();
        final line = find.text('No. 000002 · Gym');
        await tester.scrollUntilVisible(line, 200, scrollable: find.byType(Scrollable).first);
        await Scrollable.ensureVisible(tester.element(line), alignment: 0.5);
        await tester.pumpAndSettle();
        expect(find.text('Receipts'), findsOneWidget);
        expect(find.textContaining('Refunded'), findsOneWidget);
        await tester.tap(line);
        await tester.pumpAndSettle();
        expect(find.text('RECEIPT No. 000002'), findsOneWidget);
        expect(find.text('WhatsApp'), findsNothing);
        expect(find.text('Share'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
      }
    });
  });

  testWidgets('a new account on the dashboard: join, train or run an organisation', (tester) async {
    await show(tester, const Scaffold(body: SingleChildScrollView(child: MyGymsDashboard())), with_: [
      currentUserIdProvider.overrideWithValue('u1'),
      myVenuesProvider.overrideWith((ref) async => const <MyVenue>[]),
      myTrainingProvider.overrideWith((ref) async => const MyTraining()),
      myMembershipsProvider.overrideWith((ref) async => MyMemberships.none),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Find a place to join'), findsOneWidget);
    expect(find.text('Make my trainer profile'), findsOneWidget);
    expect(find.text('Register my organisation'), findsOneWidget);
    expect(find.text('Member'), findsOneWidget, reason: 'not an owner: Find services is theirs');
    expect(tester.takeException(), isNull);
  });

  testWidgets('My gym, with no gym yet: how to join one', (tester) async {
    await show(tester, const MyGymScreen(), with_: [
      ...overrides(venues: const []),
      myMembershipsProvider.overrideWith((ref) async => MyMemberships.none),
    ]);
    await tester.pumpAndSettle();
    expect(find.text("You haven't joined a service yet"), findsOneWidget);
    expect(find.text('Services'), findsWidgets, reason: 'the first step, and the button');
    expect(find.text('Register your services'), findsNothing, reason: 'they run no place');
  });

  testWidgets('My services, for an owner: register the services their place offers, not how to join', (tester) async {
    final saved = <(String, String, Set<String>)>[];
    for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
      saved.clear();
      await show(tester, const MyGymScreen(), size: size, with_: [
        ...overrides(),
        myMembershipsProvider.overrideWith((ref) async => MyMemberships.none),
        serviceCatalogueRepositoryProvider.overrideWithValue(_FakeCatalogue(saved)),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Register your services'), findsOneWidget);
      expect(find.text("You haven't joined a service yet"), findsNothing, reason: 'owners have no Services to join from');
      expect(find.text('${gym.name} offers'), findsOneWidget);
      expect(find.text('Gym & Strength Training'), findsOneWidget, reason: 'what the place offers now');

      // No i: the group; No ii: their place and the ticks.
      await tester.tap(find.text('Choose a group'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fitness & Gyms').last);
      await tester.pumpAndSettle();
      expect(find.text('Services you provide for Fitness & Gyms'), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNWidgets(2));
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Personal Training'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save services'));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(saved, hasLength(1));
      expect((saved.single.$1, saved.single.$2), (gym.id, 'fit'));
      expect(saved.single.$3, {'strength', 'personal'}, reason: 'the one they had, and the one ticked');
      expect(tester.takeException(), isNull);
    }
  });
}

class _FakeCatalogue extends Fake implements ServiceCatalogueRepository {
  _FakeCatalogue(this.saved);
  final List<(String, String, Set<String>)> saved;

  @override
  Future<void> setVenueServices(String venueId, String categoryId, Iterable<String> offeringIds) async =>
      saved.add((venueId, categoryId, offeringIds.toSet()));
}
