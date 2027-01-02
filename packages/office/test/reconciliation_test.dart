import 'package:archive/archive.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:office/office.dart';
import 'package:office/src/screens/bank_screens.dart';

const _venueId = '11111111-2222-3333-4444-555555555555';
final _month = monthOf(BhutanTime.today());
DateTime _day(int d) => DateTime(_month.year, _month.month - 1, d);

BankStatementLine _said(String id, int net, {int day = 5, String? ref, String? cheque, String? text, StatementKind kind = StatementKind.other, String? match, String? note}) =>
    BankStatementLine(
        id: id, onDay: _day(day), moneyIn: net > 0 ? net : 0, moneyOut: net < 0 ? -net : 0, reference: ref, chequeNo: cheque, description: text ?? id, kind: kind, matchId: match, note: note);

BookLine _booked(String id, int net, {int day = 5, String? ref, bool before = false, String? match, BankLineSource source = BankLineSource.entry}) => BookLine(
    BankLine(
        id: id, source: source, kind: net > 0 ? 'deposit' : 'withdrawal', onDay: _day(day), details: 'Book $id', moneyIn: net > 0 ? net : 0, moneyOut: net < 0 ? -net : 0, ref: ref),
    before: before,
    matchId: match);

/// The example of the client's notes: the bank 250,000, the book 245,000.
final _example = Reconciliation(
  start: _day(1),
  figures: const ReconFigures(
      statement: 25000000, book: 24500000, bookIn: 300000, bookOut: 750000, bankIn: 70000, bankOut: 20050, rounding: 50, bookOpen: 2, bankOpen: 2, unexplained: 0),
  statement: [
    _said('int', 70000, text: 'Interest', kind: StatementKind.interest),
    _said('sms', -20050, text: 'SMS charges', kind: StatementKind.charges),
    _said('m', 150000, text: 'Transfer Tashi', match: 'x'),
  ],
  book: [_booked('dep', 3000, day: 28), _booked('chq', -7500, day: 27, ref: '000456'), _booked('k', 1500, match: 'x')],
  matches: [
    BankMatch(id: 'x', how: MatchHow.auto, at: DateTime(2026, 12, 1), by: 'Dawa', statement: [_said('m', 150000, text: 'Transfer Tashi')], book: [_booked('k', 1500)]),
  ],
);

class _FakeRepo extends Fake implements OfficeRepository {
  final done = <String>[];
  List<Map<String, dynamic>>? imported;

  @override
  Future<void> addToBook(String lineId, Map<String, dynamic> details) async => done.add('add $lineId ${details['kind']}');

  @override
  Future<void> matchLines(String accountId, List<({List<BankStatementLine> bank, List<BookLine> book})> groups, {required MatchHow how}) async =>
      done.add('${how.value} ${[for (final g in groups) '${[for (final l in g.bank) l.id].join('+')}=${[for (final l in g.book) l.line.id].join('+')}'].join(' ')}');

  @override
  Future<void> noteLine(String accountId, String lineId, String note, {BankLineSource? source}) async => done.add('note $lineId: $note');

  @override
  Future<void> undoMatch(String matchId) async => done.add('undo $matchId');

  @override
  Future<void> finishMonth(String accountId, DateTime month) async => done.add('finish ${isoDay(month)}');

  @override
  Future<void> startReconciling(String accountId, DateTime month) async => done.add('start ${isoDay(month)}');

  @override
  Future<({int added, int skipped})> importStatement(String accountId, List<Map<String, dynamic>> lines) async {
    imported = lines;
    return (added: lines.length, skipped: 0);
  }
}

void main() {
  test('chhetrum read and typed', () {
    expect([formatChhetrum(125050), formatChhetrum(-100000), formatChhetrum(5)], ['Nu. 1,250.50', '- Nu. 1,000', 'Nu. 0.05']);
    expect([parseChhetrum('1,250.5'), parseChhetrum('-3'), parseChhetrum('1.234'), parseChhetrum('x')], [125050, -300, null, null]);
  });

  test('the bank\'s words say what a line is', () {
    StatementKind guess(String w, {bool isIn = false, bool cheque = false}) => StatementKind.guess(w, isIn: isIn, cheque: cheque);
    expect([
      guess('CASH DEP THIMPHU', isIn: true), guess('ATM WDL'), guess('CHQ 123', isIn: true), guess('To Pema', cheque: true), guess('Fund TRF'), guess('POS purchase'),
      guess('mBoB transfer', isIn: true), guess('SMS charges'), guess('Int. credited', isIn: true), guess('Loan EMI'), guess('Standing instruction rent'),
      guess('Deposit by Karma', isIn: true), guess('CHQ returned unpaid'), guess('Reversal of 88'), guess('Bhutan Power'),
    ], StatementKind.values);
  });

  group('matching', () {
    ({List<String> sure, List<String> maybe}) find(List<BankStatementLine> bank, List<BookLine> book) {
      final f = findMatches(Reconciliation(statement: bank, book: book));
      String name(LinePair p) => '${p.bank.id}=${p.book.line.id}';
      return (sure: [for (final p in f.sure) name(p)], maybe: [for (final p in f.maybe) name(p)]);
    }

    test('by number whatever the zeros and the words, else the only one of its amount in three days', () {
      final f = find(
        [_said('a', -30000, day: 25, cheque: '000123'), _said('b', 50000, ref: 'JRNL 55501'), _said('c', 7000, day: 12), _said('d', 1050, text: 'fee 987654 x')],
        [_booked('1', -300, day: 2, ref: 'CHQ-123'), _booked('2', 500, day: 20, ref: '55501'), _booked('3', 70, day: 10), _booked('4', 11, ref: '987654')],
      );
      expect((f.sure..sort()).join(' '), 'a=1 b=2 c=3 d=4');
    });

    test('two it could be, another number, or days apart: only suggested', () {
      final f = find([_said('a', 5000), _said('b', 6000, ref: '111'), _said('c', 8000, day: 20)],
          [_booked('1', 50), _booked('2', 50, day: 6), _booked('3', 60, ref: '222'), _booked('4', 80, day: 12)]);
      expect(f.sure, isEmpty);
      expect((f.maybe..sort()).join(' '), 'a=1 b=3 c=4');
    });

    test('never the other way, another amount, a matched line, or one from before the start without its number', () {
      final f = find([_said('a', 5000), _said('b', 9000), _said('c', -100, match: 'x'), _said('d', 3000)],
          [_booked('1', -50), _booked('2', 91), _booked('3', -1), _booked('4', 30, before: true)]);
      expect([...f.sure, ...f.maybe], isEmpty);
    });

    test('duplicates and different amounts are pointed out', () {
      final p = findProblems(Reconciliation(
        statement: [_said('a', 5000, ref: '900'), _said('b', 5000, ref: '900'), _said('c', 7000, ref: '901')],
        book: [_booked('1', 75, ref: '901'), _booked('2', 20, ref: '902'), _booked('3', 20, day: 9, ref: '902')],
      ));
      expect(p, {
        'a': 'Possible duplicate on the statement', 'b': 'Possible duplicate on the statement',
        'c': 'Different: the book has Nu. 75 for this number', 'entry:1': 'Different: the bank has Nu. 70 for this number',
        'entry:2': 'Possible duplicate in the book', 'entry:3': 'Possible duplicate in the book',
      });
    });
  });

  test('what keeps a month from being finished', () {
    const good = Reconciliation(figures: ReconFigures(statement: 100, unexplained: 0));
    expect(good.toDo(DateTime(2026, 12), DateTime(2026, 12, 31)), isEmpty, reason: 'on its last day');
    expect(good.toDo(DateTime(2026, 12), DateTime(2026, 12, 30)), ['December 2026 isn\'t over yet.']);
    expect(_example.toDo(DateTime(2026, 11), DateTime(2026, 12, 31)).single, startsWith('2 lines are on the statement only'));
    expect(const Reconciliation().toDo(DateTime(2026, 11), DateTime(2026, 12, 31)).single, startsWith('Give the balance'));
  });

  group('reports', () {
    test('the reconciliation statement brings both balances to one figure', () {
      final r = reconciliationStatement(_example, _day(1));
      final totals = {for (final row in r.rows) if (row[4] != null) row[0]: row[4]};
      expect(totals, {
        'Balance on the bank statement': 25000000,
        'Add: Deposits not credited by the bank': 300000,
        'Less: Cheques and payments not presented': -750000,
        'Adjusted bank balance': 24550000,
        'Balance in the bank book': 24500000,
        'Add: Interest not recorded': 70000,
        'Less: Bank charges not recorded': -20050,
        'Rounding (the book is in whole Ngultrum)': 50,
        'Adjusted book balance': 24550000,
        'Unexplained difference': 0,
      });
      expect(r.sheet.rows.first.last, 250000.0, reason: 'Ngultrum in Excel');
    });

    test('the difference report adds up to the difference', () {
      final rows = balanceDifference(_example).rows;
      expect(rows.sublist(2, rows.length - 1).fold<int>(0, (s, r) => s + (r[2]! as int)), rows.last[2]);
      expect(rows.last[2], 500000);
    });

    test('every report fits its columns and Excel\'s sheet names', () {
      final all = [
        reconciliationStatement(_example, _day(1)), bankTransactions(_example, _day(1)), matchedReport(_example), unmatchedReport(_example), chargesReport(_example, _day(1)),
        monthlySummary([ReconMonth(month: _day(1), figures: _example.figures)]), balanceDifference(_example),
        auditReport([ReconAudit(at: DateTime(2026), action: 'finished', by: 'Dawa')]),
      ];
      for (final r in all) {
        expect(r.title.length, lessThanOrEqualTo(31), reason: r.title);
        expect(r.rows, isNotEmpty, reason: r.title);
        expect(r.rows.every((row) => row.length == r.columns.length), isTrue, reason: r.title);
        expect(r.printed.length, r.rows.length);
        r.sheet.toXlsx();
      }
    });
  });

  group('the page', () {
    final account = BankAccount(
        id: 'bob', bank: BhutanBank.bob, accountName: 'Peak Fitness', accountNumber: '200123456789', openingBalance: 0, openingOn: _day(1), receivesTransfers: true);

    Future<void> show(WidgetTester tester, Reconciliation r, _FakeRepo repo, {Size size = const Size(1280, 1600), bool dark = false, XFile Function()? file}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: [
          currentUserIdProvider.overrideWithValue('u1'),
          myVenuesProvider.overrideWith((ref) async => [
                MyVenue(Venue.fromJson(const {'id': _venueId, 'type': 'gym', 'name': 'Peak', 'dzongkhag': 'Thimphu', 'verification_status': 'verified', 'created_at': '2026-11-01T00:00:00Z'}), VenueRole.owner, organisationName: 'Peak Fitness'),
              ]),
          bankBalancesProvider.overrideWith((ref, id) async => BankBalances(accounts: [BankAccountSummary(account: account, balance: 245000)])),
          reconciliationProvider.overrideWith((ref, q) async => r),
          officeRepositoryProvider.overrideWithValue(repo),
          if (file != null) pickExcelFileProvider.overrideWithValue(() async => file()),
        ],
        child: MaterialApp(theme: dark ? AppTheme.dark : AppTheme.light, home: const Scaffold(body: ReconcileScreen(venueId: _venueId))),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('I imports the statement, D and F in its window', (tester) async {
      var chosen = 0;
      for (final width in [1000.0, 1280.0]) {
        await show(tester, _example, _FakeRepo(), size: Size(width, 1600), file: () {
          chosen++;
          return XFile.fromData(Uint8List(0), name: 'empty.xlsx');
        });
        expect(find.byWidgetPredicate((w) => w is Keycaps && w.keys == 'I'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$width');
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.keyI, character: 'i');
      await tester.pumpAndSettle();
      expect(find.text('Import a bank statement'), findsOneWidget);
      for (final keys in ['D', 'F']) {
        expect(find.descendant(of: find.byType(ImportDialog), matching: find.byWidgetPredicate((w) => w is Keycaps && w.keys == keys)), findsOneWidget, reason: keys);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.keyI, character: 'i');
      await tester.pumpAndSettle();
      expect(find.text('Import a bank statement'), findsOneWidget, reason: 'once: the window is over the page');
      await tester.runAsync(() => tester.sendKeyEvent(LogicalKeyboardKey.keyF, character: 'f'));
      await tester.pumpAndSettle();
      expect(chosen, 1);
    });

    for (final (size, dark) in [(const Size(390, 1800), false), (const Size(390, 1800), true), (const Size(1280, 1600), true)]) {
      testWidgets('fits ${size.width.toInt()} wide${dark ? ', dark' : ''}, with each card\'s details', (tester) async {
        await show(tester, _example, _FakeRepo(), size: size, dark: dark);
        expect(find.text('Nu. 250,000'), findsOneWidget);
        expect(find.text('Nu. 5,000'), findsWidgets);
        for (final card in ['Bank statement balance', 'Bank book balance', 'Unmatched', 'Reports']) {
          final tool = find.byTooltip(card);
          await tester.tap(tool.evaluate().isEmpty ? find.text(card).first : tool);
          await tester.pumpAndSettle();
          expect(find.byType(Dialog), findsOneWidget, reason: card);
          expect(tester.takeException(), isNull, reason: card);
          await tester.tapAt(const Offset(2, 2));
          await tester.pumpAndSettle();
        }
      });
    }

    testWidgets('its four cards are two a row below 1300', (tester) async {
      for (final (width, oneRow) in [(1000.0, false), (1299.0, false), (1300.0, true)]) {
        await show(tester, _example, _FakeRepo(), size: Size(width, 1600));
        double top(String card) => tester.getTopLeft(find.widgetWithText(PosStat, card)).dy;
        expect(top('Bank statement balance'), top('Bank book balance'), reason: '$width');
        expect(top('Unmatched') == top('Bank statement balance'), oneRow, reason: '$width');
      }
    });

    testWidgets('charges and interest go into the book together', (tester) async {
      final repo = _FakeRepo();
      await show(tester, _example, repo);
      await tester.tap(find.text('Add charges and interest (2)'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
      expect(repo.done, ['add int interest', 'add sms charges']);
    });

    testWidgets('one bank line is matched to two of the book, only when they add up', (tester) async {
      final repo = _FakeRepo();
      await show(tester, Reconciliation(start: _day(1), statement: [_said('both', 25000)], book: [_booked('1', 100), _booked('2', 150)]), repo);
      await tester.tap(find.text('both'));
      await tester.pumpAndSettle();
      bool on() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Match')).onPressed != null;
      final dialog = find.byType(Dialog);
      await tester.tap(find.descendant(of: dialog, matching: find.text('Book 1')));
      await tester.pumpAndSettle();
      expect(on(), isFalse);
      expect(find.textContaining('Nu. 150 apart'), findsOneWidget);
      await tester.tap(find.descendant(of: dialog, matching: find.text('Book 2')));
      await tester.pumpAndSettle();
      expect(on(), isTrue);
      await tester.tap(find.widgetWithText(FilledButton, 'Match'));
      await tester.pumpAndSettle();
      expect(repo.done, ['manual both=1+2']);
    });

    testWidgets('Ctrl S saves the note while it is typed, and Ctrl Enter still matches', (tester) async {
      final repo = _FakeRepo();
      await show(tester, Reconciliation(start: _day(1), statement: [_said('both', 25000)], book: [_booked('1', 100), _booked('2', 150)]), repo);
      Future<void> ctrl(LogicalKeyboardKey key) async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(key);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
      }

      final dialog = find.byType(Dialog);
      await tester.tap(find.text('both'));
      await tester.pumpAndSettle();
      await tester.enterText(find.descendant(of: dialog, matching: find.widgetWithText(TextField, 'Note')), 'Asked the bank');
      await ctrl(LogicalKeyboardKey.enter);
      expect(repo.done, isEmpty, reason: 'nothing ticked to match');
      await ctrl(LogicalKeyboardKey.keyS);
      expect(repo.done, ['note both: Asked the bank']);

      await tester.tap(find.text('both'));
      await tester.pumpAndSettle();
      for (final b in ['Book 1', 'Book 2']) {
        await tester.tap(find.descendant(of: dialog, matching: find.text(b)));
        await tester.pumpAndSettle();
      }
      await ctrl(LogicalKeyboardKey.enter);
      expect(repo.done.last, 'manual both=1+2');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Del undoes a match, once they are sure', (tester) async {
      final repo = _FakeRepo();
      await show(tester, _example, repo);
      await tester.tap(find.widgetWithText(PosCategoryTab, 'Matched'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transfer Tashi').first);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(find.text('Undo this match?'), findsOneWidget);
      expect(repo.done, isEmpty, reason: 'asked first');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(repo.done, ['undo x']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a direct deposit is added through the bank book\'s own form, its day and money the bank\'s', (tester) async {
      final repo = _FakeRepo();
      await show(tester, Reconciliation(start: _day(1), statement: [_said('gift', 25050, text: 'From Karma')]), repo);
      await tester.tap(find.text('From Karma'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add to the book'));
      await tester.pumpAndSettle();
      expect(find.textContaining('to the nearest Ngultrum'), findsOneWidget);
      expect(find.text('Bank charges'), findsNothing, reason: 'money in only');
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
      expect(repo.done, ['add gift money_in']);
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('a month is finished only when nothing is left', (tester) async {
      final repo = _FakeRepo();
      await show(tester, Reconciliation(start: _day(1), figures: const ReconFigures(statement: 100, unexplained: 0)), repo);
      Finder finish() => find.ancestor(of: find.text('Finish the month'), matching: find.bySubtype<FilledButton>());
      await tester.tap(find.byTooltip('Month before'));
      await tester.pumpAndSettle();
      await tester.tap(finish());
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Finish'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('${formatMonth(_day(1))} is reconciled'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(repo.done, ['finish ${isoDay(_day(1))}']);
    });

    testWidgets('an account starts from its first month', (tester) async {
      final repo = _FakeRepo();
      await show(tester, const Reconciliation(), repo);
      await tester.tap(find.text('Start from ${formatMonth(_day(1))}'));
      await tester.pumpAndSettle();
      expect(repo.done, ['start ${isoDay(_day(1))}']);
    });

    testWidgets('a statement comes in from Excel, newest line first turned round, and is matched', (tester) async {
      final repo = _FakeRepo();
      final zip = ZipDecoder().decodeBytes(statementTemplate.toXlsx());
      final typed = Spreadsheet(sheetName: 'Statement', headings: [for (final c in statementTemplate.columns) c.heading], rows: [
        [formatDate(_day(6)), 'SMS charges', null, null, '10.50', null, '989.50', null],
        [_day(5), 'Fund transfer', '55501', null, null, 1000, 1000, 'Mobile banking'],
      ]);
      final out = Archive();
      for (final f in zip.files) {
        out.addFile(f.name == 'xl/worksheets/sheet1.xml' ? ArchiveFile.string(f.name, typed.sheetXml()) : ArchiveFile.bytes(f.name, f.content as List<int>));
      }
      final bytes = Uint8List.fromList(ZipEncoder().encodeBytes(out));
      await show(tester, Reconciliation(start: _day(1), statement: [_said('t', 100000, ref: '55501')], book: [_booked('1', 1000, ref: '55501')]), repo,
          file: () => XFile.fromData(bytes, name: 'statement.xlsx'));
      await tester.tap(find.text('Import statement'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Choose file'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import 2 lines'));
      await tester.pumpAndSettle();
      expect([for (final l in repo.imported!) '${l['on_day']} ${l['kind']} ${l['money_in']} ${l['money_out']} ${l['balance']}'],
          ['${isoDay(_day(5))} mobile 100000 0 100000', '${isoDay(_day(6))} charges 0 1050 98950']);
      expect(repo.done, ['auto t=1']);
      expect(tester.takeException(), isNull);
    });
  });
}
