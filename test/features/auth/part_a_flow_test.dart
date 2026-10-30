import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/strings/app_strings.dart';
import 'package:sports_services/features/grounds/screens/player_home_screen.dart';
import 'package:sports_services/shared/models/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

// Part A end to end, with Supabase replaced by fakes.

/// Types into the six code boxes (the only plain TextField on that screen).
Future<void> enterCode(WidgetTester tester, String code) async {
  await tester.enterText(find.byType(TextField), code);
  await tester.pumpAndSettle();
}

/// A5: types the password twice and saves it.
Future<void> setPassword(WidgetTester tester, String password) async {
  await enterField(tester, AppStrings.password, password);
  await enterField(tester, AppStrings.confirmPassword, password);
  await tapAndSettle(tester, AppStrings.savePassword);
}

/// The Log in button, at the top of Welcome or on the log in screen (whose
/// title says 'Log in' too).
Future<void> tapLogIn(WidgetTester tester) => scrollAndTap(
    tester,
    find.ancestor(of: find.text(AppStrings.logIn), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));

/// A2 -> A3 sign-up: Log in on Welcome, then 'New to Kuzu Help?'.
Future<void> startSignUp(WidgetTester tester) async {
  await tapLogIn(tester);
  await scrollAndTap(tester, find.text(AppStrings.newHereCreateAccount));
}

/// A2 -> A3 -> A4 as a new player.
Future<void> signUpUntilCode(WidgetTester tester) async {
  await startSignUp(tester);
  await enterField(tester, AppStrings.name, 'Pema Dorji');
  await enterField(tester, AppStrings.email, 'pema@example.com');
  await tapAndSettle(tester, AppStrings.sendCode);
}

/// Where players (and admins) start.
final playerHome = find.byType(PlayerHomeScreen);

void main() {
  testWidgets('A1 -> A2: logged-out users see Welcome: the grounds, tournaments, and Log in', (tester) async {
    await pumpApp(tester);
    expect(find.text(AppStrings.whatToDo), findsOneWidget);
    expect(find.text(AppStrings.browseGrounds), findsOneWidget);
    expect(find.text(AppStrings.browseGroundsInfo), findsOneWidget);
    expect(find.text(AppStrings.tournaments), findsOneWidget);
    expect(find.text(AppStrings.registerGround), findsOneWidget);
    expect(find.widgetWithText(FilledButton, AppStrings.logIn), findsOneWidget); // at the top
  });

  group('Continue with Google', () {
    testWidgets('a new player signs up in one tap: no code, no password', (tester) async {
      final auth = (await pumpApp(tester)).auth;

      await startSignUp(tester);
      expect(find.text(AppStrings.signingUpAs(UserRole.player)), findsOneWidget);
      await tapAndSettle(tester, AppStrings.continueWithGoogle);

      expect(auth.googleSignIns, 1);
      expect(auth.sentCodes, isEmpty);
      expect(find.text(AppStrings.createPasswordTitle), findsNothing);
      expect(playerHome, findsOneWidget);
    });

    testWidgets('logging in: closing the picker stays put, picking an account goes home', (tester) async {
      final auth = (await pumpApp(tester)).auth;
      await tapLogIn(tester); // on Welcome

      auth.googlePicksAccount = false;
      await tapAndSettle(tester, AppStrings.continueWithGoogle);
      expect(find.text(AppStrings.logInHint), findsOneWidget);
      expect(find.text(AppStrings.googleSignInFailed), findsNothing); // closing it is no error

      auth.googlePicksAccount = true;
      await tapAndSettle(tester, AppStrings.continueWithGoogle);
      expect(auth.googleSignIns, 2);
      expect(playerHome, findsOneWidget);
    });

    testWidgets("logging in with a Google account that has no account says so, and makes none", (tester) async {
      final auth = (await pumpApp(tester)).auth..socialEmail = 'new@gmail.com';
      await tapLogIn(tester); // on Welcome: logging in

      await tapAndSettle(tester, AppStrings.continueWithGoogle);

      expect(auth.googleSignIns, 1);
      expect(auth.isLoggedIn, isFalse);
      expect(find.text(AppStrings.noAccountFound), findsOneWidget);
      expect(playerHome, findsNothing);

      // Signing up instead makes the account.
      await scrollAndTap(tester, find.text(AppStrings.newHereCreateAccount));
      await tapAndSettle(tester, AppStrings.continueWithGoogle);
      expect(auth.isLoggedIn, isTrue);
      expect(playerHome, findsOneWidget);
    });

    testWidgets('without Google client IDs in config/dev.json there is no button', (tester) async {
      final auth = (await pumpApp(tester)).auth..canUseGoogle = false;
      await tapLogIn(tester); // on Welcome
      expect(find.text(AppStrings.continueWithGoogle), findsNothing);
      expect(find.text(AppStrings.orUseEmail), findsNothing);
      expect(auth.googleSignIns, 0);
    });
  });

  group('Continue with Apple (iPhones)', () {
    testWidgets('a new player signs up in one tap, named as Apple shares: no code, no password',
        (tester) async {
      final fakes = await pumpApp(tester);
      final auth = fakes.auth
        ..canUseApple = true
        ..appleName = 'Karma Wangmo';
      // As the database makes it from an Apple sign-in: a player without a name.
      fakes.profile.profile = const Profile(id: me, fullName: '', role: UserRole.player);

      await startSignUp(tester);
      await tapAndSettle(tester, AppStrings.continueWithApple);

      expect(auth.appleSignIns, 1);
      expect(auth.sentCodes, isEmpty);
      expect(find.text(AppStrings.createPasswordTitle), findsNothing);
      expect(fakes.profile.profile.fullName, 'Karma Wangmo');
      expect(playerHome, findsOneWidget);
    });

    testWidgets('logging in: closing the sheet stays put; the name an account has stays', (tester) async {
      final fakes = await pumpApp(tester); // named 'Test'
      final auth = fakes.auth
        ..canUseApple = true
        ..appleName = 'Someone Else';
      await tapLogIn(tester); // on Welcome

      auth.applePicksAccount = false;
      await tapAndSettle(tester, AppStrings.continueWithApple);
      expect(find.text(AppStrings.logInHint), findsOneWidget);
      expect(find.text(AppStrings.appleSignInFailed), findsNothing); // closing it is no error

      auth.applePicksAccount = true;
      await tapAndSettle(tester, AppStrings.continueWithApple);
      expect(auth.appleSignIns, 2);
      expect(fakes.profile.profile.fullName, 'Test');
      expect(playerHome, findsOneWidget);
    });

    testWidgets('logging in with an Apple ID that has no account says so, and makes none', (tester) async {
      final fakes = await pumpApp(tester);
      final auth = fakes.auth
        ..canUseApple = true
        ..socialEmail = 'abc123@privaterelay.appleid.com'
        ..appleName = 'Karma Wangmo';
      await tapLogIn(tester); // on Welcome: logging in

      await tapAndSettle(tester, AppStrings.continueWithApple);

      expect(auth.appleSignIns, 1);
      expect(auth.isLoggedIn, isFalse);
      expect(find.text(AppStrings.noAccountFound), findsOneWidget);
      expect(fakes.profile.profile.fullName, 'Test'); // Apple's name went nowhere
    });

    testWidgets('shows with or without Google; not on Android', (tester) async {
      final auth = (await pumpApp(tester)).auth
        ..canUseApple = true
        ..canUseGoogle = false;
      await tapLogIn(tester); // on Welcome
      expect(find.text(AppStrings.continueWithApple), findsOneWidget);
      expect(find.text(AppStrings.orUseEmail), findsOneWidget);

      auth.canUseApple = false; // as on Android
      await tapAndSettle(tester, AppStrings.newHereCreateAccount);
      expect(find.text(AppStrings.continueWithApple), findsNothing);
    });
  });

  testWidgets('signing up with a registered email logs in with the code, keeping the account', (tester) async {
    final auth = (await pumpApp(tester, hasPassword: true)).auth;

    await startSignUp(tester);
    await enterField(tester, AppStrings.name, 'Dorji');
    await enterField(tester, AppStrings.email, FakeAuthRepository.registeredEmail);
    await tapAndSettle(tester, AppStrings.sendCode);

    // A plain log-in code: no new user, so no name.
    expect(auth.sentCodes.single, (email: FakeAuthRepository.registeredEmail, fullName: null, role: null));
    expect(find.text(AppStrings.addingToAccount), findsOneWidget);

    await enterCode(tester, '123456');
    expect(playerHome, findsOneWidget);
  });

  testWidgets('logging in with an email no account uses says so, and links to sign-up', (tester) async {
    await pumpApp(tester);
    await tapLogIn(tester); // on Welcome

    await enterField(tester, AppStrings.email, 'nobody@example.com');
    await enterField(tester, AppStrings.password, 'some-password');
    await tapLogIn(tester);
    expect(find.text(AppStrings.noAccountFound), findsOneWidget);

    await scrollAndTap(tester, find.text(AppStrings.newHereCreateAccount));
    expect(find.text(AppStrings.signUpTitle), findsOneWidget);
  });

  testWidgets('a new player signs up with a code, sets a password and lands on the grounds', (tester) async {
    final auth = (await pumpApp(tester)).auth;

    await startSignUp(tester);
    expect(find.text(AppStrings.signUpTitle), findsOneWidget);
    expect(find.widgetWithText(TextFormField, AppStrings.password), findsNothing);

    await enterField(tester, AppStrings.name, 'Pema Dorji');
    await enterField(tester, AppStrings.email, ' Pema@Example.com ');
    await tapAndSettle(tester, AppStrings.sendCode);
    expect(auth.sentCodes.single, (email: 'pema@example.com', fullName: 'Pema Dorji', role: UserRole.player));
    expect(find.text(AppStrings.codeSentTo('pema@example.com')), findsOneWidget);

    await enterCode(tester, '123456');
    expect(find.text(AppStrings.createPasswordTitle), findsOneWidget);

    await setPassword(tester, 'druk-2026');
    expect(auth.savedPassword, 'druk-2026');
    expect(playerHome, findsOneWidget);
  });

  testWidgets('a wrong code shows an error', (tester) async {
    final auth = (await pumpApp(tester)).auth;

    await signUpUntilCode(tester);
    await enterCode(tester, '000000');
    expect(find.text(AppStrings.wrongCode), findsOneWidget);
    expect(auth.isLoggedIn, isFalse);
  });

  testWidgets('the password must be long enough and typed the same twice', (tester) async {
    final auth = (await pumpApp(tester)).auth;
    await signUpUntilCode(tester);
    await enterCode(tester, '123456');

    await setPassword(tester, 'short');
    expect(find.text(AppStrings.passwordTooShort(AppConstants.minPasswordLength)), findsOneWidget);

    await enterField(tester, AppStrings.password, 'druk-2026');
    await enterField(tester, AppStrings.confirmPassword, 'druk-2027');
    await tapAndSettle(tester, AppStrings.savePassword);
    expect(find.text(AppStrings.passwordsDontMatch), findsOneWidget);
    expect(auth.savedPassword, isNull);
  });

  testWidgets('log in asks for email and password, not a code; a wrong password shows an error',
      (tester) async {
    final auth = (await pumpApp(tester, hasPassword: true)).auth;

    await tapLogIn(tester); // on Welcome
    expect(find.text(AppStrings.logInHint), findsOneWidget);
    expect(find.widgetWithText(TextFormField, AppStrings.name), findsNothing);
    expect(find.text(AppStrings.sendCode), findsNothing);

    await enterField(tester, AppStrings.email, ' Dorji@Example.com ');
    await enterField(tester, AppStrings.password, 'wrong-password');
    await tapLogIn(tester);
    expect(find.text(AppStrings.wrongPassword), findsOneWidget);
    expect(auth.isLoggedIn, isFalse);

    await enterField(tester, AppStrings.password, FakeAuthRepository.correctPassword);
    await tapLogIn(tester);
    expect(auth.passwordLogIns, ['dorji@example.com', 'dorji@example.com']);
    expect(auth.sentCodes, isEmpty);
    expect(playerHome, findsOneWidget);
  });

  testWidgets('Forgot password? emails a code, then asks for a new password', (tester) async {
    final auth = (await pumpApp(tester, hasPassword: true)).auth;
    await tapLogIn(tester); // on Welcome

    // Only the email is needed, and it's checked first.
    await tapAndSettle(tester, AppStrings.forgotPassword);
    expect(find.text(AppStrings.invalidEmail), findsOneWidget);
    expect(find.text(AppStrings.enterPassword), findsNothing);
    expect(auth.sentCodes, isEmpty);

    await enterField(tester, AppStrings.email, 'dorji@example.com');
    await tapAndSettle(tester, AppStrings.forgotPassword);
    expect(auth.sentCodes.single, (email: 'dorji@example.com', fullName: null, role: null));

    await enterCode(tester, '123456');
    expect(find.text(AppStrings.newPasswordTitle), findsOneWidget);

    await setPassword(tester, 'new-druk-2026');
    expect(auth.savedPassword, 'new-druk-2026');
    expect(playerHome, findsOneWidget);
  });

  testWidgets('a player who closed the app before setting a password must set it on the next start',
      (tester) async {
    await pumpApp(tester, loggedIn: true);
    expect(find.text(AppStrings.createPasswordTitle), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);

    await setPassword(tester, 'druk-2026');
    expect(playerHome, findsOneWidget);
  });

  testWidgets('admins are not made to set a password', (tester) async {
    await pumpApp(tester, role: UserRole.admin, loggedIn: true);
    expect(find.text(AppStrings.createPasswordTitle), findsNothing);
    expect(playerHome, findsOneWidget); // admins use the app as players
  });

  testWidgets('admins can log in with an email code alone', (tester) async {
    final auth = (await pumpApp(tester, role: UserRole.admin)).auth;

    await tapLogIn(tester); // on Welcome
    await enterField(tester, AppStrings.email, 'admin@example.com');
    await tapAndSettle(tester, AppStrings.forgotPassword);
    await enterCode(tester, '123456');

    expect(find.text(AppStrings.newPasswordTitle), findsNothing);
    expect(playerHome, findsOneWidget);
    expect(auth.savedPassword, isNull);
  });

  testWidgets('a missing name and a bad email are caught before sending', (tester) async {
    final auth = (await pumpApp(tester)).auth;

    await startSignUp(tester);
    await enterField(tester, AppStrings.email, 'not-an-email');
    await tapAndSettle(tester, AppStrings.sendCode);

    expect(find.text(AppStrings.enterName), findsOneWidget);
    expect(find.text(AppStrings.invalidEmail), findsOneWidget);
    expect(auth.sentCodes, isEmpty);
  });

  testWidgets('Resend code unlocks after 60 seconds', (tester) async {
    final auth = (await pumpApp(tester)).auth;

    await signUpUntilCode(tester);
    expect(find.text(AppStrings.resendIn(60)), findsOneWidget);

    await tester.pump(const Duration(seconds: 60));
    await tapAndSettle(tester, AppStrings.resendCode);
    expect(auth.sentCodes, hasLength(2));
    expect(find.text(AppStrings.codeResent), findsOneWidget);
    expect(find.text(AppStrings.resendIn(60)), findsOneWidget);
  });

  testWidgets('logged-in users skip Welcome after a restart', (tester) async {
    await pumpApp(tester, loggedIn: true, hasPassword: true);
    expect(playerHome, findsOneWidget);
  });
}
