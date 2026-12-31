import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';

// Paying a credit off: all of it, or some with a day for the rest.

typedef _Settled = (String, PaymentMethod, int?, DateTime?);

class _Payments extends Fake implements PaymentRepository {
  _Settled? expense;
  _Settled? credit;

  @override
  Future<void> settleExpense(String expenseId, PaymentMethod method, {String? reference, int? amount, DateTime? dueOn}) async =>
      expense = (expenseId, method, amount, dueOn);

  @override
  Future<void> settleCredit(String paymentId, PaymentMethod method, {String? reference, int? amount, DateTime? dueOn}) async =>
      credit = (paymentId, method, amount, dueOn);
}

void main() {
  final field = find.byKey(const ValueKey('part-amount'));
  final today = BhutanTime.today();
  final due = DateTime(today.year, today.month, today.day + 30);

  Future<_Payments> open(WidgetTester tester, Size size, {bool payable = false, DateTime? dueOn, bool dark = false}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final payments = _Payments();
    await tester.pumpWidget(ProviderScope(
      overrides: [paymentRepositoryProvider.overrideWithValue(payments)],
      child: MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showSettleCreditDialog(context, paymentId: 'p1', amount: 5000, who: 'Deki', dueOn: dueOn ?? due, payable: payable),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return payments;
  }

  Future<void> press(WidgetTester tester, String label) async {
    final button = find.widgetWithText(FilledButton, label);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  for (final (size, dark) in [(const Size(1280, 900), false), (const Size(390, 844), true)]) {
    testWidgets('all of it, unless less is typed (${size.width.toInt()})', (tester) async {
      final payments = await open(tester, size, dark: dark);
      expect(find.text('Deki owes Nu. 5,000.'), findsOneWidget);
      expect(find.text('Rest to be paid by *'), findsNothing);
      await tester.enterText(field, '5001');
      await tester.pumpAndSettle();
      await press(tester, 'Mark as paid');
      expect(find.text('Only Nu. 5,000 is owed'), findsOneWidget);
      expect(payments.credit, isNull);
      await tester.tap(find.text('All · Nu. 5,000'));
      await tester.pumpAndSettle();
      await press(tester, 'Mark as paid');
      expect(payments.credit, ('p1', PaymentMethod.cash, 5000, null));
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('some of it: the rest keeps its day, or gets a new one (${size.width.toInt()})', (tester) async {
      var payments = await open(tester, size, payable: true, dark: dark);
      await tester.tap(find.text('Half · Nu. 2,500'));
      await tester.pumpAndSettle();
      expect(find.text('Nu. 2,500 still to pay.'), findsOneWidget);
      expect(find.text(formatDate(due)), findsOneWidget);
      await press(tester, 'Record Nu. 2,500');
      expect(payments.expense, ('p1', PaymentMethod.cash, 2500, null));
      await tester.pump(const Duration(seconds: 10));

      payments = await open(tester, size, payable: true, dark: dark);
      await tester.enterText(field, '1200');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('In a week'));
      await tester.tap(find.text('In a week'));
      await tester.pumpAndSettle();
      await press(tester, 'Record Nu. 1,200');
      expect(payments.expense, ('p1', PaymentMethod.cash, 1200, DateTime(today.year, today.month, today.day + 7)));
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 10));
    });
  }

  testWidgets('an overdue rest: the calendar opens from today', (tester) async {
    final payments = await open(tester, const Size(1280, 900), dueOn: DateTime(2020, 1, 5));
    await tester.enterText(field, '40');
    await tester.pumpAndSettle();
    await tester.tap(find.text('5 Jan 2020'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await press(tester, 'Record Nu. 40');
    expect(payments.credit, ('p1', PaymentMethod.cash, 40, today));
    await tester.pump(const Duration(seconds: 10));
  });
}
