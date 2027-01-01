import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_membership/gym_membership.dart';
import 'package:gym_membership/src/data/money.dart';
import 'package:gym_membership/src/data/online_payments.dart' show GymSettings;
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

/// Remembers the expense it was asked to save.
/// Sales & counter, switched on.
class _Counter extends HealthProModule {
  const _Counter();

  @override
  String get key => counterModuleKey;
  @override
  String get name => 'Sales & counter';
  @override
  String get description => '';
  @override
  IconData get icon => Icons.point_of_sale_rounded;
}

class _MoneyRepo extends Fake implements GymMoneyRepository {
  ExpenseDetails? saved;

  @override
  Future<String> saveExpense(String venueId, ExpenseDetails details, {String? expenseId}) async {
    saved = details;
    return 'e1';
  }
}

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
      expect(paid.lines, contains(('Credit paid', '5 Dec 2026, by Bank transfer (JRN 123)')));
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
      expect(sale?.credit, isNull, reason: 'no date yet');
      await tester.tap(find.text('In a week'));
      await tester.pumpAndSettle();
      expect(sale?.credit?.dueOn, BhutanTime.today().add(const Duration(days: 7)));
      expect(find.text('mBoB'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('split payment: 1,000 now by bank, the rest on credit by a date', (tester) async {
      final form = GlobalKey<FormState>();
      PackageSale? sale;
      await tester.pumpWidget(ProviderScope(
        overrides: [
          gymPlansProvider.overrideWith((ref, q) async => plans),
          gymOffersProvider.overrideWith((ref, id) async => const <GymOffer>[]),
          gymSettingsProvider.overrideWith((ref, id) => Completer<GymSettings>().future),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Form(
                  key: form, child: PackageFields(venueId: 'g1', start: day(0), initialPlanId: 'p1', onChanged: (s) => sale = s)),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Split payment'));
      await tester.pumpAndSettle();
      expect(form.currentState!.validate(), isFalse, reason: 'nothing entered');
      // 100 by bank and the rest in cash: all paid, no date asked for.
      await tester.enterText(find.byKey(const ValueKey('part-bank')), '100');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('rest-cash')));
      await tester.tap(find.byKey(const ValueKey('rest-cash')));
      await tester.pumpAndSettle();
      expect(find.text('Rest to be paid by *'), findsNothing);
      expect(form.currentState!.validate(), isTrue);
      expect((sale?.method, sale?.onCredit, sale?.paidText), (PaymentMethod.cash, 0, 'Cash + Bank transfer'));
      expect(CreditTerms.wireMethod(sale!.method, sale!.credit), 'split');
      // Too much, then less than the total: what is left goes on credit.
      await tester.enterText(find.byKey(const ValueKey('part-cash')), '1500');
      await tester.pumpAndSettle();
      expect(form.currentState!.validate(), isFalse);
      expect(find.textContaining('Nu. 100 more than the total'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('part-cash')), '');
      await tester.enterText(find.byKey(const ValueKey('part-bank')), '1000');
      await tester.pumpAndSettle();
      expect(form.currentState!.validate(), isFalse);
      await tester.pumpAndSettle();
      expect(find.text('Choose the date it is to be paid by'), findsOneWidget);
      expect(find.textContaining('Nu. 500 goes on credit'), findsOneWidget);
      await tester.ensureVisible(find.text('In 2 weeks'));
      await tester.tap(find.text('In 2 weeks'));
      await tester.pumpAndSettle();
      expect(form.currentState!.validate(), isTrue);
      expect((sale?.amount, sale?.method), (1500, PaymentMethod.credit));
      final terms = sale!.credit!.toJson();
      expect(terms['paid'], [{'method': 'bank', 'amount': 1000, 'reference': ''}]);
      expect(sale!.paidText, 'Nu. 1,000 now');
      expect(tester.takeException(), isNull);
    });

    test('a split package on its receipts: the total, what was paid and what is left', () {
      final r = Receipt.fromJson({
        'payment_id': 'p', 'receipt_no': 13, 'paid_at': '2026-12-01T04:00:00Z', 'amount': 5000, 'method': 'credit',
        'gym_name': 'G', 'member_name': 'Deki', 'plan_name': 'Year', 'list_price': 16000, 'due_on': '2027-01-15',
        'other_part': {'receipt_no': 12, 'amount': 10000, 'method': 'mbob'},
      });
      expect(r.packageTotal, 15000);
      expect(r.discountLine, '- Nu. 1,000');
      expect(r.lines, containsAll([
        ('Package total', 'Nu. 15,000'), ('Also paid', 'Nu. 10,000 by Bank transfer (No. 000012)'), ('To be paid by', '15 Jan 2027'),
      ]));
      expect(r.statusLabel, 'On credit: to pay by 15 Jan 2027');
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

    test('GST in the payments isn\'t profit; what is claimed back on purchases is put back', () {
      final month = moneyByMonth([payment(10500, DateTime(2026, 11, 2))], [expense('r', ExpenseCategory.rent, 6000, DateTime(2026, 11, 1))], DateTime(2026, 11, 18),
          gst: [GstMonth(month: DateTime(2026, 11), charged: 500, claimed: 200)]).last;
      expect((month.income, month.gst, month.earned, month.profit), (10500, 300, 10200, 4200));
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
      expect(find.descendant(of: find.byType(PosStat), matching: find.text('Payments in')), findsOneWidget);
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
        await tester.tap(find.descendant(of: find.byType(PosStat), matching: find.text(card)));
        await tester.pumpAndSettle();
        for (final part in parts) {
          expect(find.text(part), findsOneWidget, reason: '$card shows $part');
        }
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
      }

      await open('Payments in', ['WHERE IT CAME FROM', 'HOW IT WAS PAID', 'EVERY PAYMENT']);
      await open('Expenses', ['INDIRECT EXPENSES', 'EVERY EXPENSE']);
      await open('Profit', ['HOW IT ADDS UP', 'THE LAST 12 MONTHS']);
    });

    testWidgets('with GST at the counter, the profit leaves it out and says so', (tester) async {
      final today = BhutanTime.today();
      await show(tester, const ExpensesScreen(venueId: 'g1'), with_: [
        ...overrides(),
        enabledModulesProvider.overrideWith((ref) async => const [_Counter()]),
        gymExpensesProvider.overrideWith((ref, id) async => [expense('r', ExpenseCategory.rent, 6000, day(0))]),
        venuePaymentsProvider.overrideWith((ref, q) async => q.moduleKey == counterModuleKey ? [payment(2100, day(0))] : [payment(8000, day(0))]),
        gymGstProvider.overrideWith((ref, id) async => [GstMonth(month: DateTime(today.year, today.month), charged: 100)]),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Incl. Nu. 100 GST'), findsOneWidget);
      expect(find.textContaining('owed to the tax office, so it is not in the profit'), findsOneWidget);
      await tester.tap(find.descendant(of: find.byType(PosStat), matching: find.text('Profit')));
      await tester.pumpAndSettle();
      expect(find.textContaining('GST in them  ·', findRichText: true), findsOneWidget);
      expect(find.text('Nu. 4,000'), findsWidgets, reason: '10,100 less 100 GST less 6,000');
      expect(tester.takeException(), isNull);
    });

    testWidgets('an expense split two ways, with the rest owed to someone named', (tester) async {
      final repo = _MoneyRepo();
      await show(tester, const ExpensesScreen(venueId: 'g1'), with_: [
        ...overrides(),
        gymMoneyRepositoryProvider.overrideWithValue(repo),
        gymExpensesProvider.overrideWith((ref, id) async => const <GymExpense>[]),
        venuePaymentsProvider.overrideWith((ref, q) async => const <Payment>[]),
      ]);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add expense'));
      await tester.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.widgetWithText(ChoiceChip, ExpenseCategory.supplies.label));
      await tester.enterText(find.widgetWithText(TextFormField, 'Amount *'), '1500');
      await tap(find.widgetWithText(ChoiceChip, 'Split payment'));
      await tester.enterText(find.byKey(const ValueKey('part-bank')), '100');
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('part-cash')), '900');
      await tester.pumpAndSettle();
      expect(find.textContaining('Nu. 500 is still to pay'), findsOneWidget);
      await tap(find.text('In a week'));
      await tap(find.widgetWithText(FilledButton, 'Add'));
      expect(find.text('Say who is to be paid'), findsOneWidget);
      expect(repo.saved, isNull);
      await tester.enterText(find.widgetWithText(TextFormField, 'Owed to *'), 'Druk Sports');
      await tap(find.widgetWithText(FilledButton, 'Add'));
      final json = repo.saved!.toJson();
      expect(json['method'], 'split');
      expect([for (final p in (json['credit'] as Map)['paid'] as List) ((p as Map)['method'], p['amount'])], [('cash', 900), ('bank', 100)]);
      expect((json['credit'] as Map)['due_on'], isNotNull);
      expect(tester.takeException(), isNull);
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
