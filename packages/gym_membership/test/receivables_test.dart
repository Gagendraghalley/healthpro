import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_membership/gym_membership.dart';
import 'package:gym_membership/src/data/money.dart';
import 'package:gym_membership/src/data/receivables.dart';
import 'package:gym_membership/src/screens/receivables_screen.dart';
import 'package:health_pro_core/health_pro_core.dart';

import 'gym_screens_test.dart' show day, inDialog, overrides, show;

// Receivables (the database side: tests/database/credit_test.sql).

CreditEntry entry(String client, int amount, {int due = 7, int? total, bool paid = false, int sold = 0, String? phone}) => CreditEntry(
      paymentId: '$client-$amount', venueId: 'g1', branch: 'Main', moduleKey: 'gym_membership', clientKey: client, name: client,
      phone: phone, what: 'Monthly', soldAt: bhutanMidnightUtc(day(sold)).add(const Duration(hours: 10)), amount: amount,
      total: total ?? amount, dueOn: day(due), receiptNo: 7,
      paidAt: paid ? bhutanMidnightUtc(day(0)) : null, paidMethod: paid ? PaymentMethod.cash : null,
    );

final entries = [
  entry('Dorji', 5000, total: 15000, phone: '+97517729074'),
  entry('Dorji', 1000, due: -3, sold: -40),
  entry('Pelbu', 600, paid: true),
];

void main() {
  test('by client: who owes most first, what is overdue and paid back', () {
    final clients = clientCredits(entries);
    expect(clients.map((c) => (c.name, c.owed, c.paid, c.overdueOn(day(0)))), [('Dorji', 6000, 0, 1000), ('Pelbu', 0, 600, 0)]);
    expect(clients.first.nextDue, day(-3));
    expect(clientReportSheet(clients.first, day(0)).rows.last.sublist(11, 13), [6000, 6000]);
    expect(clientReportMessage('G', clients.first, day(0)), contains('*To pay: Nu. 6,000*'));
    expect(clientReportHtml('G', clients.first, day(0), 'All dates'), contains('Overdue since'));
  });

  testWidgets('the list filters; a client opens their own report', (tester) async {
    for (final size in [const Size(1440, 1200), const Size(390, 1400)]) {
      await show(tester, ReceivablesScreen(key: UniqueKey(), venueId: 'g1'),
          size: size, with_: [...overrides(), gymReceivablesProvider.overrideWith((ref, id) async => entries)]);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byWidgetPredicate((w) => w is PosCategoryTab && w.label == 'All clients' && w.count == 2), findsOneWidget);
      final tabs = find.ancestor(of: find.byType(PosCategoryTab).first, matching: find.byType(Scrollable)).first;
      final settled = find.byWidgetPredicate((w) => w is PosCategoryTab && w.label == 'Settled' && w.count == 1);
      if (size.width < 600) await tester.scrollUntilVisible(settled, 80, scrollable: tabs);
      await tester.pumpAndSettle();
      await tester.tap(settled);
      await tester.pumpAndSettle();
      expect(find.text('Dorji'), findsNothing);
      final owing = find.byWidgetPredicate((w) => w is PosCategoryTab && w.label == 'Owing' && w.count == 1);
      if (size.width < 600) await tester.scrollUntilVisible(owing, -80, scrollable: tabs);
      await tester.pumpAndSettle();
      await tester.tap(owing);
      await tester.pumpAndSettle();
      expect(find.text('Pelbu'), findsNothing);
      await tester.tap(find.text('Dorji'));
      await tester.pumpAndSettle();
      expect(find.text('STILL OWED'), findsOneWidget);
      expect(find.textContaining('of Nu. 15,000'), findsOneWidget);
      expect(find.textContaining('Overdue since'), findsOneWidget);
      expect(find.text('Pelbu'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    }
  });

  final owedOut = CreditEntry.fromJson({
    'payment_id': 'e1', 'venue_id': 'g1', 'branch': 'Peak', 'module_key': 'expense', 'client_key': 'name:druk sports', 'name': 'Druk Sports',
    'what': 'Supplies', 'receipt_no': 2, 'sold_at': '2026-12-01T00:00:00Z', 'amount': 5000, 'total': 15000, 'due_on': '2099-01-15',
  });

  testWidgets('payables: what the organisation owes, by supplier', (tester) async {
    for (final size in [const Size(1280, 1000), const Size(390, 844)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await show(tester, const ReceivablesScreen(venueId: 'g1', side: CreditSide.payable), with_: [
        ...overrides(role: VenueRole.owner),
        gymPayablesProvider.overrideWith((ref, id) async => [owedOut]),
      ]);
      await tester.pumpAndSettle();
      expect(find.byWidgetPredicate((w) => w is PosCategoryTab && w.label == 'All suppliers' && w.count == 1), findsOneWidget);
      await tester.ensureVisible(find.text('Druk Sports'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Druk Sports'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Payable report'), findsOneWidget);
      expect(find.textContaining('Voucher 000002'), findsOneWidget);
      if (size.width < 560) {
        // On a phone it is in the credit's own dialog.
        await tester.tap(find.text('Supplies'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mark as paid'));
      } else {
        await tester.tap(find.byTooltip('Mark as paid'));
      }
      await tester.pumpAndSettle();
      expect(find.text('You owe Druk Sports Nu. 5,000.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  test('a credit paid bit by bit: a line for each part, which add up', () {
    Map<String, dynamic> line(String id, int amount, int total, Map<String, dynamic> more) => {
          'payment_id': id, 'venue_id': 'g1', 'branch': 'Peak', 'module_key': 'gym_membership', 'client_key': 'm1', 'name': 'Deki',
          'what': 'Monthly', 'receipt_no': 7, 'sold_at': '2026-12-01T00:00:00Z', 'amount': amount, 'total': total, 'full_price': 2000,
          'whole_total': 2000, 'credit_total': 1500, ...more,
        };
    final rest = CreditEntry.fromJson(line('p1', 800, 1300, {
      'paid_since': [{'method': 'cash', 'amount': 700, 'paid_at': '2026-12-20T03:00:00Z', 'reference': null, 'receipt_no': 9}],
    }));
    final part = CreditEntry.fromJson(line('p2', 700, 700, {'part_of': 'p1', 'paid_at': '2026-12-20T03:00:00Z', 'paid_method': 'cash'}));
    final client = clientCredits([rest, part]).single;
    expect((client.bought, client.paidThen, client.total, client.owed), (2000, 500, 1500, 800));
    expect((rest.discount, rest.sinceText), (0, 'Nu. 700 of Nu. 1,500 on credit paid before: Nu. 700 on 20 Dec 2026 by Cash'));
    expect((part.isPart, part.sinceText), (true, 'Part of Nu. 1,500 on credit'));
    expect(creditVoucher('Peak', part, CreditSide.receivable).details, contains(('Out of', 'Nu. 2,000')));
  });

  test('vouchers: payable, payment, receivable and receipt', () {
    expect(creditVoucher('Peak', owedOut, CreditSide.payable).title, 'Payable voucher');
    expect(creditVoucher('Peak', owedOut, CreditSide.payable).details, containsAll([('Owed to', 'Druk Sports'), ('Out of', 'Nu. 15,000')]));
    expect(creditVoucher('Peak', owedOut, CreditSide.receivable).title, 'Receivable voucher');
    final e = GymExpense.fromJson({
      'id': 'e1', 'venue_id': 'g1', 'spent_on': '2026-12-01', 'category': 'supplies', 'amount': 5000, 'method': 'credit', 'paid_to': 'Druk Sports',
      'voucher_no': 2, 'due_on': '2099-01-15', 'credit_paid_at': '2026-12-05T04:00:00Z', 'credit_paid_method': 'bank', 'credit_paid_reference': 'J2',
    });
    final v = expenseVoucher('Peak', e);
    expect((v.title, v.number, v.total), ('Payment voucher', '000002', 5000));
    expect(v.payment, [('Paid with', 'Bank transfer'), ('Reference', 'J2')]);
  });

  final full = CreditEntry.fromJson({
    'payment_id': 'p9', 'venue_id': 'g1', 'branch': 'Main', 'module_key': 'sales_counter', 'client_key': 'm1', 'name': 'Deki Wangmo', 'member_id': 'm1',
    'phone': '+97517123456', 'what': 'Bottled water × 2, Protein', 'receipt_no': 12, 'sold_at': '2026-11-01T04:00:00Z', 'amount': 700, 'total': 1000,
    'due_on': '2026-11-10', 'note': 'Pays on Friday', 'paid_at': '2026-11-12T04:00:00Z', 'paid_method': 'bank', 'paid_reference': 'JRN 7',
    'kind': 'sale', 'member_code': 'HP0001', 'full_price': 1100, 'discount_note': '10%', 'recorded_by': 'Pema Desk', 'paid_by': 'Sonam Owner',
    'bank_account': 'Peak · 200111', 'account_id': 'x', 'account': 'Peak · 200111', 'items': [
      {'name': 'Bottled water', 'quantity': 2, 'unit_price': 50, 'amount': 100}, {'name': 'Protein', 'quantity': 1, 'unit_price': 1000, 'amount': 1000},
    ],
    'parts': [{'method': 'cash', 'amount': 300, 'reference': null, 'receipt_no': 11}],
  });

  test('every detail goes into the sheet, the print and the voucher', () {
    final sheet = creditsSheet([full], day(0));
    expect(sheet.rows.every((r) => r.length == sheet.headings.length), isTrue);
    expect(creditsSheet([owedOut], day(0), side: CreditSide.payable).rows.first.length, sheet.headings.length - 1);
    expect(sheet.rows.first, containsAll(['Counter sale', 'Nu. 300 by Cash', 'JRN 7', 'Peak · 200111', 'Pema Desk', 'Sonam Owner']));
    expect(clientReportHtml('G', ClientCredit('m1', [full]), day(0), 'All dates'), contains('Paid at the time: Nu. 300 by Cash'));
    expect(creditVoucher('Peak', full, CreditSide.receivable).details, contains(('Paid at the time', 'Nu. 300 by Cash')));
    // How late: 3 days, and by age.
    expect(entry('X', 10, due: -3).statusOn(day(0)), endsWith(', 3 days'));
    expect([for (final d in [5, 0, -7, -8, -31]) CreditAge.of(entry('X', 10, due: d), day(0))],
        [CreditAge.notDue, CreditAge.notDue, CreditAge.week, CreditAge.month, CreditAge.older]);
  });

  testWidgets('every credit opens all of it; a figure opens what is behind it', (tester) async {
    for (final size in [const Size(1440, 1400), const Size(390, 1600)]) {
      await show(tester, ReceivablesScreen(key: UniqueKey(), venueId: 'g1'),
          size: size, with_: [...overrides(), gymReceivablesProvider.overrideWith((ref, id) async => [...entries, full])]);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(PosStat), matching: find.text('Overdue')));
      await tester.pumpAndSettle();
      expect(find.text('HOW LATE IT IS'), findsOneWidget);
      expect(find.text('1 to 7 days late', findRichText: true), findsNothing); // its count follows on the same line
      expect(find.textContaining('1 to 7 days late', findRichText: true), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Every credit'));
      await tester.pumpAndSettle();
      expect(find.byWidgetPredicate((w) => w is PosCategoryTab && w.label == 'All credits' && w.count == 4), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'friday');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deki Wangmo'));
      await tester.pumpAndSettle();
      for (final t in ['HP0001', 'JRN 7', 'Peak · 200111', 'Pema Desk', 'Sonam Owner', '– Nu. 300', '– Nu. 100', 'Pays on Friday']) {
        expect(inDialog(find.text(t)), findsOneWidget, reason: t);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  CreditEntry at(String client, int amount, String? account) => CreditEntry.fromJson({
        'payment_id': '$client$amount', 'venue_id': 'g1', 'branch': 'Main', 'module_key': 'gym_membership', 'client_key': client, 'name': client,
        'what': 'Gym', 'sold_at': '2026-11-01T04:00:00Z', 'amount': amount, 'total': amount, 'account_id': account, 'account': account,
      });
  final inAccounts = [at('Dorji', 500, 'BoB'), at('Dorji', 200, 'BNB'), at('Pelbu', 90, 'BNB'), at('Sonam', 10, null)];

  test('by bank account, those in none last', () {
    expect([for (final a in creditsByAccount(inAccounts)) (a.label, a.entries.length)], [('BNB', 2), ('BoB', 1), ('No bank account', 1)]);
    final sheet = accountsSheet([for (final a in creditsByAccount(inAccounts)) (a.label, clientCredits(a.entries))], day(0));
    expect([for (final row in sheet.rows) (row[0], row[1])], [('BNB', 'Dorji'), ('BNB', 'Pelbu'), ('BoB', 'Dorji'), ('No bank account', 'Sonam')]);
    expect(sheet.rows.every((row) => row.length == sheet.headings.length), isTrue);
  });

  testWidgets('accounts show together, or each on its own as it is set', (tester) async {
    final place = Venue.fromJson({'id': 'g1', 'type': gymVenueType, 'name': 'Peak', 'dzongkhag': 'Thimphu', 'organisation_id': 'o1',
      'verification_status': 'verified', 'created_at': '2026-11-01T00:00:00Z'});
    for (final size in [const Size(1440, 1600), const Size(390, 2400)]) {
      for (final separate in [false, true]) {
        await show(tester, ReceivablesScreen(key: UniqueKey(), venueId: 'g1'), size: size, with_: [
          ...overrides(),
          venueAccessProvider.overrideWith((ref, id) async => VenueAccess(place, VenueRole.owner)),
          gymReceivablesProvider.overrideWith((ref, id) async => inAccounts),
          creditReportSettingsProvider.overrideWith((ref, id) async => CreditReportSettings(byAccount: separate, canEdit: true,
              accounts: const [(id: 'BoB', label: 'BoB'), (id: 'BNB', label: 'BNB')])),
        ]);
        await tester.pumpAndSettle();
        expect(find.text('Dorji'), findsNWidgets(separate ? 2 : 1));
        expect(find.text('Nu. 290 outstanding'), separate ? findsOneWidget : findsNothing);
        if (separate) {
          await tester.tap(find.widgetWithText(PosCategoryTab, 'BNB'));
          await tester.pumpAndSettle();
          expect(find.text('Dorji'), findsOneWidget);
          await tester.tap(find.text('Dorji'));
          await tester.pumpAndSettle();
          expect(inDialog(find.textContaining('All dates · BNB')), findsOneWidget);
          await tester.tap(find.text('Close'));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('Bank accounts'));
        await tester.pumpAndSettle();
        expect(find.text('Separately'), findsOneWidget);
        expect(find.text('Counter sales'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('the Dashboard card says what is to be received and paid', (tester) async {
    await show(tester, const Scaffold(body: CreditCard(venueId: 'g1')), size: const Size(420, 900), with_: [
      ...overrides(),
      gymReceivablesProvider.overrideWith((ref, id) async => entries),
      gymPayablesProvider.overrideWith((ref, id) async => [owedOut]),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Nu. 1,000 overdue'), findsOneWidget);
    await tester.tap(find.text('To pay'));
    await tester.pumpAndSettle();
    expect(find.text('Open Payables'), findsOneWidget);
    expect(inDialog(find.text('Druk Sports')), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets("whoever doesn't see income can't open it", (tester) async {
    await show(tester, const ReceivablesScreen(venueId: 'g1'), with_: [
      ...overrides(role: VenueRole.staff),
      gymReceivablesProvider.overrideWith((ref, id) async => entries),
    ]);
    await tester.pumpAndSettle();
    expect(find.text("Your role here doesn't include this"), findsOneWidget);
  });
}
