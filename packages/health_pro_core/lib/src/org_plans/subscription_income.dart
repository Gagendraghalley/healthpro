import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../payments/payment.dart';
import '../supabase/supabase_provider.dart';
import '../utils/bhutan_time.dart';
import '../utils/formatters.dart';
import '../utils/spreadsheet.dart';
import 'organisation_plans.dart';

/// Subscription income: what organisations paid Health Pro for their plans
/// (Admin -> Subscription income, 'revenue.view'; recording 'revenue.record').
/// The database splits each payment when it is recorded,
/// [SubscriptionSplit.innovatesPercent]% to Innovates and the rest to the
/// developer, and keeps the split on it. Nothing is changed or deleted: a
/// wrong payment is voided with a reason and stays, not counted. The app
/// takes no money: the team records what came in. Money here is in chetrum
/// (100 to the Ngultrum), so the shares add up exactly.
/// See supabase/migrations/20261210000003.

/// The two sides of the money.
abstract final class SubscriptionSplit {
  static const innovates = 'Innovates';
  static const developer = 'Developer';

  /// Innovates' percent; the developer has the rest. The database's
  /// (record_subscription_payment): a payment keeps the percent it was
  /// recorded with.
  static const innovatesPercent = 80;
  static const developerPercent = 100 - innovatesPercent;

  /// [chetrum] split as the database splits it: Innovates' share to the
  /// chetrum, the developer the rest.
  static ({int innovates, int developer}) of(int chetrum, {num percent = innovatesPercent}) {
    final share = (chetrum * percent / 100).round();
    return (innovates: share, developer: chetrum - share);
  }
}

final _exact = NumberFormat('#,##0.00', 'en_US');

/// [chetrum] (100 to the Ngultrum) as 'Nu. 1,500', or 'Nu. 1,200.80' when
/// it isn't whole Ngultrum.
String formatChetrum(int chetrum) => chetrum % 100 == 0 ? formatNu(chetrum ~/ 100) : 'Nu. ${_exact.format(chetrum / 100)}';

int _chetrum(Object? value) => switch (value) {
      num n => (n * 100).round(),
      String s => ((num.tryParse(s) ?? 0) * 100).round(),
      _ => 0,
    };

String? _text(Object? value) => value is String && value.trim().isNotEmpty ? value.trim() : null;

DateTime? _date(Object? value) => value is String ? DateTime.tryParse(value) : null;

extension PlanPeriodMonths on PlanPeriod {
  /// How many months one payment pays for; none for one time.
  int? get months => switch (this) {
        PlanPeriod.month => 1,
        PlanPeriod.quarter => 3,
        PlanPeriod.halfYear => 6,
        PlanPeriod.year => 12,
        PlanPeriod.once => null,
      };
}

/// The day a [period] from [start] runs out: the same date 1, 3, 6 or 12
/// months later, or the month's last day when it has no such date (31 Jan
/// -> 28 Feb), as the database works it out. None for one time.
DateTime? subscriptionEnd(DateTime start, PlanPeriod period) {
  final months = period.months;
  if (months == null) return null;
  final first = DateTime(start.year, start.month + months);
  final last = DateTime(first.year, first.month + 1, 0).day;
  return DateTime(first.year, first.month, math.min(start.day, last));
}

/// One payment an organisation made to Health Pro.
class SubscriptionPayment {
  final String id;

  /// 1, 2, 3... in the order recorded, without gaps.
  final int receiptNo;

  /// Null once the organisation is gone; [organisationName] stays.
  final String? organisationId;
  final String organisationName;
  final String? planId;

  /// The plan's name as it was; null for a deal of its own.
  final String? planName;
  final PlanPeriod period;
  final DateTime periodStart;

  /// The day it runs out; null for one time.
  final DateTime? periodEnd;

  /// In chetrum.
  final int amount;
  final num innovatesPercent;
  final int innovatesShare;
  final int developerShare;
  final DateTime paidOn;
  final PaymentMethod method;
  final String? reference;
  final String? note;
  final String? recordedByName;
  final DateTime recordedAt;
  final DateTime? voidedAt;
  final String? voidedByName;
  final String? voidReason;

  const SubscriptionPayment({
    required this.id,
    required this.receiptNo,
    required this.organisationName,
    required this.period,
    required this.periodStart,
    required this.amount,
    required this.innovatesShare,
    required this.developerShare,
    required this.paidOn,
    required this.recordedAt,
    this.organisationId,
    this.planId,
    this.planName,
    this.periodEnd,
    this.innovatesPercent = SubscriptionSplit.innovatesPercent,
    this.method = PaymentMethod.bank,
    this.reference,
    this.note,
    this.recordedByName,
    this.voidedAt,
    this.voidedByName,
    this.voidReason,
  });

  factory SubscriptionPayment.fromJson(Map<String, dynamic> json) => SubscriptionPayment(
        id: json['id'] as String,
        receiptNo: (json['receipt_no'] as num).toInt(),
        organisationId: json['organisation_id'] as String?,
        organisationName: json['organisation_name'] as String? ?? '',
        planId: json['plan_id'] as String?,
        planName: _text(json['plan_name']),
        period: PlanPeriod.of(json['billing_period'] as String?),
        periodStart: _date(json['period_start'])!,
        periodEnd: _date(json['period_end']),
        amount: _chetrum(json['amount']),
        innovatesPercent: switch (json['innovates_percent']) {
          num n => n,
          String s => num.tryParse(s) ?? SubscriptionSplit.innovatesPercent,
          _ => SubscriptionSplit.innovatesPercent,
        },
        innovatesShare: _chetrum(json['innovates_share']),
        developerShare: _chetrum(json['developer_share']),
        paidOn: _date(json['paid_on'])!,
        method: PaymentMethod.from(json['method'] as String? ?? 'other'),
        reference: _text(json['reference']),
        note: _text(json['note']),
        recordedByName: _text(json['recorded_by_name']),
        recordedAt: DateTime.parse(json['recorded_at'] as String),
        voidedAt: _date(json['voided_at']),
        voidedByName: _text(json['voided_by_name']),
        voidReason: _text(json['void_reason']),
      );

  bool get isVoided => voidedAt != null;

  /// 'HP-0007'.
  String get number => 'HP-${receiptNo.toString().padLeft(4, '0')}';

  /// Its organisation, or its name when the organisation is gone.
  String get organisationKey => organisationId ?? 'gone:$organisationName';

  /// 'Growth · Each month', or 'Each 6 months' for a deal of its own.
  String get planLabel => [if (planName != null) planName!, period.label].join(' · ');

  /// What it pays for: '31 Jan 2026 – 28 Feb 2026', or 'One time, from 1 Apr 2026'.
  String get coversLabel =>
      periodEnd == null ? 'One time, from ${formatDate(periodStart)}' : '${formatDate(periodStart)} – ${formatDate(periodEnd!)}';

  /// Innovates' percent as written: '80%'.
  String get innovatesPercentLabel =>
      '${innovatesPercent == innovatesPercent.roundToDouble() ? innovatesPercent.round() : innovatesPercent}%';

  String get developerPercentLabel {
    final p = 100 - innovatesPercent;
    return '${p == p.roundToDouble() ? p.round() : p}%';
  }
}

/// A payment as the team records it: whole Ngultrum.
class SubscriptionPaymentDraft {
  final String organisationId;
  final String? planId;
  final PlanPeriod period;
  final int amount;
  final DateTime paidOn;
  final DateTime periodStart;
  final PaymentMethod method;
  final String reference;
  final String note;

  /// The invoice it pays, if any.
  final String? invoiceId;

  const SubscriptionPaymentDraft({
    required this.organisationId,
    required this.period,
    required this.amount,
    required this.paidOn,
    required this.periodStart,
    this.planId,
    this.method = PaymentMethod.bank,
    this.reference = '',
    this.note = '',
    this.invoiceId,
  });

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Map<String, dynamic> toJson() => {
        'organisation_id': organisationId,
        'plan_id': planId,
        'billing_period': period.key,
        'amount': amount,
        'paid_on': _day(paidOn),
        'period_start': _day(periodStart),
        'method': method.value,
        'reference': reference.trim(),
        'note': note.trim(),
        if (invoiceId != null) 'invoice_id': invoiceId,
      };
}

/// An organisation a payment can be from.
class SubscriptionOrganisation {
  final String id;
  final String name;

  /// Its Service types key (gym, pool...), when it has one.
  final String? serviceType;

  const SubscriptionOrganisation({required this.id, required this.name, this.serviceType});

  factory SubscriptionOrganisation.fromJson(Map<String, dynamic> json) => SubscriptionOrganisation(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        serviceType: json['venue_type'] as String?,
      );
}

// ---- Reports -------------------------------------------------------------

/// The periods the reports cover, by the day each payment was made.
enum IncomeRange {
  month('Month', 'This month', 'this month'),
  year('Year', 'This year', 'this year'),
  last12('12M', 'Last 12 months', 'in the last 12 months'),
  all('All', 'All time', 'since the start');

  /// On the range picker.
  final String label;

  /// Over a report: 'This month'.
  final String title;

  /// After a count: '3 payments this month'.
  final String description;

  const IncomeRange(this.label, this.title, this.description);

  /// Its first day; null for all time.
  DateTime? from(DateTime today) => switch (this) {
        IncomeRange.month => DateTime(today.year, today.month),
        IncomeRange.year => DateTime(today.year),
        IncomeRange.last12 => DateTime(today.year, today.month - 11),
        IncomeRange.all => null,
      };

  /// [payments] paid in it (on or before [today]).
  Iterable<SubscriptionPayment> of(Iterable<SubscriptionPayment> payments, DateTime today) {
    final start = from(today);
    return payments.where((p) => (start == null || !p.paidOn.isBefore(start)) && !p.paidOn.isAfter(today));
  }
}

/// What a set of payments comes to, voided ones left out.
class IncomeTotals {
  final int count;
  final int voided;

  /// In chetrum.
  final int amount;
  final int innovates;
  final int developer;

  /// How many organisations paid.
  final int organisations;

  const IncomeTotals({
    this.count = 0,
    this.voided = 0,
    this.amount = 0,
    this.innovates = 0,
    this.developer = 0,
    this.organisations = 0,
  });

  factory IncomeTotals.of(Iterable<SubscriptionPayment> payments) {
    var count = 0, voided = 0, amount = 0, innovates = 0, developer = 0;
    final organisations = <String>{};
    for (final p in payments) {
      if (p.isVoided) {
        voided++;
        continue;
      }
      count++;
      amount += p.amount;
      innovates += p.innovatesShare;
      developer += p.developerShare;
      organisations.add(p.organisationKey);
    }
    return IncomeTotals(
      count: count,
      voided: voided,
      amount: amount,
      innovates: innovates,
      developer: developer,
      organisations: organisations.length,
    );
  }
}

/// Where an organisation's subscription stands today.
enum SubscriptionStanding {
  paidUp('Paid up'),
  endsSoon('Ends soon'),
  lapsed('Lapsed'),
  oneTime('Paid once'),
  never('Not paid yet');

  final String label;

  const SubscriptionStanding(this.label);
}

/// One organisation in the report: what it paid in the period, and where
/// its subscription stands today (from every payment it made).
class OrganisationIncome {
  final String key;
  final String name;

  /// The organisation is gone; its payments stay.
  final bool gone;
  final IncomeTotals totals;
  final DateTime? lastPaid;

  /// The day its latest paid period runs out.
  final DateTime? paidUntil;
  final SubscriptionStanding standing;

  const OrganisationIncome({
    required this.key,
    required this.name,
    required this.totals,
    required this.standing,
    this.gone = false,
    this.lastPaid,
    this.paidUntil,
  });
}

/// Every organisation ([organisations], and any gone with payments that
/// stay), with what it paid in [inRange] and where it stands today from
/// [all] its payments: paid up, ending within 14 days, lapsed, paid once, or
/// not paid yet. Those that paid most first, then by name.
List<OrganisationIncome> incomeByOrganisation({
  required Iterable<SubscriptionPayment> inRange,
  required Iterable<SubscriptionPayment> all,
  required List<SubscriptionOrganisation> organisations,
  required DateTime today,
}) {
  final names = <String, String>{for (final o in organisations) o.id: o.name};
  for (final p in all) {
    names.putIfAbsent(p.organisationKey, () => p.organisationName);
  }
  final counted = all.where((p) => !p.isVoided).toList();
  final rows = [
    for (final MapEntry(:key, value: name) in names.entries)
      _organisationIncome(key, name, inRange.where((p) => p.organisationKey == key),
          counted.where((p) => p.organisationKey == key), today),
  ];
  rows.sort((a, b) {
    final byAmount = b.totals.amount.compareTo(a.totals.amount);
    return byAmount != 0 ? byAmount : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return rows;
}

OrganisationIncome _organisationIncome(String key, String name, Iterable<SubscriptionPayment> inRange,
    Iterable<SubscriptionPayment> counted, DateTime today) {
  DateTime? lastPaid, paidUntil;
  var paid = false, once = false;
  for (final p in counted) {
    paid = true;
    if (lastPaid == null || p.paidOn.isAfter(lastPaid)) lastPaid = p.paidOn;
    if (p.periodEnd == null) {
      once = true;
    } else if (paidUntil == null || p.periodEnd!.isAfter(paidUntil)) {
      paidUntil = p.periodEnd;
    }
  }
  final standing = switch (paidUntil) {
    null => !paid ? SubscriptionStanding.never : (once ? SubscriptionStanding.oneTime : SubscriptionStanding.never),
    DateTime until when !until.isAfter(today) => SubscriptionStanding.lapsed,
    DateTime until when until.difference(today).inDays <= 14 => SubscriptionStanding.endsSoon,
    _ => SubscriptionStanding.paidUp,
  };
  return OrganisationIncome(
    key: key,
    name: name,
    gone: key.startsWith('gone:'),
    totals: IncomeTotals.of(inRange),
    lastPaid: lastPaid,
    paidUntil: paidUntil,
    standing: standing,
  );
}

/// One month in the report.
class MonthIncome {
  /// Its first day.
  final DateTime month;
  final IncomeTotals totals;

  const MonthIncome(this.month, this.totals);
}

/// [payments] by the month they were paid, newest first; only months with
/// a payment (voided ones count as voided).
List<MonthIncome> incomeByMonth(Iterable<SubscriptionPayment> payments) {
  final months = <DateTime, List<SubscriptionPayment>>{};
  for (final p in payments) {
    months.putIfAbsent(DateTime(p.paidOn.year, p.paidOn.month), () => []).add(p);
  }
  final keys = months.keys.toList()..sort((a, b) => b.compareTo(a));
  return [for (final m in keys) MonthIncome(m, IncomeTotals.of(months[m]!))];
}

/// What came in each of the [count] months up to [today]'s, oldest first,
/// in chetrum (0 for a month without any).
List<({DateTime month, int amount})> monthlyIncome(Iterable<SubscriptionPayment> payments, DateTime today, int count) {
  final byMonth = {for (final m in incomeByMonth(payments)) m.month: m.totals.amount};
  return [
    for (var i = count - 1; i >= 0; i--)
      (month: DateTime(today.year, today.month - i), amount: byMonth[DateTime(today.year, today.month - i)] ?? 0),
  ];
}

/// [payments] as an Excel sheet: every one, voided ones marked, with both
/// shares, for either side to check.
Spreadsheet incomeSheet(List<SubscriptionPayment> payments) => Spreadsheet(
      sheetName: 'Subscription income',
      headings: const [
        'No.',
        'Paid on',
        'Organisation',
        'Plan',
        'Paid',
        'Covers from',
        'Covers to',
        'Amount (Nu.)',
        'Innovates %',
        'Innovates (Nu.)',
        'Developer (Nu.)',
        'How',
        'Reference',
        'Note',
        'Recorded by',
        'Recorded at',
        'Status',
        'Voided by',
        'Why voided',
      ],
      rows: [
        for (final p in payments)
          [
            p.number,
            p.paidOn,
            p.organisationName,
            p.planName ?? '',
            p.period.label,
            p.periodStart,
            p.periodEnd,
            p.amount / 100,
            p.innovatesPercent,
            p.innovatesShare / 100,
            p.developerShare / 100,
            p.method.label,
            p.reference ?? '',
            p.note ?? '',
            p.recordedByName ?? '',
            BhutanTime.toBhutan(p.recordedAt),
            p.isVoided ? 'Voided' : 'Counted',
            p.voidedByName ?? '',
            p.voidReason ?? '',
          ],
      ],
    );

// ---- Reading and writing ------------------------------------------------

class SubscriptionIncomeRepository {
  final SupabaseClient _client;

  const SubscriptionIncomeRepository(this._client);

  /// Every payment, voided ones too, newest first ('revenue.view'). Read a
  /// thousand at a time, as the API hands them out.
  Future<List<SubscriptionPayment>> payments() async {
    const page = 1000;
    final all = <SubscriptionPayment>[];
    for (var from = 0;; from += page) {
      final rows = await _client
          .from('subscription_payments')
          .select()
          .order('paid_on', ascending: false)
          .order('receipt_no', ascending: false)
          .range(from, from + page - 1);
      all.addAll(rows.map(SubscriptionPayment.fromJson));
      if (rows.length < page) return all;
    }
  }

  /// The organisations a payment can be from, by name.
  Future<List<SubscriptionOrganisation>> organisations() async {
    final rows = await _client.rpc('subscription_organisations') as List;
    return [for (final r in rows) SubscriptionOrganisation.fromJson(r as Map<String, dynamic>)];
  }

  /// Records a payment; returns its id ('revenue.record').
  Future<String> record(SubscriptionPaymentDraft draft) async =>
      await _client.rpc('record_subscription_payment', params: {'details': draft.toJson()}) as String;

  /// Voids a wrong payment, saying why ('revenue.record').
  Future<void> voidPayment(String id, String reason) =>
      _client.rpc('void_subscription_payment', params: {'payment_id': id, 'reason': reason.trim()});
}

final subscriptionIncomeRepositoryProvider =
    Provider<SubscriptionIncomeRepository>((ref) => SubscriptionIncomeRepository(ref.watch(supabaseProvider)));

/// Every subscription payment, newest first.
final subscriptionPaymentsProvider =
    FutureProvider<List<SubscriptionPayment>>((ref) => ref.watch(subscriptionIncomeRepositoryProvider).payments());

/// The organisations a payment can be from.
final subscriptionOrganisationsProvider = FutureProvider<List<SubscriptionOrganisation>>(
    (ref) => ref.watch(subscriptionIncomeRepositoryProvider).organisations());
