import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/office_models.dart';
import '../data/office_repository.dart';
import '../office_permissions.dart';
import '../shell/office_navigation.dart';
import '../widgets/office_widgets.dart';

part 'payroll_details.dart';

void _refreshPayroll(WidgetRef ref) {
  ref.invalidate(payslipsProvider);
  ref.invalidate(employeePayslipsProvider);
  // A paid salary is in Expenses and the bank book.
  ref.invalidate(bankBalancesProvider);
  ref.invalidate(bankBookProvider);
}

/// Payroll: a month's payslips, worked out from each person's pay and the
/// attendance register (absent days and half days unpaid), checked, given a
/// month's extras, and paid. A paid salary goes into Expenses and the bank
/// book; what it withholds (PF, TDS, GIS...) into Expenses too.
class PayrollScreen extends StatelessWidget {
  final String venueId;

  const PayrollScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context) => OfficePage(
        venueId: venueId,
        title: 'Payroll',
        permissions: const [OfficePermission.payroll],
        builder: (context, scope) => _Payroll(scope: scope),
      );
}

/// Works the month out again.
final _againKey = ShortcutKeys.character('W');

/// The widths of the columns at a computer.
const _daysWidth = 110.0;
const _moneyWidth = 126.0;
const _statusWidth = 110.0;

/// How much of the month's payslips are paid, sweeping round to [share].
class _PaidRing extends StatelessWidget {
  final double share;

  const _PaidRing({required this.share});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox.square(
          dimension: 30,
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: share),
              duration: Motion.of(context, Motion.chart),
              curve: Motion.ease,
              builder: (context, t, _) => CircularProgressIndicator(
                  value: t, strokeWidth: 4, strokeCap: StrokeCap.round, color: context.brand.success, backgroundColor: context.brand.glassBorder),
            ),
          ),
        ),
      );
}

class _Payroll extends ConsumerStatefulWidget {
  final OfficeScope scope;

  const _Payroll({required this.scope});

  @override
  ConsumerState<_Payroll> createState() => _PayrollState();
}

class _PayrollState extends ConsumerState<_Payroll> {
  /// Early in a month, last month's pay is the one to do.
  late DateTime _month = () {
    final t = BhutanTime.today();
    return t.day <= 10 ? DateTime(t.year, t.month - 1) : DateTime(t.year, t.month);
  }();
  bool _working = false;
  final _search = TextEditingController();

  /// Only the paid (true) or those still to pay (false); null for all.
  bool? _paid;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _org => widget.scope.organisationId;

  Future<void> _prepare({required bool again}) async {
    if (again) {
      final sure = await confirmAction(
        context,
        title: 'Work out ${formatMonth(_month)} again?',
        message: 'The drafts are worked out afresh from everyone\'s pay and the register. Extra lines and notes stay; paid payslips '
            'aren\'t touched.',
        confirmLabel: 'Work it out',
      );
      if (!sure || !mounted) return;
    }
    setState(() => _working = true);
    var count = 0;
    final ok = await runAction(context, () async {
      count = await ref.read(officeRepositoryProvider).preparePayroll(widget.scope.venueId, _month);
    });
    if (!mounted) return;
    setState(() => _working = false);
    if (!ok) return;
    showFeedback(context, count == 0 ? 'No one to pay for ${formatMonth(_month)}' : '$count ${count == 1 ? 'payslip' : 'payslips'} ready');
    _refreshPayroll(ref);
  }

  Future<void> _pay(List<Payslip> drafts) async {
    final paid = await showAppDialog<bool>(context: context, builder: (_) => PayDialog(scope: widget.scope, payslips: drafts));
    if (paid == true) _refreshPayroll(ref);
  }

  Future<void> _open(Payslip p) async {
    final changed = await showAppDialog<bool>(context: context, builder: (_) => PayslipDialog(scope: widget.scope, payslip: p));
    if (changed == true) _refreshPayroll(ref);
  }

  @override
  Widget build(BuildContext context) {
    final scope = widget.scope;
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 700;
    final query = (orgId: _org, month: _month);
    return AppPage(
      title: 'Payroll',
      body: AsyncValueView<List<Payslip>>(
        value: ref.watch(payslipsProvider(query)),
        onRetry: () => ref.invalidate(payslipsProvider(query)),
        data: (slips) {
          final t = payrollTotals(slips);
          final drafts = [for (final p in slips) if (!p.paid && p.net > 0) p];
          final unmarked = slips.where((p) => !p.paid).fold(0, (s, p) => s + p.unmarked);
          final q = _search.text.trim().toLowerCase();
          // Those still to pay first.
          final shown = [
            for (final paid in const [false, true])
              for (final p in slips)
                if (p.paid == paid &&
                    (_paid == null || _paid == paid) &&
                    (q.isEmpty || '${p.fullName} ${p.position ?? ''} ${scope.manyBranches ? scope.branchName(p.venueId) : ''}'.toLowerCase().contains(q)))
                  p,
          ];
          final again = _working ? null : () => _prepare(again: true);
          void print() => printOfficePage(context, () => _registerHtml(slips));
          // Each card is the month's summary; a tap shows all that's behind it.
          void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);
          final page = RefreshIndicator(
            onRefresh: () => ref.refresh(payslipsProvider(query).future),
            child: ListView(
              padding: pagePadding(context, top: 16, bottom: 40),
              children: [
                PageActions(
                  text: "Each month's pay, worked out from the attendance register.",
                  children: [
                    if (slips.isNotEmpty) ...[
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
                        // Icons alone, with their keys, where the open side menu leaves no room for four buttons.
                        compact: !wide || (width >= 1000 && width < 1100),
                        fileName: '${scope.organisationName} payroll ${formatMonth(_month)}',
                        load: () async => _sheet(slips),
                      ),
                      PageShortcuts(
                        group: PageShortcuts.ownPage,
                        shortcuts: [PageShortcut(_againKey, 'Work out again', again)],
                        child: width >= 1280
                            ? OutlinedButton.icon(
                                onPressed: again,
                                style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                                icon: const Icon(Icons.refresh_rounded, size: 18),
                                label: ShortcutLabel('Work out again', _againKey.label),
                              )
                            : IconButton(
                                tooltip: shortcutTip(context, 'Work out again', _againKey.label),
                                onPressed: again,
                                icon: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.refresh_rounded), ShortcutHint(_againKey.label)]),
                              ),
                      ),
                    ],
                    if (drafts.isNotEmpty && wide)
                      ButtonShortcut(
                        'Y',
                        label: drafts.length == 1 ? 'Pay 1 payslip' : 'Pay ${drafts.length} payslips',
                        child: FilledButton.icon(
                          onPressed: () => _pay(drafts),
                          style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                          icon: const Icon(Icons.payments_outlined, size: 18),
                          label: ShortcutLabel(drafts.length == 1 ? 'Pay 1 payslip' : 'Pay ${drafts.length} payslips', 'Y'),
                        ),
                      )
                    else if (drafts.isNotEmpty)
                      IconButton.filled(
                          tooltip: drafts.length == 1 ? 'Pay 1 payslip' : 'Pay ${drafts.length} payslips',
                          onPressed: () => _pay(drafts),
                          icon: const Icon(Icons.payments_outlined)),
                  ],
                ),
                MonthStepper(month: _month, onChanged: (m) => setState(() => _month = m)),
                const SizedBox(height: 8),
                if (slips.isEmpty)
                  EmptyState(
                    icon: Icons.payments_outlined,
                    art: Art3D.moneyBag,
                    title: 'No payslips for ${formatMonth(_month)} yet',
                    message: 'Work out the month: each person\'s pay for the days they worked, from the attendance register and '
                        'their pay on the Staff list.',
                    actionLabel: _working ? null : 'Work out ${formatMonth(_month)}',
                    onAction: _working ? null : () => _prepare(again: false),
                  )
                else ...[
                  ConsoleCells(columns: MediaQuery.sizeOf(context).width >= 1000 ? 4 : 2, spacing: 12, children: [
                    PosStat(
                        icon: Icons.account_balance_wallet_outlined,
                        value: formatNu(t.gross),
                        count: t.gross,
                        format: (v) => formatNu(v.round()),
                        label: 'Gross pay',
                        note: '${t.count} ${t.count == 1 ? 'person' : 'people'}',
                        onTap: () => details(_GrossDetails(slips: slips, month: _month, scope: scope, onOpen: _open))),
                    PosStat(
                        icon: Icons.remove_circle_outline_rounded,
                        value: formatNu(t.deductions),
                        count: t.deductions,
                        format: (v) => formatNu(v.round()),
                        label: 'Deductions',
                        note: 'Provident fund, TDS and the rest',
                        onTap: () => details(_DeductionsDetails(slips: slips, month: _month, scope: scope, onOpen: _open))),
                    PosStat(
                        icon: Icons.payments_outlined,
                        value: formatNu(t.net),
                        count: t.net,
                        format: (v) => formatNu(v.round()),
                        label: 'Net pay',
                        note: 'To take home',
                        onTap: () => details(_NetDetails(slips: slips, month: _month, scope: scope, onOpen: _open))),
                    PosStat(
                        icon: t.paid == t.count ? Icons.check_circle_rounded : Icons.pending_outlined,
                        value: '${t.paid} of ${t.count}',
                        count: t.paid,
                        format: (v) => '${v.round()} of ${t.count}',
                        trailing: _PaidRing(share: t.paid / t.count),
                        label: 'Paid',
                        note: formatNu(t.netPaid),
                        onTap: () => details(_PaidDetails(slips: slips, month: _month, scope: scope, onOpen: _open, onPay: _pay))),
                  ]),
                  if (unmarked > 0) ...[
                    const SizedBox(height: 12),
                    FormHint('$unmarked ${unmarked == 1 ? 'day is' : 'days are'} not marked in the register, and counted as worked. '
                        'Mark them under Attendance, then work the month out again.'),
                  ],
                  const SizedBox(height: 20),
                  PosFinder(
                    search: _search,
                    hint: 'Name or position',
                    onSearch: () => setState(() {}),
                    tabs: [
                      for (final (paid, label, count) in [(null, 'All', t.count), (false, 'To pay', t.count - t.paid), (true, 'Paid', t.paid)])
                        PosCategoryTab(label: label, count: count, selected: _paid == paid, onTap: () => setState(() => _paid = paid)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (shown.isEmpty && q.isNotEmpty)
                    EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'No payslip found',
                      message: 'No one here matches "${_search.text.trim()}".',
                      actionLabel: 'Clear the search',
                      onAction: () => setState(_search.clear),
                    )
                  else if (shown.isEmpty)
                    EmptyNote(icon: Icons.payments_outlined, message: _paid! ? 'No one is paid for ${formatMonth(_month)} yet.' : 'Everyone is paid for ${formatMonth(_month)}.')
                  else
                    PosTable<Payslip>(
                      // A fresh list, from its first lines, for another month, tab or search.
                      key: ValueKey('$_month-$_paid-$q'),
                      noun: 'payslip',
                      rows: shown,
                      band: (p) => p.paid ? 'Paid' : 'To pay',
                      bandTotal: (list) => 'Net ${formatBalance(list.fold(0, (n, p) => n + p.net))}',
                      columns: [
                        PosColumn('Name', sortBy: (p) => p.fullName.toLowerCase()),
                        PosColumn('Days paid', width: _daysWidth, sortBy: (p) => p.paidDays),
                        PosColumn('Gross', width: _moneyWidth, right: true, fullOnly: true, sortBy: (p) => p.gross),
                        PosColumn('Deductions', width: _moneyWidth, right: true, fullOnly: true, sortBy: (p) => p.totalDeductions),
                        PosColumn('Net pay', width: _moneyWidth, right: true, sortBy: (p) => p.net),
                        const PosColumn('Status', width: _statusWidth, right: true),
                      ],
                      row: (p, wide, full) => _PayslipRow(
                        slip: p,
                        branch: scope.manyBranches ? scope.branchName(p.venueId) : null,
                        wide: wide,
                        full: full,
                        onTap: () => _open(p),
                      ),
                    ),
                ],
              ],
            ),
          );
          return PageShortcuts(
            title: 'Payroll',
            shortcuts: [PageShortcut(OfficeKeys.print, 'Print', slips.isEmpty ? null : print)],
            guides: [officeWindowGuide('With a window open')],
            child: page,
          );
        },
      ),
    );
  }

  Spreadsheet _sheet(List<Payslip> slips) => Spreadsheet(
        sheetName: 'Payroll',
        headings: const ['Name', 'Position', 'Branch', 'Days in month', 'Days paid', 'Present', 'Absent', 'Half days', 'Leave', 'Off',
          'Not marked', 'Basic pay', 'Basic earned', 'Allowances', 'Extras paid', 'Gross', 'Deductions', 'Net pay', 'Status', 'Paid on',
          'Paid by', 'Reference'],
        rows: [
          for (final p in slips)
            [
              p.fullName, p.position, widget.scope.branchName(p.venueId), p.daysInMonth, p.paidDays, p.present, p.absent, p.halfDays,
              p.leave, p.off, p.unmarked, p.basicPay, p.earnedBasic, sumOf(p.allowances),
              sumOf([for (final e in p.extras) if (e.kind == PayLineKind.earning) e]), p.gross, p.totalDeductions, p.net,
              p.status.label, p.paidOn, p.method?.label, p.reference,
            ],
        ],
      );

  String _registerHtml(List<Payslip> slips) {
    final t = payrollTotals(slips);
    return officePrintHtml(
      organisation: widget.scope.organisationName,
      title: 'Payroll register',
      subtitle: formatMonth(_month),
      details: [
        ('People', '${t.count}'),
        ('Paid', '${t.paid} of ${t.count}'),
        ('Gross pay', formatNu(t.gross)),
        ('Net pay', formatNu(t.net)),
      ],
      tables: [
        (
          heading: null,
          columns: const ['Name', 'Position', 'Days paid', 'Gross', 'Deductions', 'Net pay', 'Status'],
          numeric: const {2, 3, 4, 5},
          footer: true,
          rows: [
            for (final p in slips)
              [p.fullName, p.position ?? '', '${p.paidDaysText}/${p.daysInMonth}', formatNu(p.gross), formatNu(p.totalDeductions),
                formatBalance(p.net), p.paid ? 'Paid ${formatShortDate(p.paidOn!)}' : 'Draft'],
            ['Total', '', '', formatNu(t.gross), formatNu(t.deductions), formatNu(t.net), ''],
          ],
        ),
      ],
    );
  }
}

/// A payslip in the month's list: who, the days paid, what is earned and
/// taken off, the net, and whether it is paid.
class _PayslipRow extends StatelessWidget {
  final Payslip slip;
  final String? branch;
  final bool wide;
  final bool full;
  final VoidCallback onTap;

  const _PayslipRow({required this.slip, this.branch, required this.wide, required this.full, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final p = slip;
    final (:strong, :plain, :small) = listType(context);
    final days = '${p.paidDaysText} of ${p.daysInMonth}';
    final status = PosQuietStatus(p.paid ? 'Paid' : 'Draft', on: p.paid);
    final net = Text(formatBalance(p.net), textAlign: TextAlign.right, style: strong.copyWith(color: p.net < 0 ? brand.readable(brand.danger) : null));
    Widget money(int n) => SizedBox(width: _moneyWidth, child: Text(formatNu(n), textAlign: TextAlign.right, style: plain));
    return InkWell(
      onTap: onTap,
      hoverColor: brand.accent.withValues(alpha: brand.isLight ? 0.04 : 0.08),
      child: Padding(
        padding: wide ? PosTable.rowPadding : const EdgeInsets.fromLTRB(14, 11, 10, 11),
        child: Row(children: [
          PersonAvatar(name: p.fullName, radius: 18),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(p.fullName, maxLines: wide ? 1 : 2, overflow: TextOverflow.ellipsis, style: strong),
                const SizedBox(height: 2),
                Text([p.position ?? 'Staff', if (branch != null) branch!].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
                if (!wide) Text('$days days', style: small),
              ]),
            ),
          ),
          if (wide) ...[
            SizedBox(width: _daysWidth, child: Text(days, style: plain)),
            if (full) ...[money(p.gross), money(p.totalDeductions)],
            SizedBox(width: _moneyWidth, child: net),
            SizedBox(width: _statusWidth, child: Align(alignment: Alignment.centerRight, child: status)),
          ] else
            Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [net, const SizedBox(height: 3), status]),
          listArrow(context, wide: wide),
        ]),
      ),
    );
  }
}

/// A payslip's page: the days worked, what is paid and taken off, the net;
/// on a draft, this month's extra lines and a note; paying it, undoing a
/// payment, printing it. True once anything changed.
class PayslipDialog extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final Payslip payslip;

  const PayslipDialog({super.key, required this.scope, required this.payslip});

  @override
  ConsumerState<PayslipDialog> createState() => _PayslipDialogState();
}

class _PayslipDialogState extends ConsumerState<PayslipDialog> {
  final _form = GlobalKey<FormState>();
  late List<PayLine> _extras = widget.payslip.extras;
  late final _note = TextEditingController(text: widget.payslip.note ?? '');
  bool _dirty = false;
  bool _saving = false;

  Payslip get _p => widget.payslip;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  int get _gross => _p.earnedBasic + sumOf(_p.allowances) + sumOf([for (final e in _extras) if (e.kind == PayLineKind.earning) e]);
  int get _deductions => sumOf(_p.deductions) + sumOf([for (final e in _extras) if (e.kind == PayLineKind.deduction) e]);

  Future<bool> _saveExtras({bool quiet = false}) async {
    if (!_form.currentState!.validate()) return false;
    setState(() => _saving = true);
    final ok = await runAction(context, () => ref.read(officeRepositoryProvider).savePayslip(_p.id, _extras, note: _note.text),
        success: quiet ? null : 'Saved');
    if (!mounted) return false;
    setState(() {
      _saving = false;
      if (ok) _dirty = false;
    });
    return ok;
  }

  Future<void> _pay() async {
    if (_dirty && !await _saveExtras(quiet: true)) return;
    if (!mounted) return;
    final net = _gross - _deductions;
    final paid = await showAppDialog<bool>(
      context: context,
      builder: (_) => PayDialog(scope: widget.scope, payslips: [_p], netOverride: net),
    );
    if (paid == true && mounted) Navigator.pop(context, true);
  }

  Future<void> _unpay() async {
    final sure = await confirmAction(
      context,
      title: 'Undo this payment?',
      message: '${_p.fullName}\'s ${formatMonth(_p.month)} pay is a draft again, and its salary expense is removed (and so from the bank '
          'book).',
      confirmLabel: 'Undo payment',
      destructive: true,
    );
    if (!sure || !mounted) return;
    final ok = await runAction(context, () => ref.read(officeRepositoryProvider).unpayPayslip(_p.id), success: 'Payment undone');
    if (ok && mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final sure = await confirmAction(
      context,
      title: 'Remove this payslip?',
      message: 'Working the month out again makes it afresh.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!sure || !mounted) return;
    final ok = await runAction(context, () => ref.read(officeRepositoryProvider).deletePayslip(_p.id), success: 'Removed');
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final p = _p;
    final net = _gross - _deductions;
    void printIt() => printOfficePage(context, () => payslipHtml(widget.scope, p));
    final pay = _saving || net < 1 ? null : _pay;
    final save = _saving || !_dirty
        ? null
        : () async {
            if (await _saveExtras() && context.mounted) Navigator.pop(context, true);
          };
    Widget line(String name, int amount, {bool bold = false, Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(name, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500, color: brand.ink))),
            Text(formatBalance(amount),
                style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600, color: color ?? brand.ink, fontFeatures: const [FontFeature.tabularFigures()])),
          ]),
        );
    final days = [
      if (p.present > 0) 'Present ${p.present}',
      if (p.absent > 0) 'Absent ${p.absent}',
      if (p.halfDays > 0) 'Half days ${p.halfDays}',
      if (p.leave > 0) 'Leave ${p.leave}',
      if (p.off > 0) 'Off ${p.off}',
      if (p.unmarked > 0) 'Not marked ${p.unmarked}',
      if (p.employedDays < p.daysInMonth) 'Here ${p.employedDays} of ${p.daysInMonth} days',
    ];
    final earnings = [
      PayLine(p.paidDays == p.daysInMonth ? 'Basic pay' : 'Basic pay (${p.paidDaysText} of ${p.daysInMonth} days)', p.earnedBasic),
      ...p.allowances,
      if (p.paid) ...[for (final e in p.extras) if (e.kind == PayLineKind.earning) e],
    ];
    final takenOff = [
      ...p.deductions,
      if (p.paid) ...[for (final e in p.extras) if (e.kind == PayLineKind.deduction) e],
    ];
    return AppDialog(
      scrollable: true,
      leading: PersonAvatar(name: p.fullName, radius: 22),
      title: Text(p.fullName),
      subtitle: '${formatMonth(p.month)} · ${[p.position ?? 'Staff', if (widget.scope.manyBranches) widget.scope.branchName(p.venueId)].join(' · ')}',
      width: 600,
      busy: _saving,
      footerStart: p.paid
          ? RemoveButton(label: 'Undo payment', icon: Icons.undo_rounded, onPressed: _saving ? null : _unpay)
          : RemoveButton(onPressed: _saving ? null : _delete),
      content: Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 6, children: [
            p.paid
                ? StatusChip(label: 'Paid ${formatShortDate(p.paidOn!)} · ${p.method?.label ?? ''}', color: brand.success, icon: Icons.check_circle_rounded)
                : StatusChip(label: 'Draft', color: brand.muted, icon: Icons.edit_note_rounded),
            Text('${p.paidDaysText} of ${p.daysInMonth} days paid', style: TextStyle(color: brand.muted, fontWeight: FontWeight.w600)),
          ]),
          if (days.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(days.join(' · '), style: TextStyle(fontSize: 12.5, color: brand.muted)),
          ],
          const SizedBox(height: 14),
          Text('Paid', style: TextStyle(fontWeight: FontWeight.w800, color: ink.heading)),
          for (final l in earnings) line(l.name, l.amount),
          if (takenOff.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('Taken off', style: TextStyle(fontWeight: FontWeight.w800, color: ink.heading)),
            for (final l in takenOff) line(l.name, l.amount, color: brand.readable(brand.danger)),
          ],
          if (!p.paid) ...[
            const FieldLabel('This month only'),
            PayLinesEditor(
              lines: _extras,
              withKind: true,
              suggestions: const ['Bonus', 'Overtime', 'Salary advance'],
              addLabel: 'Add a line',
              onChanged: (l) => setState(() {
                _extras = l;
                _dirty = true;
              }),
            ),
          ],
          const Divider(height: 24),
          line('Gross pay', _gross),
          line('Deductions', _deductions),
          line('Net pay', net, bold: true, color: net < 0 ? brand.danger : null),
          const SizedBox(height: 10),
          if (p.paid)
            Text([if (p.reference != null) 'Reference ${p.reference}', if (p.note != null) p.note!].join(' · '),
                style: TextStyle(color: brand.muted))
          else
            TextFormField(
              controller: _note,
              maxLength: 300,
              onChanged: (_) => _dirty = true,
              decoration: const InputDecoration(labelText: 'Note on the payslip'),
            ),
        ]),
      ),
      actions: [
        WithShortcut(
          keys: OfficeKeys.print,
          label: 'Print',
          onPressed: printIt,
          child: OutlinedButton.icon(onPressed: printIt, icon: const Icon(Icons.print_outlined, size: 18), label: ShortcutLabel('Print', OfficeKeys.print.label)),
        ),
        if (!p.paid) ...[
          WithShortcut(
            keys: OfficeKeys.save,
            label: 'Save',
            onPressed: save,
            child: TextButton(onPressed: save, child: ShortcutLabel('Save', OfficeKeys.save.label)),
          ),
          WithShortcut(
            keys: OfficeKeys.pay,
            label: 'Pay',
            onPressed: pay,
            child: FilledButton.icon(onPressed: pay, icon: const Icon(Icons.payments_outlined, size: 18), label: ShortcutLabel('Pay', OfficeKeys.pay.label)),
          ),
        ] else
          FilledButton(onPressed: () => Navigator.pop(context, false), child: const ShortcutLabel('Close', WindowKeys.close)),
      ],
    );
  }
}

/// A payslip on an A4 page, to print and hand over.
String payslipHtml(OfficeScope scope, Payslip p) => officePrintHtml(
      organisation: scope.organisationName,
      title: 'Payslip',
      subtitle: formatMonth(p.month),
      details: [
        ('Name', p.fullName),
        ('Position', p.position ?? 'Staff'),
        ('Branch', scope.branchName(p.venueId)),
        ('Days paid', '${p.paidDaysText} of ${p.daysInMonth}'),
        ('Present', '${p.present}'),
        ('Absent', '${p.absent}'),
        ('Half days', '${p.halfDays}'),
        ('Leave', '${p.leave}'),
        if (p.paid) ('Paid on', formatDate(p.paidOn!)),
        if (p.paid) ('Paid by', [p.method?.label ?? '', if (p.reference != null) p.reference!].join(' · ')),
      ],
      tables: [
        (
          heading: 'Paid',
          columns: const ['', 'Amount'],
          numeric: const {1},
          footer: true,
          rows: [
            for (final l in p.earnings) [l.name, formatNu(l.amount)],
            ['Gross pay', formatNu(p.gross)],
          ],
        ),
        (
          heading: 'Taken off',
          columns: const ['', 'Amount'],
          numeric: const {1},
          footer: true,
          rows: [
            for (final l in p.takenOff) [l.name, formatNu(l.amount)],
            ['Deductions', formatNu(p.totalDeductions)],
          ],
        ),
        (
          heading: null,
          columns: const ['', ''],
          numeric: const {1},
          footer: true,
          rows: [
            ['Net pay', formatBalance(p.net)],
          ],
        ),
      ],
      note: p.paid ? p.note : 'Draft: not paid yet.${p.note == null ? '' : ' ${p.note}'}',
    );

/// Pays [payslips]: the day, how (cash, bank transfer), the account
/// it left for bank, the reference. True once paid.
class PayDialog extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final List<Payslip> payslips;

  /// One payslip's net as just changed (before its saved copy reloads).
  final int? netOverride;

  const PayDialog({super.key, required this.scope, required this.payslips, this.netOverride});

  @override
  ConsumerState<PayDialog> createState() => _PayDialogState();
}

class _PayDialogState extends ConsumerState<PayDialog> {
  DateTime _on = BhutanTime.today();
  PaymentMethod _method = PaymentMethod.bank;
  String? _account;
  final _ref = TextEditingController();
  bool _saving = false;

  bool get _bankBook => widget.scope.can(OfficePermission.bank);

  @override
  void dispose() {
    _ref.dispose();
    super.dispose();
  }

  Future<void> _pay() async {
    setState(() => _saving = true);
    var count = 0;
    final ok = await runAction(context, () async {
      count = await ref.read(officeRepositoryProvider).payPayslips(
            widget.scope.venueId,
            [for (final p in widget.payslips) p.id],
            paidOn: _on,
            method: _method,
            reference: _ref.text,
            bankAccountId: _method == PaymentMethod.bank ? _account : null,
          );
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) return;
    if (count == 0) {
      showFeedback(context, 'No payslip was left to pay');
    } else {
      final slips = widget.payslips;
      final who = count == 1 && slips.length == 1 ? slips.first.fullName : '$count ${count == 1 ? 'person' : 'people'}';
      // Someone else may have paid some of them meanwhile: then the sum isn't what was paid now.
      final sum = count == slips.length ? '${formatNu(widget.netOverride ?? slips.fold<int>(0, (s, p) => s + p.net))} to $who' : 'To $who';
      showSuccessMoment(context,
          title: count == 1 ? 'Salary paid' : 'Salaries paid', message: '$sum for ${formatMonth(slips.first.month)}. It is in Expenses.');
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final today = BhutanTime.today();
    final total = widget.netOverride ?? widget.payslips.fold<int>(0, (s, p) => s + p.net);
    final byBank = _method == PaymentMethod.bank;
    final accounts = _bankBook && byBank
        ? [for (final a in ref.watch(bankBalancesProvider(widget.scope.venueId)).valueOrNull?.open ?? const <BankAccountSummary>[]) a.account]
        : const <BankAccount>[];
    return AppDialog(
      scrollable: true,
      icon: Icons.payments_outlined,
      title: Text(widget.payslips.length == 1 ? 'Pay ${widget.payslips.first.fullName}' : 'Pay ${widget.payslips.length} payslips'),
      subtitle: '${formatNu(total)} for ${formatMonth(widget.payslips.first.month)}. Each goes into Expenses as a salary, '
          'and what it withholds (PF, TDS, GIS...) as a second line, to pay over.',
      width: 520,
      busy: _saving,
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        OfficeDateField(
          label: 'Paid on',
          value: _on,
          required: true,
          firstDate: DateTime(today.year - 1),
          lastDate: today,
          onChanged: (d) => setState(() => _on = d ?? _on),
        ),
        const FieldLabel('Paid with'),
        MethodChips(value: _method, onChanged: (m) => setState(() => _method = m)),
        if (accounts.isNotEmpty) ...[
          const SizedBox(height: 14),
          DropdownButtonFormField<String?>(
            initialValue: _account,
            decoration: const InputDecoration(labelText: 'From the account'),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('The one marked for it')),
              for (final a in accounts) DropdownMenuItem<String?>(value: a.id, child: Text('${a.title} · ${a.accountName}')),
            ],
            onChanged: (v) => setState(() => _account = v),
          ),
        ],
        const SizedBox(height: 12),
        TextFormField(
          controller: _ref,
          maxLength: 60,
          decoration: InputDecoration(labelText: byBank ? 'Journal number' : 'Reference', hintText: 'Salary for ${formatMonth(widget.payslips.first.month)}'),
        ),
        if (widget.payslips.length > 1)
          Text([for (final p in widget.payslips) '${p.fullName} ${formatNu(p.net)}'].join(' · '), style: TextStyle(fontSize: 12.5, color: brand.muted)),
      ]),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton('Pay ${formatNu(total)}', onPressed: _saving ? null : _pay),
      ],
    );
  }
}
