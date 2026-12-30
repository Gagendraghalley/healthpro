import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:health_pro_core/src/admin/subscription_income_screen.dart';

const phone = Size(360, 780);
const laptop = Size(1280, 800);

SubscriptionPayment payment(
  int no,
  String org,
  int nu, {
  String? orgId,
  String paidOn = '2026-11-05',
  String start = '2026-11-05',
  String? end = '2026-12-05',
  PlanPeriod period = PlanPeriod.month,
  bool voided = false,
}) {
  final split = SubscriptionSplit.of(nu * 100);
  return SubscriptionPayment(
    id: 'p$no',
    receiptNo: no,
    organisationId: orgId,
    organisationName: org,
    planName: period == PlanPeriod.month ? 'Growth' : null,
    period: period,
    periodStart: DateTime.parse(start),
    periodEnd: end == null ? null : DateTime.parse(end),
    amount: nu * 100,
    innovatesShare: split.innovates,
    developerShare: split.developer,
    paidOn: DateTime.parse(paidOn),
    method: PaymentMethod.mbob,
    recordedByName: 'Sonam Accounts',
    recordedAt: DateTime.parse('${paidOn}T04:00:00Z'),
    voidedAt: voided ? DateTime.parse('${paidOn}T05:00:00Z') : null,
    voidedByName: voided ? 'Sonam Accounts' : null,
    voidReason: voided ? 'Entered twice' : null,
  );
}

class _Income implements SubscriptionIncomeRepository {
  final List<SubscriptionPayment> list;
  final voids = <(String, String)>[];
  final recorded = <SubscriptionPaymentDraft>[];

  _Income(this.list);

  @override
  Future<List<SubscriptionPayment>> payments() async => list;

  @override
  Future<List<SubscriptionOrganisation>> organisations() async => const [
        SubscriptionOrganisation(id: 'peak', name: 'Peak Fitness'),
        SubscriptionOrganisation(id: 'lagoon', name: 'Blue Lagoon Pool'),
        SubscriptionOrganisation(id: 'yoga', name: 'Zen Yoga'),
      ];

  @override
  Future<String> record(SubscriptionPaymentDraft draft) async {
    recorded.add(draft);
    return 'new';
  }

  @override
  Future<void> voidPayment(String id, String reason) async => voids.add((id, reason));
}

Future<void> show(WidgetTester tester, Size size, List<Override> overrides) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: overrides,
    child: MaterialApp(theme: AppTheme.light, home: const AdminSubscriptionIncomeScreen()),
  ));
  await tester.pumpAndSettle();
}

/// Brings [finder] into view, then taps it.
Future<void> tapInView(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 300, scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
  // Mid-page, clear of the glass top bar.
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  group('the split', () {
    test('80% Innovates and the rest the developer, to the chetrum, always adding up', () {
      expect(SubscriptionSplit.of(150000), (innovates: 120000, developer: 30000));
      expect(SubscriptionSplit.of(150100), (innovates: 120080, developer: 30020));
      expect(SubscriptionSplit.of(1), (innovates: 1, developer: 0));
      for (final n in [1, 3, 7, 99, 101, 1503, 999999]) {
        final s = SubscriptionSplit.of(n);
        expect(s.innovates + s.developer, n);
      }
      expect(SubscriptionSplit.innovatesPercent + SubscriptionSplit.developerPercent, 100);
    });

    test('money is written whole, or to the chetrum', () {
      expect(formatChetrum(150000), 'Nu. 1,500');
      expect(formatChetrum(120080), 'Nu. 1,200.80');
      expect(formatChetrum(0), 'Nu. 0');
    });
  });

  test('a period runs to the same date 1, 3, 6 or 12 months later, as the database has it', () {
    expect(subscriptionEnd(DateTime(2026, 1, 31), PlanPeriod.month), DateTime(2026, 2, 28));
    expect(subscriptionEnd(DateTime(2026, 11, 30), PlanPeriod.quarter), DateTime(2027, 2, 28));
    expect(subscriptionEnd(DateTime(2026, 3, 15), PlanPeriod.halfYear), DateTime(2026, 9, 15));
    expect(subscriptionEnd(DateTime(2028, 2, 29), PlanPeriod.year), DateTime(2029, 2, 28));
    expect(subscriptionEnd(DateTime(2026, 4, 1), PlanPeriod.once), isNull);
  });

  test('a payment reads from the database, numbers as text or numbers', () {
    final p = SubscriptionPayment.fromJson({
      'id': 'x',
      'receipt_no': 7,
      'organisation_id': null,
      'organisation_name': 'Peak Fitness',
      'plan_name': 'Growth',
      'billing_period': 'half_year',
      'period_start': '2026-03-15',
      'period_end': '2026-09-15',
      'amount': '1501.00',
      'innovates_percent': 80,
      'innovates_share': 1200.8,
      'developer_share': '300.20',
      'paid_on': '2026-03-15',
      'method': 'bank',
      'reference': ' MB-1 ',
      'recorded_by_name': 'Sonam',
      'recorded_at': '2026-03-15T04:00:00Z',
      'voided_at': null,
    });
    expect(p.number, 'HP-0007');
    expect((p.amount, p.innovatesShare, p.developerShare), (150100, 120080, 30020));
    expect(p.organisationKey, 'gone:Peak Fitness');
    expect(p.planLabel, 'Growth · Each 6 months');
    expect(p.coversLabel, '15 Mar 2026 – 15 Sep 2026');
    expect(p.reference, 'MB-1');
    expect(p.method, PaymentMethod.bank);
    expect((p.innovatesPercentLabel, p.developerPercentLabel), ('80%', '20%'));
    expect(p.isVoided, isFalse);
  });

  test('a draft goes to the database as days and whole Ngultrum', () {
    final d = SubscriptionPaymentDraft(
      organisationId: 'peak',
      planId: 'growth',
      period: PlanPeriod.year,
      amount: 15000,
      paidOn: DateTime(2026, 2, 3),
      periodStart: DateTime(2026, 2, 28),
      method: PaymentMethod.cash,
      reference: ' R-9 ',
    );
    expect(d.toJson(), {
      'organisation_id': 'peak',
      'plan_id': 'growth',
      'billing_period': 'year',
      'amount': 15000,
      'paid_on': '2026-02-03',
      'period_start': '2026-02-28',
      'method': 'cash',
      'reference': 'R-9',
      'note': '',
    });
  });

  group('reports', () {
    final today = DateTime(2026, 12, 10);
    final all = [
      payment(5, 'Peak Fitness', 1500, orgId: 'peak', paidOn: '2026-12-01', start: '2026-12-05', end: '2027-01-05'),
      payment(4, 'Peak Fitness', 1500, orgId: 'peak', paidOn: '2026-12-01', voided: true),
      payment(3, 'Blue Lagoon Pool', 1501, orgId: 'lagoon', paidOn: '2026-06-15', start: '2026-06-15', end: '2026-12-15',
          period: PlanPeriod.halfYear),
      payment(2, 'Old Gym', 5000, paidOn: '2026-04-01', start: '2026-04-01', end: null, period: PlanPeriod.once),
      payment(1, 'Peak Fitness', 1500, orgId: 'peak', paidOn: '2025-11-05', start: '2025-11-05', end: '2025-12-05'),
    ];
    const organisations = [
      SubscriptionOrganisation(id: 'peak', name: 'Peak Fitness'),
      SubscriptionOrganisation(id: 'lagoon', name: 'Blue Lagoon Pool'),
      SubscriptionOrganisation(id: 'yoga', name: 'Zen Yoga'),
    ];

    test('totals leave voided payments out', () {
      final t = IncomeTotals.of(all);
      expect((t.count, t.voided, t.amount, t.innovates, t.developer, t.organisations),
          (4, 1, 950100, 760080, 190020, 3));
    });

    test('a period counts by the day paid', () {
      expect(IncomeRange.month.of(all, today).map((p) => p.receiptNo), [5, 4]);
      expect(IncomeRange.year.of(all, today).map((p) => p.receiptNo), [5, 4, 3, 2]);
      expect(IncomeRange.last12.of(all, today).map((p) => p.receiptNo), [5, 4, 3, 2]);
      expect(IncomeRange.all.of(all, today).length, 5);
    });

    test('by organisation: what each paid in the period, and where it stands today', () {
      final rows = incomeByOrganisation(
          inRange: IncomeRange.year.of(all, today), all: all, organisations: organisations, today: today);
      expect([for (final r in rows) '${r.name}:${r.totals.amount ~/ 100}:${r.standing.label}'], [
        'Old Gym:5000:Paid once',
        'Blue Lagoon Pool:1501:Ends soon',
        'Peak Fitness:1500:Paid up',
        'Zen Yoga:0:Not paid yet',
      ]);
      final peak = rows.firstWhere((r) => r.key == 'peak');
      expect((peak.paidUntil, peak.lastPaid, peak.totals.voided), (DateTime(2027, 1, 5), DateTime(2026, 12, 1), 1));
      expect(rows.firstWhere((r) => r.name == 'Old Gym').gone, isTrue);

      final later = incomeByOrganisation(inRange: const [], all: all, organisations: organisations, today: DateTime(2027, 2, 1));
      expect(later.firstWhere((r) => r.key == 'peak').standing, SubscriptionStanding.lapsed);
    });

    test('by month, newest first, and the last months for the chart', () {
      expect([for (final m in incomeByMonth(all)) '${m.month.month}/${m.month.year}:${m.totals.amount ~/ 100}:${m.totals.voided}'],
          ['12/2026:1500:1', '6/2026:1501:0', '4/2026:5000:0', '11/2025:1500:0']);
      final chart = monthlyIncome(all, today, 12);
      expect(chart.length, 12);
      expect((chart.first.month, chart.last.month), (DateTime(2026, 1), DateTime(2026, 12)));
      expect([for (final m in chart) m.amount ~/ 100], [0, 0, 0, 5000, 0, 1501, 0, 0, 0, 0, 0, 1500]);
    });

    test('the Excel sheet has every payment, voided ones marked, with both shares', () {
      final sheet = incomeSheet(all);
      expect(sheet.rows.length, 5);
      final i = sheet.headings.indexOf('Status');
      expect([for (final r in sheet.rows) r[i]], ['Counted', 'Voided', 'Counted', 'Counted', 'Counted']);
      final lagoon = sheet.rows[2];
      expect(
          [lagoon[sheet.headings.indexOf('Amount (Nu.)')], lagoon[sheet.headings.indexOf('Innovates (Nu.)')],
           lagoon[sheet.headings.indexOf('Developer (Nu.)')]],
          [1501, 1200.8, 300.2]);
    });
  });

  group('Admin -> Subscription income', () {
    final today = BhutanTime.today();
    String day(int back) => BhutanTime.formatIsoDate(DateTime(today.year, today.month, today.day - back));
    final list = [
      payment(3, 'Peak Fitness', 1501, orgId: 'peak', paidOn: day(0), start: day(0), end: day(-30)),
      payment(2, 'Blue Lagoon Pool', 1500, orgId: 'lagoon', paidOn: day(0), start: day(0), end: day(-29), voided: true),
      payment(1, 'Blue Lagoon Pool', 1500, orgId: 'lagoon', paidOn: day(0), start: day(0), end: day(-29)),
    ];
    List<Override> adminWith(_Income income, {Set<String> permissions = const {}, bool superAdmin = true}) => [
          myAccessProvider
              .overrideWith((ref) async => PlatformAccess(isSuperAdmin: superAdmin, isActive: true, permissions: permissions)),
          subscriptionIncomeRepositoryProvider.overrideWithValue(income),
          allOrganisationPlansProvider.overrideWith((ref) async => const []),
        ];

    for (final size in [phone, laptop]) {
      testWidgets('the totals and the split, both shares, every payment (${size == phone ? 'phone' : 'laptop'})', (tester) async {
        await show(tester, size, adminWith(_Income(list)));
        expect(tester.takeException(), isNull);
        expect(find.text('Nu. 3,001'), findsWidgets);
        expect(find.text('Nu. 2,400.80'), findsWidgets);
        expect(find.text('Nu. 600.20'), findsWidgets);
        expect(find.text('Record a payment'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('HP-0003'), 300, scrollable: find.byType(Scrollable).first);
        expect(find.text('HP-0002'), findsOneWidget);
        expect(find.textContaining('Voided'), findsOneWidget);
      });
    }

    testWidgets("each number opens all that's behind it; an organisation's, its Paid until", (tester) async {
      await show(tester, phone, adminWith(_Income(list)));
      Future<void> open(int tile, List<String> shows) async {
        final card = find.byType(ConsoleKpi).at(tile);
        await Scrollable.ensureVisible(tester.element(card), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.tap(card);
        await tester.pumpAndSettle();
        expect(find.byType(DetailsDialog), findsOneWidget, reason: '$tile');
        for (final text in shows) {
          expect(find.descendant(of: find.byType(DetailsDialog), matching: find.textContaining(text)), findsWidgets, reason: '$tile: $text');
        }
        expect(tester.takeException(), isNull, reason: '$tile');
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
      }

      await open(0, ['MONTH BY MONTH', 'HOW IT WAS PAID', 'EVERY PAYMENT', 'HP-0002']);
      await open(1, ["Innovates's share", 'FROM WHICH ORGANISATION', 'Nu. 1,200.80']);
      await open(2, ["Developer's share", 'EACH PAYMENT']);
      await open(3, ['HOW THEY STAND TODAY', 'Blue Lagoon Pool']);
      // An organisation's row shows its income on the page: then Paid until.
      await tester.tap(find.byType(ConsoleKpi).at(3));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(DetailsDialog), matching: find.text('Peak Fitness')));
      await tester.pumpAndSettle();
      expect(find.byType(DetailsDialog), findsNothing);
      await open(3, ['Paid until', 'Peak Fitness', 'HP-0003']);
    });

    testWidgets('a viewer sees it all but records nothing', (tester) async {
      await show(tester, laptop, adminWith(_Income(list), superAdmin: false, permissions: {PlatformPermission.revenue}));
      expect(find.text('Nu. 3,001'), findsWidgets);
      expect(find.text('Record a payment'), findsNothing);
      await tapInView(tester, find.text('HP-0003'));
      expect(find.text('Void this payment'), findsNothing);
    });

    testWidgets('voiding asks why, and sends it', (tester) async {
      final income = _Income(list);
      await show(tester, laptop, adminWith(income));
      await tapInView(tester, find.text('HP-0003'));
      await tester.tap(find.text('Void this payment'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Void'));
      await tester.pumpAndSettle();
      expect(find.text('Say why (3 letters or more)'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'Entered twice');
      await tester.tap(find.widgetWithText(FilledButton, 'Void'));
      await tester.pumpAndSettle();
      expect(income.voids, [('p3', 'Entered twice')]);
    });

    testWidgets('tapping an organisation shows only its payments', (tester) async {
      await show(tester, laptop, adminWith(_Income(list)));
      await tester.scrollUntilVisible(find.text('Zen Yoga'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Nu. 3,001'), findsWidgets);
      await tapInView(tester, find.text('Blue Lagoon Pool').first);
      expect(find.text('Zen Yoga'), findsNothing);
      expect(find.text('Nu. 1,500'), findsWidgets);
      expect(find.text('Nu. 3,001'), findsNothing);
      expect(find.text('All organisations'), findsWidgets);
    });

    testWidgets('is for those with revenue.view', (tester) async {
      await show(tester, phone, adminWith(_Income(list), superAdmin: false, permissions: {PlatformPermission.plans}));
      expect(find.text("Your role doesn't include this"), findsOneWidget);
      expect(find.text('Nu. 3,001'), findsNothing);
    });
  });
}
