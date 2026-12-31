import 'dart:math' as math;

import 'package:health_pro_core/health_pro_core.dart';

import 'books.dart' show MoneyFor;

/// app_modules.key of the Office module (20261224000001_office.sql).
const officeModuleKey = 'office';

int _int(Object? v) => (v as num?)?.round() ?? 0;
DateTime? _day(Object? v) => v == null ? null : BhutanTime.parseDate(v as String);
String? _text(Object? v) {
  final s = (v as String?)?.trim();
  return s == null || s.isEmpty ? null : s;
}

/// '2026-12-24': a day as the database takes it.
String isoDay(DateTime d) => BhutanTime.formatIsoDate(d);

/// The first day of [d]'s month.
DateTime monthOf(DateTime d) => DateTime(d.year, d.month);

/// The last day of [month]'s month.
DateTime monthEnd(DateTime month) => DateTime(month.year, month.month + 1, 0);

/// '- Nu. 1,200' below nothing, 'Nu. 1,200' otherwise.
String formatBalance(num amount) => amount < 0 ? '- ${formatNu(-amount)}' : formatNu(amount);

// ---------------------------------------------------------------------------
// Bank book
// ---------------------------------------------------------------------------

/// The banks of Bhutan an account can be at.
enum BhutanBank {
  bob('bob', 'Bank of Bhutan', 'BoB'),
  bnb('bnb', 'Bhutan National Bank', 'BNB'),
  tbank('tbank', 'T Bank', 'T Bank'),
  dpnb('dpnb', 'Druk PNB Bank', 'DPNB'),
  bdbl('bdbl', 'Bhutan Development Bank', 'BDBL'),
  dkbank('dkbank', 'DK Bank', 'DK Bank'),
  other('other', 'Another bank', 'Bank');

  const BhutanBank(this.value, this.label, this.short);
  final String value;
  final String label;
  final String short;

  static BhutanBank from(String? value) => values.firstWhere((b) => b.value == value, orElse: () => other);
}

/// One of the organisation's bank accounts (office_bank_accounts).
class BankAccount {
  final String id;
  final BhutanBank bank;

  /// Another bank's name ([BhutanBank.other]).
  final String? bankName;
  final String accountName;
  final String accountNumber;

  /// The bank's branch.
  final String? branch;
  final int openingBalance;
  final DateTime openingOn;
  final bool receivesTransfers;
  final bool isActive;
  final String? note;

  const BankAccount({
    required this.id,
    required this.bank,
    required this.accountName,
    required this.accountNumber,
    required this.openingBalance,
    required this.openingOn,
    this.bankName,
    this.branch,
    this.receivesTransfers = false,
    this.isActive = true,
    this.note,
  });

  factory BankAccount.fromJson(Map<String, dynamic> json) => BankAccount(
        id: json['id'] as String,
        bank: BhutanBank.from(json['bank'] as String?),
        bankName: _text(json['bank_name']),
        accountName: json['account_name'] as String,
        accountNumber: json['account_number'] as String,
        branch: _text(json['branch']),
        openingBalance: _int(json['opening_balance']),
        openingOn: _day(json['opening_on'])!,
        receivesTransfers: json['receives_transfers'] as bool? ?? false,
        isActive: json['is_active'] as bool? ?? true,
        note: _text(json['note']),
      );

  /// 'Bank of Bhutan', or another bank's own name.
  String get bankLabel => bank == BhutanBank.other ? (bankName ?? 'Bank') : bank.label;

  /// 'BoB', or another bank's own name.
  String get bankShort => bank == BhutanBank.other ? (bankName ?? 'Bank') : bank.short;

  /// '··6789': the number's last 4.
  String get masked =>
      '··${accountNumber.length <= 4 ? accountNumber : accountNumber.substring(accountNumber.length - 4)}';

  /// 'BoB ··6789'.
  String get title => '$bankShort $masked';

  /// What it takes by itself: 'Takes bank transfers'.
  String? get takes => receivesTransfers ? 'Takes bank transfers' : null;

  static Map<String, dynamic> details({
    required BhutanBank bank,
    String? bankName,
    required String accountName,
    required String accountNumber,
    String? branch,
    required int openingBalance,
    required DateTime openingOn,
    bool receivesTransfers = false,
    bool isActive = true,
    String? note,
  }) =>
      {
        'bank': bank.value,
        'bank_name': bankName?.trim() ?? '',
        'account_name': accountName.trim(),
        'account_number': accountNumber.trim(),
        'branch': branch?.trim() ?? '',
        'opening_balance': openingBalance,
        'opening_on': isoDay(openingOn),
        // mBoB is a bank transfer: older payments by it go to the same account.
        'receives_mbob': receivesTransfers,
        'receives_transfers': receivesTransfers,
        'is_active': isActive,
        'note': note?.trim() ?? '',
      };
}

/// An account and where it stands (office_bank_balances).
class BankAccountSummary {
  final BankAccount account;
  final int balance;
  final int monthIn;
  final int monthOut;
  final DateTime? lastOn;

  const BankAccountSummary({required this.account, required this.balance, this.monthIn = 0, this.monthOut = 0, this.lastOn});

  factory BankAccountSummary.fromJson(Map<String, dynamic> json) => BankAccountSummary(
        account: BankAccount.fromJson(Map<String, dynamic>.from(json['account'] as Map)),
        balance: _int(json['balance']),
        monthIn: _int(json['month_in']),
        monthOut: _int(json['month_out']),
        lastOn: _day(json['last_on']),
      );
}

/// Every account and how many bank lines are in none yet.
class BankBalances {
  final List<BankAccountSummary> accounts;
  final int unfiled;

  const BankBalances({required this.accounts, this.unfiled = 0});

  factory BankBalances.fromJson(Map<String, dynamic> json) => BankBalances(
        accounts: [for (final a in json['accounts'] as List? ?? const []) BankAccountSummary.fromJson(Map<String, dynamic>.from(a as Map))],
        unfiled: _int(json['unfiled']),
      );

  List<BankAccountSummary> get open => [for (final a in accounts) if (a.account.isActive) a];

  /// What the open accounts hold together.
  int get total => open.fold(0, (sum, a) => sum + a.balance);
}

/// Where a bank book line comes from.
enum BankLineSource {
  payment('payment'),
  expense('expense'),
  entry('entry');

  const BankLineSource(this.value);
  final String value;

  static BankLineSource from(String? value) => values.firstWhere((s) => s.value == value, orElse: () => entry);
}

/// What the owner writes in the book themselves (office_bank_entries.kind).
enum BankEntryKind {
  deposit('deposit', 'Cash deposited', true),
  withdrawal('withdrawal', 'Cash withdrawn', false),
  charges('charges', 'Bank charges', false),
  interest('interest', 'Interest', true),
  transferOut('transfer_out', 'Transfer to another account', false),
  transferIn('transfer_in', 'Transfer in', true),
  moneyIn('money_in', 'Other money in', true),
  moneyOut('money_out', 'Other money out', false);

  const BankEntryKind(this.value, this.label, this.isIn);
  final String value;
  final String label;

  /// Money into the account.
  final bool isIn;

  /// What can be chosen for a new entry (a transfer in is its pair's side).
  static const choosable = [deposit, withdrawal, charges, interest, transferOut, moneyIn, moneyOut];

  static BankEntryKind? from(String? value) => values.where((k) => k.value == value).firstOrNull;
}

/// What money out was spent on, as Expenses names it (gym_expenses.category).
enum ExpenseKind {
  rent('rent', 'Rent'),
  salaries('salaries', 'Salaries'),
  equipment('equipment', 'Equipment'),
  maintenance('maintenance', 'Repairs & maintenance'),
  utilities('utilities', 'Electricity, water & internet'),
  supplies('supplies', 'Supplies'),
  marketing('marketing', 'Marketing'),
  bankCharges('bank_charges', 'Bank charges'),
  fees('fees', 'Fees & subscriptions'),
  other('other', 'Other');

  const ExpenseKind(this.value, this.label);
  final String value;
  final String label;

  static ExpenseKind? from(String? value) => values.where((k) => k.value == value).firstOrNull;
}

/// One line of a bank book: a payment in, an expense out, or an entry.
class BankLine {
  final String id;
  final BankLineSource source;

  /// 'membership', 'sale', an expense's category, an entry's kind.
  final String kind;
  final DateTime onDay;
  final DateTime? at;
  final String details;

  /// The journal (JRN) or cheque number.
  final String? ref;
  final int? receiptNo;

  /// The branch it was taken or spent at.
  final String? branch;
  final int moneyIn;
  final int moneyOut;

  /// Both sides of a transfer share it.
  final String? transferId;

  /// How it was paid ('bank'; 'mbob' on older ones), for a line in no account yet.
  final String? method;

  /// An entry that is in Expenses (bank charges, other money out that was
  /// spending): what it was spent on.
  final ExpenseKind? expenseKind;

  /// An entry that is no expense: what it was for; and whose cash a deposit
  /// or withdrawal moved (null: the main branch's).
  final MoneyFor? moneyFor;
  final String? cashBranchId;

  const BankLine({
    required this.id,
    required this.source,
    required this.kind,
    required this.onDay,
    required this.details,
    this.at,
    this.ref,
    this.receiptNo,
    this.branch,
    this.moneyIn = 0,
    this.moneyOut = 0,
    this.transferId,
    this.method,
    this.expenseKind,
    this.moneyFor,
    this.cashBranchId,
  });

  factory BankLine.fromJson(Map<String, dynamic> json) => BankLine(
        id: json['id'] as String,
        source: BankLineSource.from(json['source'] as String?),
        kind: json['kind'] as String? ?? '',
        onDay: _day(json['on_day'])!,
        at: json['at'] == null ? null : DateTime.parse(json['at'] as String),
        details: json['details'] as String? ?? '',
        ref: _text(json['ref']),
        receiptNo: (json['receipt_no'] as num?)?.toInt(),
        branch: _text(json['branch']),
        moneyIn: _int(json['money_in']),
        moneyOut: _int(json['money_out']),
        transferId: json['transfer_id'] as String?,
        method: json['method'] as String?,
        expenseKind: ExpenseKind.from(json['expense_category'] as String?),
        moneyFor: MoneyFor.from(json['against'] as String?),
        cashBranchId: json['cash_branch_id'] as String?,
      );

  int get net => moneyIn - moneyOut;

  /// Payments and expenses move between accounts; entries are changed.
  bool get canMove => source != BankLineSource.entry;

  BankEntryKind? get entryKind => source == BankLineSource.entry ? BankEntryKind.from(kind) : null;

  /// 'Receipt 000012 · JRN 123456', what the bank statement shows beside it.
  String get reference => [
        if (receiptNo != null) 'Receipt ${receiptNo!.toString().padLeft(6, '0')}',
        if (ref != null) (source == BankLineSource.entry ? ref! : 'JRN $ref'),
      ].join(' · ');
}

/// A line with the balance after it.
typedef BalancedLine = ({BankLine line, int balance});

/// One account's book for some days: what was brought forward, the lines.
class BankBook {
  final int opening;
  final List<BankLine> lines;

  const BankBook({required this.opening, required this.lines});

  factory BankBook.fromJson(Map<String, dynamic> json) => BankBook(
        opening: _int(json['opening']),
        lines: [for (final l in json['lines'] as List? ?? const []) BankLine.fromJson(Map<String, dynamic>.from(l as Map))],
      );

  int get moneyIn => lines.fold(0, (sum, l) => sum + l.moneyIn);
  int get moneyOut => lines.fold(0, (sum, l) => sum + l.moneyOut);
  int get closing => opening + moneyIn - moneyOut;

  /// Oldest first, each with the running balance after it.
  List<BalancedLine> get balanced {
    var balance = opening;
    return [
      for (final l in lines) (line: l, balance: balance += l.net),
    ];
  }
}

// ---------------------------------------------------------------------------
// Assets
// ---------------------------------------------------------------------------

enum AssetCategory {
  equipment('equipment', 'Equipment'),
  machine('machine', 'Machines'),
  furniture('furniture', 'Furniture'),
  electronics('electronics', 'Electronics'),
  vehicle('vehicle', 'Vehicles'),
  building('building', 'Building & fittings'),
  other('other', 'Other');

  const AssetCategory(this.value, this.label);
  final String value;
  final String label;

  static AssetCategory from(String? value) => values.firstWhere((c) => c.value == value, orElse: () => other);
}

/// An asset's condition, changed only by what happens to it.
enum AssetStatus {
  inUse('in_use', 'In use'),
  underMaintenance('under_maintenance', 'Under maintenance'),
  damaged('damaged', 'Damaged'),
  lost('lost', 'Lost'),
  disposed('disposed', 'Written off');

  const AssetStatus(this.value, this.label);
  final String value;
  final String label;

  static AssetStatus from(String? value) => values.firstWhere((s) => s.value == value, orElse: () => inUse);

  /// Still the organisation's: not lost or written off.
  bool get held => this != lost && this != disposed;
}

/// What can happen to an asset (office_asset_events.kind).
enum AssetEventKind {
  maintenance('maintenance', 'Maintenance', 'Serviced'),
  repair('repair', 'Repair', 'Repaired'),
  damaged('damaged', 'Damaged', 'Damaged'),
  lost('lost', 'Lost or stolen', 'Lost'),
  disposed('disposed', 'Written off', 'Written off'),
  backInUse('back_in_use', 'Back in use', 'Back in use');

  const AssetEventKind(this.value, this.label, this.past);
  final String value;
  final String label;

  /// In a history: 'Serviced', 'Repaired'.
  final String past;

  static AssetEventKind from(String? value) => values.firstWhere((k) => k.value == value, orElse: () => maintenance);

  /// Costs money (maintenance, repair): can go into Expenses.
  bool get costs => this == maintenance || this == repair;

  /// Part of a set can be marked (2 of 20 lost).
  bool get partial => this == damaged || this == lost || this == disposed;
}

/// One line of the asset register (office_assets): one thing, or a set.
class Asset {
  final String id;
  final String venueId;
  final String name;
  final AssetCategory category;
  final String? assetCode;
  final String? serialNo;
  final int quantity;
  final int unitCost;
  final DateTime? boughtOn;
  final String? supplier;
  final DateTime? warrantyUntil;
  final AssetStatus status;
  final DateTime? nextServiceOn;
  final String? note;
  final String? splitFrom;

  /// What it loses in value, % of its cost a year; null when not counted.
  final double? depreciationRate;

  /// Its purchase in Expenses (Equipment), once added there.
  final String? expenseId;

  /// It came with a purchase: its cost is in the supplier's invoice.
  final bool purchased;

  const Asset({
    required this.id,
    required this.venueId,
    required this.name,
    required this.category,
    this.assetCode,
    this.serialNo,
    this.quantity = 1,
    this.unitCost = 0,
    this.boughtOn,
    this.supplier,
    this.warrantyUntil,
    this.status = AssetStatus.inUse,
    this.nextServiceOn,
    this.note,
    this.splitFrom,
    this.depreciationRate,
    this.expenseId,
    this.purchased = false,
  });

  factory Asset.fromJson(Map<String, dynamic> json) => Asset(
        id: json['id'] as String,
        venueId: json['venue_id'] as String,
        name: json['name'] as String,
        category: AssetCategory.from(json['category'] as String?),
        assetCode: _text(json['asset_code']),
        serialNo: _text(json['serial_no']),
        quantity: _int(json['quantity']),
        unitCost: _int(json['unit_cost']),
        boughtOn: _day(json['bought_on']),
        supplier: _text(json['supplier']),
        warrantyUntil: _day(json['warranty_until']),
        status: AssetStatus.from(json['status'] as String?),
        nextServiceOn: _day(json['next_service_on']),
        note: _text(json['note']),
        splitFrom: json['split_from'] as String?,
        depreciationRate: (json['depreciation_rate'] as num?)?.toDouble(),
        expenseId: json['expense_id'] as String?,
        purchased: json['purchase_line_id'] != null,
      );

  /// What it cost: each times how many.
  int get value => unitCost * quantity;

  /// What is gone of [cost] after [months] at [rate]% a year, as the database
  /// works it out (office_depreciated).
  static int depreciatedAfter(int cost, double rate, int months) {
    final gone = (cost * (rate * 100).round() * math.max(months, 0) / 120000).round();
    return math.min(cost, gone);
  }

  /// What [count] of it (all, when not given) are still worth on [day], at
  /// [rate]% a year: what they cost less every whole month gone before that
  /// one. All they cost without a rate or the day bought.
  int worthOn(DateTime day, {int? count, double? rate}) {
    final cost = unitCost * (count ?? quantity);
    final r = rate ?? depreciationRate;
    final from = boughtOn;
    if (r == null || from == null) return cost;
    return cost - depreciatedAfter(cost, r, (day.year - from.year) * 12 + day.month - from.month);
  }

  /// What it cost can still go into Expenses: not there yet, not part of a
  /// set split off (its cost went in with the set), and not bought through
  /// Purchases (it goes in with the supplier's invoice).
  bool get canAddToExpenses => expenseId == null && splitFrom == null && !purchased;

  /// Its service is due within two weeks of [today], or overdue.
  bool serviceDue(DateTime today) =>
      status.held && nextServiceOn != null && !nextServiceOn!.isAfter(today.add(const Duration(days: 14)));

  /// What can happen to it now (as office_record_asset_event allows).
  List<AssetEventKind> get nextEvents => switch (status) {
        AssetStatus.inUse => const [AssetEventKind.maintenance, AssetEventKind.repair, AssetEventKind.damaged, AssetEventKind.lost,
            AssetEventKind.disposed],
        AssetStatus.underMaintenance => const [AssetEventKind.repair, AssetEventKind.backInUse, AssetEventKind.maintenance,
            AssetEventKind.damaged, AssetEventKind.lost, AssetEventKind.disposed],
        AssetStatus.damaged => const [AssetEventKind.repair, AssetEventKind.backInUse, AssetEventKind.lost, AssetEventKind.disposed],
        AssetStatus.lost => const [AssetEventKind.backInUse, AssetEventKind.disposed],
        AssetStatus.disposed => const [],
      };

  static Map<String, dynamic> details({
    required String branchId,
    required String name,
    required AssetCategory category,
    String? assetCode,
    String? serialNo,
    int quantity = 1,
    int unitCost = 0,
    DateTime? boughtOn,
    String? supplier,
    DateTime? warrantyUntil,
    DateTime? nextServiceOn,
    String? note,
    double? depreciationRate,
  }) =>
      {
        'branch_id': branchId,
        'name': name.trim(),
        'category': category.value,
        'asset_code': assetCode?.trim() ?? '',
        'serial_no': serialNo?.trim() ?? '',
        'quantity': quantity,
        'unit_cost': unitCost,
        'bought_on': boughtOn == null ? null : isoDay(boughtOn),
        'supplier': supplier?.trim() ?? '',
        'warranty_until': warrantyUntil == null ? null : isoDay(warrantyUntil),
        'next_service_on': nextServiceOn == null ? null : isoDay(nextServiceOn),
        'note': note?.trim() ?? '',
        'depreciation_rate': depreciationRate == null ? '' : percentNumber(depreciationRate),
      };
}

/// Something that happened to an asset (office_asset_events).
class AssetEvent {
  final String id;
  final String assetId;
  final String venueId;
  final DateTime happenedOn;
  final AssetEventKind kind;
  final int quantity;

  /// The cost (maintenance, repair), value lost (damaged, lost), or what it
  /// fetched (written off).
  final int amount;
  final String? doneBy;
  final String? note;
  final AssetStatus statusAfter;

  /// Its cost went into Expenses.
  final String? expenseId;
  final DateTime? createdAt;

  const AssetEvent({
    required this.id,
    required this.assetId,
    required this.venueId,
    required this.happenedOn,
    required this.kind,
    this.quantity = 1,
    this.amount = 0,
    this.doneBy,
    this.note,
    this.statusAfter = AssetStatus.inUse,
    this.expenseId,
    this.createdAt,
  });

  factory AssetEvent.fromJson(Map<String, dynamic> json) => AssetEvent(
        id: json['id'] as String,
        assetId: json['asset_id'] as String,
        venueId: json['venue_id'] as String,
        happenedOn: _day(json['happened_on'])!,
        kind: AssetEventKind.from(json['kind'] as String?),
        quantity: _int(json['quantity']),
        amount: _int(json['amount']),
        doneBy: _text(json['done_by']),
        note: _text(json['note']),
        statusAfter: AssetStatus.from(json['status_after'] as String?),
        expenseId: json['expense_id'] as String?,
        createdAt: json['created_at'] == null ? null : DateTime.parse(json['created_at'] as String),
      );

  /// What the amount means here: 'Cost', 'Value lost', 'Recovered'.
  String get amountLabel => switch (kind) {
        AssetEventKind.maintenance || AssetEventKind.repair => 'Cost',
        AssetEventKind.damaged || AssetEventKind.lost => 'Value lost',
        AssetEventKind.disposed => 'Recovered',
        AssetEventKind.backInUse => 'Amount',
      };
}

/// What happened to the assets over some days, added up.
class AssetTotals {
  final int serviced;
  final int serviceCost;
  final int damaged;
  final int damageValue;
  final int lost;
  final int lostValue;
  final int writtenOff;
  final int recovered;

  const AssetTotals({
    this.serviced = 0,
    this.serviceCost = 0,
    this.damaged = 0,
    this.damageValue = 0,
    this.lost = 0,
    this.lostValue = 0,
    this.writtenOff = 0,
    this.recovered = 0,
  });

  /// [events] from [from] to [to] (Bhutan days, both counted): maintenance
  /// and repairs, damage, loss and write-offs, by how many and how much.
  factory AssetTotals.of(List<AssetEvent> events, DateTime from, DateTime to) {
    var t = const AssetTotals();
    for (final e in events) {
      if (e.happenedOn.isBefore(from) || e.happenedOn.isAfter(to)) continue;
      t = switch (e.kind) {
        AssetEventKind.maintenance || AssetEventKind.repair =>
          t._with(serviced: t.serviced + 1, serviceCost: t.serviceCost + e.amount),
        AssetEventKind.damaged => t._with(damaged: t.damaged + e.quantity, damageValue: t.damageValue + e.amount),
        AssetEventKind.lost => t._with(lost: t.lost + e.quantity, lostValue: t.lostValue + e.amount),
        AssetEventKind.disposed => t._with(writtenOff: t.writtenOff + e.quantity, recovered: t.recovered + e.amount),
        AssetEventKind.backInUse => t,
      };
    }
    return t;
  }

  AssetTotals _with({
    int? serviced,
    int? serviceCost,
    int? damaged,
    int? damageValue,
    int? lost,
    int? lostValue,
    int? writtenOff,
    int? recovered,
  }) =>
      AssetTotals(
        serviced: serviced ?? this.serviced,
        serviceCost: serviceCost ?? this.serviceCost,
        damaged: damaged ?? this.damaged,
        damageValue: damageValue ?? this.damageValue,
        lost: lost ?? this.lost,
        lostValue: lostValue ?? this.lostValue,
        writtenOff: writtenOff ?? this.writtenOff,
        recovered: recovered ?? this.recovered,
      );
}

// ---------------------------------------------------------------------------
// Staff, attendance and payroll
// ---------------------------------------------------------------------------

/// Someone to choose by name: one of the staff, or a member.
class OfficePerson {
  final String id;
  final String name;

  /// What tells two of the same name apart: 'Staff · Trainer'.
  final String detail;

  const OfficePerson({required this.id, required this.name, required this.detail});

  factory OfficePerson.staff(Employee e) =>
      OfficePerson(id: 'staff:${e.id}', name: e.fullName, detail: ['Staff', e.position ?? e.phone].nonNulls.join(' · '));

  factory OfficePerson.member(Map<String, dynamic> json) => OfficePerson(
      id: 'member:${json['id']}', name: json['full_name'] as String, detail: ['Member', _text(json['phone'])].nonNulls.join(' · '));
}

/// Someone who works for the organisation (office_employees), with an app
/// account or not. Everyone on a branch's team (its App access page) is here by
/// themselves, linked by [userId].
class Employee {
  final String id;
  final String venueId;
  final String fullName;
  final String? position;
  final String? phone;
  final String? cid;
  final String? email;
  final DateTime joinedOn;
  final DateTime? leftOn;
  final String? note;

  /// Their Health Pro account, for someone from the team; null for someone
  /// added here without the app.
  final String? userId;

  const Employee({
    required this.id,
    required this.venueId,
    required this.fullName,
    required this.joinedOn,
    this.position,
    this.phone,
    this.cid,
    this.email,
    this.leftOn,
    this.note,
    this.userId,
  });

  factory Employee.fromJson(Map<String, dynamic> json) => Employee(
        id: json['id'] as String,
        venueId: json['venue_id'] as String,
        fullName: json['full_name'] as String,
        position: _text(json['position']),
        phone: _text(json['phone']),
        cid: _text(json['cid']),
        email: _text(json['email']),
        joinedOn: _day(json['joined_on'])!,
        leftOn: _day(json['left_on']),
        note: _text(json['note']),
        userId: _text(json['user_id']),
      );

  /// From the team: they sign in to Health Pro, and the App access page adds and
  /// takes them off.
  bool get onTeam => userId != null;

  /// Worked here on [day]: joined by then and not yet left.
  bool worksOn(DateTime day) => !day.isBefore(joinedOn) && (leftOn == null || !day.isAfter(leftOn!));

  /// Still working here on [today].
  bool current(DateTime today) => leftOn == null || !leftOn!.isBefore(today);

  static Map<String, dynamic> details({
    required String branchId,
    required String fullName,
    String? position,
    String? phone,
    String? cid,
    String? email,
    required DateTime joinedOn,
    DateTime? leftOn,
    String? note,
    EmployeePay? pay,
  }) =>
      {
        'branch_id': branchId,
        'full_name': fullName.trim(),
        'position': position?.trim() ?? '',
        'phone': phone?.trim() ?? '',
        'cid': cid?.trim() ?? '',
        'email': email?.trim() ?? '',
        'joined_on': isoDay(joinedOn),
        'left_on': leftOn == null ? null : isoDay(leftOn),
        'note': note?.trim() ?? '',
        if (pay != null) 'pay': pay.toJson(),
      };
}

/// A named amount on a payslip: an allowance, a deduction, or (with [kind])
/// a line for one month only.
class PayLine {
  final String name;
  final int amount;

  /// For a month's extra line: paid (earning) or taken off (deduction).
  final PayLineKind? kind;

  const PayLine(this.name, this.amount, {this.kind});

  factory PayLine.fromJson(Map<String, dynamic> json) =>
      PayLine(json['name'] as String? ?? '', _int(json['amount']), kind: PayLineKind.from(json['kind'] as String?));

  Map<String, dynamic> toJson() => {'name': name.trim(), 'amount': amount, if (kind != null) 'kind': kind!.value};

  static List<PayLine> listOf(Object? json) =>
      [for (final l in json as List? ?? const []) PayLine.fromJson(Map<String, dynamic>.from(l as Map))];
}

enum PayLineKind {
  earning('earning', 'Paid'),
  deduction('deduction', 'Taken off');

  const PayLineKind(this.value, this.label);
  final String value;
  final String label;

  static PayLineKind? from(String? value) => values.where((k) => k.value == value).firstOrNull;
}

int sumOf(List<PayLine> lines) => lines.fold(0, (sum, l) => sum + l.amount);

/// What someone is paid a month (office_employee_pay): only payroll sees it.
class EmployeePay {
  final String employeeId;
  final int basicPay;
  final List<PayLine> allowances;
  final List<PayLine> deductions;

  /// Of the basic earned, to the provident fund.
  final double pfPercent;
  final String? bank;
  final String? bankAccount;

  const EmployeePay({
    required this.employeeId,
    this.basicPay = 0,
    this.allowances = const [],
    this.deductions = const [],
    this.pfPercent = 0,
    this.bank,
    this.bankAccount,
  });

  factory EmployeePay.fromJson(Map<String, dynamic> json) => EmployeePay(
        employeeId: json['employee_id'] as String,
        basicPay: _int(json['basic_pay']),
        allowances: PayLine.listOf(json['allowances']),
        deductions: PayLine.listOf(json['deductions']),
        pfPercent: (json['pf_percent'] as num?)?.toDouble() ?? 0,
        bank: _text(json['bank']),
        bankAccount: _text(json['bank_account']),
      );

  Map<String, dynamic> toJson() => {
        'basic_pay': basicPay,
        'allowances': [for (final l in allowances) l.toJson()],
        'deductions': [for (final l in deductions) l.toJson()],
        'pf_percent': pfPercent,
        'bank': bank?.trim() ?? '',
        'bank_account': bankAccount?.trim() ?? '',
      };

  /// A full month's pay before deductions.
  int get monthly => basicPay + sumOf(allowances);

  /// A full month's take-home: less the provident fund and the deductions.
  int get takeHome => monthly - (basicPay * pfPercent / 100).round() - sumOf(deductions);
}

/// A mark in the attendance register.
enum AttendanceStatus {
  present('present', 'Present', 'P'),
  absent('absent', 'Absent', 'A'),
  halfDay('half_day', 'Half day', 'H'),
  leave('leave', 'Leave', 'L'),
  off('off', 'Off', 'O');

  const AttendanceStatus(this.value, this.label, this.letter);
  final String value;
  final String label;

  /// On the month's grid.
  final String letter;

  static AttendanceStatus? from(String? value) => values.where((s) => s.value == value).firstOrNull;

  /// Not paid: an absence (half of it for a half day).
  bool get unpaid => this == absent || this == halfDay;
}

class AttendanceMark {
  final String employeeId;
  final DateTime day;
  final AttendanceStatus status;
  final String? note;

  const AttendanceMark({required this.employeeId, required this.day, required this.status, this.note});

  factory AttendanceMark.fromJson(Map<String, dynamic> json) => AttendanceMark(
        employeeId: json['employee_id'] as String,
        day: _day(json['day'])!,
        status: AttendanceStatus.from(json['status'] as String?) ?? AttendanceStatus.present,
        note: _text(json['note']),
      );
}

/// A month's register: each employee's marks by day of the month.
class AttendanceMonth {
  final Map<String, Map<int, AttendanceMark>> _marks;

  AttendanceMonth(List<AttendanceMark> marks)
      : _marks = {
          for (final m in marks) m.employeeId: {},
        } {
    for (final m in marks) {
      _marks[m.employeeId]![m.day.day] = m;
    }
  }

  AttendanceMark? of(String employeeId, DateTime day) => _marks[employeeId]?[day.day];

  /// How many days of each mark [employeeId] has.
  Map<AttendanceStatus, int> countsOf(String employeeId) {
    final counts = {for (final s in AttendanceStatus.values) s: 0};
    for (final m in (_marks[employeeId] ?? const {}).values) {
      counts[m.status] = counts[m.status]! + 1;
    }
    return counts;
  }
}

enum PayslipStatus {
  draft('draft', 'Draft'),
  paid('paid', 'Paid');

  const PayslipStatus(this.value, this.label);
  final String value;
  final String label;

  static PayslipStatus from(String? value) => value == 'paid' ? paid : draft;
}

/// One employee's pay for a month (office_payslips), drafted from their pay
/// and the register, then paid.
class Payslip {
  final String id;
  final String venueId;
  final String employeeId;
  final DateTime month;
  final String fullName;
  final String? position;
  final int daysInMonth;
  final int employedDays;
  final int present;
  final int absent;
  final int halfDays;
  final int leave;
  final int off;
  final int unmarked;
  final double paidDays;
  final int basicPay;
  final int earnedBasic;
  final List<PayLine> allowances;
  final List<PayLine> deductions;
  final List<PayLine> extras;
  final int gross;
  final int totalDeductions;
  final int net;
  final PayslipStatus status;
  final DateTime? paidOn;
  final PaymentMethod? method;
  final String? reference;
  final String? expenseId;
  final String? note;

  const Payslip({
    required this.id,
    required this.venueId,
    required this.employeeId,
    required this.month,
    required this.fullName,
    required this.daysInMonth,
    required this.employedDays,
    required this.paidDays,
    required this.basicPay,
    required this.earnedBasic,
    required this.gross,
    required this.totalDeductions,
    required this.net,
    this.position,
    this.present = 0,
    this.absent = 0,
    this.halfDays = 0,
    this.leave = 0,
    this.off = 0,
    this.unmarked = 0,
    this.allowances = const [],
    this.deductions = const [],
    this.extras = const [],
    this.status = PayslipStatus.draft,
    this.paidOn,
    this.method,
    this.reference,
    this.expenseId,
    this.note,
  });

  factory Payslip.fromJson(Map<String, dynamic> json) => Payslip(
        id: json['id'] as String,
        venueId: json['venue_id'] as String,
        employeeId: json['employee_id'] as String,
        month: _day(json['month'])!,
        fullName: json['full_name'] as String,
        position: _text(json['position']),
        daysInMonth: _int(json['days_in_month']),
        employedDays: _int(json['employed_days']),
        present: _int(json['present']),
        absent: _int(json['absent']),
        halfDays: _int(json['half_days']),
        leave: _int(json['leave']),
        off: _int(json['off']),
        unmarked: _int(json['unmarked']),
        paidDays: (json['paid_days'] as num?)?.toDouble() ?? 0,
        basicPay: _int(json['basic_pay']),
        earnedBasic: _int(json['earned_basic']),
        allowances: PayLine.listOf(json['allowances']),
        deductions: PayLine.listOf(json['deductions']),
        extras: PayLine.listOf(json['extras']),
        gross: _int(json['gross']),
        totalDeductions: _int(json['total_deductions']),
        net: _int(json['net']),
        status: PayslipStatus.from(json['status'] as String?),
        paidOn: _day(json['paid_on']),
        method: json['method'] == null ? null : PaymentMethod.from(json['method'] as String),
        reference: _text(json['reference']),
        expenseId: json['expense_id'] as String?,
        note: _text(json['note']),
      );

  bool get paid => status == PayslipStatus.paid;

  /// '29.5' or '31': days paid, without a needless '.0'.
  String get paidDaysText => paidDays == paidDays.roundToDouble() ? paidDays.round().toString() : paidDays.toString();

  /// Every line paid: the basic for the days, the allowances, the extras paid.
  List<PayLine> get earnings => [
        PayLine(paidDays == daysInMonth ? 'Basic pay' : 'Basic pay ($paidDaysText of $daysInMonth days)', earnedBasic),
        ...allowances,
        for (final e in extras)
          if (e.kind == PayLineKind.earning) e,
      ];

  /// Every line taken off: the deductions, the extras taken off.
  List<PayLine> get takenOff => [
        ...deductions,
        for (final e in extras)
          if (e.kind == PayLineKind.deduction) e,
      ];
}

/// [payslips] added up: how many, paid and to pay, and the money.
({int count, int paid, int gross, int deductions, int net, int netPaid}) payrollTotals(List<Payslip> payslips) {
  var paid = 0, gross = 0, deductions = 0, net = 0, netPaid = 0;
  for (final p in payslips) {
    gross += p.gross;
    deductions += p.totalDeductions;
    net += p.net;
    if (p.paid) {
      paid++;
      netPaid += p.net;
    }
  }
  return (count: payslips.length, paid: paid, gross: gross, deductions: deductions, net: net, netPaid: netPaid);
}
