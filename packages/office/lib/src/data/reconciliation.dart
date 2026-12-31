import 'package:health_pro_core/health_pro_core.dart';

import 'office_models.dart';

// Bank reconciliation: the bank's statement beside the bank book. What the
// bank says is in CHHETRUM (Nu. 1 = 100); the book is whole Ngultrum
// (20261231000019_bank_reconciliation.sql).

int _int(Object? v) => (v as num?)?.round() ?? 0;
String? _text(Object? v) {
  final s = (v as String?)?.trim();
  return s == null || s.isEmpty ? null : s;
}

/// 'Nu. 1,250' or 'Nu. 1,250.50', from chhetrum; '- ' before it below nothing.
String formatChhetrum(int amount) {
  final whole = formatNu(amount.abs() ~/ 100);
  final part = amount.abs() % 100;
  return '${amount < 0 ? '- ' : ''}$whole${part == 0 ? '' : '.${part.toString().padLeft(2, '0')}'}';
}

/// '1250.50' or '-1,250' typed in a form, in chhetrum; null when it isn't an amount.
int? parseChhetrum(String text) {
  final t = text.replaceAll(',', '').trim();
  return RegExp(r'^-?\d{1,10}(\.\d{1,2})?$').hasMatch(t) ? (double.parse(t) * 100).round() : null;
}

/// What a line on the bank's statement is.
enum StatementKind {
  cashDeposit('cash_deposit', 'Cash deposit'),
  cashWithdrawal('cash_withdrawal', 'Cash withdrawal'),
  chequeDeposit('cheque_deposit', 'Cheque deposit'),
  chequePayment('cheque_payment', 'Cheque payment'),
  transfer('transfer', 'Bank transfer'),
  online('online', 'Online payment'),
  mobile('mobile', 'Mobile banking'),
  charges('charges', 'Bank charges'),
  interest('interest', 'Interest'),
  loan('loan', 'Loan repayment'),
  standing('standing', 'Standing instruction'),
  directDeposit('direct_deposit', 'Direct deposit'),
  returnedCheque('returned_cheque', 'Returned cheque'),
  reversal('reversal', 'Reversal'),
  other('other', 'Other');

  const StatementKind(this.value, this.label);
  final String value;
  final String label;

  static StatementKind from(String? value) => values.firstWhere((k) => k.value == value, orElse: () => other);

  /// 'cash deposit' as the template has it; null when it is none of them.
  static StatementKind? named(String label) => values.where((k) => k.label.toLowerCase() == label.trim().toLowerCase()).firstOrNull;

  /// What the bank's own words say it is.
  static StatementKind guess(String? words, {required bool isIn, bool cheque = false}) {
    final w = (words ?? '').toLowerCase();
    bool has(String pattern) => RegExp('\\b(?:$pattern)\\b').hasMatch(w);
    final byCheque = cheque || has(r'che?q(ue)?s?|chq');
    if (has('revers(al|ed)|rev|rvsl')) return reversal;
    if (byCheque && has('return(ed)?|bounced?|dishonou?red|rtn')) return returnedCheque;
    if (!isIn && has(r'charges?|chg|fees?|commission|sms')) return charges;
    if (has('interest|int')) return interest;
    if (!isIn && has('loan|emi')) return loan;
    if (has('standing instructions?|si')) return standing;
    if (byCheque) return isIn ? chequeDeposit : chequePayment;
    if (has('mbob|mpay|epay|tpay|goalpay|mobile|m-?banking|bqr|qr')) return mobile;
    if (has('online|internet|pos|card|gateway')) return online;
    if (has('cash|atm')) return isIn ? cashDeposit : cashWithdrawal;
    if (has('transfer|trf|tfr|neft|rtgs|gift')) return transfer;
    if (isIn && has('deposit')) return directDeposit;
    return other;
  }
}

/// A line of the bank's statement (office_bank_statement_lines).
class BankStatementLine {
  final String id;
  final DateTime onDay;
  final StatementKind kind;
  final String? reference;
  final String? chequeNo;
  final String? description;

  /// In chhetrum.
  final int moneyIn;
  final int moneyOut;
  final int? balance;
  final String? note;

  /// Matched by the end of the month shown; [later]: only after it.
  final String? matchId;
  final bool later;

  const BankStatementLine({
    required this.id,
    required this.onDay,
    this.kind = StatementKind.other,
    this.reference,
    this.chequeNo,
    this.description,
    this.moneyIn = 0,
    this.moneyOut = 0,
    this.balance,
    this.note,
    this.matchId,
    this.later = false,
  });

  factory BankStatementLine.fromJson(Map<String, dynamic> json) => BankStatementLine(
        id: json['id'] as String,
        onDay: BhutanTime.parseDate(json['on_day'] as String),
        kind: StatementKind.from(json['kind'] as String?),
        reference: _text(json['reference']),
        chequeNo: _text(json['cheque_no']),
        description: _text(json['description']),
        moneyIn: _int(json['money_in']),
        moneyOut: _int(json['money_out']),
        balance: (json['balance'] as num?)?.round(),
        note: _text(json['note']),
        matchId: json['match_id'] as String?,
        later: json['later'] as bool? ?? false,
      );

  int get net => moneyIn - moneyOut;
  String get title => description ?? kind.label;

  /// 'Ref J500 · Cheque 123'.
  String get numbers => [if (reference != null) 'Ref $reference', if (chequeNo != null) 'Cheque $chequeNo'].join(' · ');

  /// The bank entry that records it by itself, where there is no doubt.
  BankEntryKind? get plainEntry => switch (kind) {
        StatementKind.charges when moneyOut > 0 => BankEntryKind.charges,
        StatementKind.interest when moneyIn > 0 => BankEntryKind.interest,
        _ => null,
      };

  /// What its entry in the book most likely is.
  BankEntryKind get likelyEntry =>
      plainEntry ??
      switch (kind) {
        StatementKind.cashDeposit when moneyIn > 0 => BankEntryKind.deposit,
        StatementKind.cashWithdrawal when moneyOut > 0 => BankEntryKind.withdrawal,
        _ => moneyIn > 0 ? BankEntryKind.moneyIn : BankEntryKind.moneyOut,
      };
}

/// A bank book line, and where it stands beside the statement.
class BookLine {
  final BankLine line;
  final String? note;
  final String? matchId;
  final bool later;

  /// From before the first month reconciled: taken as already at the bank.
  final bool before;

  const BookLine(this.line, {this.note, this.matchId, this.later = false, this.before = false});

  factory BookLine.fromJson(Map<String, dynamic> json) => BookLine(BankLine.fromJson(json),
      note: _text(json['note']), matchId: json['match_id'] as String?, later: json['later'] as bool? ?? false, before: json['before'] as bool? ?? false);

  /// In chhetrum.
  int get net => line.net * 100;
  String get key => '${line.source.value}:${line.id}';
}

/// How a match was made (office_bank_matches.how).
enum MatchHow {
  auto('auto', 'Automatic'),
  manual('manual', 'By hand'),
  added('added', 'Added to the book');

  const MatchHow(this.value, this.label);
  final String value;
  final String label;

  static MatchHow from(String? value) => values.firstWhere((h) => h.value == value, orElse: () => manual);
}

class BankMatch {
  final String id;
  final MatchHow how;
  final DateTime at;
  final String? by;

  /// Statement less book, in chhetrum: under Nu. 1.
  final int rounding;
  final List<BankStatementLine> statement;
  final List<BookLine> book;

  const BankMatch({required this.id, required this.how, required this.at, this.by, this.rounding = 0, this.statement = const [], this.book = const []});

  /// The money: the statement's side, else the book's; what came in when they cancel out.
  int get net {
    final side = statement.isNotEmpty ? [for (final l in statement) l.net] : [for (final l in book) l.net];
    final sum = side.fold(0, (s, n) => s + n);
    return sum != 0 ? sum : side.where((n) => n > 0).fold(0, (s, n) => s + n);
  }

  bool get cancels => statement.isEmpty || book.isEmpty;
  DateTime get onDay => [for (final l in statement) l.onDay, for (final l in book) l.line.onDay].reduce((a, b) => a.isAfter(b) ? a : b);
  String get title => statement.firstOrNull?.title ?? book.first.line.details;
}

/// The statement's figures at the end of a month, in chhetrum (office_bank_figures).
class ReconFigures {
  final int? statement;
  final int book;

  /// In the book only: deposits not credited, cheques not presented.
  final int bookIn;
  final int bookOut;

  /// On the statement only: interest and direct deposits; charges and direct payments.
  final int bankIn;
  final int bankOut;
  final int rounding;
  final int bookOpen;
  final int bankOpen;
  final int? unexplained;

  const ReconFigures(
      {this.statement, this.book = 0, this.bookIn = 0, this.bookOut = 0, this.bankIn = 0, this.bankOut = 0, this.rounding = 0, this.bookOpen = 0, this.bankOpen = 0, this.unexplained});

  factory ReconFigures.fromJson(Map<String, dynamic> json) => ReconFigures(
        statement: (json['statement'] as num?)?.round(),
        book: _int(json['book']),
        bookIn: _int(json['book_in']),
        bookOut: _int(json['book_out']),
        bankIn: _int(json['bank_in']),
        bankOut: _int(json['bank_out']),
        rounding: _int(json['rounding']),
        bookOpen: _int(json['book_open']),
        bankOpen: _int(json['bank_open']),
        unexplained: (json['unexplained'] as num?)?.round(),
      );

  int? get difference => statement == null ? null : statement! - book;
  int? get adjustedBank => statement == null ? null : statement! + bookIn - bookOut;
  int get adjustedBook => book + bankIn - bankOut;
}

/// One account's month beside its statement (office_bank_reconciliation).
class Reconciliation {
  /// The first day reconciled; null before it is chosen.
  final DateTime? start;

  /// The last day of the last finished month.
  final DateTime? locked;
  final ReconFigures figures;
  final DateTime? finishedAt;
  final String? finishedBy;

  /// The books changed after it was finished ([finishedFigures] is how it was).
  final bool changed;
  final ReconFigures? finishedFigures;

  /// The balance the bank printed on the month's last line.
  final int? lastBalance;
  final List<BankStatementLine> statement;
  final List<BookLine> book;
  final List<BankMatch> matches;

  const Reconciliation({
    this.start,
    this.locked,
    this.figures = const ReconFigures(),
    this.finishedAt,
    this.finishedBy,
    this.changed = false,
    this.finishedFigures,
    this.lastBalance,
    this.statement = const [],
    this.book = const [],
    this.matches = const [],
  });

  factory Reconciliation.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> map(Object? v) => Map<String, dynamic>.from(v as Map);
    DateTime? day(Object? v) => v == null ? null : BhutanTime.parseDate(v as String);
    final statement = [for (final l in json['statement'] as List? ?? const []) BankStatementLine.fromJson(map(l))];
    final book = [for (final l in json['book'] as List? ?? const []) BookLine.fromJson(map(l))];
    return Reconciliation(
      start: day(json['start']),
      locked: day(json['locked']),
      figures: ReconFigures.fromJson(map(json['figures'])),
      finishedAt: json['finished_at'] == null ? null : DateTime.parse(json['finished_at'] as String),
      finishedBy: _text(json['finished_by']),
      changed: json['changed'] as bool? ?? false,
      finishedFigures: json['finished_figures'] == null ? null : ReconFigures.fromJson(map(json['finished_figures'])),
      lastBalance: (json['last_balance'] as num?)?.round(),
      statement: statement,
      book: book,
      matches: [
        for (final m in (json['matches'] as List? ?? const []).map(map))
          BankMatch(
            id: m['id'] as String,
            how: MatchHow.from(m['how'] as String?),
            at: DateTime.parse(m['at'] as String),
            by: _text(m['by']),
            rounding: _int(m['rounding']),
            statement: [for (final l in statement) if (l.matchId == m['id']) l],
            book: [for (final l in book) if (l.matchId == m['id']) l],
          ),
      ],
    );
  }

  bool get finished => finishedAt != null;

  /// On one side only at the end of the month.
  List<BankStatementLine> get bankOnly => [for (final l in statement) if (l.matchId == null) l];
  List<BookLine> get bookOnly => [for (final l in book) if (l.matchId == null && !l.before) l];

  int get unmatched => bankOnly.length + bookOnly.length;
  int get total => matches.length + unmatched;

  /// How much is matched, 0 to 1; whole when there is nothing to match.
  double get progress => total == 0 ? 1 : matches.length / total;

  /// What keeps the month from being finished; empty when it can be.
  List<String> toDo(DateTime month, DateTime today) => [
        if (monthEnd(month).isAfter(today)) '${formatMonth(month)} isn\'t over yet.',
        if (figures.statement == null) 'Give the balance the statement ends with.',
        if ((figures.unexplained ?? 0) != 0)
          '${formatChhetrum(figures.unexplained!.abs())} is unexplained: a statement line is missing or typed wrong, or the balance is.',
        if (bankOnly.where((l) => l.note == null).length case final n when n > 0)
          '${n == 1 ? '1 line is' : '$n lines are'} on the statement only: match each, add it to the book, or note why.',
      ];
}

/// A month in the summary (office_bank_months).
class ReconMonth {
  final DateTime month;
  final ReconFigures figures;
  final DateTime? finishedAt;
  final String? finishedBy;

  const ReconMonth({required this.month, required this.figures, this.finishedAt, this.finishedBy});

  factory ReconMonth.fromJson(Map<String, dynamic> json) => ReconMonth(
        month: BhutanTime.parseDate(json['month'] as String),
        figures: ReconFigures.fromJson(Map<String, dynamic>.from(json['figures'] as Map)),
        finishedAt: json['finished_at'] == null ? null : DateTime.parse(json['finished_at'] as String),
        finishedBy: _text(json['finished_by']),
      );

  String get status => finishedAt != null ? 'Finished' : (figures.statement == null ? 'Not started' : 'Open');
}

class ReconAudit {
  final DateTime at;
  final DateTime? month;
  final String action;
  final String? details;
  final String? by;

  const ReconAudit({required this.at, this.month, required this.action, this.details, this.by});

  factory ReconAudit.fromJson(Map<String, dynamic> json) => ReconAudit(
        at: DateTime.parse(json['at'] as String),
        month: json['month'] == null ? null : BhutanTime.parseDate(json['month'] as String),
        action: json['action'] as String,
        details: _text(json['details']),
        by: _text(json['by']),
      );
}

// ---------------------------------------------------------------------------
// Matching
// ---------------------------------------------------------------------------

typedef LinePair = ({BankStatementLine bank, BookLine book});

/// Letters and digits, without the zeros before a number: 'CHQ-000123' -> 'chq123'.
String _plain(String s) => s.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '').replaceAllMapped(RegExp(r'(^|[a-z])0+(?=\d)'), (m) => m[1]!);

/// The numbers in [s] that can name a payment: 3 digits or more.
Set<String> _numbers(String? s) => {
      for (final m in RegExp(r'\d{3,}').allMatches(s ?? ''))
        if (m[0]!.replaceFirst(RegExp('^0+'), '') case final n when n.length >= 2) n,
    };

bool _sameMoney(int bank, int book) => bank.sign == book.sign && (bank - book).abs() < 100;
int _days(DateTime a, DateTime b) => DateTime.utc(a.year, a.month, a.day).difference(DateTime.utc(b.year, b.month, b.day)).inDays.abs();

/// The bank and the book give the same reference, journal or cheque number.
bool sameNumber(BankStatementLine bank, BookLine book) {
  final ref = book.line.ref;
  if (ref == null) return false;
  final plain = _plain(ref);
  if (plain.length >= 3 && [bank.reference, bank.chequeNo].any((r) => r != null && _plain(r) == plain)) return true;
  final numbers = _numbers(ref);
  return numbers.intersection({..._numbers(bank.reference), ..._numbers(bank.chequeNo), for (final n in _numbers(bank.description)) if (n.length >= 5) n}).isNotEmpty;
}

/// The lines still to match: not matched, now or in a later month.
({List<BankStatementLine> bank, List<BookLine> book}) _free(Reconciliation r) => (
      bank: [for (final l in r.statement) if (l.matchId == null && !l.later) l],
      book: [for (final l in r.book) if (l.matchId == null && !l.later) l],
    );

/// Which lines are the same money. [sure] ones are matched by themselves: the
/// same amount and number, or the same amount within three days with nothing
/// else it could be. [maybe] ones (the same amount within ten days) are only
/// suggested. Lines from before the first month need the same number.
({List<LinePair> sure, List<LinePair> maybe}) findMatches(Reconciliation r) {
  final free = _free(r);
  final sure = <LinePair>[];
  final maybe = <LinePair>[];
  final usedBank = <String>{};
  final usedBook = <String>{};
  void take(List<LinePair> into, BankStatementLine b, BookLine k) {
    into.add((bank: b, book: k));
    usedBank.add(b.id);
    usedBook.add(k.key);
  }

  // Pairs that are each other's only choice.
  void only(bool Function(BankStatementLine, BookLine) fits) {
    final pairs = [
      for (final b in free.bank)
        if (!usedBank.contains(b.id))
          for (final k in free.book)
            if (!usedBook.contains(k.key) && _sameMoney(b.net, k.net) && fits(b, k)) (bank: b, book: k),
    ];
    final banks = <String, int>{};
    final books = <String, int>{};
    for (final p in pairs) {
      banks.update(p.bank.id, (n) => n + 1, ifAbsent: () => 1);
      books.update(p.book.key, (n) => n + 1, ifAbsent: () => 1);
    }
    for (final p in pairs) {
      if (banks[p.bank.id] == 1 && books[p.book.key] == 1) take(sure, p.bank, p.book);
    }
  }

  only((b, k) => sameNumber(b, k) && _days(b.onDay, k.line.onDay) <= 120);
  // Both have a number and they differ: only suggested.
  bool differ(BankStatementLine b, BookLine k) => k.line.ref != null && (b.reference != null || b.chequeNo != null) && !sameNumber(b, k);
  only((b, k) => !k.before && _days(b.onDay, k.line.onDay) <= 3 && !differ(b, k));

  final left = [
    for (final b in free.bank)
      if (!usedBank.contains(b.id))
        for (final k in free.book)
          if (!usedBook.contains(k.key) && _sameMoney(b.net, k.net) && (sameNumber(b, k) || (!k.before && _days(b.onDay, k.line.onDay) <= 10)))
            (bank: b, book: k),
  ]..sort((x, y) {
      int rank(LinePair p) => (sameNumber(p.bank, p.book) ? 0 : 1000) + _days(p.bank.onDay, p.book.line.onDay);
      return rank(x).compareTo(rank(y));
    });
  for (final p in left) {
    if (!usedBank.contains(p.bank.id) && !usedBook.contains(p.book.key)) take(maybe, p.bank, p.book);
  }
  return (sure: sure, maybe: maybe);
}

/// What looks wrong with the open lines, by line (a statement line's id, a
/// book line's key): the same money twice, or the same number for another
/// amount.
Map<String, String> findProblems(Reconciliation r) {
  final free = _free(r);
  final out = <String, String>{};
  for (final b in free.bank) {
    for (final k in free.book) {
      if (sameNumber(b, k) && !_sameMoney(b.net, k.net)) {
        out[b.id] = 'Different: the book has ${formatChhetrum(k.net.abs())} for this number';
        out[k.key] = 'Different: the bank has ${formatChhetrum(b.net.abs())} for this number';
      }
    }
  }
  // An open line beside any other of the same money, day and number.
  String bank(BankStatementLine l) => '${l.net} ${isoDay(l.onDay)} ${_plain(l.reference ?? l.chequeNo ?? l.description ?? '')}';
  String? book(BookLine l) => l.line.ref == null ? null : '${l.net} ${_plain(l.line.ref!)}';
  final banks = <String, int>{};
  final books = <String, int>{};
  for (final l in r.statement) {
    banks.update(bank(l), (n) => n + 1, ifAbsent: () => 1);
  }
  for (final l in r.book) {
    if (book(l) case final key?) books.update(key, (n) => n + 1, ifAbsent: () => 1);
  }
  for (final l in free.bank) {
    if (banks[bank(l)]! > 1) out[l.id] = 'Possible duplicate on the statement';
  }
  for (final l in free.book) {
    if ((books[book(l)] ?? 0) > 1) out[l.key] = 'Possible duplicate in the book';
  }
  return out;
}

/// Why a line is on one side only, as a reconciliation statement heads it.
String bookOnlyReason(BookLine l) => l.line.moneyIn > 0 ? 'Deposits not credited by the bank' : 'Cheques and payments not presented';

String bankOnlyReason(BankStatementLine l) => switch (l.kind) {
      StatementKind.charges => 'Bank charges not recorded',
      StatementKind.interest => l.moneyIn > 0 ? 'Interest not recorded' : 'Bank charges not recorded',
      StatementKind.returnedCheque => 'Returned cheques',
      StatementKind.reversal => 'Reversals',
      _ => l.moneyIn > 0 ? 'Direct deposits not recorded' : 'Direct payments not recorded',
    };
