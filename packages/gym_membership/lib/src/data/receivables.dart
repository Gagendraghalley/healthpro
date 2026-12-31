import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import 'money.dart' show voucherSignature;
import 'receipts.dart' show receiptNumber;

/// Whose credit: what clients owe the organisation (receivables), or what it
/// owes suppliers and others (payables). The two reports are the same but
/// for these words.
enum CreditSide {
  receivable('Receivables', 'Receivable report', 'Client', 'clients', 'Receipt'),
  payable('Payables', 'Payable report', 'Supplier', 'suppliers', 'Voucher');

  const CreditSide(this.title, this.report, this.party, this.parties, this.paper);
  final String title;
  final String report;

  /// Who is on the other side, and more than one of them.
  final String party;
  final String parties;

  /// The same as a label: 'Clients'.
  String get partyMany => '${party}s';

  /// What its number is of.
  final String paper;
}

/// What was paid when it was sold or bought, of a split: how, how much, its
/// reference and its own receipt or voucher number.
typedef CreditPart = ({PaymentMethod method, int amount, String? reference, int? receiptNo});

/// Some of a credit paid later, while the rest stayed owed.
typedef CreditSince = ({PaymentMethod method, int amount, String? reference, int? receiptNo, DateTime paidAt});

/// One thing sold on a counter sale.
typedef CreditItem = ({String name, int quantity, int unitPrice, int amount});

/// One package or counter sale on credit (gym_receivables), or one expense
/// (gym_payables): whose it is, how much, by when, and when it was paid.
class CreditEntry {
  final String paymentId;
  final String venueId;
  final String branch;
  final String moduleKey;
  final String clientKey;
  final String? memberId;
  final String name;
  final String? phone;
  final String what;
  final int? receiptNo;
  final DateTime soldAt;

  /// What this line is: still owed, or paid. A credit paid bit by bit has a
  /// line for each part paid ([isPart]) and one for the rest. [total] is
  /// this line's share of the sale, so that lines add up.
  final int amount;
  final int total;

  /// The whole sale, and what of it was put on credit.
  final int wholeTotal;
  final int creditTotal;

  /// A part of a credit, paid while the rest stayed owed.
  final bool isPart;

  /// The parts paid off this credit before now.
  final List<CreditSince> since;
  final DateTime? dueOn;
  final String? note;
  final DateTime? paidAt;
  final PaymentMethod? paidMethod;
  final String? paidReference;

  /// 'package', 'sale', 'expense', 'asset' (bought) or 'repair'.
  final String kind;
  final String? memberCode;

  /// A package's days, both included.
  final DateTime? startDate;
  final DateTime? endDate;

  /// A counter sale's lines.
  final List<CreditItem> items;

  /// Before the discount, and what the discount was for (or its percent).
  final int? fullPrice;
  final String? discountNote;

  /// The asset bought or repaired.
  final String? asset;

  /// What was paid at the time, when only some went on credit.
  final List<CreditPart> parts;

  /// Who recorded it, who marked it paid, and the bank account it went through.
  final String? recordedBy;
  final String? paidBy;
  final String? bankAccount;

  /// The bank account it belongs to: the one it was paid through, or while
  /// it is owed, the one it is to be paid through. Null when there is none.
  final String? accountId;
  final String? account;

  const CreditEntry({
    required this.paymentId,
    required this.venueId,
    required this.branch,
    required this.moduleKey,
    required this.clientKey,
    required this.name,
    required this.what,
    required this.soldAt,
    required this.amount,
    required this.total,
    int? wholeTotal,
    int? creditTotal,
    this.isPart = false,
    this.since = const [],
    this.memberId,
    this.phone,
    this.receiptNo,
    this.dueOn,
    this.note,
    this.paidAt,
    this.paidMethod,
    this.paidReference,
    this.kind = '',
    this.memberCode,
    this.startDate,
    this.endDate,
    this.items = const [],
    this.fullPrice,
    this.discountNote,
    this.asset,
    this.parts = const [],
    this.recordedBy,
    this.paidBy,
    this.bankAccount,
    this.accountId,
    this.account,
  })  : wholeTotal = wholeTotal ?? total,
        creditTotal = creditTotal ?? amount;

  bool get isOwed => paidAt == null;
  bool isOverdueOn(DateTime today) => isOwed && dueOn != null && dueOn!.isBefore(today);

  /// What is still to be paid of it.
  int get owed => isOwed ? amount : 0;

  /// How much was paid when it was sold, and how much was taken off its price.
  int get paidThen => total > amount ? total - amount : 0;
  int get discount => fullPrice != null && fullPrice! > wholeTotal ? fullPrice! - wholeTotal : 0;

  /// How many days past its due day it is; 0 when it isn't.
  int daysLateOn(DateTime today) => isOverdueOn(today) ? _daysBetween(dueOn!, today) : 0;

  /// 'Package', 'Counter sale', 'Asset bought'...
  String get kindLabel => switch (kind) {
        'package' => 'Package',
        'sale' => 'Counter sale',
        'asset' => 'Asset bought',
        'repair' => 'Repair or maintenance',
        'expense' => 'Expense',
        _ => 'Credit',
      };

  /// What it was, with its asset: 'Equipment: Treadmill'.
  String get title => asset == null ? what : '$what: $asset';

  /// '1 Dec 2026 to 31 Dec 2026'.
  String? get packageDays => startDate == null || endDate == null ? null : '${formatDate(startDate!)} to ${formatDate(endDate!)}';

  /// 'Nu. 500 by Cash (JRN 9), Nu. 100 by Bank transfer': what was paid then.
  String? get paidThenText => parts.isEmpty
      ? (paidThen > 0 ? formatNu(paidThen) : null)
      : [for (final p in parts) '${formatNu(p.amount)} by ${p.method.label}${p.reference == null ? '' : ' (${p.reference})'}'].join(', ');

  /// 'Part of Nu. 1,500 on credit'; 'Nu. 700 of Nu. 1,500 on credit paid
  /// since: Nu. 700 on 31 Dec 2026 by Cash'. Null for one never paid in parts.
  String? get sinceText => isPart
      ? 'Part of ${formatNu(creditTotal)} on credit'
      : since.isEmpty
          ? null
          : '${formatNu(since.fold(0, (n, p) => n + p.amount))} of ${formatNu(creditTotal)} on credit paid before: '
              '${[for (final p in since) '${formatNu(p.amount)} on ${formatDate(BhutanTime.toBhutan(p.paidAt))} by ${p.method.label}'].join(', ')}';

  /// The Bhutan day it was sold.
  DateTime get soldOn => BhutanTime.dateOnly(BhutanTime.toBhutan(soldAt));

  /// 'Paid 5 Dec 2026 by Cash', 'Overdue since 1 Dec 2026', 'Due 15 Jan 2027', 'Owed'.
  String statusOn(DateTime today) => !isOwed
      ? 'Paid ${formatDate(BhutanTime.toBhutan(paidAt!))} by ${(paidMethod ?? PaymentMethod.other).label}'
      : dueOn == null
          ? 'Owed'
          : isOverdueOn(today)
              ? 'Overdue since ${formatDate(dueOn!)}, ${detailCount(daysLateOn(today), 'day')}'
              : 'Due ${formatDate(dueOn!)}';

  factory CreditEntry.fromJson(Map<String, dynamic> json) => CreditEntry(
        paymentId: json['payment_id'] as String,
        venueId: json['venue_id'] as String,
        branch: json['branch'] as String,
        moduleKey: json['module_key'] as String,
        clientKey: json['client_key'] as String,
        memberId: json['member_id'] as String?,
        name: json['name'] as String,
        phone: json['phone'] as String?,
        what: json['what'] as String,
        receiptNo: (json['receipt_no'] as num?)?.toInt(),
        soldAt: DateTime.parse(json['sold_at'] as String),
        amount: (json['amount'] as num).toInt(),
        total: (json['total'] as num).toInt(),
        wholeTotal: (json['whole_total'] as num?)?.toInt(),
        creditTotal: (json['credit_total'] as num?)?.toInt(),
        isPart: json['part_of'] != null,
        since: [
          for (final p in (json['paid_since'] as List? ?? const []).cast<Map>())
            (
              method: PaymentMethod.from(p['method'] as String),
              amount: (p['amount'] as num).toInt(),
              reference: p['reference'] as String?,
              receiptNo: (p['receipt_no'] as num?)?.toInt(),
              paidAt: DateTime.parse(p['paid_at'] as String),
            ),
        ],
        dueOn: json['due_on'] == null ? null : BhutanTime.parseDate(json['due_on'] as String),
        note: json['note'] as String?,
        paidAt: json['paid_at'] == null ? null : DateTime.parse(json['paid_at'] as String),
        paidMethod: json['paid_method'] == null ? null : PaymentMethod.from(json['paid_method'] as String),
        paidReference: json['paid_reference'] as String?,
        kind: json['kind'] as String? ?? '',
        memberCode: json['member_code'] as String?,
        startDate: json['start_date'] == null ? null : BhutanTime.parseDate(json['start_date'] as String),
        endDate: json['end_date'] == null ? null : BhutanTime.parseDate(json['end_date'] as String),
        items: [
          for (final i in (json['items'] as List? ?? const []).cast<Map>())
            (
              name: i['name'] as String,
              quantity: (i['quantity'] as num).toInt(),
              unitPrice: (i['unit_price'] as num).toInt(),
              amount: (i['amount'] as num).toInt(),
            ),
        ],
        fullPrice: (json['full_price'] as num?)?.toInt(),
        discountNote: json['discount_note'] as String?,
        asset: json['asset'] as String?,
        parts: [
          for (final p in (json['parts'] as List? ?? const []).cast<Map>())
            (
              method: PaymentMethod.from(p['method'] as String),
              amount: (p['amount'] as num).toInt(),
              reference: p['reference'] as String?,
              receiptNo: (p['receipt_no'] as num?)?.toInt(),
            ),
        ],
        recordedBy: json['recorded_by'] as String?,
        paidBy: json['paid_by'] as String?,
        bankAccount: json['bank_account'] as String?,
        accountId: json['account_id'] as String?,
        account: json['account'] as String?,
      );
}

/// Whole days from [a] to [b], both dates alone.
int _daysBetween(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// Where what is owed stands: not due yet, or how late it is.
enum CreditAge {
  noDate('No date agreed'),
  notDue('Not due yet'),
  week('1 to 7 days late'),
  month('8 to 30 days late'),
  older('More than 30 days late');

  const CreditAge(this.label);
  final String label;

  static CreditAge of(CreditEntry e, DateTime today) => e.dueOn == null
      ? noDate
      : switch (e.daysLateOn(today)) {
          0 => notDue,
          <= 7 => week,
          <= 30 => month,
          _ => older,
        };
}

/// A client and all they took on credit, latest first.
class ClientCredit {
  final String key;
  final List<CreditEntry> entries;

  const ClientCredit(this.key, this.entries);

  String get name => entries.first.name;
  String? get phone => entries.map((e) => e.phone).whereType<String>().firstOrNull;
  int get total => entries.fold(0, (n, e) => n + e.amount);

  /// What all of it cost, and how much of that was paid at the time.
  int get bought => entries.fold(0, (n, e) => n + e.amount + e.paidThen);
  int get paidThen => entries.fold(0, (n, e) => n + e.paidThen);
  int get owing => entries.where((e) => e.isOwed).length;
  int get owed => entries.where((e) => e.isOwed).fold(0, (n, e) => n + e.amount);
  int get paid => total - owed;

  /// Of what they took on credit, how much is paid: 0 to 1.
  double get paidShare => total == 0 ? 1 : paid / total;
  int overdueOn(DateTime today) => entries.where((e) => e.isOverdueOn(today)).fold(0, (n, e) => n + e.amount);

  /// The earliest day something of it is due.
  DateTime? get nextDue {
    final days = [for (final e in entries) if (e.isOwed && e.dueOn != null) e.dueOn!]..sort();
    return days.firstOrNull;
  }
}

/// [entries] by client, who owes the most first.
List<ClientCredit> clientCredits(Iterable<CreditEntry> entries) {
  final byClient = <String, List<CreditEntry>>{};
  for (final e in entries) {
    (byClient[e.clientKey] ??= []).add(e);
  }
  return [for (final c in byClient.entries) ClientCredit(c.key, c.value)]
    ..sort((a, b) => a.owed != b.owed ? b.owed.compareTo(a.owed) : a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

/// One bank account's credits: [id] is empty for those in none.
typedef AccountCredits = ({String id, String label, List<CreditEntry> entries});

/// [entries] by bank account, by its name, those in none last.
List<AccountCredits> creditsByAccount(Iterable<CreditEntry> entries) {
  final by = <String, List<CreditEntry>>{};
  for (final e in entries) {
    (by[e.accountId ?? ''] ??= []).add(e);
  }
  return [for (final a in by.entries) (id: a.key, label: a.value.first.account ?? 'No bank account', entries: a.value)]
    ..sort((a, b) => a.id.isEmpty != b.id.isEmpty ? (a.id.isEmpty ? 1 : -1) : a.label.compareTo(b.label));
}

/// Every client of each account, the account first in each row: [clients]
/// as [receivablesSheet] has them, account by account.
Spreadsheet accountsSheet(List<(String, List<ClientCredit>)> accounts, DateTime today, {CreditSide side = CreditSide.receivable}) => Spreadsheet(
      sheetName: side.title,
      headings: ['Bank account', ...receivablesSheet(const [], today, side: side).headings],
      rows: [
        for (final (account, clients) in accounts)
          for (final row in receivablesSheet(clients, today, side: side).rows) [account, ...row],
      ],
    );

/// Every client as a sheet: what they took, paid, owe, and by when.
Spreadsheet receivablesSheet(List<ClientCredit> clients, DateTime today, {CreditSide side = CreditSide.receivable}) => Spreadsheet(
      sheetName: side.title,
      headings: [side.party, 'Mobile', 'Credits', 'Not paid yet', 'Bought in all (Nu.)', 'Paid at the time (Nu.)', 'On credit (Nu.)', 'Paid (Nu.)', 'Outstanding (Nu.)', 'Overdue (Nu.)', 'Next due'],
      rows: [
        for (final c in clients)
          [c.name, c.phone, c.entries.length, c.owing, c.bought, c.paidThen, c.total, c.paid, c.owed, c.overdueOn(today), c.nextDue == null ? null : formatDate(c.nextDue!)],
      ],
    );

/// One client's report as a sheet: each credit with all its details, oldest first, and the total.
Spreadsheet clientReportSheet(ClientCredit client, DateTime today, {CreditSide side = CreditSide.receivable}) =>
    creditsSheet(client.entries, today, side: side, sheetName: side.report);

/// [entries] as a sheet, every detail in its own column, oldest first, and the total.
Spreadsheet creditsSheet(List<CreditEntry> entries, DateTime today, {CreditSide side = CreditSide.receivable, String? sheetName}) {
  final receivable = side == CreditSide.receivable;
  int sum(int Function(CreditEntry) of) => entries.fold(0, (n, e) => n + of(e));
  return Spreadsheet(
    sheetName: sheetName ?? side.title,
    headings: [
      'Date', '${side.paper} No.', side.party, 'Mobile', 'Branch', 'Kind', 'For', if (receivable) 'Package days', 'Total (Nu.)',
      'Paid at the time (Nu.)', 'How', 'On credit (Nu.)', 'Outstanding (Nu.)', 'Due', 'Days late', 'Status', 'Paid on', 'Paid with',
      'Reference', 'Account', 'Note', 'Recorded by', 'Marked paid by',
    ],
    rows: [
      for (final e in entries.reversed)
        [
          formatDate(e.soldOn), e.receiptNo == null ? null : receiptNumber(e.receiptNo!), e.name, e.phone, e.branch, e.kindLabel, e.title,
          if (receivable) e.packageDays, e.total, e.paidThen, e.parts.isEmpty ? null : e.paidThenText, e.amount, e.owed,
          e.dueOn == null ? null : formatDate(e.dueOn!), e.daysLateOn(today), e.statusOn(today),
          e.paidAt == null ? null : formatDate(BhutanTime.toBhutan(e.paidAt!)), e.paidAt == null ? null : (e.paidMethod ?? PaymentMethod.other).label,
          e.paidReference, e.account, e.note, e.recordedBy, e.paidBy,
        ],
      [
        'Total', null, null, null, null, null, null, if (receivable) null, sum((e) => e.total), sum((e) => e.paidThen), null, sum((e) => e.amount),
        sum((e) => e.owed), null, null, null, null, null, null, null, null, null, null,
      ],
    ],
  );
}

/// What [client] still owes [place], as a WhatsApp message.
String clientReportMessage(String place, ClientCredit client, DateTime today) => [
      '*$place*',
      'Outstanding for ${client.name}, ${formatDate(today)}',
      '',
      for (final e in client.entries.reversed)
        if (e.isOwed) '${formatDate(e.soldOn)} · ${e.what}: ${formatNu(e.amount)} (${e.statusOn(today)})',
      '',
      '*To pay: ${formatNu(client.owed)}*',
      'Thank you!',
    ].join('\n');

/// [client]'s report as a page to print.
String clientReportHtml(String place, ClientCredit client, DateTime today, String period, {CreditSide side = CreditSide.receivable}) {
  String e(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
  // Under what it was: its days, branch, how the first part was paid, how it was settled, and the note.
  String about(CreditEntry c) {
    final lines = [
      [c.kindLabel, c.branch, if (c.packageDays != null) c.packageDays!].join(' · '),
      if (c.account != null) 'Bank account: ${c.account}',
      if (c.parts.isNotEmpty) 'Paid at the time: ${c.paidThenText}',
      if (c.sinceText != null) c.sinceText!,
      if (c.paidReference != null) 'Payment reference: ${c.paidReference}',
      if ((c.note ?? '').isNotEmpty) c.note!,
    ];
    return '<div class="muted small">${lines.map(e).join('<br>')}</div>';
  }

  final rows = [
    for (final c in client.entries.reversed)
      '<tr><td>${e(formatDate(c.soldOn))}</td><td>${c.receiptNo == null ? '' : receiptNumber(c.receiptNo!)}</td><td>${e(c.title)}${about(c)}</td>'
          '<td class="n">${e(formatNu(c.total))}</td><td class="n">${e(formatNu(c.paidThen))}</td><td class="n">${e(formatNu(c.amount))}</td><td>${e(c.statusOn(today))}</td><td class="n">${e(formatNu(c.isOwed ? c.amount : 0))}</td></tr>',
  ].join();
  return '''<!doctype html><html><head><meta charset="utf-8"><title>${e('${side.report} ${client.name}')}</title>
<style>
  body { font-family: -apple-system, "Segoe UI", Roboto, Arial, sans-serif; color: #0B1530; margin: 28px; font-size: 13px; }
  h1 { font-size: 20px; margin: 10px 0 2px; } .muted { color: #5B6478; } .small { font-size: 11px; margin-top: 2px; } td { vertical-align: top; } .who { margin: 16px 0; font-size: 15px; }
  table { width: 100%; border-collapse: collapse; } th, td { text-align: left; padding: 7px 8px; border-bottom: 1px solid #D8DEE9; }
  th { border-bottom: 2px solid #0B1530; } .n { text-align: right; white-space: nowrap; } tfoot td { font-weight: 800; border-top: 2px solid #0B1530; }
</style></head><body>
${printLogoImg(heightMm: 11)}<h1>${side.report}</h1><div class="muted">${e('$place · $period · as of ${formatDate(today)}')}</div>
<div class="who"><b>${e(client.name)}</b>${client.phone == null ? '' : ' · ${e(formatPhone(client.phone!))}'}</div>
<table><thead><tr><th>Date</th><th>${side.paper}</th><th>For</th><th class="n">Total</th><th class="n">Paid at the time</th><th class="n">On credit</th><th>Status</th><th class="n">Outstanding</th></tr></thead>
<tbody>$rows</tbody><tfoot><tr><td colspan="3">Total</td><td class="n">${e(formatNu(client.bought))}</td><td class="n">${e(formatNu(client.paidThen))}</td><td class="n">${e(formatNu(client.total))}</td><td></td><td class="n">${e(formatNu(client.owed))}</td></tr></tfoot></table>
</body></html>''';
}

/// [c]'s voucher from [place], to print: for a client's credit, a receivable
/// voucher while it is owed and a receipt voucher once paid; for a payable, a
/// payable voucher, then a payment voucher.
PrintedReceipt creditVoucher(String place, CreditEntry c, CreditSide side) {
  final receivable = side == CreditSide.receivable;
  return PrintedReceipt(
    place: place,
    title: c.isOwed ? (receivable ? 'Receivable voucher' : 'Payable voucher') : (receivable ? 'Receipt voucher' : 'Payment voucher'),
    numberLabel: 'Voucher No.',
    number: c.receiptNo == null ? '-' : receiptNumber(c.receiptNo!),
    at: c.paidAt ?? c.soldAt,
    withTime: receivable || c.paidAt != null,
    details: [
      (switch ((receivable, c.isOwed)) {
        (true, true) => 'To be received from',
        (true, false) => 'Received from',
        (false, true) => 'Owed to',
        (false, false) => 'Paid to',
      }, c.name),
      if (c.phone != null) ('Phone', formatPhone(c.phone!)),
      if (c.memberCode != null) ('Member code', c.memberCode!),
      ('For', c.title),
      if (c.packageDays != null) ('Package days', c.packageDays!),
      ('Branch', c.branch),
      if (c.paidAt != null) (receivable ? 'Sold on' : 'Bought on', formatDate(c.soldOn)),
      if (c.wholeTotal > c.amount) ('Out of', formatNu(c.wholeTotal)),
      if (c.paidThenText != null) ('Paid at the time', c.paidThenText!),
      if (c.sinceText != null) ('Credit', c.sinceText!),
      if ((c.note ?? '').isNotEmpty) ('Note', c.note!),
    ],
    totalLabel: 'Amount',
    total: c.amount,
    payment: [
      if (c.isOwed)
        ('To be paid by', c.dueOn == null ? '-' : formatDate(c.dueOn!))
      else
        ('Paid with', (c.paidMethod ?? PaymentMethod.other).label),
      if (c.paidReference != null) ('Reference', c.paidReference!),
      if (c.account != null && (c.isOwed || c.bankAccount != null)) ('Bank account', c.account!),
      if (c.recordedBy != null) ('Recorded by', c.recordedBy!),
    ],
    note: c.isOwed ? 'On credit: not paid yet' : null,
    footer: receivable ? 'Thank you!' : voucherSignature,
  );
}

/// What the organisation owes, and has paid off, at the branches whose income they see.
final gymPayablesProvider = FutureProvider.autoDispose.family<List<CreditEntry>, String>((ref, venueId) async {
  final rows = await ref.watch(supabaseProvider).rpc('gym_payables', params: {'venue_id': venueId}) as List;
  return [for (final r in rows) CreditEntry.fromJson(Map<String, dynamic>.from(r as Map))];
});

/// Every credit of the organisation, read afresh each time it is opened, at the branches whose income they see.
final gymReceivablesProvider = FutureProvider.autoDispose.family<List<CreditEntry>, String>((ref, venueId) async {
  final rows = await ref.watch(supabaseProvider).rpc('gym_receivables', params: {'venue_id': venueId}) as List;
  return [for (final r in rows) CreditEntry.fromJson(Map<String, dynamic>.from(r as Map))];
});
