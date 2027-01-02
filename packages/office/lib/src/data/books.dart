import 'dart:math' as math;

import 'package:health_pro_core/health_pro_core.dart';

// Stock (20261231000011_stock.sql), the cash book and the accounts (20261231000012_accounts.sql).

int _int(Object? v) => (v as num?)?.round() ?? 0;
DateTime? _day(Object? v) => v == null ? null : BhutanTime.parseDate(v as String);
String? _text(Object? v) {
  final s = (v as String?)?.trim();
  return s == null || s.isEmpty ? null : s;
}

List<T> _list<T>(Object? rows, T Function(Map<String, dynamic>) of) =>
    [for (final r in rows as List? ?? const []) of(Map<String, dynamic>.from(r as Map))];

// ---------------------------------------------------------------------------
// Stock
// ---------------------------------------------------------------------------

/// Something a branch keeps in stock: how many, and what those cost.
class StockItem {
  final String id;
  final String venueId;
  final String name;
  final String unit;

  /// Running low at this many; null when nobody is to be told.
  final int? lowAt;
  final int quantity;
  final int value;
  final int lastCost;
  final bool isActive;

  /// The price-list item that takes from it at the counter, and its price.
  final String? salesItemId;
  final int? price;

  /// This month at the counter: how many, for how much, and what they cost.
  final int sold;
  final int takings;
  final int costSold;

  const StockItem({
    required this.id,
    required this.venueId,
    required this.name,
    this.unit = 'piece',
    this.lowAt,
    this.quantity = 0,
    this.value = 0,
    this.lastCost = 0,
    this.isActive = true,
    this.salesItemId,
    this.price,
    this.sold = 0,
    this.takings = 0,
    this.costSold = 0,
  });

  factory StockItem.fromJson(Map<String, dynamic> json) => StockItem(
        id: json['id'] as String,
        venueId: json['venue_id'] as String,
        name: json['name'] as String,
        unit: json['unit'] as String? ?? 'piece',
        lowAt: (json['low_at'] as num?)?.toInt(),
        quantity: _int(json['quantity']),
        value: _int(json['value']),
        lastCost: _int(json['last_cost']),
        isActive: json['is_active'] as bool? ?? true,
        salesItemId: json['sales_item_id'] as String?,
        price: (json['price'] as num?)?.toInt(),
        sold: _int(json['sold']),
        takings: _int(json['takings']),
        costSold: _int(json['cost_sold']),
      );

  /// '48 bottles', '1 piece', '3 kg'.
  String get amount => '$quantity ${unitFor(quantity, unit)}';

  /// What one costs, on average.
  int get cost => quantity > 0 ? (value / quantity).round() : lastCost;
  int get profit => takings - costSold;

  /// Sold at the counter (Sales & counter → Items & stock); else used up at the branch (Office → Supplies stock).
  bool get isGoods => salesItemId != null;

  bool get isOut => isActive && quantity <= 0;
  bool get isLow => isActive && lowAt != null && quantity <= lowAt!;
}

/// [unit] as said of [n]: 'bottles' for 48, 'boxes', 'kg' as it is. A unit
/// is typed in, so only a plain English word is changed.
String unitFor(int n, String unit) {
  final u = unit.toLowerCase();
  if (n.abs() == 1 || u.length < 3 || !RegExp(r'[a-z]$').hasMatch(u)) return unit;
  if (RegExp(r'(^|\s)(pcs|kgs|ltr|gm|gms|dozen|pair of .*|pack of .*|box of .*)$').hasMatch(u)) return unit;
  if (RegExp(r'(ss|x|ch|sh)$').hasMatch(u)) return '${unit}es';
  if (u.endsWith('s')) return unit;
  if (RegExp(r'[^aeiou]y$').hasMatch(u)) return '${unit.substring(0, unit.length - 1)}ies';
  return '${unit}s';
}

class Stock {
  final List<StockItem> items;

  /// Price-list items no stock is linked to yet.
  final List<({String id, String venueId, String name, int price})> priceList;

  const Stock({this.items = const [], this.priceList = const []});

  factory Stock.fromJson(Map<String, dynamic> json) => Stock(
        items: _list(json['items'], StockItem.fromJson),
        priceList: _list(json['price_list'],
            (p) => (id: p['id'] as String, venueId: p['venue_id'] as String, name: p['name'] as String, price: _int(p['price']))),
      );
}

enum StockMoveKind {
  opening('opening', 'Opening stock'),
  purchase('purchase', 'Goods received'),
  returned('returned', 'Returned to supplier'),
  bought('bought', 'Stock in'),
  boughtUndone('bought_undone', 'Stock in undone'),
  sale('sale', 'Sale'),
  saleVoid('sale_void', 'Sale voided'),
  used('used', 'Used'),
  damaged('damaged', 'Damaged or expired'),
  count('count', 'Stock count');

  const StockMoveKind(this.value, this.label);
  final String value;
  final String label;

  static StockMoveKind from(String? value) => values.firstWhere((k) => k.value == value, orElse: () => count);

  /// What the office records by hand.
  static const recorded = [bought, used, damaged, count];
}

/// One change to a stock item.
class StockMove {
  final String id;
  final DateTime day;
  final StockMoveKind kind;
  final int change;
  final int value;
  final int after;
  final String? note;
  final String? by;
  final bool undone;

  const StockMove(
      {required this.id, required this.day, required this.kind, required this.change, required this.value, required this.after, this.note, this.by, this.undone = false});

  factory StockMove.fromJson(Map<String, dynamic> json) => StockMove(
        id: json['id'] as String,
        day: _day(json['on_day'])!,
        kind: StockMoveKind.from(json['kind'] as String?),
        change: _int(json['change']),
        value: _int(json['value']),
        after: _int(json['quantity_after']),
        note: _text(json['note']),
        by: _text(json['by']),
        undone: json['undone'] as bool? ?? false,
      );
}

// ---------------------------------------------------------------------------
// Cash book
// ---------------------------------------------------------------------------

/// Cash that is no sale, payment or expense (office_cash_entries.kind).
enum CashEntryKind {
  ownerIn('owner_in', 'Owner put cash in', true),
  ownerOut('owner_out', 'Owner took cash', false),
  loanIn('loan_in', 'Loan received', true),
  loanOut('loan_out', 'Loan paid back', false),
  otherIn('other_in', 'Other income', true),
  assetSale('asset_sale_in', 'Asset sold', true),
  withheld('withheld_out', 'PF, tax withheld from pay, paid over', false),
  gst('gst_out', 'GST paid', false),
  branch('branch_out', 'To another branch', false),
  over('over', 'Counted: more than the book', true),
  short('short', 'Counted: less than the book', false);

  const CashEntryKind(this.value, this.label, this.isIn);
  final String value;
  final String label;
  final bool isIn;

  /// What can be typed in (over and short come from a count).
  static const choosable = [ownerIn, ownerOut, loanIn, loanOut, otherIn, assetSale, withheld, gst, branch];

  static CashEntryKind? from(String? value) => values.where((k) => k.value == value).firstOrNull;
}

/// A line of the cash book.
class CashLine {
  final String id;

  /// 'opening', 'payment', 'expense', 'purchase', 'bank', 'cash', 'drawer'.
  final String source;
  final String venueId;
  final DateTime day;
  final String details;
  final int moneyIn;
  final int moneyOut;

  /// An expense paid out of a cash drawer, and that drawer still open.
  final String? drawerId;
  final bool drawerOpen;

  /// The entry behind a line of source 'cash'.
  final CashEntryKind? kind;
  final String? fromVenueId;
  final String? toVenueId;
  final String? note;

  const CashLine({
    required this.id,
    required this.source,
    required this.venueId,
    required this.day,
    required this.details,
    this.moneyIn = 0,
    this.moneyOut = 0,
    this.drawerId,
    this.drawerOpen = false,
    this.kind,
    this.fromVenueId,
    this.toVenueId,
    this.note,
  });

  factory CashLine.fromJson(Map<String, dynamic> json) {
    final entry = json['entry'] as Map?;
    return CashLine(
      id: json['id'] as String,
      source: json['source'] as String,
      venueId: json['venue_id'] as String,
      day: _day(json['on_day'])!,
      details: json['details'] as String? ?? '',
      moneyIn: _int(json['money_in']),
      moneyOut: _int(json['money_out']),
      drawerId: json['drawer_id'] as String?,
      drawerOpen: json['drawer_open'] as bool? ?? false,
      kind: CashEntryKind.from(entry?['kind'] as String?),
      fromVenueId: entry?['venue_id'] as String?,
      toVenueId: entry?['to_venue_id'] as String?,
      note: _text(entry?['note']),
    );
  }

  /// Changed here: the book's own entries, and which drawer an expense came out of.
  bool get isEntry => source == 'cash';
  bool get canPickDrawer => source == 'expense' && (drawerId == null || drawerOpen);
}

/// A branch's cash: when its book starts and with how much, and how much there is.
class CashBranch {
  final String id;
  final String name;
  final DateTime? openingOn;
  final int? openingCash;
  final int balance;

  /// Of the balance, what the open drawers should hold (with the cash they were opened with).
  final int inDrawers;

  const CashBranch({required this.id, required this.name, this.openingOn, this.openingCash, this.balance = 0, this.inDrawers = 0});

  factory CashBranch.fromJson(Map<String, dynamic> json) => CashBranch(
        id: json['id'] as String,
        name: json['name'] as String,
        openingOn: _day(json['opening_on']),
        openingCash: (json['opening_cash'] as num?)?.toInt(),
        balance: _int(json['balance']),
        inDrawers: _int(json['in_drawers']),
      );
}

class CashBook {
  final int opening;
  final List<CashLine> lines;
  final List<CashBranch> branches;

  const CashBook({this.opening = 0, this.lines = const [], this.branches = const []});

  factory CashBook.fromJson(Map<String, dynamic> json) => CashBook(
        opening: _int(json['opening']),
        lines: _list(json['lines'], CashLine.fromJson),
        branches: _list(json['branches'], CashBranch.fromJson),
      );

  int get moneyIn => lines.fold(0, (n, l) => n + l.moneyIn);
  int get moneyOut => lines.fold(0, (n, l) => n + l.moneyOut);
  int get closing => opening + moneyIn - moneyOut;

  /// Oldest first, each with the cash after it.
  List<({CashLine line, int balance})> get balanced {
    var balance = opening;
    return [for (final l in lines) (line: l, balance: balance += l.moneyIn - l.moneyOut)];
  }
}

/// A cash drawer open at a counter now, and what it should hold.
class OpenDrawer {
  final String id;
  final String venueId;
  final String opener;
  final int cash;

  const OpenDrawer({required this.id, required this.venueId, required this.opener, required this.cash});

  factory OpenDrawer.fromJson(Map<String, dynamic> json) => OpenDrawer(
      id: json['id'] as String, venueId: json['venue_id'] as String, opener: _text(json['opener']) ?? 'Someone', cash: _int(json['cash']));
}

/// What money in or out of a bank was for, when it is no expense
/// (office_bank_entries.against); none: still to be sorted.
enum MoneyFor {
  owner('owner', 'The owner\'s own money'),
  loan('loan', 'A loan'),
  otherIncome('other_income', 'Other income'),
  assetSale('asset_sale', 'An asset sold'),
  refund('purchase_refund', 'A supplier\'s refund'),
  withheld('withheld', 'PF or tax withheld from pay'),
  gst('gst', 'GST');

  const MoneyFor(this.value, this.label);
  final String value;
  final String label;

  static const moneyIn = [owner, loan, otherIncome, assetSale, refund];
  static const moneyOut = [owner, loan, withheld, gst];

  static MoneyFor? from(String? value) => values.where((k) => k.value == value).firstOrNull;
}

// ---------------------------------------------------------------------------
// Accounts
// ---------------------------------------------------------------------------

enum AccountKind {
  asset('Assets'),
  liability('Liabilities'),
  equity('Capital'),
  income('Income'),
  expense('Expenses');

  const AccountKind(this.label);
  final String label;
}

/// One account of the ledger over some days: debit less credit before them,
/// and what was debited and credited in them.
class LedgerAccount {
  final String code;
  final String name;
  final AccountKind kind;
  final int opening;
  final int debit;
  final int credit;

  const LedgerAccount({required this.code, required this.name, required this.kind, this.opening = 0, this.debit = 0, this.credit = 0});

  factory LedgerAccount.fromJson(Map<String, dynamic> json) => LedgerAccount(
        code: json['code'] as String,
        name: json['name'] as String,
        kind: AccountKind.values.byName(json['kind'] as String),
        opening: _int(json['opening']),
        debit: _int(json['debit']),
        credit: _int(json['credit']),
      );

  int get closing => opening + debit - credit;

  /// Grows with a debit (what is owned, and expenses) or with a credit.
  bool get isDebit => kind == AccountKind.asset || kind == AccountKind.expense;

  /// What it came to in these days, and by their end, the way it is read: above 0 when it grew.
  int get period => isDebit ? debit - credit : credit - debit;
  int get balance => isDebit ? closing : -closing;

  /// Cash, a bank or stock: changed in its own book, never by a journal entry.
  bool get hasOwnBook => code == '1000' || code == '1200' || code.startsWith('1010:');
}

/// A line of a statement: an account, or a sum worked out ([code] null).
typedef StatementLine = ({String? code, String name, int amount});

/// The organisation's accounts from one day to another.
class Accounts {
  final List<LedgerAccount> all;

  const Accounts(this.all);

  static const costOfGoods = '5000';

  Iterable<LedgerAccount> of(AccountKind kind) => all.where((a) => a.kind == kind);

  int get income => of(AccountKind.income).fold(0, (n, a) => n + a.period);
  int get expenses => of(AccountKind.expense).fold(0, (n, a) => n + a.period);
  int get profit => income - expenses;
  int get goodsCost => all.where((a) => a.code == costOfGoods).fold(0, (n, a) => n + a.period);
  int get grossProfit => income - goodsCost;

  /// All the profit there was before these days: part of the capital.
  int get earlierProfit =>
      -all.where((a) => a.kind == AccountKind.income || a.kind == AccountKind.expense).fold(0, (n, a) => n + a.opening);

  List<StatementLine> profitLines(AccountKind kind) => [
        for (final a in of(kind))
          if (a.period != 0 && a.code != costOfGoods) (code: a.code, name: a.name, amount: a.period),
      ];

  /// What is owned at the end, and what is owed and whose the rest is. An
  /// account of goods paid for and still on the way is something owned.
  List<StatementLine> get owns => [
        for (final a in of(AccountKind.asset)) if (a.closing != 0) (code: a.code, name: a.name, amount: a.closing),
        for (final a in of(AccountKind.liability)) if (a.closing > 0) (code: a.code, name: _turned(a), amount: a.closing),
      ];
  List<StatementLine> get owes =>
      [for (final a in of(AccountKind.liability)) if (a.closing < 0) (code: a.code, name: a.name, amount: -a.closing)];
  List<StatementLine> get capital => [
        for (final a in of(AccountKind.equity)) if (a.closing != 0) (code: a.code, name: a.name, amount: -a.closing),
        if (earlierProfit != 0) (code: null, name: 'Profit of the time before', amount: earlierProfit),
        if (profit != 0) (code: null, name: 'Profit of this time', amount: profit),
      ];

  static String _turned(LedgerAccount a) => a.code == '2050' ? 'Goods paid for, on the way' : '${a.name} (paid ahead)';

  int get totalOwns => sum(owns);
  int get totalOwes => sum(owes);
  int get totalCapital => sum(capital);

  static int sum(Iterable<StatementLine> lines) => lines.fold(0, (n, l) => n + l.amount);

  /// Every account's debit or credit at the end: income and expenses of these
  /// days, the earlier ones as one line. Both sides add up to the same.
  List<({String? code, String name, int debit, int credit})> get trial {
    ({String? code, String name, int debit, int credit}) line(String? code, String name, int net) =>
        (code: code, name: name, debit: math.max(net, 0), credit: math.max(-net, 0));
    return [
      for (final a in all)
        if (a.kind == AccountKind.income || a.kind == AccountKind.expense) ...[
          if (a.debit != a.credit) line(a.code, a.name, a.debit - a.credit),
        ] else if (a.closing != 0)
          line(a.code, a.name, a.closing),
      if (earlierProfit != 0) line(null, 'Profit of the time before', -earlierProfit),
    ];
  }

  String nameOf(String code) => all.where((a) => a.code == code).firstOrNull?.name ?? code;

  /// Income and expenses through these days ([lines]: their whole journal), by
  /// [TimeUnit.of] them. Together they come to [income] and [expenses].
  List<ProfitSpan> through(List<JournalLine> lines, DateTime from, DateTime to) {
    final kinds = {for (final a in all) a.code: a.kind};
    final spans = TimeUnit.of(from, to).split(from, to);
    final sums = [for (final _ in spans) <String, int>{}];
    for (final l in lines) {
      final at = spans.lastIndexWhere((s) => !l.day.isBefore(s.from));
      if (at < 0) continue;
      for (final (code, debit) in [(l.debit, true), (l.credit, false)]) {
        final kind = kinds[code];
        if (kind != AccountKind.income && kind != AccountKind.expense) continue;
        final grew = debit == (kind == AccountKind.expense);
        sums[at].update(code, (n) => n + (grew ? l.amount : -l.amount), ifAbsent: () => grew ? l.amount : -l.amount);
      }
    }
    int of(Map<String, int> sum, AccountKind kind) => sum.entries.fold(0, (n, e) => n + (kinds[e.key] == kind ? e.value : 0));
    return [
      for (final (i, s) in spans.indexed)
        ProfitSpan(
            from: s.from, to: s.to, byAccount: sums[i], income: of(sums[i], AccountKind.income), expenses: of(sums[i], AccountKind.expense)),
    ];
  }
}

/// What [from] to [to] is compared with: the same days a month or a year
/// before when they start a month or a year, else as many days just before.
({DateTime from, DateTime to}) daysBefore(DateTime from, DateTime to) {
  DateTime at(int year, int month, int day) => DateTime(year, month, math.min(day, DateTime(year, month + 1, 0).day));
  final wholeMonth = to.day == DateTime(to.year, to.month + 1, 0).day;
  if (from.day == 1 && from.year == to.year && from.month == to.month) {
    return (from: DateTime(from.year, from.month - 1), to: wholeMonth ? DateTime(from.year, from.month, 0) : at(from.year, from.month - 1, to.day));
  }
  if (from.day == 1 && from.month == 1 && from.year == to.year) {
    return (from: DateTime(from.year - 1), to: at(to.year - 1, to.month, wholeMonth ? 31 : to.day));
  }
  final days = DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays + 1;
  return (from: DateTime(from.year, from.month, from.day - days), to: DateTime(from.year, from.month, from.day - 1));
}

/// A part of the days shown: what each income and expense account came to in it.
class ProfitSpan {
  final DateTime from;
  final DateTime to;
  final Map<String, int> byAccount;
  final int income;
  final int expenses;

  const ProfitSpan({required this.from, required this.to, required this.byAccount, required this.income, required this.expenses});

  int get profit => income - expenses;
}

/// How a chart of some days is cut up, so it has neither two bars nor a hundred.
enum TimeUnit {
  day('by day'),
  week('by week'),
  month('by month'),
  year('by year');

  const TimeUnit(this.label);
  final String label;

  static TimeUnit of(DateTime from, DateTime to) {
    final days = DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays + 1;
    return days <= 14 ? day : (days <= 62 ? week : (days <= 731 ? month : year));
  }

  /// [from] to [to] in parts: months and years as on the calendar, weeks from [from].
  List<({DateTime from, DateTime to})> split(DateTime from, DateTime to) {
    final parts = <({DateTime from, DateTime to})>[];
    for (var start = from; !start.isAfter(to);) {
      final next = switch (this) {
        day => DateTime(start.year, start.month, start.day + 1),
        week => DateTime(start.year, start.month, start.day + 7),
        month => DateTime(start.year, start.month + 1),
        year => DateTime(start.year + 1),
      };
      final end = DateTime(next.year, next.month, next.day - 1);
      parts.add((from: start, to: end.isAfter(to) ? to : end));
      start = next;
    }
    return parts;
  }
}

/// One entry of the journal: [amount] debited to one account and credited to another.
class JournalLine {
  final String id;
  final String source;
  final String? branch;
  final DateTime day;
  final String details;
  final String debit;
  final String credit;
  final int amount;

  const JournalLine(
      {required this.id, required this.source, this.branch, required this.day, required this.details, required this.debit, required this.credit, required this.amount});

  factory JournalLine.fromJson(Map<String, dynamic> json) => JournalLine(
        id: json['id'] as String,
        source: json['source'] as String,
        branch: _text(json['branch']),
        day: _day(json['on_day'])!,
        details: json['details'] as String? ?? '',
        debit: json['debit'] as String,
        credit: json['credit'] as String,
        amount: _int(json['amount']),
      );

  /// Typed in by the accountant: can be taken out here.
  bool get isTyped => source == 'journal';
}
