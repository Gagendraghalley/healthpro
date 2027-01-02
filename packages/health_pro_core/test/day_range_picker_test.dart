import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';

void main() {
  Future<List<DateTimeRange?>> open(WidgetTester tester, {Size size = const Size(1280, 800), bool dark = false}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final got = <DateTimeRange?>[];
    await tester.pumpWidget(MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => got.add(await pickDayRange(context,
              first: DateTime(2024, 3, 10), last: DateTime(2027, 1, 20), initial: DateTimeRange(start: DateTime(2027), end: DateTime(2027, 1, 20)))),
          child: const Text('go'),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    return got;
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  for (final (size, dark) in [(const Size(1280, 800), false), (const Size(390, 800), true), (const Size(320, 640), false)]) {
    testWidgets('a window, not the whole screen, at ${size.width}', (tester) async {
      await open(tester, size: size, dark: dark);
      final window = tester.getSize(find.descendant(of: find.byType(Dialog), matching: find.byType(Material)).first);
      expect(window.width, lessThanOrEqualTo(400));
      expect(window.height, lessThan(size.height));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the first day, then the last, over two months', (tester) async {
    final got = await open(tester);
    await tap(tester, find.byTooltip('Previous month'));
    await tap(tester, find.text('15'));
    expect(find.text('15 Dec 2026'), findsOneWidget);
    await tap(tester, find.byTooltip('Next month'));
    await tap(tester, find.text('5'));
    await tap(tester, find.text('Show'));
    expect(got, [DateTimeRange(start: DateTime(2026, 12, 15), end: DateTime(2027, 1, 5))]);
  });

  testWidgets('an earlier second day starts again; one day alone is enough; days to come are off', (tester) async {
    final got = await open(tester);
    await tap(tester, find.text('12'));
    await tap(tester, find.text('8'));
    await tap(tester, find.text('25'));
    await tap(tester, find.text('Show'));
    expect(got, [DateTimeRange(start: DateTime(2027, 1, 8), end: DateTime(2027, 1, 8))]);
  });

  testWidgets('another year from its name, kept within the days allowed', (tester) async {
    final got = await open(tester);
    await tap(tester, find.text('January 2027'));
    await tap(tester, find.text('2024'));
    expect(find.text('March 2024'), findsOneWidget, reason: 'nothing before it');
    expect(tester.widget<IconButton>(find.ancestor(of: find.byIcon(Icons.chevron_left_rounded), matching: find.byType(IconButton))).onPressed, isNull);
    await tap(tester, find.text('Cancel'));
    expect(got, [null]);
  });
}
