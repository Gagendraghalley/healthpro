import 'dart:math';

import '../../core/constants/app_constants.dart';
import '../../core/utils/bhutan_time.dart';

/// A ground's subscription (supabase/updates.sql, section 14), from its
/// venues row: players can find and book it until [endsAt], a Bhutan
/// midnight. Only admins change it; its manager reads it.
class VenueSubscription {
  final DateTime endsAt;
  final String kind; // a SubscriptionKind value: the latest period's
  final int? feeNu; // the ground's monthly fee; null until an admin sets one

  const VenueSubscription({required this.endsAt, required this.kind, this.feeNu});

  bool isEnded({DateTime? now}) => !endsAt.isAfter(now ?? DateTime.now());

  /// The last Bhutan day it covers.
  DateTime get lastDay => lastDayBefore(endsAt);

  /// Days from today (Bhutan) to [lastDay]: 0 on the last day, negative once it has ended.
  int daysLeft({DateTime? now}) => lastDay.difference(BhutanTime.today(now: now)).inDays;

  /// An admin may record the next month's payment: one month at a time, in
  /// the last [AppConstants.subscriptionNoticeDays] days or once it has
  /// ended (record_subscription_payment).
  bool canPayNextMonth({DateTime? now}) => !endsAt.isAfter(
      (now ?? DateTime.now()).add(const Duration(days: AppConstants.subscriptionNoticeDays)));

  /// The first day the next month can be recorded (while [canPayNextMonth] is false).
  DateTime get payableFrom =>
      BhutanTime.dayOf(endsAt.subtract(const Duration(days: AppConstants.subscriptionNoticeDays)));

  /// In its last days: the manager is reminded to pay for the next month.
  bool endsSoon({DateTime? now}) => !isEnded(now: now) && canPayNextMonth(now: now);

  /// An admin may take back free time not had yet (shorten_free_time): its
  /// free trial or free time after today. Months paid for stay.
  bool canShortenFreeTime({DateTime? now}) =>
      kind != SubscriptionKind.paid && lastDay.isAfter(BhutanTime.today(now: now));

  /// The earliest last day free time can be shortened to: today, or the last
  /// day paid for in [periods], whichever is later.
  static DateTime earliestLastDay(Iterable<SubscriptionPeriod> periods, {DateTime? now}) => periods
      .where((p) => p.kind == SubscriptionKind.paid)
      .map((p) => p.lastDay)
      .fold(BhutanTime.today(now: now), (earliest, paid) => paid.isAfter(earliest) ? paid : earliest);

  /// The next period of [months] and [days], as the database adds it: from
  /// where this one ends, or from now once it has ended.
  ({DateTime start, DateTime end}) next({int months = 0, int days = 0, DateTime? now}) {
    final at = now ?? DateTime.now();
    final start = endsAt.isAfter(at) ? endsAt : at;
    return (start: start, end: periodEnd(start, months: months, days: days));
  }

  /// [from] plus [months] and [days] in Bhutan time, rounded up to the next
  /// Bhutan midnight, as subscription_period_end does: 31 Jan plus a month
  /// ends after 28 Feb (or 29).
  static DateTime periodEnd(DateTime from, {int months = 0, int days = 0}) {
    final t = BhutanTime.of(from);
    final month = t.month + months;
    final lastOfMonth = DateTime.utc(t.year, month + 1, 0).day; // DateTime.utc rolls months over into years
    final moved = DateTime.utc(
            t.year, month, min(t.day, lastOfMonth), t.hour, t.minute, t.second, t.millisecond, t.microsecond)
        .add(Duration(days: days));
    final midnight = DateTime.utc(moved.year, moved.month, moved.day);
    return BhutanTime.at(moved == midnight ? midnight : midnight.add(const Duration(days: 1)), 0);
  }

  /// The Bhutan day a period ending at [end] (a Bhutan midnight) ends on.
  static DateTime lastDayBefore(DateTime end) => BhutanTime.dayOf(end.subtract(const Duration(seconds: 1)));
}

/// One period of a ground's subscription, for its billing history
/// (venue_subscription_periods): its free month, free time an admin gave,
/// or a month paid for.
class SubscriptionPeriod {
  final String id;
  final String venueId;
  final String kind; // a SubscriptionKind value
  final DateTime startsAt;
  final DateTime endsAt;
  final int? amountNu; // paid ones
  final String? paymentMethod; // a BillingMethod value; paid ones
  final String? paymentReference; // the mBoB / mPay journal number
  final String? note;
  final String? invoiceNumber; // paid ones: KH-2026-00001
  final DateTime? invoiceSentAt; // when it was last emailed to the manager; null: not yet
  final DateTime createdAt;

  const SubscriptionPeriod({
    required this.id,
    required this.venueId,
    required this.kind,
    required this.startsAt,
    required this.endsAt,
    this.amountNu,
    this.paymentMethod,
    this.paymentReference,
    this.note,
    this.invoiceNumber,
    this.invoiceSentAt,
    required this.createdAt,
  });

  factory SubscriptionPeriod.fromJson(Map<String, dynamic> json) => SubscriptionPeriod(
        id: json['id'] as String,
        venueId: json['venue_id'] as String,
        kind: json['kind'] as String,
        startsAt: DateTime.parse(json['starts_at'] as String),
        endsAt: DateTime.parse(json['ends_at'] as String),
        amountNu: json['amount_nu'] as int?,
        paymentMethod: json['payment_method'] as String?,
        paymentReference: json['payment_reference'] as String?,
        note: json['note'] as String?,
        invoiceNumber: json['invoice_number'] as String?,
        invoiceSentAt: switch (json['invoice_sent_at']) {
          final String sent => DateTime.parse(sent),
          _ => null,
        },
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  DateTime get firstDay => BhutanTime.dayOf(startsAt);
  DateTime get lastDay => VenueSubscription.lastDayBefore(endsAt);

  /// The Ngultrum [periods] took in, recorded in the Bhutan month of [now].
  static int receivedInMonth(Iterable<SubscriptionPeriod> periods, {DateTime? now}) {
    final today = BhutanTime.today(now: now);
    return periods.fold(0, (total, p) {
      final day = BhutanTime.dayOf(p.createdAt);
      return day.year == today.year && day.month == today.month ? total + (p.amountNu ?? 0) : total;
    });
  }
}

/// What admins set once for every ground (subscription_settings).
class SubscriptionSettings {
  final int? defaultFeeNu; // the monthly fee new grounds get
  final String? paymentInfo; // how managers pay Kuzu Help

  const SubscriptionSettings({this.defaultFeeNu, this.paymentInfo});

  factory SubscriptionSettings.fromJson(Map<String, dynamic> json) => SubscriptionSettings(
        defaultFeeNu: json['default_fee_nu'] as int?,
        paymentInfo: json['payment_info'] as String?,
      );
}

/// A manager's 'I've paid' for their ground's next month
/// (venue_payment_claims, supabase/updates.sql section 18), until an admin
/// approves it (the month is recorded) or rejects it (with [adminNote]).
class PaymentClaim {
  final String id;
  final String venueId;
  final int amountNu;
  final String paymentMethod; // a BillingMethod value
  final String? paymentReference; // the journal number
  final String? note;
  final String? proofPath; // the receipt's photo, in payment-proofs
  final String status; // a ClaimStatus value
  final String? adminNote; // why it was rejected
  final DateTime createdAt;
  final DateTime? decidedAt;

  const PaymentClaim({
    required this.id,
    required this.venueId,
    required this.amountNu,
    required this.paymentMethod,
    this.paymentReference,
    this.note,
    this.proofPath,
    this.status = ClaimStatus.pending,
    this.adminNote,
    required this.createdAt,
    this.decidedAt,
  });

  factory PaymentClaim.fromJson(Map<String, dynamic> json) => PaymentClaim(
        id: json['id'] as String,
        venueId: json['venue_id'] as String,
        amountNu: json['amount_nu'] as int,
        paymentMethod: json['payment_method'] as String,
        paymentReference: json['payment_reference'] as String?,
        note: json['note'] as String?,
        proofPath: json['proof_path'] as String?,
        status: json['status'] as String? ?? ClaimStatus.pending,
        adminNote: json['admin_note'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
        decidedAt: DateTime.tryParse(json['decided_at'] as String? ?? ''),
      );

  bool get isPending => status == ClaimStatus.pending;

  /// The ground's waiting claim in [claims] (latest first), if any.
  static PaymentClaim? waitingIn(Iterable<PaymentClaim> claims) => claims.where((c) => c.isPending).firstOrNull;

  /// The latest claim, if it was rejected and nothing was sent or paid
  /// since ([lastPaid]: when the latest month was recorded): what the
  /// manager has to put right.
  static PaymentClaim? rejectedIn(List<PaymentClaim> claims, {DateTime? lastPaid}) => switch (claims.firstOrNull) {
        final c? when c.status == ClaimStatus.rejected && (lastPaid == null || c.createdAt.isAfter(lastPaid)) => c,
        _ => null,
      };

  /// What an admin should look at twice before approving: the amount isn't
  /// the ground's fee ([feeNu]), or the journal number was given before, for
  /// a month recorded ([periods]: its invoice number, or '' without one) or
  /// another claim.
  ({bool amountDiffers, String? usedFor, bool usedInClaim}) checks({
    int? feeNu,
    Iterable<SubscriptionPeriod> periods = const [],
    Iterable<PaymentClaim> claims = const [],
  }) {
    String? key(String? reference) => switch (reference?.replaceAll(RegExp(r'\s+'), '').toUpperCase()) {
          final k? when k.isNotEmpty => k,
          _ => null,
        };
    final mine = key(paymentReference);
    final period = mine == null ? null : periods.where((p) => key(p.paymentReference) == mine).firstOrNull;
    return (
      amountDiffers: feeNu != null && amountNu != feeNu,
      usedFor: period == null ? null : (period.invoiceNumber ?? ''),
      usedInClaim: mine != null &&
          claims.any((c) => c.id != id && c.status != ClaimStatus.withdrawn && key(c.paymentReference) == mine),
    );
  }
}

/// Billing at a glance, for admins: what's owed now (grounds in their last
/// days, or ended) and what came in over the last months.
class BillingInsights {
  final int toCollectNu; // the fees of the grounds that can pay now
  final int toCollectGrounds;
  final int noFeeGrounds; // can pay now, but have no fee set
  final List<({DateTime month, int nu})> months; // oldest first; month: its first Bhutan day

  const BillingInsights({
    required this.toCollectNu,
    required this.toCollectGrounds,
    required this.noFeeGrounds,
    required this.months,
  });

  /// From every ground's [subscriptions] and the billing history
  /// ([periods]): the last [monthCount] Bhutan months, this one last.
  factory BillingInsights.of(
    Iterable<VenueSubscription> subscriptions,
    Iterable<SubscriptionPeriod> periods, {
    int monthCount = 6,
    DateTime? now,
  }) {
    final due = [for (final s in subscriptions) if (s.canPayNextMonth(now: now)) s];
    final today = BhutanTime.today(now: now);
    final months = [
      for (var i = monthCount - 1; i >= 0; i--) DateTime.utc(today.year, today.month - i),
    ];
    final totals = {for (final m in months) m: 0};
    for (final p in periods) {
      final amount = p.amountNu;
      if (amount == null) continue;
      final day = BhutanTime.dayOf(p.createdAt);
      final month = DateTime.utc(day.year, day.month);
      if (totals.containsKey(month)) totals[month] = totals[month]! + amount;
    }
    return BillingInsights(
      toCollectNu: due.fold(0, (total, s) => total + (s.feeNu ?? 0)),
      toCollectGrounds: due.length,
      noFeeGrounds: due.where((s) => s.feeNu == null).length,
      months: [for (final m in months) (month: m, nu: totals[m]!)],
    );
  }
}
