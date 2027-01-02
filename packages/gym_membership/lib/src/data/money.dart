import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'gym_models.dart';
import 'gym_repository.dart';
import 'receipts.dart' show receiptNumber;

// ─── Offers and discounts (20261118000010_gym_discounts.sql) ───────────────

enum OfferKind {
  percent('percent'),
  amount('amount');

  const OfferKind(this.value);
  final String value;

  static OfferKind from(String? value) => value == 'amount' ? amount : percent;
}

/// One of a gym's offers: so much off a package, as a percentage or an
/// amount ('Student', 10% off).
class GymOffer {
  final String id;
  final String venueId;
  final String name;
  final OfferKind kind;
  final int value;
  final bool isActive;

  const GymOffer({
    required this.id,
    required this.venueId,
    required this.name,
    required this.kind,
    required this.value,
    this.isActive = true,
  });

  /// '10% off', 'Nu. 500 off'.
  String get label => kind == OfferKind.percent ? '$value% off' : '${formatNu(value)} off';

  /// What a package of [fullPrice] costs with it; never below nothing.
  int priceFrom(int fullPrice) {
    final price = kind == OfferKind.percent ? (fullPrice * (100 - value) / 100).round() : fullPrice - value;
    return price < 0 ? 0 : price;
  }

  factory GymOffer.fromJson(Map<String, dynamic> json) => GymOffer(
        id: json['id'] as String,
        venueId: json['venue_id'] as String,
        name: json['name'] as String,
        kind: OfferKind.from(json['kind'] as String?),
        value: (json['value'] as num).toInt(),
        isActive: json['is_active'] as bool? ?? true,
      );
}

/// The discount sent with a sale (gym_add_membership's), or null for none:
/// the [offer] picked and the [reason] typed.
Map<String, dynamic>? discountJson({GymOffer? offer, String? reason}) {
  final why = reason?.trim();
  if (offer == null && (why == null || why.isEmpty)) return null;
  return {if (offer != null) 'offer_id': offer.id, if (why != null && why.isNotEmpty) 'reason': why};
}

/// Bhutan's month of a moment.
DateTime _monthOf(DateTime moment) {
  final d = BhutanTime.toBhutan(moment);
  return DateTime(d.year, d.month);
}

/// Packages of [subs] sold for less than their full price in [month],
/// latest first.
List<GymSubscription> discountedIn(Iterable<GymSubscription> subs, DateTime month) {
  final found = subs
      .where((s) => s.discount > 0 && s.activatedAt != null && _monthOf(s.activatedAt!) == DateTime(month.year, month.month))
      .toList();
  return found..sort((a, b) => b.activatedAt!.compareTo(a.activatedAt!));
}

/// How many discounts, how much in all, and how many with neither an offer
/// nor a reason.
({int count, int total, int unexplained}) discountTotals(Iterable<GymSubscription> discounted) => (
      count: discounted.length,
      total: discounted.fold(0, (sum, s) => sum + s.discount),
      unexplained: discounted.where((s) => s.offerName == null && (s.discountReason ?? '').trim().isEmpty).length,
    );

/// A discount's why: 'Student: College ID seen', 'Referred by Sonam', or
/// 'No reason given'.
String discountWhy(GymSubscription s) {
  final parts = [s.offerName, s.discountReason].where((p) => p != null && p.trim().isNotEmpty).join(': ');
  return parts.isEmpty ? 'No reason given' : parts;
}

// ─── Expenses (20261118000011_gym_expenses.sql) ─────────────────────────────

/// The two kinds of spending: direct, for running the service itself (its
/// trainers, equipment and supplies), and indirect, for keeping the business
/// going whoever comes in (rent, bills, advertising, depreciation).
enum ExpenseKind {
  direct('Direct expenses', 'Direct'),
  indirect('Indirect expenses', 'Indirect');

  const ExpenseKind(this.label, this.short);
  final String label;
  final String short;
}

enum ExpenseCategory {
  rent('rent', 'Rent'),
  salaries('salaries', 'Salaries'),
  equipment('equipment', 'Equipment'),
  maintenance('maintenance', 'Repairs & maintenance'),
  utilities('utilities', 'Electricity, water & internet'),
  supplies('supplies', 'Supplies'),
  marketing('marketing', 'Marketing'),
  bankCharges('bank_charges', 'Bank charges'),
  fees('fees', 'Fees & subscriptions'),
  other('other', 'Other'),

  /// What the stock sold, used and lost cost (20261231000011), never typed in.
  goods('goods', 'Cost of goods sold & used'),

  /// Worked out from the assets' rates (20261231000009), never typed in.
  depreciation('depreciation', 'Depreciation');

  const ExpenseCategory(this.value, this.label);
  final String value;
  final String label;

  static ExpenseCategory from(String? value) => values.firstWhere((c) => c.value == value, orElse: () => other);

  /// What an expense typed in can be for.
  static final typed = [for (final c in values) if (c != depreciation && c != goods) c];

  ExpenseKind get kind => switch (this) {
        salaries || equipment || maintenance || supplies || goods => ExpenseKind.direct,
        rent || utilities || marketing || bankCharges || fees || other || depreciation => ExpenseKind.indirect,
      };
}

/// Where an expense came from when it wasn't typed in Expenses
/// (gym_expenses.source, 20261228000001).
enum ExpenseSource {
  payroll('payroll', 'From Payroll', 'This salary was paid in Office → Payroll: undo the payment there to change it.'),
  maintenance('maintenance', 'From Assets', null),
  asset('asset', 'From Assets', null),
  bank('bank', 'From the bank book', 'This came from the bank book: change or remove the entry there.'),
  healthPro('health_pro', 'Health Pro plan',
      'This is what was paid to Health Pro for the plan: it goes only if Health Pro voids the payment.'),
  purchase('purchase', 'From Purchases', 'This is a supplier\'s invoice: change it in Office → Purchases.'),
  stock('stock', 'From Stock', 'This was bought for stock: undo it on the item in Sales → Stock or Office → Supplies stock.'),
  goods('goods', 'From Stock',
      'What the stock sold at the counter, used or lost cost to buy. It is counted here when it goes, not when it was bought. No money leaves the bank for it.'),
  depreciation('depreciation', 'From Assets',
      'Worked out from each asset\'s depreciation: change the % a year in Office → Asset register. No money leaves the bank for it.');

  const ExpenseSource(this.value, this.label, this.keptBy);
  final String value;
  final String label;

  /// Why it can't be changed here (it is kept in step where it came from);
  /// null when it can.
  final String? keptBy;

  static ExpenseSource? from(String? value) => values.where((s) => s.value == value).firstOrNull;
}

String? _joined(List<String> parts) => parts.isEmpty ? null : parts.join(' · ');

/// What one asset lost in value in a month (gym_depreciation).
class AssetDepreciation {
  final DateTime month;
  final String asset;
  final int quantity;
  final double rate;
  final int amount;

  /// Lost or written off that month: the amount is all that was left of it.
  final bool gone;

  const AssetDepreciation(
      {required this.month, required this.asset, this.quantity = 1, required this.rate, required this.amount, this.gone = false});

  factory AssetDepreciation.fromJson(Map<String, dynamic> json) => AssetDepreciation(
        month: BhutanTime.parseDate(json['month'] as String),
        asset: json['asset'] as String,
        quantity: (json['quantity'] as num).toInt(),
        rate: (json['rate'] as num).toDouble(),
        amount: (json['amount'] as num).toInt(),
        gone: json['gone'] as bool? ?? false,
      );
}

/// What of one stock item a month sold, used or lost, and what it cost (gym_stock_costs).
class StockCost {
  final DateTime month;
  final String item;

  /// 'sold', 'used', 'lost' (damaged, or missing when counted), 'discount'.
  final String kind;
  final int quantity;
  final int amount;

  const StockCost({required this.month, required this.item, required this.kind, required this.quantity, required this.amount});

  factory StockCost.fromJson(Map<String, dynamic> json) => StockCost(
        month: BhutanTime.parseDate(json['month'] as String),
        item: json['item'] as String,
        kind: json['kind'] as String,
        quantity: (json['quantity'] as num).toInt(),
        amount: (json['amount'] as num).toInt(),
      );

  /// '4 × Water sold'.
  String get text => switch (kind) {
        'discount' => 'Discount on $item',
        // Nothing left the shelf: what those sold before really cost, or more counted than the book had.
        _ when quantity == 0 => '$item: cost put right',
        'lost' when quantity < 0 => '${-quantity} × $item found when counted',
        _ => '$quantity × $item $kind',
      };
}

/// [typed] with the assets' [depreciation]: one line a month, on its last day
/// (today in this month), and the purchases of those assets ([bought])
/// marked as spread over it. A supplier's invoice may be spread only in part
/// ([purchases]: how much of each): it shows as two lines, the part that
/// counts now and the part spread. What the stock that went cost ([goods]) is
/// one line a month the same way. The latest first.
List<GymExpense> withDepreciation(
    String venueId, List<GymExpense> typed, List<AssetDepreciation> depreciation, Set<String> bought, DateTime today,
    {Map<String, int> purchases = const {}, List<StockCost> goods = const []}) {
  final months = <DateTime, List<AssetDepreciation>>{};
  for (final d in depreciation) {
    (months[d.month] ??= []).add(d);
  }
  final sold = <DateTime, List<StockCost>>{};
  for (final g in goods) {
    (sold[g.month] ??= []).add(g);
  }
  DateTime lastDay(DateTime m) => m.year == today.year && m.month == today.month ? today : DateTime(m.year, m.month + 1, 0);
  final lines = [
    for (final MapEntry(key: m, value: stock) in sold.entries)
      GymExpense(
        id: 'goods-${m.year}-${m.month}',
        venueId: venueId,
        spentOn: lastDay(m),
        category: ExpenseCategory.goods,
        amount: stock.fold(0, (sum, g) => sum + g.amount),
        method: PaymentMethod.other,
        note: stock.length == 1 ? stock.single.text : '${stock.length} items',
        source: ExpenseSource.goods,
        goods: stock,
      ),
    for (final MapEntry(key: m, value: assets) in months.entries)
      GymExpense(
        id: 'depreciation-${m.year}-${m.month}',
        venueId: venueId,
        spentOn: lastDay(m),
        category: ExpenseCategory.depreciation,
        amount: assets.fold(0, (sum, a) => sum + a.amount),
        method: PaymentMethod.other,
        note: assets.length == 1 ? assets.single.asset : '${assets.length} assets',
        source: ExpenseSource.depreciation,
        assets: assets,
      ),
  ];
  List<GymExpense> parts(GymExpense e) {
    final part = bought.contains(e.id) ? e.amount : purchases[e.id] ?? 0;
    if (part <= 0) return [e];
    return [if (part < e.amount) e.copyWith(amount: e.amount - part), e.copyWith(amount: math.min(part, e.amount), spread: true)];
  }

  final all = [...lines, for (final e in typed) ...parts(e)].indexed.toList()
    ..sort((a, b) => switch (b.$2.spentOn.compareTo(a.$2.spentOn)) { 0 => a.$1.compareTo(b.$1), final c => c });
  return [for (final (_, e) in all) e];
}

/// What the gym spent: on what, when, how much, how and to whom.
class GymExpense {
  final String id;
  final String venueId;
  final DateTime spentOn;
  final ExpenseCategory category;
  final int amount;
  final PaymentMethod method;
  final String? paidTo;
  final String? note;

  /// Null: typed in Expenses.
  final ExpenseSource? source;

  /// Its voucher's number, 1, 2, 3... per branch.
  final int? voucherNo;

  /// On credit: the day it is to be paid by, and when and how it was paid.
  final DateTime? dueOn;
  final DateTime? creditPaidAt;
  final PaymentMethod? creditPaidMethod;
  final String? creditPaidReference;

  /// On credit: the bank account chosen to pay it from; null for the expenses' own.
  final String? creditAccountId;

  /// One part of a split payment: the others have the same one.
  final String? splitId;

  /// The purchase of stock, or of an asset with a depreciation rate: its cost
  /// is counted as it is sold or used, or month by month as depreciation, so
  /// not here as well.
  final bool spread;

  /// Depreciation: each asset's part of it.
  final List<AssetDepreciation> assets;

  /// Cost of goods: each item's part of it.
  final List<StockCost> goods;

  const GymExpense({
    required this.id,
    required this.venueId,
    required this.spentOn,
    required this.category,
    required this.amount,
    this.method = PaymentMethod.cash,
    this.paidTo,
    this.note,
    this.source,
    this.voucherNo,
    this.dueOn,
    this.creditPaidAt,
    this.creditPaidMethod,
    this.creditPaidReference,
    this.creditAccountId,
    this.splitId,
    this.spread = false,
    this.assets = const [],
    this.goods = const [],
  });

  GymExpense copyWith({int? amount, bool? spread}) => GymExpense(
        id: id, venueId: venueId, spentOn: spentOn, category: category, amount: amount ?? this.amount, method: method, paidTo: paidTo, note: note,
        source: source, voucherNo: voucherNo, dueOn: dueOn, creditPaidAt: creditPaidAt, creditPaidMethod: creditPaidMethod,
        creditPaidReference: creditPaidReference, creditAccountId: creditAccountId, splitId: splitId, spread: spread ?? this.spread, assets: assets, goods: goods,
      );

  /// Depreciation and the cost of goods move no money: no voucher, and not paid with anything.
  bool get isMoney => category != ExpenseCategory.depreciation && category != ExpenseCategory.goods;

  /// On credit and not paid yet: a payable.
  bool get isOwed => method == PaymentMethod.credit && creditPaidAt == null;

  /// How it was paid, in a list: 'Cash', 'Credit · due 15 Jan', 'Credit · paid'.
  String get methodText => !isMoney ? 'No money out' : method != PaymentMethod.credit ? method.label : 'Credit · ${isOwed ? creditDueText(dueOn) : 'paid'}';

  /// Changed only where it came from (Payroll, the bank book, Health Pro).
  bool get locked => source?.keptBy != null;

  ExpenseDetails get details =>
      ExpenseDetails(spentOn: spentOn, category: category, amount: amount, method: method, paidTo: paidTo, note: note);

  factory GymExpense.fromJson(Map<String, dynamic> json) => GymExpense(
        id: json['id'] as String,
        venueId: json['venue_id'] as String,
        spentOn: BhutanTime.parseDate(json['spent_on'] as String),
        category: ExpenseCategory.from(json['category'] as String?),
        // Goods sent back after they were paid for: what the supplier gave back is off.
        amount: (json['amount'] as num).toInt() - (json['returned'] as num? ?? 0).toInt(),
        method: PaymentMethod.from(json['method'] as String? ?? 'cash'),
        paidTo: json['paid_to'] as String?,
        note: _joined([
          if (json['note'] != null) json['note'] as String,
          if ((json['returned'] as num? ?? 0) > 0) '${formatNu(json['returned'] as num)} refunded for goods sent back',
        ]),
        source: ExpenseSource.from(json['source'] as String?),
        voucherNo: (json['voucher_no'] as num?)?.toInt(),
        dueOn: json['due_on'] == null ? null : BhutanTime.parseDate(json['due_on'] as String),
        creditPaidAt: json['credit_paid_at'] == null ? null : DateTime.parse(json['credit_paid_at'] as String),
        creditPaidMethod: json['credit_paid_method'] == null ? null : PaymentMethod.from(json['credit_paid_method'] as String),
        creditPaidReference: json['credit_paid_reference'] as String?,
        creditAccountId: json['credit_account_id'] as String?,
        splitId: json['split_id'] as String?,
      );
}

/// What the owner types about an expense (gym_save_expense's details).
class ExpenseDetails {
  final DateTime spentOn;
  final ExpenseCategory category;
  final int amount;
  final PaymentMethod method;
  final String? paidTo;
  final String? note;

  /// On credit, or split: how much by each method, and by when the rest.
  final CreditTerms? credit;

  const ExpenseDetails({
    required this.spentOn,
    required this.category,
    required this.amount,
    this.method = PaymentMethod.cash,
    this.paidTo,
    this.note,
    this.credit,
  });

  static String? _clean(String? v) => v == null || v.trim().isEmpty ? null : v.trim();

  Map<String, dynamic> toJson() => {
        'spent_on': '${spentOn.year.toString().padLeft(4, '0')}-${spentOn.month.toString().padLeft(2, '0')}-'
            '${spentOn.day.toString().padLeft(2, '0')}',
        'category': category.value,
        'amount': amount,
        'method': CreditTerms.wireMethod(method, credit),
        if (credit != null) 'credit': credit!.toJson(),
        'paid_to': _clean(paidTo),
        'note': _clean(note),
      };
}

// ─── Profit ─────────────────────────────────────────────────────────────────

/// One month's money: payments in, expenses out, and what's left.
class MonthMoney {
  final DateTime month;
  final int income;
  final int expenses;

  /// The GST in [income] less what was claimed back on purchases ([GstMonth]):
  /// the tax office's, not profit.
  final int gst;

  const MonthMoney({required this.month, required this.income, required this.expenses, this.gst = 0});

  /// What of [income] is the organisation's own.
  int get earned => income - gst;
  int get profit => earned - expenses;
}

/// A month's GST at a branch (gym_gst): [charged] in its counter sales
/// and membership fees, and [claimed] back on its purchases.
class GstMonth {
  final DateTime month;
  final int charged;
  final int claimed;

  const GstMonth({required this.month, required this.charged, this.claimed = 0});

  factory GstMonth.fromJson(Map<String, dynamic> json) => GstMonth(
      month: BhutanTime.parseDate(json['month'] as String), charged: (json['charged'] as num).toInt(), claimed: (json['claimed'] as num).toInt());

  int get net => charged - claimed;
}

/// The [months] months to [today]'s, oldest first: payments in (refunds
/// left out) and expenses out (depreciation in; what was bought to be spread
/// over it left out), with each month's [gst] out of the profit.
List<MonthMoney> moneyByMonth(Iterable<Payment> payments, Iterable<GymExpense> expenses, DateTime today,
    {int months = 12, Iterable<GstMonth> gst = const []}) {
  final tax = {for (final g in gst) g.month: g.net};
  final first = DateTime(today.year, today.month - months + 1);
  final income = <DateTime, int>{};
  final spent = <DateTime, int>{};
  for (final p in payments) {
    if (p.status == 'refunded') continue;
    final m = _monthOf(p.createdAt);
    income[m] = (income[m] ?? 0) + p.amount;
  }
  for (final e in expenses) {
    if (e.spread) continue;
    final m = DateTime(e.spentOn.year, e.spentOn.month);
    spent[m] = (spent[m] ?? 0) + e.amount;
  }
  return [
    for (var i = 0; i < months; i++)
      () {
        final m = DateTime(first.year, first.month + i);
        return MonthMoney(month: m, income: income[m] ?? 0, expenses: spent[m] ?? 0, gst: tax[m] ?? 0);
      }(),
  ];
}

/// The payments behind [month]'s Payments in (as [moneyByMonth] counts them:
/// refunds left out), the latest first.
List<Payment> paymentsIn(Iterable<Payment> payments, DateTime month) =>
    [for (final p in payments) if (p.status != 'refunded' && _monthOf(p.createdAt) == month) p]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

/// [expenses] in [month] that count in its profit, by category, the largest first.
List<(ExpenseCategory, int)> spentByCategory(Iterable<GymExpense> expenses, DateTime month) {
  final totals = <ExpenseCategory, int>{};
  for (final e in expenses) {
    if (!e.spread && e.spentOn.year == month.year && e.spentOn.month == month.month) totals[e.category] = (totals[e.category] ?? 0) + e.amount;
  }
  return [for (final t in totals.entries) (t.key, t.value)]..sort((a, b) => b.$2.compareTo(a.$2));
}

/// The part of [spent] ([spentByCategory]) that is [kind], and its total.
(List<(ExpenseCategory, int)>, int) spentOfKind(List<(ExpenseCategory, int)> spent, ExpenseKind kind) {
  final part = [for (final s in spent) if (s.$1.kind == kind) s];
  return (part, part.fold(0, (sum, s) => sum + s.$2));
}

/// Expenses for Excel: every one in [expenses], with its month's totals as
/// they are.
Spreadsheet expensesSheet(Iterable<GymExpense> expenses) => Spreadsheet(
      sheetName: 'Expenses',
      headings: const ['Date', 'For', 'Direct or indirect', 'Amount (Nu.)', 'Paid with', 'Paid to', 'Note', 'Voucher', 'From'],
      rows: [
        for (final e in expenses) [
            e.spentOn, e.category.label, e.spread ? 'Counted later' : e.category.kind.short, e.amount, e.methodText, e.paidTo, e.note,
            e.voucherNo == null ? null : receiptNumber(e.voucherNo!), e.source?.label ?? 'Typed in',
          ],
      ],
    );

/// [e]'s voucher from [place], to print and sign: a payment voucher, or a
/// payable voucher while it is owed.
PrintedReceipt expenseVoucher(String place, GymExpense e) => PrintedReceipt(
      place: place,
      title: e.isOwed ? 'Payable voucher' : 'Payment voucher',
      numberLabel: 'Voucher No.',
      number: e.voucherNo == null ? '-' : receiptNumber(e.voucherNo!),
      at: e.creditPaidAt ?? bhutanMidnightUtc(e.spentOn),
      withTime: e.creditPaidAt != null,
      details: [
        (e.isOwed ? 'Owed to' : 'Paid to', e.paidTo ?? '-'),
        ('For', e.category.label),
        if (e.creditPaidAt != null) ('Bought on', formatDate(e.spentOn)),
        if (e.note != null) ('Note', e.note!),
      ],
      totalLabel: 'Amount',
      total: e.amount,
      payment: [
        if (e.isOwed)
          ('To be paid by', e.dueOn == null ? '-' : formatDate(e.dueOn!))
        else
          ('Paid with', (e.creditPaidMethod ?? e.method).label),
        if (e.creditPaidReference != null) ('Reference', e.creditPaidReference!),
      ],
      note: e.isOwed ? 'On credit: not paid yet' : null,
      footer: voucherSignature,
    );

/// Under a voucher: room for who took the money to sign.
const voucherSignature = 'Received by: ____________________';

// ─── The payments book ──────────────────────────────────────────────────────

/// How the organisation keeps Payments & income when Sales & counter is on:
/// memberships and counter sales in one book, or each on its own
/// (gym_income_settings.book, 20261229000001; the owner chooses).
enum IncomeBook {
  together('together', 'Together', [gymModuleKey, counterModuleKey]),
  memberships('memberships', 'Memberships', [gymModuleKey]),
  counter('counter', 'Counter sales', [counterModuleKey]);

  const IncomeBook(this.value, this.label, this.modules);
  final String value;
  final String label;

  /// The payments' module_key in it.
  final List<String> modules;

  static IncomeBook from(String? value) => values.firstWhere((b) => b.value == value, orElse: () => together);
}

// ─── Reading and saving ─────────────────────────────────────────────────────

final gymMoneyRepositoryProvider = Provider<GymMoneyRepository>((ref) => GymMoneyRepository(ref.watch(supabaseProvider)));

/// A gym's offers, those still offered first.
final gymOffersProvider = FutureProvider.family<List<GymOffer>, String>(
  (ref, venueId) => ref.watch(gymMoneyRepositoryProvider).offers(venueId),
);

/// A gym's expenses over the last 12 months, latest first. Read afresh each
/// time it is shown: Office adds lines too (payroll, bank book, assets and
/// their depreciation).
final gymExpensesProvider = FutureProvider.autoDispose.family<List<GymExpense>, String>(
  (ref, venueId) async {
    final today = BhutanTime.today();
    final since = DateTime(today.year, today.month - 11, 1);
    final repo = ref.watch(gymMoneyRepositoryProvider);
    final typed = await repo.expenses(venueId, since: since);
    final (depreciation, bought, purchases) = await repo.depreciation(venueId, since: since);
    final (goods, stocked) = await repo.stockCosts(venueId, since: since);
    return withDepreciation(venueId, typed, depreciation, {...bought, ...stocked}, today, purchases: purchases, goods: goods);
  },
);

/// The GST in a branch's counter sales and membership fees over the last 12 months, by month.
final gymGstProvider = FutureProvider.autoDispose.family<List<GstMonth>, String>((ref, venueId) {
  final today = BhutanTime.today();
  return ref.watch(gymMoneyRepositoryProvider).gst(venueId, since: DateTime(today.year, today.month - 11, 1));
});

/// The payments book a branch's organisation keeps (Together until the owner
/// chooses).
final gymIncomeBookProvider = FutureProvider.family<IncomeBook, String>(
  (ref, venueId) => ref.watch(gymMoneyRepositoryProvider).incomeBook(venueId),
);

class GymMoneyRepository {
  GymMoneyRepository(this._client);
  final SupabaseClient _client;

  Future<IncomeBook> incomeBook(String venueId) async =>
      IncomeBook.from(await _client.rpc('gym_income_book', params: {'venue_id': venueId}) as String?);

  /// The owner keeps [book] for the whole organisation.
  Future<void> setIncomeBook(String venueId, IncomeBook book) =>
      _client.rpc('gym_set_income_book', params: {'venue_id': venueId, 'book': book.value});

  /// The organisation's offers, made at any of its branches.
  Future<List<GymOffer>> offers(String venueId) async {
    final ids = await _client.rpc('organisation_branches', params: {'venue': venueId}) as List?;
    final rows = await _client
        .from('gym_offers')
        .select()
        .inFilter('venue_id', ids == null || ids.isEmpty ? [venueId] : ids)
        .order('is_active', ascending: false)
        .order('name', ascending: true);
    return rows.map(GymOffer.fromJson).toList();
  }

  /// A new offer ([offerId] null) or changes to one; its id.
  Future<String> saveOffer(String venueId,
      {String? offerId, required String name, required OfferKind kind, required int value, bool isActive = true}) async {
    final id = await _client.rpc('gym_save_offer', params: {
      'venue_id': venueId,
      'offer_id': offerId,
      'name': name.trim(),
      'kind': kind.value,
      'value': value,
      'is_active': isActive,
    });
    return id as String;
  }

  Future<List<GymExpense>> expenses(String venueId, {required DateTime since}) async {
    final from = '${since.year.toString().padLeft(4, '0')}-${since.month.toString().padLeft(2, '0')}-${since.day.toString().padLeft(2, '0')}';
    final rows = await everyRow((first, last) => _client
        .from('gym_expenses')
        .select()
        .eq('venue_id', venueId)
        .gte('spent_on', from)
        .order('spent_on', ascending: false)
        .order('created_at', ascending: false)
        .order('id')
        .range(first, last));
    return rows.map(GymExpense.fromJson).toList();
  }

  /// What the branch's assets lost in value each month from [since], and the
  /// expenses that are those assets' purchases; of suppliers' invoices, how
  /// much of each.
  Future<(List<AssetDepreciation>, Set<String>, Map<String, int>)> depreciation(String venueId, {required DateTime since}) async {
    final json = await _client.rpc('gym_depreciation', params: {
      'venue_id': venueId,
      'since': '${since.year.toString().padLeft(4, '0')}-${since.month.toString().padLeft(2, '0')}-01',
    }) as Map<String, dynamic>;
    return (
      [for (final m in json['months'] as List) AssetDepreciation.fromJson(m as Map<String, dynamic>)],
      {for (final id in json['bought'] as List) id as String},
      {for (final p in json['purchases'] as List? ?? const []) p['id'] as String: (p['amount'] as num).toInt()},
    );
  }

  /// What the branch's stock that was sold, used or lost cost each month from
  /// [since], and the expenses that are stock bought without an order.
  Future<(List<StockCost>, Set<String>)> stockCosts(String venueId, {required DateTime since}) async {
    final json = await _client.rpc('gym_stock_costs', params: {
      'venue_id': venueId,
      'since': '${since.year.toString().padLeft(4, '0')}-${since.month.toString().padLeft(2, '0')}-01',
    }) as Map<String, dynamic>;
    return (
      [for (final m in json['months'] as List) StockCost.fromJson(m as Map<String, dynamic>)],
      {for (final id in json['bought'] as List) id as String},
    );
  }

  /// The GST charged at the counter and in fees, and claimed back on purchases each month
  /// from [since] (20270101000005_gst_reports.sql).
  Future<List<GstMonth>> gst(String venueId, {required DateTime since}) async {
    final json = await _client.rpc('gym_gst', params: {'venue_id': venueId, 'since': BhutanTime.formatIsoDate(since)});
    return [for (final m in json as List) GstMonth.fromJson(m as Map<String, dynamic>)];
  }

  /// A new expense ([expenseId] null) or changes to one; its id.
  Future<String> saveExpense(String venueId, ExpenseDetails details, {String? expenseId}) async {
    final id = await _client.rpc('gym_save_expense', params: {'venue_id': venueId, 'expense_id': expenseId, 'details': details.toJson()});
    return id as String;
  }

  Future<void> deleteExpense(String expenseId) => _client.rpc('gym_delete_expense', params: {'expense_id': expenseId});
}
