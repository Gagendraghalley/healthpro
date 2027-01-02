import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:office/office.dart';
import 'package:office/src/screens/purchase_screens.dart';
import 'package:office/src/shell/office_navigation.dart';

const _venueId = '11111111-2222-3333-4444-555555555555';
const _orgId = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';

class _FakeRepo extends Fake implements OfficeRepository {
  Map<String, dynamic>? order;
  (PurchaseStep, String, Map<String, dynamic>)? step;
  (String, PaymentMethod, String?)? paid;
  final removed = <String>[];

  @override
  Future<void> removePurchaseReceipt(String receiptId) async => removed.add('voucher $receiptId');

  @override
  Future<void> removePurchaseInvoice(String orderId) async => removed.add('invoice $orderId');

  @override
  Future<String> savePurchaseOrder(String venueId, Map<String, dynamic> details, {String? orderId}) async {
    order = details;
    return 'new';
  }

  @override
  Future<void> recordPurchase(PurchaseStep step, String id, Map<String, dynamic> details) async => this.step = (step, id, details);

  @override
  Future<void> payPurchase(String expenseId, PaymentMethod method, String? reference, {String? drawerId, int? amount, DateTime? dueOn}) async => paid = (expenseId, method, reference);
}

const _supplier = Supplier(id: 's1', name: 'Druk Sports', phone: '+97517111111', tpn: 'TAC123');

PurchaseOrder _order(int number,
        {bool confirmed = false, bool invoiced = false, int received = 0, int returned = 0, bool paid = false, List<PurchaseVoucher> vouchers = const []}) =>
    PurchaseOrder(
      id: 'o$number',
      venueId: _venueId,
      number: number,
      supplierId: 's1',
      category: PurchaseCategory.assets,
      orderedOn: DateTime(2026, 12, 1),
      confirmedOn: confirmed ? DateTime(2026, 12, 2) : null,
      salesOrderNo: confirmed ? 'SO-77' : null,
      invoicedOn: invoiced ? DateTime(2026, 12, 3) : null,
      invoiceNo: invoiced ? 'INV-9' : null,
      invoiceTotal: invoiced ? 8000 : null,
      lines: [
        PurchaseLine(
            id: 'l1', name: 'Yoga mat', quantity: 10, unitPrice: 1000, agreedQuantity: confirmed ? 8 : null, agreedPrice: confirmed ? 1000 : null,
            received: received, returned: returned),
      ],
      vouchers: vouchers,
      payments: [
        if (invoiced)
          PurchasePayment(id: 'x$number', voucherNo: 4, amount: 8000, method: PaymentMethod.credit, dueOn: DateTime(2027, 1, 15),
              paidAt: paid ? DateTime.utc(2026, 12, 20) : null, paidMethod: paid ? PaymentMethod.bank : null),
      ],
    );

PurchaseVoucher _voucher(String id, {bool isReturn = false, int quantity = 8}) => PurchaseVoucher(
    id: id, isReturn: isReturn, number: 1, day: DateTime(2026, 12, 4), person: 'Karma', note: isReturn ? 'Torn' : null,
    lines: [(lineId: 'l1', name: 'Yoga mat', quantity: quantity, unitPrice: 1000)]);

void main() {
  test('where a purchase stands, from the order to the end', () {
    expect(_order(1).status, PurchaseStatus.ordered);
    expect(_order(1).total, 10000);
    expect(_order(1, confirmed: true).status, PurchaseStatus.confirmed);
    expect(_order(1, confirmed: true).total, 8000, reason: 'what the supplier agreed to');
    expect(_order(1, confirmed: true, invoiced: true, received: 3).status, PurchaseStatus.partReceived);
    expect(_order(1, confirmed: true, received: 8).status, PurchaseStatus.toInvoice);
    expect(_order(1, confirmed: true, invoiced: true, received: 8).status, PurchaseStatus.toPay);
    expect(_order(1, confirmed: true, invoiced: true, received: 8, paid: true).status, PurchaseStatus.completed);
    expect(_order(1, confirmed: true, invoiced: true, received: 8, returned: 2, paid: true, vouchers: [_voucher('r', isReturn: true, quantity: 2)]).status,
        PurchaseStatus.returning);
    expect(_voucher('g').code, 'GRN-0001');
    expect(_voucher('r', isReturn: true).code, 'PR-0001');
  });

  final venue = Venue.fromJson({
    'id': _venueId,
    'type': 'gym',
    'name': 'Peak Fitness',
    'dzongkhag': 'Thimphu',
    'verification_status': 'verified',
    'created_at': '2026-11-01T00:00:00Z',
    'organisation_id': _orgId,
  });
  final scope = OfficeScope(
      access: VenueAccess(venue, VenueRole.owner), organisationId: _orgId, organisationName: 'Peak Fitness Pvt Ltd', branches: [venue]);

  test('the printed papers say what they are, safely', () {
    final o = _order(1, confirmed: true, invoiced: true);
    expect(purchaseOrderHtml(scope, o, _supplier), allOf(contains('PURCHASE ORDER PO-0001'), contains('TAC123'), contains('Accepted by the supplier')));
    expect(receivedVoucherHtml(scope, o, _supplier, _voucher('g')), allOf(contains('RECEIVED VOUCHER GRN-0001'), contains('Received by: Karma')));
    expect(purchaseReturnHtml(scope, o, const Supplier(id: 's1', name: '<b>'), _voucher('r', isReturn: true)),
        allOf(contains('PURCHASE RETURN PR-0001'), contains('Why: Torn'), contains('&lt;b&gt;')));
  });

  Future<void> show(WidgetTester tester, Widget page, {Size size = const Size(1440, 1800), bool dark = false, _FakeRepo? repo, List<PurchaseOrder>? orders, Stock stock = const Stock()}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        currentUserIdProvider.overrideWithValue('u1'),
        unreadCountProvider.overrideWithValue(0),
        myVenuesProvider.overrideWith((ref) async => [MyVenue(venue, VenueRole.owner, organisationName: 'Peak Fitness')]),
        purchasesProvider.overrideWith((ref, id) async => Purchases(suppliers: const [_supplier], orders: orders ??
            [
              _order(3, confirmed: true, invoiced: true, received: 8, returned: 2,
                  vouchers: [_voucher('g'), _voucher('r', isReturn: true, quantity: 2)]),
              _order(2, confirmed: true),
              _order(1),
            ])),
        stockProvider.overrideWith((ref, id) async => stock),
        openDrawersProvider.overrideWith((ref, id) async => const <OpenDrawer>[]),
        if (repo != null) officeRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(debugShowCheckedModeBanner: false, theme: dark ? AppTheme.dark : AppTheme.light, home: page),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  for (final (name, size) in [('computer', const Size(1440, 1800)), ('phone', const Size(390, 2600))]) {
    for (final dark in [false, true]) {
  testWidgets('a purchase shows how far it is, and what is next', (tester) async {
    for (final (order, says) in [
      (_order(1), '1 of 5 steps done, next: Confirmed'),
      (_order(1, confirmed: true), '2 of 5 steps done, next: Invoiced'),
      (_order(1, confirmed: true, received: 8), '3 of 5 steps done, next: Invoiced'),
      (_order(1, confirmed: true, invoiced: true, received: 3), '3 of 5 steps done, next: Received'),
      (_order(1, confirmed: true, invoiced: true, received: 8), '4 of 5 steps done, next: Paid'),
      (_order(1, confirmed: true, invoiced: true, received: 8, paid: true), '5 of 5 steps done'),
    ]) {
      await show(tester, const PurchasesScreen(venueId: _venueId), orders: [order]);
      if (order.status == PurchaseStatus.completed) await tap(tester, find.text('Completed').first);
      await tap(tester, find.textContaining('PO-0001').first);
      expect(find.byWidgetPredicate((w) => w is Semantics && w.properties.label == says), findsOneWidget, reason: says);
    }
  });

  testWidgets('on a wide window a purchase opens beside the list, and another takes its place', (tester) async {
    await show(tester, const PurchasesScreen(venueId: _venueId), size: const Size(1280, 700));
    Finder row(String code) => find.descendant(of: find.byType(PosTable<PurchaseOrder>), matching: find.textContaining(code));
    String opened() => tester.widget<PurchaseDialog>(find.byType(PurchaseDialog)).orderId;
    await tester.ensureVisible(row('PO-0002'));
    await tester.pumpAndSettle();
    final at = tester.getTopLeft(row('PO-0002')).dy;
    await tester.tap(row('PO-0002'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(opened(), 'o2');
    final menu = ProviderScope.containerOf(tester.element(find.byType(PurchasesScreen)));
    expect(menu.read(sideMenuFoldProvider), isTrue, reason: 'the side menu gives its room');
    expect(tester.getTopLeft(row('PO-0002')).dy, closeTo(at, 12), reason: 'the row stays under the mouse');
    await tap(tester, row('PO-0003'));
    expect(opened(), 'o3');
    expect(tester.takeException(), isNull);

    // Esc first leaves the search, then closes the panel.
    await tap(tester, find.byType(TextField));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(PurchaseDialog), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(PurchaseDialog), findsNothing);
    expect(find.text('Purchases'), findsWidgets, reason: 'only the panel went');
    expect(menu.read(sideMenuFoldProvider), isFalse);

    await tap(tester, row('PO-0001'));
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(PurchaseDialog), findsNothing);
  });

  testWidgets("with a purchase beside the list, its keys go before the page's; the form they open is a window", (tester) async {
    await show(tester, const PurchasesScreen(venueId: _venueId), orders: [_order(1)]);
    await tester.tap(find.textContaining('PO-0001').first);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS, character: 's');
    await tester.pumpAndSettle();
    expect(find.byType(SalesOrderDialog), findsOneWidget);
    expect(find.byType(SuppliersDialog), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(SalesOrderDialog), findsNothing);
    expect(find.byType(PurchaseDialog), findsOneWidget, reason: 'the form only');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS, character: 's');
    await tester.pumpAndSettle();
    expect(find.byType(SuppliersDialog), findsOneWidget, reason: "the page's own again");
  });

  testWidgets('with no room beside the list, it is a window over it', (tester) async {
    for (final size in [const Size(900, 900), const Size(390, 844)]) {
      await show(tester, const PurchasesScreen(venueId: _venueId), size: size);
      await tap(tester, find.textContaining('PO-0003').first);
      expect(find.byType(Dialog), findsOneWidget, reason: '$size');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('T records the sales return of the first one waiting', (tester) async {
    final first = _voucher('r1', isReturn: true, quantity: 2);
    for (final size in [const Size(1440, 1800), const Size(1000, 1800)]) {
      await show(tester, const PurchasesScreen(venueId: _venueId), size: size, orders: [
        _order(3, confirmed: true, invoiced: true, received: 8, returned: 3,
            vouchers: [_voucher('g'), first, _voucher('r2', isReturn: true, quantity: 1)]),
      ]);
      await tester.tap(find.textContaining('PO-0003').first);
      await tester.pumpAndSettle();
      expect(find.text('Record sales return'), findsNWidgets(2));
      expect(find.byWidgetPredicate((w) => w is Keycaps && w.keys == 'T'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$size');
      await tester.sendKeyEvent(LogicalKeyboardKey.keyT, character: 't');
      await tester.pumpAndSettle();
      expect(tester.widget<SalesReturnDialog>(find.byType(SalesReturnDialog)).voucher, same(first));
    }
  });

  testWidgets("a purchase's vouchers by number: 1 prints, Shift 1 removes; Del the invoice; each asks first", (tester) async {
    for (final size in [const Size(1440, 1800), const Size(1000, 1800)]) {
      final repo = _FakeRepo();
      await show(tester, const PurchasesScreen(venueId: _venueId), size: size, repo: repo, orders: [
        _order(3, confirmed: true, invoiced: true, received: 8, vouchers: [_voucher('a', quantity: 5), _voucher('b', quantity: 3)]),
      ]);
      await tester.tap(find.textContaining('PO-0003').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$size');
      for (final keys in ['P', '1', 'Shift 1', '2', 'Shift 2', 'Del']) {
        expect(find.descendant(of: find.byType(PurchaseDialog), matching: find.byWidgetPredicate((w) => w is Keycaps && w.keys == keys)), findsOneWidget, reason: keys);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2, character: '2');
      await tester.pump();
      expect(find.textContaining('Printing is on the website'), findsOneWidget, reason: 'the print, which only a browser does');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2, character: '@');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(repo.removed, isEmpty, reason: 'asked first');
      await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
      await tester.pumpAndSettle();
      expect(repo.removed, ['voucher b']);

      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(find.text('Remove invoice INV-9?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
      await tester.pumpAndSettle();
      expect(repo.removed.last, 'invoice o3');
    }
  });

  testWidgets("the purchases' shortcuts: order, suppliers, change an open order", (tester) async {
    Future<void> press(LogicalKeyboardKey key, {String? character, LogicalKeyboardKey? held}) async {
      if (held != null) await tester.sendKeyDownEvent(held);
      await tester.sendKeyEvent(key, character: character);
      if (held != null) await tester.sendKeyUpEvent(held);
      await tester.pumpAndSettle();
    }

    for (final size in [const Size(1000, 800), const Size(1440, 1800)]) {
      await show(tester, const PurchasesScreen(venueId: _venueId), size: size);
      expect(find.byType(ShortcutsButton), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$size');
    }
    await press(LogicalKeyboardKey.keyN, character: 'n');
    expect(find.byType(PurchaseOrderDialog), findsOneWidget);
    await press(LogicalKeyboardKey.escape);
    await press(LogicalKeyboardKey.keyS, character: 's');
    expect(find.byType(SuppliersDialog), findsOneWidget);
    await press(LogicalKeyboardKey.keyN, character: 'n');
    expect(find.byType(SupplierFormDialog), findsOneWidget, reason: "the suppliers' own N, not the page's");
    expect(find.byType(PurchaseOrderDialog), findsNothing);
    await press(LogicalKeyboardKey.escape);
    await press(LogicalKeyboardKey.escape);
    // E changes what can still change: the order, then the sales order, then nothing.
    for (final (order, opens) in [
      (_order(1), PurchaseOrderDialog),
      (_order(2, confirmed: true), SalesOrderDialog),
      (_order(3, confirmed: true, invoiced: true), null),
    ]) {
      await show(tester, const PurchasesScreen(venueId: _venueId), orders: [order]);
      await tester.tap(find.textContaining(order.code).first);
      await tester.pumpAndSettle();
      expect(find.byType(PurchaseDialog), findsOneWidget);
      // W sends the order to the supplier, until they confirm it.
      expect(find.byWidgetPredicate((w) => w is Keycaps && w.keys == 'W'), opens == PurchaseOrderDialog ? findsOneWidget : findsNothing);
      await press(LogicalKeyboardKey.keyE, character: 'e');
      expect(find.byType(PurchaseOrderDialog), opens == PurchaseOrderDialog ? findsOneWidget : findsNothing);
      expect(find.byType(SalesOrderDialog), opens == SalesOrderDialog ? findsOneWidget : findsNothing);
    }
    expect(tester.takeException(), isNull);
  });

      testWidgets('the purchases, each figure and one opened ($name, ${dark ? 'dark' : 'light'})', (tester) async {
        await show(tester, const PurchasesScreen(venueId: _venueId), size: size, dark: dark);
        expect(tester.takeException(), isNull);
        expect(find.text('Druk Sports'), findsNWidgets(3));
        for (final card in ['To come', 'Owed', 'Returns', 'Bought']) {
          await tap(tester, find.descendant(of: find.byType(PosStat), matching: find.text(card)));
          expect(find.byType(DetailsDialog), findsOneWidget, reason: card);
          expect(tester.takeException(), isNull, reason: card);
          await tap(tester, find.byTooltip('Close'));
        }
        await tap(tester, find.textContaining('PO-0003'));
        expect(tester.takeException(), isNull);
        expect(find.textContaining('waiting for the supplier\'s sales return'), findsOneWidget);
        expect(find.text('Record sales return'), findsOneWidget);
        expect(find.text('Pay supplier'), findsOneWidget);
        expect(find.text('Cancel order'), findsNothing);
      });

      testWidgets('every form fits ($name, ${dark ? 'dark' : 'light'})', (tester) async {
        final o = _order(3, confirmed: true, invoiced: true, received: 8, paid: true);
        for (final form in <Widget>[
          PurchaseOrderDialog(scope: scope),
          SalesOrderDialog(scope: scope, order: _order(1)),
          PurchaseInvoiceDialog(scope: scope, order: _order(2, confirmed: true)),
          PurchaseGoodsDialog(order: _order(2, confirmed: true)),
          PurchaseGoodsDialog(order: o, returning: true),
          SalesReturnDialog(order: o, voucher: _voucher('r', isReturn: true, quantity: 2)),
          PayPurchaseDialog(scope: scope, branchId: _venueId, supplier: 'Druk Sports', payment: o.payments.single),
          SupplierFormDialog(scope: scope),
          SuppliersDialog(scope: scope),
        ]) {
          await show(tester, Scaffold(body: form), size: size, dark: dark);
          expect(tester.takeException(), isNull, reason: '$form');
        }
      });
    }
  }

  testWidgets('the purchases by month, sorted, by tab and found', (tester) async {
    await show(tester, const PurchasesScreen(venueId: _venueId));
    double top(String text) => tester.getTopLeft(find.textContaining(text)).dy;
    expect(find.text('December 2026'), findsOneWidget);
    expect(top('PO-0003'), lessThan(top('PO-0001')), reason: 'the newest first');
    await tap(tester, find.text('TOTAL'));
    expect(find.text('December 2026'), findsNothing, reason: 'one list while sorted');
    await tap(tester, find.text('TOTAL'));
    expect(top('PO-0001'), lessThan(top('PO-0003')), reason: '10,000 before 8,000');
    await tap(tester, find.text('Completed'));
    expect(find.text('Nothing here.'), findsOneWidget);
    await tap(tester, find.widgetWithText(PosCategoryTab, 'All'));
    await tester.enterText(find.byType(TextField), 'po-0002');
    await tester.pumpAndSettle();
    expect(find.text('Druk Sports'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Clear the search'));
    expect(find.text('Druk Sports'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('an order is made: its supplier, items and total', (tester) async {
    final repo = _FakeRepo();
    await show(tester, Scaffold(body: PurchaseOrderDialog(scope: scope)), size: const Size(1440, 900), repo: repo);
    await tap(tester, find.text('Make order'));
    expect(find.text('Choose the supplier'), findsOneWidget);
    await tap(tester, find.byType(SearchableDropdown<String>));
    await tap(tester, find.text('Druk Sports').last);
    await tester.enterText(find.byKey(const ValueKey('item-0-name')), 'Treadmill');
    await tester.enterText(find.byKey(const ValueKey('item-0-quantity')), '2');
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('item-0-price')), matching: find.byType(TextFormField)), '60000');
    await tester.pumpAndSettle();
    expect(find.text('Nu. 120,000'), findsOneWidget);
    for (var i = 0; i < 8; i++) {
      await tap(tester, find.text('Another item'));
    }
    expect(find.text('9 items'), findsOneWidget);
    expect(find.text('Nu. 120,000').hitTestable(), findsOneWidget, reason: 'the total stays in sight');
    for (var i = 8; i > 0; i--) {
      await tap(tester, find.byTooltip('Take item ${i + 1} out'));
    }
    await tap(tester, find.text('Make order'));
    expect(repo.order?['supplier_id'], 's1');
    expect(repo.order?['lines'], [
      {'name': 'Treadmill', 'quantity': 2, 'unit_price': 60000, 'asset_category': 'equipment', 'depreciation_rate': ''}
    ]);
  });

  testWidgets('supplies: each to use, to sell or not counted', (tester) async {
    final repo = _FakeRepo();
    await show(tester, Scaffold(body: PurchaseOrderDialog(scope: scope)), size: const Size(390, 2600), repo: repo, stock: const Stock(items: [
      StockItem(id: 'w', venueId: _venueId, name: 'Water', salesItemId: 'p1', price: 30),
      StockItem(id: 't', venueId: _venueId, name: 'Towel'),
    ], priceList: [(id: 'p2', venueId: _venueId, name: 'Gum', price: 15)]));
    await tap(tester, find.byType(SearchableDropdown<String>));
    await tap(tester, find.text('Druk Sports').last);
    await tap(tester, find.text('Supplies & goods to sell'));
    final name = find.byKey(const ValueKey('item-0-name'));
    final sells = find.byKey(const ValueKey('item-0-sells'));
    ChoiceChip chip(String label) => tester.widget(find.byKey(ValueKey('item-0-$label')));
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('item-0-price')), matching: find.byType(TextFormField)), '20');
    await tester.enterText(name, 'water');
    await tester.pumpAndSettle();
    expect((chip('To sell').selected, chip('To use').onSelected), (true, null), reason: 'sold already');
    expect(find.textContaining('sells for Nu. 30'), findsOneWidget);
    await tester.enterText(name, 'Towel');
    await tester.pumpAndSettle();
    expect(chip('To use').selected, true);
    await tap(tester, find.text('To sell'));
    expect(find.textContaining('moves there too'), findsOneWidget);
    await tester.enterText(name, 'Gum');
    await tester.pumpAndSettle();
    expect(sells, findsNothing, reason: 'its price is known');
    await tester.enterText(name, 'Shake');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Make order'));
    expect(repo.order, isNull, reason: 'no selling price yet');
    await tester.enterText(find.descendant(of: sells, matching: find.byType(TextFormField)), '90');
    await tap(tester, find.text('Make order'));
    expect(repo.order?['lines'], [
      {'name': 'Shake', 'quantity': 1, 'unit_price': 20, 'to_stock': true, 'to_sell': true, 'sell_price': 90}
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the invoice is on credit unless paid, and needs its due date', (tester) async {
    final repo = _FakeRepo();
    await show(tester, Scaffold(body: PurchaseInvoiceDialog(scope: scope, order: _order(2, confirmed: true))), repo: repo);
    await tester.enterText(find.widgetWithText(TextFormField, 'Invoice number *'), 'INV-9');
    await tester.enterText(find.widgetWithText(TextFormField, 'Transport, tax, other'), '500');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Record Nu. 8,500'));
    expect(repo.step, isNull, reason: 'no due date yet');
    await tap(tester, find.text('In a week'));
    await tap(tester, find.text('Record Nu. 8,500'));
    expect((repo.step?.$1, repo.step?.$2, repo.step?.$3['method'], repo.step?.$3['extra']), (PurchaseStep.invoice, 'o2', 'credit', 500));
    expect((repo.step?.$3['credit'] as Map)['due_on'], isNotNull);
  });

  testWidgets('a return after paying: the supplier pays it back', (tester) async {
    final repo = _FakeRepo();
    final o = _order(3, confirmed: true, invoiced: true, received: 8, paid: true);
    await show(tester, Scaffold(body: SalesReturnDialog(order: o, voucher: _voucher('r', isReturn: true, quantity: 2))), repo: repo);
    expect(find.textContaining('Nu. 2,000 was already paid'), findsOneWidget);
    await tap(tester, find.text('Cash'));
    await tap(tester, find.text('Record'));
    expect((repo.step?.$1, repo.step?.$2, repo.step?.$3['amount'], repo.step?.$3['refund_method']), (PurchaseStep.salesReturn, 'r', 2000, 'cash'));
  });
}
