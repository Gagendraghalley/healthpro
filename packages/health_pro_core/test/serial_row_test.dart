import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';

/// Every list numbers its rows as the data grid does; a phone's has no room.
void main() {
  final rows = [for (var n = 1; n <= 23; n++) n];
  final lists = <String, Widget>{
    'PosTable': PosTable<int>(
        noun: 'row', rows: rows, columns: const [PosColumn('Row')], band: (n) => n <= 5 ? 'A' : 'B', bandTotal: (_) => '', row: (n, wide, full) => Text('n$n')),
    'PagedList': PagedList(
        items: rows.indexed.toList(),
        builder: (_, page) => Column(children: [for (final (i, n) in page) SerialRow(serial: i + 1, child: Text('n$n'))])),
    'DetailRows': DetailRows([for (final n in rows) DetailRow(title: 'n$n')]),
  };

  Future<void> show(WidgetTester tester, Widget child, double width) async {
    tester.view.physicalSize = Size(width, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: Scaffold(body: SingleChildScrollView(key: UniqueKey(), child: child))));
  }

  for (final MapEntry(key: name, value: list) in lists.entries) {
    testWidgets('$name: numbered from 1, on across pages and bands', (tester) async {
      for (final width in [1000.0, 600.0]) {
        await show(tester, list, width);
        expect((find.text('1').evaluate().length, find.text('9').evaluate().length), (1, 1), reason: '$width');
        await tester.tap(find.byTooltip('Next page'));
        await tester.pumpAndSettle();
        expect(find.text('1'), findsNothing);
        expect(tester.getCenter(find.text('11')).dy, closeTo(tester.getCenter(find.text('n11')).dy, 1), reason: 'beside its row');
      }
      await show(tester, list, 360);
      expect(find.text('1'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('figures that add up have no numbers', (tester) async {
    await show(tester, const DetailRows([DetailLine('In', 'Nu. 9'), DetailLine('Out', 'Nu. 4')]), 1000);
    expect(find.byType(SerialBadge), findsNothing);
  });
}
