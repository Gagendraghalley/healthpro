import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_membership/gym_membership.dart';
import 'package:gym_membership/src/data/joining.dart';
import 'package:gym_membership/src/data/trainers.dart';
import 'package:gym_membership/src/screens/add_trainer_screen.dart';
import 'package:gym_membership/src/screens/check_in_screen.dart';
import 'package:gym_membership/src/screens/gym_trainer_screens.dart';
import 'package:gym_membership/src/screens/my_gyms_screen.dart';
import 'package:gym_membership/src/screens/trainer_screens.dart';
import 'package:gym_membership/src/widgets/trainer_widgets.dart';
import 'package:health_pro_core/health_pro_core.dart';

import 'gym_navigation_test.dart' as nav show gymId, groupBadge, inMenu, inRail, openGroup, openGym, owner, person, showApp;
import 'gym_screens_test.dart' show day, inDialog, overrides, show;

// Trainers: verified by each gym, their week, attendance taken at the desk,
// members choosing them, reviews (the database side:
// tests/database/trainers_test.sql).

const tandin = TrainerProfile(
  userId: 't1',
  name: 'Tandin Wangchuk',
  headline: 'Strength and conditioning coach',
  experienceYears: 6,
  ratingAverage: 4.5,
  ratingCount: 2,
);

GymTrainer gymTrainer({String status = 'verified', String source = 'request', String id = 't1'}) => GymTrainer.fromJson({
      'user_id': id,
      'status': status,
      'source': source,
      'email': 'tandin@x.bt',
      'phone': '+97517100004',
      'message': 'Mornings and evenings',
      'requested_at': '2026-11-10T00:00:00Z',
      'profile': {'user_id': id, 'display_name': 'Tandin Wangchuk', 'headline': 'Strength coach', 'rating_count': 0},
      'certificates': [
        {'id': 'c1', 'title': 'NSCA CSCS', 'issuer': 'NSCA', 'issued_on': '2020-05-01', 'file_url': 'https://x/cscs.pdf'},
      ],
      'slots': [
        {'weekday': 1, 'starts': '11:00', 'ends': '12:00', 'here': true},
        {'weekday': 1, 'starts': '14:00', 'ends': '15:00', 'here': false},
      ],
      'attendance': ['2026-11-14T02:00:00Z', '2026-11-13T02:00:00Z', '2026-11-12T02:00:00Z'],
      'attendance_30_days': 3,
      'members': 4,
    });

class _ArrivalRepo extends Fake implements GymRepository {
  final bool alsoMember;

  _ArrivalRepo({this.alsoMember = false});

  @override
  Future<CheckInOutcome> checkIn(String venueId, MemberRef member, {bool asMember = false}) async => TrainerArrival(
        name: 'Tandin Wangchuk',
        trainerId: 't1',
        slotsToday: const [OpenPeriod(660, 720)],
        alsoMember: alsoMember,
        personToken: member.cardToken,
      );
}

void main() {
  test("a gym's view of a trainer: its times, the others only 'here: false'", () {
    final t = gymTrainer();
    expect(t.slots.where((s) => s.here).single.time, '11 am–12 pm');
    expect(t.slots.where((s) => !s.here).single.venueName, isNull);
    expect(t.attendance30Days, 3);
    expect(slotsText(t.slots), 'Mon 11 am–12 pm, Mon 2–3 pm');
  });

  test("the trainer's own, gym by gym", () {
    final mine = MyTraining.fromJson({
      'profile': {'user_id': 't1', 'display_name': 'Tandin Wangchuk'},
      'certificates': [],
      'gyms': [
        {'venue_id': 'z', 'venue_name': 'Zeta Gym', 'status': 'verified', 'attendance': ['2026-11-14T02:00:00Z'],
         'attendance_30_days': 1, 'members': [{'name': 'Meto Lhamo', 'since': '2026-11-01T00:00:00Z'}]},
        {'venue_id': 'e', 'venue_name': 'Eta Gym', 'status': 'pending'},
      ],
      'reviews': [],
    });
    expect(mine.gyms.first.members.single.name, 'Meto Lhamo');
    expect(mine.gyms.last.status, TrainerStatus.pending);
    expect(MyTraining.fromJson({'profile': null}).profile, isNull);
  });

  testWidgets("Check-in: a trainer's QR code records their arrival, with their times today", (tester) async {
    await show(tester, const CheckInScreen(venueId: 'g1'),
        with_: [...overrides(), gymRepositoryProvider.overrideWithValue(_ArrivalRepo(alsoMember: true))]);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.enterText(find.byType(TextField), 'healthpro:member:0123456789abcdef0123456789abcdef');
    await tester.tap(find.text('Check in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('TRAINER ARRIVED'), findsOneWidget);
    expect(find.text('Tandin Wangchuk'), findsOneWidget);
    expect(find.text('Here today: 11 am–12 pm'), findsOneWidget);
    expect(find.text("They're here to work out: check in as a member"), findsOneWidget, reason: 'a member here too');
  });

  testWidgets('Trainers: one asking (certificates to check), and ours with their week and attendance here', (tester) async {
    for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
      await show(tester, const GymTrainersScreen(venueId: 'g1'), size: size, with_: [
        ...overrides(),
        gymTrainersProvider.overrideWith((ref, id) async => [gymTrainer(status: 'pending', id: 't2'), gymTrainer()]),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Add trainer'), findsOneWidget, reason: 'the gym can add one itself, under the bar');
      expect(find.descendant(of: find.byType(GlassAppBar), matching: find.text('Add trainer')), findsNothing);
      expect(find.byWidgetPredicate((w) => w is PosCategoryTab && w.label == 'Asking to train here' && w.count == 1), findsOneWidget, reason: 'a filter, with how many');
      expect(find.byTooltip('Open'), findsNWidgets(2), reason: 'a table: each row opens from its arrow');
      expect(find.text('Verify'), findsNothing, reason: 'in the details, not the table');
      // The one asking comes first: their certificates to check.
      await tester.ensureVisible(find.byTooltip('Open').first);
      await tester.tap(find.byTooltip('Open').first);
      await tester.pumpAndSettle();
      expect(inDialog(find.textContaining('NSCA CSCS')), findsOneWidget);
      expect(inDialog(find.text('Verify')), findsOneWidget);
      expect(inDialog(find.text("Don't verify")), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      // Ours: their week here and attendance.
      await tester.ensureVisible(find.byTooltip('Open').last);
      await tester.tap(find.byTooltip('Open').last);
      await tester.pumpAndSettle();
      expect(inDialog(find.text('Days attended')), findsOneWidget);
      expect(find.text('2 pm–3 pm · Not available').evaluate().isNotEmpty || find.text('2–3 pm · Not available').evaluate().isNotEmpty,
          isTrue, reason: 'their time at another gym, unnamed');
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets("Trainers: a trainer's three numbers open all that's behind them", (tester) async {
    await show(tester, const GymTrainersScreen(venueId: 'g1'), size: const Size(390, 844), with_: [
      ...overrides(),
      gymTrainersProvider.overrideWith((ref, id) async => [gymTrainer()]),
      gymTrainerMembersProvider.overrideWith((ref, q) async => [
            (gymMemberId: 'm1', name: 'Meto Lhamo', code: 'ABC234', since: DateTime.utc(2026, 11, 1)),
          ]),
    ]);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open'));
    await tester.pumpAndSettle();
    Future<void> open(String number, List<String> shows) async {
      await tester.ensureVisible(inDialog(find.text(number)).first);
      await tester.tap(inDialog(find.text(number)).first);
      await tester.pumpAndSettle();
      expect(find.byType(DetailsDialog), findsOneWidget, reason: number);
      for (final text in shows) {
        expect(find.descendant(of: find.byType(DetailsDialog), matching: find.text(text)), findsWidgets, reason: '$number: $text');
      }
      expect(tester.takeException(), isNull, reason: number);
      await tester.tap(find.byTooltip('Close').last);
      await tester.pumpAndSettle();
      expect(find.byType(DetailsDialog), findsNothing, reason: number);
    }

    await open('Days attended', ['THE LAST 30 DAYS', 'THEIR WEEKLY TIMES', 'Mon 11 am–12 pm', 'EVERY ARRIVAL']);
    await open('Members', ['EVERY MEMBER', 'Meto Lhamo', 'ABC234']);
    await open('Today', ['THIS WEEK', 'Their times today']);
  });

  testWidgets('...one the gym added: so marked, with how to reach them, their times to change and arrival to mark',
      (tester) async {
    await show(tester, const GymTrainersScreen(venueId: 'g1'), size: const Size(1440, 1000), with_: [
      ...overrides(),
      gymTrainersProvider.overrideWith((ref, id) async => [gymTrainer(source: 'gym')]),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('+97517100004'), findsOneWidget, reason: 'their phone in the table');
    await tester.tap(find.byTooltip('Open'));
    await tester.pumpAndSettle();
    expect(inDialog(find.text('Added by the service')), findsOneWidget);
    expect(inDialog(find.text('+97517100004')), findsOneWidget);
    expect(inDialog(find.text('tandin@x.bt')), findsOneWidget);
    expect(inDialog(find.text('Change times')), findsOneWidget);
    expect(inDialog(find.text('Mark arrived')), findsOneWidget);
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    expect(find.text('Make inactive'), findsOneWidget, reason: 'in the details\' menu');
    expect(tester.takeException(), isNull);
  });

  test('a trainer the gym adds: what the database gets', () {
    final json = NewTrainer(
      name: ' Xi Trainer ',
      email: 'xi@x.bt',
      specialties: const ['Yoga'],
      experienceYears: 3,
      certificates: [NewCertificate(title: 'RYT 200', issuer: 'Yoga Alliance', issuedOn: DateTime(2022, 3, 1))],
      slots: const [TrainerSlot(weekday: 2, starts: 420, ends: 540)],
    ).toJson(photoUrl: 'https://x/p.jpg', certificateUrls: const ['https://x/c.jpg']);
    expect(json['display_name'], 'Xi Trainer');
    expect(json['photo_url'], 'https://x/p.jpg');
    expect((json['certificates'] as List).single,
        {'title': 'RYT 200', 'issuer': 'Yoga Alliance', 'issued_on': '2022-03-01', 'file_url': 'https://x/c.jpg'});
    expect((json['slots'] as List).single, {'weekday': 2, 'starts': '07:00', 'ends': '09:00'});
  });

  testWidgets('Add a trainer: all their details, as a registration; name and email are needed', (tester) async {
    for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
      await show(tester, const AddTrainerScreen(venueId: 'g1'), size: size, with_: overrides());
      await tester.pumpAndSettle();
      expect(find.text('Who they are'), findsOneWidget);
      expect(find.text('Full name *'), findsOneWidget);
      expect(find.text('Email *'), findsOneWidget);
      await tester.tap(find.text('Add trainer'));
      await tester.pumpAndSettle();
      expect(find.text('Enter their name'), findsOneWidget, reason: 'nothing saved without them');
      expect(find.text('Email is required'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Certificates'), 300, scrollable: find.byType(Scrollable).first);
      await tester.scrollUntilVisible(find.text('No times set yet.'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.textContaining('Their week at'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  group("On a gym's page, for trainers", () {
    final gym = Venue(
        id: 'g1', type: 'gym', name: 'Peak Fitness', dzongkhag: 'Thimphu', verificationStatus: 'verified', createdAt: DateTime(2026));
    Future<void> showCard(WidgetTester tester, {String? user = 'u1', MyTraining mine = const MyTraining()}) async {
      await show(tester, Scaffold(body: TrainHereCard(gym: gym)), size: const Size(390, 844), with_: [
        ...overrides(userId: user),
        myTrainingProvider.overrideWith((ref) async => mine),
      ]);
      await tester.pumpAndSettle();
    }

    testWidgets('a visitor signs in first', (tester) async {
      await showCard(tester, user: null);
      expect(find.text('Are you a trainer?'), findsOneWidget);
      expect(find.text('Sign in to apply as a trainer'), findsOneWidget);
    });

    testWidgets('someone with no trainer profile makes one on the way', (tester) async {
      await showCard(tester);
      expect(find.text('Apply as a trainer'), findsOneWidget);
    });

    testWidgets('a trainer applies; one who asked waits; one who trains here goes to their page', (tester) async {
      await showCard(tester, mine: const MyTraining(profile: tandin));
      expect(find.text('Apply to train here'), findsOneWidget);
      await showCard(tester, mine: const MyTraining(profile: tandin, gyms: [
        MyTrainerGym(venueId: 'g1', venueName: 'Peak Fitness', place: 'Thimphu', status: TrainerStatus.pending),
      ]));
      expect(find.textContaining('Your application is with Peak Fitness'), findsOneWidget);
      await showCard(tester, mine: const MyTraining(profile: tandin, gyms: [
        MyTrainerGym(venueId: 'g1', venueName: 'Peak Fitness', place: 'Thimphu', status: TrainerStatus.verified),
      ]));
      expect(find.text("You're a trainer here"), findsOneWidget);
      expect(find.text('My times and members'), findsOneWidget);
    });
  });

  testWidgets("a trainer's own page: each gym, its standing, times and attendance", (tester) async {
    final mine = MyTraining(
      profile: tandin,
      gyms: [
        MyTrainerGym(
          venueId: 'z',
          venueName: 'Zeta Gym',
          place: 'Thimphu',
          status: TrainerStatus.verified,
          slots: const [TrainerSlot(weekday: 1, starts: 660, ends: 720)],
          attendance: [DateTime.utc(2026, 11, 14, 2)],
          attendance30Days: 1,
          members: [(name: 'Meto Lhamo', since: DateTime.utc(2026, 11, 1))],
        ),
        const MyTrainerGym(venueId: 'e', venueName: 'Eta Gym', place: 'Paro', status: TrainerStatus.pending),
      ],
    );
    for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
      await show(tester, const TrainerHomeScreen(), size: size,
          with_: [...overrides(), myTrainingProvider.overrideWith((ref) async => mine)]);
      await tester.pumpAndSettle();
      expect(find.text('Tandin Wangchuk'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Eta Gym'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Zeta Gym'), findsOneWidget);
      expect(find.text('Waiting to be checked'), findsOneWidget);
      expect(find.text('Meto Lhamo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    // Each number opens all that's behind it.
    Future<void> open(String number, List<String> shows) async {
      await Scrollable.ensureVisible(tester.element(find.text(number)), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(find.text(number));
      await tester.pumpAndSettle();
      expect(find.byType(DetailsDialog), findsOneWidget, reason: number);
      for (final text in shows) {
        expect(inDialog(find.text(text)), findsWidgets, reason: '$number: $text');
      }
      expect(tester.takeException(), isNull, reason: number);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
    }

    await open('Active services', ['WHERE YOU TRAIN', 'Zeta Gym', 'WAITING FOR THEM TO CHECK', 'Eta Gym']);
    await open('Attendance days', ['THE LAST 30 DAYS', 'EVERY ARRIVAL']);
    await open('Current members', ['EVERY MEMBER', 'Meto Lhamo']);
    await open('Pending requests', ['WAITING', 'Eta Gym']);
  });

  testWidgets("not a trainer yet: they apply from a gym's page", (tester) async {
    await show(tester, const TrainerHomeScreen(),
        with_: [...overrides(), myTrainingProvider.overrideWith((ref) async => const MyTraining())]);
    await tester.pumpAndSettle();
    expect(find.text('No trainer profile yet'), findsOneWidget);
    expect(find.textContaining('apply as a trainer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a trainer\'s public profile, seen from a gym: other gyms only Not available', (tester) async {
    await show(tester, const TrainerPublicScreen(trainerId: 't1', venueId: 'g1'), size: const Size(390, 844), with_: [
      ...overrides(),
      trainerProfileProvider.overrideWith((ref, id) async => tandin),
      trainerCertificatesProvider.overrideWith((ref, id) async => [TrainerCertificate(id: 'c1', title: 'NSCA CSCS', issuedOn: day(-900))]),
      trainerGymsProvider.overrideWith((ref, id) async => [(id: 'g1', name: 'Peak Fitness', place: 'Thimphu')]),
      trainerTimingsProvider.overrideWith((ref, q) async => const [
            TrainerSlot(weekday: 1, starts: 660, ends: 720, venueId: 'g1', venueName: 'Peak Fitness'),
            TrainerSlot(weekday: 1, starts: 840, ends: 900, here: false),
          ]),
      trainerReviewsProvider.overrideWith((ref, id) async => const <TrainerReview>[]),
      canReviewTrainerProvider.overrideWith((ref, id) async => true),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Strength and conditioning coach'), findsOneWidget);
    expect(find.text('NSCA CSCS'), findsOneWidget);
    expect(find.text('Write a review'), findsOneWidget, reason: 'she trained with him');
    await tester.scrollUntilVisible(find.text('2–3 pm · Not available'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('2–3 pm · Not available'), findsOneWidget);
    expect(find.text('11 am–12 pm'), findsOneWidget, reason: 'here, without the gym named again');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a member chooses their trainer', (tester) async {
    final mine = MyMemberships(gyms: [
      MyGym(venueId: 'g1', venueName: 'Peak Fitness', place: 'Thimphu', gymMemberId: 'm1', startDate: day(-5), endDate: day(25)),
    ]);
    await show(tester, const ChooseTrainerScreen(venueId: 'g1'), size: const Size(390, 844), with_: [
      ...overrides(),
      myMembershipsProvider.overrideWith((ref) async => mine),
      gymVerifiedTrainersProvider.overrideWith((ref, id) async => [tandin]),
      trainerTimingsProvider.overrideWith((ref, q) async => const [TrainerSlot(weekday: 3, starts: 360, ends: 480)]),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Tandin Wangchuk'), findsOneWidget);
    expect(find.text('Here: Wed 6–8 am'), findsOneWidget);
    expect(find.text('Choose Tandin'), findsOneWidget);
  });

  testWidgets('the desk: a member with no trainer yet, and one to assign', (tester) async {
    await show(
      tester,
      const Scaffold(body: MemberTrainerPicker(venueId: 'g1', gymMemberId: 'm1', canChange: true)),
      with_: [
        ...overrides(),
        gymVerifiedTrainersProvider.overrideWith((ref, id) async => [tandin]),
        memberTrainerProvider.overrideWith((ref, id) async => null),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.text('No trainer yet'), findsOneWidget);
    await tester.tap(find.text('Assign a trainer'));
    await tester.pumpAndSettle();
    expect(find.text('Tandin Wangchuk'), findsOneWidget);
  });

  testWidgets('the menu: Trainers for the owner, with those waiting; Trainer profile under Me for a trainer', (tester) async {
    await nav.showApp(tester, const Size(1440, 1000), [
      ...nav.person(gyms: nav.owner),
      gymTrainersProvider.overrideWith((ref, id) async => [gymTrainer(status: 'pending')]),
      myTrainingProvider.overrideWith((ref) async => const MyTraining(profile: tandin, joinedPublicly: true)),
    ], at: '/gyms/${nav.gymId}/manage');
    await nav.openGym(tester);
    // Closed, its group counts those waiting; open, the page does.
    expect(nav.groupBadge('Team & settings', 1), findsOneWidget);
    await nav.openGroup(tester, 'Team & settings');
    expect(nav.groupBadge('Team', 1), findsOneWidget, reason: 'Trainers is a tab of Team');
    expect(nav.groupBadge('Team & settings', 1), findsNothing);
    // A trainer's own page is under Home, with their other pages.
    await tester.tap(nav.inRail('Home'));
    await tester.pumpAndSettle();
    expect(nav.inMenu('Trainer profile'), findsOneWidget);
  });

  testWidgets('the menu: no trainer page for someone without a trainer profile', (tester) async {
    await nav.showApp(tester, const Size(1440, 1000), [
      ...nav.person(gyms: nav.owner),
      gymTrainersProvider.overrideWith((ref, id) async => const <GymTrainer>[]),
      myTrainingProvider.overrideWith((ref) async => const MyTraining()),
    ], at: '/gyms/${nav.gymId}/manage');
    await tester.tap(nav.inRail('Home'));
    await tester.pumpAndSettle();
    expect(nav.inMenu('My services'), findsOneWidget, reason: 'Home is open');
    expect(nav.inMenu('Trainer profile'), findsNothing);
    expect(nav.inMenu('My training'), findsNothing);
  });
}
