import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:sales_counter/sales_counter.dart';
import 'package:sales_counter/src/screens/counter_screen.dart';
import 'package:sales_counter/src/screens/sales_overview_screen.dart';
import 'package:sales_counter/src/screens/shifts_screen.dart';
import 'package:sales_counter/src/shell/sales_navigation.dart';

const _venueId = '11111111-2222-3333-4444-555555555555';

/// Records the sale it's given and reads it back as receipt 7.
class _FakeRepo implements SalesRepository {
  Cart? cart;
  PaymentMethod? method;
  String? reference;
  String? openedWithPin;

  /// The PIN that opens the drawer; any other is refused.
  static const pin = '4826';

  @override
  Future<String> openShift(String venueId, int openingCash, String pin) async {
    if (pin != _FakeRepo.pin) throw StateError(drawerPinRefusal({'error': 'wrong_pin', 'tries_left': 4}));
    openedWithPin = pin;
    return 's9';
  }

  @override
  Future<String> recordSale(String venueId, Cart cart, {required PaymentMethod method, String? reference, String? customerName}) async {
    this.cart = cart;
    this.method = method;
    this.reference = reference;
    return 'new';
  }

  @override
  Future<Sale> sale(String saleId) async => Sale(
        id: saleId,
        venueId: _venueId,
        shiftId: 's1',
        receiptNo: 7,
        subtotal: cart!.subtotal,
        discount: cart!.discount,
        total: cart!.total,
        method: method!,
        reference: reference == null || reference!.isEmpty ? null : reference,
        sellerName: 'Dawa Desk',
        createdAt: DateTime.now().toUtc(),
        lines: [for (final l in cart!.lines) SaleLine(itemId: l.itemId, name: l.name, unitPrice: l.price, quantity: l.quantity)],
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const water = SalesItem(id: 'i1', venueId: _venueId, name: 'Bottled water', category: 'Drinks', price: 30);
const pass = SalesItem(id: 'i2', venueId: _venueId, name: 'Day pass', category: 'Services', price: 250);
const cap = SalesItem(id: 'i3', venueId: _venueId, name: 'Swim cap', price: 120);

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

    test('a quantity of 0 takes the line out; an empty cart drops its discount', () {
      final cart = Cart.empty.add(water).withDiscount(5).setQuantity(0, 0);
      expect(cart.isEmpty, isTrue);
      expect(cart.discount, 0);
      expect(Cart.empty.add(water).setQuantity(0, 5000).lines.first.quantity, 1000);
    });
  });

  test("a till's helpers: the notes a customer hands over, the bill's text", () {
    expect(quickCash(280), [300, 500, 1000]);
    expect(quickCash(300), [500, 1000]);
    expect(quickCash(1000), [2000]);
    expect(quickCash(0), isEmpty);
    final bill = billText(
      place: 'Druk Pool',
      receiptNo: 7,
      lines: [(name: 'Day pass', quantity: 2, unitPrice: 250)],
      discount: 20,
      total: 480,
      method: PaymentMethod.mbob,
      reference: '12345',
    );
    expect(bill, contains('Druk Pool\nReceipt 7'));
    expect(bill, contains('2 x Day pass @ Nu. 250 = Nu. 500'));
    expect(bill, contains('Discount: -Nu. 20\nTotal: Nu. 480\nPaid: mBoB (12345)'));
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
      sale('b', 120, method: PaymentMethod.mbob),
      sale('c', 999, voided: true),
    ]);
    expect(s.total, 420);
    expect(s.count, 2);
    expect(s.voided, 1);
    expect(s.average, 210);
    expect(s.byMethod, {PaymentMethod.cash: 300, PaymentMethod.mbob: 120});
    expect(s.items.single.name, 'Day pass');
  });

  test("a shift's drawer: what it started with and its cash sales", () {
    final shift = SalesShift(id: 's1', venueId: _venueId, openedAt: DateTime.now(), openingCash: 500);
    final sales = [
      sale('a', 300),
      sale('b', 120, method: PaymentMethod.mbob),
      sale('c', 50, voided: true),
      sale('d', 70, shift: 'other'),
    ];
    expect(expectedCash(shift, sales), 800);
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

    List<Override> overrides({required String role, bool shiftOpen = true, bool pinSet = true, SalesRepository? repo}) {
      final permissions = role == VenueRole.staff ? const {SalesPermission.counter} : const <String>{};
      final shift = SalesShift(id: 's1', venueId: _venueId, openedBy: 'u1', openerName: 'Dawa Desk', openedAt: DateTime.now().toUtc(), openingCash: 500);
      final sales = [sale('a', 300), sale('b', 120, method: PaymentMethod.mbob), sale('c', 250, daysAgo: 3)];
      return [
        currentUserIdProvider.overrideWithValue('u1'),
        venueAccessProvider.overrideWith((ref, id) async => VenueAccess(venue, role, permissions: permissions)),
        myVenuesProvider.overrideWith((ref) async => [MyVenue(venue, role, permissions: permissions)]),
        myOpenShiftProvider.overrideWith((ref, id) async => shiftOpen ? shift : null),
        salesItemsProvider.overrideWith((ref, id) async => const [water, pass, cap]),
        shiftSalesProvider.overrideWith((ref, id) async => sales),
        salesProvider.overrideWith((ref, q) async => sales),
        salesShiftsProvider.overrideWith((ref, id) async => [shift]),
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
        {String role = VenueRole.owner, bool dark = false, bool shiftOpen = true, bool pinSet = true, SalesRepository? repo}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: overrides(role: role, shiftOpen: shiftOpen, pinSet: pinSet, repo: repo),
        child: MaterialApp(theme: dark ? AppTheme.dark : AppTheme.light, home: page),
      ));
      await tester.pumpAndSettle();
    }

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
          expect(find.text('Receipt No. 7'), findsOneWidget);
          expect(find.text('Change'), findsOneWidget);
          await tester.ensureVisible(find.text('Scan to keep the bill'));
          expect(find.bySemanticsLabel('QR code of the bill'), findsOneWidget);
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
        });
      }
    }

    testWidgets('paying by QR: the bill and the amount shown to the customer, the bank account, the journal number', (tester) async {
      final repo = _FakeRepo();
      await show(tester, const CounterScreen(venueId: _venueId), const Size(1440, 1000), repo: repo);
      await tester.tap(find.text('Day pass'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Show the customer: their bill and the QR code to pay'));
      await tester.pumpAndSettle();
      expect(find.text('Scan to pay'), findsOneWidget);
      expect(find.text('TO PAY'), findsOneWidget);
      expect(find.text('Druk Pool Ltd'), findsOneWidget);
      expect(find.text('2001 2345 6789'), findsOneWidget);
      await tester.tap(find.text('Back to the sale'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Charge Nu. 250'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('mBoB'));
      await tester.pumpAndSettle();
      expect(find.text('Scan, then type this amount in the bank app'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Journal number'), '554433');
      await tester.tap(find.text('Complete sale'));
      await tester.pumpAndSettle();
      expect(repo.method, PaymentMethod.mbob);
      expect(repo.reference, '554433');
      expect(find.text('Sale recorded'), findsOneWidget);
      expect(tester.takeException(), isNull);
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

    testWidgets('the front desk sells, but sees no overview', (tester) async {
      await show(tester, const SalesOverviewScreen(venueId: _venueId), const Size(1440, 1000), role: VenueRole.staff);
      expect(find.text("Your role here doesn't include this"), findsOneWidget);
      await show(tester, const CounterScreen(venueId: _venueId), const Size(1440, 1000), role: VenueRole.staff);
      expect(find.textContaining('Cash drawer open since'), findsOneWidget);
    });
  });
}
