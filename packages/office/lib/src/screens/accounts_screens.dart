import 'dart:math' as math;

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

part 'accounts_chart.dart';

enum _Tab { profit, balance, trial, journal }

enum _Period { month, year, lastYear, days }

typedef _Range = ({DateTime from, DateTime to});

/// The widths of the columns at a computer, of the trial balance and the journal.
const _dateWidth = 96.0;
const _moneyWidth = 140.0;
const _accountWidth = 210.0;

/// The organisation's accounts, worked out from everything recorded in the
/// app: profit & loss, balance sheet, trial balance and the journal behind
/// them. Any account opens its ledger.
class AccountsScreen extends StatelessWidget {
  final String venueId;

  const AccountsScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context) => OfficePage(
        venueId: venueId,
        title: 'Accounts',
        permissions: const [OfficePermission.accounts],
        builder: (context, scope) => _AccountsPage(scope: scope),
      );
}

class _AccountsPage extends ConsumerStatefulWidget {
  final OfficeScope scope;

  const _AccountsPage({required this.scope});

  @override
  ConsumerState<_AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends ConsumerState<_AccountsPage> {
  _Tab _tab = _Tab.profit;
  _Period _period = _Period.year;
  _Range? _days;

  /// The journal's search: the page's own, so its key opens the journal too.
  final _searchFocus = FocusNode();

  OfficeScope get _scope => widget.scope;

  @override
  void dispose() {
    _searchFocus.dispose();
    super.dispose();
  }

  void _find() {
    setState(() => _tab = _Tab.journal);
    _searchFocus.requestFocus();
  }

  _Range get _range {
    final today = BhutanTime.today();
    return switch (_period) {
      _Period.month => (from: monthOf(today), to: today),
      _Period.year => (from: DateTime(today.year), to: today),
      _Period.lastYear => (from: DateTime(today.year - 1), to: DateTime(today.year - 1, 12, 31)),
      _Period.days => _days ?? (from: monthOf(today), to: today),
    };
  }

  Future<void> _pickDays() async {
    final picked = await pickDayRange(context,
        first: DateTime(2020), last: BhutanTime.today(), initial: DateTimeRange(start: _range.from, end: _range.to));
    if (picked == null) return;
    setState(() {
      _days = (from: BhutanTime.dateOnly(picked.start), to: BhutanTime.dateOnly(picked.end));
      _period = _Period.days;
    });
  }

  void _ledger(Accounts accounts, String? code) {
    if (code == null) return;
    showAppDialog<void>(context: context, builder: (_) => LedgerDialog(scope: _scope, accounts: accounts, code: code, from: _range.from, to: _range.to));
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final range = _range;
    final query = (venueId: _scope.venueId, from: range.from, to: range.to);
    final words = '${formatDate(range.from)} to ${formatDate(range.to)}';
    return AppPage(
      title: 'Accounts',
      body: AsyncValueView<Accounts>(
        value: ref.watch(accountsProvider(query)),
        onRetry: () => ref.invalidate(accountsProvider(query)),
        data: (a) {
          void lines(IconData icon, Color color, String title, String subtitle, int total, List<StatementLine> list) => showAppDialog<void>(
                context: context,
                builder: (_) => DetailsDialog(icon: icon, color: color, title: title, subtitle: subtitle, children: [
                  DetailFacts([(formatBalance(total), 'In all'), ('${list.length}', 'Accounts')]),
                  if (list.isEmpty) const DetailEmpty('Nothing here.') else const DetailHeading('Accounts'),
                  if (list.isNotEmpty)
                    DetailRows([
                      for (final l in [...list]..sort((x, y) => y.amount.compareTo(x.amount)))
                        DetailRow(title: l.name, value: formatBalance(l.amount), onTap: l.code == null ? null : () => _ledger(a, l.code)),
                    ]),
                ]),
              );
          void print() => printOfficePage(context, () => accountsHtml(_scope.organisationName, a, words));
          Future<void> add() async {
            final saved = await showAppDialog<bool>(context: context, builder: (_) => JournalEntryDialog(scope: _scope, accounts: a));
            if (saved == true && mounted) refreshBooks(ref);
          }

          final cost = [if (a.goodsCost != 0) (code: Accounts.costOfGoods, name: 'Cost of goods sold and used', amount: a.goodsCost)];
          // How the days before went, and the way through these: each card's trend and line.
          final was = daysBefore(range.from, range.to);
          final before = ref.watch(accountsProvider((venueId: _scope.venueId, from: was.from, to: was.to))).valueOrNull;
          final against = 'Against ${formatDate(was.from)} to ${formatDate(was.to)}';
          final journal = wide ? ref.watch(ledgerProvider((venueId: _scope.venueId, code: null, from: range.from, to: range.to))).valueOrNull : null;
          final spans = journal == null ? const <ProfitSpan>[] : a.through(journal, range.from, range.to);
          final page = RefreshIndicator(
            onRefresh: () async => refreshBooks(ref),
            child: ListView(padding: pagePadding(context, top: 16, bottom: 40), children: [
              PageActions(
                text: 'Worked out from everything recorded in Health Pro: every payment, sale, expense, purchase, stock and asset posts here by itself.',
                children: [
                  if (ShortcutHint.shows(context)) const ShortcutsButton(),
                  if (wide)
                    OutlinedButton.icon(
                      onPressed: print,
                      style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                      icon: const Icon(Icons.print_outlined, size: 18),
                      label: ShortcutLabel('Print', OfficeKeys.print.label),
                    )
                  else
                    IconButton(tooltip: 'Print', onPressed: print, icon: const Icon(Icons.print_outlined)),
                  ExportButton(
                      compact: MediaQuery.sizeOf(context).width < officeExportNamed,
                      fileName: '${_scope.organisationName} accounts ${isoDay(range.from)} to ${isoDay(range.to)}',
                      load: () async => _sheet(a)),
                  if (wide)
                    FilledButton.icon(
                      onPressed: add,
                      style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: ShortcutLabel('Journal entry', OfficeKeys.add.label),
                    )
                  else
                    IconButton.filled(tooltip: 'Journal entry', onPressed: add, icon: const Icon(Icons.add_rounded)),
                ],
              ),
              Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                // Large text on a phone: the switch shrinks to fit.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ConsoleRangePicker<_Period>(
                    values: const [_Period.month, _Period.year, _Period.lastYear],
                    value: _period,
                    label: (p) => switch (p) { _Period.month => 'This month', _Period.year => 'This year', _ => 'Last year' },
                    onChanged: (p) => setState(() => _period = p),
                  ),
                ),
                TextButton.icon(
                  onPressed: _pickDays,
                  icon: const Icon(Icons.date_range_outlined, size: 18),
                  label: Text(_period == _Period.days ? words : 'Choose days'),
                ),
              ]),
              const SizedBox(height: 12),
              ConsoleCells(columns: MediaQuery.sizeOf(context).width >= 1000 ? 4 : 2, spacing: 12, children: [
                PosStat(
                    icon: Icons.south_west_rounded,
                    value: formatBalance(a.income),
                    count: a.income,
                    format: (v) => formatBalance(v.round()),
                    label: 'Income',
                    note: 'GST left out',
                    trailing: before == null ? null : ConsoleTrend.between(a.income, before.income, tooltip: against),
                    spark: [for (final s in spans) s.income],
                    onTap: () => lines(Icons.south_west_rounded, brand.success, 'Income', words, a.income, a.profitLines(AccountKind.income))),
                PosStat(
                    icon: Icons.north_east_rounded,
                    value: formatBalance(a.expenses),
                    count: a.expenses,
                    format: (v) => formatBalance(v.round()),
                    label: 'Expenses',
                    note: 'With the cost of goods',
                    trailing: before == null ? null : ConsoleTrend.between(a.expenses, before.expenses, moreIsWorse: true, tooltip: against),
                    spark: [for (final s in spans) s.expenses],
                    onTap: () =>
                        lines(Icons.north_east_rounded, brand.danger, 'Expenses', words, a.expenses, [...cost, ...a.profitLines(AccountKind.expense)])),
                PosStat(
                    icon: a.profit < 0 ? Icons.trending_down_rounded : Icons.trending_up_rounded,
                    value: formatBalance(a.profit),
                    count: a.profit,
                    format: (v) => formatBalance(v.round()),
                    label: a.profit < 0 ? 'Loss' : 'Profit',
                    note: 'Income less expenses',
                    trailing: before == null ? null : ConsoleTrend.between(a.profit, before.profit, tooltip: against),
                    spark: [for (final s in spans) s.profit],
                    onTap: () => showAppDialog<void>(
                          context: context,
                          builder: (_) => DetailsDialog(icon: Icons.trending_up_rounded, color: brand.success, title: 'Profit', subtitle: words, children: [
                            DetailBox([
                              DetailLine('Income', formatBalance(a.income)),
                              DetailLine('Cost of goods sold and used', formatBalance(-a.goodsCost)),
                              DetailLine('Gross profit', formatBalance(a.grossProfit), bold: true),
                              DetailLine('Other expenses', formatBalance(a.goodsCost - a.expenses)),
                              DetailLine(a.profit < 0 ? 'Loss' : 'Profit', formatBalance(a.profit), bold: true, total: true),
                            ]),
                          ]),
                        )),
                PosStat(
                    icon: Icons.balance_outlined,
                    value: formatBalance(a.totalOwns - a.totalOwes),
                    count: a.totalOwns - a.totalOwes,
                    format: (v) => formatBalance(v.round()),
                    label: 'Net worth',
                    note: 'On ${formatDate(range.to)}',
                    onTap: () => showAppDialog<void>(
                          context: context,
                          builder: (_) => DetailsDialog(
                              icon: Icons.balance_outlined, color: brand.accent, title: 'Net worth', subtitle: 'At the end of ${formatDate(range.to)}', children: [
                            DetailBox([
                              DetailLine('What is owned', formatBalance(a.totalOwns)),
                              DetailLine('What is owed', formatBalance(-a.totalOwes)),
                              DetailLine('Net worth', formatBalance(a.totalOwns - a.totalOwes), bold: true, total: true),
                            ]),
                          ]),
                        )),
              ]),
              const SizedBox(height: 20),
              ViewTabs<_Tab>(
                selected: _tab,
                onChanged: (v) => setState(() => _tab = v),
                tabs: [
                  ViewTab(value: _Tab.profit, label: wide ? 'Profit & loss' : 'P & L', icon: Icons.trending_up_rounded),
                  ViewTab(value: _Tab.balance, label: wide ? 'Balance sheet' : 'Balance', icon: Icons.balance_outlined),
                  ViewTab(value: _Tab.trial, label: wide ? 'Trial balance' : 'Trial', icon: Icons.rule_rounded),
                  const ViewTab(value: _Tab.journal, label: 'Journal', icon: Icons.menu_book_outlined),
                ],
              ),
              const SizedBox(height: 14),
              ...switch (_tab) {
                _Tab.profit => [
                    _ProfitChart(scope: _scope, accounts: a, from: range.from, to: range.to, onOpen: (code) => _ledger(a, code)),
                    _profit(a, cost),
                  ],
                _Tab.balance => _balance(a, range.to),
                _Tab.trial => [_trial(a)],
                _Tab.journal => [_Journal(scope: _scope, accounts: a, from: range.from, to: range.to, searchFocus: _searchFocus)],
              },
            ]),
          );
          return PageShortcuts(
            title: 'Accounts',
            shortcuts: [
              PageShortcut(OfficeKeys.find, 'Find in the journal', _find),
              PageShortcut(OfficeKeys.add, 'Journal entry', add),
              PageShortcut(OfficeKeys.print, 'Print', print),
            ],
            guides: [officeWindowGuide('With a form open')],
            child: page,
          );
        },
      ),
    );
  }

  Widget _profit(Accounts a, List<StatementLine> cost) => _Statement(onOpen: (code) => _ledger(a, code), parts: [
        (title: 'Income', lines: a.profitLines(AccountKind.income), total: 'Total income', amount: a.income),
        (title: 'Cost of goods', lines: cost, total: 'Gross profit', amount: a.grossProfit),
        (title: 'Expenses', lines: a.profitLines(AccountKind.expense), total: a.profit < 0 ? 'Loss' : 'Profit', amount: a.profit),
      ]);

  List<Widget> _balance(Accounts a, DateTime at) {
    final other = a.all.where((x) => x.code == '3900').firstOrNull?.closing ?? 0;
    return [
      if (other != 0)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DetailNote(
              icon: Icons.help_outline_rounded,
              text: '${formatNu(other.abs())} of bank money waits under To be sorted: open its line in the Bank book and say what it was for.'),
        ),
      LayoutBuilder(builder: (context, c) {
        final owned = _Statement(onOpen: (code) => _ledger(a, code), parts: [
          (title: 'What is owned', lines: a.owns, total: 'Total owned, ${formatDate(at)}', amount: a.totalOwns),
        ]);
        final owed = _Statement(onOpen: (code) => _ledger(a, code), parts: [
          (title: 'What is owed', lines: a.owes, total: 'Total owed', amount: a.totalOwes),
          (title: 'Capital', lines: a.capital, total: 'Owed and capital', amount: a.totalOwes + a.totalCapital),
        ]);
        // Side by side, as a balance sheet is read, where there is room.
        if (c.maxWidth < 900) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [owned, const SizedBox(height: 14), owed]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: owned), const SizedBox(width: 14), Expanded(child: owed)]);
      }),
    ];
  }

  Widget _trial(Accounts a) {
    if (a.trial.isEmpty) return const EmptyNote(icon: Icons.rule_rounded, message: 'Nothing recorded yet.');
    final kinds = {for (final x in a.all) x.code: x.kind};
    // The earlier profit has no account of its own: it is capital.
    AccountKind kindOf(_TrialRow r) => kinds[r.code] ?? AccountKind.equity;
    final rows = [for (final k in AccountKind.values) for (final r in a.trial) if (kindOf(r) == k) r];
    int debits(List<_TrialRow> of) => of.fold(0, (n, r) => n + r.debit);
    int credits(List<_TrialRow> of) => of.fold(0, (n, r) => n + r.credit);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PosTable<_TrialRow>(
        key: ValueKey(_range),
        noun: 'account',
        rows: rows,
        band: (r) => kindOf(r).label,
        bandTotal: (list) =>
            [if (debits(list) > 0) 'Dr ${formatNu(debits(list))}', if (credits(list) > 0) 'Cr ${formatNu(credits(list))}'].join(' · '),
        columns: [
          PosColumn('Account', sortBy: (r) => r.name.toLowerCase()),
          PosColumn('Debit', width: _moneyWidth, right: true, sortBy: (r) => r.debit),
          PosColumn('Credit', width: _moneyWidth, right: true, sortBy: (r) => r.credit),
        ],
        row: (r, wide, full) => _TrialLine(row: r, wide: wide, onTap: r.code == null ? null : () => _ledger(a, r.code)),
      ),
      const SizedBox(height: 14),
      _TrialTotals(debit: debits(rows), credit: credits(rows)),
    ]);
  }

  Spreadsheet _sheet(Accounts a) => Spreadsheet(
        sheetName: 'Accounts',
        headings: const ['Account', 'Kind', 'Before (debit less credit)', 'Debit', 'Credit', 'At the end (debit less credit)'],
        rows: [
          for (final x in a.all)
            if (x.opening != 0 || x.debit != 0 || x.credit != 0) [x.name, x.kind.label, x.opening, x.debit, x.credit, x.closing],
        ],
      );
}

/// The statements on paper: profit & loss, balance sheet and trial balance.
String accountsHtml(String organisation, Accounts a, String period) {
  List<List<String>> rows(List<(String, int, bool)> of) => [for (final (name, amount, _) in of) [name, formatBalance(amount)]];
  ({String? heading, List<String> columns, List<List<String>> rows, bool footer, Set<int> numeric}) table(
          String heading, List<StatementLine> lines, String total, int amount) =>
      (
        heading: heading,
        columns: const ['', 'Amount'],
        numeric: const {1},
        footer: true,
        rows: rows([for (final l in lines) (l.name, l.amount, false), (total, amount, true)]),
      );
  final trial = a.trial;
  return officePrintHtml(
    organisation: organisation,
    title: 'Accounts',
    subtitle: period,
    tables: [
      table('Profit & loss: income', a.profitLines(AccountKind.income), 'Total income', a.income),
      table('Expenses', [
        if (a.goodsCost != 0) (code: Accounts.costOfGoods, name: 'Cost of goods sold and used', amount: a.goodsCost),
        ...a.profitLines(AccountKind.expense),
      ], 'Total expenses', a.expenses),
      table('Result', const [], a.profit < 0 ? 'Loss' : 'Profit', a.profit),
      table('Balance sheet: what is owned', a.owns, 'Total owned', a.totalOwns),
      table('What is owed', a.owes, 'Total owed', a.totalOwes),
      table('Capital', a.capital, 'Owed and capital', a.totalOwes + a.totalCapital),
      (
        heading: 'Trial balance',
        columns: const ['Account', 'Debit', 'Credit'],
        numeric: const {1, 2},
        footer: true,
        rows: [
          for (final r in trial) [r.name, r.debit == 0 ? '' : formatNu(r.debit), r.credit == 0 ? '' : formatNu(r.credit)],
          ['Total', formatNu(trial.fold(0, (n, r) => n + r.debit)), formatNu(trial.fold(0, (n, r) => n + r.credit))],
        ],
      ),
    ],
    signatures: const ['Prepared by', 'Approved by'],
  );
}

typedef _TrialRow = ({String? code, String name, int debit, int credit});
typedef _Part = ({String title, List<StatementLine> lines, String total, int amount});

/// A statement as one card: its parts, each with its accounts and what it comes to.
class _Statement extends StatelessWidget {
  final List<_Part> parts;
  final ValueChanged<String> onOpen;

  const _Statement({required this.parts, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final (:strong, :plain, small: _) = listType(context);
    final red = brand.readable(brand.danger);
    final rule = Divider(height: 1, thickness: 1, color: brand.glassBorder);
    return PosPanel(
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(builder: (context, c) {
          final wide = c.maxWidth >= 480;
          final padding = wide ? const EdgeInsets.fromLTRB(18, 10, 14, 10) : const EdgeInsets.fromLTRB(14, 11, 10, 11);
          Widget line(String name, int amount, {bool total = false, bool opens = false}) => Padding(
                padding: padding,
                child: Row(children: [
                  Expanded(child: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: total ? strong : plain)),
                  const SizedBox(width: 12),
                  Text(formatBalance(amount),
                      style: (total ? strong.copyWith(fontSize: 15.5, fontWeight: FontWeight.w800) : strong.copyWith(fontWeight: FontWeight.w600))
                          .copyWith(color: amount < 0 ? red : null)),
                  listArrow(context, wide: wide, shown: opens),
                ]),
              );
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (n, p) in parts.indexed) ...[
              if (n > 0) rule,
              Container(
                color: ink.tint,
                padding: EdgeInsets.fromLTRB(wide ? 18 : 14, 9, 14, 9),
                child: Text(p.title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ink.heading)),
              ),
              rule,
              for (final l in p.lines) ...[
                if (l.code == null)
                  line(l.name, l.amount)
                else
                  InkWell(
                    onTap: () => onOpen(l.code!),
                    hoverColor: brand.accent.withValues(alpha: brand.isLight ? 0.04 : 0.08),
                    child: line(l.name, l.amount, opens: true),
                  ),
                rule,
              ],
              line(p.total, p.amount, total: true),
            ],
          ]);
        }),
      ),
    );
  }
}

/// An account in the trial balance: its debit or its credit.
class _TrialLine extends StatelessWidget {
  final _TrialRow row;
  final bool wide;
  final VoidCallback? onTap;

  const _TrialLine({required this.row, required this.wide, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final (:strong, :plain, small: _) = listType(context);
    Widget money(int n) => SizedBox(width: _moneyWidth, child: Text(n == 0 ? '' : formatNu(n), textAlign: TextAlign.right, style: plain));
    return InkWell(
      onTap: onTap,
      hoverColor: brand.accent.withValues(alpha: brand.isLight ? 0.04 : 0.08),
      child: Padding(
        padding: wide ? PosTable.rowPadding : const EdgeInsets.fromLTRB(14, 11, 10, 11),
        child: Row(children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Text(row.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: strong),
            ),
          ),
          if (wide) ...[
            money(row.debit),
            money(row.credit),
          ] else
            Text(row.debit > 0 ? 'Dr ${formatNu(row.debit)}' : 'Cr ${formatNu(row.credit)}', style: plain),
          listArrow(context, wide: wide, shown: onTap != null),
        ]),
      ),
    );
  }
}

/// What both sides of the trial balance come to: the same, or something is wrong.
class _TrialTotals extends StatelessWidget {
  final int debit;
  final int credit;

  const _TrialTotals({required this.debit, required this.credit});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final (:strong, plain: _, :small) = listType(context);
    final same = debit == credit;
    Widget sum(String label, int amount) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: small),
          const SizedBox(height: 2),
          Text(formatNu(amount), style: strong.copyWith(fontSize: 16, fontWeight: FontWeight.w800)),
        ]);
    return PosPanel(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      child: Wrap(spacing: 40, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        sum('Total debit', debit),
        sum('Total credit', credit),
        StatusChip(
          label: same ? 'Both sides agree' : '${formatNu((debit - credit).abs())} apart',
          color: same ? brand.success : brand.danger,
          icon: same ? Icons.check_rounded : Icons.warning_amber_rounded,
        ),
      ]),
    );
  }
}

/// The journal: every transaction, what it debited and what it credited.
class _Journal extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final Accounts accounts;
  final DateTime from;
  final DateTime to;
  final FocusNode searchFocus;

  const _Journal({required this.scope, required this.accounts, required this.from, required this.to, required this.searchFocus});

  @override
  ConsumerState<_Journal> createState() => _JournalState();
}

class _JournalState extends ConsumerState<_Journal> {
  final _search = TextEditingController();

  /// Only entries typed in (true) or posted by the app (false); null for all.
  bool? _typed;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accounts = widget.accounts;
    final query = (venueId: widget.scope.venueId, code: null, from: widget.from, to: widget.to);
    return ref.watch(ledgerProvider(query)).when(
          loading: () => const Center(child: Padding(padding: EdgeInsets.all(32), child: HealthProLoader())),
          error: (e, _) => EmptyNote(
              icon: Icons.error_outline_rounded, message: friendlyError(e), actionLabel: 'Try again', onAction: () => ref.invalidate(ledgerProvider(query))),
          data: (lines) {
            if (lines.isEmpty) return const EmptyNote(icon: Icons.menu_book_outlined, message: 'Nothing recorded in these days.');
            final q = _search.text.trim().toLowerCase();
            final shown = [
              for (final l in lines.reversed)
                if ((_typed == null || l.isTyped == _typed) &&
                    (q.isEmpty || '${l.details} ${accounts.nameOf(l.debit)} ${accounts.nameOf(l.credit)} ${l.branch ?? ''}'.toLowerCase().contains(q)))
                  l,
            ];
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              PosFinder(
                search: _search,
                hint: 'Entry, account or branch',
                focus: widget.searchFocus,
                shortcut: OfficeKeys.find.label,
                secondTabs: true,
                onSearch: () => setState(() {}),
                tabs: [
                  for (final (typed, label) in const [(null, 'All'), (false, 'Automatic'), (true, 'Typed in')])
                    PosCategoryTab(
                      label: label,
                      count: typed == null ? lines.length : lines.where((l) => l.isTyped == typed).length,
                      selected: _typed == typed,
                      onTap: () => setState(() => _typed = typed),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              if (shown.isEmpty && q.isNotEmpty)
                EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'No entry found',
                  message: 'Nothing here in these days matches "${_search.text.trim()}".',
                  actionLabel: 'Clear the search',
                  onAction: () => setState(_search.clear),
                )
              else if (shown.isEmpty)
                EmptyNote(icon: Icons.menu_book_outlined, message: _typed! ? 'No entry was typed in these days.' : 'Nothing posted by itself in these days.')
              else
                PosTable<JournalLine>(
                  // A fresh list, from its first lines, for other days, another tab or search.
                  key: ValueKey('${widget.from}-${widget.to}-$_typed-$q'),
                  noun: 'line',
                  rows: shown,
                  band: (l) => formatMonth(l.day),
                  bandTotal: (list) => formatNu(list.fold(0, (n, l) => n + l.amount)),
                  columns: [
                    PosColumn('Date', width: _dateWidth, sortBy: (l) => l.day),
                    const PosColumn('Particulars'),
                    const PosColumn('Debit', width: _accountWidth, fullOnly: true),
                    const PosColumn('Credit', width: _accountWidth, fullOnly: true),
                    PosColumn('Amount', width: _moneyWidth, right: true, sortBy: (l) => l.amount),
                  ],
                  row: (l, wide, full) =>
                      _JournalRow(line: l, accounts: accounts, wide: wide, full: full, onTap: () => showJournalLine(context, ref, accounts, l)),
                ),
            ]);
          },
        );
  }
}

/// A line of the journal: when, what, the account debited and the one
/// credited (under its name where they have no columns), and the amount.
class _JournalRow extends StatelessWidget {
  final JournalLine line;
  final Accounts accounts;
  final bool wide;
  final bool full;
  final VoidCallback onTap;

  const _JournalRow({required this.line, required this.accounts, required this.wide, required this.full, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final (:strong, :plain, :small) = listType(context);
    final debit = accounts.nameOf(line.debit), credit = accounts.nameOf(line.credit);
    Widget account(String name) => SizedBox(
        width: _accountWidth,
        child: Padding(padding: const EdgeInsets.only(right: 12), child: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: plain)));
    final amount = Text(formatNu(line.amount), textAlign: TextAlign.right, style: strong);
    return InkWell(
      onTap: onTap,
      hoverColor: brand.accent.withValues(alpha: brand.isLight ? 0.04 : 0.08),
      child: Padding(
        padding: wide ? PosTable.rowPadding : const EdgeInsets.fromLTRB(14, 11, 10, 11),
        child: Row(children: [
          if (wide) SizedBox(width: _dateWidth, child: Text(formatShortDate(line.day), style: plain)),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(line.details, maxLines: 2, overflow: TextOverflow.ellipsis, style: strong),
                if (!full) ...[
                  const SizedBox(height: 2),
                  if (!wide) Text(formatShortDate(line.day), style: small),
                  Text('Dr $debit · Cr $credit', maxLines: 3, overflow: TextOverflow.ellipsis, style: small),
                ],
              ]),
            ),
          ),
          if (full) ...[account(debit), account(credit)],
          if (wide) SizedBox(width: _moneyWidth, child: amount) else amount,
          listArrow(context, wide: wide),
        ]),
      ),
    );
  }
}

/// One entry of the journal in full; one typed in can be taken out.
Future<void> showJournalLine(BuildContext context, WidgetRef ref, Accounts accounts, JournalLine l) async {
  final remove = await showAppDialog<bool>(
    context: context,
    builder: (context) => DetailsDialog(
      icon: Icons.menu_book_outlined,
      color: context.brand.accent,
      title: formatNu(l.amount),
      subtitle: [formatDate(l.day), if (l.branch != null) l.branch!].join(' · '),
      actions: [
        if (l.isTyped)
          RemoveButton(onPressed: () => Navigator.pop(context, true)),
        FilledButton(onPressed: () => Navigator.pop(context, false), child: const ShortcutLabel('Close', WindowKeys.close)),
      ],
      children: [
        Text(l.details),
        const SizedBox(height: 12),
        DetailBox([
          DetailLine('Debit', accounts.nameOf(l.debit), bold: true),
          DetailLine('Credit', accounts.nameOf(l.credit), bold: true),
        ]),
        if (!l.isTyped) const DetailNote(icon: Icons.lock_outline_rounded, text: 'Posted by itself: change it where it was recorded.'),
      ],
    ),
  );
  if (remove != true || !context.mounted) return;
  final sure = await confirmAction(context,
      title: 'Remove this entry?', message: '${l.details}, ${formatNu(l.amount)}.', confirmLabel: 'Remove', destructive: true);
  if (!sure || !context.mounted) return;
  final ok = await runAction(context, () => ref.read(officeRepositoryProvider).deleteJournalEntry(l.id), success: 'Entry removed');
  if (ok && context.mounted) refreshBooks(ref);
}

/// One account's ledger: what was in it, every line, and what is in it at the end.
class LedgerDialog extends ConsumerWidget {
  final OfficeScope scope;
  final Accounts accounts;
  final String code;
  final DateTime from;
  final DateTime to;

  const LedgerDialog({super.key, required this.scope, required this.accounts, required this.code, required this.from, required this.to});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    final a = accounts.all.where((x) => x.code == code).first;
    // Income and expenses start each time from nothing; the rest carries on.
    final carries = a.kind != AccountKind.income && a.kind != AccountKind.expense;
    final sign = a.isDebit ? 1 : -1;
    return DetailsDialog(
      icon: Icons.menu_book_outlined,
      color: brand.accent,
      title: a.name,
      subtitle: '${a.kind.label} · ${formatDate(from)} to ${formatDate(to)}',
      children: [
        DetailFacts([
          if (carries) (formatBalance(sign * a.opening), 'Before'),
          (formatNu(a.debit), 'Debit'),
          (formatNu(a.credit), 'Credit'),
          (formatBalance(carries ? a.balance : a.period), 'At the end'),
        ]),
        const DetailHeading('Lines', trailing: 'The latest first'),
        ref.watch(ledgerProvider((venueId: scope.venueId, code: code, from: from, to: to))).when(
              loading: () => const Center(child: Padding(padding: EdgeInsets.all(20), child: HealthProLoader())),
              error: (e, _) => DetailEmpty(friendlyError(e)),
              data: (lines) {
                if (lines.isEmpty) return const DetailEmpty('Nothing in these days.');
                var balance = carries ? sign * a.opening : 0;
                final rows = [
                  for (final l in lines) (l, l.debit == code, balance += sign * (l.debit == code ? l.amount : -l.amount)),
                ].reversed.toList();
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  DetailRows([
                    for (final (l, debit, after) in rows)
                      DetailRow(
                        title: l.details,
                        subtitle: '${formatShortDate(l.day)} · ${accounts.nameOf(debit ? l.credit : l.debit)}',
                        value: '${debit ? 'Dr' : 'Cr'} ${formatNu(l.amount)}',
                        valueNote: formatBalance(after),
                        onTap: () => showJournalLine(context, ref, accounts, l),
                      ),
                  ]),
                ]);
              },
            ),
      ],
    );
  }
}

/// An entry of the accountant's own: one account debited, another credited.
class JournalEntryDialog extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final Accounts accounts;

  const JournalEntryDialog({super.key, required this.scope, required this.accounts});

  @override
  ConsumerState<JournalEntryDialog> createState() => _JournalEntryDialogState();
}

class _JournalEntryDialogState extends OfficeFormState<JournalEntryDialog> {
  String? _debit;
  String? _credit;
  DateTime? _on = BhutanTime.today();
  final _amount = MoneyController();
  final _note = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final options = [for (final a in widget.accounts.all) if (!a.hasOwnBook) DropdownOption(a.code, '${a.name} · ${a.kind.label}')];
    Widget pick(String label, String? value, ValueChanged<String?> onChanged) => SearchableDropdown<String>(
          options: options,
          value: value,
          onChanged: (v) => setState(() => onChanged(v)),
          decoration: InputDecoration(labelText: label),
          hint: 'Choose the account',
          searchHint: 'Find an account',
          validator: (v) => v == null
              ? 'Choose the account'
              : _debit == _credit
                  ? 'Choose two different accounts'
                  : null,
        );
    return dialog(
      icon: Icons.menu_book_outlined,
      title: 'Journal entry',
      subtitle: 'For what nothing else in the app records: something owed but not billed, a correction from your accountant.',
      save: 'Add entry',
      onSave: () => submit(
          () => ref.read(officeRepositoryProvider).saveJournalEntry(widget.scope.venueId, {
                'on_day': isoDay(_on!),
                'debit': _debit,
                'credit': _credit,
                'amount': '${amountOf(_amount)}',
                'note': _note.text.trim(),
              }),
          'Entry added'),
      children: [
        pick('Debit *', _debit, (v) => _debit = v),
        formGap,
        pick('Credit *', _credit, (v) => _credit = v),
        formGap,
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: day('Day', _on, (d) => _on = d)),
          const SizedBox(width: 12),
          Expanded(child: AmountField(controller: _amount, label: 'Amount', min: 1, max: 99999999)),
        ]),
        formGap,
        text(_note, 'What for', max: 300, required: true, maxLines: 3),
        const SizedBox(height: 6),
        const FormHint('Cash, bank and stock are changed in the Cash book, Bank book and Stock.'),
      ],
    );
  }
}
