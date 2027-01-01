import 'package:health_pro_core/health_pro_core.dart';

/// How long a GST tax period is: a month, or a quarter for those the tax
/// office lets; a year to look back.
enum GstSpan {
  month('Month', 1),
  quarter('Quarter', 3),
  year('Year', 12);

  const GstSpan(this.label, this.months);
  final String label;
  final int months;
}

/// GST in Bhutan began that day: no period before it.
final gstBegan = DateTime(2026);

/// A tax period: whole months, from its [from] day.
class GstPeriod {
  final GstSpan span;
  final DateTime from;

  const GstPeriod._(this.span, this.from);

  /// The one [day] is in.
  factory GstPeriod.of(GstSpan span, DateTime day) => GstPeriod._(span, DateTime(day.year, (day.month - 1) ~/ span.months * span.months + 1));

  DateTime get to => DateTime(from.year, from.month + span.months, 0);
  GstPeriod get before => GstPeriod._(span, DateTime(from.year, from.month - span.months));
  GstPeriod get after => GstPeriod._(span, DateTime(from.year, from.month + span.months));

  /// The last day to file its return and pay: 30 days after it ends (GST Act
  /// of Bhutan 2020, section 38). A year is no tax period.
  DateTime? get fileBy => span == GstSpan.year ? null : DateTime(to.year, to.month, to.day + 30);

  String get label => switch (span) {
        GstSpan.month => formatMonth(from),
        GstSpan.quarter => '${formatMonth(from).split(' ').first.substring(0, 3)} to ${formatMonth(to).split(' ').first.substring(0, 3)} ${from.year}',
        GstSpan.year => '${from.year}',
      };

  String get fromIso => BhutanTime.formatIsoDate(from);
  String get toIso => BhutanTime.formatIsoDate(to);

  @override
  bool operator ==(Object other) => other is GstPeriod && other.span == span && other.from == from;

  @override
  int get hashCode => Object.hash(span, from);
}

int _int(Object? v) => (v as num? ?? 0).toInt();

/// A month's counter sales, or its [membership] fees, at a branch, at one
/// [rate] (0: no GST was charged).
class GstSales {
  final DateTime month;
  final String branch;
  final bool membership;
  final int rate;
  final int count;

  /// What was sold with GST, before it, and what without: after discounts.
  final int taxable;
  final int untaxed;
  final int gst;

  const GstSales(
      {required this.month,
      required this.branch,
      this.membership = false,
      required this.rate,
      required this.count,
      required this.taxable,
      required this.untaxed,
      required this.gst});

  factory GstSales.fromJson(Map<String, dynamic> j) => GstSales(
      month: BhutanTime.parseDate(j['month'] as String),
      branch: j['branch'] as String,
      membership: j['kind'] == 'membership',
      rate: _int(j['rate']),
      count: _int(j['count']),
      taxable: _int(j['taxable']),
      untaxed: _int(j['untaxed']),
      gst: _int(j['gst']));
}

/// A supplier's tax invoice: the GST paid on it, and what of it is claimed.
class GstPurchase {
  final String id;
  final String branchId;
  final String branch;
  final DateTime onDay;
  final String supplier;
  final String supplierTpn;
  final String invoiceNo;

  /// Before GST.
  final int amount;
  final int gst;
  final int claim;
  final String? note;

  const GstPurchase(
      {required this.id,
      required this.branchId,
      required this.branch,
      required this.onDay,
      required this.supplier,
      required this.supplierTpn,
      required this.invoiceNo,
      required this.amount,
      required this.gst,
      required this.claim,
      this.note});

  factory GstPurchase.fromJson(Map<String, dynamic> j) => GstPurchase(
      id: j['id'] as String,
      branchId: j['branch_id'] as String,
      branch: j['branch'] as String,
      onDay: BhutanTime.parseDate(j['on_day'] as String),
      supplier: j['supplier'] as String,
      supplierTpn: j['supplier_tpn'] as String,
      invoiceNo: j['invoice_no'] as String,
      amount: _int(j['amount']),
      gst: _int(j['gst']),
      claim: _int(j['claim']),
      note: j['note'] as String?);
}

/// GST paid over to the tax office ([paid] below 0: it came back).
typedef GstPaid = ({DateTime onDay, String details, int paid});

/// The organisation's GST to pay over a period, as Accounts has it.
class GstAccount {
  final int opening;
  final int charged;
  final int claimed;
  final int paid;
  final int closing;
  final List<GstPaid> lines;

  const GstAccount(
      {required this.opening, required this.charged, required this.claimed, required this.paid, required this.closing, this.lines = const []});

  factory GstAccount.fromJson(Map<String, dynamic> j) => GstAccount(
          opening: _int(j['opening']),
          charged: _int(j['charged']),
          claimed: _int(j['claimed']),
          paid: _int(j['paid']),
          closing: _int(j['closing']),
          lines: [
            for (final l in j['lines'] as List)
              (onDay: BhutanTime.parseDate((l as Map)['on_day'] as String), details: l['details'] as String, paid: _int(l['paid'])),
          ]);
}

/// A month at a branch, its rates together.
typedef GstMonthLine = ({DateTime month, String branch, int count, int taxable, int untaxed, int gst, int claimed});

/// What a GST return needs (sales_gst_report), of the branches the person
/// manages sales at.
class GstReport {
  final String? tpn;
  final bool registered;
  final String organisation;

  /// How many branches it covers, of how many.
  final int branches;
  final int allBranches;
  final List<GstSales> sales;
  final List<GstPurchase> purchases;

  /// Whether new membership fees have GST in them.
  final bool memberships;

  /// Some branches' membership fees are left out: the person can't see their income.
  final bool feesHidden;

  /// Null without the right to the accounts.
  final GstAccount? account;

  const GstReport(
      {this.tpn,
      this.registered = false,
      required this.organisation,
      this.branches = 1,
      this.allBranches = 1,
      this.sales = const [],
      this.purchases = const [],
      this.memberships = false,
      this.feesHidden = false,
      this.account});

  factory GstReport.fromJson(Map<String, dynamic> j) => GstReport(
      tpn: j['tpn'] as String?,
      registered: j['registered'] as bool? ?? false,
      organisation: j['organisation'] as String? ?? '',
      branches: _int(j['branches']),
      allBranches: _int(j['all_branches']),
      sales: [for (final s in j['sales'] as List) GstSales.fromJson(Map<String, dynamic>.from(s as Map))],
      purchases: [for (final p in j['purchases'] as List) GstPurchase.fromJson(Map<String, dynamic>.from(p as Map))],
      memberships: j['memberships'] as bool? ?? false,
      feesHidden: j['fees_hidden'] as bool? ?? false,
      account: j['account'] == null ? null : GstAccount.fromJson(Map<String, dynamic>.from(j['account'] as Map)));

  int _sum(int Function(GstSales) of) => sales.fold(0, (n, s) => n + of(s));
  int get count => _sum((s) => s.count);
  int get taxable => _sum((s) => s.taxable);
  int get untaxed => _sum((s) => s.untaxed);
  int get charged => _sum((s) => s.gst);

  /// Membership fees, before GST; those without any; and the GST in them.
  int get fees => _sum((s) => s.membership ? s.taxable + s.untaxed : 0);
  int get feesUntaxed => _sum((s) => s.membership ? s.untaxed : 0);
  int get feesGst => _sum((s) => s.membership ? s.gst : 0);
  int get claimed => purchases.fold(0, (n, p) => n + p.claim);

  /// To pay for the period; below 0, to carry forward or ask back.
  int get net => charged - claimed;

  /// The rates GST was charged at, each with its sales and GST, the highest first.
  List<({int rate, int taxable, int gst})> get byRate {
    final rates = {for (final s in sales) if (s.rate > 0) s.rate}.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final r in rates)
        (
          rate: r,
          taxable: sales.where((s) => s.rate == r).fold(0, (n, s) => n + s.taxable),
          gst: sales.where((s) => s.rate == r).fold(0, (n, s) => n + s.gst),
        ),
    ];
  }

  bool get manyBranches => {...sales.map((s) => s.branch), ...purchases.map((p) => p.branch)}.length > 1;

  /// By month, then branch.
  List<GstMonthLine> get months {
    final keys = {
      for (final s in sales) (s.month, s.branch),
      for (final p in purchases) (DateTime(p.onDay.year, p.onDay.month), p.branch),
    }.toList()
      ..sort((a, b) => a.$1 == b.$1 ? a.$2.toLowerCase().compareTo(b.$2.toLowerCase()) : a.$1.compareTo(b.$1));
    return [
      for (final (month, branch) in keys)
        () {
          final of = [for (final s in sales) if (s.month == month && s.branch == branch) s];
          int sum(int Function(GstSales) f) => of.fold(0, (n, s) => n + f(s));
          return (
            month: month,
            branch: branch,
            count: sum((s) => s.count),
            taxable: sum((s) => s.taxable),
            untaxed: sum((s) => s.untaxed),
            gst: sum((s) => s.gst),
            claimed: purchases
                .where((p) => p.branch == branch && p.onDay.year == month.year && p.onDay.month == month.month)
                .fold(0, (n, p) => n + p.claim),
          );
        }(),
    ];
  }
}

/// What raising every counter price by GST would do (sales_gst_prices).
class GstPrices {
  final int rate;

  /// When it was last done.
  final DateTime? raisedAt;

  /// How many items are marked No GST, and left alone.
  final int exempt;
  final List<({String name, String branch, int price, int newPrice})> items;

  const GstPrices({required this.rate, this.raisedAt, this.exempt = 0, this.items = const []});

  factory GstPrices.fromJson(Map<String, dynamic> j) => GstPrices(
          rate: _int(j['rate']),
          raisedAt: j['raised_at'] == null ? null : DateTime.parse(j['raised_at'] as String),
          exempt: _int(j['exempt']),
          items: [
            for (final i in j['items'] as List)
              (name: (i as Map)['name'] as String, branch: i['branch'] as String, price: _int(i['price']), newPrice: _int(i['new_price'])),
          ]);
}

/// A receipt as a GST return counts it (sales_gst_lines): a counter sale's, or
/// a [membership] payment's.
class GstReceipt {
  /// The sale, or the membership payment.
  final String id;
  final bool membership;
  final String branchId;
  final String branch;
  final DateTime onDay;
  final int? receiptNo;
  final String? customer;
  final int rate;
  final int taxable;
  final int untaxed;
  final int gst;
  final bool voided;

  const GstReceipt(
      {required this.id,
      this.membership = false,
      required this.branchId,
      required this.branch,
      required this.onDay,
      this.receiptNo,
      this.customer,
      required this.rate,
      required this.taxable,
      required this.untaxed,
      required this.gst,
      this.voided = false});

  factory GstReceipt.fromJson(Map<String, dynamic> j) => GstReceipt(
      id: j['ref_id'] as String,
      membership: j['kind'] == 'membership',
      branchId: j['branch_id'] as String,
      branch: j['branch'] as String,
      onDay: BhutanTime.parseDate(j['on_day'] as String),
      receiptNo: (j['receipt_no'] as num?)?.toInt(),
      customer: j['customer'] as String?,
      rate: _int(j['rate']),
      taxable: _int(j['taxable']),
      untaxed: _int(j['untaxed']),
      gst: _int(j['gst']),
      voided: j['voided'] as bool? ?? false);

  int get total => taxable + untaxed + gst;
}
