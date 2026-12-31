import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';

// A table's column names stay in sight while its page scrolls.
void main() {
  final rows = [for (var n = 1; n <= 10; n++) n];
  final grid = DataGrid<int>(rows: rows, noun: 'numbers', columns: [
    GridColumn(key: 'n', label: 'Number', sortBy: (n) => n, cell: (_, n) => SizedBox(height: 90, child: Text('n$n'))),
  ]);
  final table = PosTable<int>(
      noun: 'number', rows: rows, columns: [PosColumn('Number', sortBy: (n) => n)], band: (_) => 'All', bandTotal: (_) => '', row: (n, wide, full) => SizedBox(height: 90, child: Text('n$n')));

  for (final (name, child) in [('DataGrid', grid), ('PosTable', table)]) {
    // In the menu's frame the page starts a little below the window's top.
    for (final (dark, frame) in [(false, 0.0), (true, 0.0), (false, 12.0), (false, 40.0)]) {
      testWidgets('$name (${dark ? 'dark' : 'light'}, page at $frame): under the bar, pressed there, and gone with its table', (tester) async {
        tester.view.physicalSize = const Size(1000, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final scroll = ScrollController();
        addTearDown(scroll.dispose);
        await tester.pumpWidget(MaterialApp(
          theme: dark ? AppTheme.dark : AppTheme.light,
          home: Padding(padding: EdgeInsets.only(top: frame), child: Scaffold(
            extendBodyBehindAppBar: true,
            appBar: AppBar(title: const Text('Page')),
            body: Builder(
                builder: (context) => ListView(
                    controller: scroll,
                    padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
                    children: [const SizedBox(height: 200), child, const SizedBox(height: 1500)])),
          )),
        ));
        await tester.pumpAndSettle();
        final names = find.text('NUMBER');
        final bar = tester.getBottomLeft(find.byType(AppBar)).dy;
        final before = tester.getTopLeft(names).dy;
        expect(before, greaterThan(bar + 200));
        scroll.jumpTo(100);
        await tester.pump();
        expect(tester.getTopLeft(names).dy, closeTo(before - 100, 0.1), reason: 'not at the top yet: it moves with the page');
        scroll.jumpTo(600);
        await tester.pump();
        final pinned = tester.getTopLeft(names).dy;
        expect(pinned, inInclusiveRange(bar + 8, bar + 42), reason: 'all of it under the bar');
        expect(tester.getTopLeft(find.text('n1')).dy, lessThan(bar));
        scroll.jumpTo(700);
        await tester.pump();
        expect(tester.getTopLeft(names).dy, closeTo(pinned, 0.1));
        // Sorts from where it is now: down, the second time.
        await tester.tap(names);
        await tester.pumpAndSettle();
        await tester.tap(names);
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(find.text('n10')).dy, lessThan(tester.getTopLeft(find.text('n1')).dy));
        expect(tester.getTopLeft(names).dy, closeTo(pinned, 0.1));
        scroll.jumpTo(1600);
        await tester.pump();
        expect(names.evaluate().isEmpty || tester.getBottomLeft(names).dy < bar, isTrue, reason: 'its table is gone');
        expect(tester.takeException(), isNull);
      });
    }
  }
}
