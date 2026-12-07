import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:health_pro_core/src/auth/auth_screens.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth extends Fake implements AuthRepository {
  final googleNext = <String?>[];
  var codes = 0;

  @override
  Future<void> sendSignUpCode({required String email, required String fullName, String? phone}) async => codes++;

  @override
  Future<void> signInWithGoogle({String? next}) async => googleNext.add(next);

  @override
  Stream<String> get unfinishedSignIns => const Stream.empty();
}

void main() {
  const trainerStart = '/gyms/trainer/profile';

  Future<(_Auth, ProviderContainer)> show(WidgetTester tester, {String? trainerRoute = trainerStart, String? next}) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = _Auth();
    final container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(auth),
      trainerSignUpRouteProvider.overrideWithValue(trainerRoute),
      googleSignInProvider.overrideWith((ref) async => true),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MediaQuery(
        // The photo's drift and the rainbow stand still, so the page settles.
        data: const MediaQueryData(size: Size(1280, 1600), disableAnimations: true),
        child: MaterialApp.router(
          theme: AppTheme.light,
          routerConfig: GoRouter(routes: [
            GoRoute(path: '/', builder: (_, __) => SignUpScreen(next: next)),
            GoRoute(path: CoreRoutes.verify, builder: (_, __) => const Text('Enter the code')),
          ]),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return (auth, container);
  }

  Future<String?> signUp(WidgetTester tester, ProviderContainer container) async {
    await tester.enterText(find.widgetWithText(TextFormField, 'Full name *'), 'Pema Dorji');
    await tester.enterText(find.widgetWithText(TextFormField, 'Email address *'), 'pema@sportshub.bt');
    await tester.tap(find.text('Sign up'));
    await tester.pumpAndSettle();
    return container.read(pendingCodeProvider)?.next;
  }

  testWidgets('sign-up says what you can do: one account for all three', (tester) async {
    await show(tester);
    expect(find.text('How will you use Health Pro?'), findsOneWidget);
    expect(find.text('Member'), findsOneWidget);
    expect(find.text('Trainer'), findsOneWidget);
    expect(find.text('Organisation'), findsOneWidget);
    expect(find.textContaining('You can do the others later'), findsOneWidget);
    expect(find.text('What happens next'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a member signs up and goes where they were going', (tester) async {
    final (auth, container) = await show(tester, next: '/gyms/7');
    expect(await signUp(tester, container), '/gyms/7');
    expect(auth.codes, 1);
  });

  testWidgets('a trainer makes their trainer profile first, by form or Google', (tester) async {
    final (auth, container) = await show(tester);
    await tester.tap(find.text('Trainer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Make your trainer profile'), findsOneWidget);
    await tester.tap(find.text('Sign up with Google'));
    await tester.pumpAndSettle();
    expect(auth.googleNext, [trainerStart]);
    expect(await signUp(tester, container), trainerStart);
  });

  testWidgets("a trainer from a place's page goes back to it, to apply there", (tester) async {
    final (_, container) = await show(tester, next: '/gyms/7');
    await tester.tap(find.text('Trainer'));
    await tester.pumpAndSettle();
    expect(await signUp(tester, container), '/gyms/7');
  });

  testWidgets('an organisation registers its place next', (tester) async {
    final (_, container) = await show(tester);
    await tester.tap(find.text('Organisation'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Register your place'), findsOneWidget);
    expect(await signUp(tester, container), CoreRoutes.registerVenue);
  });

  testWidgets('from Register your organisation, that is already chosen', (tester) async {
    final (_, container) = await show(tester, next: '/register-venue/gym');
    expect(find.textContaining('Register your place'), findsOneWidget);
    expect(await signUp(tester, container), '/register-venue/gym');
  });

  testWidgets('Google sign-up joins as a member by default', (tester) async {
    final (auth, _) = await show(tester);
    await tester.tap(find.text('Sign up with Google'));
    await tester.pumpAndSettle();
    expect(auth.googleNext, [null]);
  });

  testWidgets('no trainer choice where no service has trainers', (tester) async {
    await show(tester, trainerRoute: null);
    expect(find.text('Member'), findsOneWidget);
    expect(find.text('Trainer'), findsNothing);
    expect(find.text('Organisation'), findsOneWidget);
  });
}
