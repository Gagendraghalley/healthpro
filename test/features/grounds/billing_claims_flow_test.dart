import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/strings/app_strings.dart';
import 'package:sports_services/core/utils/bhutan_time.dart';
import 'package:sports_services/core/utils/price_utils.dart';
import 'package:sports_services/shared/models/subscription.dart';
import 'package:sports_services/shared/widgets/photo_viewer.dart';
import 'package:sports_services/shared/widgets/primary_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

// Billing made easier (supabase/updates.sql, section 18): a ground's manager
// says they've paid, with the journal number and a photo of the receipt;
// admins approve it in one tap (or reject it, saying why), see what's owed,
// and remind managers who haven't paid. On a phone-sized screen.

String required(String label) => '$label *';

/// Changli Futsal, run by [manager] (the test user unless said), with
/// [daysLeft] of its free trial (fee Nu. 1,500); and Paro Arena, paid for
/// 15 more days.
Future<Fakes> openGrounds(
  WidgetTester tester, {
  String role = UserRole.groundManager,
  String? manager = me,
  int daysLeft = 3,
  List<SubscriptionPeriod> periods = const [],
  List<PaymentClaim> claims = const [],
  List<Map<String, dynamic>> notices = const [],
}) =>
    pumpApp(
      tester,
      role: role,
      loggedIn: true,
      hasPassword: true,
      venues: [
        venue(manager: manager, subscription: subscriptionFor(daysLeft: daysLeft)),
        venue(
            id: 'venue-paro',
            name: 'Paro Arena',
            dzongkhag: 'Paro',
            subscription: subscriptionFor(daysLeft: 15, kind: SubscriptionKind.paid)),
      ],
      grounds: [ground(), ground(id: 'ground-paro', venueId: 'venue-paro')],
      subscriptionPeriods: periods,
      paymentClaims: claims,
      notifications: [
        for (final (i, data) in notices.indexed) notice(data['type'] as String, id: 'n$i', data: data),
      ],
    );

PaymentClaim claimOf({
  String id = 'claim-9',
  int amountNu = 1500,
  String method = BillingMethod.mbob,
  String? reference = '123456',
  String status = ClaimStatus.pending,
  String? adminNote,
  String? proofPath,
  DateTime? createdAt,
}) =>
    PaymentClaim(
      id: id,
      venueId: 'venue-1',
      amountNu: amountNu,
      paymentMethod: method,
      paymentReference: reference,
      proofPath: proofPath,
      status: status,
      adminNote: adminNote,
      createdAt: createdAt ?? DateTime.now().subtract(const Duration(hours: 2)),
    );

/// A filled (or outlined) button showing [label], with an icon or not.
Finder filled(String label) =>
    find.ancestor(of: find.text(label), matching: find.byWidgetPredicate((w) => w is FilledButton));
Finder outlined(String label) =>
    find.ancestor(of: find.text(label), matching: find.byWidgetPredicate((w) => w is OutlinedButton));

Future<void> tapAt(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Taps [label]'s button in a sheet (with the keyboard down).
Future<void> tapButton(WidgetTester tester, String label) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await tapAt(tester, find.widgetWithText(PrimaryButton, label));
}

Future<void> openSettingsItem(WidgetTester tester, String item) async {
  await tester.tap(find.byTooltip(AppStrings.settings));
  await tester.pumpAndSettle();
  await scrollAndTap(tester, find.text(item));
}

void main() {
  group('ground managers', () {
    testWidgets("say they've paid, with the journal number; it waits to be checked, and can be taken back",
        (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      final fakes = await openGrounds(tester);
      await tapAt(tester, find.text(AppStrings.subscription));

      // How to pay, with the fee to copy into mBoB.
      await scrollAndTap(tester, find.text(AppStrings.copyAmount(1500)));
      expect(copied, '1500');
      await tapAt(tester, find.text(AppStrings.copy));
      expect(copied, 'mBoB 200123456 (Kuzu Help)');

      await tester.dragUntilVisible(filled(AppStrings.ivePaid), find.byType(Scrollable).first, const Offset(0, 250));
      await tapAt(tester, filled(AppStrings.ivePaid));
      expect(find.text(AppStrings.ivePaidTitle), findsOneWidget);
      expect(find.text('1500'), findsOneWidget); // their fee, to start with

      // Not their fee: a nudge. A transfer needs its journal number.
      await enterField(tester, required(AppStrings.amountYouPaid), '1400');
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.notTheFee(1500)), findsOneWidget);
      await enterField(tester, required(AppStrings.amountYouPaid), '1500');
      await tapButton(tester, AppStrings.ivePaid);
      expect(find.text(AppStrings.enterTransferJournal), findsOneWidget);
      expect(find.text(AppStrings.fixFieldsMarked), findsOneWidget);
      expect(fakes.subscriptions.claims, isEmpty);

      await enterField(tester, required(AppStrings.transferJournalNumber), '123456');
      await tapButton(tester, AppStrings.ivePaid);
      expect(find.text(AppStrings.paymentSent), findsOneWidget);
      final sent = fakes.subscriptions.claims.single;
      expect((sent.amountNu, sent.paymentMethod, sent.paymentReference, sent.status),
          (1500, BillingMethod.mbob, '123456', ClaimStatus.pending));

      // Waiting, on the page and on the ground's home.
      expect(find.text(AppStrings.paymentWaiting), findsOneWidget);
      expect(find.text(AppStrings.claimLine(1500, BillingMethod.mbob, '123456')), findsOneWidget);
      expect(filled(AppStrings.ivePaid), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.paymentWaiting), findsOneWidget);
      expect(find.text(AppStrings.payNextMonth(1500)), findsNothing);

      // Taken back: it can be sent again.
      await tapAt(tester, find.text(AppStrings.subscription));
      await tapAt(tester, find.text(AppStrings.withdrawPayment));
      await tapAt(tester, filled(AppStrings.withdrawPayment));
      expect(fakes.subscriptions.claims.single.status, ClaimStatus.withdrawn);
      expect(filled(AppStrings.ivePaid), findsOneWidget);
    });

    testWidgets('cash needs no journal number', (tester) async {
      final fakes = await openGrounds(tester, daysLeft: -2);
      await tapAt(tester, find.text(AppStrings.subscription));
      await tapAt(tester, filled(AppStrings.ivePaid));
      await tapAt(tester, find.widgetWithText(ChoiceChip, AppStrings.billingMethodLabel(BillingMethod.cash)));
      expect(find.text(AppStrings.journalNumberOptional), findsOneWidget);
      await tapButton(tester, AppStrings.ivePaid);
      expect(fakes.subscriptions.claims.single.paymentMethod, BillingMethod.cash);
    });

    testWidgets('with more than a week left, they see when they can pay', (tester) async {
      await openGrounds(tester, daysLeft: 21);
      await scrollAndTap(tester, find.text(AppStrings.subscription));
      expect(filled(AppStrings.ivePaid), findsNothing);
      expect(find.text(AppStrings.payFromDay(subscriptionFor(daysLeft: 21).payableFrom)), findsOneWidget);
    });

    testWidgets('a payment not confirmed says why, and can be sent again', (tester) async {
      await openGrounds(tester, claims: [
        claimOf(status: ClaimStatus.rejected, adminNote: 'No transfer with this journal number came in'),
      ]);
      await tapAt(tester, find.text(AppStrings.subscription));
      expect(
          find.text('${AppStrings.paymentNotConfirmed}. '
              '${AppStrings.paymentNotConfirmedWhy('No transfer with this journal number came in')}'),
          findsOneWidget);
      expect(filled(AppStrings.ivePaid), findsOneWidget);
    });
  });

  group('admins', () {
    testWidgets('a payment to check: what to look at twice, then approved in one tap', (tester) async {
      // Journal 123456 was recorded for an earlier month already.
      final earlier = SubscriptionPeriod(
        id: 'period-earlier',
        venueId: 'venue-paro',
        kind: SubscriptionKind.paid,
        startsAt: DateTime.now().subtract(const Duration(days: 45)),
        endsAt: DateTime.now().add(const Duration(days: 15)),
        amountNu: 2000,
        paymentMethod: BillingMethod.mbob,
        paymentReference: '123 456',
        invoiceNumber: 'KH-2026-00004',
        createdAt: DateTime.now().subtract(const Duration(days: 15)),
      );
      final fakes = await openGrounds(tester,
          role: UserRole.admin,
          manager: 'tashi',
          periods: [earlier],
          claims: [claimOf(amountNu: 1400, proofPath: 'tashi/receipt_1.jpg')]);
      await openSettingsItem(tester, AppStrings.billing);

      expect(find.text(AppStrings.withCount(AppStrings.toCheck, 1)), findsOneWidget);
      expect(find.text(AppStrings.saysPaid('Changli Futsal')), findsOneWidget);
      expect(find.text(AppStrings.claimLine(1400, BillingMethod.mbob, '123456')), findsOneWidget);
      expect(find.byType(PhotoThumb), findsOneWidget); // the receipt
      expect(find.text(AppStrings.feeIs(1500)), findsOneWidget);
      expect(find.text(AppStrings.journalUsedBefore('KH-2026-00004')), findsOneWidget);
      await tester.dragUntilVisible(
          find.text(AppStrings.paymentToCheck), find.byType(Scrollable).first, const Offset(0, -250));
      expect(find.text(AppStrings.paymentToCheck), findsOneWidget); // on Changli's card too
      await tester.dragUntilVisible(
          filled(AppStrings.approve), find.byType(Scrollable).first, const Offset(0, 250));

      await tapAt(tester, filled(AppStrings.approve));
      expect(find.text(AppStrings.approvePaymentMessage('Changli Futsal', 1400)), findsOneWidget);
      await tapAt(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text(AppStrings.approve)));
      expect(find.text(AppStrings.paymentApproved), findsOneWidget);

      final paid = fakes.subscriptions.periods.first;
      expect((paid.venueId, paid.kind, paid.amountNu, paid.paymentReference),
          ('venue-1', SubscriptionKind.paid, 1400, '123456'));
      expect(fakes.subscriptions.claims.single.status, ClaimStatus.approved);
      expect(find.text(AppStrings.withCount(AppStrings.toCheck, 1)), findsNothing);
    });

    testWidgets('a payment rejected says why, for the manager', (tester) async {
      final fakes = await openGrounds(tester, role: UserRole.admin, manager: 'tashi', claims: [claimOf()]);
      await openSettingsItem(tester, AppStrings.billing);
      await tapAt(tester, outlined(AppStrings.reject));
      await tapButton(tester, AppStrings.reject);
      expect(find.text(AppStrings.enterRejectReason), findsOneWidget);

      await enterField(tester, required(AppStrings.rejectReason), 'No transfer came in');
      await tapButton(tester, AppStrings.reject);
      expect(find.text(AppStrings.paymentRejected), findsOneWidget);
      final rejected = fakes.subscriptions.claims.single;
      expect((rejected.status, rejected.adminNote), (ClaimStatus.rejected, 'No transfer came in'));
    });

    testWidgets("what's owed, reminders to pay, and the last months' payments", (tester) async {
      final fakes = await openGrounds(tester, role: UserRole.admin, manager: 'tashi', daysLeft: -2);
      await openSettingsItem(tester, AppStrings.billing);

      expect(find.textContaining(AppStrings.toCollectLine(1500, 1, 0), findRichText: true), findsOneWidget);
      await tapAt(tester, outlined(AppStrings.remind));
      expect(find.text(AppStrings.reminded), findsOneWidget);
      expect(fakes.subscriptions.reminded, ['venue-1']);
      await tapAt(tester, outlined(AppStrings.remind));
      expect(find.text(AppStrings.remindedToday), findsOneWidget);

      await tapAt(tester, filled(AppStrings.recordPayment));
      await tapButton(tester, AppStrings.savePayment);
      await tapAt(tester, find.text(AppStrings.billingRecords));
      expect(find.text(AppStrings.lastSixMonths), findsOneWidget);
      // This month's bar (read out with the rest of the chart).
      expect(
          find.bySemanticsLabel(
              RegExp(RegExp.escape('${AppStrings.monthShort(BhutanTime.today())}: ${PriceUtils.nu(1500)}'))),
          findsOneWidget);
    });

    testWidgets("the ground's Subscription page shows the payment to check too", (tester) async {
      await openGrounds(tester, role: UserRole.admin, manager: 'tashi', claims: [claimOf()]);
      await openSettingsItem(tester, AppStrings.sportsVenues);
      await tapAt(tester, find.text('Changli Futsal'));
      await scrollAndTap(tester, find.text(AppStrings.subscription));
      expect(find.text(AppStrings.paymentToCheck), findsOneWidget);
      expect(filled(AppStrings.approve), findsOneWidget);
    });
  });

  group('notifications', () {
    testWidgets("an admin hears a manager says they've paid, and it opens the ground's Subscription page",
        (tester) async {
      await openGrounds(tester, role: UserRole.admin, manager: 'tashi', claims: [claimOf()], notices: [
        {
          'type': NotificationTypes.subscriptionClaim,
          'venue_id': 'venue-1',
          'venue_name': 'Changli Futsal',
          'amount_nu': 1500,
          'payment_method': BillingMethod.mbob,
          'reference': '123456',
        },
      ]);
      await tester.tap(find.byTooltip(AppStrings.notifications));
      await tester.pumpAndSettle();
      expect(find.text('Nu. 1,500 · mBoB transfer · Journal no. 123456 · Tap to check it.'), findsOneWidget);
      await tapAt(tester, find.text(AppStrings.saysPaid('Changli Futsal')));
      expect(find.widgetWithText(AppBar, AppStrings.subscription), findsOneWidget);
      expect(filled(AppStrings.approve), findsOneWidget);
    });

    test('the manager hears why a payment was not confirmed, and is reminded to pay', () {
      expect(
          AppStrings.notificationTitle(
              NotificationTypes.subscriptionClaimRejected, {'venue_name': 'Changli Futsal'}),
          'Payment not confirmed: Changli Futsal');
      expect(AppStrings.notificationBody(NotificationTypes.subscriptionClaimRejected, {'note': 'Wrong number'}),
          'Wrong number Please check it, then send it again.');
      expect(AppStrings.notificationTitle(NotificationTypes.subscriptionReminder, {'venue_name': 'Changli Futsal'}),
          'Reminder: pay for Changli Futsal');
    });
  });

  group('PaymentClaim', () {
    test('what to look at twice: not the fee; a journal number given before', () {
      final claim = claimOf(amountNu: 1400, reference: ' 12 3456 ');
      final period = SubscriptionPeriod(
        id: 'p',
        venueId: 'venue-1',
        kind: SubscriptionKind.paid,
        startsAt: DateTime(2026),
        endsAt: DateTime(2026, 2),
        amountNu: 1500,
        paymentMethod: BillingMethod.mbob,
        paymentReference: '123456',
        invoiceNumber: 'KH-2026-00001',
        createdAt: DateTime(2026),
      );
      final checks = claim.checks(feeNu: 1500, periods: [period], claims: [claim, claimOf(id: 'other')]);
      expect((checks.amountDiffers, checks.usedFor, checks.usedInClaim), (true, 'KH-2026-00001', true));
      final clean = claimOf(reference: '999').checks(feeNu: 1500, periods: [period]);
      expect((clean.amountDiffers, clean.usedFor, clean.usedInClaim), (false, null, false));
    });

    test('a rejection counts until the next month is paid', () {
      final rejected = claimOf(status: ClaimStatus.rejected, createdAt: DateTime(2026, 10, 1));
      expect(PaymentClaim.rejectedIn([rejected]), rejected);
      expect(PaymentClaim.rejectedIn([rejected], lastPaid: DateTime(2026, 10, 2)), isNull);
      expect(PaymentClaim.rejectedIn([claimOf(), rejected]), isNull); // sent again since
    });
  });

  group('BillingInsights', () {
    test("what's owed now, and each of the last 6 months", () {
      final now = DateTime.utc(2026, 10, 15, 6);
      final due = VenueSubscription(endsAt: now.add(const Duration(days: 3)), kind: SubscriptionKind.paid, feeNu: 1500);
      final ended = VenueSubscription(endsAt: now.subtract(const Duration(days: 2)), kind: SubscriptionKind.paid);
      final later = VenueSubscription(endsAt: now.add(const Duration(days: 20)), kind: SubscriptionKind.paid, feeNu: 2000);
      SubscriptionPeriod paidOn(DateTime at, int nu) => SubscriptionPeriod(
          id: '$at', venueId: 'v', kind: SubscriptionKind.paid, startsAt: at, endsAt: at.add(const Duration(days: 30)),
          amountNu: nu, paymentMethod: BillingMethod.cash, createdAt: at);
      final insights = BillingInsights.of([due, ended, later], [
        paidOn(DateTime.utc(2026, 10, 2), 1500),
        paidOn(DateTime.utc(2026, 10, 9), 2000),
        paidOn(DateTime.utc(2026, 8, 20), 1000),
        paidOn(DateTime.utc(2026, 1, 5), 900), // more than 6 months ago
      ], now: now);
      expect((insights.toCollectNu, insights.toCollectGrounds, insights.noFeeGrounds), (1500, 2, 1));
      expect(insights.months.map((m) => m.month.month), [5, 6, 7, 8, 9, 10]);
      expect(insights.months.map((m) => m.nu), [0, 0, 0, 1000, 0, 3500]);
    });
  });
}
