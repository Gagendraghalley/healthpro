import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gym_membership/gym_membership.dart';
import 'package:gym_membership/src/data/money.dart';
import 'package:gym_membership/src/screens/check_in_screen.dart';
import 'package:gym_membership/src/screens/expenses_screen.dart';
import 'package:gym_membership/src/screens/members_screens.dart';
import 'package:gym_membership/src/screens/staff_screens.dart';
import 'package:health_pro_core/health_pro_core.dart';

import 'gym_screens_test.dart' show FakeRepo, overrides;

// N: Register member on Members, Add expense on Expenses, Add package on
// Memberships & packages. Check-in: Enter in its box, / to go back to it.

void main() {
  final cap = find.byWidgetPredicate((w) => w is Keycaps && w.keys == 'N');

  // The app's own font: the buttons are as wide as people see them.
  setUpAll(() async {
    for (final e in {'Inter': ['Regular', 'Medium', 'SemiBold', 'Bold'], 'InterDisplay': ['SemiBold', 'Bold']}.entries) {
      final font = FontLoader('packages/health_pro_core/${e.key}');
      for (final w in e.value) {
        font.addFont(File('../health_pro_core/assets/fonts/${e.key}-$w.ttf').readAsBytes().then(ByteData.sublistView));
      }
      await font.load();
    }
  });

  Future<void> show(WidgetTester tester, Widget page, double width) async {
    tester.view.physicalSize = Size(width, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(initialLocation: '/page', routes: [
      // The open side menu takes 340.
      GoRoute(path: '/page', builder: (_, __) => Row(children: [SizedBox(width: width >= 1000 ? 340 : 0), Expanded(child: page)])),
      GoRoute(path: GymRoutes.registerMemberFor('g1'), builder: (_, __) => const Scaffold(body: Text('The form'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...overrides(),
        gymExpensesProvider.overrideWith((ref, id) async => const <GymExpense>[]),
        venuePaymentsProvider.overrideWith((ref, q) async => const <Payment>[]),
      ],
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '$page $width');
  }

  Future<void> press(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN, character: 'n');
    await tester.pumpAndSettle();
  }

  for (final (page, done) in [
    (const MembersScreen(venueId: 'g1'), find.text('The form')),
    (const ExpensesScreen(venueId: 'g1'), find.byType(Dialog)),
    (const PlansScreen(venueId: 'g1'), find.byType(BottomSheet)),
  ]) {
    testWidgets('N on $page: shown at a computer, and does what the button does', (tester) async {
      await show(tester, page, 800);
      expect(cap, findsNothing);
      for (final width in [1000.0, 1100.0, 1200.0, 1440.0]) {
        await show(tester, page, width);
        expect(cap, findsOneWidget);
      }
      final fields = find.byType(TextField);
      if (fields.evaluate().isNotEmpty) {
        await tester.tap(fields.first);
        await tester.pumpAndSettle();
        await press(tester);
        expect(done, findsNothing, reason: 'typing');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }
      await press(tester);
      expect(done, findsOneWidget);
      await press(tester);
      expect(done, findsOneWidget, reason: 'once: the page is no longer on top');
    });
  }

  testWidgets('Check-in: Enter in the box, / back to it, and no letters', (tester) async {
    Finder keycap(String keys) => find.byWidgetPredicate((w) => w is Keycaps && w.keys == keys);
    for (final width in [660.0, 760.0, 860.0, 1100.0]) {
      // The page beside the open side menu: 1000, 1100, 1200 and 1440 in all.
      tester.view.physicalSize = Size(width + 340, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: [...overrides(), gymRepositoryProvider.overrideWithValue(FakeRepo())],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Row(children: [const SizedBox(width: 340), SizedBox(width: width, child: const CheckInScreen(venueId: 'g1'))]),
        ),
      ));
      // The scan line sweeps for ever: pump, don't settle.
      await tester.pump(const Duration(milliseconds: 500));
      // The box has the cursor from the next frame.
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull, reason: '$width');
      expect(keycap('Enter'), findsOneWidget);
      expect(keycap('/'), findsNothing, reason: 'the cursor is in the box');
    }

    final box = tester.widget<TextField>(find.byType(TextField)).focusNode!;
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 100));
    expect(box.hasFocus, isFalse);
    expect(keycap('/'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '/');
    await tester.pump(const Duration(milliseconds: 100));
    expect(box.hasFocus, isTrue);

    await tester.enterText(find.byType(TextField), '4K7P9Q');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('CHECKED IN'), findsOneWidget);
    expect(box.hasFocus, isTrue, reason: 'ready for the next one');
    await tester.pump(const Duration(seconds: 2));
  });
}
