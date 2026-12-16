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

  /// Whether the moon ('Dark mode') or the sun ('Light mode') is the one lit.
  bool lit(WidgetTester tester, String label) =>
      tester.widget<Semantics>(find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label)).properties.toggled!;

  testWidgets('the moon makes it dark, the sun light; the one showing is lit', (tester) async {
    final container = await show(tester, ThemeMode.light);
    await tester.pumpAndSettle();
    expect(lit(tester, 'Light mode'), isTrue);
    expect(lit(tester, 'Dark mode'), isFalse);

    await tester.tap(find.bySemanticsLabel('Dark mode'));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.dark);
    expect(lit(tester, 'Dark mode'), isTrue);

    await tester.tap(find.bySemanticsLabel('Dark mode'));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.dark, reason: 'already showing');

    await tester.tap(find.bySemanticsLabel('Light mode'));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.light);
    expect(lit(tester, 'Light mode'), isTrue);
  });

  testWidgets('under Auto it lights what the phone shows', (tester) async {
    final container = await show(tester, ThemeMode.system, phone: Brightness.dark);
    await tester.pumpAndSettle();
    expect(lit(tester, 'Dark mode'), isTrue);

    await tester.tap(find.bySemanticsLabel('Light mode'));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.light);
  });

  testWidgets('a change made elsewhere (Account -> Appearance) moves it too', (tester) async {
    final container = await show(tester, ThemeMode.light);
    await tester.pumpAndSettle();
    await container.read(themeModeProvider.notifier).set(ThemeMode.dark);
    await tester.pumpAndSettle();
    expect(lit(tester, 'Dark mode'), isTrue);
    expect(lit(tester, 'Light mode'), isFalse);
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
