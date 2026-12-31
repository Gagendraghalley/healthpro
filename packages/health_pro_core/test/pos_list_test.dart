import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';

void main() {
  testWidgets('a back-office table: bands, sorting up, down and back, and ten at a time', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: SingleChildScrollView(
        child: PosTable<int>(
          noun: 'number',
          rows: [for (var n = 1; n <= 60; n++) n],
          columns: [PosColumn('Number', sortBy: (n) => n), PosColumn('Tens', width: 90, sortBy: (n) => n ~/ 10)],
          band: (n) => n <= 30 ? 'Small' : 'Big',
          bandTotal: (list) => 'sum ${list.fold(0, (a, b) => a + b)}',
          row: (n, wide, full) => SizedBox(height: 30, child: Text('n$n')),
        ),
      ),
    ));
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect((find.text('30 numbers').evaluate().length, find.text('sum 465').evaluate().length), (1, 1), reason: 'whole bands, though ten show');
    expect((find.text('n10').evaluate().length, find.text('n11').evaluate().length), (1, 0));
    await tester.ensureVisible(find.byTooltip('Last page'));
    await tester.tap(find.byTooltip('Last page'));
    await tester.pump();
    expect(find.text('n60'), findsOneWidget);
    expect(find.text('30 numbers'), findsOneWidget, reason: 'its band is named again on this page');
    await tester.ensureVisible(find.text('TENS'));
    await tester.tap(find.text('TENS'));
    await tester.pump();
    expect(find.text('Small'), findsNothing);
    await tester.tap(find.text('TENS'));
    await tester.pump();
    expect(top('n60'), lessThan(top('n50')));
    expect(top('n50'), lessThan(top('n51')), reason: 'the same ten: as they came');
    await tester.tap(find.text('TENS'));
    await tester.pump();
    expect(top('Small'), lessThan(top('n1')));
    expect(tester.takeException(), isNull);
  });

  testWidgets("a band's total: at the right, or under its name with large text on a phone", (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    for (final (width, scale) in [(1200.0, 1.0), (360.0, 2.0)]) {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: MediaQueryData(size: Size(width, 800), textScaler: TextScaler.linear(scale)),
          child: SingleChildScrollView(
            child: PosTable<int>(
              noun: 'line',
              rows: const [1],
              columns: const [PosColumn('Number')],
              band: (_) => 'Dec 2026',
              bandTotal: (_) => 'Nu. 15,300',
              row: (n, wide, full) => Text('n$n'),
            ),
          ),
        ),
      ));
      final name = tester.getRect(find.text('Dec 2026')), total = tester.getRect(find.text('Nu. 15,300'));
      if (width > 1000) {
        expect(total.right, closeTo(width - 1 - 14 - PosTable.openWidth, 2), reason: 'over its column');
      } else {
        expect(total.top, greaterThanOrEqualTo(name.bottom));
      }
      expect(tester.takeException(), isNull);
    }
  });
}
