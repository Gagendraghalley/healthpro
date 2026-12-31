import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:health_pro_core/src/admin/billing_screen.dart';
import 'package:health_pro_core/src/org_plans/invoice_pdf.dart';
import 'package:health_pro_core/src/org_plans/invoice_print.dart';
import 'package:health_pro_core/src/org_plans/invoice_view.dart';
import 'package:health_pro_core/src/org_plans/venue_plan_screen.dart';

const laptop = Size(1280, 900);

final gym = Venue.fromJson({
  'id': 'g1',
  'type': 'gym',
  'name': 'Peak Fitness',
  'dzongkhag': 'Thimphu',
  'verification_status': 'verified',
  'created_at': '2026-11-01T00:00:00Z',
});

String day(DateTime d) => BhutanTime.formatIsoDate(d);

OrganisationBilling org(String id, String name, {String standing = 'paid_up', String? until, String? plan = 'Growth', int open = 0}) =>
    OrganisationBilling.fromJson({
      'id': id,
      'name': name,
      'plan_id': plan == null ? null : 'growth',
      'plan_name': plan,
      'plan_period': plan == null ? null : 'month',
      'plan_price': plan == null ? null : 1500,
      'plan_started_on': '2026-10-01',
      'paid_until': until,
      'standing': standing,
      'owners': 'Pema Wangmo',
      'owner_name': 'Pema Wangmo',
      'owner_email': 'pema@peak.bt',
      'phone': '+97517000001',
      'open_invoices': open,
      'open_amount': open * 1500,
    });

SubscriptionInvoice invoice(int no, {String orgId = 'peak', String due = '2026-12-21', bool paid = false, bool voided = false}) =>
    SubscriptionInvoice.fromJson({
      'id': 'i$no',
      'invoice_no': no,
      'organisation_id': orgId,
      'organisation_name': orgId == 'peak' ? 'Peak Fitness' : 'Blue Lagoon Pool',
      'bill_to_name': 'Pema Wangmo',
      'bill_to_email': 'pema@peak.bt',
      'plan_id': 'growth',
      'plan_name': 'Growth',
      'billing_period': 'month',
      'period_start': '2026-12-25',
      'period_end': '2027-01-25',
      'amount': 1500,
      'issued_on': '2026-12-11',
      'due_on': due,
      'payment_id': paid ? 'p1' : null,
      'paid_at': paid ? '2026-12-15T04:00:00Z' : null,
      'receipt_no': paid ? 4 : null,
      'paid_on': paid ? '2026-12-15' : null,
      'sent_count': 1,
      'sent_at': '2026-12-11T04:00:00Z',
      'created_by_name': 'Sonam Accounts',
      'created_at': '2026-12-11T04:00:00Z',
      'voided_at': voided ? '2026-12-12T04:00:00Z' : null,
      'void_reason': voided ? 'Wrong amount' : null,
    });

const growth = OrganisationPlan(id: 'growth', name: 'Growth', price: 1500, features: ['Members and packages', 'Check-in']);
const starter = OrganisationPlan(id: 'starter', name: 'Starter', price: 0);

class _Billing implements OrganisationBillingRepository {
  List<OrganisationBilling> orgs;
  List<SubscriptionInvoice> list;
  MyOrganisationPlan? mine;
  final sent = <String>[];
  final chosen = <(String, String)>[];
  final made = <InvoiceDraft>[];

  _Billing({this.orgs = const [], this.list = const [], this.mine});

  @override
  Future<List<OrganisationBilling>> organisations() async => orgs;

  @override
  Future<List<SubscriptionInvoice>> invoices() async => list;

  @override
  Future<BillingSettings> settings() async => const BillingSettings(howToPay: 'mBoB 200000000 (Innovates)', daysToPay: 10);

  @override
  Future<void> saveSettings(BillingSettings settings) async {}

  @override
  Future<void> setPlan(String organisationId, OrganisationPlanChoice draft) async {}

  @override
  Future<void> putOnPlan(String organisationId, String planId) async {}

  @override
  Future<void> endPlan(String organisationId) async {}

  @override
  Future<String> createInvoice(InvoiceDraft draft) async {
    made.add(draft);
    return 'new';
  }

  @override
  Future<({int told, int emailed})> sendInvoice(String id) async {
    sent.add(id);
    return (told: 1, emailed: 1);
  }

  @override
  Future<void> voidInvoice(String id, String reason) async {}

  @override
  Future<MyOrganisationPlan> planOfVenue(String venueId) async => mine!;

  @override
  Future<void> choosePlan(String venueId, String planId) async => chosen.add((venueId, planId));
}

Future<void> show(WidgetTester tester, Widget home, List<Override> overrides) async {
  tester.view.physicalSize = laptop;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(overrides: overrides, child: MaterialApp(theme: AppTheme.light, home: home)));
  await tester.pumpAndSettle();
}

Future<void> tapInView(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 300, scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  group('where a plan stands', () {
    test('an organisation reads with its plan, price and standing', () {
      final o = org('peak', 'Peak Fitness', standing: 'ends_soon', until: '2026-12-25', open: 1);
      expect(o.planTitle, 'Growth');
      expect(o.priceLabel, 'Nu. 1,500 each month');
      expect(o.standing, PlanStanding.endsSoon);
      expect(o.standing.needsAttention, isTrue);
      expect(o.openAmount, 150000);
      expect(org('x', 'X', plan: null, standing: 'no_plan').planTitle, 'No plan yet');
      expect(PlanStanding.of('nonsense'), PlanStanding.noPlan);
    });

    test('prices in words', () {
      expect(planPriceLabel(null, PlanPeriod.month), 'Price to agree');
      expect(planPriceLabel(0, PlanPeriod.month), 'Free');
      expect(planPriceLabel(600000, PlanPeriod.halfYear), 'Nu. 6,000 each 6 months');
      expect(planPriceLabel(500050, PlanPeriod.once), 'Nu. 5,000.50 one time');
    });

    test('the next invoice starts where it is paid until, unless that was over a month ago', () {
      final today = DateTime(2026, 12, 11);
      expect(invoiceStart(org('a', 'A', until: '2026-12-25'), today), DateTime(2026, 12, 25));
      expect(invoiceStart(org('a', 'A', until: '2026-11-20'), today), DateTime(2026, 11, 20));
      expect(invoiceStart(org('a', 'A', until: '2026-10-01'), today), today);
      expect(invoiceStart(org('a', 'A'), today), today);
    });
  });

  group('invoices', () {
    test('numbered, and open, overdue, paid or voided', () {
      final today = DateTime(2026, 12, 22);
      expect(invoice(7).number, 'INV-0007');
      expect(invoice(7, due: '2026-12-22').statusOn(today), InvoiceStatus.open);
      expect(invoice(7, due: '2026-12-21').statusOn(today), InvoiceStatus.overdue);
      expect(invoice(7, paid: true).statusOn(today), InvoiceStatus.paid);
      expect(invoice(7, paid: true).receiptNumber, 'HP-0004');
      expect(invoice(7, voided: true).statusOn(today), InvoiceStatus.voided);
      expect(invoice(7).description, 'Growth plan');
    });

    test('a draft goes to the database with its days and whole Ngultrum', () {
      final json = InvoiceDraft(
        organisationId: 'peak',
        planId: 'growth',
        period: PlanPeriod.month,
        periodStart: DateTime(2026, 12, 25),
        amount: 1500,
        issuedOn: DateTime(2026, 12, 11),
        dueOn: DateTime(2026, 12, 21),
        billToEmail: ' pema@peak.bt ',
        send: true,
      ).toJson();
      expect(json['period_start'], '2026-12-25');
      expect(json['due_on'], '2026-12-21');
      expect(json['billing_period'], 'month');
      expect(json['bill_to_email'], 'pema@peak.bt');
      expect(json['send'], isTrue);
    });

    test('a payment can pay an invoice; a new place can choose a plan', () {
      final pay = SubscriptionPaymentDraft(
          organisationId: 'peak', period: PlanPeriod.month, amount: 1500, paidOn: DateTime(2026, 12, 15), periodStart: DateTime(2026, 12, 25));
      expect(pay.toJson().containsKey('invoice_id'), isFalse);
      final paying = SubscriptionPaymentDraft(
          organisationId: 'peak',
          period: PlanPeriod.month,
          amount: 1500,
          paidOn: DateTime(2026, 12, 15),
          periodStart: DateTime(2026, 12, 25),
          invoiceId: 'i7');
      expect(paying.toJson()['invoice_id'], 'i7');
      const venue = VenueDraft(type: 'gym', name: 'Peak', dzongkhag: 'Thimphu');
      expect(venue.toJson().containsKey('plan_id'), isFalse);
      expect(const VenueDraft(type: 'gym', name: 'Peak', dzongkhag: 'Thimphu', planId: 'growth').toJson()['plan_id'], 'growth');
    });

    testWidgets('an invoice makes a one-page PDF', (tester) async {
      final bytes = await tester.runAsync(() => invoicePdf(invoice(7, paid: true), const BillingSettings(howToPay: 'mBoB')));
      expect(String.fromCharCodes(bytes!.take(5)), '%PDF-');
      expect(invoiceFileName(invoice(7)), 'Health Pro invoice INV-0007 Peak Fitness');
    });

    test('an invoice to print or send on WhatsApp, as a receipt is', () {
      const from = BillingSettings(issuerEmail: 'team@healthpro.bt', taxNumber: '100200', howToPay: 'mBoB 200000000');
      final open = invoice(7, due: '2099-01-01');
      final paid = invoice(8, paid: true);

      final message = invoiceMessage(open, from);
      expect(message, contains('Invoice INV-0007 · 11 Dec 2026'));
      expect(message, contains('Amount: *Nu. 1,500*'));
      expect(message, contains('How to pay: mBoB 200000000'));
      expect(invoiceMessage(paid, from), contains('Status: Paid on 15 Dec 2026 · receipt HP-0004'));
      expect(invoiceMessage(paid, from), isNot(contains('How to pay')));

      final roll = receiptHtml(invoicePrinted(paid, from), ReceiptPrinter.thermal80);
      expect(roll, contains('Invoice No.</td><td class="r">INV-0008'));
      expect(roll, contains('Date</td><td class="r">11 Dec 2026</td>'), reason: 'a day, no time');
      expect(roll, contains('TOTAL PAID'));
      expect(roll, contains('TPN 100200'));
      expect(roll, isNot(contains('Please come again')));

      final page = invoiceHtml(open, from);
      expect(page, contains('INV-0007'));
      expect(page, contains('Amount due'));
      expect(page, contains('Please write INV-0007 with your payment.'));
      expect(page, contains('INVOICE INV-0007'));
      expect(page, contains('>Open</span>'));
      expect(invoiceHtml(paid, from), contains('>Paid</span>'));
      expect(invoiceHtml(paid, from), contains('Amount paid'));
      expect(invoiceHtml(paid, from), isNot(contains('How to pay')));
    });
  });

  group('Admin -> Plans & invoices', () {
    List<Override> overrides(_Billing billing, {bool canRecord = true}) => [
          myAccessProvider.overrideWith((ref) async => PlatformAccess(
              isSuperAdmin: false,
              isActive: true,
              permissions: {PlatformPermission.revenue, if (canRecord) PlatformPermission.revenueRecord})),
          organisationBillingRepositoryProvider.overrideWithValue(billing),
          allOrganisationPlansProvider.overrideWith((ref) async => const [growth, starter]),
        ];

    final today = BhutanTime.today();
    _Billing billing() => _Billing(
          orgs: [
            org('peak', 'Peak Fitness', standing: 'ends_soon', until: day(today.add(const Duration(days: 9))), open: 1),
            org('lagoon', 'Blue Lagoon Pool', standing: 'paid_up', until: day(today.add(const Duration(days: 60)))),
            org('zen', 'Zen Yoga', plan: null, standing: 'no_plan'),
          ],
          list: [invoice(7, due: day(today.add(const Duration(days: 5))))],
        );

    testWidgets('what needs attention first; every organisation a tap away', (tester) async {
      await show(tester, const AdminBillingScreen(), overrides(billing()));
      expect(find.text('Plans & invoices'), findsWidgets);
      expect(find.text('Peak Fitness'), findsWidgets);
      expect(find.text('Ends soon'), findsOneWidget);
      expect(find.text('Blue Lagoon Pool'), findsNothing, reason: 'paid up: not in Needs attention');
      await tester.tap(find.widgetWithText(PosCategoryTab, 'All'));
      await tester.pumpAndSettle();
      expect(find.text('Blue Lagoon Pool'), findsOneWidget);
      expect(find.text('Zen Yoga'), findsOneWidget);
      expect(find.text('New invoice'), findsOneWidget);
      expect(find.text('Invoice details'), findsOneWidget);
    });

    testWidgets("each number opens all that's behind it; the old filter is its footer button", (tester) async {
      await show(tester, const AdminBillingScreen(), overrides(billing()));
      Future<void> open(int tile, List<String> shows) async {
        final card = find.byType(PosStat).at(tile);
        await Scrollable.ensureVisible(tester.element(card), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.tap(card);
        await tester.pumpAndSettle();
        expect(find.byType(DetailsDialog), findsOneWidget, reason: '$tile');
        for (final text in shows) {
          expect(find.descendant(of: find.byType(DetailsDialog), matching: find.textContaining(text)), findsWidgets, reason: '$tile: $text');
        }
        expect(tester.takeException(), isNull, reason: '$tile');
      }

      Future<void> close() async {
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
      }

      await open(1, ['Peak Fitness', 'days left']);
      await close();
      await open(2, ['Every plan is paid up']);
      await close();
      await open(3, ['INV-0007', 'Peak Fitness']);
      await close();
      // On a plan: its footer shows them in the list, as the card used to.
      await open(0, ['BY PLAN', 'Blue Lagoon Pool']);
      await tester.tap(find.text('Show them in the list'));
      await tester.pumpAndSettle();
      expect(find.byType(DetailsDialog), findsNothing);
      expect(find.text('Blue Lagoon Pool'), findsOneWidget, reason: 'paid up, on a plan: now listed');
      expect(find.text('Zen Yoga'), findsNothing, reason: 'no plan');
    });

    testWidgets('an invoice: download it, or send it to the owners', (tester) async {
      final b = billing();
      await show(tester, const AdminBillingScreen(), overrides(b));
      await tapInView(tester, find.text('INV-0007'));
      expect(find.text('Download PDF'), findsOneWidget);
      expect(find.text('Record payment'), findsOneWidget);
      await tester.tap(find.text('Send again'));
      await tester.pumpAndSettle();
      expect(b.sent, ['i7']);
      expect(find.text('Sent: 1 owner told in Health Pro, 1 email.'), findsOneWidget);
    });

    testWidgets('who only sees the income can look, not change', (tester) async {
      await show(tester, const AdminBillingScreen(), overrides(billing(), canRecord: false));
      expect(find.text('New invoice'), findsNothing);
      await tapInView(tester, find.text('INV-0007'));
      expect(find.text('Download PDF'), findsOneWidget);
      expect(find.text('Send again'), findsNothing);
      expect(find.text('Void'), findsNothing);
    });
  });

  group('Plan & billing, for the owner', () {
    List<Override> overrides(_Billing billing, {String role = VenueRole.owner}) => [
          venueAccessProvider('g1').overrideWith((ref) async => VenueAccess(gym, role)),
          organisationBillingRepositoryProvider.overrideWithValue(billing),
          shownOrganisationPlansProvider.overrideWith((ref) async => const [growth, starter]),
        ];

    testWidgets('no plan yet: they choose one', (tester) async {
      final b = _Billing(mine: const MyOrganisationPlan(plan: OrganisationPlanState(organisationId: 'peak', organisationName: 'Peak Fitness')));
      await show(tester, const VenuePlanScreen(venueId: 'g1'), overrides(b));
      expect(find.text('No plan yet'), findsOneWidget);
      expect(find.text('Choose your plan'), findsOneWidget);
      await tapInView(tester, find.widgetWithText(FilledButton, 'Choose').first);
      await tester.tap(find.widgetWithText(FilledButton, 'Choose').last);
      await tester.pumpAndSettle();
      expect(b.chosen, [('g1', 'growth')]);
    });

    testWidgets('on a plan: where it stands, its invoices, how to pay', (tester) async {
      final b = _Billing(
        mine: MyOrganisationPlan(
          plan: OrganisationPlanState(
            organisationId: 'peak',
            organisationName: 'Peak Fitness',
            planName: 'Growth',
            period: PlanPeriod.month,
            price: 150000,
            paidUntil: BhutanTime.today().add(const Duration(days: 9)),
            standing: PlanStanding.endsSoon,
          ),
          invoices: [invoice(7, due: day(BhutanTime.today().add(const Duration(days: 5))))],
          billing: const BillingSettings(howToPay: 'mBoB 200000000 (Innovates)'),
        ),
      );
      await show(tester, const VenuePlanScreen(venueId: 'g1'), overrides(b));
      expect(find.text('Growth'), findsOneWidget);
      expect(find.text('Nu. 1,500 each month'), findsOneWidget);
      expect(find.textContaining('in 9 days'), findsOneWidget);
      expect(find.text('9 days left'), findsOneWidget);
      expect(find.text('Amount due'), findsOneWidget);
      expect(find.text('mBoB 200000000 (Innovates)'), findsOneWidget);
      expect(find.text('Billing history'), findsOneWidget);
      expect(find.text('INV-0007'), findsOneWidget);
      expect(find.text('Choose your plan'), findsNothing);

      // An invoice opens as paper, with its PDF and WhatsApp (Print is on the website only).
      await tapInView(tester, find.text('INV-0007'));
      expect(find.byType(InvoicePaper), findsOneWidget);
      expect(find.descendant(of: find.byType(InvoicePaper), matching: find.text('INVOICE INV-0007')), findsOneWidget);
      expect(find.descendant(of: find.byType(InvoicePaper), matching: find.text('Due by 26 Dec 2026')), findsNothing);
      expect(find.text('Share PDF'), findsOneWidget);
      expect(find.text('Share on WhatsApp'), findsOneWidget);
    });

    testWidgets('only the owner', (tester) async {
      await show(tester, const VenuePlanScreen(venueId: 'g1'), overrides(_Billing(), role: VenueRole.manager));
      expect(find.text('Only the owner sees the plan and invoices'), findsOneWidget);
    });
  });
}
