import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test("each device's receipt printer: a normal printer until one is chosen, then kept", () async {
    SharedPreferences.setMockInitialValues({});
    final first = ProviderContainer();
    addTearDown(first.dispose);
    expect(first.read(receiptPrinterProvider), ReceiptPrinter.page);
    await first.read(receiptPrinterProvider.notifier).set(ReceiptPrinter.thermal58);
    expect(first.read(receiptPrinterProvider), ReceiptPrinter.thermal58);

    final next = ProviderContainer();
    addTearDown(next.dispose);
    next.read(receiptPrinterProvider);
    await Future<void>.delayed(Duration.zero);
    expect(next.read(receiptPrinterProvider), ReceiptPrinter.thermal58, reason: 'kept on the device');
    expect(ReceiptPrinter.from('nonsense'), ReceiptPrinter.page);
  });

  test("a thermal receipt: a till's layout, the roll's width and the receipt's length, black only, every word escaped", () {
    final r = PrintedReceipt(
      place: 'Druk <Pool>',
      title: 'Sales receipt',
      number: '7',
      at: DateTime.utc(2026, 12, 11, 4, 30),
      details: const [('Customer', 'Deki & Co')],
      items: const [(name: 'Day pass', quantity: 2, unitPrice: 1250)],
      sums: const [('Discount', '- Nu. 20')],
      total: 2480,
      payment: const [('Paid with', 'Cash')],
    );
    final roll = receiptHtml(r, ReceiptPrinter.thermal58);
    expect(roll, contains('width: 48mm'));
    expect(roll, contains("size: 58mm ' + mm + 'mm; margin: 0;"), reason: 'a page the roll\'s width, as long as the receipt');
    expect(roll, contains('font: 600 8.5pt'), reason: 'fixed type sizes');
    expect(roll, contains('Druk &lt;Pool&gt;'));
    expect(roll, contains('SALES RECEIPT'));
    expect(roll, contains('Receipt No.</td><td class="r">7'));
    expect(roll, contains('Date</td><td class="r">11 Dec 2026, 10:30 AM'));
    expect(roll, contains('Deki &amp; Co'));
    expect(roll, contains('<th>Item</th><th class="q">Qty</th><th class="r">Amount</th>'), reason: 'no Rate column on 58 mm');
    expect(roll, contains('Day pass<div class="rate">@ 1,250</div></td><td class="q">2</td><td class="r">2,500</td>'));
    expect(roll, contains('TOTAL</td><td class="r">Nu. 2,480'));
    expect(RegExp(r'#[0-9A-F]{6}').allMatches(roll).map((m) => m.group(0)).toSet(), isEmpty, reason: 'no greys on a roll');
    final wide = receiptHtml(r, ReceiptPrinter.thermal80);
    expect(wide, contains('width: 72mm'));
    expect(wide, contains('<th class="r">Rate</th>'));
    expect(wide, contains('<td>Day pass</td><td class="q">2</td><td class="r">1,250</td><td class="r">2,500</td>'));
    final page = receiptHtml(r, ReceiptPrinter.page);
    expect(page, contains('max-width: 420px'));
    expect(page, isNot(contains('<script>')), reason: 'a page keeps its paper size');
  });

  testWidgets("Health Pro's logo heads every printed bill: the app's own picture, inside the page", (tester) async {
    addTearDown(() => printLogoUri = null);
    final r = PrintedReceipt.test('Peak Fitness', DateTime.utc(2026, 12, 11));
    expect(receiptHtml(r, ReceiptPrinter.page), isNot(contains('<img')), reason: 'not read yet: printed without it');

    await tester.runAsync(PrintLogo.load);
    expect(printLogoUri, startsWith('data:image/webp;base64,'));
    for (final printer in ReceiptPrinter.values) {
      expect(receiptHtml(r, printer), contains('<img class="logo" alt="Health Pro" src="data:image/webp;base64,'));
    }
    expect(receiptHtml(r, ReceiptPrinter.thermal58), contains('height: 9.0mm; width: 28.1mm; filter: grayscale(1)'),
        reason: 'sized before it loads, so the roll is measured right; in greys');

    final png = await tester.runAsync(PrintLogo.png);
    expect(png!.take(4), [0x89, 0x50, 0x4E, 0x47], reason: 'a PNG, for the invoice PDF');
  });

  testWidgets('the receipt printer to choose: a normal printer or a thermal roll', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(child: TextButton(onPressed: () => showReceiptPrinterSetup(context), child: const Text('Open'))),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    for (final p in ReceiptPrinter.values) {
      expect(find.text(p.label), findsOneWidget);
    }
    await tester.tap(find.text('Thermal printer, 80 mm'));
    await tester.pumpAndSettle();
    expect(find.textContaining('set Margins to None'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('receipt_printer'), 'thermal80');
    expect(find.text('Print a test'), findsNothing, reason: 'printing is on the website');
    expect(tester.takeException(), isNull);
  });
}
