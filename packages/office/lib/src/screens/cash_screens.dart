import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/books.dart';
import '../data/office_models.dart';
import '../data/office_repository.dart';
import '../office_permissions.dart';
import '../shell/office_navigation.dart';
import '../widgets/office_form.dart';
import '../widgets/office_widgets.dart';

/// The cash book: every branch's cash, or one's. Cash payments and sales,
/// cash expenses, deposits and withdrawals come in by themselves; the rest
/// (the owner's money, a loan, a count) is typed in.
class CashBookScreen extends StatelessWidget {
  final String venueId;

  const CashBookScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context) => OfficePage(
        venueId: venueId,
        title: 'Cash book',
        permissions: const [OfficePermission.bank],
        builder: (context, scope) => _CashBook(scope: scope),
      );
}

/// The widths of the columns at a computer.
const _dateWidth = 96.0;
const _moneyWidth = 126.0;
const _balanceWidth = 140.0;

class _CashBook extends ConsumerStatefulWidget {
  final OfficeScope scope;

  const _CashBook({required this.scope});

  @override
  ConsumerState<_CashBook> createState() => _CashBookState();
}

class _CashBookState extends ConsumerState<_CashBook> {
  /// The branch; null for every one.
  late String? _branch = widget.scope.manyBranches ? null : widget.scope.venueId;
  DateTime _month = monthOf(BhutanTime.today());
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  /// Only cash in (true) or out (false); null for every line.
  bool? _incoming;

  OfficeScope get _scope => widget.scope;

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  DateTime get _to {
    final end = monthEnd(_month);
    final today = BhutanTime.today();
    return end.isAfter(today) ? today : end;
  }

  Future<void> _form(Widget dialog) async {
    final saved = await showAppDialog<bool>(context: context, builder: (_) => dialog);
    if (saved == true && mounted) refreshBooks(ref);
  }

  @override
  Widget build(BuildContext context) {
    final query = (venueId: _scope.venueId, branchId: _branch, from: _month, to: _to);
    final brand = context.brand;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final period = formatMonth(_month);
    return AppPage(
      title: 'Cash book',
      body: AsyncValueView<CashBook>(
        value: ref.watch(cashBookProvider(query)),
        onRetry: () => ref.invalidate(cashBookProvider(query)),
        data: (book) {
          final rows = book.balanced;
          bool goes(CashLine l, bool? incoming) => incoming == null || (incoming ? l.moneyIn : l.moneyOut) > 0;
          final mine = [for (final b in book.branches) if (_branch == null || b.id == _branch) b];
          final unset = [for (final b in mine) if (b.openingOn == null) b];
          String branchName(String id) => book.branches.where((b) => b.id == id).firstOrNull?.name ?? 'Another branch';
          final here = _branch ?? _scope.venueId;
          final q = _search.text.trim().toLowerCase();
          final shown = [
            for (final r in rows)
              if (goes(r.line, _incoming) &&
                  (q.isEmpty || '${r.line.details} ${r.line.note ?? ''} ${_branch == null ? branchName(r.line.venueId) : ''}'.toLowerCase().contains(q)))
                r,
          ];

          void open(CashLine l) {
            if (l.isEntry && l.kind != null) {
              _form(CashEntryDialog(scope: _scope, branches: book.branches, branchId: l.fromVenueId ?? l.venueId, line: l));
            } else {
              _form(_LineDialog(scope: _scope, line: l, branch: branchName(l.venueId)));
            }
          }

          void flow(bool incoming) {
            final lines = [for (final l in book.lines) if ((incoming ? l.moneyIn : l.moneyOut) > 0) l];
            int of(CashLine l) => incoming ? l.moneyIn : l.moneyOut;
            final total = lines.fold(0, (n, l) => n + of(l));
            final kinds = <String, int>{};
            for (final l in lines) {
              kinds[_sourceLabel(l)] = (kinds[_sourceLabel(l)] ?? 0) + of(l);
            }
            final color = incoming ? brand.success : brand.danger;
            showAppDialog<void>(
              context: context,
              builder: (_) => DetailsDialog(
                icon: incoming ? Icons.south_west_rounded : Icons.north_east_rounded,
                color: color,
                title: incoming ? 'Cash in' : 'Cash out',
                subtitle: period,
                children: [
                  DetailFacts([(formatNu(total), 'In all'), ('${lines.length}', 'Lines')]),
                  if (lines.isEmpty) DetailEmpty('No cash ${incoming ? 'came in' : 'went out'} in $period.') else const DetailHeading('What it was'),
                  for (final e in kinds.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
                    DetailShare(icon: Icons.payments_outlined, label: e.key, value: formatNu(e.value), share: DetailShare.of(e.value, total), color: color),
                  if (lines.isNotEmpty) const DetailHeading('The latest'),
                  if (lines.isNotEmpty)
                    DetailRows([
                      for (final l in lines.reversed.take(20))
                        DetailRow(title: l.details, subtitle: formatShortDate(l.day), value: formatNu(of(l)), onTap: () => open(l)),
                    ]),
                ],
              ),
            );
          }

          void balances() => showAppDialog<void>(
                context: context,
                builder: (_) => DetailsDialog(
                  icon: Icons.account_balance_wallet_outlined,
                  color: brand.accent,
                  title: 'Cash now',
                  subtitle: 'By branch, today',
                  children: [
                    DetailFacts([
                      (formatBalance(mine.fold(0, (n, b) => n + b.balance)), 'In all'),
                      (formatNu(mine.fold(0, (n, b) => n + b.inDrawers)), 'In open drawers'),
                    ]),
                    const DetailHeading('Branches'),
                    DetailRows([
                      for (final b in mine)
                        DetailRow(
                          title: b.name,
                          subtitle: b.openingOn == null ? 'No starting cash set: tap to set it' : 'Started ${formatDate(b.openingOn!)} with ${formatNu(b.openingCash ?? 0)}',
                          value: formatBalance(b.balance),
                          valueNote: b.inDrawers == 0 ? null : '${formatNu(b.inDrawers)} in open drawers',
                          onTap: () => _form(CashOpeningDialog(scope: _scope, branch: b)),
                        ),
                    ]),
                  ],
                ),
              );

          void print() => printOfficePage(context, () => _html(book, period));
          void count() => _form(CashCountDialog(scope: _scope, branches: book.branches, branchId: here));
          void add() => _form(CashEntryDialog(scope: _scope, branches: book.branches, branchId: here));
          final page = RefreshIndicator(
            onRefresh: () async => refreshBooks(ref),
            child: ListView(padding: pagePadding(context, top: 16, bottom: 40), children: [
              PageActions(
                text: 'Cash payments, sales, expenses and bank deposits come in by themselves. Count the cash now and then to keep it true.',
                children: [
                  if (wide) ...[
                    OutlinedButton.icon(
                      onPressed: count,
                      style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                      icon: const Icon(Icons.fact_check_outlined, size: 18),
                      label: ShortcutLabel('Count', OfficeKeys.count.label),
                    ),
                    OutlinedButton.icon(
                      onPressed: print,
                      style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                      icon: const Icon(Icons.print_outlined, size: 18),
                      label: ShortcutLabel('Print', OfficeKeys.print.label),
                    ),
                  ] else ...[
                    IconButton(tooltip: 'Count the cash', onPressed: count, icon: const Icon(Icons.fact_check_outlined)),
                    IconButton(tooltip: 'Print', onPressed: print, icon: const Icon(Icons.print_outlined)),
                  ],
                  ExportButton(
                      compact: MediaQuery.sizeOf(context).width < officeExportNamed, fileName: '${_scope.organisationName} cash book ${isoDay(_month)} to ${isoDay(_to)}', load: () async => _sheet(book)),
                  if (wide)
                    FilledButton.icon(
                      onPressed: add,
                      style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: ShortcutLabel('Add entry', OfficeKeys.add.label),
                    )
                  else
                    IconButton.filled(tooltip: 'Add entry', onPressed: add, icon: const Icon(Icons.add_rounded)),
                ],
              ),
              Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                if (_scope.manyBranches)
                  SizedBox(
                    width: wide ? 260 : double.infinity,
                    child: BranchField(branches: _scope.branches, value: _branch, all: true, onChanged: (v) => setState(() => _branch = v)),
                  ),
                MonthStepper(month: _month, onChanged: (m) => setState(() => _month = monthOf(m))),
              ]),
              if (unset.isNotEmpty) ...[
                const SizedBox(height: 12),
                _StartNotice(
                  branches: mine.length > 1 ? [for (final b in unset) b.name] : const [],
                  onSet: unset.length == 1 ? () => _form(CashOpeningDialog(scope: _scope, branch: unset.single)) : balances,
                ),
              ],
              const SizedBox(height: 12),
              ConsoleCells(columns: MediaQuery.sizeOf(context).width >= 1000 ? 4 : 2, spacing: 12, children: [
                PosStat(
                    icon: Icons.history_rounded,
                    value: formatBalance(book.opening),
                    label: 'Opening',
                    note: 'From before ${formatShortDate(_month)}',
                    onTap: () => showAppDialog<void>(
                          context: context,
                          builder: (_) => DetailsDialog(icon: Icons.history_rounded, color: brand.muted, title: 'Brought forward', subtitle: period, children: [
                            DetailBox([
                              DetailLine('Cash before $period', formatBalance(book.opening), bold: true),
                              DetailLine('Cash in', '+ ${formatNu(book.moneyIn)}'),
                              DetailLine('Cash out', '− ${formatNu(book.moneyOut)}'),
                              DetailLine('Cash at the end', formatBalance(book.closing), bold: true, total: true),
                            ]),
                          ]),
                        )),
                PosStat(
                    icon: Icons.south_west_rounded,
                    value: formatNu(book.moneyIn),
                    label: 'Cash in',
                    note: detailCount(book.lines.where((l) => l.moneyIn > 0).length, 'line'),
                    onTap: () => flow(true)),
                PosStat(
                    icon: Icons.north_east_rounded,
                    value: formatNu(book.moneyOut),
                    label: 'Cash out',
                    note: detailCount(book.lines.where((l) => l.moneyOut > 0).length, 'line'),
                    onTap: () => flow(false)),
                PosStat(
                    icon: Icons.account_balance_wallet_outlined,
                    value: formatBalance(mine.fold(0, (n, b) => n + b.balance)),
                    label: 'Cash now',
                    note: mine.length > 1 ? detailCount(mine.length, 'branch', 'branches') : 'Today',
                    onTap: balances),
              ]),
              const SizedBox(height: 20),
              if (rows.isEmpty)
                EmptyNote(
                  icon: Icons.payments_outlined,
                  art: Art3D.coin,
                  message: 'No cash came in or went out in $period.',
                  actionLabel: 'Add entry',
                  onAction: add,
                )
              else ...[
                PosFinder(
                  search: _search,
                  hint: _branch == null ? 'Particulars or branch' : 'Particulars',
                  focus: _searchFocus,
                  shortcut: OfficeKeys.find.label,
                  trailing: [if (ShortcutHint.shows(context)) const ShortcutsButton()],
                  onSearch: () => setState(() {}),
                  tabs: [
                    for (final (incoming, label) in const [(null, 'All'), (true, 'Cash in'), (false, 'Cash out')])
                      PosCategoryTab(
                        label: label,
                        count: rows.where((r) => goes(r.line, incoming)).length,
                        selected: _incoming == incoming,
                        onTap: () => setState(() => _incoming = incoming),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                if (shown.isEmpty && q.isNotEmpty)
                  EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'No line found',
                    message: 'Nothing here in $period matches "${_search.text.trim()}".',
                    actionLabel: 'Clear the search',
                    onAction: () => setState(_search.clear),
                  )
                else if (shown.isEmpty)
                  EmptyNote(icon: Icons.payments_outlined, message: 'No cash ${_incoming! ? 'in' : 'out'} in $period.')
                else
                  PosTable<({CashLine line, int balance})>(
                    // A fresh list, from its first lines, for another month, branch, tab or search.
                    key: ValueKey('$_month-$_branch-$_incoming-$q'),
                    noun: 'line',
                    rows: shown,
                    band: (_) => period,
                    // Where the month ends, whatever the tab and search leave out.
                    bandTotal: (_) => 'Ends at ${formatBalance(book.closing)}',
                    columns: [
                      PosColumn('Date', width: _dateWidth, sortBy: (r) => r.line.day),
                      const PosColumn('Particulars'),
                      const PosColumn('In', width: _moneyWidth, right: true),
                      const PosColumn('Out', width: _moneyWidth, right: true),
                      const PosColumn('Cash', width: _balanceWidth, right: true),
                    ],
                    row: (r, wide, full) => _LineRow(
                      line: r.line,
                      balance: r.balance,
                      branch: _branch == null ? branchName(r.line.venueId) : null,
                      wide: wide,
                      onTap: () => open(r.line),
                    ),
                  ),
              ],
            ]),
          );
          return PageShortcuts(
            title: 'Cash book',
            shortcuts: [
              PageShortcut(OfficeKeys.find, 'Find a line', rows.isEmpty ? null : _searchFocus.requestFocus),
              PageShortcut(OfficeKeys.add, 'Add entry', add),
              PageShortcut(OfficeKeys.count, 'Count the cash', count),
              PageShortcut(OfficeKeys.print, 'Print', print),
            ],
            guides: [officeWindowGuide('With a form open', remove: 'Remove what it changes')],
            child: page,
          );
        },
      ),
    );
  }

  String _place() => _branch == null ? 'Every branch' : _scope.branchName(_branch!);

  Spreadsheet _sheet(CashBook book) => Spreadsheet(
        sheetName: 'Cash book',
        headings: const ['Date', 'Particulars', 'Branch', 'Cash in', 'Cash out', 'Cash'],
        rows: [
          [_month, 'Brought forward', null, null, null, book.opening],
          for (final r in book.balanced)
            [
              r.line.day,
              r.line.details,
              book.branches.where((b) => b.id == r.line.venueId).firstOrNull?.name,
              r.line.moneyIn == 0 ? null : r.line.moneyIn,
              r.line.moneyOut == 0 ? null : r.line.moneyOut,
              r.balance,
            ],
        ],
      );

  String _html(CashBook book, String period) => officePrintHtml(
        organisation: _scope.organisationName,
        title: 'Cash book',
        subtitle: _place(),
        details: [('Period', period), ('Brought forward', formatBalance(book.opening)), ('Cash at the end', formatBalance(book.closing))],
        tables: [
          (
            heading: null,
            columns: const ['Date', 'Particulars', 'In', 'Out', 'Cash'],
            numeric: const {2, 3, 4},
            footer: true,
            rows: [
              [formatShortDate(_month), 'Brought forward', '', '', formatBalance(book.opening)],
              for (final r in book.balanced)
                [
                  formatShortDate(r.line.day),
                  r.line.details,
                  r.line.moneyIn == 0 ? '' : formatNu(r.line.moneyIn),
                  r.line.moneyOut == 0 ? '' : formatNu(r.line.moneyOut),
                  formatBalance(r.balance),
                ],
              ['', 'Total', formatNu(book.moneyIn), formatNu(book.moneyOut), formatBalance(book.closing)],
            ],
          ),
        ],
        signatures: const ['Kept by', 'Checked by'],
      );
}

/// Some branches have no starting cash ([branches] names them when there are
/// several to tell apart): what that means, and where to set it.
class _StartNotice extends StatelessWidget {
  final List<String> branches;
  final VoidCallback onSet;

  const _StartNotice({required this.branches, required this.onSet});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return PosPanel(
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      child: Row(children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
              color: brand.warning.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: brand.warning.withValues(alpha: 0.3))),
          child: Icon(Icons.flag_outlined, size: 18, color: brand.readable(brand.warning)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('No starting cash set${branches.isEmpty ? '' : ': ${branches.join(', ')}'}', style: TextStyle(color: brand.ink, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text('Until then the book counts every cash line from the beginning, starting at 0.', style: TextStyle(fontSize: 12.5, color: brand.muted)),
          ]),
        ),
        const SizedBox(width: 8),
        ButtonShortcut(
          'S',
          label: 'Set it',
          child: OutlinedButton(onPressed: onSet, child: ShortcutLabel('Set it', 'S')),
        ),
      ]),
    );
  }
}

/// A line of the cash book: when, what it was, the cash in or out, and the
/// cash after it. An entry is changed; an unlocked expense can be moved to a
/// drawer; the rest only opens.
class _LineRow extends StatelessWidget {
  final CashLine line;
  final int balance;
  final String? branch;
  final bool wide;
  final VoidCallback onTap;

  const _LineRow({required this.line, required this.balance, this.branch, required this.wide, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final isIn = line.moneyIn > 0;
    const figures = [FontFeature.tabularFigures()];
    final small = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: brand.muted, fontFeatures: figures);
    final strong = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: ink.heading, fontFeatures: figures);
    final plain = strong.copyWith(fontWeight: FontWeight.w500, color: ink.body);
    final green = strong.copyWith(fontWeight: FontWeight.w600, color: brand.readable(brand.success));
    final about = [if (!wide) formatShortDate(line.day), if (branch != null) branch!, if (line.drawerId != null) 'out of a drawer'].join(' · ');
    final (icon, tip) = line.isEntry && CashEntryKind.choosable.contains(line.kind)
        ? (Icons.edit_outlined, 'Change the entry')
        : line.canPickDrawer
            ? (Icons.swap_horiz_rounded, 'Choose the cash it was paid from')
            : (Icons.chevron_right_rounded, 'Open the line');
    final act = Tooltip(message: tip, child: Icon(icon, size: 18, color: brand.muted));
    // Less than nothing in the box: something wasn't written down.
    final short = balance < 0 ? brand.readable(brand.danger) : null;
    final words = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(line.details, maxLines: 2, overflow: TextOverflow.ellipsis, style: strong),
      if (about.isNotEmpty) ...[
        const SizedBox(height: 2),
        Text(about, maxLines: wide ? 1 : 2, overflow: TextOverflow.ellipsis, style: small),
      ],
    ]);
    Widget money(int amount, TextStyle style) => SizedBox(
        width: _moneyWidth,
        child: Text(amount == 0 ? '' : formatNu(amount), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: style));
    return InkWell(
      onTap: onTap,
      hoverColor: brand.accent.withValues(alpha: brand.isLight ? 0.04 : 0.08),
      child: Padding(
        padding: wide ? PosTable.rowPadding : const EdgeInsets.fromLTRB(14, 11, 10, 11),
        child: Row(children: [
          if (wide)
            SizedBox(width: _dateWidth, child: Text(formatShortDate(line.day), style: plain))
          else ...[
            PosIconMark(isIn ? Icons.south_west_rounded : Icons.north_east_rounded),
            const SizedBox(width: 12),
          ],
          Expanded(child: Padding(padding: const EdgeInsets.only(right: 12), child: words)),
          if (wide) ...[
            money(line.moneyIn, green),
            money(line.moneyOut, plain),
            SizedBox(width: _balanceWidth, child: Text(formatBalance(balance), textAlign: TextAlign.right, style: strong.copyWith(color: short))),
            SizedBox(width: PosTable.openWidth, child: Align(alignment: Alignment.centerRight, child: act)),
          ] else ...[
            Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
              Text(isIn ? '+ ${formatNu(line.moneyIn)}' : '− ${formatNu(line.moneyOut)}', style: isIn ? green : strong),
              const SizedBox(height: 3),
              Text(formatBalance(balance), semanticsLabel: 'Cash ${formatBalance(balance)}', style: small.copyWith(color: short)),
            ]),
            const SizedBox(width: 8),
            act,
          ],
        ]),
      ),
    );
  }
}

String _sourceLabel(CashLine l) => switch (l.source) {
      'opening' => 'Cash at the start',
      'payment' => 'Payments and sales',
      'expense' => 'Expenses',
      'purchase' => 'Suppliers\' refunds',
      'bank' => l.moneyIn > 0 ? 'Withdrawn from the bank' : 'Deposited in the bank',
      'drawer' => 'Drawers short or over',
      _ => l.kind?.label ?? 'Other',
    };

/// The day a branch's cash book starts, and the cash there was that morning.
class CashOpeningDialog extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final CashBranch branch;

  const CashOpeningDialog({super.key, required this.scope, required this.branch});

  @override
  ConsumerState<CashOpeningDialog> createState() => _CashOpeningDialogState();
}

class _CashOpeningDialogState extends OfficeFormState<CashOpeningDialog> {
  late DateTime? _on = widget.branch.openingOn ?? BhutanTime.today();
  late final _cash = TextEditingController(text: widget.branch.openingCash == null ? '' : '${widget.branch.openingCash}');

  @override
  void dispose() {
    _cash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => dialog(
        icon: Icons.flag_outlined,
        title: 'Starting cash',
        subtitle: widget.branch.name,
        save: 'Save',
        onSave: () => submit(
            () => ref.read(officeRepositoryProvider).saveCashOpening(widget.scope.venueId, widget.branch.id, _on!, amountOf(_cash)), 'Saved'),
        children: [
          day('The book starts on', _on, (d) => _on = d),
          formGap,
          AmountField(controller: _cash, label: 'Cash there was that morning', max: 99999999),
          const SizedBox(height: 6),
          const FormHint('All of the branch\'s cash: the safe, and what was in the drawers. What came in or went out before that day is not in the book.'),
        ],
      );
}

/// Counts a branch's cash: what differs from the book is entered as short or over.
class CashCountDialog extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final List<CashBranch> branches;
  final String branchId;

  const CashCountDialog({super.key, required this.scope, required this.branches, required this.branchId});

  @override
  ConsumerState<CashCountDialog> createState() => _CashCountDialogState();
}

class _CashCountDialogState extends OfficeFormState<CashCountDialog> {
  late String _branch = widget.branchId;
  final _cash = TextEditingController();
  final _note = TextEditingController();

  @override
  void dispose() {
    _cash.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final branch = widget.branches.where((b) => b.id == _branch).firstOrNull;
    final book = branch?.balance ?? 0;
    final diff = amountOf(_cash) - book;
    return dialog(
      icon: Icons.fact_check_outlined,
      title: 'Count the cash',
      subtitle: 'The book says ${formatBalance(book)}${(branch?.inDrawers ?? 0) > 0 ? ', the open drawers\' cash in it' : ''}.',
      save: 'Record count',
      onSave: () => submit(
          () => ref.read(officeRepositoryProvider).saveCashEntry(widget.scope.venueId, {
                'branch_id': _branch,
                'kind': 'count',
                'amount': '${amountOf(_cash)}',
                'on_day': isoDay(BhutanTime.today()),
                'note': _note.text.trim(),
              }),
          'Counted'),
      children: [
        if (widget.scope.manyBranches) ...[
          BranchField(branches: widget.scope.branches, value: _branch, onChanged: (v) => setState(() => _branch = v ?? _branch)),
          formGap,
        ],
        AmountField(controller: _cash, label: 'Cash there is now', max: 99999999, autofocus: true, onChanged: (_) => setState(() {})),
        if (_cash.text.trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          FormHint(diff == 0 ? 'The same as the book.' : '${formatNu(diff.abs())} ${diff < 0 ? 'short' : 'over'}: it is entered as that.'),
        ],
        formGap,
        text(_note, 'Note', max: 200),
      ],
    );
  }
}

/// An entry in the cash book ([line] null), or changes to one.
class CashEntryDialog extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final List<CashBranch> branches;
  final String branchId;
  final CashLine? line;

  const CashEntryDialog({super.key, required this.scope, required this.branches, required this.branchId, this.line});

  @override
  ConsumerState<CashEntryDialog> createState() => _CashEntryDialogState();
}

class _CashEntryDialogState extends OfficeFormState<CashEntryDialog> {
  late final CashLine? _old = widget.line;
  late String _branch = widget.branchId;
  late CashEntryKind _kind = _old?.kind ?? CashEntryKind.ownerIn;
  late String? _to = _old?.toVenueId;
  late DateTime? _on = _old?.day ?? BhutanTime.today();
  late final _amount = TextEditingController(text: _old == null ? '' : '${_old.moneyIn + _old.moneyOut}');
  late final _note = TextEditingController(text: _old?.note);

  /// From a count: taken out, not changed.
  bool get _counted => _old != null && !CashEntryKind.choosable.contains(_old.kind);

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _remove() async {
    final sure = await confirmAction(context,
        title: 'Remove this entry?', message: '${_old!.details}, ${formatNu(_old.moneyIn + _old.moneyOut)}.', confirmLabel: 'Remove', destructive: true);
    if (!sure || !mounted) return;
    final ok = await runAction(context, () => ref.read(officeRepositoryProvider).deleteCashEntry(_old.id), success: 'Removed');
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    if (_counted) {
      return AppDialog(
        icon: Icons.fact_check_outlined,
        title: Text(_old!.kind!.label),
        subtitle: formatDate(_old.day),
        width: 480,
        content: Text('${formatNu(_old.moneyIn + _old.moneyOut)}${_old.note == null ? '' : ' · ${_old.note}'}'),
        footerStart: RemoveButton(onPressed: _remove),
        actions: [FilledButton(onPressed: () => Navigator.pop(context, false), child: const ShortcutLabel('Close', WindowKeys.close))],
      );
    }
    final others = [for (final b in widget.branches) if (b.id != _branch) b];
    return dialog(
      icon: Icons.edit_note_rounded,
      title: _old == null ? 'New cash entry' : 'Cash entry',
      subtitle: 'Cash that is no sale, payment or expense. Spending goes in Expenses, bank deposits in the Bank book.',
      save: _old == null ? 'Add' : 'Save',
      footerStart: _old == null
          ? null
          : RemoveButton(onPressed: saving ? null : _remove),
      onSave: () => submit(
          () => ref.read(officeRepositoryProvider).saveCashEntry(
                widget.scope.venueId,
                {
                  'branch_id': _branch,
                  'kind': _kind.value,
                  'amount': '${amountOf(_amount)}',
                  'on_day': isoDay(_on!),
                  'note': _note.text.trim(),
                  if (_kind == CashEntryKind.branch) 'to_branch_id': _to,
                },
                entryId: _old?.id,
              ),
          _old == null ? 'Added to the book' : 'Saved'),
      children: [
        const FieldLabel('What it was *'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in CashEntryKind.choosable)
            if (k != CashEntryKind.branch || widget.branches.length > 1)
              ChoiceChip(
                avatar: Icon(k.isIn ? Icons.south_west_rounded : Icons.north_east_rounded, size: 16),
                label: Text(k.label),
                selected: _kind == k,
                onSelected: (_) => setState(() => _kind = k),
              ),
        ]),
        if (widget.scope.manyBranches) ...[
          formGap,
          BranchField(
              label: 'The cash of', branches: widget.scope.branches, value: _branch, onChanged: (v) => setState(() {
                    _branch = v ?? _branch;
                    if (_to == _branch) _to = null;
                  })),
        ],
        if (_kind == CashEntryKind.branch) ...[
          formGap,
          DropdownButtonFormField<String>(
            key: ValueKey('to-$_branch'),
            initialValue: others.any((b) => b.id == _to) ? _to : null,
            decoration: const InputDecoration(labelText: 'To the branch *'),
            items: [for (final b in others) DropdownMenuItem(value: b.id, child: Text(b.name))],
            onChanged: (v) => setState(() => _to = v),
            validator: (v) => v == null ? 'Choose the branch it went to' : null,
          ),
        ],
        formGap,
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: day('Day', _on, (d) => _on = d)),
          const SizedBox(width: 12),
          Expanded(child: AmountField(controller: _amount, label: 'Amount', min: 1, max: 99999999)),
        ]),
        formGap,
        text(_note, 'Note', max: 200),
      ],
    );
  }
}

/// A line that came from somewhere else: what it is, and for a cash expense,
/// the drawer it was paid from.
class _LineDialog extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final CashLine line;
  final String branch;

  const _LineDialog({required this.scope, required this.line, required this.branch});

  @override
  ConsumerState<_LineDialog> createState() => _LineDialogState();
}

class _LineDialogState extends OfficeFormState<_LineDialog> {
  late String? _drawer = widget.line.drawerId;

  @override
  Widget build(BuildContext context) {
    final l = widget.line;
    final drawers = l.canPickDrawer
        ? [for (final d in ref.watch(openDrawersProvider(widget.scope.venueId)).valueOrNull ?? const <OpenDrawer>[]) if (d.venueId == l.venueId) d]
        : const <OpenDrawer>[];
    final where = switch (l.source) {
      'payment' => 'A cash payment: change it where it was taken.',
      'expense' => 'A cash expense: change it in Expenses, or where it came from.',
      'purchase' => 'A supplier paid cash back for goods sent back: see Office → Purchases.',
      'bank' => 'From the Bank book: change it there.',
      'drawer' => 'A cash drawer was closed with less or more than it should hold.',
      _ => 'The cash the book started with.',
    };
    final save = drawers.isEmpty || saving || _drawer == l.drawerId
        ? null
        : () => submit(() => ref.read(officeRepositoryProvider).payFromDrawer(l.id, _drawer), 'Saved');
    final window = AppDialog(
      icon: Icons.payments_outlined,
      title: Text(_sourceLabel(l)),
      subtitle: '${widget.branch}, ${formatDate(l.day)}',
      width: 500,
      scrollable: true,
      busy: saving,
      content: Form(
        key: form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          DetailBox([
            DetailLine(l.details, l.moneyIn > 0 ? '+ ${formatNu(l.moneyIn)}' : '− ${formatNu(l.moneyOut)}', bold: true),
          ]),
          const SizedBox(height: 10),
          FormHint(where),
          if (l.drawerId != null && !l.drawerOpen) const FormHint('It came out of a cash drawer that is closed and counted.'),
          if (drawers.isNotEmpty)
            DrawerField(venueId: widget.scope.venueId, branchId: l.venueId, value: _drawer, onChanged: (v) => setState(() => _drawer = v)),
        ]),
      ),
      actions: [
        TextButton(onPressed: saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Close', WindowKeys.close)),
        if (drawers.isNotEmpty)
          FilledButton(onPressed: save, child: ShortcutLabel('Save', OfficeKeys.save.label)),
      ],
    );
    return PageShortcuts(shortcuts: [PageShortcut(OfficeKeys.save, 'Save', save)], child: window);
  }
}
