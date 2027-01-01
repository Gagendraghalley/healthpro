import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

/// The keys that move between tabs: shown on every tab but the open one.
void main() {
  void computer(WidgetTester tester, {double width = 1280}) {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> digit(WidgetTester tester, LogicalKeyboardKey key, String character) async {
    await tester.sendKeyEvent(key, character: character);
    await tester.pumpAndSettle();
  }

  Finder cap(String keys) => find.byWidgetPredicate((w) => w is Keycaps && w.keys == keys);

  Widget page() {
    final search = TextEditingController();
    var first = 0, second = 0;
    return MaterialApp(
      theme: AppTheme.light,
      home: StatefulBuilder(
        builder: (context, set) => PageShortcuts(
          title: 'A page',
          shortcuts: const [],
          child: Scaffold(
            body: Column(children: [
              ViewTabs<int>(
                selected: first,
                onChanged: (v) => set(() => first = v),
                tabs: const [
                  ViewTab(value: 0, label: 'Bookings', icon: Icons.event),
                  ViewTab(value: 1, label: 'People', icon: Icons.group),
                ],
              ),
              Text('view $first, filter $second'),
              PosFinder(
                search: search,
                hint: 'Name',
                onSearch: () {},
                secondTabs: true,
                tabs: [
                  for (final (i, l) in ['All', 'Paid', 'Owing'].indexed)
                    PosCategoryTab(label: l, selected: second == i, onTap: () => set(() => second = i)),
                ],
              ),
            ]),
          ),
        ),
      ),
    );
  }

  testWidgets('a digit opens a tab, Shift and a digit one of the second row; the open tab shows no key', (tester) async {
    computer(tester);
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    expect(cap('1'), findsNothing);
    expect(cap('2'), findsOneWidget);
    expect(cap('Shift 1'), findsNothing);
    expect(cap('Shift 3'), findsOneWidget);

    await digit(tester, LogicalKeyboardKey.digit2, '2');
    expect(find.text('view 1, filter 0'), findsOneWidget);
    expect(cap('1'), findsOneWidget);
    expect(cap('2'), findsNothing);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await digit(tester, LogicalKeyboardKey.digit3, '#');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(find.text('view 1, filter 2'), findsOneWidget);

    // Typed in the search, a digit is only a digit.
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1, character: '1');
    await tester.pumpAndSettle();
    expect(find.text('view 1, filter 2'), findsOneWidget);

    // ? lists them, and under it they stop.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
    await tester.pumpAndSettle();
    expect(find.text('Keyboard shortcuts'), findsOneWidget);
    expect(find.text('Tabs on the page'), findsOneWidget);
    await digit(tester, LogicalKeyboardKey.digit1, '1');
    expect(find.text('view 1, filter 2'), findsOneWidget);
  });

  testWidgets('a phone shows no keys', (tester) async {
    computer(tester, width: 390);
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    expect(find.byType(Keycaps), findsNothing);
  });

  testWidgets('a tab opened by its key comes into sight', (tester) async {
    computer(tester);
    var at = 0;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 300,
            height: 42,
            child: StatefulBuilder(
              builder: (context, set) => TabKeys(
                tabs: [for (var i = 0; i < 9; i++) PosCategoryTab(label: 'Tab $i', selected: at == i, onTap: () => set(() => at = i))],
              ),
            ),
          ),
        ),
      ),
    ));
    await digit(tester, LogicalKeyboardKey.digit8, '8');
    expect(at, 7);
    final row = tester.getRect(find.byType(SingleChildScrollView)), tab = tester.getRect(find.text('Tab 7'));
    expect(tab.left >= row.left && tab.right <= row.right, isTrue);
    await digit(tester, LogicalKeyboardKey.digit1, '1');
    expect(tester.getRect(find.text('Tab 0')).left >= row.left, isTrue);
  });

  testWidgets('Alt and a digit open the pages side by side at the top', (tester) async {
    computer(tester);
    const tabs = [
      NavDestination(label: 'Bank', icon: Icons.account_balance_outlined, route: '/bank'),
      NavDestination(label: 'Cash', icon: Icons.payments_outlined, route: '/cash'),
    ];
    final router = GoRouter(initialLocation: '/bank', routes: [
      for (final t in tabs)
        GoRoute(path: t.route!, builder: (_, __) => Scaffold(body: Column(children: [PageTabs(tabs: tabs, location: t.route!), Text('at ${t.route}')]))),
    ]);
    await tester.pumpWidget(MaterialApp.router(theme: AppTheme.light, routerConfig: router));
    await tester.pump(const Duration(seconds: 1));
    final (one, two) = (pageTabKeys[0].label, pageTabKeys[1].label);
    expect(cap(one), findsNothing);
    expect(cap(two), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(find.text('at /cash'), findsOneWidget);
    expect(cap(one), findsOneWidget);
  });

  testWidgets('a confirmation: Ctrl Enter does it, Esc leaves it, and the window under answers neither', (tester) async {
    computer(tester);
    var saved = 0;
    bool? sure;
    late BuildContext at;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: Builder(builder: (context) {
        at = context;
        return SubmitButton('Save', onPressed: () => saved++);
      })),
    ));
    Future<void> submit() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
    }

    confirmAction(at, title: 'Remove it?', confirmLabel: 'Remove', destructive: true).then((v) => sure = v);
    await tester.pumpAndSettle();
    await submit();
    expect((sure, saved), (true, 0));
    confirmAction(at, title: 'Remove it?', confirmLabel: 'Remove', destructive: true).then((v) => sure = v);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect((sure, saved), (false, 0));
    await submit();
    expect(saved, 1);
  });
}
