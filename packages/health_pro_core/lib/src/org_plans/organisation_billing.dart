import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../supabase/supabase_provider.dart';
import '../utils/bhutan_time.dart';
import '../utils/every_row.dart';
import '../utils/formatters.dart';
import 'organisation_plans.dart';
import 'subscription_income.dart';

/// Organisation billing: the plan each organisation is on, where it stands,
/// and the invoices the Health Pro team sends (Admin -> Plans & invoices,
/// 'revenue.view'; changes 'revenue.record'). An organisation chooses its
/// plan when it registers its first place, or later on its Plan & billing
/// page while it has none; after that the team sets it. Its owners and the
/// team are told (bell, push, and the owners by email) before it runs out.
/// Money is in chetrum, as in [SubscriptionPayment].
/// See supabase/migrations/20261211000001.

int? _chetrumOrNull(Object? value) => switch (value) {
      num n => (n * 100).round(),
      String s when num.tryParse(s) != null => (num.parse(s) * 100).round(),
      _ => null,
    };

String? _text(Object? value) => value is String && value.trim().isNotEmpty ? value.trim() : null;

DateTime? _date(Object? value) => value is String ? DateTime.tryParse(value) : null;

String _day(DateTime d) => BhutanTime.formatIsoDate(d);

/// Where an organisation's plan stands today (organisation_plan_standing).
enum PlanStanding {
  noPlan('no_plan', 'No plan'),
  free('free', 'Free'),
  notPaid('not_paid', 'Not paid yet'),
  paidUp('paid_up', 'Paid up'),
  endsSoon('ends_soon', 'Ends soon'),
  lapsed('lapsed', 'Lapsed'),
  paidOnce('paid_once', 'Paid once');

  final String key;
  final String label;

  const PlanStanding(this.key, this.label);

  static PlanStanding of(String? key) => values.firstWhere((s) => s.key == key, orElse: () => noPlan);

  /// Needs the team's eye: running out, run out, or never paid.
  bool get needsAttention => this == endsSoon || this == lapsed || this == notPaid;
}

/// The plan an organisation is on, with where it stands.
class OrganisationPlanState {
  final String organisationId;
  final String organisationName;

  /// The plan (Admin -> Organisation plans); null for a deal of its own, or none.
  final String? planId;

  /// Its name as it was; null for a deal of its own or none.
  final String? planName;

  /// How often it pays; null: no plan yet.
  final PlanPeriod? period;

  /// Chetrum each [period]: 0 free, null "to agree".
  final int? price;
  final DateTime? startedOn;

  /// Free time at the start, if any.
  final DateTime? freeUntil;

  /// The day it runs out: the latest end of what it paid for, or its free time.
  final DateTime? paidUntil;
  final PlanStanding standing;

  const OrganisationPlanState({
    required this.organisationId,
    required this.organisationName,
    this.planId,
    this.planName,
    this.period,
    this.price,
    this.startedOn,
    this.freeUntil,
    this.paidUntil,
    this.standing = PlanStanding.noPlan,
  });

  factory OrganisationPlanState.fromJson(Map<String, dynamic> json, {String idKey = 'organisation_id', String nameKey = 'organisation_name'}) =>
      OrganisationPlanState(
        organisationId: json[idKey] as String,
        organisationName: json[nameKey] as String? ?? '',
        planId: json['plan_id'] as String?,
        planName: _text(json['plan_name']),
        period: json['plan_period'] == null ? null : PlanPeriod.of(json['plan_period'] as String?),
        price: _chetrumOrNull(json['plan_price']),
        startedOn: _date(json['plan_started_on']),
        freeUntil: _date(json['plan_free_until']),
        paidUntil: _date(json['paid_until']),
        standing: PlanStanding.of(json['standing'] as String?),
      );

  bool get hasPlan => period != null;

  /// 'Growth', 'A plan of its own', or 'No plan yet'.
  String get planTitle => !hasPlan ? 'No plan yet' : (planName ?? 'A plan of its own');

  /// 'Nu. 1,500 each month', 'Free', 'Price to agree'; empty with no plan.
  String get priceLabel => !hasPlan ? '' : planPriceLabel(price, period!);
}

/// 'Nu. 1,500 each month', 'Nu. 5,000 one time', 'Free', or 'Price to agree'.
String planPriceLabel(int? chetrum, PlanPeriod period) {
  if (chetrum == null) return 'Price to agree';
  if (chetrum == 0) return 'Free';
  final each = switch (period) {
    PlanPeriod.month => 'each month',
    PlanPeriod.quarter => 'each 3 months',
    PlanPeriod.halfYear => 'each 6 months',
    PlanPeriod.year => 'each year',
    PlanPeriod.once => 'one time',
  };
  return '${formatChetrum(chetrum)} $each';
}

/// One organisation in Admin -> Plans & invoices.
class OrganisationBilling extends OrganisationPlanState {
  /// Its Service types key, when it has one.
  final String? serviceType;

  /// Its owners' names, or null with none.
  final String? owners;

  /// Who an invoice goes to unless changed: its first owner, their email, a phone.
  final String? ownerName;
  final String? ownerEmail;
  final String? phone;
  final int openInvoices;

  /// Chetrum still owed on open invoices.
  final int openAmount;

  const OrganisationBilling({
    required super.organisationId,
    required super.organisationName,
    super.planId,
    super.planName,
    super.period,
    super.price,
    super.startedOn,
    super.freeUntil,
    super.paidUntil,
    super.standing,
    this.serviceType,
    this.owners,
    this.ownerName,
    this.ownerEmail,
    this.phone,
    this.openInvoices = 0,
    this.openAmount = 0,
  });

  factory OrganisationBilling.fromJson(Map<String, dynamic> json) {
    final s = OrganisationPlanState.fromJson(json, idKey: 'id', nameKey: 'name');
    return OrganisationBilling(
      organisationId: s.organisationId,
      organisationName: s.organisationName,
      planId: s.planId,
      planName: s.planName,
      period: s.period,
      price: s.price,
      startedOn: s.startedOn,
      freeUntil: s.freeUntil,
      paidUntil: s.paidUntil,
      standing: s.standing,
      serviceType: json['venue_type'] as String?,
      owners: _text(json['owners']),
      ownerName: _text(json['owner_name']),
      ownerEmail: _text(json['owner_email']),
      phone: _text(json['phone']),
      openInvoices: (json['open_invoices'] as num?)?.toInt() ?? 0,
      openAmount: _chetrumOrNull(json['open_amount']) ?? 0,
    );
  }
}

/// Where an invoice is.
enum InvoiceStatus {
  open('Open'),
  overdue('Overdue'),
  paid('Paid'),
  voided('Voided');

  final String label;

  const InvoiceStatus(this.label);
}

/// An invoice Health Pro made for an organisation's plan.
class SubscriptionInvoice {
  final String id;

  /// 1, 2, 3... in the order made, without gaps.
  final int invoiceNo;

  /// Null once the organisation is gone; [organisationName] stays.
  final String? organisationId;
  final String organisationName;
  final String? billToName;
  final String? billToEmail;
  final String? billToPhone;
  final String? planId;

  /// The plan's name as it was; null for a deal of its own.
  final String? planName;
  final PlanPeriod period;
  final DateTime periodStart;

  /// The day it runs out; null for one time.
  final DateTime? periodEnd;

  /// In chetrum.
  final int amount;
  final DateTime issuedOn;
  final DateTime dueOn;
  final String? note;

  /// The payment that paid it, when paid.
  final String? paymentId;
  final DateTime? paidAt;

  /// That payment's number and day (the owner's view).
  final int? receiptNo;
  final DateTime? paidOn;

  /// Sent to the owners: the last time, and how many times.
  final DateTime? sentAt;
  final int sentCount;
  final String? createdByName;
  final DateTime? createdAt;
  final DateTime? voidedAt;
  final String? voidedByName;
  final String? voidReason;

  const SubscriptionInvoice({
    required this.id,
    required this.invoiceNo,
    required this.organisationName,
    required this.period,
    required this.periodStart,
    required this.amount,
    required this.issuedOn,
    required this.dueOn,
    this.organisationId,
    this.billToName,
    this.billToEmail,
    this.billToPhone,
    this.planId,
    this.planName,
    this.periodEnd,
    this.note,
    this.paymentId,
    this.paidAt,
    this.receiptNo,
    this.paidOn,
    this.sentAt,
    this.sentCount = 0,
    this.createdByName,
    this.createdAt,
    this.voidedAt,
    this.voidedByName,
    this.voidReason,
  });

  factory SubscriptionInvoice.fromJson(Map<String, dynamic> json) => SubscriptionInvoice(
        id: json['id'] as String,
        invoiceNo: (json['invoice_no'] as num).toInt(),
        organisationId: json['organisation_id'] as String?,
        organisationName: json['organisation_name'] as String? ?? '',
        billToName: _text(json['bill_to_name']),
        billToEmail: _text(json['bill_to_email']),
        billToPhone: _text(json['bill_to_phone']),
        planId: json['plan_id'] as String?,
        planName: _text(json['plan_name']),
        period: PlanPeriod.of(json['billing_period'] as String?),
        periodStart: _date(json['period_start'])!,
        periodEnd: _date(json['period_end']),
        amount: _chetrumOrNull(json['amount']) ?? 0,
        issuedOn: _date(json['issued_on'])!,
        dueOn: _date(json['due_on'])!,
        note: _text(json['note']),
        paymentId: json['payment_id'] as String?,
        paidAt: _date(json['paid_at']),
        receiptNo: (json['receipt_no'] as num?)?.toInt(),
        paidOn: _date(json['paid_on']),
        sentAt: _date(json['sent_at']),
        sentCount: (json['sent_count'] as num?)?.toInt() ?? 0,
        createdByName: _text(json['created_by_name']),
        createdAt: _date(json['created_at']),
        voidedAt: _date(json['voided_at']),
        voidedByName: _text(json['voided_by_name']),
        voidReason: _text(json['void_reason']),
      );

  /// 'INV-0007'.
  String get number => 'INV-${invoiceNo.toString().padLeft(4, '0')}';

  bool get isVoided => voidedAt != null;
  bool get isPaid => paymentId != null;
  bool get isOpen => !isVoided && !isPaid;

  /// Open, overdue (past its day on [today]), paid or voided.
  InvoiceStatus statusOn(DateTime today) => isVoided
      ? InvoiceStatus.voided
      : isPaid
          ? InvoiceStatus.paid
          : (dueOn.isBefore(today) ? InvoiceStatus.overdue : InvoiceStatus.open);

  /// 'Growth plan', or 'Health Pro plan' for a deal of its own.
  String get description => planName == null ? 'Health Pro plan' : '$planName plan';

  /// '25 Dec 2026 – 25 Jan 2027', or 'One time, from 25 Dec 2026'.
  String get coversLabel =>
      periodEnd == null ? 'One time, from ${formatDate(periodStart)}' : '${formatDate(periodStart)} – ${formatDate(periodEnd!)}';

  /// 'HP-0004' when paid and its payment's number is known.
  String? get receiptNumber => receiptNo == null ? null : 'HP-${receiptNo!.toString().padLeft(4, '0')}';
}

/// An invoice as the team makes it: whole Ngultrum.
class InvoiceDraft {
  final String organisationId;
  final String? planId;
  final PlanPeriod period;
  final DateTime periodStart;
  final int amount;
  final DateTime issuedOn;
  final DateTime dueOn;
  final String billToName;
  final String billToEmail;
  final String billToPhone;
  final String note;

  /// Send it to the owners as soon as it's made.
  final bool send;

  const InvoiceDraft({
    required this.organisationId,
    required this.period,
    required this.periodStart,
    required this.amount,
    required this.issuedOn,
    required this.dueOn,
    this.planId,
    this.billToName = '',
    this.billToEmail = '',
    this.billToPhone = '',
    this.note = '',
    this.send = false,
  });

  Map<String, dynamic> toJson() => {
        'organisation_id': organisationId,
        'plan_id': planId,
        'billing_period': period.key,
        'period_start': _day(periodStart),
        'amount': amount,
        'issued_on': _day(issuedOn),
        'due_on': _day(dueOn),
        'bill_to_name': billToName.trim(),
        'bill_to_email': billToEmail.trim(),
        'bill_to_phone': billToPhone.trim(),
        'note': note.trim(),
        'send': send,
      };
}

/// The plan the team sets for an organisation: a plan (or a deal of its
/// own), how often, its price in whole Ngultrum (null "to agree"), from
/// when, and free until when.
class OrganisationPlanChoice {
  final String? planId;
  final PlanPeriod period;
  final int? price;
  final DateTime startedOn;
  final DateTime? freeUntil;

  const OrganisationPlanChoice({
    required this.period,
    required this.startedOn,
    this.planId,
    this.price,
    this.freeUntil,
  });

  Map<String, dynamic> toJson() => {
        'plan_id': planId,
        'billing_period': period.key,
        'price': price,
        'started_on': _day(startedOn),
        'free_until': freeUntil == null ? null : _day(freeUntil!),
      };
}

/// Who Health Pro is on an invoice, and how to pay (billing_settings).
class BillingSettings {
  final String issuerName;
  final String? issuerAddress;
  final String? issuerEmail;
  final String? issuerPhone;

  /// Its taxpayer number (TPN).
  final String? taxNumber;
  final String? howToPay;
  final String? invoiceNote;

  /// An invoice is due this many days after it's made.
  final int daysToPay;

  const BillingSettings({
    this.issuerName = 'Health Pro',
    this.issuerAddress,
    this.issuerEmail,
    this.issuerPhone,
    this.taxNumber,
    this.howToPay,
    this.invoiceNote,
    this.daysToPay = 7,
  });

  factory BillingSettings.fromJson(Map<String, dynamic>? json) => json == null
      ? const BillingSettings()
      : BillingSettings(
          issuerName: _text(json['issuer_name']) ?? 'Health Pro',
          issuerAddress: _text(json['issuer_address']),
          issuerEmail: _text(json['issuer_email']),
          issuerPhone: _text(json['issuer_phone']),
          taxNumber: _text(json['tax_number']),
          howToPay: _text(json['how_to_pay']),
          invoiceNote: _text(json['invoice_note']),
          daysToPay: (json['days_to_pay'] as num?)?.toInt() ?? 7,
        );

  Map<String, dynamic> toJson() => {
        'issuer_name': issuerName.trim(),
        'issuer_address': issuerAddress?.trim() ?? '',
        'issuer_email': issuerEmail?.trim() ?? '',
        'issuer_phone': issuerPhone?.trim() ?? '',
        'tax_number': taxNumber?.trim() ?? '',
        'how_to_pay': howToPay?.trim() ?? '',
        'invoice_note': invoiceNote?.trim() ?? '',
        'days_to_pay': daysToPay,
      };
}

/// An organisation's plan as its owners see it (Plan & billing): the plan,
/// its invoices, and how to pay.
class MyOrganisationPlan {
  final OrganisationPlanState plan;
  final List<SubscriptionInvoice> invoices;
  final BillingSettings billing;

  const MyOrganisationPlan({required this.plan, this.invoices = const [], this.billing = const BillingSettings()});

  factory MyOrganisationPlan.fromJson(Map<String, dynamic> json) => MyOrganisationPlan(
        plan: OrganisationPlanState.fromJson(json),
        invoices: [for (final i in (json['invoices'] as List?) ?? const []) SubscriptionInvoice.fromJson(i as Map<String, dynamic>)],
        billing: BillingSettings.fromJson(json['billing'] as Map<String, dynamic>?),
      );
}

/// Where a new invoice for [org] starts: where it is paid until, unless that
/// was over a month before [today] or there is none; then [today].
DateTime invoiceStart(OrganisationPlanState org, DateTime today) {
  final until = org.paidUntil;
  if (until == null || today.difference(until).inDays > 31) return today;
  return until;
}

// ---- Reading and writing ------------------------------------------------

class OrganisationBillingRepository {
  final SupabaseClient _client;

  const OrganisationBillingRepository(this._client);

  /// Every organisation with its plan and where it stands ('revenue.view').
  Future<List<OrganisationBilling>> organisations() async {
    final rows = await _client.rpc('organisation_billing') as List;
    return [for (final r in rows) OrganisationBilling.fromJson(r as Map<String, dynamic>)];
  }

  /// Every invoice, voided ones too, newest first ('revenue.view').
  Future<List<SubscriptionInvoice>> invoices() async {
    final rows = await everyRow((from, to) => _client.from('subscription_invoices').select().order('invoice_no', ascending: false).range(from, to));
    return rows.map(SubscriptionInvoice.fromJson).toList();
  }

  Future<BillingSettings> settings() async {
    final row = await _client.from('billing_settings').select().maybeSingle();
    return BillingSettings.fromJson(row);
  }

  Future<void> saveSettings(BillingSettings settings) =>
      _client.rpc('save_billing_settings', params: {'details': settings.toJson()});

  /// Sets [organisationId]'s plan ('revenue.record'); its owners are told.
  Future<void> setPlan(String organisationId, OrganisationPlanChoice draft) =>
      _client.rpc('set_organisation_plan', params: {'organisation_id': organisationId, 'details': draft.toJson()});

  /// Puts [organisationId] on [planId] from today, at its price ('revenue.record').
  Future<void> putOnPlan(String organisationId, String planId) =>
      _client.rpc('set_organisation_plan', params: {'organisation_id': organisationId, 'details': {'plan_id': planId}});

  /// Takes [organisationId] off its plan ('revenue.record').
  Future<void> endPlan(String organisationId) =>
      _client.rpc('set_organisation_plan', params: {'organisation_id': organisationId, 'details': {'none': true}});

  /// Makes an invoice; returns its id ('revenue.record').
  Future<String> createInvoice(InvoiceDraft draft) async =>
      await _client.rpc('create_subscription_invoice', params: {'details': draft.toJson()}) as String;

  /// Sends an open invoice to its organisation's owners: how many were told
  /// in the app, and how many emails went.
  Future<({int told, int emailed})> sendInvoice(String id) async {
    final r = await _client.rpc('send_subscription_invoice', params: {'invoice_id': id}) as Map<String, dynamic>;
    return (told: (r['told'] as num?)?.toInt() ?? 0, emailed: (r['emailed'] as num?)?.toInt() ?? 0);
  }

  Future<void> voidInvoice(String id, String reason) =>
      _client.rpc('void_subscription_invoice', params: {'invoice_id': id, 'reason': reason.trim()});

  /// [venueId]'s organisation's plan, as its owners see it.
  Future<MyOrganisationPlan> planOfVenue(String venueId) async =>
      MyOrganisationPlan.fromJson(await _client.rpc('organisation_plan_of_venue', params: {'venue_id': venueId}) as Map<String, dynamic>);

  /// An owner of [venueId] chooses its organisation's plan, while it has none.
  Future<void> choosePlan(String venueId, String planId) =>
      _client.rpc('choose_organisation_plan', params: {'venue_id': venueId, 'plan_id': planId});
}

final organisationBillingRepositoryProvider =
    Provider<OrganisationBillingRepository>((ref) => OrganisationBillingRepository(ref.watch(supabaseProvider)));

/// Every organisation with its plan.
final organisationBillingProvider =
    FutureProvider<List<OrganisationBilling>>((ref) => ref.watch(organisationBillingRepositoryProvider).organisations());

/// Every invoice, newest first.
final subscriptionInvoicesProvider =
    FutureProvider<List<SubscriptionInvoice>>((ref) => ref.watch(organisationBillingRepositoryProvider).invoices());

/// Who Health Pro is on an invoice, and how to pay.
final billingSettingsProvider =
    FutureProvider<BillingSettings>((ref) => ref.watch(organisationBillingRepositoryProvider).settings());

/// A venue's organisation's plan, as its owners see it.
final venuePlanProvider = FutureProvider.family<MyOrganisationPlan, String>(
    (ref, venueId) => ref.watch(organisationBillingRepositoryProvider).planOfVenue(venueId));
