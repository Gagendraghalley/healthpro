part of 'bank_screens.dart';

ImportColumn _money(String key, String label, String help, String example, {double min = 0}) =>
    ImportColumn(key, label, help: help, example: example, type: ImportType.amount, min: min.toInt(), max: 100000000);

/// The bank's statement, line by line as the bank has it.
final statementTemplate = ImportTemplate(id: 'bank-statement', sheetName: 'Statement', noun: 'line', columns: [
  const ImportColumn('on_day', 'Date', help: 'The day on the statement: 5 Dec 2026, or 05/12/2026 with the day first.', example: '5 Dec 2026', type: ImportType.date, required: true),
  const ImportColumn('description', 'Particulars', help: 'What the bank wrote beside it.', example: 'Fund transfer from Tashi', max: 200),
  const ImportColumn('reference', 'Reference no.', help: 'The journal or reference number. It finds the same payment in your book.', example: '123456789', max: 60),
  const ImportColumn('cheque_no', 'Cheque no.', help: 'For a cheque.', example: '000123', max: 30),
  _money('money_out', 'Money out', 'The debit or withdrawal column. A line has money out or money in, not both.', '500'),
  _money('money_in', 'Money in', 'The credit or deposit column.', '1250.50'),
  _money('balance', 'Balance', 'The balance after the line, if the statement shows it.', '45250.50', min: -100000000),
  ImportColumn('kind', 'Type', help: 'Empty: worked out from the particulars. Or one of: ${[for (final k in StatementKind.values) k.label].join(', ')}.', example: 'Bank transfer'),
]);

/// A filled row as office_bank_import takes it.
Map<String, dynamic> statementRow(ImportRow r) {
  final moneyIn = r.amount('money_in') ?? 0;
  final words = r.text('description');
  final kind = StatementKind.named(r.text('kind') ?? '') ?? StatementKind.guess(words, isIn: moneyIn > 0, cheque: r.text('cheque_no') != null);
  return {
    'row': r.number,
    'on_day': isoDay(r.date('on_day')!),
    'description': words,
    'reference': r.text('reference'),
    'cheque_no': r.text('cheque_no'),
    'money_in': moneyIn,
    'money_out': r.amount('money_out') ?? 0,
    'balance': r.amount('balance'),
    'kind': kind.value,
  };
}

/// What is wrong in a filled row, beyond each cell: the day outside [first] to
/// [last], both or no money, a type that isn't one.
String? statementRowProblem(ImportRow r, {required DateTime first, required DateTime last}) {
  final day = r.date('on_day');
  if (day != null && (day.isBefore(first) || day.isAfter(last))) return '${formatDate(day)} is outside ${formatDate(first)} to ${formatDate(last)}';
  if (((r.amount('money_in') ?? 0) > 0) == ((r.amount('money_out') ?? 0) > 0)) return 'Give the money in or the money out, and not both';
  final kind = r.text('kind');
  return kind != null && StatementKind.named(kind) == null ? '"$kind" isn\'t one of the types: see "How to fill it in", or leave it empty' : null;
}

enum _ReconTab { bank, book, matched }

/// Office → Finance → Bank reconciliation: an account's book beside the bank's
/// own statement, a month at a time. The statement comes in from Excel or by
/// hand; the same money on both is matched by itself or by hand; what is on one
/// side only is recorded, or noted; and the month is finished.
class ReconcileScreen extends ConsumerStatefulWidget {
  final String venueId;
  final String? accountId;

  const ReconcileScreen({super.key, required this.venueId, this.accountId});

  @override
  ConsumerState<ReconcileScreen> createState() => _ReconcileScreenState();
}

class _ReconcileScreenState extends ConsumerState<ReconcileScreen> {
  late String? _accountId = widget.accountId;
  DateTime _month = monthOf(BhutanTime.today());
  DateTime? _firstMonth;
  _ReconTab _tab = _ReconTab.bank;
  bool _busy = false;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  OfficeRepository get _repo => ref.read(officeRepositoryProvider);

  Future<bool> _run(Future<void> Function() action, String? done) async {
    if (_busy) return false;
    setState(() => _busy = true);
    final ok = await runAction(context, action, success: done);
    if (mounted) setState(() => _busy = false);
    // Even when refused: someone else may have changed it.
    if (mounted) _refreshBank(ref, widget.venueId);
    return ok;
  }

  @override
  Widget build(BuildContext context) => OfficePage(
        venueId: widget.venueId,
        title: 'Bank reconciliation',
        permissions: const [OfficePermission.bank],
        builder: (context, scope) => AppPage(
          title: 'Bank reconciliation',
          body: AsyncValueView<BankBalances>(
            value: ref.watch(bankBalancesProvider(widget.venueId)),
            onRetry: () => ref.invalidate(bankBalancesProvider(widget.venueId)),
            data: (balances) {
              final accounts = [...balances.open, for (final a in balances.accounts) if (!a.account.isActive) a];
              if (accounts.isEmpty) {
                return EmptyState(
                  icon: Icons.fact_check_outlined,
                  art: Art3D.classicalBuilding,
                  title: 'No bank accounts yet',
                  message: 'Add a bank account in the Bank book first. Its statement is then compared here.',
                  actionLabel: 'Bank book',
                  onAction: () => context.go(OfficeRoutes.bankFor(widget.venueId)),
                );
              }
              final account = (accounts.where((a) => a.account.id == _accountId).firstOrNull ?? accounts.first).account;
              final query = (accountId: account.id, month: _month);
              return AsyncValueView<Reconciliation>(
                value: ref.watch(reconciliationProvider(query)),
                onRetry: () => ref.invalidate(reconciliationProvider(query)),
                data: (r) => RefreshIndicator(
                  onRefresh: () => ref.refresh(reconciliationProvider(query).future),
                  child: ListView(padding: pagePadding(context, top: 16, bottom: 40), children: [
                    if (r.start == null)
                      ..._setUp(context, accounts, account)
                    else
                      ..._page(context, scope, accounts, account, [for (final a in balances.open) if (a.account.id != account.id) a.account], r),
                  ]),
                ),
              );
            },
          ),
        ),
      );

  Widget _accountField(List<BankAccountSummary> accounts, BankAccount account) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: DropdownButtonFormField<String>(
          key: ValueKey(account.id),
          initialValue: account.id,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Bank account'),
          items: [
            for (final a in accounts)
              DropdownMenuItem(value: a.account.id, child: Text('${a.account.title} · ${a.account.accountName}', overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() {
            _accountId = v;
            _firstMonth = null;
          }),
        ),
      );

  // ---- The first month -----------------------------------------------------------------------------------

  List<Widget> _setUp(BuildContext context, List<BankAccountSummary> accounts, BankAccount account) {
    final first = monthOf(account.openingOn);
    final month = _firstMonth ?? first;
    return [
      PageActions(text: 'Compare the bank\'s statement with your book, and settle what differs.', children: const []),
      Align(alignment: Alignment.centerLeft, child: _accountField(accounts, account)),
      const SizedBox(height: 16),
      PosPanel(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Which month do you start from?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ConsoleInk.of(context).heading)),
          const SizedBox(height: 6),
          Text(
              'The book of ${account.title} starts on ${formatDate(account.openingOn)}: starting there checks all of it. '
              'From a later month, everything before is taken as already at the bank.',
              style: TextStyle(color: context.brand.muted)),
          const SizedBox(height: 10),
          MonthStepper(month: month, first: first, onChanged: (m) => setState(() => _firstMonth = m)),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: _busy
                ? null
                : () async {
                    final ok = await _run(() => _repo.startReconciling(account.id, month), 'Starting from ${formatMonth(month)}');
                    if (ok && mounted) setState(() => _month = month);
                  },
            child: Text('Start from ${formatMonth(month)}'),
          ),
        ]),
      ),
    ];
  }

  // ---- What can be done ----------------------------------------------------------------------------------

  Future<void> _import(BankAccount account, Reconciliation r) async {
    final today = BhutanTime.today();
    final first = _firstOpenDay(account, r);
    DateTime? lastDay;
    ({int added, int skipped})? done;
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (_) => ImportDialog(
        title: 'Import a bank statement',
        subtitle: '${account.title} · ${account.accountName}. Copy the statement\'s lines into the template.',
        template: statementTemplate,
        fileName: 'Health Pro bank statement template',
        check: (rows) => [for (final row in rows) if (statementRowProblem(row, first: first, last: today) case final p?) ImportProblem(row.number, p)],
        describe: (row) {
          final moneyIn = row.amount('money_in') ?? 0;
          final line = statementRow(row);
          return (
            title: row.text('description') ?? StatementKind.from(line['kind'] as String).label,
            subtitle: [formatDate(row.date('on_day')!), StatementKind.from(line['kind'] as String).label, if (row.text('reference') case final v?) v, if (row.text('cheque_no') case final v?) v].join(' · '),
            value: moneyIn > 0 ? '+ ${formatChhetrum(moneyIn)}' : '- ${formatChhetrum(row.amount('money_out') ?? 0)}',
          );
        },
        save: (rows) async {
          // A statement with the newest line first is turned round, so each day keeps the bank's order.
          final order = rows.first.date('on_day')!.isAfter(rows.last.date('on_day')!) ? rows.reversed.toList() : rows;
          done = await _repo.importStatement(account.id, [for (final row in order) statementRow(row)]);
          lastDay = order.last.date('on_day');
        },
      ),
    );
    if (saved != true || !mounted) return;
    setState(() {
      _month = monthOf(lastDay!);
      _tab = _ReconTab.bank;
    });
    _refreshBank(ref, widget.venueId);
    if (done!.skipped > 0) showFeedback(context, '${done!.added} added. ${done!.skipped} were already here, so they were left out.');
    await _matchAll(account, quiet: true);
  }

  DateTime _firstOpenDay(BankAccount account, Reconciliation r) {
    final start = r.start!.isBefore(account.openingOn) ? account.openingOn : r.start!;
    return r.locked == null ? start : DateTime(r.locked!.year, r.locked!.month, r.locked!.day + 1);
  }

  /// Matches every sure pair of the month shown.
  Future<void> _matchAll(BankAccount account, {bool quiet = false}) async {
    try {
      final r = await ref.read(reconciliationProvider((accountId: account.id, month: _month)).future);
      if (!mounted) return;
      final found = findMatches(r);
      if (found.sure.isEmpty) {
        if (!quiet) {
          showFeedback(context, found.maybe.isEmpty ? 'Nothing more to match by itself' : 'Nothing certain. ${found.maybe.length} suggested: open each to check it.');
        }
        return;
      }
      await _run(() => _repo.matchLines(account.id, [for (final p in found.sure) (bank: [p.bank], book: [p.book])], how: MatchHow.auto),
          '${detailCount(found.sure.length, 'pair')} matched');
    } catch (e) {
      if (mounted) showFeedback(context, friendlyError(e), problem: true);
    }
  }

  /// Every charge and interest line of the statement that isn't in the book.
  Future<void> _addPlain(List<BankStatementLine> lines) async {
    final sure = await confirmAction(context,
        title: 'Add ${detailCount(lines.length, 'line')} to the book?',
        message: 'Bank charges and interest, each as an entry on its own day. Charges go into Expenses too.',
        confirmLabel: 'Add');
    if (!sure || !mounted) return;
    await _run(() async {
      for (final l in lines) {
        await _repo.addToBook(l.id, {'kind': l.plainEntry!.value});
      }
    }, 'Added to the book');
  }

  Future<void> _dialog(Widget dialog) async {
    final done = await showAppDialog<bool>(context: context, builder: (_) => dialog);
    if (done == true && mounted) _refreshBank(ref, widget.venueId);
  }

  // ---- The month -----------------------------------------------------------------------------------------

  List<Widget> _page(
      BuildContext context, OfficeScope scope, List<BankAccountSummary> accounts, BankAccount account, List<BankAccount> others, Reconciliation r) {
    final brand = context.brand;
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 700;
    final today = BhutanTime.today();
    final f = r.figures;
    final found = r.finished ? (sure: const <LinePair>[], maybe: const <LinePair>[]) : findMatches(r);
    final pairs = [...found.sure, ...found.maybe];
    final suggestedBook = {for (final p in pairs) p.bank.id: p.book};
    final suggestedBank = {for (final p in pairs) p.book.key: p.bank};
    final problems = findProblems(r);
    final plain = [
      for (final l in r.bankOnly)
        if (l.plainEntry != null && !l.later && l.note == null && !suggestedBook.containsKey(l.id) && !problems.containsKey(l.id)) l,
    ];
    final toDo = r.toDo(_month, today);
    void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);
    void balance() => _dialog(_StatementBalanceDialog(account: account, month: _month, value: f.statement, suggested: r.lastBalance));
    void openBank(BankStatementLine l) => _dialog(
        _StatementLineDialog(account: account, others: others, branches: scope.branches, line: l, all: r, suggested: suggestedBook[l.id], problem: problems[l.id]));
    void openBook(BookLine l) => _dialog(_BookLineDialog(
        venueId: widget.venueId, account: account, others: others, branches: scope.branches, line: l, all: r, suggested: suggestedBank[l.key], problem: problems[l.key]));
    void openMatch(BankMatch m) => _dialog(_MatchDialog(match: m, finished: r.finished));

    Widget button(IconData icon, String label, VoidCallback? onPressed, {bool filled = false, ShortcutKeys? keys}) {
      final child = keys == null ? Text(label) : ShortcutLabel(label, keys.label);
      final mark = Icon(icon, size: 18);
      return filled
          ? FilledButton.icon(onPressed: onPressed, style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize), icon: mark, label: child)
          : OutlinedButton.icon(onPressed: onPressed, style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize), icon: mark, label: child);
    }

    // Only its icon on a phone.
    Widget tool(IconData icon, String label, VoidCallback onPressed, ShortcutKeys keys) => PageShortcuts(
          group: PageShortcuts.ownPage,
          shortcuts: [PageShortcut(keys, label, onPressed)],
          child: wide ? button(icon, label, onPressed, keys: keys) : IconButton(tooltip: label, onPressed: onPressed, icon: Icon(icon)),
        );

    return [
      PageActions(
        stretch: wide,
        text: wide ? 'Compare the bank\'s statement with your book, and settle what differs.' : null,
        children: [
          tool(Icons.summarize_outlined, 'Reports', () => details(_ReportsDialog(scope: scope, account: account, month: _month, all: r)), OfficeKeys.reports),
          if (!r.finished) ...[
            tool(Icons.add_rounded, 'Add line', () => _dialog(_LineForm(account: account, first: _firstOpenDay(account, r), month: _month)), OfficeKeys.add),
            PageShortcuts(
              group: PageShortcuts.ownPage,
              shortcuts: [PageShortcut(ImportButton.keys, 'Import statement', _busy ? null : () => _import(account, r))],
              child: button(Icons.upload_file_outlined, 'Import statement', _busy ? null : () => _import(account, r), filled: true, keys: ImportButton.keys),
            ),
          ],
        ],
      ),
      Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        _accountField(accounts, account),
        MonthStepper(month: _month, first: r.start, onChanged: (m) => setState(() => _month = m)),
        if (r.finished)
          StatusChip(label: 'Finished', color: brand.success, icon: Icons.lock_rounded)
        else if (toDo.isEmpty)
          StatusChip(label: 'Ready to finish', color: brand.success, icon: Icons.check_circle_rounded)
        else
          StatusChip(label: 'Pending reconciliation', color: brand.warning, icon: Icons.hourglass_bottom_rounded),
      ]),
      const SizedBox(height: 14),
      // Two a row until four have room for their titles beside the open side menu.
      ConsoleCells(columns: width >= 1300 ? 4 : 2, spacing: 12, children: [
        PosStat(
            icon: Icons.account_balance_outlined, value: f.statement == null ? 'Not given' : formatChhetrum(f.statement!), label: 'Bank statement balance',
            note: r.finished ? 'On ${formatDate(monthEnd(_month))}' : (f.statement == null ? 'Tap to give it' : 'Tap to change it'),
            onTap: r.finished ? () => details(_WorkingDetails(month: _month, all: r)) : balance),
        PosStat(
            icon: Icons.menu_book_outlined, value: formatChhetrum(f.book), label: 'Bank book balance', note: 'On ${formatDate(monthEnd(_month))}',
            onTap: () => details(_WorkingDetails(month: _month, all: r))),
        PosStat(
            icon: Icons.link_rounded, value: '${r.matches.length}', label: 'Matched', note: 'In both',
            onTap: () => details(_MatchedDetails(month: _month, all: r, onOpen: openMatch))),
        PosStat(
            icon: Icons.link_off_rounded, value: '${r.unmatched}', label: 'Unmatched',
            note: '${r.bankOnly.length} at the bank only · ${r.bookOnly.length} in the book only',
            onTap: () => details(_UnmatchedDetails(month: _month, all: r, onBank: openBank, onBook: openBook))),
      ]),
      const SizedBox(height: 12),
      _ProgressPanel(
        all: r,
        toDo: toDo,
        busy: _busy,
        onWorking: () => details(_WorkingDetails(month: _month, all: r)),
        onFinish: () async {
          final sure = await confirmAction(context,
              title: 'Finish ${formatMonth(_month)}?',
              message: 'Its statement, matches and bank entries are locked. The last finished month can be reopened.',
              confirmLabel: 'Finish');
          if (!sure || !mounted) return;
          final month = formatMonth(_month);
          final ok = await _run(() => _repo.finishMonth(account.id, _month), null);
          if (ok && context.mounted) {
            showSuccessMoment(context, title: '$month is reconciled', message: 'Nothing is left to sort out, and the month is locked.');
          }
        },
        onReopen: r.finished && r.locked == monthEnd(_month)
            ? () async {
                final sure = await confirmAction(context,
                    title: 'Reopen ${formatMonth(_month)}?', message: 'It can be changed again until it is finished. The audit report shows who reopened it.', confirmLabel: 'Reopen');
                if (sure && mounted) await _run(() => _repo.reopenMonth(account.id, _month), 'Reopened');
              }
            : null,
      ),
      const SizedBox(height: 18),
      PosFinder(
        search: _search,
        hint: 'Particulars, number or amount',
        onSearch: () => setState(() {}),
        tabs: [
          for (final (tab, label, count) in [
            (_ReconTab.bank, 'At the bank only', r.bankOnly.length),
            (_ReconTab.book, 'In the book only', r.bookOnly.length),
            (_ReconTab.matched, 'Matched', r.matches.length),
          ])
            PosCategoryTab(label: label, count: count, selected: _tab == tab, onTap: () => setState(() => _tab = tab)),
        ],
      ),
      if (!r.finished && (found.sure.isNotEmpty || plain.isNotEmpty)) ...[
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (found.sure.isNotEmpty) button(Icons.auto_fix_high_rounded, 'Match ${detailCount(found.sure.length, 'pair')}', _busy ? null : () => _matchAll(account)),
          if (plain.isNotEmpty) button(Icons.playlist_add_rounded, 'Add charges and interest (${plain.length})', _busy ? null : () => _addPlain(plain)),
        ]),
      ],
      const SizedBox(height: 14),
      _list(context, r, suggestedBook, suggestedBank, problems, openBank: openBank, openBook: openBook, openMatch: openMatch),
    ];
  }

  Widget _list(BuildContext context, Reconciliation r, Map<String, BookLine> suggestedBook, Map<String, BankStatementLine> suggestedBank, Map<String, String> problems,
      {required void Function(BankStatementLine) openBank, required void Function(BookLine) openBook, required void Function(BankMatch) openMatch}) {
    final q = _search.text.trim().toLowerCase();
    bool found(int net, List<String?> words) => q.isEmpty || '${words.nonNulls.join(' ')} ${formatChhetrum(net.abs())} ${net.abs() ~/ 100}'.toLowerCase().contains(q);
    String? hint(String? problem, bool suggested, String? note, bool later) =>
        problem ?? (later ? 'Matched in a later month' : (suggested ? 'A match is suggested' : note));
    final rows = switch (_tab) {
      _ReconTab.bank => [
          for (final l in r.bankOnly)
            if (found(l.net, [l.title, l.numbers, l.kind.label, l.note]))
              _ReconRow(
                day: l.onDay, title: l.title, about: [l.kind.label, l.numbers], net: l.net, band: bankOnlyReason(l),
                hint: hint(problems[l.id], suggestedBook.containsKey(l.id), l.note, l.later), warn: problems.containsKey(l.id), onTap: () => openBank(l)),
        ],
      _ReconTab.book => [
          for (final l in r.bookOnly)
            if (found(l.net, [l.line.details, l.line.reference, l.line.branch, l.note]))
              _ReconRow(
                day: l.line.onDay, title: l.line.details, about: [_lineKind(l.line), l.line.reference, l.line.branch ?? ''], net: l.net, band: bookOnlyReason(l),
                hint: hint(problems[l.key], suggestedBank.containsKey(l.key), l.note, l.later), warn: problems.containsKey(l.key), onTap: () => openBook(l)),
        ],
      _ReconTab.matched => [
          for (final m in r.matches)
            if (found(m.net, [m.title, for (final l in m.statement) l.numbers, for (final l in m.book) '${l.line.details} ${l.line.reference}']))
              _ReconRow(
                day: m.onDay, title: m.title, net: m.net, band: 'Matched', onTap: () => openMatch(m),
                about: [m.how.label, m.cancels ? 'Cancel each other out' : (m.book.length == 1 ? m.book.first.line.details : '${m.book.length} lines in the book')]),
        ],
    };
    if (rows.isEmpty) {
      if (q.isNotEmpty) {
        return EmptyState(
            icon: Icons.search_off_rounded, title: 'No line found', message: 'Nothing here matches "${_search.text.trim()}".', actionLabel: 'Clear the search',
            onAction: () => setState(_search.clear));
      }
      return EmptyNote(
          icon: Icons.fact_check_outlined,
          message: switch (_tab) {
            _ReconTab.bank when r.statement.isEmpty => 'No statement for ${formatMonth(_month)} yet. Import it from Excel, or add its lines.',
            _ReconTab.bank => 'Everything on the statement is in your book.',
            _ReconTab.book => 'Everything in your book is at the bank.',
            _ReconTab.matched => 'Nothing is matched yet.',
          });
    }
    rows.sort((a, b) => a.band == b.band ? a.day.compareTo(b.day) : a.band.compareTo(b.band));
    return PosTable<_ReconRow>(
      key: ValueKey('$_accountId-$_month-$_tab-$q'),
      noun: 'line',
      rows: rows,
      band: (row) => row.band,
      bandTotal: (list) => _tab == _ReconTab.matched ? '' : formatChhetrum(list.fold<int>(0, (s, row) => s + row.net).abs()),
      columns: [
        PosColumn('Date', width: _dateWidth, sortBy: (row) => row.day),
        const PosColumn('Particulars'),
        PosColumn('In', width: _moneyWidth, right: true, sortBy: (row) => row.net),
        const PosColumn('Out', width: _moneyWidth, right: true),
        const PosColumn('', width: PosTable.openWidth),
      ],
      row: (row, wide, full) => _ReconLine(row: row, wide: wide),
    );
  }
}

class _ReconRow {
  final DateTime day;
  final String title;
  final List<String> about;
  final int net;
  final String band;
  final String? hint;
  final bool warn;
  final VoidCallback onTap;

  const _ReconRow({required this.day, required this.title, required this.about, required this.net, required this.band, this.hint, this.warn = false, required this.onTap});
}

class _ReconLine extends StatelessWidget {
  final _ReconRow row;
  final bool wide;

  const _ReconLine({required this.row, required this.wide});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final type = listType(context);
    final isIn = row.net > 0;
    final green = type.strong.copyWith(fontWeight: FontWeight.w600, color: brand.readable(brand.success));
    final about = [if (!wide) formatShortDate(row.day), for (final a in row.about) if (a.isNotEmpty) a].join(' · ');
    final words = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(row.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: type.strong),
      const SizedBox(height: 2),
      Text(about, maxLines: wide ? 1 : 2, overflow: TextOverflow.ellipsis, style: type.small),
      if (row.hint != null)
        Text(row.hint!, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: type.small.copyWith(fontWeight: FontWeight.w600, color: brand.readable(row.warn ? brand.warning : brand.accent))),
    ]);
    Widget money(int amount, TextStyle style) => SizedBox(
        width: _moneyWidth, child: Text(amount <= 0 ? '' : formatChhetrum(amount), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: style));
    return InkWell(
      onTap: row.onTap,
      hoverColor: brand.accent.withValues(alpha: brand.isLight ? 0.04 : 0.08),
      child: Padding(
        padding: wide ? PosTable.rowPadding : const EdgeInsets.fromLTRB(14, 11, 8, 11),
        child: Row(children: [
          if (wide) SizedBox(width: _dateWidth, child: Text(formatShortDate(row.day), style: type.plain)),
          Expanded(child: Padding(padding: const EdgeInsets.only(right: 12), child: words)),
          if (wide) ...[money(row.net, green), money(-row.net, type.plain)] else Text('${isIn ? '+' : '−'} ${formatChhetrum(row.net.abs())}', style: isIn ? green : type.strong),
          listArrow(context, wide: wide),
        ]),
      ),
    );
  }
}

/// How far the month is, the difference, and what is left before it can be finished.
class _ProgressPanel extends StatelessWidget {
  final Reconciliation all;
  final List<String> toDo;
  final bool busy;
  final VoidCallback onWorking;
  final VoidCallback onFinish;
  final VoidCallback? onReopen;

  const _ProgressPanel({required this.all, required this.toDo, required this.busy, required this.onWorking, required this.onFinish, this.onReopen});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final type = listType(context);
    final f = all.figures;
    final difference = f.difference;
    final settled = (f.unexplained ?? 1) == 0;
    final explained = difference == null
        ? 'Needs the statement\'s balance'
        : difference == 0 && settled
            ? 'The two agree'
            : (settled ? 'All of it is explained' : '${formatChhetrum(f.unexplained!.abs())} is unexplained');
    return PosPanel(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('Reconciliation progress', style: type.strong)),
          Text('${all.matches.length} of ${all.total} matched', style: type.small),
        ]),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
              value: all.progress, minHeight: 8, color: brand.success, backgroundColor: brand.muted.withValues(alpha: 0.18), semanticsLabel: 'Reconciliation progress'),
        ),
        const SizedBox(height: 14),
        InkWell(
          onTap: onWorking,
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Difference', style: type.strong),
                Text(explained, style: type.small.copyWith(color: difference == null ? null : brand.readable(settled ? brand.success : brand.warning))),
              ]),
            ),
            if (difference != null) Text(formatChhetrum(difference), style: type.strong.copyWith(fontSize: 18)),
            listArrow(context, wide: false),
          ]),
        ),
        const Divider(height: 24),
        if (all.finished) ...[
          Text('Finished${all.finishedBy == null ? '' : ' by ${all.finishedBy}'}, ${formatMoment(all.finishedAt!)}.', style: type.plain),
          if (all.changed) ...[
            const SizedBox(height: 8),
            DetailNote(
                icon: Icons.warning_amber_rounded,
                color: brand.warning,
                text: 'The books changed after this month was finished: the book had ${formatChhetrum(all.finishedFigures?.book ?? 0)} then and has '
                    '${formatChhetrum(f.book)} now. A payment or expense was changed. Reopen the month to settle it.'),
          ],
          if (onReopen != null)
            Align(alignment: Alignment.centerLeft, child: ButtonShortcut(
              'O',
              label: 'Reopen',
              child: TextButton.icon(onPressed: busy ? null : onReopen, icon: const Icon(Icons.lock_open_rounded, size: 18), label: ShortcutLabel('Reopen', 'O')),
            )),
        ] else ...[
          for (final t in toDo)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(padding: const EdgeInsets.only(top: 2), child: Icon(Icons.radio_button_unchecked_rounded, size: 16, color: brand.muted)),
                const SizedBox(width: 8),
                Expanded(child: Text(t, style: type.plain.copyWith(fontSize: 13.5))),
              ]),
            ),
          if (toDo.isEmpty) Text('Both sides agree, and everything is explained.', style: type.plain),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: ButtonShortcut(
              'F',
              label: 'Finish the month',
              child: FilledButton.icon(
                  onPressed: busy || toDo.isNotEmpty ? null : onFinish, icon: const Icon(Icons.verified_outlined, size: 18), label: ShortcutLabel('Finish the month', 'F')),
            ),
          ),
        ],
      ]),
    );
  }
}
