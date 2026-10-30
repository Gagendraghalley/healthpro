import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/router/route_names.dart';
import 'package:sports_services/core/strings/app_strings.dart';
import 'package:sports_services/core/theme/theme_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/fakes.dart';

// Part D: settings, edit profile, log out, delete account.

Future<Fakes> openSettings(WidgetTester tester) async {
  final fakes = await pumpApp(tester, loggedIn: true, hasPassword: true);
  await tester.tap(find.byTooltip(AppStrings.settings));
  await tester.pumpAndSettle();
  return fakes;
}

/// A required field's label, with its red *.
String required(String label) => '$label *';

/// The confirm button in the dialog (the list item has the same words).
Future<void> confirmDialog(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(FilledButton, label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Settings shows who is logged in', (tester) async {
    await openSettings(tester);

    expect(find.text('Test'), findsOneWidget);
    expect(find.text('test@example.com'), findsOneWidget);
    expect(find.text(AppStrings.roleLabel(UserRole.player)), findsOneWidget);
  });

  testWidgets('Dark mode switches the whole app, and is remembered on the phone', (tester) async {
    await openSettings(tester);
    Brightness brightness() => Theme.of(tester.element(find.text(AppStrings.darkMode))).brightness;
    expect(brightness(), Brightness.dark); // dark until someone turns it off
    expect(await ThemeModeNotifier.saved(), ThemeMode.dark);

    await scrollAndTap(tester, find.text(AppStrings.darkMode));
    expect(brightness(), Brightness.light);
    expect(await ThemeModeNotifier.saved(), ThemeMode.light);

    await tapAndSettle(tester, AppStrings.darkMode);
    expect(brightness(), Brightness.dark);
    expect(await ThemeModeNotifier.saved(), ThemeMode.dark);
  });

  testWidgets('Welcome switches light or dark too, before logging in', (tester) async {
    await pumpApp(tester); // logged out: Welcome
    Brightness brightness() => Theme.of(tester.element(find.text(AppStrings.browseGrounds))).brightness;
    expect(brightness(), Brightness.dark);

    await tester.tap(find.byTooltip(AppStrings.switchTheme(toDark: false)));
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.light);
    expect(await ThemeModeNotifier.saved(), ThemeMode.light); // remembered, as Settings' Dark mode

    await tester.tap(find.byTooltip(AppStrings.switchTheme(toDark: true)));
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.dark);
    expect(await ThemeModeNotifier.saved(), ThemeMode.dark);
  });

  testWidgets('D1 edit profile saves the name and location', (tester) async {
    final fakes = await openSettings(tester);

    await tapAndSettle(tester, AppStrings.editProfile);
    await enterField(tester, required(AppStrings.name), 'Tashi Dema');
    await enterField(tester, AppStrings.town, 'Lobesa');
    await tapAndSettle(tester, AppStrings.save);

    expect(fakes.profile.profile.fullName, 'Tashi Dema');
    expect(fakes.profile.profile.town, 'Lobesa');
    expect(find.text(AppStrings.profileSaved), findsOneWidget);
    expect(find.text('Tashi Dema'), findsOneWidget); // Settings shows the change
  });

  testWidgets('D1 edit profile catches a missing name on the form, before saving', (tester) async {
    final fakes = await openSettings(tester);

    await tapAndSettle(tester, AppStrings.editProfile);
    await enterField(tester, required(AppStrings.name), '');
    await tapAndSettle(tester, AppStrings.save);

    expect(find.text(AppStrings.enterName), findsOneWidget);
    expect(find.text(AppStrings.fixFieldsMarked), findsOneWidget);
    expect(fakes.profile.profile.fullName, 'Test'); // nothing saved
  });

  testWidgets('Change password saves the new one and goes back to Settings', (tester) async {
    final fakes = await openSettings(tester);

    await tapAndSettle(tester, AppStrings.changePassword);
    expect(find.text(AppStrings.changePasswordHint), findsOneWidget);
    await enterField(tester, required(AppStrings.newPassword), 'new-druk-2026');
    await enterField(tester, required(AppStrings.confirmNewPassword), 'new-druk-2026');
    await tapAndSettle(tester, AppStrings.savePassword);

    expect(fakes.auth.savedPassword, 'new-druk-2026');
    expect(find.text(AppStrings.passwordChanged), findsOneWidget);
    expect(find.text(AppStrings.account), findsOneWidget); // back on Settings
    expect(fakes.auth.isLoggedIn, isTrue);
  });

  testWidgets('log out asks first, then returns to Welcome', (tester) async {
    final fakes = await openSettings(tester);

    await tapAndSettle(tester, AppStrings.logout);
    await tapAndSettle(tester, AppStrings.cancel);
    expect(fakes.auth.isLoggedIn, isTrue);

    await tapAndSettle(tester, AppStrings.logout);
    await confirmDialog(tester, AppStrings.logout);
    expect(fakes.auth.isLoggedIn, isFalse);
    expect(find.text(AppStrings.whatToDo), findsOneWidget); // back on Welcome
  });

  testWidgets('logging out on a page visitors may see too (grounds) also returns to Welcome', (tester) async {
    // As the website's sidebar does, from any page.
    final fakes = await pumpApp(tester, role: UserRole.player, loggedIn: true, hasPassword: true);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go(Routes.grounds);
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.whatToDo), findsNothing);

    await fakes.auth.signOut();
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.whatToDo), findsOneWidget); // on Welcome, not left on the grounds
  });

  testWidgets('users cannot reach admin tools', (tester) async {
    await openSettings(tester);

    expect(find.text(AppStrings.users), findsNothing);
    expect(find.text(AppStrings.adminTools), findsNothing);
  });

  testWidgets('deleting the account asks first, then deletes it and returns to Welcome', (tester) async {
    final fakes = await openSettings(tester);

    await scrollAndTap(tester, find.text(AppStrings.deleteAccount));
    expect(find.text(AppStrings.deleteAccountMessage), findsOneWidget);
    await tapAndSettle(tester, AppStrings.cancel);
    expect(fakes.profile.deleted, isFalse);
    expect(fakes.auth.isLoggedIn, isTrue);

    await scrollAndTap(tester, find.text(AppStrings.deleteAccount));
    await confirmDialog(tester, AppStrings.deleteForGood);
    expect(fakes.profile.deleted, isTrue);
    expect(fakes.auth.isLoggedIn, isFalse);
    expect(find.text(AppStrings.accountDeleted), findsOneWidget);
    expect(find.text(AppStrings.whatToDo), findsOneWidget); // back on Welcome
  });

  testWidgets('admins cannot delete their account', (tester) async {
    await pumpApp(tester, role: UserRole.admin, loggedIn: true);
    await tester.tap(find.byTooltip(AppStrings.settings));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.adminTools), findsOneWidget);
    expect(find.text(AppStrings.deleteAccount), findsNothing);
  });

  testWidgets('Settings has no role switching, and nothing about home services', (tester) async {
    final fakes = await openSettings(tester); // a player

    expect(find.textContaining('worker'), findsNothing);
    expect(find.textContaining('Home services'), findsNothing);
    expect(fakes.profile.profile.role, UserRole.player);
  });
}
