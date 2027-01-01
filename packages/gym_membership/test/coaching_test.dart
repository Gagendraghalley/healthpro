import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gym_membership/src/data/classes.dart';
import 'package:gym_membership/src/data/coaching.dart';
import 'package:gym_membership/src/data/nutrition.dart';
import 'package:gym_membership/src/gym_routes.dart';
import 'package:gym_membership/src/screens/classes_screen.dart';
import 'package:gym_membership/src/screens/trainer_members_screen.dart';
import 'package:gym_membership/src/widgets/class_widgets.dart';
import 'package:gym_membership/src/widgets/coaching_widgets.dart';
import 'package:health_pro_core/health_pro_core.dart';

import 'gym_screens_test.dart' show day, inDialog, overrides, show;

// Body progress, workout and diet plans, and group classes (the database
// side: tests/database/coaching_test.sql).

BodyMeasurement measured(String id, int daysAgo, {double? weight, double? height, double? fat, double? waist, String? by}) =>
    BodyMeasurement(
      id: id,
      gymMemberId: 'm1',
      measuredOn: day(-daysAgo),
      weightKg: weight,
      heightCm: height,
      bodyFatPct: fat,
      waistCm: waist,
      recordedBy: by,
      recordedByName: by == null ? null : 'Tashi Trainer',
      createdAt: DateTime.utc(2026, 1, 1),
    );

GymClass yoga({int? weekday, int hour = 7, int capacity = 2, bool active = true}) => GymClass(
      id: 'yoga',
      venueId: 'g1',
      name: 'Yoga',
      trainerName: 'Tashi',
      weekday: weekday ?? day(1).weekday,
      hour: hour,
      minute: 0,
      durationMinutes: 60,
      capacity: capacity,
      isActive: active,
    );

Future<void> pump(WidgetTester tester, Widget child, List<Override> with_) async {
  tester.view.physicalSize = const Size(1200, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: with_,
    child: MaterialApp(theme: AppTheme.light, home: Scaffold(body: SingleChildScrollView(child: child))),
  ));
  await tester.pumpAndSettle();
}

void main() {
  group('progress', () {
    test('weight now, the change since the first, and BMI from the latest height', () {
      final s = ProgressSummary.of([
        measured('c', 0, weight: 68.5),
        measured('b', 10, height: 172),
        measured('a', 30, weight: 71),
      ]);
      expect(s.weightNow, 68.5);
      expect(s.change, -2.5);
      expect(s.firstOn, day(-30));
      expect(s.bmi!.toStringAsFixed(1), '23.2');
      // The WHO's bands for Asian people: overweight from 23, obese from 27.5.
      expect(bmiBand(s.bmi!), 'Overweight');
      expect(bmiBand(17), 'Underweight');
      expect(bmiBand(22.9), 'Healthy weight');
      expect(bmiBand(27.4), 'Overweight');
      expect(bmiBand(27.5), 'Obese');
      expect(ProgressSummary.of([measured('a', 0, weight: 70)]).change, isNull, reason: 'one weighing: no change yet');
    });

    test('fat and lean mass, waist to height, and the pace of the weight', () {
      final s = ProgressSummary.of([
        measured('c', 0, weight: 68, fat: 20, waist: 80),
        measured('b', 14, weight: 69),
        measured('a', 28, weight: 70, height: 170, fat: 24),
      ]);
      expect(s.bodyFatPct, 20);
      expect(s.fatKg, closeTo(13.6, 0.001));
      expect(s.leanKg, closeTo(54.4, 0.001));
      expect(s.fatChange, closeTo(-3.2, 0.001));
      expect(s.leanChange, closeTo(1.2, 0.001));
      expect(s.waistToHeight!.toStringAsFixed(2), '0.47');
      expect(s.waistBand, WaistBand.healthy);
      expect(s.pacePerWeek, closeTo(-0.5, 0.001));
      expect(s.paceWeeks, 4);
      expect(s.trends.keys, [BodyMeasure.weight, BodyMeasure.bodyFat], reason: 'a line for any measure taken twice');
      final readings = progressReadings(s, today: day(0));
      expect(readings.map((r) => r.text), [
        'Losing 0.5 kg a week over 4 weeks: a steady pace.',
        '3.2 kg less fat and 1.2 kg more lean mass since ${formatShortDate(day(-28))}.',
      ]);
      expect(readings.map((r) => r.tone), [ReadingTone.good, ReadingTone.good]);
    });

    test('a body fat that can\'t be right is flagged, not split into fat and lean', () {
      final s = ProgressSummary.of([measured('b', 0, weight: 50, height: 170, fat: 60), measured('a', 20, weight: 51, fat: 15)]);
      expect(s.fatKg, isNull);
      expect(s.fatChange, isNull);
      expect(s.unlikely?.id, 'b');
      final check = progressReadings(s, today: day(0)).first;
      expect(check.tone, ReadingTone.alert);
      expect(check.text, 'Body fat 60% at 50 kg isn\'t likely. Check the ${formatShortDate(day(0))} measurement.');
    });

    test('losing weight while underweight, and a measurement due', () {
      final s = ProgressSummary.of([measured('b', 40, weight: 48), measured('a', 61, weight: 50, height: 170)]);
      expect(s.bmiBand, BmiBand.under);
      final readings = progressReadings(s, today: day(0));
      expect(readings.map((r) => r.text), [
        'Losing 0.7 kg a week over 3 weeks while underweight.',
        'Last measured 40 days ago. Time for a new measurement.',
      ]);
      expect(readings.first.tone, ReadingTone.alert);
      expect(progressReadings(s, today: day(0), self: true).last.text, 'Last logged 40 days ago. Time to log your weight.');
      expect(ProgressSummary.of([measured('b', 0, weight: 48), measured('a', 10, weight: 50)]).pacePerWeek, isNull,
          reason: 'under 2 weeks is too short for a pace');
    });

    test('numbers that can\'t all be right are caught before saving', () {
      // 60% body fat at 50 kg and 170 cm leaves 20 kg for bones, muscle and organs.
      expect(measurementWarnings(measured('', 0, weight: 50, height: 170, fat: 60), const []),
          ['Body fat 60% at 50 kg leaves 20 kg of lean mass, which isn\'t likely. Check the body fat.']);
      expect(measurementWarnings(measured('', 0, weight: 50, height: 260), const []),
          ['BMI 7.4 isn\'t likely. Check the weight and height.']);

      final before = [measured('a', 7, weight: 70, height: 172, fat: 22, waist: 84)];
      final week = formatShortDate(day(-7));
      expect(measurementWarnings(measured('', 0, weight: 71, fat: 23), before), isEmpty, reason: 'the height carries over');
      expect(measurementWarnings(measured('', 0, weight: 77, height: 182, fat: 30, waist: 84), before), [
        'Weight: 7 kg more than on $week (70 kg).',
        'Height: 10 cm more than on $week (172 cm).',
        'Body fat: 8 points more than on $week (22%).',
      ]);
      expect(measurementWarnings(measured('a', 7, weight: 90), before), isEmpty, reason: 'a changed measurement leaves itself out');
    });

    test('a measurement in words, and as the database takes it', () {
      final m = measured('a', 0, weight: 70, height: 172.5, waist: 80);
      expect(m.others, 'Height 172.5 cm · Waist 80 cm');
      expect(m.toJson()['weight_kg'], 70);
      expect(m.toJson()['chest_cm'], isNull);
      expect(kgText(70.25), '70.3 kg');
    });

    testWidgets('the member sees their progress and logs their weight; changes only their own', (tester) async {
      await pump(tester, const MemberProgress(gymMemberId: 'm1', self: true), [
        myProfileProvider.overrideWith((ref) async => Profile.fromJson({'id': 'me', 'full_name': 'Mindu Dema'})),
        memberMeasurementsProvider.overrideWith((ref, id) async => [
              measured('c', 0, weight: 68.5, by: 'me'),
              measured('b', 10, height: 172, by: 'trainer'),
              measured('a', 30, weight: 71, by: 'trainer'),
            ]),
      ]);
      expect(find.text('68.5 kg'), findsWidgets);
      expect(find.text('−2.5 kg'), findsOneWidget);
      expect(find.text('Overweight'), findsOneWidget);
      expect(find.text('Losing 0.6 kg a week over 4 weeks: a steady pace.'), findsOneWidget);
      expect(find.text('Log my weight'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget, reason: 'only their own can be changed');
      expect(tester.takeException(), isNull);
    });

    testWidgets('fat and lean mass, a line for each measure, and a check before saving odd numbers', (tester) async {
      await pump(tester, const MemberProgress(gymMemberId: 'm1', coach: true), [
        memberMeasurementsProvider.overrideWith((ref, id) async => [
              measured('b', 0, weight: 68, fat: 20, waist: 80),
              measured('a', 28, weight: 70, height: 170, fat: 24, waist: 84),
            ]),
      ]);
      expect(find.text('13.6 kg fat · 54.4 kg lean'), findsOneWidget);
      expect(find.text('Waist to height'), findsOneWidget);
      expect(find.text('Weight since ${formatShortDate(day(-28))}: 70 kg → 68 kg'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Waist'));
      await tester.pumpAndSettle();
      expect(find.text('Waist since ${formatShortDate(day(-28))}: 84 cm → 80 cm'), findsOneWidget);

      await tester.tap(find.text('Add measurement'));
      await tester.pumpAndSettle();
      expect(inDialog(find.text('Blank keeps 170 cm')), findsOneWidget);
      await tester.enterText(inDialog(find.widgetWithText(TextFormField, 'Weight')), '50');
      await tester.enterText(inDialog(find.widgetWithText(TextFormField, 'Body fat')), '60');
      await tester.tap(inDialog(find.text('Save')));
      await tester.pumpAndSettle();
      expect(inDialog(find.text('Check these before saving')), findsOneWidget);
      expect(inDialog(find.text('Save anyway')), findsOneWidget);
      await tester.enterText(inDialog(find.widgetWithText(TextFormField, 'Body fat')), '18');
      await tester.pump();
      expect(inDialog(find.text('Check these before saving')), findsNothing, reason: 'a changed number is checked again');
      expect(tester.takeException(), isNull);
    });
  });

  group('plans', () {
    final plans = [
      MemberPlan(
          id: 'p1',
          gymMemberId: 'm1',
          kind: PlanKind.workout,
          title: 'Strength, 3 days',
          content: 'Day 1: squats 4 x 8',
          authorName: 'Tashi',
          updatedAt: DateTime.utc(2026, 11, 10)),
      MemberPlan(
          id: 'p2',
          gymMemberId: 'm1',
          kind: PlanKind.diet,
          title: 'Old diet',
          content: 'Rice',
          isActive: false,
          updatedAt: DateTime.utc(2026, 10, 1)),
    ];

    testWidgets('the member reads theirs; earlier ones folded away', (tester) async {
      await pump(tester, const MemberPlans(gymMemberId: 'm1'), [memberPlansProvider.overrideWith((ref, id) async => plans)]);
      expect(find.text('Strength, 3 days'), findsOneWidget);
      expect(find.text('Earlier plans (1)'), findsOneWidget);
      expect(find.text('Give a plan'), findsNothing);
      await tester.tap(find.text('Strength, 3 days'));
      await tester.pumpAndSettle();
      expect(find.text('Day 1'), findsOneWidget, reason: 'the day as a badge');
      expect(find.text('squats 4 x 8'), findsOneWidget);
      expect(find.text('Change'), findsNothing, reason: 'members don\'t change plans');
    });

    testWidgets('their trainer gives and changes them', (tester) async {
      await pump(tester, const MemberPlans(gymMemberId: 'm1', coach: true), [memberPlansProvider.overrideWith((ref, id) async => plans)]);
      expect(find.text('Give a plan'), findsOneWidget);
      await tester.tap(find.text('Strength, 3 days'));
      await tester.pumpAndSettle();
      expect(find.text('Change'), findsOneWidget);
      expect(find.text('Put away'), findsOneWidget);
    });

    testWidgets('G gives a plan; the member has no such key', (tester) async {
      final cap = find.byWidgetPredicate((w) => w is Keycaps && w.keys == 'G');
      final with_ = [memberPlansProvider.overrideWith((ref, id) async => plans)];
      Future<void> press() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.keyG, character: 'g');
        await tester.pumpAndSettle();
      }

      await pump(tester, const MemberPlans(gymMemberId: 'm1'), with_);
      expect(cap, findsNothing);
      await press();
      expect(find.text('New plan'), findsNothing);

      await pump(tester, const MemberPlans(gymMemberId: 'm1', coach: true), with_);
      expect(cap, findsOneWidget);
      await press();
      expect(find.text('New plan'), findsOneWidget);
      await press();
      expect(find.text('New plan'), findsOneWidget, reason: 'once: its window is open');
      expect(tester.takeException(), isNull);
    });

    testWidgets('H changes and V removes the plan opened last', (tester) async {
      Finder cap(String key) => find.byWidgetPredicate((w) => w is Keycaps && w.keys == key);
      Future<void> press(LogicalKeyboardKey key, String character) async {
        await tester.sendKeyEvent(key, character: character);
        await tester.pumpAndSettle();
      }

      Future<void> tap(String text) async {
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      Future<void> removes(String title) async {
        await press(LogicalKeyboardKey.keyV, 'v');
        expect(find.text('Remove "$title"?'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(AppDialog), findsNothing);
      }

      await pump(tester, const MemberPlans(gymMemberId: 'm1', coach: true), [memberPlansProvider.overrideWith((ref, id) async => plans)]);
      await press(LogicalKeyboardKey.keyH, 'h');
      await press(LogicalKeyboardKey.keyV, 'v');
      expect(find.byType(AppDialog), findsNothing, reason: 'no plan is open');

      await tap('Strength, 3 days');
      await removes('Strength, 3 days');
      await tap('Earlier plans (1)');
      await tap('Old diet');
      expect(cap('H'), findsOneWidget, reason: 'two open, one with the keys');
      expect(cap('V'), findsOneWidget);
      await removes('Old diet');
      await tap('Earlier plans (1)');
      await removes('Strength, 3 days');

      await press(LogicalKeyboardKey.keyH, 'h');
      expect(find.descendant(of: find.byType(AppDialog), matching: find.text('Strength, 3 days')), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('A puts the open plan away, and uses an earlier one again', (tester) async {
      final repo = _PlansRepo();
      Future<void> press() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.keyA, character: 'a');
        await tester.pumpAndSettle();
      }

      Future<void> tap(String text) async {
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      await pump(tester, const MemberPlans(gymMemberId: 'm1', coach: true), [
        memberPlansProvider.overrideWith((ref, id) async => plans),
        gymCoachingRepositoryProvider.overrideWithValue(repo),
      ]);
      await press();
      expect(repo.saved, isEmpty, reason: 'no plan is open');
      await tap('Strength, 3 days');
      await press();
      expect(repo.saved, [('p1', false)]);
      await tap('Earlier plans (1)');
      await tap('Old diet');
      await press();
      expect(repo.saved, [('p1', false), ('p2', true)]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('on the trainer\'s page the keys work from the top, before scrolling to their buttons', (tester) async {
      await show(tester, const TrainerMemberScreen(gymMemberId: 'm1'), size: const Size(1200, 420), with_: [
        ...overrides(),
        trainerMembersProvider.overrideWith((ref) async => [
              TrainerMember(gymMemberId: 'm1', venueId: 'g1', venueName: 'Peak Fitness', fullName: 'Mindu Dema', code: 'ABC234', phone: '+97517700001', since: DateTime.utc(2026, 11, 1)),
            ]),
        memberMeasurementsProvider.overrideWith((ref, id) async => [for (var i = 0; i < 6; i++) measured('$i', i * 10, weight: 70, height: 172)]),
        memberPlansProvider.overrideWith((ref, id) async => plans),
        memberGoalProvider.overrideWith((ref, id) async => null),
      ]);
      await tester.pumpAndSettle();
      final opened = <String>[];
      const links = MethodChannel('plugins.flutter.io/url_launcher');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(links, (call) async {
        if (call.method == 'launch') opened.add((call.arguments as Map)['url'] as String);
        return true;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(links, null));
      Future<void> press(LogicalKeyboardKey key, String character) async {
        await tester.sendKeyEvent(key, character: character);
        await tester.pumpAndSettle();
      }

      await press(LogicalKeyboardKey.keyC, 'c');
      await press(LogicalKeyboardKey.keyW, 'w');
      expect(opened, ['tel:+97517700001', 'https://wa.me/97517700001']);
      expect(find.text('Give a plan').hitTestable(), findsNothing, reason: 'below the window');
      for (final (key, character, title) in [
        (LogicalKeyboardKey.keyM, 'm', 'New measurement'),
        (LogicalKeyboardKey.keyT, 't', 'Set a goal'),
        (LogicalKeyboardKey.keyG, 'g', 'New plan'),
      ]) {
        await press(key, character);
        expect(find.descendant(of: find.byType(AppDialog), matching: find.text(title)), findsOneWidget, reason: character);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(AppDialog), findsNothing, reason: character);
      }
    });

    testWidgets('M and T are their coach\'s, and T changes a goal already set; the member has no such keys', (tester) async {
      final with_ = [
        memberMeasurementsProvider.overrideWith((ref, id) async => [measured('1', 1, weight: 70, height: 172)]),
        memberPlansProvider.overrideWith((ref, id) async => plans),
        memberGoalProvider.overrideWith((ref, id) async => const MemberGoal(gymMemberId: 'm1', goal: GoalKind.loseFat)),
      ];
      Future<void> press(LogicalKeyboardKey key, String character) async {
        await tester.sendKeyEvent(key, character: character);
        await tester.pumpAndSettle();
      }

      await pump(tester, const MemberProgress(gymMemberId: 'm1', self: true), with_);
      await press(LogicalKeyboardKey.keyM, 'm');
      await press(LogicalKeyboardKey.keyT, 't');
      expect(find.byType(AppDialog), findsNothing);

      await pump(tester, const MemberProgress(gymMemberId: 'm1', coach: true), with_);
      await press(LogicalKeyboardKey.keyT, 't');
      expect(find.descendant(of: find.byType(AppDialog), matching: find.text('Goal')), findsWidgets);
    });

    testWidgets('1 to 9 open the members shown, with Shift for the second gym', (tester) async {
      tester.view.physicalSize = const Size(1200, 420);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      TrainerMember of(String gym, int n) => TrainerMember(
          gymMemberId: '$gym$n', venueId: gym, venueName: 'Gym $gym', fullName: 'Member $gym$n', code: 'ABC234', phone: '+97517700001', since: DateTime.utc(2026, 11, 1));
      await tester.pumpWidget(ProviderScope(
        overrides: [
          ...overrides(),
          trainerMembersProvider.overrideWith((ref) async => [for (var n = 1; n <= 12; n++) of('a', n), of('b', 1), of('b', 2), of('c', 1)]),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light,
          routerConfig: GoRouter(routes: [
            GoRoute(path: '/', builder: (_, __) => const TrainerMembersScreen()),
            GoRoute(path: GymRoutes.trainerMember, builder: (_, s) => Scaffold(body: Text('Opened ${s.pathParameters['memberId']}'))),
          ]),
        ),
      ));
      await tester.pumpAndSettle();
      Finder cap(String keys) => find.byWidgetPredicate((w) => w is Keycaps && w.keys == keys, skipOffstage: false);
      for (final keys in ['1', '9', 'Shift 1', 'Shift 2']) {
        expect(cap(keys), findsOneWidget, reason: keys);
      }
      expect(cap('Shift 3'), findsNothing);

      Future<void> opens(String id) async {
        await tester.pumpAndSettle();
        expect(find.text('Opened $id'), findsOneWidget);
        // Open over the list, whose keys wait.
        await tester.sendKeyEvent(LogicalKeyboardKey.digit1, character: '1');
        await tester.pumpAndSettle();
        expect(find.text('Opened $id'), findsOneWidget);
        tester.state<NavigatorState>(find.byType(Navigator).last).pop();
        await tester.pumpAndSettle();
        expect(find.text('Opened $id'), findsNothing);
      }

      await tester.sendKeyEvent(LogicalKeyboardKey.digit2, character: '2');
      await opens('a2');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2, character: '@');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await opens('b2');

      // / goes to the search: digits are typed there, and Esc gives the keys back, to those found.
      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '/');
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isTrue);
      await tester.enterText(find.byType(TextField), 'member B');
      await tester.pumpAndSettle();
      expect(find.text('Member a1'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2, character: '2');
      await tester.pumpAndSettle();
      expect(find.text('Opened b2'), findsNothing, reason: 'typing');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2, character: '2');
      await opens('b2');

      await tester.enterText(find.byType(TextField), '17 70 00 01');
      await tester.pumpAndSettle();
      expect(find.text('Member a1'), findsOneWidget, reason: 'by phone, spaced or not');
      await tester.enterText(find.byType(TextField), 'nobody');
      await tester.pumpAndSettle();
      expect(find.text('No member found'), findsOneWidget);
      await tester.ensureVisible(find.text('Clear the search'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear the search'));
      await tester.pumpAndSettle();
      expect(find.text('Member a1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a trainer\'s members, gym by gym', (tester) async {
      await show(tester, const TrainerMembersScreen(), with_: [
        trainerMembersProvider.overrideWith((ref) async => [
              TrainerMember(
                gymMemberId: 'm1',
                venueId: 'g1',
                venueName: 'Peak Fitness',
                fullName: 'Mindu Dema',
                code: 'ABC234',
                phone: '+97517700001',
                since: DateTime.utc(2026, 11, 1),
                paidUntil: day(20),
                latestWeight: 69.5,
                activePlans: 1,
              ),
            ]),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Peak Fitness'), findsOneWidget);
      expect(find.text('Mindu Dema'), findsOneWidget);
      expect(find.textContaining('69.5 kg · 1 plan'), findsOneWidget);
    });
  });

  group('classes', () {
    test('times, and when a class runs', () {
      expect(clockTime(0, 5), '12:05 AM');
      expect(clockTime(12, 0), '12:00 PM');
      expect(clockTime(18, 30), '6:30 PM');
      expect(yoga().span, '7:00 AM to 8:00 AM');
    });

    test('the week\'s sessions, in time order, with places and the member\'s booking', () {
      final today = DateTime(2026, 11, 16); // a Monday
      final classes = [
        yoga(weekday: 2, hour: 18),
        const GymClass(id: 'hiit', venueId: 'g1', name: 'HIIT', weekday: 2, hour: 6, minute: 30, capacity: 1),
        const GymClass(id: 'off', venueId: 'g1', name: 'Old', weekday: 2, hour: 9, minute: 0, capacity: 5, isActive: false),
      ];
      final sessions = sessionsFrom(classes, [
        ClassPlaces(classId: 'hiit', date: DateTime(2026, 11, 17), booked: 1),
        ClassPlaces(classId: 'yoga', date: DateTime(2026, 11, 17), booked: 1, myBookingId: 'b1'),
      ], today);
      expect([for (final s in sessions) '${s.gymClass.id} ${s.date.day}'], ['hiit 17', 'yoga 17']);
      expect(sessions.first.isFull, isTrue);
      expect(sessions.last.left, 1);
      expect(sessions.last.myBookingId, 'b1');
      expect(sessions.last.startedBy(DateTime(2026, 11, 17, 18, 0)), isTrue);
      expect(sessions.last.startedBy(DateTime(2026, 11, 17, 17, 59)), isFalse);
    });

    testWidgets('on My gym: book, cancel, full', (tester) async {
      await pump(tester, const MyClassesCard(venueId: 'g1'), [
        gymClassesProvider.overrideWith((ref, id) async => [
              yoga(),
              GymClass(id: 'hiit', venueId: 'g1', name: 'HIIT', weekday: day(1).weekday, hour: 9, minute: 0, capacity: 1),
              GymClass(id: 'zumba', venueId: 'g1', name: 'Zumba', weekday: day(2).weekday, hour: 18, minute: 0, capacity: 10),
            ]),
        gymClassPlacesProvider.overrideWith((ref, id) async => [
              ClassPlaces(classId: 'yoga', date: day(1), booked: 1, myBookingId: 'b1'),
              ClassPlaces(classId: 'hiit', date: day(1), booked: 1),
            ]),
      ]);
      expect(find.text('Tomorrow'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget, reason: 'their own booking');
      expect(find.text('Full'), findsOneWidget);
      expect(find.text('Book'), findsOneWidget);
      expect(find.textContaining('1 of 2 places left'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('the desk\'s list: a member of the gym, or a non-member on Health Pro', () {
      final member = ClassBooking.fromJson({
        'id': 'b1', 'class_id': 'yoga', 'class_date': '2026-11-21', 'gym_member_id': 'm1', 'user_id': null,
        'full_name': 'Mindu Dema', 'member_code': 'ABC234', 'phone': '+97517700001', 'email': null,
        'is_member': true, 'booked_by_desk': true,
      });
      final nonMember = ClassBooking.fromJson({
        'id': 'b2', 'class_id': 'yoga', 'class_date': '2026-11-21', 'gym_member_id': null, 'user_id': 'u1',
        'full_name': 'Xo Out', 'member_code': null, 'phone': null, 'email': 'xo@x.bt',
        'is_member': false, 'booked_by_desk': false,
      });
      expect((member.memberName, member.memberCode, member.gymMemberId, member.isNonMember, member.bookedByDesk),
          ('Mindu Dema', 'ABC234', 'm1', false, true));
      expect((nonMember.memberName, nonMember.userId, nonMember.isNonMember, nonMember.contact), ('Xo Out', 'u1', true, 'xo@x.bt'));
      expect(member.contact, '+97517700001');
    });

    test('a class is open to everyone unless the gym says not, and the editor sends it', () {
      final base = {'id': 'y', 'venue_id': 'g1', 'name': 'Yoga', 'weekday': 1, 'starts_at': '07:00:00', 'duration_minutes': 60, 'capacity': 5};
      expect(GymClass.fromJson(base).openToAll, isTrue);
      expect(GymClass.fromJson({...base, 'open_to_all': false}).openToAll, isFalse);
      expect(classDetails(name: 'Yoga', weekday: 1, hour: 7, minute: 0, durationMinutes: 60, capacity: 5, openToAll: false)['open_to_all'],
          isFalse);
    });

    testWidgets('on the gym\'s page: anyone books an open class; members-only ones say so', (tester) async {
      await pump(tester, const ClassWeek(venueId: 'g1', signedIn: false, member: false, explain: true), [
        gymClassesProvider.overrideWith((ref, id) async => [
              yoga(),
              GymClass(
                  id: 'hiit', venueId: 'g1', name: 'HIIT', weekday: day(1).weekday, hour: 9, minute: 0, capacity: 5, openToAll: false),
            ]),
        gymClassPlacesProvider.overrideWith((ref, id) async => const []),
      ]);
      expect(find.text('Book'), findsOneWidget, reason: 'the open class');
      expect(find.text('Members only'), findsOneWidget);
      expect(find.textContaining('members only'), findsOneWidget, reason: 'in the members-only class\'s line');
      expect(find.textContaining('Anyone with a Health Pro account can book'), findsOneWidget);
      expect(find.textContaining('Sign in or create a free account'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('on the gym\'s page: places left fill the bar; a full class can\'t be booked', (tester) async {
      await pump(tester, const ClassWeek(venueId: 'g1', signedIn: false, member: false, explain: true), [
        gymClassesProvider.overrideWith((ref, id) async => [
              yoga(capacity: 6),
              GymClass(id: 'hiit', venueId: 'g1', name: 'HIIT', weekday: day(2).weekday, hour: 9, minute: 0, capacity: 2),
            ]),
        gymClassPlacesProvider.overrideWith((ref, id) async => [
              ClassPlaces(classId: 'yoga', date: day(1), booked: 3),
              ClassPlaces(classId: 'hiit', date: day(2), booked: 2),
            ]),
      ]);
      expect(find.textContaining('3 of 6 places left'), findsOneWidget);
      expect(find.text('No places left'), findsOneWidget);
      expect(find.text('Full'), findsOneWidget);
      expect(find.text('Book'), findsOneWidget, reason: 'only the class with places');
      final fill = find.descendant(of: find.byType(FractionallySizedBox), matching: find.byType(DecoratedBox));
      expect(tester.getSize(fill.first), const Size(28, 4), reason: 'half of the 56px bar, and visible');
      expect(tester.takeException(), isNull);
    });

    testWidgets('on the gym\'s page: a class that filled since it loaded says so on Book', (tester) async {
      var calls = 0;
      await pump(tester, const ClassWeek(venueId: 'g1', signedIn: false, member: false, explain: true), [
        gymClassesProvider.overrideWith((ref, id) async => [yoga(capacity: 2)]),
        gymClassPlacesProvider.overrideWith((ref, id) async => [ClassPlaces(classId: 'yoga', date: day(1), booked: calls++ == 0 ? 1 : 2)]),
      ]);
      expect(find.textContaining('1 of 2 places left'), findsOneWidget);
      await tester.tap(find.text('Book'));
      await tester.pumpAndSettle();
      expect(find.textContaining('is full now'), findsOneWidget, reason: 'not sent to sign in');
      expect(find.text('Full'), findsOneWidget);
      expect(find.text('Book'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    test('My dashboard: a booked class, and when it ends', () {
      final b = MyClassBooking.fromJson({
        'id': 'b1', 'class_id': 'yoga', 'venue_id': 'g1', 'venue_name': 'Coach Gym', 'class_date': '2026-11-21',
        'name': 'Yoga', 'trainer_name': null, 'starts_at': '07:00:00', 'duration_minutes': 45,
      });
      expect((b.name, b.venueName, b.time), ('Yoga', 'Coach Gym', '7:00 AM'));
      expect(b.endsAt, DateTime(2026, 11, 21, 7, 45));
      expect(MyClassBookingsList.ahead([b], DateTime(2026, 11, 21, 7, 44)), [b]);
      expect(MyClassBookingsList.ahead([b], DateTime(2026, 11, 21, 7, 45)), isEmpty, reason: 'over: off the list');
    });

    testWidgets('My dashboard: the classes booked at any gym, each with Cancel', (tester) async {
      MyClassBooking booked(String id, String gym, int inDays) => MyClassBooking(
          id: id, classId: id, venueId: gym, venueName: gym == 'g1' ? 'Coach Gym' : 'Paro Fitness', date: day(inDays),
          name: id == 'b1' ? 'Yoga' : 'Zumba', hour: 18, minute: 0);
      await pump(tester, MyClassBookingsList(bookings: [booked('b1', 'g1', 1), booked('b2', 'g2', 2)]), const []);
      expect(find.text('Tomorrow'), findsOneWidget);
      expect(find.text('Yoga'), findsOneWidget);
      expect(find.textContaining('Paro Fitness'), findsOneWidget);
      expect(find.text('Cancel'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a gym without classes shows nothing on My gym', (tester) async {
      await pump(tester, const MyClassesCard(venueId: 'g1'), [gymClassesProvider.overrideWith((ref, id) async => const [])]);
      expect(find.text('Classes'), findsNothing);
    });

    test('a date changed on its own runs at its own time, in order; a cancelled one says so', () {
      final classes = [
        yoga(hour: 7),
        GymClass(id: 'hiit', venueId: 'g1', name: 'HIIT', weekday: day(1).weekday, hour: 9, minute: 0, capacity: 5),
      ];
      final moved = ClassDay(classId: 'yoga', date: day(1), hour: 10, minute: 0, durationMinutes: 45, trainerName: 'Kinley', capacity: 4);
      final sessions = sessionsFrom(classes, const [], day(0), days: 2, changes: [moved]);
      expect(sessions.map((s) => s.gymClass.name), ['HIIT', 'Yoga'], reason: 'Yoga runs after HIIT that day');
      final y = sessions.last;
      expect((y.gymClass.span, y.gymClass.trainerName, y.gymClass.capacity, y.changed, y.cancelled),
          ('10:00 AM to 10:45 AM', 'Kinley', 4, true, false));
      expect(classes.first.time, '7:00 AM', reason: 'the timetable keeps its own');

      final off = ClassDay(classId: 'hiit', date: day(1), hour: 9, minute: 0, capacity: 5, isCancelled: true, note: 'Public holiday.');
      expect(sessionsFrom(classes, const [], day(0), days: 2, changes: [off]).firstWhere((s) => s.gymClass.id == 'hiit').cancelled, isTrue);
      expect(ClassDay.fromJson({
        'class_id': 'hiit', 'class_date': '2026-11-28', 'starts_at': '09:00:00', 'duration_minutes': 45, 'trainer_name': null,
        'capacity': 5, 'is_cancelled': true, 'note': 'Public holiday.',
      }).note, 'Public holiday.');
      expect(classDayDetails(cancel: true, note: ' Public holiday. '), {'is_cancelled': true, 'note': 'Public holiday.'});
      expect(classDayDetails(hour: 9, minute: 5, durationMinutes: 45, trainerName: ' ', capacity: 4, note: ''),
          {'starts_at': '09:05', 'duration_minutes': 45, 'trainer_name': null, 'capacity': 4, 'is_cancelled': false, 'note': null});
    });

    testWidgets('on the gym\'s page: a cancelled date can\'t be booked; a changed one shows its own time', (tester) async {
      await pump(tester, const ClassWeek(venueId: 'g1', signedIn: true, member: true), [
        gymClassesProvider.overrideWith((ref, id) async => [
              yoga(capacity: 6),
              GymClass(id: 'hiit', venueId: 'g1', name: 'HIIT', weekday: day(2).weekday, hour: 9, minute: 0, capacity: 5),
            ]),
        gymClassPlacesProvider.overrideWith((ref, id) async => const []),
        gymClassDaysProvider.overrideWith((ref, id) async => [
              ClassDay(classId: 'yoga', date: day(1), hour: 7, minute: 0, capacity: 6, isCancelled: true, note: 'Public holiday.'),
              ClassDay(classId: 'hiit', date: day(2), hour: 10, minute: 30, durationMinutes: 45, capacity: 8, trainerName: 'Kinley'),
            ]),
      ]);
      expect(find.text('Cancelled'), findsOneWidget);
      expect(find.text('Not held this day · Public holiday.'), findsOneWidget);
      expect(find.textContaining('places left'), findsOneWidget, reason: 'only the class that runs');
      expect(find.text('Book'), findsOneWidget, reason: 'HIIT, not the cancelled Yoga');
      expect(find.text('10:30 AM'), findsOneWidget, reason: 'HIIT at its time that day');
      expect(find.text('Changed this day only'), findsOneWidget);
      expect(find.textContaining('with Kinley'), findsOneWidget);
      expect(find.textContaining('8 of 8 places left'), findsOneWidget, reason: 'the day\'s places');
      expect(tester.takeException(), isNull);
    });

    testWidgets('the desk: a date changed on its own, and Change, Cancel or Back for that date only', (tester) async {
      await show(tester, const ClassesScreen(venueId: 'g1'), with_: [
        ...overrides(),
        gymClassesProvider.overrideWith((ref, id) async => [yoga(capacity: 6)]),
        gymClassPlacesProvider.overrideWith((ref, id) async => [ClassPlaces(classId: 'yoga', date: day(1), booked: 1)]),
        gymClassDaysProvider.overrideWith((ref, id) async => [
              ClassDay(
                  classId: 'yoga', date: day(1), hour: 10, minute: 0, durationMinutes: 60, trainerName: 'Kinley', capacity: 4,
                  note: 'Tashi is away.'),
            ]),
        gymClassBookingsProvider.overrideWith((ref, q) async =>
            q.date == day(1) ? [ClassBooking(id: 'b1', classId: 'yoga', classDate: day(1), gymMemberId: 'm1', memberName: 'Mindu Dema')] : const []),
        gymClassRegistrationsProvider.overrideWith((ref, id) async => const ClassRegistrations()),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('10:00 AM to 11:00 AM'), findsOneWidget, reason: 'the day\'s time in the table');
      expect(find.text('Kinley'), findsOneWidget);
      expect(find.text('1 / 4'), findsOneWidget, reason: 'the day\'s places');
      expect(find.text('Changed this day only'), findsOneWidget);

      await tester.tap(find.byTooltip('Open').first);
      await tester.pumpAndSettle();
      expect(inDialog(find.textContaining('Changed this day only. Tashi is away. Every other ${weekdayNames[day(1).weekday - 1]}: '
          '7:00 AM to 8:00 AM with Tashi, 6 places.')), findsOneWidget);
      expect(find.text('Change this date'), findsOneWidget);
      expect(find.text('Back to the timetable'), findsOneWidget);
      await tester.tap(find.text('Cancel this date'));
      await tester.pumpAndSettle();
      expect(find.text('Cancel Yoga tomorrow?'), findsOneWidget);
      expect(find.textContaining('1 booked loses their place and is told, with your note.'), findsOneWidget);
      expect(find.text('Keep it'), findsOneWidget);
      await tester.tap(find.text('Keep it'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Change this date'));
      await tester.pumpAndSettle();
      expect(find.text('Yoga, tomorrow only'), findsOneWidget);
      expect(find.textContaining('Only tomorrow changes.'), findsOneWidget);
      expect(find.text('At least 1: booked already'), findsOneWidget);
      expect(find.text('Save for tomorrow'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the desk\'s keys: N a new class, / the search, and a class\'s window its own', (tester) async {
      await show(tester, const ClassesScreen(venueId: 'g1'), size: const Size(1440, 900), with_: [
        ...overrides(),
        gymClassesProvider.overrideWith((ref, id) async => [yoga(capacity: 6)]),
        gymClassPlacesProvider.overrideWith((ref, id) async => const []),
        gymClassDaysProvider.overrideWith((ref, id) async => [
              ClassDay(classId: 'yoga', date: day(1), hour: 10, minute: 0, durationMinutes: 60, capacity: 4),
            ]),
        gymClassBookingsProvider.overrideWith((ref, q) async => const []),
        gymClassRegistrationsProvider.overrideWith((ref, id) async => ClassRegistrations(bookings: 1, people: 1, nonMembers: 1, registrants: [
              ClassRegistrant(key: 'u:u1', name: 'Xo Out', isMember: false, bookings: 1, firstDate: day(-20), lastDate: day(0), lastClass: 'Yoga'),
            ])),
      ]);
      await tester.pumpAndSettle();
      Future<void> press(LogicalKeyboardKey key, [String? character]) async {
        await tester.sendKeyEvent(key, character: character);
        await tester.pumpAndSettle();
      }

      await press(LogicalKeyboardKey.keyN, 'n');
      expect(find.byType(AppDialog), findsOneWidget);
      expect(inDialog(find.text('Add')), findsOneWidget);
      await press(LogicalKeyboardKey.escape);
      expect(find.byType(AppDialog), findsNothing);

      await tester.tap(find.byTooltip('Open').first);
      await tester.pumpAndSettle();
      for (final (key, character, shows) in [
        (LogicalKeyboardKey.keyE, 'e', 'Yoga, tomorrow only'),
        (LogicalKeyboardKey.delete, null, 'Cancel Yoga tomorrow?'),
        (LogicalKeyboardKey.keyT, 't', 'Yoga tomorrow as the timetable has it?'),
        (LogicalKeyboardKey.keyB, 'b', 'Book a member'),
      ]) {
        final before = find.text(shows).evaluate().length;
        await press(key, character);
        expect(find.text(shows).evaluate().length, before + 1, reason: shows);
        await press(LogicalKeyboardKey.escape);
        expect(find.text(shows).evaluate().length, before, reason: 'closed: $shows');
      }
      await press(LogicalKeyboardKey.escape);
      expect(find.text('Change this date'), findsNothing);

      // The Registered tab, by its key, and its search.
      await press(LogicalKeyboardKey.digit2, '2');
      await press(LogicalKeyboardKey.slash, '/');
      expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isTrue);
      await press(LogicalKeyboardKey.keyN, 'n');
      expect(find.byType(AppDialog), findsNothing, reason: 'typing');
      expect(tester.takeException(), isNull);
    });

    testWidgets('the desk: editing a class says it changes every week', (tester) async {
      await show(tester, const ClassesScreen(venueId: 'g1'), with_: [
        ...overrides(),
        gymClassesProvider.overrideWith((ref, id) async => [yoga()]),
        gymClassPlacesProvider.overrideWith((ref, id) async => const []),
        gymClassBookingsProvider.overrideWith((ref, q) async => const []),
        gymClassRegistrationsProvider.overrideWith((ref, id) async => const ClassRegistrations()),
      ]);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Timetable'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Open').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Changes every ${weekdayNames[day(1).weekday - 1]}. To change one date only'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the desk: past class days too, with who was booked, kept on record', (tester) async {
      ClassBooking booking(int n, int inDays, {String classId = 'yoga'}) =>
          ClassBooking(id: 'b$n', classId: classId, classDate: day(inDays), gymMemberId: 'm$n', memberName: 'Member $n');
      await show(tester, const ClassesScreen(venueId: 'g1'), with_: [
        ...overrides(),
        gymClassesProvider.overrideWith((ref, id) async => [
              yoga(capacity: 6),
              // Off the timetable now, with a booking last week.
              GymClass(id: 'hiit', venueId: 'g1', name: 'HIIT', weekday: day(-3).weekday, hour: 9, minute: 0, capacity: 4, isActive: false),
            ]),
        gymClassPlacesProvider.overrideWith((ref, id) async => [
              ClassPlaces(classId: 'yoga', date: day(-6), booked: 5),
              ClassPlaces(classId: 'hiit', date: day(-3), booked: 1),
              ClassPlaces(classId: 'yoga', date: day(1), booked: 1),
            ]),
        gymClassBookingsProvider.overrideWith((ref, q) async => q.date == day(-6)
            ? [for (var n = 1; n <= 5; n++) booking(n, -6)]
            : q.date == day(-3)
                ? [booking(9, -3, classId: 'hiit')]
                : q.date == day(1)
                    ? [booking(1, 1)]
                    : const []),
        gymClassRegistrationsProvider.overrideWith((ref, id) async => const ClassRegistrations()),
      ]);
      await tester.pumpAndSettle();
      final today = day(0);
      expect(find.text('${classDayLabel(day(-6), today)} · 5 booked'), findsOneWidget, reason: 'last week\'s class');
      expect(find.text('${classDayLabel(day(-3), today)} · 1 booked'), findsOneWidget, reason: 'a class taken off since');
      expect(find.text('Tomorrow · 1 booked'), findsOneWidget);
      expect(find.text('1 / 6'), findsOneWidget, reason: 'the next class day is open to start with');

      await tester.tap(find.text('${classDayLabel(day(-6), today)} · 5 booked'));
      await tester.pumpAndSettle();
      expect(find.text('5 / 6'), findsOneWidget);
      await tester.tap(find.byTooltip('Open').first);
      await tester.pumpAndSettle();
      expect(inDialog(find.text('Member 5')), findsOneWidget);
      expect(find.byTooltip('Take Member 5 out'), findsNothing, reason: 'over: who came stays on record');
      expect(find.text('Book a member'), findsNothing);
      Navigator.of(tester.element(find.text('Member 5'))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('${classDayLabel(day(-3), today)} · 1 booked'));
      await tester.pumpAndSettle();
      expect(find.text('HIIT'), findsOneWidget);
      expect(find.text('1 / 4'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the desk: bookings by class day, who has registered to date, and the timetable', (tester) async {
      await show(tester, const ClassesScreen(venueId: 'g1'), with_: [
        ...overrides(),
        gymClassesProvider.overrideWith((ref, id) async => [yoga(weekday: day(0).weekday, hour: 23)]),
        gymClassPlacesProvider.overrideWith((ref, id) async => [ClassPlaces(classId: 'yoga', date: day(0), booked: 2)]),
        gymClassBookingsProvider.overrideWith((ref, q) async => [
              ClassBooking(id: 'b1', classId: 'yoga', classDate: day(0), gymMemberId: 'm1', memberName: 'Mindu Dema', memberCode: 'ABC234'),
              ClassBooking(
                  id: 'b2', classId: 'yoga', classDate: day(0), userId: 'u1', memberName: 'Xo Out', memberEmail: 'xo@x.bt', isMember: false),
            ]),
        gymClassRegistrationsProvider.overrideWith((ref, id) async => ClassRegistrations(
              bookings: 14,
              people: 2,
              members: 1,
              nonMembers: 1,
              upcoming: 2,
              classes: [
                ClassTally(classId: 'yoga', name: 'Yoga', weekday: 1, hour: 7, minute: 0, bookings: 14, people: 2, members: 1, nonMembers: 1),
              ],
              registrants: [
                ClassRegistrant(
                    key: 'u:u1', name: 'Xo Out', isMember: false, email: 'xo@x.bt', bookings: 3, firstDate: day(-20), lastDate: day(0),
                    lastClass: 'Yoga'),
                ClassRegistrant(
                    key: 'm:m1', name: 'Mindu Dema', memberCode: 'ABC234', phone: '+97517700001', bookings: 11, firstDate: day(-60),
                    lastDate: day(0), lastClass: 'Yoga'),
              ],
            )),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('New class'), findsOneWidget);
      // Bookings: only the days with a class, each with how many are booked.
      expect(find.text('Today · 2 booked'), findsOneWidget);
      expect(find.text('Tomorrow'), findsNothing, reason: 'no class tomorrow');
      expect(find.text('2 / 2'), findsOneWidget, reason: 'places taken, in the day\'s table');
      expect(find.text('1 class'), findsOneWidget, reason: 'the table\'s count, in the singular');
      // Who's booked: in the class's details, from Open.
      await tester.tap(find.byTooltip('Open').first);
      await tester.pumpAndSettle();
      expect(inDialog(find.text('Mindu Dema · ABC234')), findsOneWidget);
      expect(inDialog(find.text('Member')), findsOneWidget);
      expect(inDialog(find.text('Xo Out')), findsOneWidget);
      expect(inDialog(find.text('Non-member')), findsOneWidget);
      expect(inDialog(find.text('xo@x.bt')), findsOneWidget);
      expect(inDialog(find.textContaining('1 member · 1 non-member')), findsOneWidget);
      Navigator.of(tester.element(find.text('Mindu Dema · ABC234'))).pop();
      await tester.pumpAndSettle();

      // Registered to date: the totals, each class's, and everyone who has booked.
      await tester.tap(find.text('Registered'));
      await tester.pumpAndSettle();
      expect(find.text('Places booked'), findsOneWidget);
      expect(find.text('By class'), findsOneWidget);
      expect(find.text('People (2)'), findsOneWidget);
      expect(find.text('Register'), findsOneWidget, reason: 'the non-member, for whoever registers members');
      // Each number opens all that's behind it.
      Future<void> open(String number, List<String> shows) async {
        await tester.tap(find.widgetWithText(ServiceStat, number));
        await tester.pumpAndSettle();
        expect(find.byType(DetailsDialog), findsOneWidget, reason: number);
        for (final text in shows) {
          expect(inDialog(find.text(text)), findsWidgets, reason: '$number: $text');
        }
        expect(tester.takeException(), isNull, reason: number);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.byType(DetailsDialog), findsNothing, reason: number);
      }

      await open('Places booked', ['BY CLASS', 'BY DAY OF THE WEEK', 'BOOKED BY', 'BOOK THE MOST', 'Mindu Dema', '11 places']);
      await open('People', ['MEMBERS AND NON-MEMBERS', 'NEW PEOPLE, MONTH BY MONTH', 'EVERYONE', 'Xo Out', 'Mindu Dema']);
      await open('Members', ['THE CLASSES THEY BOOK', 'EVERY MEMBER', 'Mindu Dema', 'ABC234 · Yoga · ${formatShortDate(day(0))}']);
      await open('Non-members', ['EVERY NON-MEMBER', 'Xo Out', 'xo@x.bt · Yoga · ${formatShortDate(day(0))}', '3 places']);
      await tester.tap(find.byWidgetPredicate((w) => w is PosCategoryTab && w.label == 'Non-members' && w.count == 1));
      await tester.pumpAndSettle();
      expect(find.text('Mindu Dema'), findsNothing, reason: 'non-members only');
      await tester.tap(find.byWidgetPredicate((w) => w is PosCategoryTab && w.label == 'Everyone' && w.count == 2));
      await tester.enterText(find.byType(TextField), '17700001');
      await tester.pumpAndSettle();
      expect(find.text('Xo Out'), findsNothing, reason: 'found by phone');
      expect(find.text('Mindu Dema'), findsOneWidget);

      // The timetable: who can book each class.
      await tester.tap(find.text('Timetable'));
      await tester.pumpAndSettle();
      expect(find.text('Everyone'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

/// Keeps which plan was put away or used again.
class _PlansRepo extends Fake implements GymCoachingRepository {
  final saved = <(String?, bool)>[];

  @override
  Future<void> savePlan(String gymMemberId,
      {String? planId,
      required PlanKind kind,
      required String title,
      required String content,
      List<DietMeal> meals = const [],
      int? kcalTarget,
      int? proteinTargetG,
      bool isActive = true}) async {
    saved.add((planId, isActive));
  }
}
