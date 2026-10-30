import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/strings/app_strings.dart';
import 'package:sports_services/features/grounds/screens/player_home_screen.dart';
import 'package:sports_services/shared/models/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

// Phase 5: an admin finds users, and deactivates or deletes them.

void main() {
  group('deactivating (blacklisting)', () {
    const karma = Profile(id: 'karma', fullName: 'Karma Wangdi', role: UserRole.player, email: 'karma@example.com');
    const boss = Profile(id: 'boss', fullName: 'Tshering Admin', role: UserRole.admin, email: 'boss@example.com');

    Future<Fakes> openUsers(WidgetTester tester) async {
      final fakes = await pumpApp(tester, role: UserRole.admin, loggedIn: true, users: [karma, boss]);
      await tester.tap(find.byTooltip(AppStrings.settings));
      await tester.pumpAndSettle();
      await tapAndSettle(tester, AppStrings.users);
      return fakes;
    }

    testWidgets('an admin finds a user and deactivates them with a reason', (tester) async {
      final fakes = await openUsers(tester);

      await tester.enterText(find.byType(TextField), 'karma');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('Tshering Admin'), findsNothing);

      await tapAndSettle(tester, 'Karma Wangdi');
      await tapAndSettle(tester, AppStrings.deactivateAccount);
      await tester.enterText(find.byType(TextField).last, 'Fake reviews.');
      await tester.tap(find.widgetWithText(FilledButton, AppStrings.deactivate));
      await tester.pumpAndSettle();

      expect(fakes.admin.activations.single, (userId: 'karma', active: false, reason: 'Fake reviews.'));
      expect(find.text(AppStrings.userDeactivated('Karma Wangdi')), findsOneWidget);
      expect(find.text(AppStrings.deactivated), findsOneWidget); // badge in the list

      await tapAndSettle(tester, 'Karma Wangdi');
      await tapAndSettle(tester, AppStrings.reactivateAccount);
      expect(fakes.admin.activations.last, (userId: 'karma', active: true, reason: null));
    });

    testWidgets('an admin shows only the users with one role, then everyone again', (tester) async {
      await openUsers(tester);
      expect(find.text('Karma Wangdi'), findsOneWidget);
      expect(find.text('Tshering Admin'), findsOneWidget);
      // Players, ground managers and admins: home services' roles are gone.
      for (final role in UserRole.all) {
        expect(find.widgetWithText(ChoiceChip, AppStrings.roleLabel(role)), findsOneWidget);
      }

      await tester.tap(find.widgetWithText(ChoiceChip, AppStrings.roleLabel(UserRole.admin)));
      await tester.pumpAndSettle();
      expect(find.text('Karma Wangdi'), findsNothing);
      expect(find.text('Tshering Admin'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, AppStrings.allUsers));
      await tester.pumpAndSettle();
      expect(find.text('Karma Wangdi'), findsOneWidget);
      expect(find.text('Tshering Admin'), findsOneWidget);
    });

    testWidgets('admins cannot be deactivated or deleted', (tester) async {
      await openUsers(tester);

      await tapAndSettle(tester, 'Tshering Admin');
      expect(find.text(AppStrings.adminsCantBeDeactivated), findsOneWidget);
      expect(find.text(AppStrings.deactivateAccount), findsNothing);
      expect(find.text(AppStrings.deleteAccount), findsNothing);
    });

    testWidgets('an admin deletes a user after confirming; Cancel keeps them', (tester) async {
      final fakes = await openUsers(tester);

      await tapAndSettle(tester, 'Karma Wangdi');
      await tapAndSettle(tester, AppStrings.deleteAccount);
      expect(find.text(AppStrings.deleteUserTitle('Karma Wangdi')), findsOneWidget);
      expect(find.text(AppStrings.deleteUserMessage(UserRole.player)), findsOneWidget);
      await tapAndSettle(tester, AppStrings.cancel);
      expect(fakes.admin.deletedUsers, isEmpty);

      await tapAndSettle(tester, AppStrings.deleteAccount);
      await tapAndSettle(tester, AppStrings.deleteForGood);
      expect(fakes.admin.deletedUsers, ['karma']);
      expect(find.text(AppStrings.userDeleted('Karma Wangdi')), findsOneWidget);
      expect(find.text('karma@example.com'), findsNothing); // gone from the list
      expect(find.text('Tshering Admin'), findsOneWidget);
    });

    testWidgets('a deactivated user only sees why, and can only log out', (tester) async {
      final fakes = await pumpApp(tester,
          loggedIn: true, hasPassword: true, active: false, deactivatedReason: 'Fake reviews.');

      expect(find.text(AppStrings.deactivatedTitle), findsOneWidget);
      expect(find.text('Fake reviews.'), findsOneWidget);
      expect(find.byType(PlayerHomeScreen), findsNothing);

      await tapAndSettle(tester, AppStrings.logout);
      expect(fakes.auth.isLoggedIn, isFalse);
      expect(find.text(AppStrings.whatToDo), findsOneWidget); // back on Welcome
    });

    testWidgets('deactivation comes before setting a password', (tester) async {
      await pumpApp(tester, loggedIn: true, active: false);
      expect(find.text(AppStrings.deactivatedTitle), findsOneWidget);
      expect(find.text(AppStrings.createPasswordTitle), findsNothing);
    });
  });
}
