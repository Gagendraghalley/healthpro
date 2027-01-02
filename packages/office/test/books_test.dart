import 'package:archive/archive.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:office/office.dart';
import 'package:office/src/screens/accounts_screens.dart';
import 'package:office/src/screens/cash_screens.dart';
import 'package:office/src/screens/stock_import.dart';
import 'package:office/src/screens/stock_screens.dart';
import 'package:office/src/shell/office_goods_stock.dart';
import 'package:office/src/shell/office_navigation.dart';

// Stock, the cash book and the accounts (the database side: tests/database/stock_test.sql, accounts_test.sql).

const _venueId = '11111111-2222-3333-4444-555555555555';
const _twoId = '11111111-2222-3333-4444-666666666666';
const _orgId = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';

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

/// A page with one button, which does what Items & stock asks of the stock.
class _Book extends ConsumerWidget {
  final Future<void> Function(BuildContext context, WidgetRef ref) go;

  const _Book(this.go);

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(body: Center(child: TextButton(onPressed: () => go(context, ref), child: const Text('go'))));
}

class _FakeRepo extends Fake implements OfficeRepository {
  List<Map<String, dynamic>>? imported;

  @override
  Future<void> importStock(String venueId, List<Map<String, dynamic>> items) async => imported = items;

  Map<String, dynamic>? sent;
  (String, String?)? drawer;
  String? removed;

  @override
  Future<String> saveStockItem(String venueId, Map<String, dynamic> details, {String? itemId}) async {
    sent = details;
    return 'new';
  }

  @override
  Future<void> recordStock(String itemId, Map<String, dynamic> details) async => sent = details;

  @override
  Future<void> saveCashEntry(String venueId, Map<String, dynamic> details, {String? entryId}) async => sent = details;

  @override
  Future<void> payFromDrawer(String expenseId, String? drawerId) async => drawer = (expenseId, drawerId);

  @override
  Future<void> saveJournalEntry(String venueId, Map<String, dynamic> details) async => sent = details;

  @override
  Future<void> deleteJournalEntry(String entryId) async => removed = entryId;
}

final _day = BhutanTime.today();

const _items = [
  StockItem(id: 'w', venueId: _venueId, name: 'Bottled water', unit: 'bottle', lowAt: 5, quantity: 3, value: 45, lastCost: 15,
      salesItemId: 'p1', price: 30, sold: 40, takings: 1200, costSold: 600),
  StockItem(id: 't', venueId: _venueId, name: 'Hand towels', quantity: 20, value: 2000, lastCost: 100),
  StockItem(id: 'b', venueId: _venueId, name: 'Protein bar', quantity: -2, value: -120, lastCost: 60, salesItemId: 'p2', price: 100, sold: 2, takings: 200, costSold: 120),
  StockItem(id: 'x', venueId: _venueId, name: 'Old shake', isActive: false),
  StockItem(id: 'o', venueId: _twoId, name: 'Elsewhere', quantity: 9, value: 90),
];

LedgerAccount _acc(String code, String name, AccountKind kind, {int opening = 0, int debit = 0, int credit = 0}) =>
    LedgerAccount(code: code, name: name, kind: kind, opening: opening, debit: debit, credit: credit);

// Before: 100,000 capital in the bank, 20,000 profit in cash. Now: 50,000 of sales in cash, their goods 15,000 out of 25,000 bought on credit, rent
// 10,000 paid from the bank, 3,000 of goods paid for and on the way.
final _accounts = Accounts([
  _acc('1000', 'Cash', AccountKind.asset, opening: 20000, debit: 50000),
  _acc('1010:a', 'Peak · 1234', AccountKind.asset, opening: 100000, credit: 13000),
  _acc('1200', 'Stock', AccountKind.asset, debit: 25000, credit: 15000),
  _acc('2000', 'Owed to suppliers and others', AccountKind.liability, credit: 25000),
  _acc('2050', 'Goods received before their invoice (or on the way)', AccountKind.liability, debit: 3000),
  _acc('3000', 'Capital: what there was at the start', AccountKind.equity, opening: -100000),
  _acc('4010', 'Counter sales', AccountKind.income, opening: -20000, credit: 50000),
  _acc('5000', 'Cost of goods sold and used', AccountKind.expense, debit: 15000),
  _acc('5110', 'Rent', AccountKind.expense, debit: 10000),
]);

final _journal = [
  JournalLine(id: 'j1', source: 'payment', branch: 'Peak Fitness', day: _day, details: 'Counter sale · receipt 1', debit: '1000', credit: '4010', amount: 50000),
  JournalLine(id: 'j2', source: 'journal', branch: 'Peak Fitness', day: _day, details: 'Entry 1 · Rent not billed', debit: '5110', credit: '2000', amount: 900),
];

final _cash = CashBook(opening: 5000, lines: [
  CashLine(id: 'c1', source: 'payment', venueId: _venueId, day: _day, details: 'Counter sale · receipt 1', moneyIn: 300),
  CashLine(id: 'c2', source: 'expense', venueId: _venueId, day: _day, details: 'Supplies · Shop', moneyOut: 200),
  CashLine(id: 'c3', source: 'cash', venueId: _venueId, day: _day, details: 'Owner took cash', moneyOut: 100, kind: CashEntryKind.ownerOut, fromVenueId: _venueId),
], branches: [
  CashBranch(id: _venueId, name: 'Peak Fitness', openingOn: _day, openingCash: 5000, balance: 5000, inDrawers: 800),
  const CashBranch(id: _twoId, name: 'Peak Two', balance: 700),
]);

void main() {
  test('the days an amount is compared with', () {
    (DateTime, DateTime) was(DateTime from, DateTime to) => switch (daysBefore(from, to)) { (:final from, :final to) => (from, to) };
    expect(was(DateTime(2027, 1), DateTime(2027, 1, 2)), (DateTime(2026, 12), DateTime(2026, 12, 2)));
    expect(was(DateTime(2027, 3), DateTime(2027, 3, 30)), (DateTime(2027, 2), DateTime(2027, 2, 28)));
    expect(was(DateTime(2027, 2), DateTime(2027, 2, 28)), (DateTime(2027, 1), DateTime(2027, 1, 31)), reason: 'whole months');
    expect(was(DateTime(2026), DateTime(2026, 12, 31)), (DateTime(2025), DateTime(2025, 12, 31)));
    expect(was(DateTime(2028), DateTime(2028, 2, 29)), (DateTime(2027), DateTime(2027, 2, 28)));
    expect(was(DateTime(2027, 1, 5), DateTime(2027, 1, 14)), (DateTime(2026, 12, 26), DateTime(2027, 1, 4)));
  });

  test('a stock item: what one costs, low and out', () {
    expect((_items[0].cost, _items[0].isLow, _items[0].isOut, _items[0].profit), (15, true, false, 600));
    expect((_items[2].cost, _items[2].isOut), (60, true), reason: 'sold below nothing: at the last cost');
    expect(_items[3].isOut, false, reason: 'not kept any more');
  });

  test('an amount in its unit: one, many, and units that stay as they are', () {
    expect([for (final (n, u) in [(48, 'bottle'), (1, 'piece'), (0, 'piece'), (-2, 'piece'), (3, 'box'), (2, 'Tray'), (2, 'body'), (5, 'kg'), (4, 'pcs'), (2, 'glass'), (3, 'bottles'), (2, 'pack of 6')]) unitFor(n, u)],
        ['bottles', 'piece', 'pieces', 'pieces', 'boxes', 'Trays', 'bodies', 'kg', 'pcs', 'glasses', 'bottles', 'pack of 6']);
    expect(_items[0].amount, '3 bottles');
  });

  test('the cash book adds up line by line', () {
    expect([for (final r in _cash.balanced) r.balance], [5300, 5100, 5000]);
    expect((_cash.moneyIn, _cash.moneyOut, _cash.closing), (300, 300, 5000));
    expect([for (final l in _cash.lines) l.canPickDrawer], [false, true, false]);
  });

  test('the statements agree with each other', () {
    final a = _accounts;
    expect((a.income, a.goodsCost, a.grossProfit, a.expenses, a.profit), (50000, 15000, 35000, 25000, 25000));
    expect(a.earlierProfit, 20000);
    expect((a.totalOwns, a.totalOwes, a.totalCapital), (170000, 25000, 145000), reason: 'owned = owed + capital');
    expect(a.owns.last.name, 'Goods paid for, on the way');
    final t = a.trial;
    expect(t.fold(0, (n, r) => n + r.debit), t.fold(0, (n, r) => n + r.credit), reason: 'debits are credits');
    expect(accountsHtml('Peak <b>', a, 'December'), allOf(contains('Trial balance'), contains('Peak &lt;b&gt;'), contains('Owed and capital')));
  });

  test('income and expenses through the year come to what the accounts say', () {
    JournalLine line(DateTime day, String debit, String credit, int amount) =>
        JournalLine(id: '$day$debit', source: 'payment', day: day, details: '', debit: debit, credit: credit, amount: amount);
    final from = DateTime(2026), to = DateTime(2026, 12, 31);
    final spans = _accounts.through([
      line(DateTime(2026, 1, 1), '1000', '4010', 30000),
      line(DateTime(2026, 1, 31), '5000', '1200', 15000),
      line(DateTime(2026, 2, 1), '1000', '4010', 21000),
      line(DateTime(2026, 2, 3), '4010', '1000', 1000), // Given back.
      line(DateTime(2026, 2, 4), '1200', '2000', 9000), // Neither earned nor spent.
      line(DateTime(2026, 12, 31), '5110', '1010:a', 10000),
    ], from, to);
    expect(spans.length, 12);
    expect([for (final i in [0, 1, 2, 11]) (spans[i].income, spans[i].expenses, spans[i].profit)], [(30000, 15000, 15000), (20000, 0, 20000), (0, 0, 0), (0, 10000, -10000)]);
    expect(spans[1].byAccount, {'4010': 20000});
    expect((spans.fold(0, (n, s) => n + s.income), spans.fold(0, (n, s) => n + s.expenses)), (_accounts.income, _accounts.expenses));
  });

  test('a chart is cut by day, week, month or year', () {
    final a = DateTime(2026, 1, 15);
    expect([for (final to in [DateTime(2026, 1, 16), DateTime(2026, 2, 14), DateTime(2026, 6, 2), DateTime(2029)]) TimeUnit.of(a, to)], TimeUnit.values);
    expect(TimeUnit.week.split(a, DateTime(2026, 1, 30)),
        [(from: a, to: DateTime(2026, 1, 21)), (from: DateTime(2026, 1, 22), to: DateTime(2026, 1, 28)), (from: DateTime(2026, 1, 29), to: DateTime(2026, 1, 30))]);
    expect(TimeUnit.month.split(a, DateTime(2026, 3, 2)).map((s) => s.from), [a, DateTime(2026, 2), DateTime(2026, 3)]);
  });

  Venue venue(String id, String name) => Venue.fromJson({
        'id': id, 'type': 'gym', 'name': name, 'dzongkhag': 'Thimphu', 'verification_status': 'verified',
        'created_at': '2026-11-01T00:00:00Z', 'organisation_id': _orgId,
      });
  final one = venue(_venueId, 'Peak Fitness'), two = venue(_twoId, 'Peak Two');
  final scope = OfficeScope(access: VenueAccess(one, VenueRole.owner), organisationId: _orgId, organisationName: 'Peak Fitness Pvt Ltd', branches: [one, two]);

  Future<void> show(WidgetTester tester, Widget page, {Size size = const Size(1440, 1800), bool dark = false, _FakeRepo? repo, Set<String>? rights, XFile Function()? file}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        currentUserIdProvider.overrideWithValue('u1'),
        unreadCountProvider.overrideWithValue(0),
        myVenuesProvider.overrideWith((ref) async => [for (final v in [one, two]) MyVenue(v, rights == null ? VenueRole.owner : VenueRole.manager, permissions: rights ?? const {}, organisationName: 'Peak Fitness')]),
        stockProvider.overrideWith((ref, id) async =>
            const Stock(items: _items, priceList: [(id: 'p9', venueId: _venueId, name: 'Swim cap', price: 120), (id: 'p8', venueId: _twoId, name: 'Not here', price: 1)])),
        stockMovesProvider.overrideWith((ref, id) async => [
              StockMove(id: 'm2', day: _day, kind: StockMoveKind.sale, change: -2, value: -30, after: 3, note: 'Receipt 12', by: 'Dawa'),
              StockMove(id: 'm1', day: _day, kind: StockMoveKind.bought, change: 5, value: 75, after: 5),
            ]),
        cashBookProvider.overrideWith((ref, q) async => _cash),
        openDrawersProvider.overrideWith((ref, id) async => const [OpenDrawer(id: 'd1', venueId: _venueId, opener: 'Dawa', cash: 800)]),
        accountsProvider.overrideWith((ref, q) async => _accounts),
        ledgerProvider.overrideWith((ref, q) async => [for (final l in _journal) if (q.code == null || q.code == l.debit || q.code == l.credit) l]),
        if (file != null) pickExcelFileProvider.overrideWithValue(() async => file()),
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

  Finder inDialog(Finder f) => find.descendant(of: find.byType(AppDialog), matching: f);
  Future<void> close(WidgetTester tester) async {
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
  }

  for (final (name, size, dark) in [('computer', const Size(1440, 1800), false), ('phone', const Size(390, 2600), true)]) {
  testWidgets("the stock's shortcuts: find, add, change an item", (tester) async {
    Future<void> press(LogicalKeyboardKey key, {String? character, LogicalKeyboardKey? held}) async {
      if (held != null) await tester.sendKeyDownEvent(held);
      await tester.sendKeyEvent(key, character: character);
      if (held != null) await tester.sendKeyUpEvent(held);
      await tester.pumpAndSettle();
    }

    for (final size in [const Size(1000, 800), const Size(1440, 1000)]) {
      await show(tester, const StockScreen(venueId: _venueId), size: size);
      expect(find.byType(ShortcutsButton), findsOneWidget);
      expect(find.text('G'), findsOneWidget, reason: 'Goods to sell');
      expect(tester.takeException(), isNull, reason: '$size');
    }
    await press(LogicalKeyboardKey.slash, character: '/');
    await press(LogicalKeyboardKey.keyN, character: 'n');
    expect(find.byType(StockItemDialog), findsNothing, reason: 'typing in the search');
    await press(LogicalKeyboardKey.escape);
    await press(LogicalKeyboardKey.keyN, character: 'n');
    expect(find.byType(StockItemDialog), findsOneWidget);
    await press(LogicalKeyboardKey.enter, held: LogicalKeyboardKey.controlLeft);
    expect(find.text('Fill this in'), findsWidgets, reason: 'Save, which checks the form');
    await press(LogicalKeyboardKey.escape);
    await tester.tap(find.text(_items.firstWhere((i) => !i.isGoods && i.isActive && i.venueId == _venueId).name).first);
    await tester.pumpAndSettle();
    await press(LogicalKeyboardKey.keyE, character: 'e');
    expect(find.byType(StockItemDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

    testWidgets('an item sold, in its window on a $name: its stock, its price, its seller\'s form, or moved to supplies', (tester) async {
      final repo = _FakeRepo();
      var changed = 0;
      await show(tester, _Book((context, ref) => showAppDialog<void>(context: context, builder: (_) => const OfficeGoodsStock().details(
          venueId: _venueId, stockId: 'w', facts: (_) => const [('Nu. 30', 'Price'), ('Drinks', 'Category')], onChange: () async {
            changed++;
            return false;
          }))), size: size, dark: dark, repo: repo);
      await tap(tester, find.text('go'));
      expect(inDialog(find.textContaining('Nu. 600 profit')), findsOneWidget);
      expect(inDialog(find.text('Drinks')), findsOneWidget);
      expect(inDialog(find.byTooltip('Undo')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tap(tester, inDialog(find.text('Change item')));
      expect(changed, 1);
      expect(find.byType(StockItemDialog), findsNothing, reason: 'the seller\'s own form');
      await tap(tester, inDialog(find.text('Move to supplies')));
      await tap(tester, find.text('Move'));
      expect(repo.sent, allOf(containsPair('name', 'Bottled water'), containsPair('low_at', '5'), isNot(contains('sales_item_id'))));
      expect(find.byType(StockDialog), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Supplies stock on a $name: only what is used up', (tester) async {
      await show(tester, const StockScreen(venueId: _venueId), size: size, dark: dark);
      expect(find.text('Hand towels'), findsOneWidget);
      expect(find.text('Bottled water'), findsNothing);
      expect(find.text('Gross profit'), findsNothing);
      expect(size.width < 700 ? find.byTooltip('Goods to sell') : find.text('Goods to sell'), findsOneWidget);
      await tap(tester, find.text('Hand towels'));
      await tap(tester, inDialog(find.text('Change item')));
      await tap(tester, find.text('In Items & stock'));
      expect(find.text('It moves to Sales & counter → Items & stock.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Cash book on a $name', (tester) async {
      final repo = _FakeRepo();
      await show(tester, const CashBookScreen(venueId: _venueId), size: size, dark: dark, repo: repo);
      expect(find.textContaining('Peak Two', findRichText: true), findsWidgets, reason: 'no starting cash set there');
      for (final label in ['Opening', 'Cash in', 'Cash out', 'Cash now']) {
        await tap(tester, find.descendant(of: find.byType(PosStat), matching: find.text(label)).first);
        expect(find.byType(DetailsDialog), findsOneWidget, reason: label);
        expect(tester.takeException(), isNull);
        await close(tester);
      }
      await tap(tester, find.text('Supplies · Shop'));
      await tap(tester, inDialog(find.textContaining('office\'s cash')));
      await tap(tester, find.textContaining('Dawa\'s drawer').last);
      await tap(tester, inDialog(find.widgetWithText(FilledButton, 'Save')));
      expect(repo.drawer, ('c2', 'd1'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Accounts on a $name: every statement, a ledger, an entry taken out', (tester) async {
      final repo = _FakeRepo();
      await show(tester, const AccountsScreen(venueId: _venueId), size: size, dark: dark, repo: repo);
      expect(find.text('Gross profit'), findsOneWidget);
      for (final label in ['Income', 'Expenses', 'Profit', 'Net worth']) {
        await tap(tester, find.descendant(of: find.byType(PosStat), matching: find.text(label)).first);
        expect(find.byType(DetailsDialog), findsOneWidget, reason: label);
        await close(tester);
      }
      await tap(tester, find.text(size.width < 700 ? 'Balance' : 'Balance sheet'));
      expect(find.text('Goods paid for, on the way'), findsOneWidget);
      expect(find.text('Nu. 170,000'), findsNWidgets(2), reason: 'owned, and owed with capital');
      await tap(tester, find.text('Cash'));
      expect(inDialog(find.text('Dr Nu. 50,000')), findsOneWidget);
      await close(tester);
      await tap(tester, find.text(size.width < 700 ? 'Trial' : 'Trial balance'));
      expect(find.text('Total debit'), findsOneWidget);
      await tap(tester, find.text('Journal'));
      await tap(tester, find.text('Entry 1 · Rent not billed'));
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(find.text('Remove this entry?'), findsOneWidget);
      expect(repo.removed, isNull, reason: 'asked first');
      await tap(tester, inDialog(find.text('Remove')));
      expect(repo.removed, 'j2');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a supply opens beside the list on a wide window, from a figure too; else in a window', (tester) async {
    await show(tester, const StockScreen(venueId: _venueId), size: const Size(1280, 900));
    await tap(tester, find.text('Hand towels'));
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(StockDialog), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(StockDialog), findsNothing);
    await tap(tester, find.descendant(of: find.byType(PosStat), matching: find.text('Stock value')));
    await tap(tester, find.descendant(of: find.byType(DetailsDialog), matching: find.text('Hand towels')));
    expect(find.byType(Dialog), findsNothing, reason: 'it would hide the panel');
    expect(find.byType(StockDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
    await show(tester, const StockScreen(venueId: _venueId), size: const Size(900, 900));
    await tap(tester, find.text('Hand towels'));
    expect(find.byType(Dialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a manager with goods stock: not the supplies, and an item stays sold', (tester) async {
    const rights = {OfficePermission.goodsStock};
    await show(tester, const StockScreen(venueId: _venueId), rights: rights);
    expect(find.text('Hand towels'), findsNothing);
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
    await show(tester, _Book((context, ref) => showAppDialog<void>(context: context, builder: (_) => const OfficeGoodsStock().details(venueId: _venueId, stockId: 'w'))), rights: rights);
    await tap(tester, find.text('go'));
    expect(find.text('Move to supplies'), findsNothing);
    await tap(tester, inDialog(find.text('Change item')));
    expect(find.text('In Items & stock'), findsOneWidget);
    expect(find.text('No, used here'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('more of an item in, from its row on Items & stock', (tester) async {
    final repo = _FakeRepo();
    await show(tester, _Book((context, ref) => const OfficeGoodsStock().stockIn(context, ref, venueId: _venueId, stockId: 'w')),
        rights: const {OfficePermission.goodsStock}, repo: repo);
    await tap(tester, find.text('go'));
    await tester.enterText(find.widgetWithText(TextFormField, 'How many *'), '20');
    await tester.enterText(find.widgetWithText(TextFormField, 'What they cost in all *'), '300');
    await tap(tester, inDialog(find.byType(FilledButton)).last);
    expect(repo.sent, allOf(containsPair('kind', 'bought'), contains('quantity')));
    expect(find.byType(StockRecordDialog), findsNothing);
  });

  testWidgets('an item with a price, tracked by someone who can\'t change prices', (tester) async {
    final repo = _FakeRepo();
    await show(tester, _Book((context, ref) => const OfficeGoodsStock().track(context, ref, venueId: _venueId, itemId: 'p9', name: 'Swim cap')),
        rights: const {OfficePermission.goodsStock}, repo: repo);
    await tap(tester, find.text('go'));
    await tester.enterText(find.widgetWithText(TextFormField, 'Quantity'), '4');
    await tap(tester, find.widgetWithText(FilledButton, 'Track'));
    expect(repo.sent, allOf(containsPair('sales_item_id', 'p9'), containsPair('name', 'Swim cap'), containsPair('opening_quantity', '4')));
  });

  testWidgets('a new stock item, linked to this branch\'s price list', (tester) async {
    final repo = _FakeRepo();
    await show(tester, Scaffold(body: StockItemDialog(scope: scope, branchId: _venueId, goods: true)), size: const Size(390, 1600), repo: repo);
    await tap(tester, find.text('Choose').last);
    expect(find.textContaining('Not here'), findsNothing);
    await tap(tester, find.textContaining('Swim cap · Nu. 120').last);
    await tester.enterText(find.widgetWithText(TextFormField, 'Quantity'), '12');
    await tap(tester, find.widgetWithText(FilledButton, 'Track'));
    expect(repo.sent, allOf(containsPair('sales_item_id', 'p9'), containsPair('name', 'Swim cap'), containsPair('opening_quantity', '12'), containsPair('branch_id', _venueId)));
  });

  for (final (name, size, dark) in [('computer', const Size(1440, 1800), false), ('phone', const Size(390, 1600), true)]) {
    testWidgets('stock from Excel on a $name: wrong rows are told, then all of it goes in', (tester) async {
      final repo = _FakeRepo();
      var file = _filled(goodsTemplate, [
        ['Bottled water', null, null, 1],
        ['Hand towels', null, null, 1, null, 10],
        ['Swim cap', null, null, 1, null, 99],
        ['Goggles'],
      ]);
      await show(tester, _Book((context, ref) => const OfficeGoodsStock().import(context, ref, _venueId)), size: size, dark: dark, repo: repo, file: () => file);
      await tap(tester, find.text('go'));
      await tester.runAsync(() => tester.tap(find.text('Choose file')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      for (final text in ['already in this branch\'s stock', 'supplies stock', 'Swim cap is Nu. 120', 'Goggles isn\'t in Items & stock yet']) {
        expect(inDialog(find.textContaining(text)), findsOneWidget, reason: text);
      }
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Import')).onPressed, isNull);
      expect(tester.takeException(), isNull);
      file = _filled(goodsTemplate, [
        ['swim cap', 'piece', 5, 12, 80],
        ['Goggles', null, null, null, null, 300],
      ]);
      await tester.ensureVisible(find.text('Choose another file'));
      await tester.runAsync(() => tester.tap(find.text('Choose another file')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Import 2 items'));
      expect(find.byType(ImportDialog), findsNothing);
      expect(repo.imported, [
        {'row': 2, 'branch_id': _venueId, 'name': 'swim cap', 'unit': 'piece', 'low_at': '5', 'opening_quantity': '12', 'opening_cost': '80', 'sales_item_id': 'p9'},
        {'row': 3, 'branch_id': _venueId, 'name': 'Goggles', 'unit': 'piece', 'low_at': '', 'opening_quantity': '0', 'opening_cost': '0', 'selling_price': '300'},
      ]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the supplies page refuses the stock template', (tester) async {
    await show(tester, const StockScreen(venueId: _venueId), file: () => _filled(goodsTemplate, [['Soap']]));
    await tap(tester, find.byIcon(Icons.upload_file_outlined));
    await tester.runAsync(() => tester.tap(find.text('Choose file')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(inDialog(find.textContaining('template of another page')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the journal by who made the entry, and found; the trial balance agrees', (tester) async {
    await show(tester, const AccountsScreen(venueId: _venueId));
    await tap(tester, find.text('Trial balance'));
    expect(find.text('Both sides agree'), findsOneWidget);
    await tap(tester, find.text('Journal'));
    await tap(tester, find.widgetWithText(PosCategoryTab, 'Typed in'));
    expect((find.text('Entry 1 · Rent not billed').evaluate().length, find.text('Counter sale · receipt 1').evaluate().length), (1, 0));
    await tap(tester, find.widgetWithText(PosCategoryTab, 'All'));
    await tester.enterText(find.byType(TextField), 'counter sales');
    await tester.pumpAndSettle();
    expect((find.text('Entry 1 · Rent not billed').evaluate().length, find.text('Counter sale · receipt 1').evaluate().length), (0, 1), reason: 'by its account');
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Clear the search'));
    expect(find.text('Entry 1 · Rent not billed'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("the cash book's shortcuts: find, add, count", (tester) async {
    Future<void> press(LogicalKeyboardKey key, {String? character, LogicalKeyboardKey? held}) async {
      if (held != null) await tester.sendKeyDownEvent(held);
      await tester.sendKeyEvent(key, character: character);
      if (held != null) await tester.sendKeyUpEvent(held);
      await tester.pumpAndSettle();
    }

    for (final size in [const Size(1000, 800), const Size(1440, 1800)]) {
      await show(tester, const CashBookScreen(venueId: _venueId), size: size);
      expect(find.byType(ShortcutsButton), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$size');
    }
    await press(LogicalKeyboardKey.slash, character: '/');
    await press(LogicalKeyboardKey.keyC, character: 'c');
    expect(find.byType(CashCountDialog), findsNothing, reason: 'typing in the search');
    await press(LogicalKeyboardKey.escape);
    await press(LogicalKeyboardKey.keyC, character: 'c');
    expect(find.byType(CashCountDialog), findsOneWidget);
    await press(LogicalKeyboardKey.escape);
    await press(LogicalKeyboardKey.keyN, character: 'n');
    expect(find.byType(CashEntryDialog), findsOneWidget);
    await press(LogicalKeyboardKey.enter, held: LogicalKeyboardKey.controlLeft);
    expect(find.byType(CashEntryDialog), findsOneWidget, reason: 'an empty form is not saved');
    await press(LogicalKeyboardKey.escape);
    expect(find.byType(CashEntryDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('last year as a chart: every month, all its figures, and one opened', (tester) async {
    await show(tester, const AccountsScreen(venueId: _venueId));
    await tap(tester, find.text('Last year'));
    expect(find.text('by month'), findsOneWidget);
    expect((find.text('Jan').evaluate().length, find.text('Dec').evaluate().length), (1, 1));
    final year = BhutanTime.today().year - 1;
    await tap(tester, find.text('Mar'));
    expect(inDialog(find.text('March $year')), findsOneWidget);
    await close(tester);
    await tap(tester, find.text('All figures'));
    await tap(tester, inDialog(find.text('October $year')));
    expect(inDialog(find.text('Expenses')), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets("the accounts' shortcuts: the statements, the journal and its search, an entry", (tester) async {
    Future<void> press(LogicalKeyboardKey key, {String? character, LogicalKeyboardKey? held}) async {
      if (held != null) await tester.sendKeyDownEvent(held);
      await tester.sendKeyEvent(key, character: character);
      if (held != null) await tester.sendKeyUpEvent(held);
      await tester.pumpAndSettle();
    }

    for (final size in [const Size(1000, 800), const Size(1440, 1800)]) {
      await show(tester, const AccountsScreen(venueId: _venueId), size: size);
      expect(find.byType(ShortcutsButton), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$size');
    }
    await press(LogicalKeyboardKey.digit2, character: '2');
    expect(find.text('Goods paid for, on the way'), findsOneWidget);
    await press(LogicalKeyboardKey.digit3, character: '3');
    expect(find.text('Both sides agree'), findsOneWidget);
    await press(LogicalKeyboardKey.digit1, character: '1');
    expect(find.text('Gross profit'), findsOneWidget);
    // From another statement: the journal opens, ready to type in.
    await press(LogicalKeyboardKey.slash, character: '/');
    expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isTrue);
    await press(LogicalKeyboardKey.digit3, character: '3');
    expect(find.text('Both sides agree'), findsNothing, reason: 'typing in the search');
    await press(LogicalKeyboardKey.escape);
    await press(LogicalKeyboardKey.keyN, character: 'n');
    expect(find.byType(JournalEntryDialog), findsOneWidget);
    await press(LogicalKeyboardKey.digit3, character: '3');
    await press(LogicalKeyboardKey.escape);
    expect(find.text('Both sides agree'), findsNothing, reason: 'the form was open over the page');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the cash book by cash in or out, and found', (tester) async {
    await show(tester, const CashBookScreen(venueId: _venueId));
    await tap(tester, find.widgetWithText(PosCategoryTab, 'Cash in'));
    expect(find.text('Counter sale · receipt 1'), findsOneWidget);
    expect(find.text('Supplies · Shop'), findsNothing);
    expect(find.text('Ends at Nu. 5,000'), findsOneWidget, reason: "the month's end, not the last line shown");
    await tap(tester, find.widgetWithText(PosCategoryTab, 'All'));
    await tester.enterText(find.byType(TextField), 'owner');
    await tester.pumpAndSettle();
    expect((find.text('Owner took cash').evaluate().length, find.text('Supplies · Shop').evaluate().length), (1, 0));
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Clear the search'));
    expect(find.text('Supplies · Shop'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bought in cash out of a drawer; a count says what is missing', (tester) async {
    final repo = _FakeRepo();
    await show(tester, Scaffold(body: StockRecordDialog(scope: scope, item: _items[1], kind: StockMoveKind.bought)), size: const Size(390, 1800), repo: repo);
    await tester.enterText(find.widgetWithText(TextFormField, 'How many *'), '10');
    await tester.enterText(find.widgetWithText(TextFormField, 'What they cost in all *'), '500');
    await tester.pumpAndSettle();
    expect(find.text('About Nu. 50 each.'), findsOneWidget);
    await tap(tester, find.textContaining('office\'s cash'));
    await tap(tester, find.textContaining('Dawa\'s drawer').last);
    await tap(tester, find.widgetWithText(FilledButton, 'Record'));
    expect(repo.sent, allOf(containsPair('kind', 'bought'), containsPair('amount', '500'), containsPair('drawer_id', 'd1'), containsPair('method', 'cash')));
    await show(tester, Scaffold(body: StockRecordDialog(scope: scope, item: _items[1], kind: StockMoveKind.count)), size: const Size(390, 1800), repo: repo);
    await tester.enterText(find.widgetWithText(TextFormField, 'How many are there *'), '18');
    await tester.pumpAndSettle();
    expect(find.text('2 missing: about Nu. 200.'), findsOneWidget);
  });

  testWidgets('cash to another branch; a journal entry leaves cash and banks alone', (tester) async {
    final repo = _FakeRepo();
    await show(tester, Scaffold(body: CashEntryDialog(scope: scope, branches: _cash.branches, branchId: _venueId)), size: const Size(390, 1800), repo: repo);
    await tap(tester, find.text('To another branch'));
    await tap(tester, find.text('To the branch *').first);
    await tap(tester, find.text('Peak Two').last);
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount *'), '700');
    await tap(tester, find.widgetWithText(FilledButton, 'Add'));
    expect(repo.sent, allOf(containsPair('kind', 'branch_out'), containsPair('to_branch_id', _twoId), containsPair('amount', '700')));
    await show(tester, Scaffold(body: JournalEntryDialog(scope: scope, accounts: _accounts)), size: const Size(390, 1800), repo: repo);
    await tap(tester, find.text('Choose the account').first);
    expect(find.textContaining('Rent · Expenses'), findsWidgets);
    expect(find.textContaining('Cash · Assets'), findsNothing);
    expect(find.textContaining('1234'), findsNothing);
  });
}
