import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_membership/gym_membership.dart';
import 'package:gym_membership/src/data/money.dart';
import 'package:gym_membership/src/data/receipts.dart';
import 'package:gym_membership/src/screens/expenses_screen.dart';
import 'package:gym_membership/src/screens/offers_screen.dart';
import 'package:gym_membership/src/widgets/package_fields.dart';
import 'package:health_pro_core/health_pro_core.dart';

import 'gym_screens_test.dart' show day, overrides, plans, show;

// Discounts and offers, and expenses and profit (the database side:
// tests/database/money_test.sql).

const student = GymOffer(id: 'o1', venueId: 'g1', name: 'Student', kind: OfferKind.percent, value: 10);
const couple = GymOffer(id: 'o2', venueId: 'g1', name: 'Couple', kind: OfferKind.amount, value: 500);
const monthly = GymPlan(id: 'p1', venueId: 'g1', name: 'Gym', durationDays: 30, price: 1500, isActive: true);

Payment payment(int amount, DateTime day, {String status = 'completed'}) => Payment.fromJson({
      'id': 'pay-$amount-${day.day}',
      'venue_id': 'g1',
      'module_key': gymModuleKey,
      'amount': amount,
      'method': 'cash',
      'status': status,
      'created_at': bhutanMidnightUtc(day).add(const Duration(hours: 10)).toIso8601String(),
    });

GymExpense expense(String id, ExpenseCategory c, int amount, DateTime on) =>
    GymExpense(id: id, venueId: 'g1', spentOn: on, category: c, amount: amount, paidTo: 'Landlord');

GymSubscription sold(String id, int price, int? list, {String? offer, String? reason, DateTime? at}) => GymSubscription(
      id: id,
      venueId: 'g1',
      memberId: id,
      gymMemberId: id,
      memberName: 'Member $id',
      planName: 'Gym',
      durationDays: 30,
      price: price,
      status: SubscriptionStatus.active,
      startDate: day(0),
      endDate: day(30),
      requestedAt: DateTime.now().toUtc(),
      activatedAt: at ?? DateTime.now().toUtc(),
      listPrice: list,
      offerName: offer,
      discountReason: reason,
    );

void main() {
  group('offers and discounts', () {
    test('an offer\'s price, never below nothing', () {
      expect(student.priceFrom(4500), 4050);
      expect(couple.priceFrom(1500), 1000);
      expect(couple.priceFrom(300), 0);
      expect(student.label, '10% off');
      expect(couple.label, 'Nu. 500 off');
    });

    test('a sale tells the database about a discount only when there is one', () {
      expect(const PackageSale(plan: monthly, months: 3, amount: 4500, offer: student).discountDetails, isNull);
      const withOffer = PackageSale(plan: monthly, months: 3, amount: 4050, offer: student, discountReason: ' ID seen ');
      expect(withOffer.listPrice, 4500);
      expect(withOffer.discount, 450);
      expect(withOffer.discountDetails, {'offer_id': 'o1', 'reason': 'ID seen'});
      expect(const PackageSale(plan: monthly, months: 1, amount: 1000, discountReason: 'Referred by Sonam').discountDetails,
          {'reason': 'Referred by Sonam'});
    });

    test('the month\'s discounts, how much, and those with no reason', () {
      final now = DateTime.now().toUtc();
      final subs = [
        sold('a', 4050, 4500, offer: 'Student'),
        sold('b', 1200, 1500),
        sold('c', 1500, 1500),
        sold('d', 1500, null),
        sold('e', 1000, 1500, reason: 'Referred', at: now.subtract(const Duration(days: 70))),
      ];
      final month = DateTime(BhutanTime.today().year, BhutanTime.today().month);
      final given = discountedIn(subs, month);
      expect(given.map((s) => s.id), unorderedEquals(['a', 'b']));
      final totals = discountTotals(given);
      expect((totals.count, totals.total, totals.unexplained), (2, 750, 1));
      expect(discountWhy(subs[0]), 'Student');
      expect(discountWhy(subs[1]), 'No reason given');
    });

    test('the receipt shows the full price and the discount', () {
      final r = Receipt.fromJson({
        'payment_id': 'p',
        'receipt_no': 7,
        'paid_at': '2026-11-18T04:00:00Z',
        'amount': 4050,
        'method': 'cash',
        'gym_name': 'Peak Fitness',
        'member_name': 'Pema',
        'plan_name': 'Gym',
        'list_price': 4500,
        'offer_name': 'Student',
        'discount_reason': 'ID seen',
      });
      expect(r.lines, containsAll([('Full price', 'Nu. 4,500'), ('Discount', '- Nu. 450 (Student: ID seen)')]));
      expect(r.message, contains('Discount: - Nu. 450'));
    });

    test('a package on credit: owed until paid, then when and how', () {
      Map<String, dynamic> json({String? paidAt}) => {
            'payment_id': 'p',
            'venue_id': 'g1',
            'receipt_no': 8,
            'paid_at': '2026-12-01T04:00:00Z',
            'amount': 1500,
            'method': 'credit',
            'reference': 'Pays on the 1st',
            'gym_name': 'Peak Fitness',
            'member_name': 'Pema',
            'plan_name': 'Gym',
            if (paidAt != null) ...{'credit_paid_at': paidAt, 'credit_paid_method': 'mbob', 'credit_paid_reference': '123'},
          };
      final owed = Receipt.fromJson(json());
      expect(owed.isOwed, isTrue);
      expect(owed.lines, containsAll([('Paid by', 'Credit (pay later)'), ('Note', 'Pays on the 1st')]));
      expect(owed.message, contains('Status: On credit: to pay'));
      expect(owed.printed.note, 'On credit: to pay');
      final paid = Receipt.fromJson(json(paidAt: '2026-12-05T04:00:00Z'));
      expect(paid.isOwed, isFalse);
      expect(paid.lines, contains(('Credit paid', '5 Dec 2026, by mBoB (JRN 123)')));
      expect(paid.message, contains('Status: Paid'));
    });

    test('owed credit in a period: counted as Credit, and what is still owed', () {
      Payment pay(String method, {String? paidAt, String status = 'completed'}) => Payment.fromJson({
            'id': method + (paidAt ?? '') + status, 'venue_id': 'g1', 'module_key': gymModuleKey, 'amount': 1000,
            'method': method, 'status': status, 'created_at': '2026-12-01T04:00:00Z', 'credit_paid_at': paidAt,
            'credit_paid_method': paidAt == null ? null : 'cash',
          });
      final summary = IncomeSummary.of([
        pay('cash'),
        pay('credit'),
        pay('credit', paidAt: '2026-12-02T04:00:00Z'),
        pay('credit', status: 'refunded'),
      ]);
      expect(summary.total, 3000);
      expect(summary.byMethod[PaymentMethod.credit], 2000);
      expect(summary.owed, 1000, reason: 'the paid one and the refunded one are owed no more');
      expect(PaymentMethod.received, isNot(contains(PaymentMethod.credit)), reason: 'nobody pays a credit off on credit');
    });

    testWidgets('selling a package on credit: the amount is what they owe, and no QR', (tester) async {
      PackageSale? sale;
      await tester.pumpWidget(ProviderScope(
        overrides: [
          gymPlansProvider.overrideWith((ref, q) async => plans),
          gymOffersProvider.overrideWith((ref, id) async => const <GymOffer>[]),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Form(child: PackageFields(venueId: 'g1', start: day(0), initialPlanId: 'p1', onChanged: (s) => sale = s)),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Credit'));
      await tester.pumpAndSettle();
      expect(sale?.method, PaymentMethod.credit);
      expect(find.text('Amount on credit'), findsOneWidget);
      expect(find.textContaining('They pay Nu. 1,500 later'), findsOneWidget);
      expect(find.text('Note (optional)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('picking an offer sets the amount; less without one needs a reason', (tester) async {
      final form = GlobalKey<FormState>();
      PackageSale? sale;
      await tester.pumpWidget(ProviderScope(
        overrides: [
          gymPlansProvider.overrideWith((ref, q) async => plans),
          gymOffersProvider.overrideWith((ref, id) async => const [student, couple]),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Form(
                key: form,
                child: PackageFields(venueId: 'g1', start: day(0), initialPlanId: 'p1', onChanged: (s) => sale = s),
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(sale?.amount, 1500);
      expect(find.text('Offer'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextFormField, 'Amount received'), '1000');
      await tester.pumpAndSettle();
      expect(find.text('Reason for the discount *'), findsOneWidget);
      expect(form.currentState!.validate(), isFalse);
      await tester.pumpAndSettle();
      expect(find.text('Say why they pay less (or pick an offer)'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextFormField, 'Reason for the discount *'), 'Referred by Sonam');
      await tester.pumpAndSettle();
      expect(sale?.discountDetails, {'reason': 'Referred by Sonam'});
      expect(tester.takeException(), isNull);
    });

    testWidgets('the offers page: the offers, and the month\'s discounts', (tester) async {
      await show(tester, const OffersScreen(venueId: 'g1'), with_: [
        ...overrides(),
        gymOffersProvider.overrideWith((ref, id) async => const [student, couple]),
        gymSubscriptionsProvider.overrideWith((ref, id) async => [sold('a', 4050, 4500, offer: 'Student'), sold('b', 1200, 1500)]),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Student'), findsWidgets);
      expect(find.text('Nu. 500 off'), findsOneWidget);
      expect(find.text('2 discounts, Nu. 750 off'), findsOneWidget);
      expect(find.text('1 without a reason'), findsOneWidget);
      expect(find.text('- Nu. 450'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a link to one offer (the search) opens it', (tester) async {
      await show(tester, const OffersScreen(venueId: 'g1', openId: 'o2'), with_: [
        ...overrides(),
        gymOffersProvider.overrideWith((ref, id) async => const [student, couple]),
        gymSubscriptionsProvider.overrideWith((ref, id) async => const []),
      ]);
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byType(Dialog), matching: find.text('Couple')), findsWidgets, reason: 'its title and name');
      expect(find.descendant(of: find.byType(Dialog), matching: find.text('Student')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('expenses and profit', () {
    test('each month: payments in (no refunds), expenses out, what\'s left', () {
      final today = DateTime(2026, 11, 18);
      final months = moneyByMonth(
        [payment(5000, DateTime(2026, 11, 2)), payment(3000, DateTime(2026, 11, 9)), payment(900, DateTime(2026, 11, 3), status: 'refunded'),
         payment(2000, DateTime(2026, 10, 5))],
        [expense('r', ExpenseCategory.rent, 6000, DateTime(2026, 11, 1)), expense('s', ExpenseCategory.salaries, 4000, DateTime(2026, 10, 30))],
        today,
      );
      expect(months, hasLength(12));
      expect(months.first.month, DateTime(2025, 12));
      expect((months.last.income, months.last.expenses, months.last.profit), (8000, 6000, 2000));
      expect(months[10].profit, -2000, reason: 'October lost money');
    });

    test('what the money went on, the largest first', () {
      final month = DateTime(2026, 11);
      final spent = spentByCategory([
        expense('a', ExpenseCategory.supplies, 300, DateTime(2026, 11, 2)),
        expense('b', ExpenseCategory.rent, 6000, DateTime(2026, 11, 1)),
        expense('c', ExpenseCategory.supplies, 200, DateTime(2026, 11, 9)),
        expense('d', ExpenseCategory.rent, 6000, DateTime(2026, 10, 1)),
      ], month);
      expect(spent, [(ExpenseCategory.rent, 6000), (ExpenseCategory.supplies, 500)]);
    });

    test('the payments behind a month\'s Payments in: no refunds, the latest first', () {
      final found = paymentsIn([
        payment(5000, DateTime(2026, 11, 2)),
        payment(3000, DateTime(2026, 11, 9)),
        payment(900, DateTime(2026, 11, 3), status: 'refunded'),
        payment(2000, DateTime(2026, 10, 5)),
      ], DateTime(2026, 11));
      expect([for (final p in found) p.amount], [3000, 5000]);
    });

    test('lines from Office and Health Pro say where they came from; some are changed only there', () {
      GymExpense from(String? source, String category) => GymExpense.fromJson({
            'id': 'e1', 'venue_id': 'g1', 'spent_on': '2026-12-20', 'category': category, 'amount': 120, 'method': 'bank',
            'source': source,
          });
      final charge = from('bank', 'bank_charges');
      expect((charge.category, charge.source, charge.locked), (ExpenseCategory.bankCharges, ExpenseSource.bank, true));
      expect(from('health_pro', 'fees').category, ExpenseCategory.fees);
      expect(from('payroll', 'salaries').locked, isTrue);
      expect([from('asset', 'equipment').locked, from('maintenance', 'maintenance').locked, from(null, 'rent').locked],
          [false, false, false], reason: 'an asset\'s cost and anything typed can be changed in Expenses');
      final sheet = expensesSheet([charge, from(null, 'rent')]);
      expect(sheet.headings.last, 'From');
      expect([for (final r in sheet.rows) r.last], ['From the bank book', 'Typed in']);
    });

    test('an expense sent to the database, tidied', () {
      final json = ExpenseDetails(spentOn: DateTime(2026, 11, 8), category: ExpenseCategory.utilities, amount: 1200, paidTo: '  ').toJson();
      expect(json, {'spent_on': '2026-11-08', 'category': 'utilities', 'amount': 1200, 'method': 'cash', 'paid_to': null, 'note': null});
    });

    testWidgets('the month in, out and left, the 12 months, and the expenses', (tester) async {
      await show(tester, const ExpensesScreen(venueId: 'g1'), with_: [
        ...overrides(),
        gymExpensesProvider.overrideWith((ref, id) async => [expense('r', ExpenseCategory.rent, 6000, day(0))]),
        venuePaymentsProvider.overrideWith((ref, q) async => [payment(8000, day(0))]),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('PAYMENTS IN'), findsOneWidget);
      expect(find.text('Profit'), findsWidgets);
      expect(find.text('Rent'), findsWidgets);
      expect(find.text('Last 12 months'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('each card opens all that\'s behind it', (tester) async {
      await show(tester, const ExpensesScreen(venueId: 'g1'), with_: [
        ...overrides(),
        gymExpensesProvider.overrideWith((ref, id) async => [expense('r', ExpenseCategory.rent, 6000, day(0))]),
        venuePaymentsProvider.overrideWith((ref, q) async => [payment(8000, day(0))]),
      ]);
      await tester.pumpAndSettle();
      Future<void> open(String card, List<String> parts) async {
        await tester.tap(find.text(card));
        await tester.pumpAndSettle();
        for (final part in parts) {
          expect(find.text(part), findsOneWidget, reason: '$card shows $part');
        }
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
      }

      await open('PAYMENTS IN', ['WHERE IT CAME FROM', 'HOW IT WAS PAID', 'EVERY PAYMENT']);
      await open('EXPENSES', ['WHAT IT WENT ON', 'EVERY EXPENSE']);
      await open('PROFIT', ['HOW IT ADDS UP', 'THE LAST 12 MONTHS']);
    });

    testWidgets('the front desk, who doesn\'t see income, can\'t open it', (tester) async {
      await show(tester, const ExpensesScreen(venueId: 'g1'), with_: [
        ...overrides(role: VenueRole.staff),
        gymExpensesProvider.overrideWith((ref, id) async => const []),
      ]);
      await tester.pumpAndSettle();
      expect(find.text("Your role here doesn't include this"), findsOneWidget);
    });
  });

  test('the payments book: together until chosen, each book its own payments', () {
    expect(IncomeBook.from(null), IncomeBook.together);
    expect(IncomeBook.from('something else'), IncomeBook.together);
    expect(IncomeBook.from('counter'), IncomeBook.counter);
    expect(IncomeBook.together.modules, [gymModuleKey, counterModuleKey]);
    expect(IncomeBook.memberships.modules, [gymModuleKey]);
    expect(IncomeBook.counter.modules, [counterModuleKey]);
    expect(IncomeBook.values.map((b) => b.value), ['together', 'memberships', 'counter'],
        reason: 'the values gym_set_income_book takes');
  });
}
