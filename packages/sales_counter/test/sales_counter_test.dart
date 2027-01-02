import 'package:archive/archive.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:sales_counter/sales_counter.dart';
import 'package:sales_counter/src/screens/counter_screen.dart';
import 'package:sales_counter/src/screens/gst_settings_screen.dart';
import 'package:sales_counter/src/screens/categories_screen.dart';
import 'package:sales_counter/src/data/gst_report.dart';
import 'package:sales_counter/src/screens/gst_report_screen.dart';
import 'package:sales_counter/src/screens/items_import.dart';
import 'package:sales_counter/src/screens/items_screen.dart';
import 'package:sales_counter/src/screens/sales_widgets.dart' show MoneyField, SaleDayBand, SaleReceipt, SaleRow;
import 'package:sales_counter/src/screens/sales_history_screen.dart';
import 'package:sales_counter/src/screens/sales_overview_screen.dart';
import 'package:sales_counter/src/screens/shifts_screen.dart';
import 'package:sales_counter/src/shell/sales_navigation.dart';

const _venueId = '11111111-2222-3333-4444-555555555555';

/// [template] as someone filled it in, chosen in the import dialog.
XFile _filled(ImportTemplate template, List<List<Object?>> rows) {
  final out = Archive();
  for (final f in ZipDecoder().decodeBytes(template.toXlsx()).files) {
    out.addFile(f.name == 'xl/worksheets/sheet1.xml'
        ? ArchiveFile.string(f.name, Spreadsheet(sheetName: 'x', headings: [for (final c in template.columns) c.heading], rows: rows).sheetXml())
        : ArchiveFile.bytes(f.name, f.content as List<int>));
  }
  return XFile.fromData(ZipEncoder().encodeBytes(out), name: 'filled.xlsx');
}

/// Records the sale it's given and reads it back as receipt 7.
/// The Office's stock: the water tracked, the cap once, the day pass never.
/// A period with sales with and without GST, a purchase, and GST paid over.
final gstSample = GstReport(
  organisation: 'Druk Pool',
  tpn: 'BAB12345',
  registered: true,
  sales: [
    GstSales(month: DateTime(2026, 12), branch: 'Druk Pool', rate: 5, count: 2, taxable: 600, untaxed: 100, gst: 30),
    GstSales(month: DateTime(2026, 12), branch: 'Druk Pool', membership: true, rate: 5, count: 1, taxable: 400, untaxed: 0, gst: 20),
    GstSales(month: DateTime(2026, 12), branch: 'Druk Pool', membership: true, rate: 0, count: 1, taxable: 0, untaxed: 400, gst: 0),
  ],
  purchases: [
    GstPurchase(id: 'p1', branchId: _venueId, branch: 'Druk Pool', onDay: DateTime(2026, 12, 4), supplier: 'Druk Traders', supplierTpn: 'TAC00012', invoiceNo: 'INV-6', amount: 400, gst: 20, claim: 20),
  ],
  account: GstAccount(
      opening: 100, charged: 50, claimed: 20, paid: 100, closing: 30, lines: [(onDay: DateTime(2026, 12, 20), details: 'GST paid over', paid: 100)]),
);

class _FakeBook extends GoodsStockBook {
  final opened = <String>[];
  List<(String, String)> facts = const [];
  Future<bool> Function()? onChange;

  static const view = (
    items: [
      GoodsStock(id: 's1', itemId: 'i1', name: 'Bottled water', price: 30, unit: 'bottle', amount: '4 bottles', quantity: 4, lowAt: 5, cost: 12, value: 48, sold: 10, takings: 300, costSold: 120),
      GoodsStock(id: 's3', itemId: 'i3', name: 'Swim cap', price: 120, amount: '2 pieces', quantity: 2, cost: 60, value: 120, isActive: false),
    ],
    untracked: [(id: 'i2', name: 'Day pass', price: 250)],
  );

  @override
  AsyncValue<GoodsStockView> watch(WidgetRef ref, String venueId) => const AsyncValue.data(view);

  @override
  void refresh(WidgetRef ref) {}

  @override
  Widget details({Key? key, required String venueId, required String stockId, List<(String, String)> Function(WidgetRef ref)? facts, Future<bool> Function()? onChange}) {
    if (!opened.contains(stockId)) opened.add(stockId);
    this.onChange = onChange;
    return Consumer(
      key: key,
      builder: (_, ref, __) {
        this.facts = facts!(ref);
        return AppDialog(title: Text('Stock of $stockId'));
      },
    );
  }

  @override
  Future<void> stockIn(BuildContext context, WidgetRef ref, {required String venueId, required String stockId}) async => opened.add('in $stockId');

  @override
  Future<void> track(BuildContext context, WidgetRef ref, {required String venueId, required String itemId, required String name}) async => opened.add('track $itemId');

  @override
  Future<void> import(BuildContext context, WidgetRef ref, String venueId) async => opened.add('import');
}

class _FakeRepo implements SalesRepository {
  List<Map<String, dynamic>>? imported;
  List<SalesItem> priceList = const [];

  @override
  Future<List<SalesItem>> items(String venueId) async => priceList;

  GstReport gstOf = const GstReport(organisation: 'Druk Pool');
  List<GstPeriod> gstAsked = [];
  Map<String, dynamic>? savedPurchase;

  @override
  Future<GstReport> gstReport(String venueId, GstPeriod period) async {
    gstAsked.add(period);
    return gstOf;
  }

  @override
  Future<List<GstReceipt>> gstReceipts(String venueId, GstPeriod period) async => [
        GstReceipt(id: 'a', branchId: _venueId, branch: 'Druk Pool', onDay: period.from, receiptNo: 41, customer: 'Karma Dorji', rate: 5, taxable: 1000, untaxed: 0, gst: 50),
        GstReceipt(id: 'b', membership: true, branchId: _venueId, branch: 'Druk Pool', onDay: period.from, receiptNo: 42, rate: 5, taxable: 0, untaxed: 500, gst: 0),
        GstReceipt(id: 'c', branchId: _venueId, branch: 'Druk Pool', onDay: period.from, receiptNo: 43, rate: 5, taxable: 0, untaxed: 0, gst: 0, voided: true),
      ];

  @override
  Future<void> saveGstPurchase(String venueId, Map<String, dynamic> details, {String? purchaseId}) async => savedPurchase = details;

  Map<String, dynamic>? savedItem;
  final categoryList = [const SalesCategory(id: 'c1', name: 'Drinks'), const SalesCategory(id: 'c2', name: 'Services'), const SalesCategory(id: 'c3', name: 'Towels')];

  @override
  Future<List<SalesCategory>> categories(String venueId) async => [...categoryList];

  @override
  Future<void> saveCategory(String venueId, String name, {String? categoryId}) async {
    categoryList.removeWhere((c) => c.id == categoryId);
    categoryList.add(SalesCategory(id: categoryId ?? name, name: name));
  }

  @override
  Future<void> deleteCategory(String categoryId) async => categoryList.removeWhere((c) => c.id == categoryId);

  @override
  Future<String> saveItem(String venueId, Map<String, dynamic> details, {String? itemId}) async {
    savedItem = details;
    return 'new';
  }

  @override
  Future<void> importItems(String venueId, List<Map<String, dynamic>> items) async => imported = items;

  Cart? cart;
  PaymentMethod? method;
  String? reference;
  String? customerName;
  String? customerPhone;
  String? memberId;
  String? openedWithPin;

  /// What the owner last saved in GST settings.
  GstPrices prices = const GstPrices(rate: 5);
  ({int rate, bool again})? raised;

  @override
  Future<GstPrices> gstPrices(String venueId) async => prices;

  @override
  Future<void> raisePricesByGst(String venueId, {required int rate, bool again = false}) async => raised = (rate: rate, again: again);

  ({bool registered, String? gstNumber, int? percent, bool? memberships, bool? included})? savedGst;

  @override
  Future<void> setGst(String venueId, {required bool registered, String? gstNumber, int? percent, bool? memberships, bool? included}) async =>
      savedGst = (registered: registered, gstNumber: gstNumber, percent: percent, memberships: memberships, included: included);

  /// The PIN that opens the drawer; any other is refused.
  static const pin = '4826';

  @override
  Future<String> openShift(String venueId, int openingCash, String pin) async {
    if (pin != _FakeRepo.pin) throw StateError(drawerPinRefusal({'error': 'wrong_pin', 'tries_left': 4}));
    openedWithPin = pin;
    return 's9';
  }

  CreditTerms? credit;

  @override
  Future<String> recordSale(String venueId, Cart cart,
      {required PaymentMethod method, String? reference, String? customerName, String? customerPhone, String? memberId, CreditTerms? credit}) async {
    this.cart = cart;
    this.method = method;
    this.reference = reference;
    this.customerName = customerName;
    this.customerPhone = customerPhone;
    this.memberId = memberId;
    this.credit = credit;
    return 'new';
  }

  @override
  Future<List<CounterMember>> members(String venueId) async => const [deki];

  @override
  Future<Sale> sale(String saleId) async => Sale(
        id: saleId,
        venueId: _venueId,
        shiftId: 's1',
        receiptNo: 7,
        subtotal: cart!.subtotal,
        discount: cart!.discount,
        gst: cart!.gst,
        gstRate: cart!.gstRate,
        gstNumber: cart!.withGst ? 'BAB12345' : null,
        total: cart!.total,
        method: method!,
        reference: reference == null || reference!.isEmpty ? null : reference,
        customerName: memberId == deki.id ? deki.fullName : (customerName == null || customerName!.trim().isEmpty ? null : customerName),
        customerPhone: memberId == deki.id ? deki.phone : customerPhone,
        memberId: memberId,
        sellerName: 'Dawa Desk',
        createdAt: DateTime.now().toUtc(),
        lines: [
          for (final l in cart!.lines) SaleLine(itemId: l.itemId, name: l.name, unitPrice: l.price, quantity: l.quantity, gstExempt: l.gstExempt),
        ],
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const deki = CounterMember(id: 'm1', fullName: 'Deki Wangmo', code: 'K7P2QX', phone: '+97517310011');

const water = SalesItem(id: 'i1', venueId: _venueId, name: 'Bottled water', category: 'Drinks', price: 30);
const pass = SalesItem(id: 'i2', venueId: _venueId, name: 'Day pass', category: 'Services', price: 250);
const cap = SalesItem(id: 'i3', venueId: _venueId, name: 'Swim cap', price: 120, inStock: 3);

Sale sale(String id, int total, {PaymentMethod method = PaymentMethod.cash, bool voided = false, int daysAgo = 0, String shift = 's1'}) {
  final today = BhutanTime.today();
  final day = DateTime(today.year, today.month, today.day - daysAgo);
  return Sale(
    id: id,
    venueId: _venueId,
    shiftId: shift,
    receiptNo: id.hashCode % 100,
    subtotal: total,
    total: total,
    method: method,
    isVoided: voided,
    sellerName: 'Dawa Desk',
    // Noon in Bhutan.
    createdAt: DateTime.utc(day.year, day.month, day.day, 6),
    lines: [SaleLine(itemId: 'i2', name: 'Day pass', unitPrice: total, quantity: 1)],
  );
}

void main() {
  group('the cart', () {
    test('adds up, one line per item', () {
      var cart = Cart.empty.add(water).add(water).add(pass).addCustom(' Locker ', 50, quantity: 2);
      expect(cart.lines.length, 3);
      expect(cart.lines.first.quantity, 2);
      expect(cart.subtotal, 30 * 2 + 250 + 100);
      expect(cart.count, 5);
      cart = cart.withDiscount(10);
      expect(cart.total, 400);
      expect(cart.discountFits, isTrue);
      expect(cart.withDiscount(410).discountFits, isFalse);
    });

    test('sends list items by id (the database prices them) and others by name and price', () {
      final cart = Cart.empty.add(water).addCustom('Locker', 50);
      expect(cart.lines.first.toJson(), {'item_id': 'i1', 'quantity': 1});
      expect(cart.lines.last.toJson(), {'name': 'Locker', 'price': 50, 'quantity': 1});
    });

    test('a percentage off follows the subtotal', () {
      var cart = Cart.empty.add(water).withDiscountPercent(10);
      final one = cart.discount;
      expect(one, (water.price / 10).round());
      cart = cart.add(water).withGstRate(5);
      expect((cart.discountPercent, cart.discount), (10, (water.price * 2 / 10).round()));
      expect(cart.withDiscountPercent(100).discountFits, isFalse);
      expect(cart.withDiscount(5).discountPercent, 0);
    });

    test('a quantity of 0 takes the line out; an empty cart drops its discount', () {
      final cart = Cart.empty.add(water).withDiscount(5).setQuantity(0, 0);
      expect(cart.isEmpty, isTrue);
      expect(cart.discount, 0);
      expect(Cart.empty.add(water).setQuantity(0, 5000).lines.first.quantity, 1000);
    });
  });

  test("a till's helpers: the notes a customer hands over", () {
    expect(quickCash(280), [300, 500, 1000]);
    expect(quickCash(300), [500, 1000]);
    expect(quickCash(1000), [2000]);
    expect(quickCash(0), isEmpty);
  });

  test("a sale's receipt on WhatsApp and on a thermal roll: its lines, discount, total, payment and change", () {
    final s = Sale(
      id: 's',
      venueId: _venueId,
      shiftId: 's1',
      receiptNo: 7,
      customerName: 'Deki Wangmo',
      subtotal: 500,
      discount: 20,
      total: 480,
      method: PaymentMethod.cash,
      sellerName: 'Dawa Desk',
      createdAt: DateTime.utc(2026, 12, 11, 4, 30),
      lines: const [SaleLine(itemId: 'i2', name: 'Day pass', unitPrice: 250, quantity: 2)],
    );
    final message = saleMessage('Druk <Pool>', s);
    expect(message, startsWith('*Druk <Pool>*\nSales receipt No. 7\n11 Dec 2026, 10:30 AM\nCustomer: Deki Wangmo'));
    expect(message, contains('Day pass\n   2 × Nu. 250 = Nu. 500'));
    expect(message, contains('Discount: -Nu. 20\n*TOTAL: Nu. 480*\nPaid by: Cash'));
    final roll = receiptHtml(salePrinted('Druk <Pool>', s, cashGiven: 500, contact: 'Thimphu'), ReceiptPrinter.thermal80);
    expect(roll, contains('Druk &lt;Pool&gt;</div><div class="small">Thimphu'));
    expect(roll, contains('SALES RECEIPT'));
    expect(roll, contains('Receipt No.</td><td class="r">7'));
    expect(roll, contains('Date</td><td class="r">11 Dec 2026, 10:30 AM'));
    expect(roll, contains('Cashier</td><td class="r">Dawa'));
    expect(roll, contains('<td>Day pass</td><td class="q">2</td><td class="r">250</td><td class="r">500</td>'));
    expect(roll, contains('Change</td><td class="r">Nu. 20'));
    expect(roll, contains('width: 72mm'));
    expect(roll, contains("size: 80mm ' + mm + 'mm"), reason: 'a page as long as the receipt');
    final voided = receiptHtml(salePrinted('Druk Pool', Sale(id: 'v', venueId: _venueId, shiftId: 's1', subtotal: 1, total: 1,
        method: PaymentMethod.cash, createdAt: DateTime.utc(2026), isVoided: true, voidReason: 'Mistake')), ReceiptPrinter.page);
    expect(voided, contains('VOIDED: MISTAKE'));
    expect(voided, contains('max-width: 420px'));
  });

  group('GST', () {
    const physio = SalesItem(id: 'i4', venueId: _venueId, name: 'Physio session', price: 500, gstExempt: true);

    test('the rate of what is left to pay of the taxable part, to the nearest Ngultrum: as sales_gst_of() works it out', () {
      int gst(int subtotal, int taxable, int discount, [int rate = 5]) =>
          gstOn(subtotal: subtotal, taxable: taxable, discount: discount, rate: rate);
      expect(gst(30, 30, 0), 2, reason: '1.50 rounds up');
      expect(gst(20, 20, 0), 1);
      expect(gst(29, 29, 0), 1, reason: '1.45 rounds down');
      expect(gst(590, 90, 30), 4, reason: 'the discount comes off the taxable part in proportion');
      expect(gst(500, 0, 0), 0, reason: 'nothing taxable');
      expect(gst(30, 30, 0, 0), 0, reason: 'GST off');
      expect(gst(100, 100, 0, 7), 7, reason: 'the rate the owner set');
    });

    test('the cart adds GST on top, leaves exempt lines out, and keeps its rate as it changes', () {
      var cart = Cart.empty.withGstRate(5).add(water).add(water).add(water).add(physio).withDiscount(30);
      expect((cart.subtotal, cart.taxable, cart.gst, cart.total), (590, 90, 4, 564));
      cart = cart.setQuantity(0, 1).addCustom('Towel', 100);
      expect(cart.gstRate, 5);
      expect(cart.gst, gstOn(subtotal: 630, taxable: 130, discount: 30, rate: 5));
      expect(Cart.empty.add(water).total, 30, reason: 'no GST until it is on');
      expect(Cart.empty.addCustom('Consultation', 200, gstExempt: true).lines.single.toJson(),
          {'name': 'Consultation', 'price': 200, 'quantity': 1, 'gst_exempt': true});
    });

    test("a refused ticket takes the price list's prices now", () {
      final cart = Cart.empty.withGstRate(5).add(water).addCustom('Locker', 50).repriced(const [
        SalesItem(id: 'i1', venueId: _venueId, name: 'Bottled water', price: 40, gstExempt: true),
      ]);
      expect((cart.lines.first.price, cart.lines.first.gstExempt, cart.lines.last.name), (40, true, 'Locker'));
      expect(cart.gst, 3, reason: 'only the locker is taxed now: 2.50 rounds up');
    });

    test('a sale with GST is a tax invoice: the TPN, the GST and the exempt lines, on WhatsApp and printed', () {
      final s = Sale(
        id: 'g',
        venueId: _venueId,
        shiftId: 's1',
        receiptNo: 8,
        subtotal: 590,
        discount: 30,
        gst: 4,
        gstRate: 5,
        gstNumber: 'BAB12345',
        total: 564,
        method: PaymentMethod.cash,
        sellerName: 'Dawa Desk',
        createdAt: DateTime.utc(2026, 12, 22, 4, 30),
        lines: const [
          SaleLine(itemId: 'i1', name: 'Bottled water', unitPrice: 30, quantity: 3),
          SaleLine(itemId: 'i4', name: 'Physio session', unitPrice: 500, quantity: 1, gstExempt: true),
        ],
      );
      final message = saleMessage('Druk Pool', s);
      expect(message, startsWith('*Druk Pool*\nTPN: BAB12345\nTax invoice No. 8\n'));
      expect(message, contains('Physio session (no GST)\n   1 × Nu. 500'));
      expect(message, contains('Subtotal: Nu. 590\nDiscount: -Nu. 30\nBefore GST: Nu. 560\nGST 5%: Nu. 4\n*TOTAL: Nu. 564*'));
      final roll = receiptHtml(salePrinted('Druk Pool', s), ReceiptPrinter.thermal80);
      expect(roll, contains('TAX INVOICE'));
      expect(roll, contains('TPN</td><td class="r">BAB12345'));
      expect(roll, contains('GST 5%</td><td class="r">Nu. 4'));
      expect(roll, contains('Physio session (no GST)'));
      expect(saleMessage('Druk Pool', sale('p', 300)), isNot(contains('GST')), reason: 'without GST, as before');
    });

    test('takings say the GST in them; the discount share leaves it out', () {
      final summary = summarizeSales([
        Sale(id: 'a', venueId: _venueId, shiftId: 's1', subtotal: 200, gst: 10, gstRate: 5, gstNumber: 'X', total: 210,
            method: PaymentMethod.cash, createdAt: DateTime.utc(2026)),
        Sale(id: 'b', venueId: _venueId, shiftId: 's1', subtotal: 100, discount: 20, total: 80, method: PaymentMethod.cash,
            createdAt: DateTime.utc(2026)),
      ]);
      expect((summary.total, summary.gst, summary.discountShare), (290, 10, 7));
    });

    test('the GST setting as the database gives it', () {
      final off = SalesGst.fromJson({'registered': false, 'gst_number': null, 'gst_rate': 5, 'rate': 0});
      expect((off.charged, off.percent, off.rate), (false, 5, 0));
      final on = SalesGst.fromJson({'registered': true, 'gst_number': 'BAB12345', 'gst_rate': 7, 'rate': 7});
      expect((on.charged, on.percent, on.rate, on.gstNumber), (true, 7, 7, 'BAB12345'));
    });
  });

  test("the bank QR comes from the organisation's payment settings, or nothing", () {
    String url(String path) => 'https://x/$path';
    expect(CounterPayQr.fromSettings(null, url), isNull);
    expect(CounterPayQr.fromSettings({'account_number': '', 'payment_qr_path': null}, url), isNull);
    final pay = CounterPayQr.fromSettings(
        {'bank_name': 'Bank of Bhutan', 'account_number': '200123456789', 'account_name': 'Druk Pool', 'payment_qr_path': 'v/qr.png'}, url)!;
    expect(pay.qrImageUrl, 'https://x/v/qr.png');
    expect(pay.spacedNumber, '2001 2345 6789');
  });

  test('the price list by category, Other last', () {
    expect(itemsByCategory([cap, pass, water]).keys.toList(), ['Drinks', 'Services', 'Other']);
  });

  test('takings leave voided sales out, and count them apart', () {
    final s = summarizeSales([
      sale('a', 300),
      sale('b', 120, method: PaymentMethod.bank),
      sale('c', 999, voided: true),
    ]);
    expect(s.total, 420);
    expect(s.count, 2);
    expect(s.voided, 1);
    expect(s.average, 210);
    expect(s.byMethod, {PaymentMethod.cash: 300, PaymentMethod.bank: 120});
    expect(s.items.single.name, 'Day pass');
  });

  test('a split sale: each part by its method, only the cash part in the drawer', () {
    final s = Sale.fromJson({
      'id': 'c3', 'venue_id': _venueId, 'shift_id': 's1', 'subtotal': 80, 'total': 80, 'method': 'credit', 'status': 'completed',
      'created_at': '2026-12-10T03:00:00Z', 'due_on': '2099-01-15', 'paid_now': 50,
      'paid_parts': [{'method': 'cash', 'amount': 50, 'reference': null, 'payment_id': 'x'}],
    });
    final sum = summarizeSales([s]);
    expect((sum.total, sum.owed), (80, 30));
    expect(sum.byMethod, {PaymentMethod.cash: 50, PaymentMethod.credit: 30});
    expect((s.methodText, s.toPayLine), ('Split · due 15 Jan', 'Nu. 30 by 15 Jan 2099'));
    final shift = SalesShift.fromJson({'id': 's1', 'venue_id': _venueId, 'opened_at': '2026-12-10T03:00:00Z', 'opening_cash': 500});
    expect(expectedCash(shift, [s]), 550);
  });

  test('a discount by percentage says so on the receipts; one by amount does not', () {
    Sale sold(int? percent) => Sale.fromJson({
          'id': 'd', 'venue_id': _venueId, 'shift_id': 's1', 'subtotal': 250, 'discount': 25, 'discount_percent': percent, 'total': 225,
          'method': 'cash', 'status': 'completed', 'created_at': '2026-12-10T03:00:00Z',
        });
    expect(saleMessage('Peak', sold(10)), contains('Discount (10%): -Nu. 25'));
    expect(salePrinted('Peak', sold(10)).sums, contains(('Discount (10%)', '- Nu. 25')));
    expect(saleMessage('Peak', sold(null)), contains('Discount: -Nu. 25'));
  });

  test('a sale paid two ways: each by its method, nothing owed, only the cash in the drawer', () {
    final s = Sale.fromJson({
      'id': 'c4', 'venue_id': _venueId, 'shift_id': 's1', 'subtotal': 1500, 'total': 1500, 'method': 'cash', 'status': 'completed',
      'created_at': '2026-12-10T03:00:00Z', 'paid_now': 0,
      'paid_parts': [{'method': 'cash', 'amount': 1400}, {'method': 'bank', 'amount': 100, 'reference': 'J1'}],
    });
    final sum = summarizeSales([s]);
    expect((sum.total, sum.owed, s.isOwed), (1500, 0, false));
    expect(sum.byMethod, {PaymentMethod.cash: 1400, PaymentMethod.bank: 100});
    expect(s.methodText, 'Cash + Bank transfer');
    expect(saleMessage('Peak', s), allOf(contains('Paid: Nu. 1,400 by Cash'), contains('Paid: Nu. 100 by Bank transfer (Ref. J1)')));
    final shift = SalesShift.fromJson({'id': 's1', 'venue_id': _venueId, 'opened_at': '2026-12-10T03:00:00Z', 'opening_cash': 500});
    expect(expectedCash(shift, [s]), 1900);
  });

  test('a credit paid bit by bit: the receipt says each part and what is left', () {
    final json = {
      'id': 'c9', 'venue_id': _venueId, 'shift_id': 's1', 'subtotal': 50, 'gst': 3, 'gst_rate': 5, 'total': 53, 'method': 'credit',
      'status': 'completed', 'created_at': '2026-12-10T03:00:00Z', 'due_on': '2027-01-30',
      'paid_parts': [{'method': 'cash', 'amount': 20}, {'method': 'bank', 'amount': 20, 'reference': '43434'}],
      'credit_parts': [{'method': 'cash', 'amount': 5, 'reference': null, 'paid_at': '2026-12-31T03:00:00Z', 'shift_id': 's2'}],
    };
    final s = Sale.fromJson(json);
    expect((s.creditAmount, s.creditLeft, s.isOwed, s.toPayLine), (13, 8, true, 'Nu. 8 by 30 Jan 2027'));
    expect(s.creditPartLines, [('Paid 31 Dec', 'Nu. 5 by Cash')]);
    expect((summarizeSales([s]).owed, summarizeSales([s]).byMethod[PaymentMethod.credit]), (8, 13));
    expect(salePrinted('Peak', s).payment, containsAllInOrder([('Paid 31 Dec', 'Nu. 5 by Cash'), ('To pay', 'Nu. 8 by 30 Jan 2027')]));
    expect(saleMessage('Peak', s), contains('*To pay: Nu. 8 by 30 Jan 2027*'));
    final done = Sale.fromJson({...json, 'credit_paid_at': '2027-01-05T03:00:00Z', 'credit_paid_method': 'bank'});
    expect((done.isOwed, done.creditPaidLine), (false, 'Nu. 8, 5 Jan 2027, by Bank transfer'));
  });

  test('a sale on credit: owed until paid; its cash counts in the drawer it was paid into', () {
    final owed = Sale.fromJson({
      'id': 'c1', 'venue_id': _venueId, 'shift_id': 's1', 'subtotal': 80, 'total': 80, 'method': 'credit',
      'status': 'completed', 'customer_name': 'Pema', 'payment_id': 'pay1', 'created_at': '2026-12-10T03:00:00Z',
    });
    expect((owed.isOwed, owed.methodText, owed.paymentId), (true, 'Credit · owed', 'pay1'));
    expect(saleMessage('Peak Fitness', owed), contains('*To pay: Nu. 80*'));
    final paid = Sale.fromJson({
      'id': 'c2', 'venue_id': _venueId, 'shift_id': 's1', 'subtotal': 80, 'total': 80, 'method': 'credit',
      'status': 'completed', 'created_at': '2026-12-10T03:00:00Z', 'credit_paid_at': '2026-12-11T03:00:00Z',
      'credit_paid_method': 'cash',
    });
    expect((paid.isOwed, paid.methodText, paid.creditPaidLine), (false, 'Credit · paid', '11 Dec 2026, by Cash'));
    expect(summarizeSales([owed, paid, sale('a', 300)]).owed, 80);
    final shift = SalesShift.fromJson({
      'id': 's1', 'venue_id': _venueId, 'opened_at': '2026-12-10T03:00:00Z', 'opening_cash': 500, 'credit_cash': 80,
    });
    expect(expectedCash(shift, [sale('a', 300), owed]), 880, reason: 'a credit sale puts no cash in; credit paid in cash does');
  });

  test('how many are left, as the till says it', () {
    SalesItem item(int? n) => SalesItem.fromJson({'id': 'x', 'venue_id': _venueId, 'name': 'Water', 'price': 30, 'in_stock': n});
    expect([item(null), item(3), item(0), item(-2)].map((i) => i.stockText), [null, '3 left', 'Out of stock', 'Out of stock']);
  });

  test("a shift's drawer: what it started with and its cash sales", () {
    final shift = SalesShift(id: 's1', venueId: _venueId, openedAt: DateTime.now(), openingCash: 500);
    final sales = [
      sale('a', 300),
      sale('b', 120, method: PaymentMethod.bank),
      sale('c', 50, voided: true),
      sale('d', 70, shift: 'other'),
    ];
    expect(expectedCash(shift, sales), 800);
    final billPaid = SalesShift.fromJson({'id': 's1', 'venue_id': _venueId, 'opened_at': '2026-12-10T03:00:00Z', 'opening_cash': 500, 'cash_paid_out': 200});
    expect(expectedCash(billPaid, sales), 600, reason: 'a bill paid out of it');
    final closed = SalesShift.fromJson({
      'id': 's1', 'venue_id': _venueId, 'opened_at': '2026-12-10T03:00:00Z', 'opening_cash': 500,
      'closed_at': '2026-12-10T11:00:00Z', 'expected_cash': 800, 'counted_cash': 780, 'opener': {'full_name': 'Dawa Desk'},
    });
    expect(closed.difference, -20);
    expect(closed.openerName, 'Dawa Desk');
  });

  test('takings by day, oldest first, and the periods', () {
    final today = BhutanTime.today();
    expect(dailyTakings([sale('a', 300), sale('b', 100, daysAgo: 2), sale('c', 50, daysAgo: 9)], today, 7), [0, 0, 0, 0, 100, 0, 300]);
    expect(SalesPeriod.week.from(today), DateTime(today.year, today.month, today.day - 6));
    expect(SalesPeriod.month.from(today).day, 1);
  });

  test('a drawer PIN: 4 digits, not easy to guess; and what a refused one says', () {
    expect(drawerPinProblem('4826'), isNull);
    for (final weak in ['1111', '1234', '6543', '0123']) {
      expect(drawerPinProblem(weak), contains('harder to guess'), reason: weak);
    }
    expect(drawerPinProblem('482'), 'A PIN is 4 digits.');
    expect(drawerPinProblem('48a6'), 'A PIN is 4 digits.');
    expect(drawerPinRefusal({'error': 'wrong_pin', 'tries_left': 3}), 'Wrong PIN. 3 tries left.');
    expect(drawerPinRefusal({'error': 'wrong_pin', 'tries_left': 1}), contains('locks for 15 minutes'));
    expect(drawerPinRefusal({'error': 'locked', 'minutes': 12}), contains('Try again in 12 minutes'));
    expect(drawerPinRefusal({'error': 'no_pin'}), contains('Ask the owner'));
  });

  test('routes know their organisation', () {
    expect(SalesRoutes.venueIdIn(SalesRoutes.counterFor(_venueId)), _venueId);
    expect(SalesRoutes.venueIdIn(SalesRoutes.overviewFor(_venueId)), _venueId);
    expect(SalesRoutes.venueIdIn('/gyms/$_venueId/manage'), isNull);
  });

  group('pages', () {
    final venue = Venue.fromJson({
      'id': _venueId,
      'type': 'swimming_pool',
      'name': 'Druk Pool',
      'dzongkhag': 'Thimphu',
      'verification_status': 'verified',
      'created_at': '2026-11-01T00:00:00Z',
    });
    test('Sales opens on the counter for anyone who sells; for a manager who only manages, on the overview', () {
      expect(salesHomeFor(VenueAccess(venue, VenueRole.owner)), SalesRoutes.counterFor(_venueId));
      expect(salesHomeFor(VenueAccess(venue, VenueRole.staff, permissions: const {SalesPermission.counter})),
          SalesRoutes.counterFor(_venueId));
      expect(salesHomeFor(VenueAccess(venue, VenueRole.staff, permissions: const {SalesPermission.manage})),
          SalesRoutes.overviewFor(_venueId));
    });

    List<Override> overrides(
        {required String role,
        bool shiftOpen = true,
        bool pinSet = true,
        SalesRepository? repo,
        SalesGst gst = SalesGst.none,
        Set<String>? rights,
        GoodsStockBook? book,
        List<SalesShift> closedShifts = const []}) {
      final permissions = rights ?? (role == VenueRole.staff ? const {SalesPermission.counter} : const <String>{});
      final shift = SalesShift(id: 's1', venueId: _venueId, openedBy: 'u1', openerName: 'Dawa Desk', openedAt: DateTime.now().toUtc(), openingCash: 500);
      final sales = [sale('a', 300), sale('b', 120, method: PaymentMethod.bank), sale('c', 250, daysAgo: 3)];
      return [
        currentUserIdProvider.overrideWithValue('u1'),
        venueAccessProvider.overrideWith((ref, id) async => VenueAccess(venue, role, permissions: permissions)),
        myVenuesProvider.overrideWith((ref) async => [MyVenue(venue, role, permissions: permissions)]),
        myOpenShiftProvider.overrideWith((ref, id) async => shiftOpen ? shift : null),
        salesItemsProvider.overrideWith((ref, id) async => const [water, pass, cap]),
        salesGstProvider.overrideWith((ref, id) async => gst),
        shiftSalesProvider.overrideWith((ref, id) async => sales),
        salesProvider.overrideWith((ref, q) async => sales),
        salesShiftsProvider.overrideWith((ref, id) async => [shift, ...closedShifts]),
        counterPayQrProvider.overrideWith(
            (ref, id) async => const CounterPayQr(bankName: 'Bank of Bhutan', accountNumber: '200123456789', accountName: 'Druk Pool Ltd')),
        unreadCountProvider.overrideWithValue(0),
        myDrawerPinProvider.overrideWith((ref, id) async => DrawerPinStatus(isSet: pinSet)),
        drawerPinsProvider.overrideWith((ref, id) async => [
              DrawerPin(userId: 'u1', name: 'Sonam Owner', roleName: 'Owner', setAt: pinSet ? DateTime.now() : null),
              const DrawerPin(userId: 'u2', name: 'Dawa Desk', roleName: 'Front desk'),
            ]),
        if (repo != null) salesRepositoryProvider.overrideWithValue(repo),
      ];
    }

    Future<void> show(WidgetTester tester, Widget page, Size size,
        {String role = VenueRole.owner,
        bool dark = false,
        bool shiftOpen = true,
        bool pinSet = true,
        SalesRepository? repo,
        SalesGst gst = SalesGst.none,
        Set<String>? rights,
        XFile Function()? file,
        GoodsStockBook? book,
        List<SalesShift> closedShifts = const []}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: [
          ...overrides(role: role, shiftOpen: shiftOpen, pinSet: pinSet, repo: repo, gst: gst, rights: rights, closedShifts: closedShifts),
          if (book != null) goodsStockBookProvider.overrideWithValue(book),
          if (file != null) pickExcelFileProvider.overrideWithValue(() async => file()),
        ],
        child: MaterialApp(theme: dark ? AppTheme.dark : AppTheme.light, home: page),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('Stock is in the menu for the owner and whoever has the right to it', (tester) async {
      var inventory = const <String>[];
      Future<List<String>> menu(String role, Set<String> rights) async {
        List<String>? labels;
        await tester.pumpWidget(ProviderScope(
          key: UniqueKey(),
          overrides: overrides(role: role, rights: rights),
          child: Consumer(builder: (context, ref, _) {
            final nav = salesNavigation(ref, SalesRoutes.counterFor(_venueId), name: 'Sales', icon: Icons.sell_outlined, color: Colors.green);
            inventory = [for (final s in nav?.sections ?? const <NavSection>[]) for (final d in s.items) if (d.label == 'Inventory') for (final t in d.tabs) t.label];
            labels = [for (final s in nav?.sections ?? const <NavSection>[]) for (final d in s.items) d.label];
            return const SizedBox();
          }),
        ));
        await tester.pumpAndSettle();
        return labels!;
      }

      expect(await menu(VenueRole.owner, const {}),
          ['Point of sale', 'Cash drawer', 'Sales', 'Inventory', 'GST']);
      expect(inventory, ['Items & stock', 'Categories'], reason: 'Inventory opens on the items');
      expect(await menu(VenueRole.staff, const {SalesPermission.counter}), isNot(contains('Items & stock')));
      expect(await menu(VenueRole.staff, const {SalesPermission.manage}), contains('Inventory'));
      expect(await menu(VenueRole.staff, const {SalesPermission.counter, SalesPermission.stock}), ['Point of sale', 'Cash drawer', 'Receipts', 'Items & stock']);
      expect(await menu(VenueRole.staff, const {SalesPermission.stock}), ['Items & stock']);
      expect(await menu(VenueRole.staff, const {SalesPermission.counter, 'office.assets'}), contains('Items & stock'));
      expect(salesHomeFor(VenueAccess(venue, VenueRole.staff, permissions: const {SalesPermission.stock})), SalesRoutes.itemsFor(_venueId));
    });

    for (final (name, size) in [('computer', const Size(1440, 1000)), ('phone', const Size(390, 844))]) {
      for (final dark in [false, true]) {
        testWidgets('the counter fits a $name, ${dark ? 'dark' : 'light'}, rings items up and takes the cash', (tester) async {
          final repo = _FakeRepo();
          await show(tester, const CounterScreen(venueId: _venueId), size, dark: dark, repo: repo);
          expect(tester.takeException(), isNull);
          expect(find.textContaining('Cash drawer open since'), findsOneWidget);
          await tester.tap(find.text('Day pass'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Bottled water'));
          await tester.pumpAndSettle();
          // The Charge key stays in sight: under the ticket at a till, in the bar on a phone.
          expect(find.text('Charge Nu. 280'), findsOneWidget);
          await tester.tap(find.text('Charge Nu. 280'));
          await tester.pumpAndSettle();
          expect(find.text('Take payment'), findsOneWidget);
          await tester.tap(find.text('Nu. 500'));
          await tester.pumpAndSettle();
          expect(find.text('Change to give'), findsOneWidget);
          expect(find.text('Nu. 220'), findsOneWidget);
          await tester.tap(find.text('Complete sale'));
          await tester.pumpAndSettle();
          expect(repo.method, PaymentMethod.cash);
          expect(repo.cart!.total, 280);
          expect(find.text('Sale recorded'), findsOneWidget);
          expect(find.descendant(of: find.byType(SaleReceipt), matching: find.text('7')), findsOneWidget, reason: 'its receipt number');
          expect(find.text('Change'), findsOneWidget);
          expect(find.bySemanticsLabel('QR code of the bill'), findsNothing, reason: 'the receipt has no QR');
          await tester.tap(find.text('Next sale'));
          await tester.pumpAndSettle();
          expect(find.text('Charge'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('the sales overview fits a $name, ${dark ? 'dark' : 'light'}', (tester) async {
          await show(tester, const SalesOverviewScreen(venueId: _venueId), size, dark: dark);
          expect(tester.takeException(), isNull);
          expect(find.text('Takings'), findsOneWidget);
          expect(find.text('Best sellers'), findsOneWidget);
          expect(find.text('Daily average'), findsOneWidget);
          expect(find.textContaining('Best day, '), findsOneWidget);
          // One sale is from 3 days ago: the last 7 days hold it whatever the date, this month doesn't on the 1st to 3rd.
          await tester.tap(find.text('7D'));
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(find.text('How people paid'), 200, scrollable: find.byType(Scrollable).first);
          await tester.pumpAndSettle();
          expect(find.text('82%'), findsOneWidget, reason: 'cash: 550 of 670');
          expect(find.text('18%'), findsOneWidget);
          await tester.scrollUntilVisible(find.byType(SaleRow).first, 200, scrollable: find.byType(Scrollable).first);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('each card of the sales overview opens all that is behind it', (tester) async {
      await show(tester, const SalesOverviewScreen(venueId: _venueId), const Size(390, 844));
      Future<void> open(String card, List<String> parts) async {
        final tile = find.descendant(of: find.byType(PosStat), matching: find.text(card));
        // Mid-screen: at the very top it would sit under the frosted top bar.
        await Scrollable.ensureVisible(tester.element(tile), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.tap(tile);
        await tester.pumpAndSettle();
        for (final part in parts) {
          expect(find.text(part), findsOneWidget, reason: '$card shows $part');
        }
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
      }

      await open('Takings', ['HOW IT ADDS UP', 'HOW PEOPLE PAID', 'WHO SOLD']);
      await open('Sales', ['BY TIME OF DAY', 'EVERY SALE']);
      await open('Average sale', ['SALE SIZES', 'THE LARGEST SALES']);
      await open('Discounts given', ['No discounts in this period.']);
    });

    testWidgets("a whole sale by the keyboard: the counter's shortcuts, and the list of them", (tester) async {
      Future<void> press(LogicalKeyboardKey key, {String? character, LogicalKeyboardKey? held}) async {
        if (held != null) await tester.sendKeyDownEvent(held);
        await tester.sendKeyEvent(key, character: character);
        if (held != null) await tester.sendKeyUpEvent(held);
        await tester.pumpAndSettle();
      }

      final repo = _FakeRepo();
      await show(tester, const CounterScreen(venueId: _venueId), const Size(1440, 1000), repo: repo);
      await press(LogicalKeyboardKey.f2);
      expect(find.text('Take payment'), findsNothing, reason: 'nothing to charge yet');

      // The list says every key, Take payment's too; the page's keys wait under it.
      await press(LogicalKeyboardKey.slash, character: '?');
      expect(find.text('Keyboard shortcuts'), findsOneWidget);
      expect(find.text('Taking the payment'), findsOneWidget);
      await press(LogicalKeyboardKey.f4);
      expect(find.text('Add to sale'), findsNothing);
      await press(LogicalKeyboardKey.escape);
      expect(find.text('Keyboard shortcuts'), findsNothing);

      await press(LogicalKeyboardKey.slash, character: '/');
      await tester.enterText(find.widgetWithText(TextField, 'Find an item'), 'day');
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>(), isNotNull, reason: 'the cursor stays while typing');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Charge Nu. 250'), findsOneWidget);
      await press(LogicalKeyboardKey.equal, character: '+');
      expect(find.text('Charge Nu. 250'), findsOneWidget, reason: 'typing in the search still');
      await press(LogicalKeyboardKey.escape);
      await press(LogicalKeyboardKey.equal, character: '+');
      expect(find.text('Charge Nu. 500'), findsOneWidget);
      await press(LogicalKeyboardKey.minus, character: '-');
      await press(LogicalKeyboardKey.minus, character: '-');
      expect(find.text('Charge Nu. 250'), findsOneWidget, reason: 'never takes the last one off');

      await press(LogicalKeyboardKey.f8);
      expect(find.text('Scan to pay'), findsOneWidget);
      await press(LogicalKeyboardKey.escape);
      await press(LogicalKeyboardKey.f4);
      expect(find.text('Add to sale'), findsOneWidget);
      await press(LogicalKeyboardKey.escape);

      await press(LogicalKeyboardKey.f2);
      expect(find.text('Take payment'), findsOneWidget);
      // Take payment alone says its keys on hover, to stay clean.
      expect(find.descendant(of: find.byType(Dialog), matching: find.byType(Keycaps)), findsNothing);
      await press(LogicalKeyboardKey.escape);
      expect(find.text('Take payment'), findsNothing);
      await press(LogicalKeyboardKey.f2);
      await press(LogicalKeyboardKey.digit2, held: LogicalKeyboardKey.altLeft);
      await tester.enterText(find.widgetWithText(TextField, 'Journal number'), '554433');
      // From inside that field to cash, which is then typed at once.
      await press(LogicalKeyboardKey.digit1, held: LogicalKeyboardKey.altLeft);
      await press(LogicalKeyboardKey.digit5, character: '5');
      expect(find.text('Still to pay'), findsOneWidget);
      await press(LogicalKeyboardKey.enter, held: LogicalKeyboardKey.controlLeft);
      expect(repo.method, isNull, reason: 'Nu. 5 is not enough');
      await press(LogicalKeyboardKey.digit2, held: LogicalKeyboardKey.altLeft);
      await press(LogicalKeyboardKey.enter, held: LogicalKeyboardKey.controlLeft);
      expect(repo.method, PaymentMethod.bank);
      expect(repo.reference, '554433');
      expect(find.text('Sale recorded'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the shortcuts are on the buttons at a computer, not on a phone', (tester) async {
      for (final (size, shown) in [(const Size(1440, 1000), true), (const Size(1000, 800), true), (const Size(390, 844), false)]) {
        await show(tester, const CounterScreen(venueId: _venueId), size);
        expect(find.text('F2'), shown ? findsOneWidget : findsNothing);
        expect(find.text('F4'), shown ? findsOneWidget : findsNothing);
        expect(find.byType(ShortcutsButton), shown ? findsOneWidget : findsNothing);
        expect(tester.takeException(), isNull, reason: '$size');
      }
    });

    testWidgets('paying by QR: the bill and the amount shown to the customer, the bank account, the journal number', (tester) async {
      final repo = _FakeRepo();
      await show(tester, const CounterScreen(venueId: _venueId), const Size(1440, 1000), repo: repo);
      await tester.tap(find.text('Day pass'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Show the customer: their bill and the QR code to pay (F8)'));
      await tester.pumpAndSettle();
      expect(find.text('Scan to pay'), findsOneWidget);
      expect(find.text('TO PAY'), findsOneWidget);
      expect(find.text('Druk Pool Ltd'), findsOneWidget);
      expect(find.text('2001 2345 6789'), findsOneWidget);
      await tester.tap(find.text('Back to the sale'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Charge Nu. 250'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bank transfer'));
      await tester.pumpAndSettle();
      expect(find.text('Scan, then type this amount in the bank app'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Journal number'), '554433');
      await tester.tap(find.text('Complete sale'));
      await tester.pumpAndSettle();
      expect(repo.method, PaymentMethod.bank);
      expect(repo.reference, '554433');
      expect(find.text('Sale recorded'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('on credit: only with the customer on the ticket, who then owes it', (tester) async {
      for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
        final repo = _FakeRepo();
        await show(tester, const CounterScreen(venueId: _venueId), size, repo: repo);
        await tester.tap(find.text('Day pass').first);
        await tester.pumpAndSettle();
        if (size.width < 760) {
          await tester.tap(find.text('See the sale'));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('Charge Nu. 250').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Credit'));
        await tester.pumpAndSettle();
        expect(find.textContaining('a sale on credit needs who owes it'), findsOneWidget);
        await tester.tap(find.text('Complete sale on credit'));
        await tester.pumpAndSettle();
        expect(repo.cart, isNull, reason: 'nobody to owe it');
        await tester.tap(find.byTooltip('Back to the sale'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Add customer'));
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextField, 'Name (optional)'), 'Tashi');
        await tester.tap(find.text('Charge Nu. 250').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Credit'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Tashi pays Nu. 250 later'), findsOneWidget);
        await tester.enterText(find.widgetWithText(TextField, 'Note (optional)'), 'Pays on Friday');
        await tester.ensureVisible(find.text('In a week'));
        await tester.tap(find.text('In a week'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Complete sale on credit'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Complete sale on credit'));
        await tester.pumpAndSettle();
        expect((repo.method, repo.reference, repo.customerName), (PaymentMethod.credit, 'Pays on Friday', 'Tashi'));
        expect((repo.credit?.dueOn, repo.credit?.paidNow), (BhutanTime.today().add(const Duration(days: 7)), 0));
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('split payment: part now, the rest by a date', (tester) async {
      for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
        final repo = _FakeRepo();
        await show(tester, const CounterScreen(venueId: _venueId), size, repo: repo);
        await tester.tap(find.text('Day pass').first);
        await tester.pumpAndSettle();
        if (size.width < 760) {
          await tester.tap(find.text('See the sale'));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('Add customer'));
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextField, 'Name (optional)'), 'Tashi');
        await tester.tap(find.text('Charge Nu. 250').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Split payment'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const ValueKey('part-cash')), '100');
        await tester.pumpAndSettle();
        expect(find.textContaining('Tashi pays Nu. 150 later'), findsOneWidget);
        await tester.ensureVisible(find.text('In a week'));
        await tester.tap(find.text('In a week'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Complete sale'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Complete sale'));
        await tester.pumpAndSettle();
        expect((repo.method, repo.credit?.paidNow, repo.credit?.paid.single.method), (PaymentMethod.credit, 100, PaymentMethod.cash));
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('the customer and a percentage off, forgotten on the ticket, are given while paying', (tester) async {
      for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
        final repo = _FakeRepo();
        await show(tester, const CounterScreen(venueId: _venueId), size, repo: repo);
        await tester.tap(find.text('Day pass').first);
        await tester.pumpAndSettle();
        if (size.width < 760) {
          await tester.tap(find.text('See the sale'));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('Charge Nu. 250').last);
        await tester.pumpAndSettle();
        final dialog = find.byType(Dialog);
        Finder inDialog(Finder f) => find.descendant(of: dialog, matching: f);
        Future<void> tap(Finder f) async {
          await tester.ensureVisible(f);
          await tester.pumpAndSettle();
          await tester.tap(f);
          await tester.pumpAndSettle();
        }

        await tap(inDialog(find.text('Add discount')));
        await tap(inDialog(find.byTooltip('Discount by percentage')));
        // Digits typed in the discount are its own, not cash on the till.
        await tap(inDialog(find.byKey(const ValueKey('discount'))));
        await tester.sendKeyEvent(LogicalKeyboardKey.digit5, character: '5');
        await tester.pumpAndSettle();
        expect(inDialog(find.text('Still to pay')), findsNothing);
        await tester.enterText(inDialog(find.byKey(const ValueKey('discount'))), '100');
        await tester.pumpAndSettle();
        expect(find.text("A discount can't take the whole price"), findsWidgets);
        await tester.enterText(inDialog(find.byKey(const ValueKey('discount'))), '10');
        await tester.pumpAndSettle();
        expect(inDialog(find.text('Nu. 225')), findsWidgets);
        await tap(inDialog(find.text('Credit')));
        await tap(find.text('In a week'));
        await tester.enterText(inDialog(find.widgetWithText(TextField, 'Name *')), 'Tashi');
        await tester.pumpAndSettle();
        expect(find.textContaining('Tashi pays Nu. 225 later'), findsOneWidget);
        await tester.enterText(inDialog(find.widgetWithText(TextField, 'Phone (optional)')), '17');
        await tester.pumpAndSettle();
        await tap(find.text('Complete sale on credit'));
        expect(repo.cart, isNull, reason: 'the phone is not one');
        await tester.enterText(inDialog(find.widgetWithText(TextField, 'Phone (optional)')), '17123456');
        await tester.pumpAndSettle();
        await tap(find.text('Complete sale on credit'));
        expect((repo.customerName, repo.cart?.discount, repo.cart?.total), ('Tashi', 25, 225));
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('split payment: some by bank, the rest in cash, with no customer', (tester) async {
      for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
        final repo = _FakeRepo();
        await show(tester, const CounterScreen(venueId: _venueId), size, repo: repo);
        await tester.tap(find.text('Day pass').first);
        await tester.pumpAndSettle();
        if (size.width < 760) {
          await tester.tap(find.text('See the sale'));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('Charge Nu. 250').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Split payment'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const ValueKey('part-bank')), '100');
        await tester.pumpAndSettle();
        expect(find.textContaining('needs who owes it'), findsOneWidget);
        await tester.ensureVisible(find.byKey(const ValueKey('rest-cash')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('rest-cash')));
        await tester.pumpAndSettle();
        expect(find.textContaining('Nothing goes on credit'), findsOneWidget);
        expect(find.textContaining('needs who owes it'), findsNothing);
        await tester.ensureVisible(find.text('Complete sale'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Complete sale'));
        await tester.pumpAndSettle();
        expect({for (final p in repo.credit!.paid) p.method: p.amount}, {PaymentMethod.cash: 150, PaymentMethod.bank: 100});
        expect(CreditTerms.wireMethod(repo.method, repo.credit), 'split');
        expect(tester.takeException(), isNull);
      }
    });

    Future<void> payCash(WidgetTester tester) async {
      await tester.tap(find.text('Charge Nu. 250'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nu. 500'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Complete sale'));
      await tester.pumpAndSettle();
    }

    testWidgets('a member picked at the till: the sale is theirs, its receipt goes to their WhatsApp', (tester) async {
      final repo = _FakeRepo();
      await show(tester, const CounterScreen(venueId: _venueId), const Size(1440, 1000), repo: repo);
      await tester.tap(find.text('Day pass'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add customer'));
      await tester.pumpAndSettle();
      // The organisation's members in a dropdown, searched by name, card code or phone.
      await tester.tap(find.text('Choose a member'));
      await tester.pumpAndSettle();
      expect(find.text('K7P2QX · 17310011'), findsOneWidget);
      await tester.enterText(find.descendant(of: find.byKey(SearchableDropdown.menuKey), matching: find.byType(TextField)), '1731');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deki Wangmo'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Remove member'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Phone (optional)'), findsNothing, reason: "a member's own phone is used");
      await payCash(tester);
      expect(repo.memberId, 'm1');
      expect(repo.customerName, isNull, reason: 'the database copies the member\'s name');
      expect(find.text('Sale recorded'), findsOneWidget);
      // A till's receipt: its number, date, cashier, customer and their phone, the items in columns.
      expect(find.text('SALES RECEIPT'), findsOneWidget);
      for (final t in ['Receipt No.', 'Cashier', 'Dawa', 'Customer', 'Phone', '17310011', 'QTY', 'RATE', 'AMOUNT', 'TOTAL']) {
        expect(find.descendant(of: find.byType(SaleReceipt), matching: find.text(t)), findsOneWidget, reason: t);
      }
      expect(find.byTooltip('Send to Deki on WhatsApp'), findsOneWidget);
      expect(find.text('Print'), findsNothing, reason: 'printing is on the website');
      expect(tester.takeException(), isNull);
    });

    testWidgets("a walk-in's name and phone go on the sale; a phone that isn't one is refused", (tester) async {
      final repo = _FakeRepo();
      await show(tester, const CounterScreen(venueId: _venueId), const Size(1440, 1000), repo: repo);
      await tester.tap(find.text('Day pass'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add customer'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name (optional)'), 'Tashi');
      await tester.enterText(find.widgetWithText(TextField, 'Phone (optional)'), '12ab');
      await tester.tap(find.text('Charge Nu. 250'));
      await tester.pumpAndSettle();
      expect(find.text('Take payment'), findsNothing);
      expect(find.text("Enter the customer's phone number, e.g. 17123456."), findsOneWidget);
      expect(repo.cart, isNull);
      // The notice goes, and with it what it covered.
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Phone (optional)'), '17 12 34 56');
      await tester.pumpAndSettle();
      await payCash(tester);
      expect(repo.customerName, 'Tashi');
      expect(repo.customerPhone, '+97517123456');
      expect(repo.memberId, isNull);
      expect(find.byTooltip('Send to Tashi on WhatsApp'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no phone on the sale: WhatsApp asks for the number first', (tester) async {
      await show(tester, const CounterScreen(venueId: _venueId), const Size(1440, 1000), repo: _FakeRepo());
      await tester.tap(find.text('Day pass'));
      await tester.pumpAndSettle();
      await payCash(tester);
      expect(find.byWidgetPredicate((w) => w is Keycaps && w.keys == 'W'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyW, character: 'w');
      await tester.pumpAndSettle();
      expect(find.text('Send the receipt on WhatsApp'), findsOneWidget);
      expect(find.text('Choose in WhatsApp'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, "Customer's phone"), '12ab');
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(find.text('Enter their phone number, e.g. 17123456.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('picking a category animates its tab without an error', (tester) async {
      await show(tester, const CounterScreen(venueId: _venueId), const Size(1440, 1000));
      await tester.tap(find.text('Drinks').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50)); // Halfway from plain to filled.
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(find.text('Bottled water'), findsOneWidget);
      expect(find.text('Day pass'), findsNothing);
    });

    testWidgets('no shift open: the way to open one first', (tester) async {
      await show(tester, const CounterScreen(venueId: _venueId), const Size(1440, 1000), shiftOpen: false);
      expect(find.text("Your cash drawer isn't open"), findsOneWidget);
      expect(find.text('Open cash drawer'), findsOneWidget);
      expect(find.text('Charge'), findsNothing);
    });

    testWidgets('a cash drawer opens with your own PIN; a wrong one says so and opens nothing', (tester) async {
      final repo = _FakeRepo();
      await show(tester, const CounterScreen(venueId: _venueId), const Size(1440, 1000), shiftOpen: false, repo: repo);
      await tester.tap(find.text('Open cash drawer'));
      await tester.pumpAndSettle();
      final field = find.widgetWithText(TextFormField, 'Your PIN *');
      expect(field, findsOneWidget);
      await tester.enterText(field, '0000');
      await tester.tap(find.widgetWithText(FilledButton, 'Open cash drawer'));
      await tester.pumpAndSettle();
      expect(find.text('Wrong PIN. 4 tries left.'), findsOneWidget);
      expect(repo.openedWithPin, isNull);
      await tester.enterText(field, _FakeRepo.pin);
      await tester.tap(find.widgetWithText(FilledButton, 'Open cash drawer'));
      await tester.pumpAndSettle();
      expect(repo.openedWithPin, _FakeRepo.pin);
    });

    testWidgets('without a PIN no drawer opens: the desk asks the owner, the owner sets their own', (tester) async {
      await show(tester, const CounterScreen(venueId: _venueId), const Size(1440, 1000), shiftOpen: false, pinSet: false,
          role: VenueRole.staff);
      await tester.tap(find.text('Open cash drawer'));
      await tester.pumpAndSettle();
      expect(find.text('You need a cash drawer PIN'), findsOneWidget);
      expect(find.textContaining('Ask the owner to set yours'), findsOneWidget);
      expect(find.text('Set my PIN'), findsNothing);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Open cash drawer')).onPressed, isNull);
      await show(tester, const CounterScreen(venueId: _venueId), const Size(1440, 1000), shiftOpen: false, pinSet: false);
      await tester.tap(find.text('Open cash drawer'));
      await tester.pumpAndSettle();
      expect(find.text('Set my PIN'), findsOneWidget);
    });

    testWidgets('only the owner sees Drawer PINs: everyone who sells, set or not', (tester) async {
      await show(tester, const ShiftsScreen(venueId: _venueId), const Size(1440, 1000), role: VenueRole.staff);
      expect(find.text('Drawer PINs'), findsNothing);
      await show(tester, const ShiftsScreen(venueId: _venueId), const Size(1440, 1000));
      await tester.tap(find.text('Drawer PINs'));
      await tester.pumpAndSettle();
      expect(find.text('Sonam Owner (you)'), findsOneWidget);
      expect(find.textContaining('PIN set Today'), findsOneWidget);
      expect(find.text('Front desk · No PIN yet'), findsOneWidget);
      await tester.tap(find.text('Set PIN'));
      await tester.pumpAndSettle();
      expect(find.text('Cash drawer PIN for Dawa Desk'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextFormField, 'New PIN *'), '1234');
      await tester.enterText(find.widgetWithText(TextFormField, 'Type it again *'), '1234');
      await tester.tap(find.text('Save PIN'));
      await tester.pumpAndSettle();
      expect(find.textContaining('harder to guess'), findsOneWidget);
    });

    testWidgets("Receipts and Cash drawers: each number opens all that's behind it", (tester) async {
      Future<void> open(int tile, List<String> shows) async {
        final card = find.byType(PosStat).at(tile);
        await Scrollable.ensureVisible(tester.element(card), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.tap(card);
        await tester.pumpAndSettle();
        expect(find.byType(DetailsDialog), findsOneWidget, reason: '$tile');
        for (final text in shows) {
          expect(find.descendant(of: find.byType(DetailsDialog), matching: find.text(text)), findsWidgets, reason: '$tile: $text');
        }
        expect(tester.takeException(), isNull, reason: '$tile');
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.byType(DetailsDialog), findsNothing, reason: '$tile');
      }

      for (final size in [const Size(1440, 1000), const Size(390, 844)]) {
        await show(tester, const SalesHistoryScreen(venueId: _venueId), size);
        await open(0, ['Sales']);
        expect(find.text('All sales'), findsNothing, reason: 'already on All sales');
        await open(1, ['Takings']);
        await open(2, ['Discounts given']);
        await open(3, ['Voided']);
        await show(tester, const ShiftsScreen(venueId: _venueId), size);
        await open(0, ['Open now']);
        await open(1, ['Closed']);
        await open(2, ['Short']);
        await open(3, ['Over']);
      }
    });

    testWidgets("a sale's window: Del asks why before it is voided, Esc closes one window at a time", (tester) async {
      for (final size in [const Size(1440, 1000), const Size(1000, 1000), const Size(390, 1400)]) {
        await show(tester, const SalesHistoryScreen(venueId: _venueId), size);
        await tester.ensureVisible(find.byType(SaleRow).first);
        await tester.tap(find.byType(SaleRow).first);
        await tester.pumpAndSettle();
        expect(find.text('Void sale'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$size');
        await tester.sendKeyEvent(LogicalKeyboardKey.delete);
        await tester.pumpAndSettle();
        expect(find.text('Void this sale?'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.text('Void this sale?'), findsNothing);
        expect(find.text('Void sale'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.text('Void sale'), findsNothing);
      }
    });

    testWidgets("the Overview's Sales card: each number opens Sales overview's details for today", (tester) async {
      await show(
          tester,
          const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: SalesOverviewCard(name: 'Sales & counter', description: 'The counter', icon: Icons.point_of_sale_rounded, color: BrandColors.blue),
            ),
          ),
          const Size(1440, 1000));
      for (final (number, title) in [('Sales today', 'Sales'), ('Taken today', 'Takings')]) {
        await tester.tap(find.widgetWithText(ServiceStat, number));
        await tester.pumpAndSettle();
        expect(find.byType(DetailsDialog), findsOneWidget, reason: number);
        expect(find.descendant(of: find.byType(DetailsDialog), matching: find.text(title)), findsWidgets, reason: number);
        expect(find.descendant(of: find.byType(DetailsDialog), matching: find.textContaining('Today')), findsWidgets, reason: number);
        expect(tester.takeException(), isNull, reason: number);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
      }
      // Sales leads to every receipt.
      await tester.tap(find.widgetWithText(ServiceStat, 'Sales today'));
      await tester.pumpAndSettle();
      expect(find.text('All sales'), findsOneWidget);
    });

    testWidgets('the front desk sells, but sees no overview', (tester) async {
      await show(tester, const SalesOverviewScreen(venueId: _venueId), const Size(1440, 1000), role: VenueRole.staff);
      expect(find.text("Your role here doesn't include this"), findsOneWidget);
      await show(tester, const CounterScreen(venueId: _venueId), const Size(1440, 1000), role: VenueRole.staff);
      expect(find.textContaining('Cash drawer open since'), findsOneWidget);
    });

    const gstOn5 = SalesGst(registered: true, gstNumber: 'BAB12345', percent: 5, rate: 5);

    for (final (name, size) in [('computer', const Size(1440, 1000)), ('phone', const Size(390, 844))]) {
      testWidgets('with GST on, the counter on a $name adds it, and the sale is a tax invoice', (tester) async {
        final repo = _FakeRepo();
        await show(tester, const CounterScreen(venueId: _venueId), size, repo: repo, gst: gstOn5);
        await tester.tap(find.text('Day pass'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bottled water'));
        await tester.pumpAndSettle();
        // 280 and 5% (14) on top.
        expect(find.text('Charge Nu. 294'), findsOneWidget);
        await tester.tap(find.text('Charge Nu. 294'));
        await tester.pumpAndSettle();
        expect(find.textContaining('incl. Nu. 14 GST'), findsOneWidget);
        await tester.tap(find.text('Nu. 300'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Complete sale'));
        await tester.pumpAndSettle();
        expect((repo.cart!.gst, repo.cart!.total), (14, 294));
        expect(find.text('TAX INVOICE'), findsOneWidget);
        for (final t in ['TPN', 'BAB12345', 'GST 5%', 'Nu. 14']) {
          expect(find.descendant(of: find.byType(SaleReceipt), matching: find.text(t)), findsOneWidget, reason: t);
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('GST settings fit a $name: the owner turns GST on, with the TPN and the rate', (tester) async {
        final repo = _FakeRepo();
        // In the middle of the screen: not under the top bar.
        Future<void> press(String text) async {
          await Scrollable.ensureVisible(tester.element(find.text(text)), alignment: 0.5);
          await tester.pumpAndSettle();
          await tester.tap(find.text(text));
          await tester.pumpAndSettle();
        }

        await show(tester, const GstSettingsScreen(venueId: _venueId), size, repo: repo);
        expect(find.text('GST IS OFF'), findsOneWidget);
        await tester.tap(find.text('Charge GST'));
        await tester.pumpAndSettle();
        expect(find.text('GST IS ON'), findsOneWidget);
        // The example bill beside the form.
        for (final t in ['GST 5%', 'Nu. 50', 'TO PAY', 'Nu. 1,050', 'Changes not saved yet']) {
          expect(find.text(t), findsOneWidget, reason: t);
        }
        await press('Save');
        expect(find.text('Enter the TPN: it goes on every tax invoice'), findsOneWidget);
        expect(repo.savedGst, isNull);
        await tester.enterText(find.widgetWithText(TextFormField, 'TPN *'), 'bab12345');
        await tester.enterText(find.widgetWithText(TextFormField, 'Percent *'), '7');
        await tester.pumpAndSettle();
        expect(find.text('7% on every sale'), findsOneWidget);
        await press('Save');
        expect(repo.savedGst, (registered: true, gstNumber: 'bab12345', percent: 7, memberships: false, included: false));
        // Membership fees too, if the owner wants: in the fee, not on top.
        await press('GST in membership fees');
        for (final t in ['7% on sales and fees', 'GST in it', 'Nu. 65', 'Nu. 935']) {
          expect(find.text(t), findsOneWidget, reason: t);
        }
        await press('Save');
        expect(repo.savedGst?.memberships, isTrue);
        // And counter prices with GST in them: the example is what they pay.
        await press('Counter prices include GST');
        expect(find.textContaining('use Raise prices below'), findsOneWidget);
        expect(find.text('GST 7%, included'), findsOneWidget);
        expect(find.text('Nu. 1,070'), findsNothing);
        await press('Save');
        expect(repo.savedGst?.included, isTrue);
        expect(tester.takeException(), isNull);
      });
    }

    for (final (name, size, dark) in [('computer', const Size(1440, 1100), false), ('phone', const Size(390, 1000), true)]) {
      testWidgets('prices raised by GST on a $name: looked over first, gone once they include it', (tester) async {
        final repo = _FakeRepo()
          ..prices = GstPrices(rate: 5, raisedAt: DateTime.utc(2027, 1, 1, 6), exempt: 1, items: const [
            (name: 'Bottled water', branch: 'Druk Pool', price: 30, newPrice: 32),
            (name: 'Day pass', branch: 'Druk Pool Paro', price: 200, newPrice: 210),
          ]);
        await show(tester, const GstSettingsScreen(venueId: _venueId), size, dark: dark, repo: repo, gst: gstOn5);
        await Scrollable.ensureVisible(tester.element(find.text('Raise prices')), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Raise prices'));
        await tester.pumpAndSettle();
        for (final t in ['Nu. 32', 'Nu. 210', 'Raise 2 prices']) {
          expect(find.text(t), findsOneWidget, reason: t);
        }
        expect(find.textContaining('already raised by GST on 1 Jan 2027'), findsOneWidget);
        expect(find.textContaining('1 item marked No GST'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(repo.raised, isNull);
        await tester.tap(find.text('Raise prices'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Raise 2 prices'));
        await tester.pumpAndSettle();
        expect(repo.raised, (rate: 5, again: true));
        expect(tester.takeException(), isNull);
        await show(tester, const GstSettingsScreen(venueId: _venueId), size, repo: repo, gst: const SalesGst(registered: true, gstNumber: 'BAB12345', rate: 5, included: true));
        expect(find.text('Raise prices'), findsNothing);
      });
    }

    testWidgets('a manager sees GST settings in the back office, but only the owner changes them', (tester) async {
      await show(tester, const GstSettingsScreen(venueId: _venueId), const Size(1440, 1000),
          role: VenueRole.staff, rights: const {SalesPermission.manage}, gst: gstOn5);
      expect(find.text('GST IS ON'), findsOneWidget);
      expect(find.text('5% on every sale'), findsOneWidget);
      expect(find.text('Only the owner changes GST.'), findsOneWidget);
      expect(find.text('Save'), findsNothing);
      await show(tester, const GstSettingsScreen(venueId: _venueId), const Size(1440, 1000), role: VenueRole.staff);
      expect(find.text("Your role here doesn't include this"), findsOneWidget, reason: 'the desk has no back office');
    });

    for (final (name, size) in [('computer', const Size(1440, 1000)), ('phone', const Size(390, 844))]) {
      testWidgets('items from Excel on a $name: a taken name is told, new ones go in', (tester) async {
        final repo = _FakeRepo();
        var file = _filled(itemsTemplate, [['bottled water', null, 30, null, null, null, 5], ['Day pass', null, 250]]);
        Future<void> choose(String button) async {
          await tester.ensureVisible(find.text(button));
          await tester.runAsync(() => tester.tap(find.text(button)));
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
          await tester.pumpAndSettle();
        }

        await show(tester, const ItemsScreen(venueId: _venueId), size, repo: repo, book: _FakeBook(), file: () => file);
        await tester.tap(find.byIcon(Icons.upload_file_outlined));
        await tester.pumpAndSettle();
        await choose('Choose file');
        expect(find.textContaining('already in Items & stock'), findsNWidgets(2));
        expect(find.textContaining('Write its Quantity'), findsOneWidget, reason: 'the day pass can start being tracked');
        file = _filled(itemsTemplate, [['Green tea', 'Drinks', 40, 'No', 'Yes'], ['Sauna', null, 500, null, null, 'No'], ['Cola', null, 60, null, null, null, 24, 35, 'can', 6],
          ['day pass', 'Other', 250, null, null, null, 9]]);
        await choose('Choose another file');
        await tester.tap(find.text('Import 4 items'));
        await tester.pumpAndSettle();
        expect(repo.imported, [
          {'row': 2, 'name': 'Green tea', 'category': 'Drinks', 'price': 40, 'is_active': false, 'gst_exempt': true,
            'track_stock': true, 'opening_quantity': 0, 'opening_cost': 0, 'unit': '', 'low_at': ''},
          {'row': 3, 'name': 'Sauna', 'category': '', 'price': 500, 'is_active': true, 'gst_exempt': false},
          {'row': 4, 'name': 'Cola', 'category': '', 'price': 60, 'is_active': true, 'gst_exempt': false,
            'track_stock': true, 'opening_quantity': 24, 'opening_cost': 35, 'unit': 'can', 'low_at': '6'},
          {'row': 5, 'item_id': 'i2', 'name': 'Day pass', 'category': 'Services', 'price': 250, 'is_active': true, 'gst_exempt': false,
            'track_stock': true, 'opening_quantity': 9, 'opening_cost': 0, 'unit': '', 'low_at': ''},
        ]);
        expect(tester.takeException(), isNull);
      });
    }

    for (final (name, size) in [('computer', const Size(1440, 1000)), ('phone', const Size(390, 844))]) {
      testWidgets('a new item on a $name keeps stock unless turned off', (tester) async {
        final repo = _FakeRepo();
        Finder field(String label) => find.widgetWithText(TextFormField, label);
        Future<void> add({bool service = false}) async {
          await tester.tap(find.text(size.width >= 700 ? 'Add item' : 'Add'));
          await tester.pumpAndSettle();
          await tester.enterText(field('Name *'), 'Cola');
          await tester.enterText(find.descendant(of: find.byType(MoneyField), matching: find.byType(TextField)), '60');
          await tester.ensureVisible(find.text('Track stock'));
          await tester.pumpAndSettle();
          if (service) {
            await tester.tap(find.text('Track stock'));
            await tester.pumpAndSettle();
            expect(field('Quantity now'), findsNothing);
          } else {
            await tester.enterText(field('Quantity now'), '24');
            await tester.enterText(field('Unit cost (Nu.)'), '35');
            await tester.enterText(field('Unit'), 'can');
            await tester.enterText(field('Reorder level'), '5');
          }
          await tester.tap(find.text('Add').last);
          await tester.pumpAndSettle();
        }

        await show(tester, const ItemsScreen(venueId: _venueId), size, repo: repo, book: _FakeBook());
        await add();
        expect(repo.savedItem, containsPair('track_stock', true));
        expect(repo.savedItem, containsPair('opening_quantity', 24));
        expect(repo.savedItem, containsPair('opening_cost', 35));
        expect(repo.savedItem, allOf(containsPair('unit', 'can'), containsPair('low_at', '5')));
        await add(service: true);
        expect(repo.savedItem!.containsKey('track_stock'), isFalse);
        expect(tester.takeException(), isNull);
      });
    }

    test('an item added from Stock is there when the price list or the counter opens again', () async {
      final repo = _FakeRepo();
      final container = ProviderContainer(overrides: [salesRepositoryProvider.overrideWithValue(repo)]);
      addTearDown(container.dispose);
      final page = container.listen(salesItemsProvider(_venueId), (_, __) {});
      expect(await container.read(salesItemsProvider(_venueId).future), isEmpty);
      page.close();
      await container.pump();
      repo.priceList = const [SalesItem(id: 'i9', venueId: _venueId, name: 'Cola', price: 60, inStock: 24)];
      container.listen(salesItemsProvider(_venueId), (_, __) {});
      expect((await container.read(salesItemsProvider(_venueId).future)).single.name, 'Cola');
    });

    for (final (name, size, dark) in [('computer', const Size(1440, 1200), false), ('small computer', const Size(1000, 900), false), ('phone', const Size(390, 1800), true)]) {
      testWidgets('Items & stock on a $name: one page of prices and stock, by tab and category, one form for both', (tester) async {
        final repo = _FakeRepo();
        final book = _FakeBook();
        Future<void> tap(Finder f) async {
          await tester.ensureVisible(f);
          await tester.pumpAndSettle();
          await tester.tap(f);
          await tester.pumpAndSettle();
        }

        await show(tester, const ItemsScreen(venueId: _venueId), size, dark: dark, repo: repo, book: book, gst: gstOn5);
        expect(tester.takeException(), isNull);
        expect(find.text(size.width > 700 ? '4 bottles' : '4 bottles on hand'), findsOneWidget);
        for (final label in ['Stock value', 'Low stock', 'Sales', 'Gross profit']) {
          await tap(find.descendant(of: find.byType(PosStat), matching: find.text(label)).first);
          expect(find.byType(DetailsDialog), findsOneWidget, reason: label);
          await tester.tapAt(const Offset(4, 4));
          await tester.pumpAndSettle();
        }
        await tap(find.widgetWithText(PosCategoryTab, 'Low stock'));
        expect((find.text('Bottled water').evaluate().length, find.text('Day pass').evaluate().length), (1, 0));
        await tap(find.widgetWithText(PosCategoryTab, 'Not tracked'));
        expect((find.text('Bottled water').evaluate().length, find.text('Day pass').evaluate().length, find.text('Swim cap').evaluate().length), (0, 1, 1));
        await tap(find.widgetWithText(PosCategoryTab, 'Not on sale'));
        expect(find.text('Everything here is on sale.'), findsOneWidget);
        await tap(find.widgetWithText(PosCategoryTab, 'All'));
        await tap(find.byType(SearchableDropdown<String>));
        await tap(find.text('Services').last);
        expect((find.text('Bottled water').evaluate().length, find.text('Day pass').evaluate().length), (0, 1));
        await tap(find.byType(SearchableDropdown<String>));
        await tap(find.text('All categories').last);

        // What is tracked opens its stock, with its price; Change is the one form.
        await tap(find.text('Bottled water'));
        expect(book.opened, ['s1']);
        expect(book.facts, [('Nu. 30', 'Price before GST'), ('Drinks', 'Category'), ('On sale', 'Counter')]);
        final change = book.onChange!();
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextFormField, 'Quantity now'), findsNothing, reason: 'counted by what is recorded');
        await tester.enterText(find.widgetWithText(TextFormField, 'Reorder level'), '8');
        await tap(find.text('Save'));
        expect(await change, isFalse);
        expect(repo.savedItem, allOf(containsPair('track_stock', true), containsPair('unit', 'bottle'), containsPair('low_at', '8'), containsPair('price', 30)));
        await tester.tapAt(const Offset(4, 4));
        await tester.pumpAndSettle();

        // One that isn't counted: its form with the stock turned on.
        await tap(find.text('Stock in'));
        expect(book.opened, ['s1', 'in s1'], reason: 'from its row, the one that is tracked');
        expect(find.text('Start tracking'), findsNothing, reason: 'only on Not tracked');
        if (size.width > 1300) {
          await tap(find.widgetWithText(PosCategoryTab, 'Not tracked'));
          await tap(find.text('Start tracking').first);
          expect(find.widgetWithText(TextFormField, 'Quantity now'), findsOneWidget);
          await tap(find.text('Cancel'));
          await tap(find.widgetWithText(PosCategoryTab, 'All'));
        }
        // What never was goes straight to the form, its switch off.
        await tap(find.text('Day pass'));
        await tap(find.text('Save'));
        expect(repo.savedItem!.containsKey('track_stock'), isFalse);
        expect(tester.takeException(), isNull);
      });
    }

    for (final (name, size) in [('computer', const Size(1440, 1200)), ('phone', const Size(390, 1400))]) {
      testWidgets('categories on a $name: picked or added with an item, renamed, and removed when empty', (tester) async {
        final repo = _FakeRepo();
        Future<void> tap(Finder f) async {
          await tester.ensureVisible(f);
          await tester.pumpAndSettle();
          await tester.tap(f);
          await tester.pumpAndSettle();
        }

        Future<void> nameIt(String text, String button) async {
          await tester.enterText(find.widgetWithText(TextFormField, 'Category name *'), text);
          await tap(find.text(button).last);
        }

        await show(tester, const ItemsScreen(venueId: _venueId), size, repo: repo, book: _FakeBook());
        await tap(find.text('Day pass'));
        await tap(find.byType(SearchableDropdown<String>).last);
        await tap(find.text('Towels').last);
        await tap(find.text('Save'));
        expect(repo.savedItem, containsPair('category', 'Towels'));
        await tap(find.text('Day pass'));
        await tap(find.text('New'));
        await nameIt('Passes', 'Add category');
        await tap(find.text('Save'));
        expect(repo.savedItem, containsPair('category', 'Passes'), reason: 'the new one is picked');

        await show(tester, const CategoriesScreen(venueId: _venueId), size, repo: repo, book: _FakeBook());
        expect(find.byTooltip('Move its items to another category first'), findsNWidgets(2), reason: 'Drinks and Services have items');
        expect(find.text('Items with no category'), findsOneWidget, reason: 'Other, for the one with none');
        expect(find.textContaining('Nu. 48'), findsOneWidget, reason: 'what the drinks are worth');
        await tap(find.byTooltip('Rename Towels'));
        await nameIt('Gym towels', 'Rename');
        await tap(find.byTooltip('Remove Gym towels'));
        await tap(find.text('Remove'));
        expect([for (final c in repo.categoryList) c.name], ['Drinks', 'Services', 'Passes']);
        expect(tester.takeException(), isNull);
      });
    }

    test('prices with GST in them: they pay the price, and every sum says what of it is GST', () {
      const robe = SalesItem(id: 'r', venueId: _venueId, name: 'Robe', price: 1050);
      var cart = Cart.empty.withGstRate(5, included: true).add(robe);
      expect((cart.subtotal, cart.gst, cart.total, cart.gstLabel), (1050, 50, 1050, 'GST 5%, included'));
      cart = cart.addCustom('Physio', 500, gstExempt: true).withDiscountPercent(10);
      expect((cart.discount, cart.gst, cart.total), (155, 45, 1395));
      expect(cart.setQuantity(1, 0).setQuantity(0, 0).gstIncluded, isTrue);
      expect(cart.withGstRate(5).total, 1395 + 47, reason: 'on top: 5% of 945');
      final sale = Sale(id: 's', venueId: _venueId, shiftId: 's1', subtotal: 1050, gst: 50, gstRate: 5, gstIncluded: true, gstNumber: 'X', total: 1050,
          method: PaymentMethod.cash, createdAt: DateTime(2027));
      expect(sale.sums, [('Subtotal', 'Nu. 1,050'), ('Before GST', 'Nu. 1,000'), ('GST 5%', 'Nu. 50')]);
      final s = summarizeSales([sale]);
      expect((s.total, s.gst, s.gstAdded), (1050, 50, 0));
    });

    test('the GST inside a fee: its tax fraction, as the database has it', () {
      expect([gstInside(1050, 5), gstInside(1000, 7), gstInside(1000, 0), gstInside(10, 5), gstInside(11, 5)], [50, 65, 0, 0, 1]);
      expect((gstSample.fees, gstSample.feesUntaxed, gstSample.feesGst, gstSample.charged), (800, 400, 20, 50));
      expect(gstReturnSheet(gstSample, GstPeriod.of(GstSpan.month, DateTime(2026, 12))).rows, contains(equals(['Membership fees in them (before GST)', 800])));
    });

    test('a GST tax period: whole months, filed 30 days after it ends', () {
      final month = GstPeriod.of(GstSpan.month, DateTime(2026, 12, 15));
      expect((month.from, month.to, month.fileBy, month.label), (DateTime(2026, 12), DateTime(2026, 12, 31), DateTime(2027, 1, 30), 'December 2026'));
      expect(month.after.from, DateTime(2027));
      final quarter = GstPeriod.of(GstSpan.quarter, DateTime(2026, 12, 15));
      expect((quarter.fromIso, quarter.toIso, quarter.label), ('2026-10-01', '2026-12-31', 'Oct to Dec 2026'));
      expect(quarter.before, GstPeriod.of(GstSpan.quarter, DateTime(2026, 7)));
      expect(GstPeriod.of(GstSpan.year, DateTime(2026, 5)).fileBy, isNull);
    });

    for (final (name, size, dark) in [('computer', const Size(1440, 1400), false), ('small computer', const Size(1000, 1400), false), ('phone', const Size(390, 1800), true)]) {
      testWidgets('GST report on a $name: the return, its sales and purchases, and what was paid', (tester) async {
        final repo = _FakeRepo()..gstOf = gstSample;
        Future<void> tap(Finder f) async {
          await tester.ensureVisible(f);
          await tester.pumpAndSettle();
          await tester.tap(f);
          await tester.pumpAndSettle();
        }

        await show(tester, const GstReportScreen(venueId: _venueId), size, dark: dark, repo: repo);
        expect(tester.takeException(), isNull);
        expect(find.textContaining('Input tax credit', findRichText: true), findsOneWidget);
        expect(find.textContaining('Nu. 400 of membership fees has no GST in it'), findsOneWidget);
        expect(find.textContaining('67% of these sales had GST'), findsOneWidget);
        for (final label in ['GST on sales', 'GST on purchases', 'This period', 'Still to pay']) {
          await tap(find.descendant(of: find.byType(PosStat), matching: find.text(label)));
          expect(find.byType(DetailsDialog), findsOneWidget, reason: label);
          await tester.tapAt(const Offset(4, 4));
          await tester.pumpAndSettle();
        }
        await tap(find.text('Sales').first);
        expect(find.text('No. 41'), findsOneWidget);
        await tap(find.widgetWithText(PosCategoryTab, 'Voided'));
        expect((find.text('No. 41').evaluate().length, find.text('No. 43').evaluate().length), (0, 1));
        await tap(find.text('Purchases'));
        expect(find.text('Druk Traders'), findsOneWidget);
        await tap(find.text(size.width > 700 ? 'Paid over' : 'Paid'));
        expect(find.textContaining('GST paid over'), findsWidgets);
        await tap(find.byTooltip('Month before'));
        expect(repo.gstAsked.last, repo.gstAsked.first.before);
        await tap(find.text('Quarter'));
        expect(repo.gstAsked.last.span, GstSpan.quarter);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a purchase with GST: worked out at 5%, all claimed unless less is typed', (tester) async {
      final repo = _FakeRepo()..gstOf = gstSample;
      await show(tester, const GstReportScreen(venueId: _venueId), const Size(1440, 1200), repo: repo);
      await tester.tap(find.text('Add purchase'));
      await tester.pumpAndSettle();
      Future<void> type(String label, String text) => tester.enterText(find.widgetWithText(TextFormField, label), text);
      await type('Supplier *', 'Druk Traders');
      await type('Supplier\'s TPN *', 'TAC00012');
      await type('Invoice no. *', 'INV-7');
      await type('Before GST (Nu.) *', '2050');
      await type('You claim (Nu.) *', '200');
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(find.text('At most the GST'), findsOneWidget);
      await type('You claim (Nu.) *', '60');
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(repo.savedPurchase, allOf(containsPair('amount', 2050), containsPair('gst', 103), containsPair('claim', 60), containsPair('invoice_no', 'INV-7')));
    });

    testWidgets('no GST yet: the way to turn it on', (tester) async {
      await show(tester, const GstReportScreen(venueId: _venueId), const Size(1440, 1000), repo: _FakeRepo());
      expect(find.text('GST settings'), findsOneWidget);
      expect(find.byType(PosStat), findsNothing);
    });

    test('the GST report on paper and in Excel says the same', () {
      final period = GstPeriod.of(GstSpan.month, DateTime(2026, 12));
      final html = gstReportHtml(gstSample, period);
      for (final text in ['GST to pay for the period', 'Nu. 30', '30 Jan 2027', 'BAB12345', 'Druk Traders', 'Still to pay']) {
        expect(html, contains(text));
      }
      expect(gstReturnSheet(gstSample, period).rows.last, ['GST to pay for the period', 30]);
    });

    testWidgets('a tracked item opens beside the list on a wide window, from a figure too; else in a window', (tester) async {
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await show(tester, const ItemsScreen(venueId: _venueId), const Size(1280, 900), repo: _FakeRepo(), book: _FakeBook());
      await tap(find.text('Bottled water'));
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Stock of s1'), findsOneWidget);
      await tap(find.text('Swim cap'));
      expect((find.text('Stock of s1').evaluate().length, find.text('Stock of s3').evaluate().length), (0, 1), reason: 'another takes its place');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Stock of s3'), findsNothing);
      await tap(find.descendant(of: find.byType(PosStat), matching: find.text('Stock value')));
      await tap(find.descendant(of: find.byType(DetailsDialog), matching: find.text('Bottled water')));
      expect(find.byType(DetailsDialog), findsNothing, reason: 'it would hide the panel');
      expect(find.text('Stock of s1'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await show(tester, const ItemsScreen(venueId: _venueId), const Size(900, 900), repo: _FakeRepo(), book: _FakeBook());
      await tap(find.text('Bottled water'));
      expect(find.byType(Dialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a category opens its own items; stock alone has no categories', (tester) async {
      await show(tester, const ItemsScreen(venueId: _venueId, category: 'Drinks'), const Size(1440, 1000), book: _FakeBook());
      expect((find.text('Bottled water').evaluate().length, find.text('Day pass').evaluate().length), (1, 0));
      expect(SalesRoutes.itemsFor('v', category: 'Tea & snacks'), '/sales/v/items?category=Tea+%26+snacks');
      await show(tester, const CategoriesScreen(venueId: _venueId), const Size(1440, 1000), role: VenueRole.staff, rights: const {SalesPermission.stock}, book: _FakeBook());
      expect(find.text('Add category'), findsNothing);
    });

    testWidgets('with the right to stock only: the stock, no prices to change, and a priced item tracked', (tester) async {
      final book = _FakeBook();
      await show(tester, const ItemsScreen(venueId: _venueId), const Size(1440, 1000), role: VenueRole.staff, rights: const {SalesPermission.stock}, book: book);
      expect(find.text('Add item'), findsNothing);
      expect(find.text('Not on sale'), findsNothing);
      await tester.tap(find.text('Day pass'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.upload_file_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bottled water'));
      await tester.pumpAndSettle();
      expect(book.opened, ['track i2', 'import', 's1']);
      expect(book.onChange, isNull);
      await show(tester, const ItemsScreen(venueId: _venueId), const Size(1440, 1000), role: VenueRole.staff, book: book);
      expect(find.text('Bottled water'), findsNothing, reason: 'the desk sells, and has the counter for it');
    });

    testWidgets('without the right to stock, a new item has a price only', (tester) async {
      final repo = _FakeRepo();
      await show(tester, const ItemsScreen(venueId: _venueId), const Size(1440, 1000), role: VenueRole.staff, rights: const {SalesPermission.manage}, repo: repo, book: _FakeBook());
      expect(find.text('Stock in'), findsNothing);
      expect(find.text('Stock value'), findsNothing, reason: 'what it cost is for the right to stock');
      expect(find.text('3 left'), findsOneWidget);
      await tester.tap(find.text('Add item'));
      await tester.pumpAndSettle();
      expect(find.text('Track stock'), findsNothing);
    });

    for (final (name, size) in [('computer', const Size(1440, 1000)), ('phone', const Size(390, 844))]) {
      testWidgets('the price list on a $name: prices with GST, found by category and by name', (tester) async {
        await show(tester, const ItemsScreen(venueId: _venueId), size, gst: gstOn5);
        expect(find.textContaining('Nu. 263'), findsOneWidget, reason: 'the day pass, 250 and 5% GST (12.5, half up)');
        expect(find.text('3 left'), findsOneWidget);
        await tester.tap(find.byType(SearchableDropdown<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Drinks').last);
        await tester.pumpAndSettle();
        expect(find.text('Bottled water'), findsOneWidget);
        expect(find.text('Day pass'), findsNothing);
        await tester.tap(find.byType(SearchableDropdown<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('All categories').last);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'swim');
        await tester.pumpAndSettle();
        expect(find.text('Swim cap'), findsOneWidget);
        expect(find.text('Bottled water'), findsNothing);
        await tester.enterText(find.byType(TextField), 'zzz');
        await tester.pumpAndSettle();
        expect(find.text('No item found'), findsOneWidget);
        await tester.ensureVisible(find.text('Clear the search'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Clear the search'));
        await tester.pumpAndSettle();
        expect(find.text('Bottled water'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    for (final (name, size) in [('computer', const Size(1440, 1000)), ('phone', const Size(390, 844))]) {
      testWidgets('Receipts on a $name: by day with its takings in line with the totals, found by tab and search', (tester) async {
        await show(tester, const SalesHistoryScreen(venueId: _venueId), size);
        final row = find.descendant(of: find.byType(SaleRow).first, matching: find.textContaining('Nu. ')).last;
        final day = find.descendant(of: find.byType(SaleDayBand).first, matching: find.textContaining('Nu. '));
        expect(tester.getTopRight(day).dx, moreOrLessEquals(tester.getTopRight(row).dx, epsilon: 1));
        final all = find.byType(SaleRow).evaluate().length;
        await tester.ensureVisible(find.widgetWithText(PosCategoryTab, 'Voided'));
        await tester.tap(find.widgetWithText(PosCategoryTab, 'Voided'));
        await tester.pumpAndSettle();
        expect(find.text('No voided sales'), findsOneWidget);
        await tester.tap(find.widgetWithText(PosCategoryTab, 'All'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'zzz');
        await tester.pumpAndSettle();
        expect(find.text('No receipt found'), findsOneWidget);
        await tester.ensureVisible(find.text('Clear the search'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Clear the search'));
        await tester.pumpAndSettle();
        expect(find.byType(SaleRow), findsNWidgets(all));
        expect(tester.takeException(), isNull);
      });
    }

    // Three counts: matched, short (closed the next day) and over.
    SalesShift closedDrawer(String id, String who, DateTime opened, int hours, int counted, {String? note}) => SalesShift(
        id: id,
        venueId: _venueId,
        openedBy: id,
        openerName: who,
        openedAt: opened,
        openingCash: 500,
        closedAt: opened.add(Duration(hours: hours)),
        closerName: who,
        expectedCash: 1000,
        countedCash: counted,
        note: note);
    final now = DateTime.now().toUtc();
    final midMonth = DateTime.utc(now.year, now.month - 1, 15, 3);
    final closedShifts = [
      closedDrawer('c1', 'Pema Lhamo', midMonth, 8, 1000),
      closedDrawer('c2', 'Karma Dorji', midMonth.subtract(const Duration(days: 1)), 26, 950, note: 'Gave wrong change'),
      closedDrawer('c3', 'Pema Lhamo', DateTime.utc(now.year, now.month - 2, 15, 3), 8, 1020),
    ];

    for (final (name, size) in [('computer', const Size(1440, 1200)), ('phone', const Size(390, 1600))]) {
      testWidgets('Cash drawers on a $name: closed ones by month, found by result and person', (tester) async {
        await show(tester, const ShiftsScreen(venueId: _venueId), size, closedShifts: closedShifts);
        expect(find.text('Close cash drawer'), findsOneWidget);
        expect(find.text('Nu. 50 short'), findsNWidgets(2), reason: 'the drawer, and its month');
        expect(find.text('Nu. 20 over'), findsNWidgets(2));
        final edge = tester.getTopRight(find.widgetWithText(StatusChip, 'Nu. 20 over')).dx;
        expect(tester.getTopRight(find.text('Nu. 20 over').first).dx, moreOrLessEquals(edge, epsilon: 1), reason: 'the month in line with its drawers');
        await tester.tap(find.widgetWithText(PosCategoryTab, 'Short'));
        await tester.pumpAndSettle();
        expect(find.text('Karma Dorji'), findsOneWidget);
        expect(find.text('Gave wrong change'), findsOneWidget);
        expect(find.text('Pema Lhamo'), findsNothing);
        await tester.tap(find.widgetWithText(PosCategoryTab, 'All'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'pema');
        await tester.pumpAndSettle();
        expect(find.text('Pema Lhamo'), findsNWidgets(2));
        expect(find.text('Karma Dorji'), findsNothing);
        await tester.enterText(find.byType(TextField), 'zzz');
        await tester.pumpAndSettle();
        expect(find.text('No cash drawer found'), findsOneWidget);
        await tester.tap(find.text('Clear the search'));
        await tester.pumpAndSettle();
        expect(find.text('Karma Dorji'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the price list says whether GST is on and marks exempt items', (tester) async {
      await show(tester, const ItemsScreen(venueId: _venueId), const Size(1440, 1000), gst: gstOn5);
      expect(find.textContaining('The counter adds 5% GST'), findsOneWidget);
      await tester.tap(find.text('Bottled water'));
      await tester.pumpAndSettle();
      expect(find.text('No GST'), findsOneWidget, reason: 'the switch, where GST is charged');
      expect(tester.takeException(), isNull);
    });
  });
}
