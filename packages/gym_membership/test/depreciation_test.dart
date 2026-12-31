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
    expect(expensesSheet(lines).rows.map((r) => r[2]), ['Indirect', 'Spread as depreciation', 'Direct', 'Indirect']);
    expect(ExpenseCategory.typed, isNot(contains(ExpenseCategory.depreciation)));
  });

  test('a month gone by: on its last day', () {
    final d = withDepreciation('g1', const [], [worn('Bike', 500, DateTime(2026, 2))], const {}, DateTime(2026, 3, 9)).single;
    expect((d.spentOn, d.note), (DateTime(2026, 2, 28), 'Bike'));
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
      expect(find.text('Assets bought'), findsOneWidget);
      expect(find.text('Direct Nu. 4,000 · Indirect Nu. 7,500'), findsOneWidget);
      await tester.tap(find.text('Depreciation').first);
      await tester.pumpAndSettle();
      expect(inDialog(find.text('Treadmill · 12.5% a year')), findsOneWidget);
      expect(inDialog(find.textContaining('what was left of it')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(inDialog(find.widgetWithText(FilledButton, 'Close')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('LOSS'));
      await tester.pumpAndSettle();
      expect(inDialog(find.textContaining('Left after direct expenses')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
