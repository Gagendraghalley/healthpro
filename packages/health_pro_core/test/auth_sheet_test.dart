import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:health_pro_core/src/auth/auth_layout.dart';
import 'package:health_pro_core/src/auth/auth_sheet.dart';

void main() {
  Page<void> sheet(GoRouterState s, String title) =>
      AuthSheetPage<void>(key: s.pageKey, child: AuthLayout(side: AuthSide.signIn, title: title, children: const []));

  Future<GoRouter> show(WidgetTester tester, {double width = 1280, String start = '/'}) async {
    final size = Size(width, 900);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(initialLocation: start, routes: [
      GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('The welcome page'))),
      GoRoute(path: '/sign-in', pageBuilder: (_, s) => sheet(s, 'Sign in')),
      GoRoute(path: '/sign-up', pageBuilder: (_, s) => sheet(s, 'Join')),
      GoRoute(path: '/code', pageBuilder: (_, s) => sheet(s, 'Check your email')),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MediaQuery(
      // The photo's drift stands still, so the page settles.
      data: MediaQueryData(size: size, disableAnimations: true),
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ));
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('on a computer, signing in opens as a panel over the page; the shade closes it', (tester) async {
    final router = await show(tester);
    router.push('/sign-in');
    await tester.pumpAndSettle();

    expect(find.text('Sign in'), findsOneWidget);
    expect(tester.getSize(find.byType(AuthLayout)).width, AuthLayout.sheetWidth);
    expect(tester.getTopRight(find.byType(AuthLayout)).dx, 1280);
    expect(find.text('The welcome page'), findsOneWidget, reason: 'the page stays behind the shade');
    expect(find.byTooltip('Back'), findsNothing, reason: 'nothing to go back to in the panel');

    await tester.tapAt(const Offset(200, 450));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsNothing);
    expect(find.text('The welcome page'), findsOneWidget);
  });

  testWidgets('switching to Join keeps the panel; the code steps over it and Close shuts both', (tester) async {
    final router = await show(tester);
    router.push('/sign-in');
    await tester.pumpAndSettle();
    router.replace('/sign-up');
    await tester.pumpAndSettle();
    expect(find.text('Join'), findsOneWidget);
    expect(find.byType(AuthLayout), findsOneWidget);

    router.push('/code');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Back'), findsOneWidget, reason: 'back to the step under it');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Check your email'), findsNothing);
    expect(find.text('Join'), findsOneWidget);

    router.push('/code');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close').last);
    await tester.pumpAndSettle();
    expect(find.byType(AuthLayout), findsNothing);
    expect(find.text('The welcome page'), findsOneWidget);
  });

  testWidgets('opened on its own, or on a phone, it is the whole page', (tester) async {
    await show(tester, start: '/sign-in');
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.byTooltip('Close'), findsNothing);
    expect(tester.getSize(find.byType(AuthLayout)).width, 1280);

    final router = await show(tester, width: 600);
    router.push('/sign-in');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close'), findsNothing);
    expect(tester.getSize(find.byType(AuthLayout)).width, 600);
  });

  group('with a page to open under it (the app opens the Welcome page)', () {
    Future<GoRouter> reload(WidgetTester tester, {required double width}) async {
      final size = Size(width, 900);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(initialLocation: '/sign-in?next=%2Fgyms', routes: [
        GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('The welcome page'))),
        GoRoute(
          path: '/sign-in',
          pageBuilder: (_, s) => AuthSheetPage<void>(
            key: s.pageKey,
            under: '/',
            location: s.uri.toString(),
            child: AuthLayout(side: AuthSide.signIn, title: 'Sign in', children: [Text('next ${s.uri.queryParameters['next']}')]),
          ),
        ),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MediaQuery(
        data: MediaQueryData(size: size, disableAnimations: true),
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ));
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets('reloaded on a computer: the panel over the Welcome page, as from it; Close goes back to it', (tester) async {
      await reload(tester, width: 1280);
      expect(find.text('The welcome page'), findsOneWidget);
      expect(tester.getSize(find.byType(AuthLayout)).width, AuthLayout.sheetWidth);
      expect(find.text('next /gyms'), findsOneWidget, reason: 'where they were going stays');

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(AuthLayout), findsNothing);
      expect(find.text('The welcome page'), findsOneWidget);
    });

    testWidgets('reloaded on a phone: still the whole page', (tester) async {
      await reload(tester, width: 600);
      expect(find.text('The welcome page'), findsNothing);
      expect(tester.getSize(find.byType(AuthLayout)).width, 600);
    });
  });
}
