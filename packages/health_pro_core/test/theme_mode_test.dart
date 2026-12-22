import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:health_pro_core/health_pro_core.dart';

void main() {
  Future<ProviderContainer> show(WidgetTester tester, ThemeMode initial, {Brightness phone = Brightness.light}) async {
    SharedPreferences.setMockInitialValues({});
    tester.platformDispatcher.platformBrightnessTestValue = phone;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final container = ProviderContainer(overrides: [
      currentUserIdProvider.overrideWithValue('u1'),
      themeModeProvider.overrideWith(() => ThemeModeController(initial, 'u1')),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (context, ref, _) => MaterialApp(
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: ref.watch(themeModeProvider),
            home: const Scaffold(body: Center(child: ThemeSideSwitch())),
          ),
        ),
      ),
    );
    return container;
  }

  /// Whether the one button shows dark (the moon) or light (the sun).
  bool dark(WidgetTester tester) =>
      tester.widget<Semantics>(find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Dark mode')).properties.toggled!;
  final moon = find.byIcon(Icons.dark_mode_rounded);
  final sun = find.byIcon(Icons.light_mode_rounded);

  testWidgets('one button, one icon at a time, the mode a press brings: the moon by day, the sun at night', (tester) async {
    final container = await show(tester, ThemeMode.light);
    await tester.pumpAndSettle();
    expect(dark(tester), isFalse);
    expect(moon, findsOneWidget);
    expect(sun, findsNothing);

    await tester.tap(find.bySemanticsLabel('Dark mode'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(moon, findsOneWidget, reason: 'mid-switch the moon is on its way out');
    expect(sun, findsOneWidget);
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.dark);
    expect(dark(tester), isTrue);
    expect(sun, findsOneWidget);
    expect(moon, findsNothing);

    await tester.tap(find.bySemanticsLabel('Dark mode'));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.light);
    expect(dark(tester), isFalse);
    expect(moon, findsOneWidget);
    expect(sun, findsNothing);
  });

  testWidgets('under Auto it shows what the phone shows', (tester) async {
    final container = await show(tester, ThemeMode.system, phone: Brightness.dark);
    await tester.pumpAndSettle();
    expect(dark(tester), isTrue);

    await tester.tap(find.bySemanticsLabel('Dark mode'));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.light);
  });

  testWidgets('a change made elsewhere (Account -> Appearance) switches it too', (tester) async {
    final container = await show(tester, ThemeMode.light);
    await tester.pumpAndSettle();
    await container.read(themeModeProvider.notifier).set(ThemeMode.dark);
    await tester.pumpAndSettle();
    expect(dark(tester), isTrue);
    expect(sun, findsOneWidget);
    expect(moon, findsNothing);
  });

  testWidgets('in the app the new theme sweeps across from the button, then the picture of the old page goes',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(overrides: [
      currentUserIdProvider.overrideWithValue('u1'),
      themeModeProvider.overrideWith(() => ThemeModeController(ThemeMode.light, 'u1')),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: Consumer(
        builder: (context, ref, _) => MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: ref.watch(themeModeProvider),
          builder: (context, child) => ThemeReveal(child: child!),
          home: const Scaffold(body: Center(child: ThemeSideSwitch())),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final sweep = find.descendant(of: find.byType(ThemeReveal), matching: find.byType(CustomPaint));
    final before = tester.widgetList(sweep).length;

    await tester.tap(find.bySemanticsLabel('Dark mode'));
    // The picture of the page as it was is taken outside the test's clock.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    expect(container.read(themeModeProvider), ThemeMode.dark);
    expect(container.read(themeRevealingProvider), isTrue, reason: 'the cross-fade stands aside');
    expect(tester.widgetList(sweep).length, before + 1, reason: 'the old page laid over, being wiped away');

    await tester.pump(ThemeReveal.duration);
    await tester.pumpAndSettle();
    expect(container.read(themeRevealingProvider), isFalse);
    expect(tester.widgetList(sweep).length, before, reason: 'gone once the sweep lands');
  });

  testWidgets('before they choose, it is light, even on a phone set to dark', (tester) async {
    SharedPreferences.setMockInitialValues({});
    expect(await ThemeModeController.saved('u1'), ThemeMode.light);
    final container = ProviderContainer(overrides: [currentUserIdProvider.overrideWithValue('u1')]);
    addTearDown(container.dispose);
    expect(container.read(themeModeProvider), ThemeMode.light);
  });

  testWidgets('white for everyone by default: a dark kept from before, or "system", opens light', (tester) async {
    SharedPreferences.setMockInitialValues({'theme_mode': 'dark', 'app_theme_mode': 'dark'});
    expect(await ThemeModeController.saved('u1'), ThemeMode.light, reason: 'the old one for the whole device');
    SharedPreferences.setMockInitialValues({'app_theme_mode.u1': 'system'});
    expect(await ThemeModeController.saved('u1'), ThemeMode.light);
  });

  testWidgets('the choice is kept on the device, for that account only', (tester) async {
    await show(tester, ThemeMode.light);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Dark mode'));
    await tester.pumpAndSettle();
    expect(await ThemeModeController.saved('u1'), ThemeMode.dark);
    expect(await ThemeModeController.saved('u2'), ThemeMode.light, reason: 'someone else on this device');
    expect(await ThemeModeController.shown(), ThemeMode.dark, reason: 'the splash opens in it');
  });

  testWidgets("a visitor (signed out) picks their own, kept on the device apart from every account's", (tester) async {
    SharedPreferences.setMockInitialValues({'app_theme_mode.u1': 'dark', 'app_theme_mode': 'dark'});
    expect(await ThemeModeController.saved(null), ThemeMode.light, reason: "an account's dark isn't the visitor's");
    final container = ProviderContainer(overrides: [
      currentUserIdProvider.overrideWithValue(null),
      themeModeProvider.overrideWith(() => ThemeModeController(ThemeMode.light)),
    ]);
    addTearDown(container.dispose);
    expect(container.read(themeModeProvider), ThemeMode.light);
    await container.read(themeModeProvider.notifier).set(ThemeMode.dark);
    expect(container.read(themeModeProvider), ThemeMode.dark);
    expect(await ThemeModeController.saved(null), ThemeMode.dark, reason: 'the next visit opens in it');
    expect(await ThemeModeController.shown(), ThemeMode.dark, reason: 'so does the splash');
    expect(await ThemeModeController.saved('u2'), ThemeMode.light, reason: 'not an account on this device');
  });

  // Plain async: switching accounts schedules Riverpod's own zero timers.
  test("each account opens in its own: one person's dark isn't the next one's", () async {
    SharedPreferences.setMockInitialValues({'app_theme_mode.u1': 'dark'});
    final user = StateProvider<String?>((ref) => 'u1');
    final container = ProviderContainer(overrides: [currentUserIdProvider.overrideWith((ref) => ref.watch(user))]);
    addTearDown(container.dispose);
    container.listen(themeModeProvider, (_, __) {});
    await Future<void>.delayed(Duration.zero);
    expect(container.read(themeModeProvider), ThemeMode.dark);
    container.read(user.notifier).state = 'u2';
    await Future<void>.delayed(Duration.zero);
    expect(container.read(themeModeProvider), ThemeMode.light);
    container.read(user.notifier).state = null;
    await Future<void>.delayed(Duration.zero);
    expect(container.read(themeModeProvider), ThemeMode.light);
    // Back again: theirs is remembered.
    container.read(user.notifier).state = 'u1';
    await Future<void>.delayed(Duration.zero);
    expect(container.read(themeModeProvider), ThemeMode.dark);
  });

  // Plain async: the account answers as a network would.
  group('on their account, so every device agrees', () {
    ProviderContainer signedIn(_Account account) {
      final container = ProviderContainer(overrides: [
        currentUserIdProvider.overrideWithValue('u1'),
        profileRepositoryProvider.overrideWithValue(account),
      ]);
      addTearDown(container.dispose);
      container.listen(themeModeProvider, (_, __) {});
      return container;
    }

    Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

    test('a new device opens in what their account has, and keeps it', () async {
      SharedPreferences.setMockInitialValues({});
      final container = signedIn(_Account({'u1': 'dark'}));
      await settle();
      expect(container.read(themeModeProvider), ThemeMode.dark);
      expect(await ThemeModeController.saved('u1'), ThemeMode.dark, reason: 'opens in it next time without waiting');
      expect(await ThemeModeController.shown(), ThemeMode.dark);
    });

    test('the account wins over what this device last knew', () async {
      SharedPreferences.setMockInitialValues({'app_theme_mode.u1': 'dark'});
      final container = signedIn(_Account({'u1': 'light'}));
      await settle();
      expect(container.read(themeModeProvider), ThemeMode.light, reason: 'they went light on another device');
    });

    test('a pick reaches their account', () async {
      SharedPreferences.setMockInitialValues({});
      final account = _Account({});
      final container = signedIn(account);
      await settle();
      await container.read(themeModeProvider.notifier).set(ThemeMode.dark);
      expect(account.modes['u1'], 'dark');
      await container.read(themeModeProvider.notifier).set(ThemeMode.light);
      expect(account.modes['u1'], 'light');
    });

    test('an answer asked for before a pick never undoes it', () async {
      SharedPreferences.setMockInitialValues({});
      final slow = Completer<void>();
      final account = _Account({'u1': 'light'}, wait: slow.future);
      final container = signedIn(account);
      await container.read(themeModeProvider.notifier).set(ThemeMode.dark);
      slow.complete();
      await settle();
      expect(container.read(themeModeProvider), ThemeMode.dark);
    });

    test("offline, this device's stays", () async {
      SharedPreferences.setMockInitialValues({'app_theme_mode.u1': 'dark'});
      final container = signedIn(_Account({}, offline: true));
      await settle();
      expect(container.read(themeModeProvider), ThemeMode.dark);
      await container.read(themeModeProvider.notifier).set(ThemeMode.light);
      expect(container.read(themeModeProvider), ThemeMode.light, reason: 'still changes here');
    });
  });
}

/// The profiles table's theme_mode column, per account.
class _Account extends Fake implements ProfileRepository {
  final Map<String, String> modes;
  final bool offline;
  final Future<void>? wait;

  _Account(this.modes, {this.offline = false, this.wait});

  @override
  Future<String?> themeMode(String userId) async {
    await wait;
    await Future<void>.delayed(const Duration(milliseconds: 1));
    if (offline) throw Exception('offline');
    return modes[userId];
  }

  @override
  Future<void> setThemeMode(String userId, String mode) async {
    await Future<void>.delayed(const Duration(milliseconds: 1));
    if (offline) throw Exception('offline');
    modes[userId] = mode;
  }
}
