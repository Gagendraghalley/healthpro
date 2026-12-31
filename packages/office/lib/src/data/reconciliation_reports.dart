import 'package:health_pro_core/health_pro_core.dart';

import 'office_models.dart';
import 'reconciliation.dart';

/// A report to download or print. A cell of a [money] column is in chhetrum;
/// the others are text or a date.
class ReconReport {
  final String title;
  final List<String> columns;
  final Set<int> money;
  final List<List<Object?>> rows;

  /// The last row is the total.
  final bool footer;

  const ReconReport({required this.title, required this.columns, this.money = const {}, required this.rows, this.footer = false});

  Spreadsheet get sheet => Spreadsheet(
        sheetName: title,
        headings: columns,
        rows: [
          for (final r in rows)
            [for (final (i, c) in r.indexed) money.contains(i) && c is int ? c / 100 : c],
        ],
      );

  /// The cells as a printed page has them.
  List<List<String>> get printed => [
        for (final r in rows)
          [
            for (final (i, c) in r.indexed)
              switch (c) { null => '', DateTime d => formatDate(d), int n when money.contains(i) => formatChhetrum(n), _ => '$c' },
          ],
      ];
}

int? _some(int amount) => amount == 0 ? null : amount;

/// [lines] under their reason, in the order the reasons first come.
Map<String, List<T>> byReason<T>(Iterable<T> lines, String Function(T) reason) {
  final out = <String, List<T>>{};
  for (final l in lines) {
    (out[reason(l)] ??= []).add(l);
  }
  return out;
}

/// The bank's balance and the book's, each brought to the same figure.
ReconReport reconciliationStatement(Reconciliation r, DateTime month) {
  final f = r.figures;
  final rows = <List<Object?>>[];
  void book(bool isIn) {
    final lines = [for (final l in r.bookOnly) if (l.line.moneyIn > 0 == isIn) l];
    for (final e in byReason(lines, bookOnlyReason).entries) {
      rows.add(['${isIn ? 'Add' : 'Less'}: ${e.key}', null, null, null, e.value.fold<int>(0, (s, l) => s + l.net)]);
      for (final l in e.value) {
        rows.add(['   ${l.line.details}${l.note == null ? '' : ' (${l.note})'}', l.line.onDay, l.line.reference, l.net, null]);
      }
    }
  }

  void bank(bool isIn) {
    final lines = [for (final l in r.bankOnly) if (l.moneyIn > 0 == isIn) l];
    for (final e in byReason(lines, bankOnlyReason).entries) {
      rows.add(['${isIn ? 'Add' : 'Less'}: ${e.key}', null, null, null, e.value.fold<int>(0, (s, l) => s + l.net)]);
      for (final l in e.value) {
        rows.add(['   ${l.title}${l.note == null ? '' : ' (${l.note})'}', l.onDay, l.numbers, l.net, null]);
      }
    }
  }

  rows.add(['Balance on the bank statement', monthEnd(month), null, null, f.statement]);
  book(true);
  book(false);
  rows.add(['Adjusted bank balance', null, null, null, f.adjustedBank]);
  rows.add(['Balance in the bank book', monthEnd(month), null, null, f.book]);
  bank(true);
  bank(false);
  if (f.rounding != 0) rows.add(['Rounding (the book is in whole Ngultrum)', null, null, null, f.rounding]);
  rows.add(['Adjusted book balance', null, null, null, f.adjustedBook + f.rounding]);
  rows.add(['Unexplained difference', null, null, null, f.unexplained]);
  return ReconReport(
      title: 'Bank Reconciliation Statement', columns: const ['Particulars', 'Date', 'Reference', 'Amount', 'Total'], money: const {3, 4}, rows: rows, footer: true);
}

bool _in(DateTime day, DateTime month) => monthOf(day) == monthOf(month);

/// The statement as the bank gave it.
ReconReport bankTransactions(Reconciliation r, DateTime month) {
  final lines = [for (final l in r.statement) if (_in(l.onDay, month)) l];
  return ReconReport(
    title: 'Bank Transaction Statement',
    columns: const ['Date', 'Particulars', 'Type', 'Reference', 'Cheque no.', 'Money out', 'Money in', 'Balance', 'Status'],
    money: const {5, 6, 7},
    rows: [
      for (final l in lines)
        [l.onDay, l.title, l.kind.label, l.reference, l.chequeNo, _some(l.moneyOut), _some(l.moneyIn), l.balance, l.matchId == null ? 'Not matched' : 'Matched'],
      if (lines.isNotEmpty)
        ['Total', null, null, null, null, lines.fold<int>(0, (s, l) => s + l.moneyOut), lines.fold<int>(0, (s, l) => s + l.moneyIn), r.figures.statement, null],
    ],
    footer: true,
  );
}

ReconReport matchedReport(Reconciliation r) => ReconReport(
      title: 'Matched Transaction Report',
      columns: const ['Match', 'Side', 'Date', 'Particulars', 'Reference', 'Money out', 'Money in', 'How', 'By'],
      money: const {5, 6},
      rows: [
        for (final (i, m) in r.matches.indexed) ...[
          for (final l in m.statement)
            ['${i + 1}', 'Bank', l.onDay, l.title, l.numbers, _some(l.moneyOut), _some(l.moneyIn), m.how.label, m.by],
          for (final l in m.book)
            ['${i + 1}', 'Book', l.line.onDay, l.line.details, l.line.reference, _some(l.line.moneyOut * 100), _some(l.line.moneyIn * 100), m.how.label, m.by],
        ],
      ],
    );

ReconReport unmatchedReport(Reconciliation r) {
  final problems = findProblems(r);
  return ReconReport(
    title: 'Unmatched Transaction Report',
    columns: const ['Only in', 'Date', 'Particulars', 'Reference', 'Money out', 'Money in', 'Why', 'To check', 'Note'],
    money: const {4, 5},
    rows: [
      for (final l in r.bankOnly)
        ['Bank statement', l.onDay, l.title, l.numbers, _some(l.moneyOut), _some(l.moneyIn), bankOnlyReason(l), problems[l.id], l.note],
      for (final l in r.bookOnly)
        ['Bank book', l.line.onDay, l.line.details, l.line.reference, _some(l.line.moneyOut * 100), _some(l.line.moneyIn * 100), bookOnlyReason(l), problems[l.key], l.note],
    ],
  );
}

ReconReport chargesReport(Reconciliation r, DateTime month) {
  final lines = [for (final l in r.statement) if (l.kind == StatementKind.charges && _in(l.onDay, month)) l];
  return ReconReport(
    title: 'Bank Charges Report',
    columns: const ['Date', 'Particulars', 'Reference', 'Amount', 'In the book'],
    money: const {3},
    rows: [
      for (final l in lines) [l.onDay, l.title, l.numbers, -l.net, l.matchId == null ? 'No' : 'Yes'],
      if (lines.isNotEmpty) ['Total', null, null, lines.fold<int>(0, (s, l) => s - l.net), null],
    ],
    footer: true,
  );
}

ReconReport monthlySummary(List<ReconMonth> months) => ReconReport(
      title: 'Monthly Reconciliation Summary',
      columns: const ['Month', 'Statement balance', 'Book balance', 'Difference', 'Unexplained', 'Status', 'Finished by', 'Finished on'],
      money: const {1, 2, 3, 4},
      rows: [
        for (final m in months)
          [formatMonth(m.month), m.figures.statement, m.figures.book, m.figures.difference, m.figures.unexplained, m.status, m.finishedBy,
            m.finishedAt == null ? null : BhutanTime.dateOnly(BhutanTime.toBhutan(m.finishedAt!))],
      ],
    );

/// What makes the statement's balance other than the book's, by reason.
ReconReport balanceDifference(Reconciliation r) {
  final f = r.figures;
  return ReconReport(
    title: 'Bank Balance Difference Report',
    columns: const ['Reason', 'Lines', 'Amount'],
    money: const {2},
    rows: [
      ['Balance on the bank statement', null, f.statement],
      ['Balance in the bank book', null, f.book],
      // In the book only: the statement is lower by what came in, higher by what went out.
      for (final e in byReason(r.bookOnly, bookOnlyReason).entries) [e.key, '${e.value.length}', -e.value.fold<int>(0, (s, l) => s + l.net)],
      for (final e in byReason(r.bankOnly, bankOnlyReason).entries) [e.key, '${e.value.length}', e.value.fold<int>(0, (s, l) => s + l.net)],
      if (f.rounding != 0) ['Rounding (the book is in whole Ngultrum)', null, f.rounding],
      if ((f.unexplained ?? 0) != 0) ['Unexplained', null, f.unexplained],
      ['Difference (statement less book)', null, f.difference],
    ],
    footer: true,
  );
}

ReconReport auditReport(List<ReconAudit> log) => ReconReport(
      title: 'Reconciliation Audit Report',
      columns: const ['When', 'Who', 'Month', 'What', 'Details'],
      rows: [
        for (final a in log)
          [formatMoment(a.at), a.by, a.month == null ? null : formatMonth(a.month!), '${a.action[0].toUpperCase()}${a.action.substring(1)}', a.details],
      ],
    );
