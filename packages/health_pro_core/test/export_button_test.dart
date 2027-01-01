import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';

void main() {
  final cap = find.byWidgetPredicate((w) => w is Keycaps && w.keys == 'X');
  late int loads;
  Completer<Spreadsheet>? slow;

  Future<void> show(WidgetTester tester, {double width = 1200, bool compact = false, bool shortcut = true}) async {
    loads = 0;
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: PageShortcuts(
          title: 'Assets',
          shortcuts: const [],
          child: Column(children: [
            const TextField(),
            ExportButton(
              fileName: 'assets',
              compact: compact,
              shortcut: shortcut,
              load: () async {
                loads++;
                return slow == null ? const Spreadsheet(sheetName: 'Assets', headings: ['Name'], rows: []) : await slow!.future;
              },
            ),
          ]),
        ),
      ),
    ));
  }

  Future<void> press(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.keyX, character: 'x');
    await tester.pump();
  }

  setUp(() => slow = null);

  testWidgets('X exports, by name or by icon, and shows its key at a computer only', (tester) async {
    for (final compact in [false, true]) {
      await show(tester, compact: compact);
      expect(cap, findsOneWidget);
      await press(tester);
      expect(loads, 1);
      expect(find.text('Nothing to export'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 5));
      await show(tester, compact: compact, width: 800);
      expect(cap, findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('X does nothing while typing, while exporting, with a window open, or for one of a list', (tester) async {
    await show(tester);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await press(tester);
    expect(loads, 0, reason: 'typing');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    // The page's list of keys has it, under the page's own name.
    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
    await tester.pumpAndSettle();
    expect(find.text('Assets'), findsOneWidget);
    expect(find.descendant(of: find.byType(AppDialog), matching: find.text('Export to Excel')), findsOneWidget);
    await press(tester);
    expect(loads, 0, reason: 'a window is open');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    slow = Completer();
    await press(tester);
    await press(tester);
    expect(loads, 1, reason: 'one export at a time');
    slow!.complete(const Spreadsheet(sheetName: 'Assets', headings: ['Name'], rows: []));
    await tester.pumpAndSettle();

    await show(tester, shortcut: false);
    expect(cap, findsNothing);
    await press(tester);
    expect(loads, 0, reason: 'one of several');
  });
}
