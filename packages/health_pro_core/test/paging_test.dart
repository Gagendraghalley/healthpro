import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';

// Long lists: ten rows at a time, whatever draws them, and every row read.
void main() {
  Future<void> show(WidgetTester tester, Widget child, {double width = 1000}) async {
    tester.view.physicalSize = Size(width, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: Scaffold(body: SingleChildScrollView(child: child))));
    await tester.pumpAndSettle();
  }

  final many = [for (var n = 1; n <= 10000; n++) n];
  Widget table(List<int> rows) => PosTable<int>(
      noun: 'number', rows: rows, columns: [PosColumn('Number', sortBy: (n) => n)], band: (_) => 'All', bandTotal: (_) => '', row: (n, wide, full) => Text('n$n'));
  Widget grid(List<int> rows) => DataGrid<int>(rows: rows, noun: 'numbers', columns: [GridColumn(key: 'n', label: 'Number', cell: (_, n) => Text('n$n'))]);
  Widget list(List<int> rows) => PagedList<int>(items: rows, builder: (_, page) => Column(children: [for (final n in page) Text('n$n')]));
  Widget details(List<int> rows) => DetailRows([for (final n in rows) Text('n$n')]);
  final lists = {'PosTable': table, 'DataGrid': grid, 'PagedList': list, 'DetailRows': details};

  for (final MapEntry(key: name, value: build) in lists.entries) {
    for (final width in [1000.0, 320.0]) {
      testWidgets('$name at $width: 10,000 rows, ten at a time', (tester) async {
        await show(tester, build(many), width: width);
        final rows = find.textContaining(RegExp(r'^n\d+$'));
        expect(rows, findsNWidgets(10));
        expect(find.text('1–10 of 10,000'), findsOneWidget);
        await tester.tap(find.byTooltip('Last page'));
        await tester.pumpAndSettle();
        expect(rows, findsNWidgets(10));
        expect((find.text('n9991').evaluate().length, find.text('n10000').evaluate().length), (1, 1));
        expect(find.text('9,991–10,000 of 10,000'), findsOneWidget);
        await tester.tap(find.byTooltip('Previous page'));
        await tester.pumpAndSettle();
        expect(find.text('n9990'), findsOneWidget);
        await tester.tap(find.byTooltip('First page'));
        await tester.pumpAndSettle();
        expect(find.text('n1'), findsOneWidget);
        expect(tester.takeException(), isNull);
        // Ten or fewer: no pages to turn.
        await show(tester, build(many.take(10).toList()), width: width);
        expect(find.byTooltip('Next page'), findsNothing);
      });
    }
  }

  test('a search goes back to the first page; a row removed keeps the page there is', () {
    expect(pageAfterChange(4, 10, 100, 35), 0);
    expect(pageAfterChange(4, 10, 45, 44), 4);
    expect(pageAfterChange(4, 10, 41, 40), 3);
    expect(pageAfterChange(0, 10, 1, 0), 0);
  });

  group('everyRow', () {
    // A server that sends 1,000 rows at most, as ours does.
    Future<(int, List<int>)> read(int has, {int? most}) async {
      var asked = 0;
      final rows = await everyRow((from, to) async {
        asked++;
        expect(to - from, lessThan(1000));
        return [for (var n = from; n <= to && n < has; n++) {'n': n}];
      }, most: most);
      return (asked, [for (final r in rows) r['n'] as int]);
    }

    for (final has in [0, 999, 1000, 1001, 4000, 5000, 10000, 12345]) {
      test('all $has rows, once each, in order', () async {
        final (asked, rows) = await read(has);
        expect(rows, [for (var n = 0; n < has; n++) n]);
        if (has < 1000) expect(asked, 1);
      });
    }

    test('no more than asked for', () async {
      expect((await read(25000, most: maxListRows)).$2.length, 10000);
      expect((await read(25000, most: 200)).$2.length, 200);
      final (asked, rows) = await read(25000, most: 1000);
      expect((asked, rows.length), (1, 1000));
    });
  });
}
