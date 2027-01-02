import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

/// A stand-in service: its pages under `/<key>`, a heading over the second;
/// [setUp] false for one they only could start.
class _Service extends HealthProModule {
  @override
  final String key;
  @override
  final String name;
  final bool setUp;

  /// Whether it has pages for a phone's bottom bar.
  final bool onPhone;

  const _Service(this.key, this.name, {this.setUp = true, this.onPhone = false});

  @override
  String get description => 'The $name service';
  @override
  IconData get icon => Icons.storefront_rounded;
  @override
  List<String> get basePaths => ['/$key'];

  @override
  ServiceNav? navigation(WidgetRef ref, String location) => ServiceNav(
        key: key,
        name: name,
        icon: icon,
        color: BrandColors.green,
        tagline: 'Owner',
        homeRoute: '/$key',
        isSetUp: setUp,
        phonePages: [
          if (onPhone) ...[
            NavDestination(label: name, icon: Icons.home_rounded, route: '/$key', exact: true),
            NavDestination(label: '$name list', icon: Icons.list_rounded, route: '/$key/orders'),
          ],
        ],
        sections: [
          NavSection(items: [NavDestination(label: '$name home', icon: Icons.home_rounded, route: '/$key', exact: true)]),
          NavSection(title: 'Work', items: [NavDestination(label: '$name orders', icon: Icons.list_rounded, route: '/$key/orders')]),
        ],
        actions: [ServiceAction(label: 'New $name order', icon: Icons.add_rounded, route: '/$key/orders')],
        // Its reports page keeps the shortcuts out of the bar.
        actionsInBar: location != '/$key/reports',
      );

  /// One customer, Pema Dorji, for the search in the bar.
  @override
  Future<List<SearchHit>> search(Ref ref, String query) async => [
        if (searchWords(query).every('pema dorji'.contains))
          SearchHit(
              title: 'Pema Dorji', subtitle: '$name customer', icon: Icons.person, route: '/$key/pema', group: 'Customers'),
      ];
}

/// The platform's frame with [services], a stand-in page at every path.
Future<GoRouter> showShell(WidgetTester tester, List<HealthProModule> services,
    {String at = '/home', Size size = const Size(1440, 1000), bool team = false}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: at,
    routes: [
      ShellRoute(
        builder: (_, state, child) => AppShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(path: '/:a', builder: (_, s) => AppPage(title: 'Page ${s.uri.path}', body: const SizedBox())),
          GoRoute(path: '/:a/:b', builder: (_, s) => AppPage(title: 'Page ${s.uri.path}', body: const SizedBox())),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      currentUserIdProvider.overrideWithValue('u1'),
      currentEmailProvider.overrideWithValue('pema@sportshub.bt'),
      enabledModulesProvider.overrideWith((ref) async => services),
      myProfileProvider.overrideWith((ref) async => Profile.fromJson({'id': 'u1', 'full_name': 'Pema Dorji'})),
      myAccessProvider.overrideWith((ref) async => PlatformAccess(isSuperAdmin: team, isActive: true, permissions: const {})),
      pendingVenuesProvider.overrideWith((ref) async => const []),
      myVenuesProvider.overrideWith((ref) async => const []),
      unreadCountProvider.overrideWithValue(3),
    ],
    child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
  ));
  await tester.pumpAndSettle();
  return router;
}

Finder inMenu(String text) => find.descendant(of: find.byType(PlatformSidebar), matching: find.text(text));

bool selected(WidgetTester tester, String label) =>
    tester.widget<SideNavTile>(find.ancestor(of: inMenu(label), matching: find.byType(SideNavTile))).selected;

/// A space in the menu's rail, by its full name (its tooltip).
Finder inRail(String name) => find.descendant(of: find.byType(PlatformSidebar), matching: find.byTooltip(name));

void main() {
  const shop = _Service('shop', 'Shop');
  const cafe = _Service('cafe', 'Cafe');

  testWidgets('the super admin: Home, then each service, then Administration, down the rail', (tester) async {
    await showShell(tester, const [shop, _Service('cafe', 'Cafe', setUp: false)], team: true);
    final rail = ['Home', 'Shop', 'Cafe', 'Health Pro admin'];
    for (final name in rail) {
      expect(inRail(name), findsOneWidget, reason: name);
    }
    for (var i = 1; i < rail.length; i++) {
      expect(tester.getCenter(inRail(rail[i - 1])).dy, lessThan(tester.getCenter(inRail(rail[i])).dy), reason: rail[i]);
    }
    expect(inMenu('Admin'), findsOneWidget, reason: 'Administration, short under its icon');
    // On Overview, Home is the space open: its pages beside the rail.
    for (final label in ['Overview', 'Modules']) {
      expect(inMenu(label), findsOneWidget, reason: label);
    }
    expect(inMenu('My dashboard'), findsNothing, reason: 'not in the menu');
    expect(selected(tester, 'Overview'), isTrue);
    expect(find.descendant(of: find.byType(PlatformSidebar), matching: find.text('Developed by Innovates', findRichText: true)),
        findsOneWidget, reason: 'the company, at the foot');
    expect(inMenu('Pema Dorji'), findsNothing, reason: 'who is signed in is at the top right');
  });

  testWidgets("anyone else: only what they've been given", (tester) async {
    await showShell(tester, const [shop, _Service('cafe', 'Cafe', setUp: false)], at: '/shop');
    for (final label in ['Overview', 'Modules']) {
      expect(inMenu(label), findsNothing, reason: "$label: the super admin's");
    }
    expect(inMenu('My dashboard'), findsNothing, reason: 'not in the menu');
    expect(inMenu('Notifications'), findsNothing, reason: 'the bell at the top');
    expect(inRail('Shop'), findsOneWidget, reason: 'a service they work in');
    expect(inRail('Cafe'), findsNothing, reason: 'one they could only start');
    expect(inRail('Health Pro admin'), findsNothing, reason: 'not on the team');
  });

  testWidgets('visitors get the page alone', (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [currentUserIdProvider.overrideWithValue(null)],
      child: const MaterialApp(home: AppShell(location: '/home', child: Text('the page'))),
    ));
    expect(find.byType(PlatformSidebar), findsNothing);
    expect(find.text('the page'), findsOneWidget);
  });

  testWidgets('a service shows its New button only on the pages it chooses', (tester) async {
    await showShell(tester, const [shop, cafe], at: '/cafe/orders');
    expect(find.text('New'), findsOneWidget);
    await showShell(tester, const [shop, cafe], at: '/cafe/reports');
    expect(find.text('New'), findsNothing);
  });

  testWidgets("the page's service is the one raised, its pages beside the rail; choosing another goes to its first page",
      (tester) async {
    final router = await showShell(tester, const [shop, cafe], at: '/cafe/orders');
    expect(inMenu('Cafe orders'), findsOneWidget, reason: 'open with its page, its group too');
    expect(selected(tester, 'Cafe orders'), isTrue);
    expect(selected(tester, 'Cafe home'), isFalse, reason: 'exact: the home is only its own page');
    expect(inMenu('Shop orders'), findsNothing, reason: "another service's pages aren't listed");
    // The page knows its service: its name over the title, its shortcuts.
    expect(find.text('Cafe'), findsWidgets);
    expect(find.text('New'), findsOneWidget);

    await tester.tap(inRail('Shop'));
    // The knob glides to it and its lines come in one after another.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 40));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/shop');
    expect(selected(tester, 'Shop home'), isTrue);
    expect(inMenu('Cafe home'), findsNothing, reason: 'gone, not just hidden');

    // Going to another of its pages keeps it open.
    await tester.tap(inMenu('Work'));
    await tester.pumpAndSettle();
    await tester.tap(inMenu('Shop orders'));
    await tester.pumpAndSettle();
    expect(selected(tester, 'Shop orders'), isTrue);
  });

  testWidgets('a service opens from its line, and the one open closes', (tester) async {
    await showShell(tester, const [shop, cafe], at: '/cafe');
    await tester.tap(inMenu('Shop'));
    await tester.pumpAndSettle();
    // Its groups start closed too.
    expect(inMenu('Shop orders'), findsNothing);
    await tester.tap(inMenu('Work'));
    await tester.pumpAndSettle();
    expect(inMenu('Shop orders'), findsOneWidget);
    expect(inMenu('Cafe orders'), findsNothing);
    await tester.tap(inMenu('Shop orders'));
    await tester.pumpAndSettle();
    expect(selected(tester, 'Shop orders'), isTrue);
  });

  testWidgets('twenty services: as many as fit in the rail, the rest under More, the open one always shown', (tester) async {
    final many = [for (var i = 1; i <= 20; i++) _Service('s$i', 'Service $i')];
    final router = await showShell(tester, many, at: '/s17/orders');
    expect(inRail('Service 17'), findsOneWidget, reason: 'open with its page, brought into the rail');
    expect(inRail('Service 18'), findsNothing, reason: 'under More');
    expect(inMenu('Service 17 orders'), findsOneWidget);
    expect(find.descendant(of: find.byType(PlatformSidebar), matching: find.textContaining('orders')), findsOneWidget,
        reason: "only the open service's pages");
    await tester.tap(find.byTooltip('More services'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Service 18').last);
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/s18');
    expect(inRail('Service 18'), findsOneWidget);
  });

  testWidgets('folded, the menu is icons; a service opens its pages beside it', (tester) async {
    await showShell(tester, const [shop, cafe], at: '/shop', team: true);
    await tester.tap(find.byTooltip('Collapse menu'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(PlatformSidebar)).width, sideMenuFoldedWidth);
    expect(inMenu('Overview'), findsNothing);
    await tester.tap(find.byTooltip('Cafe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cafe orders').last);
    await tester.pumpAndSettle();
    expect(find.text('Page /cafe/orders'), findsOneWidget);
    await tester.tap(find.byTooltip('Expand menu'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(PlatformSidebar)).width, sideMenuWidth);
  });

  testWidgets("the menu's heart has the logo's moving light; none with less motion", (tester) async {
    final light = find.descendant(of: find.descendant(of: find.byType(PlatformSidebar), matching: find.byType(LogoBeam)), matching: find.byType(CustomPaint));
    await showShell(tester, const [shop], at: '/shop');
    expect(light, findsNothing);
    debugLogoBeamStill = false;
    addTearDown(() => debugLogoBeamStill = true);
    tester.element(find.byType(LogoBeam)).markNeedsBuild();
    await tester.pump();
    expect(light, findsOneWidget);
    expect(tester.getSize(find.byType(LogoBeam)), const Size(40, 40));
  });

  testWidgets('[ folds the menu; a panel beside a list folds it too, until it closes', (tester) async {
    await showShell(tester, const [shop], at: '/shop');
    double width() => tester.getSize(find.byType(PlatformSidebar)).width;
    Future<void> bracket() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.bracketLeft, character: '[');
      await tester.pumpAndSettle();
    }

    expect(find.descendant(of: find.byType(PlatformSidebar), matching: find.text('[')), findsOneWidget);
    await bracket();
    expect(width(), sideMenuFoldedWidth);
    await bracket();
    expect(width(), sideMenuWidth);

    final container = ProviderScope.containerOf(tester.element(find.byType(PlatformSidebar)));
    final menu = container.read(sideMenuFoldProvider.notifier);
    final panel = Object();
    menu.panelOpened(panel);
    await tester.pumpAndSettle();
    expect(width(), sideMenuFoldedWidth);
    expect(container.read(sideMenuCollapsedProvider), isFalse, reason: 'how it was left is kept');
    await bracket();
    expect(width(), sideMenuWidth, reason: 'opened out beside the panel');
    await bracket();
    menu.panelClosed(Object());
    await tester.pumpAndSettle();
    expect(width(), sideMenuFoldedWidth, reason: "another page's panel");
    menu.panelClosed(panel);
    await tester.pumpAndSettle();
    expect(width(), sideMenuWidth, reason: 'as it was');
  });

  testWidgets("the Health Pro team get Administration, as a section like a service's", (tester) async {
    await showShell(tester, const [shop], at: '/admin', team: true);
    expect(inRail('Health Pro admin'), findsOneWidget);
    expect(inMenu('Health Pro admin'), findsOneWidget, reason: 'its name over its pages');
    expect(selected(tester, 'Admin home'), isTrue, reason: 'open with its page');
    expect(inMenu('Users'), findsOneWidget);
  });

  testWidgets('every page in the frame ends its bar with the bell and the account menu; light or dark is at the side',
      (tester) async {
    for (final team in [false, true]) {
      await showShell(tester, const [shop], at: '/shop', team: team);
      final bar = find.byType(AppBar);
      final bell = find.descendant(of: bar, matching: find.byTooltip('Notifications, 3 unread'));
      expect(bell, findsOneWidget, reason: 'team: $team');
      expect(find.descendant(of: bar, matching: find.byType(ThemeSideSwitch)), findsNothing, reason: 'not in the bar');
      final side = find.byType(ThemeSideSwitch);
      expect(side, findsOneWidget, reason: 'team: $team');
      final window = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(tester.getTopRight(side).dx, greaterThan(window.width - 30), reason: 'on the right edge');
      expect(tester.getCenter(side).dy, closeTo(window.height / 2, 2), reason: 'half way down');
      await tester.tap(find.descendant(of: bar, matching: find.byTooltip('Account and settings')));
      await tester.pumpAndSettle();
      for (final item in ['Pema Dorji', 'pema@sportshub.bt', 'Account', 'Sign out']) {
        expect(find.text(item), findsWidgets, reason: item);
      }
      for (final gone in ['Light', 'Dark', 'Match device']) {
        expect(find.text(gone), findsNothing, reason: '$gone: the bar has the switch');
      }
      await tester.tapAt(const Offset(700, 600));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: bar, matching: find.byTooltip('Notifications, 3 unread')));
      await tester.pumpAndSettle();
      expect(find.text('Page /notifications'), findsOneWidget, reason: 'the bell opens Notifications');
    }
  });

  testWidgets('on a phone the menu is a drawer, opened from the page bar', (tester) async {
    await showShell(tester, const [shop], at: '/shop', size: const Size(390, 844));
    expect(find.byType(PlatformSidebar), findsNothing);
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    // Shop is open: the page is one of its own.
    await tester.tap(inMenu('Work'));
    await tester.pumpAndSettle();
    expect(inMenu('Shop orders'), findsOneWidget);
    await tester.tap(inMenu('Shop orders'));
    await tester.pumpAndSettle();
    expect(find.text('Page /shop/orders'), findsOneWidget);
    expect(find.byType(PlatformSidebar), findsNothing, reason: 'the drawer closed');
  });

  testWidgets('on a phone the most used pages are at the bottom, and More opens the menu', (tester) async {
    await showShell(tester, const [_Service('shop', 'Shop', onPhone: true)], at: '/shop', size: const Size(390, 844));
    Finder inBar(String text) => find.descendant(of: find.byType(PhoneMenuBar), matching: find.text(text));
    expect(find.descendant(of: find.byType(AppBar), matching: find.byTooltip('Menu')), findsNothing, reason: 'More has it');
    await tester.tap(inBar('Shop list'));
    await tester.pumpAndSettle();
    expect(find.text('Page /shop/orders'), findsOneWidget);
    await tester.tap(inBar('More'));
    await tester.pumpAndSettle();
    expect(find.byType(PlatformSidebar), findsOneWidget);
  });

  testWidgets('a page further in, the keyboard and a computer have no bottom bar', (tester) async {
    const s = _Service('shop', 'Shop', onPhone: true);
    await showShell(tester, const [s], at: '/shop/pema', size: const Size(390, 844));
    expect(find.byType(PhoneMenuBar), findsNothing);
    expect(find.byTooltip('Menu'), findsOneWidget);
    await showShell(tester, const [s], at: '/shop');
    expect(find.byType(PhoneMenuBar), findsNothing);
    await showShell(tester, const [s], at: '/shop', size: const Size(390, 844));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(find.text('More'), findsNothing);
  });

  test('the bottom bar: the first service, the first of the others, then what fits', () {
    ServiceNav nav(String key, int n) => ServiceNav(key: key, name: key, icon: Icons.add, color: Colors.red, sections: const [], phonePages: [
          for (var i = 1; i <= n; i++) NavDestination(label: '$key$i', icon: Icons.add, route: '/$key/$i'),
        ]);
    List<String> bar(List<ServiceNav> all) => [for (final d in phoneBarPages(all)) d.label];
    expect(bar([nav('g', 3), nav('s', 3), nav('o', 0)]), ['g1', 'g2', 'g3', 's1']);
    expect(bar([nav('g', 1), nav('s', 4)]), ['g1', 's1', 's2', 's3']);
    expect(bar([nav('s', 4)]), ['s1', 's2', 's3', 's4']);
    expect(bar([nav('g', 1)]), isEmpty);
    expect(bar(const []), isEmpty);
  });

  testWidgets("in the phone's drawer, choosing a space keeps the drawer open on its pages", (tester) async {
    final router = await showShell(tester, const [shop, cafe], at: '/shop', size: const Size(390, 844));
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    expect(inRail('Shop'), findsOneWidget);
    await tester.tap(inRail('Cafe'));
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/cafe');
    expect(inMenu('Cafe home'), findsOneWidget, reason: 'still open, on its pages');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a page in the frame on a phone opens the menu from its bar', (tester) async {
    var opened = 0;
    await tester.pumpWidget(ProviderScope(
      // The bar's bell and account menu.
      overrides: [
        unreadCountProvider.overrideWithValue(0),
        myProfileProvider.overrideWith((ref) async => Profile.fromJson({'id': 'u1', 'full_name': 'Pema Dorji'})),
      ],
      child: MaterialApp(
        home: AppShellScope(openMenu: () => opened++, child: const AppPage(title: 'Page', body: SizedBox())),
      ),
    ));
    await tester.tap(find.byTooltip('Menu'));
    expect(opened, 1);
  });

  testWidgets('a page with somewhere to go back to keeps its back button', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: AppShellScope(
        openMenu: () {},
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AppPage(title: 'Deeper', body: SizedBox())),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(BackButton), findsOneWidget);
    expect(find.byTooltip('Menu'), findsNothing);
  });

  group('the search in the bar', () {
    Finder results() => find.byType(GlobalSearchDialog);
    Finder inResults(String text) => find.descendant(of: results(), matching: find.text(text, findRichText: true));

    Future<void> type(WidgetTester tester, String text) async {
      await tester.enterText(find.descendant(of: results(), matching: find.byType(TextField)), text);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
    }

    testWidgets("finds the menu's pages and shortcuts, and opens one", (tester) async {
      // Wide enough for New, Ask AI and the icons beside a centred search (the
      // test font draws every letter full width).
      await showShell(tester, const [shop, cafe], at: '/shop', size: const Size(1800, 1000));
      final box = tester.getCenter(find.byType(GlobalSearchBox)).dx;
      expect(box, closeTo(tester.getCenter(find.byType(AppBar)).dx, 1), reason: 'in the middle of the bar');
      expect(box, greaterThan(tester.getCenter(find.text('Page /shop')).dx), reason: 'after the title');
      expect(box, lessThan(tester.getCenter(find.text('New')).dx), reason: 'before New and the icons');
      await tester.tap(find.text('Search anything…'));
      await tester.pumpAndSettle();
      expect(results(), findsOneWidget);
      expect(inResults('New Shop order'), findsOneWidget, reason: 'with nothing typed, the shortcuts');
      await type(tester, 'orders');
      expect(inResults('Shop orders'), findsOneWidget);
      expect(inResults('Cafe orders'), findsOneWidget);
      expect(inResults('Users'), findsNothing);
      await tester.tap(inResults('Cafe orders'));
      await tester.pumpAndSettle();
      expect(results(), findsNothing);
      expect(find.text('Page /cafe/orders'), findsOneWidget);
    });

    testWidgets('finds what the services hold; the arrows choose and Enter opens', (tester) async {
      await showShell(tester, const [shop], at: '/shop');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(results(), findsOneWidget, reason: 'Ctrl K opens it');
      await type(tester, 'dorji');
      expect(inResults('CUSTOMERS'), findsOneWidget);
      expect(inResults('Pema Dorji'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('Page /shop/pema'), findsOneWidget);

      await tester.tap(find.text('Search anything…'));
      await tester.pumpAndSettle();
      await type(tester, 'shop');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('Page /shop/orders'), findsOneWidget, reason: 'the second: Shop home, then Shop orders');
    });

    testWidgets("the team find Administration's pages; nothing found says so", (tester) async {
      await showShell(tester, const [shop], at: '/shop', team: true);
      await tester.tap(find.text('Search anything…'));
      await tester.pumpAndSettle();
      await type(tester, 'roles');
      expect(inResults('Roles & permissions'), findsOneWidget);
      await type(tester, 'zzzz');
      expect(inResults('Nothing found for "zzzz"'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(results(), findsNothing, reason: 'Esc closes it');
    });

    testWidgets("anyone else doesn't find Administration's pages", (tester) async {
      await showShell(tester, const [shop], at: '/shop');
      await tester.tap(find.text('Search anything…'));
      await tester.pumpAndSettle();
      await type(tester, 'roles');
      expect(inResults('Roles & permissions'), findsNothing);
      expect(inResults('Nothing found for "roles"'), findsOneWidget);
    });

    testWidgets('on a phone it is an icon in the bar', (tester) async {
      await showShell(tester, const [shop], at: '/shop', size: const Size(390, 844));
      expect(find.text('Search anything…'), findsNothing);
      final icon = tester.getCenter(find.byTooltip('Search')).dx;
      expect(icon, greaterThan(tester.getCenter(find.byTooltip('Menu')).dx), reason: 'after the menu button');
      expect(icon, lessThan(tester.getCenter(find.text('Page /shop')).dx), reason: 'at the left, before the title');
      await tester.tap(find.byTooltip('Search'));
      await tester.pumpAndSettle();
      expect(results(), findsOneWidget);
    });

    test('ranks the title starting with the words first; every word has to match', () {
      SearchHit hit(String title, {String? subtitle}) =>
          SearchHit(title: title, subtitle: subtitle, icon: Icons.circle, route: '/', group: 'Pages');
      final hits = [hit('Payments & income'), hit('Payments to confirm'), hit('Income', subtitle: 'Gym'), hit('Members')];
      expect(rankHits(hits, 'income').map((h) => h.title), ['Income', 'Payments & income']);
      expect(rankHits(hits, 'income gym').map((h) => h.title), ['Income']);
      expect(rankHits(hits, 'PAY').map((h) => h.title), ['Payments & income', 'Payments to confirm']);
      expect(rankHits(hits, '   '), isEmpty);
    });

    test('pages and shortcuts keep the 3D icons the menu gives them', () {
      const nav = ServiceNav(
        key: 'gym',
        name: 'Gym',
        icon: Icons.fitness_center,
        color: BrandColors.green,
        homeRoute: '/gym',
        sections: [
          NavSection(items: [NavDestination(label: 'Members', icon: Icons.groups, art: Art3D.person, route: '/gym/members')]),
        ],
        actions: [ServiceAction(label: 'Check in', icon: Icons.qr_code, art: Art3D.checkMark, route: '/gym/check-in')],
      );
      final hits = {for (final h in searchablePages(platformPages: true, services: [nav])) h.title: h.art};
      expect(hits['Members'], Art3D.person);
      expect(hits['Check in'], Art3D.checkMark);
      expect(hits['Overview'], Art3D.house);
      expect(hits['Notifications'], Art3D.bell);
    });
  });

  test('a page is open at its route, under it, but not under what it excludes', () {
    const members = NavDestination(label: 'Members', icon: Icons.groups, route: '/g/members', notUnder: ['/g/members/new']);
    expect(members.isOpenAt('/g/members'), isTrue);
    expect(members.isOpenAt('/g/members/abc'), isTrue);
    expect(members.isOpenAt('/g/members/new'), isFalse);
    expect(members.isOpenAt('/g/membership'), isFalse);
    const staff = NavDestination(label: 'Staff', icon: Icons.badge, route: '/manage/g/staff', alsoUnder: ['/g/staff']);
    expect(staff.isOpenAt('/g/staff/x'), isTrue);
  });

  testWidgets("a page's status shows at the end of its line", (tester) async {
    Future<void> tile(NavStatus? status) => tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: SideNavTile(icon: Icons.wallet, label: 'Cash drawer', onTap: () {}, status: status)),
        ));
    await tile(const NavStatus('Open', on: true));
    expect(find.text('Open'), findsOneWidget);
    await tile(const NavStatus('Closed'));
    expect(find.text('Closed'), findsOneWidget);
    await tile(null);
    expect(find.text('Cash drawer'), findsOneWidget);
    expect(find.text('Open'), findsNothing);
  });
}
