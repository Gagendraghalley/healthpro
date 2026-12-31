import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_membership/src/data/money.dart';
import 'package:gym_membership/src/screens/expenses_screen.dart';
import 'package:health_pro_core/health_pro_core.dart';

import 'gym_screens_test.dart' show day, inDialog, overrides, show;

// Direct and indirect expenses, and the assets' depreciation among them (the
// database side: tests/database/depreciation_test.sql).

GymExpense expense(String id, ExpenseCategory c, int amount, DateTime on) =>
    GymExpense(id: id, venueId: 'g1', spentOn: on, category: c, amount: amount);

AssetDepreciation worn(String asset, int amount, DateTime month, {bool gone = false}) =>
    AssetDepreciation(month: month, asset: asset, rate: 12.5, amount: amount, gone: gone);

void main() {
  final today = day(0);
  final month = DateTime(today.year, today.month);
  final lines = withDepreciation('g1', [
    expense('mill', ExpenseCategory.equipment, 120000, today),
    expense('pay', ExpenseCategory.salaries, 4000, today),
    expense('rent', ExpenseCategory.rent, 6000, today),
  ], [worn('Treadmill', 1000, month), worn('Bike', 500, month, gone: true)], {'mill'}, today);

  test('one depreciation line a month; the purchase is not counted as well', () {
    final d = lines.singleWhere((e) => e.category == ExpenseCategory.depreciation);
    expect((d.amount, d.spentOn, d.locked, d.isMoney, d.note), (1500, today, true, false, '2 assets'));
    expect(moneyByMonth(const [], lines, today).last.expenses, 11500);
    final spent = spentByCategory(lines, month);
    expect(spentOfKind(spent, ExpenseKind.direct).$1, [(ExpenseCategory.salaries, 4000)]);
    expect(spentOfKind(spent, ExpenseKind.indirect).$2, 7500);
    expect(expensesSheet(lines).rows.map((r) => r[2]), ['Indirect', 'Counted later', 'Direct', 'Indirect']);
    expect(ExpenseCategory.typed, isNot(contains(ExpenseCategory.depreciation)));
  });

  test("a supplier's invoice spread only in part: the rest of it counts now", () {
    final all = withDepreciation('g1', [expense('po', ExpenseCategory.equipment, 130000, today)], const [], const {}, today,
        purchases: const {'po': 120000});
    expect([for (final e in all) (e.amount, e.spread)], [(10000, false), (120000, true)]);
    expect(moneyByMonth(const [], all, today).last.expenses, 10000);
  });

  test('stock counts when it is sold or used, not when it is bought', () {
    StockCost cost(String kind, int n, int amount) => StockCost(month: month, item: 'Water', kind: kind, quantity: n, amount: amount);
    final all = withDepreciation('g1', [expense('stock', ExpenseCategory.supplies, 200, today)], const [], const {'stock'}, today,
        goods: [cost('sold', 4, 60), cost('lost', 1, 15)]);
    expect([for (final e in all) (e.category, e.amount, e.spread, e.isMoney)],
        [(ExpenseCategory.goods, 75, false, false), (ExpenseCategory.supplies, 200, true, true)]);
    expect(moneyByMonth(const [], all, today).last.expenses, 75);
    expect([cost('sold', 4, 60).text, cost('lost', -2, -30).text, cost('lost', 0, 5).text],
        ['4 × Water sold', '2 × Water found when counted', 'Water: cost put right']);
    expect(ExpenseCategory.typed, isNot(contains(ExpenseCategory.goods)));
  });

  test('goods sent back after they were paid for are off what it cost', () {
    final e = GymExpense.fromJson({'id': 'x', 'venue_id': 'g1', 'spent_on': '2026-12-01', 'category': 'equipment', 'amount': 128000,
      'returned': 60000, 'method': 'bank', 'source': 'purchase', 'note': 'PO-0001'});
    expect((e.amount, e.locked, e.note), (68000, true, 'PO-0001 · Nu. 60,000 refunded for goods sent back'));
  });

  test('a month gone by: on its last day', () {
    final d = withDepreciation('g1', const [], [worn('Bike', 500, DateTime(2026, 2))], const {}, DateTime(2026, 3, 9)).single;
    expect((d.spentOn, d.note), (DateTime(2026, 2, 28), 'Bike'));
  });

  testWidgets('a depreciation of many assets fits a short window, ten assets at a time', (tester) async {
    final many = withDepreciation('g1', const [], [for (var i = 1; i <= 20; i++) worn('Asset $i', 100 * i, month)], const {}, today);
    for (final size in [const Size(1200, 700), const Size(360, 640)]) {
      await show(tester, ExpensesScreen(key: UniqueKey(), venueId: 'g1', openId: many.single.id), size: size, with_: [
        ...overrides(),
        gymExpensesProvider.overrideWith((ref, id) async => many),
        venuePaymentsProvider.overrideWith((ref, q) async => const <Payment>[]),
      ]);
      await tester.pumpAndSettle();
      expect(inDialog(find.text('Asset 20')), findsOneWidget, reason: 'the largest first');
      expect(inDialog(find.text('Asset 10')), findsNothing, reason: 'on the next page');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('Expenses in two sections, the depreciation opening on its assets', (tester) async {
    for (final size in [const Size(1440, 1600), const Size(390, 2600)]) {
      await show(tester, ExpensesScreen(key: UniqueKey(), venueId: 'g1'), size: size, with_: [
        ...overrides(),
        gymExpensesProvider.overrideWith((ref, id) async => lines),
        venuePaymentsProvider.overrideWith((ref, q) async => const <Payment>[]),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Direct expenses'), findsNWidgets(2), reason: 'the list, and what it went on');
      expect(find.text('Indirect expenses'), findsNWidgets(2));
      expect(find.text('Assets and stock bought'), findsOneWidget);
      expect(find.text('Direct Nu. 4,000 · Indirect Nu. 7,500'), findsOneWidget);
      await tester.tap(find.text('Depreciation').first);
      await tester.pumpAndSettle();
      expect(inDialog(find.text('Loses 12.5% of its cost a year')), findsOneWidget);
      expect(inDialog(find.textContaining('all that was left of its value')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(inDialog(find.widgetWithText(FilledButton, 'Close')));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(PosStat), matching: find.text('Loss')));
      await tester.pumpAndSettle();
      expect(inDialog(find.textContaining('Left after direct expenses')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
