import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/books.dart';
import '../data/office_models.dart';
import '../data/office_repository.dart';
import '../data/reconciliation.dart';
import '../data/reconciliation_reports.dart';
import '../office_permissions.dart';
import '../office_routes.dart';
import '../shell/office_navigation.dart';
import '../widgets/office_form.dart';
import '../widgets/office_widgets.dart';

part 'bank_details.dart';
part 'reconcile_details.dart';
part 'reconcile_screen.dart';

void _refreshBank(WidgetRef ref, String venueId) {
  refreshBooks(ref);
  ref.invalidate(unfiledLinesProvider(venueId));
}

/// The bank book: every account of the organisation (BoB, BNB, T Bank...),
/// what each holds and its month, and the way into each one's book. mBoB
/// and bank money files itself into the account marked for it.
class BankScreen extends StatelessWidget {
  final String venueId;

  const BankScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context) => OfficePage(
        venueId: venueId,
        title: 'Bank book',
        permissions: const [OfficePermission.bank],
        builder: (context, scope) => _Bank(scope: scope),
      );
}

class _Bank extends ConsumerWidget {
  final OfficeScope scope;

  const _Bank({required this.scope});

  Future<void> _edit(BuildContext context, WidgetRef ref, [BankAccount? account]) async {
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (_) => BankAccountDialog(venueId: scope.venueId, organisationName: scope.organisationName, account: account),
    );
    if (saved == true) _refreshBank(ref, scope.venueId);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = scope.venueId;
    return AppPage(
      title: 'Bank book',
      body: AsyncValueView<BankBalances>(
        value: ref.watch(bankBalancesProvider(id)),
        onRetry: () => ref.invalidate(bankBalancesProvider(id)),
        data: (balances) {
          final open = balances.open;
          final monthIn = open.fold(0, (s, a) => s + a.monthIn);
          final monthOut = open.fold(0, (s, a) => s + a.monthOut);
          // Each card is the summary; a tap shows all that's behind it.
          void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);
          void openBook(BankAccount a) => context.go(OfficeRoutes.bankBookFor(id, a.id));
          final page = RefreshIndicator(
            onRefresh: () => ref.refresh(bankBalancesProvider(id).future),
            child: ListView(
              padding: pagePadding(context, top: 16, bottom: 40),
              children: [
                PageActions(
                  text: "${scope.organisationName}'s bank accounts, what each holds, and every deposit and withdrawal.",
                  children: [
                    if (ShortcutHint.shows(context)) const ShortcutsButton(),
                    FilledButton.icon(
                      onPressed: () => _edit(context, ref),
                      style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: ShortcutLabel('Add bank account', OfficeKeys.add.label),
                    ),
                  ],
                ),
                if (balances.unfiled > 0) ...[
                  _UnfiledNotice(count: balances.unfiled, scope: scope, accounts: [for (final a in open) a.account]),
                  const SizedBox(height: 16),
                ],
                if (balances.accounts.isEmpty)
                  EmptyState(
                    icon: Icons.account_balance_outlined,
                    art: Art3D.classicalBuilding,
                    title: 'No bank accounts yet',
                    message: 'Add your Bank of Bhutan, BNB or T Bank account with its balance today. Bank transfers '
                        'and expenses paid by bank then go into its book by themselves.',
                    actionLabel: 'Add bank account',
                    onAction: () => _edit(context, ref),
                  )
                else ...[
                  LayoutBuilder(builder: (context, c) {
                    final figures = [
                    PosStat(
                      icon: Icons.account_balance_outlined,
                      value: formatBalance(balances.total),
                      count: balances.total,
                      format: (v) => formatBalance(v.round()),
                      label: 'In the bank',
                      note: '${open.length} open ${open.length == 1 ? 'account' : 'accounts'}',
                      onTap: () => details(_InTheBankDetails(balances: balances, onOpen: openBook)),
                    ),
                    PosStat(
                      icon: Icons.south_west_rounded,
                      value: formatNu(monthIn),
                      count: monthIn,
                      format: (v) => formatNu(v.round()),
                      label: 'Money in',
                      note: formatMonth(BhutanTime.today()),
                      onTap: () => details(_BankMonthDetails(incoming: true, balances: balances, onOpen: openBook)),
                    ),
                    PosStat(
                      icon: Icons.north_east_rounded,
                      value: formatNu(monthOut),
                      count: monthOut,
                      format: (v) => formatNu(v.round()),
                      label: 'Money out',
                      note: formatMonth(BhutanTime.today()),
                      onTap: () => details(_BankMonthDetails(incoming: false, balances: balances, onOpen: openBook)),
                    ),
                  ];
                    if (c.maxWidth >= 760) return ConsoleCells(columns: 3, spacing: 12, children: figures);
                    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      figures.first,
                      const SizedBox(height: 12),
                      ConsoleCells(columns: 2, spacing: 12, children: figures.sublist(1)),
                    ]);
                  }),
                  const SizedBox(height: 20),
                  PosTable<BankAccountSummary>(
                    noun: 'account',
                    rows: [...open, for (final a in balances.accounts) if (!a.account.isActive) a],
                    band: (a) => a.account.isActive ? 'Open' : 'Closed',
                    // What they hold together is the first figure.
                    bandTotal: (_) => '',
                    columns: const [
                      PosColumn('Account'),
                      PosColumn('Status', width: _statusWidth),
                      PosColumn('Month in', width: _moneyWidth, right: true, fullOnly: true),
                      PosColumn('Month out', width: _moneyWidth, right: true, fullOnly: true),
                      PosColumn('Balance', width: _balanceWidth, right: true),
                      PosColumn('', width: _editWidth),
                    ],
                    row: (a, wide, full) => _AccountRow(
                      summary: a,
                      wide: wide,
                      full: full,
                      onOpen: () => openBook(a.account),
                      onEdit: () => _edit(context, ref, a.account),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const FormHint('Bank transfers go into the account marked for them (or your only account), and expenses paid by bank '
                      'come out the same way. Move any line to another account from its book.'),
                ],
              ],
            ),
          );
          return PageShortcuts(
            title: 'Bank book',
            shortcuts: [PageShortcut(OfficeKeys.add, 'Add bank account', () => _edit(context, ref))],
            guides: [
              (
                title: "In an account's book",
                keys: [
                  (OfficeKeys.find.label, 'Find a line'),
                  (OfficeKeys.add.label, 'Add entry'),
                  (OfficeKeys.change.label, 'Change the account'),
                  (OfficeKeys.print.label, 'Print'),
                ],
              ),
              officeWindowGuide('With a form open', remove: 'Remove what it changes'),
            ],
            child: page,
          );
        },
      ),
    );
  }
}

/// The widths of the columns at a computer, of the accounts and of a book.
const _statusWidth = 160.0;
const _dateWidth = 96.0;
const _moneyWidth = 126.0;
const _balanceWidth = 140.0;
const _editWidth = 46.0;

/// A bank account: its bank, name and number, what it takes by itself, this
/// month's money in and out, and what it holds.
class _AccountRow extends StatelessWidget {
  final BankAccountSummary summary;
  final bool wide;

  /// Room for the month's money in columns of their own.
  final bool full;
  final VoidCallback onOpen;
  final VoidCallback onEdit;

  const _AccountRow({required this.summary, required this.wide, required this.full, required this.onOpen, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final a = summary.account;
    final on = a.isActive;
    const figures = [FontFeature.tabularFigures()];
    final small = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: brand.muted, fontFeatures: figures);
    final strong = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: on ? ink.heading : brand.muted, fontFeatures: figures);
    final plain = strong.copyWith(fontWeight: FontWeight.w500, color: on ? ink.body : brand.muted);
    final about = ['${a.accountName} · ${a.masked}', if (summary.lastOn != null) 'last ${formatShortDate(summary.lastOn!)}'].join(' · ');
    final month = 'In ${formatNu(summary.monthIn)} · out ${formatNu(summary.monthOut)} this month';
    final badge = Opacity(opacity: on ? 1 : 0.55, child: BankBadge(account: a, size: 36));
    final status = !on
        ? const PosQuietStatus('Closed', on: false)
        : a.receivesTransfers
            ? StatusChip(label: 'Takes transfers', color: brand.accent, icon: Icons.swap_horiz_rounded)
            : const PosQuietStatus('Open');
    final balance = Text(formatBalance(summary.balance),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.right,
        style: summary.balance < 0 ? strong.copyWith(color: brand.readable(brand.danger)) : strong);
    final edit = IconButton(
        tooltip: 'Change the account',
        visualDensity: VisualDensity.compact,
        onPressed: onEdit,
        icon: Icon(Icons.edit_outlined, size: 18, color: brand.muted));
    final open = Icon(Icons.chevron_right_rounded, size: 20, color: brand.muted);
    final name = Text(a.bankLabel, maxLines: wide ? 1 : 2, overflow: TextOverflow.ellipsis, style: strong);
    return InkWell(
      onTap: onOpen,
      hoverColor: brand.accent.withValues(alpha: brand.isLight ? 0.04 : 0.08),
      child: wide
          ? Padding(
              padding: PosTable.rowPadding,
              child: Row(children: [
                badge,
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      name,
                      const SizedBox(height: 2),
                      Text(about, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
                      if (!full) Text(month, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
                    ]),
                  ),
                ),
                SizedBox(width: _statusWidth, child: Align(alignment: Alignment.centerLeft, child: status)),
                if (full) ...[
                  SizedBox(width: _moneyWidth, child: Text(formatNu(summary.monthIn), textAlign: TextAlign.right, style: plain)),
                  SizedBox(width: _moneyWidth, child: Text(formatNu(summary.monthOut), textAlign: TextAlign.right, style: plain)),
                ],
                SizedBox(width: _balanceWidth, child: balance),
                SizedBox(width: _editWidth, child: Align(alignment: Alignment.centerRight, child: edit)),
                SizedBox(width: PosTable.openWidth, child: Align(alignment: Alignment.centerRight, child: open)),
              ]),
            )
          : Padding(
              padding: const EdgeInsets.fromLTRB(14, 11, 8, 11),
              child: Row(children: [
                badge,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: name), const SizedBox(width: 12), balance]),
                    const SizedBox(height: 3),
                    Text(about, maxLines: 2, overflow: TextOverflow.ellipsis, style: small),
                    Text(month, maxLines: 2, overflow: TextOverflow.ellipsis, style: small),
                    Row(children: [Expanded(child: Align(alignment: Alignment.centerLeft, child: status)), edit]),
                  ]),
                ),
                const SizedBox(width: 2),
                open,
              ]),
            ),
    );
  }
}

/// Bank lines from before any account was marked for them.
class _UnfiledNotice extends ConsumerWidget {
  final int count;
  final OfficeScope scope;
  final List<BankAccount> accounts;

  const _UnfiledNotice({required this.count, required this.scope, required this.accounts});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
          child: Icon(Icons.move_to_inbox_outlined, size: 18, color: brand.readable(brand.warning)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            count == 1
                ? '1 bank payment or expense is in no bank book yet.'
                : '$count bank payments and expenses are in no bank book yet.',
            style: TextStyle(color: brand.ink, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: 8),
        ButtonShortcut(
          'F',
          label: 'File them',
          child: OutlinedButton(
            onPressed: accounts.isEmpty
                ? null
                : () async {
                    final done = await showAppDialog<bool>(
                        context: context, builder: (_) => _FileLinesDialog(venueId: scope.venueId, accounts: accounts));
                    if (done == true) _refreshBank(ref, scope.venueId);
                  },
            child: ShortcutLabel('File them', 'F'),
          ),
        ),
      ]),
    );
  }
}

class _FileLinesDialog extends ConsumerStatefulWidget {
  final String venueId;
  final List<BankAccount> accounts;

  const _FileLinesDialog({required this.venueId, required this.accounts});

  @override
  ConsumerState<_FileLinesDialog> createState() => _FileLinesDialogState();
}

class _FileLinesDialogState extends ConsumerState<_FileLinesDialog> {
  final _chosen = <String, String>{};
  bool _saving = false;

  String? _guess(BankLine l) {
    final bob = widget.accounts.where((a) => a.bank == BhutanBank.bob).toList();
    if (l.method == 'mbob' && bob.length == 1) return bob.first.id;
    return widget.accounts.length == 1 ? widget.accounts.first.id : null;
  }

  Future<void> _file(List<BankLine> lines) async {
    final todo = [
      for (final l in lines)
        if ((_chosen[l.id] ?? _guess(l)) != null) (line: l, account: (_chosen[l.id] ?? _guess(l))!),
    ];
    if (todo.isEmpty) {
      showFeedback(context, 'Choose an account for at least one line.', problem: true);
      return;
    }
    setState(() => _saving = true);
    final ok = await runAction(context, () async {
      for (final t in todo) {
        await ref.read(officeRepositoryProvider).moveBankLine(widget.venueId, t.line, t.account);
      }
    }, success: todo.length == 1 ? '1 line filed' : '${todo.length} lines filed');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final lines = ref.watch(unfiledLinesProvider(widget.venueId));
    final save = _saving || !lines.hasValue ? null : () => _file(lines.value!);
    final window = AppDialog(
      scrollable: true,
      icon: Icons.move_to_inbox_outlined,
      title: const Text('File into a bank book'),
      subtitle: 'Which account each one went through.',
      width: 640,
      busy: _saving,
      content: AsyncValueView<List<BankLine>>(
        value: lines,
        onRetry: () => ref.invalidate(unfiledLinesProvider(widget.venueId)),
        data: (rows) => rows.isEmpty
            ? const Padding(padding: EdgeInsets.all(12), child: Text('Everything is filed.'))
            // What is chosen on another page is kept.
            : PagedList(items: rows.indexed.toList(), builder: (context, page) => Column(mainAxisSize: MainAxisSize.min, children: [
                for (final (i, l) in page)
                  SerialRow(serial: i + 1, child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(l.details, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text(
                              [formatDate(l.onDay), 'Bank transfer', if (l.reference.isNotEmpty) l.reference]
                                  .join(' · '),
                              style: TextStyle(fontSize: 12, color: brand.muted)),
                        ]),
                      ),
                      const SizedBox(width: 10),
                      Text(l.moneyIn > 0 ? '+ ${formatNu(l.moneyIn)}' : '- ${formatNu(l.moneyOut)}',
                          style: TextStyle(fontWeight: FontWeight.w700, color: l.moneyIn > 0 ? brand.success : brand.danger)),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 170,
                        child: DropdownButtonFormField<String>(
                          key: ValueKey(l.id),
                          initialValue: _chosen[l.id] ?? _guess(l),
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Into', isDense: true),
                          items: [for (final a in widget.accounts) DropdownMenuItem(value: a.id, child: Text(a.title))],
                          onChanged: (v) => setState(() => _chosen[l.id] = v!),
                        ),
                      ),
                    ]),
                  )),
              ])),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        FilledButton(onPressed: save, child: ShortcutLabel('File them', OfficeKeys.save.label)),
      ],
    );
    return PageShortcuts(shortcuts: [PageShortcut(OfficeKeys.save, 'File them', save)], child: window);
  }
}

/// A new bank account ([account] null) or changes to one: the bank, the
/// name and number, the balance on a day, and which money it takes by
/// itself. True once saved or removed.
class BankAccountDialog extends ConsumerStatefulWidget {
  final String venueId;
  final String organisationName;
  final BankAccount? account;

  const BankAccountDialog({super.key, required this.venueId, required this.organisationName, this.account});

  @override
  ConsumerState<BankAccountDialog> createState() => _BankAccountDialogState();
}

class _BankAccountDialogState extends ConsumerState<BankAccountDialog> {
  final _form = GlobalKey<FormState>();
  late final BankAccount? _old = widget.account;
  late BhutanBank _bank = _old?.bank ?? BhutanBank.bob;
  late final _bankName = TextEditingController(text: _old?.bankName ?? '');
  late final _name = TextEditingController(text: _old?.accountName ?? widget.organisationName);
  late final _number = TextEditingController(text: _old?.accountNumber ?? '');
  late final _branch = TextEditingController(text: _old?.branch ?? '');
  late final _opening = TextEditingController(text: _old == null ? '' : '${_old.openingBalance}');
  late final _note = TextEditingController(text: _old?.note ?? '');
  late DateTime _openingOn = _old?.openingOn ?? BhutanTime.today();
  late bool _transfers = _old?.receivesTransfers ?? false;
  late bool _active = _old?.isActive ?? true;
  bool _saving = false;

  bool get _editing => _old != null;

  @override
  void dispose() {
    for (final c in [_bankName, _name, _number, _branch, _opening, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => ref.read(officeRepositoryProvider).saveBankAccount(
            widget.venueId,
            BankAccount.details(
              bank: _bank,
              bankName: _bankName.text,
              accountName: _name.text,
              accountNumber: _number.text,
              branch: _branch.text,
              openingBalance: amountOf(_opening),
              openingOn: _openingOn,
              receivesTransfers: _transfers,
              isActive: _active,
              note: _note.text,
            ),
            accountId: _old?.id,
          ),
      success: _editing ? 'Saved' : 'Bank account added',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final sure = await confirmAction(
      context,
      title: 'Remove ${_old!.title}?',
      message: 'Only an account nothing has gone through can be removed. One with lines is turned off instead.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!sure || !mounted) return;
    final ok = await runAction(context, () => ref.read(officeRepositoryProvider).deleteBankAccount(_old.id), success: 'Removed');
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final today = BhutanTime.today();
    Widget toggle(String title, String subtitle, bool value, ValueChanged<bool>? onChanged) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: value,
          onChanged: onChanged,
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle),
        );
    final save = _saving ? null : _save;
    final window = AppDialog(
      scrollable: true,
      icon: Icons.account_balance_outlined,
      title: Text(_editing ? _old!.title : 'New bank account'),
      subtitle: _editing ? 'Its details, its balance on a day, and what it takes.' : 'One of the organisation\'s bank accounts.',
      width: 560,
      busy: _saving,
      footerStart: _editing
          ? RemoveButton(onPressed: _saving ? null : _delete)
          : null,
      content: Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const FieldLabel('Bank *'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final b in BhutanBank.values)
              ChoiceChip(
                label: Row(mainAxisSize: MainAxisSize.min, children: [
                  BankLogo(b),
                  const SizedBox(width: 8),
                  Flexible(child: Text(b.label, overflow: TextOverflow.ellipsis)),
                ]),
                selected: _bank == b,
                onSelected: (_) => setState(() => _bank = b),
              ),
          ]),
          if (_bank == BhutanBank.other) ...[
            const SizedBox(height: 12),
            TextFormField(
              controller: _bankName,
              maxLength: 60,
              decoration: const InputDecoration(labelText: "Bank's name *"),
              validator: (v) => (v ?? '').trim().length < 2 ? "Give the bank's name" : null,
            ),
          ],
          const SizedBox(height: 12),
          TextFormField(
            controller: _name,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Account in the name of *'),
            validator: (v) => (v ?? '').trim().length < 2 ? 'Give the name the account is in' : null,
          ),
          TextFormField(
            controller: _number,
            maxLength: 34,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Account number *'),
            validator: (v) => RegExp(r'^[0-9A-Za-z-]{4,30}$').hasMatch((v ?? '').replaceAll(RegExp(r'\s'), ''))
                ? null
                : 'Give the account number (4 to 30 digits)',
          ),
          TextFormField(
            controller: _branch,
            maxLength: 60,
            decoration: const InputDecoration(labelText: "Bank's branch", hintText: 'Thimphu main branch'),
          ),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: AmountField(controller: _opening, label: 'Balance', required: false, hint: '0')),
            const SizedBox(width: 12),
            Expanded(
              child: OfficeDateField(
                label: 'At the start of',
                value: _openingOn,
                required: true,
                firstDate: DateTime(today.year - 5),
                lastDate: today,
                onChanged: (d) => setState(() => _openingOn = d ?? _openingOn),
              ),
            ),
          ]),
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: FormHint('The balance as the bank shows it on that day. The book counts from there.'),
          ),
          const SizedBox(height: 8),
          toggle('Takes bank transfers', 'Bank transfers and online payments come in here', _transfers,
              _active ? (v) => setState(() => _transfers = v) : null),
          if (_editing)
            toggle('Open', 'A closed account keeps its book but takes nothing new', _active, (v) => setState(() {
                  _active = v;
                  if (!v) _transfers = false;
                })),
          TextFormField(controller: _note, maxLength: 300, decoration: const InputDecoration(labelText: 'Note')),
        ]),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        FilledButton(onPressed: save, child: ShortcutLabel(_editing ? 'Save' : 'Add', OfficeKeys.save.label)),
      ],
    );
    return PageShortcuts(shortcuts: [PageShortcut(OfficeKeys.save, _editing ? 'Save' : 'Add', save)], child: window);
  }
}

/// One account's book: the balance brought forward, every line (payments
/// in, expenses out, the owner's entries) with the balance after it, and
/// the balance at the end; a month at a time or any days. Excel and print.
class BankBookScreen extends StatefulWidget {
  final String venueId;
  final String accountId;

  const BankBookScreen({super.key, required this.venueId, required this.accountId});

  @override
  State<BankBookScreen> createState() => _BankBookScreenState();
}

class _BankBookScreenState extends State<BankBookScreen> {
  late DateTime _from = monthOf(BhutanTime.today());
  late DateTime _to = BhutanTime.today();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  /// Only money in (true) or out (false); null for every line.
  bool? _incoming;

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  bool get _isMonth => _from.day == 1 && (_to == monthEnd(_from) || (_to == BhutanTime.today() && monthOf(_to) == _from));

  void _setMonth(DateTime month) {
    final today = BhutanTime.today();
    final end = monthEnd(month);
    setState(() {
      _from = monthOf(month);
      _to = end.isAfter(today) ? today : end;
    });
  }

  @override
  Widget build(BuildContext context) => OfficePage(
        venueId: widget.venueId,
        title: 'Bank book',
        permissions: const [OfficePermission.bank],
        builder: (context, scope) => Consumer(builder: (context, ref, _) {
          return AsyncValueView<BankBalances>(
            value: ref.watch(bankBalancesProvider(widget.venueId)),
            onRetry: () => ref.invalidate(bankBalancesProvider(widget.venueId)),
            data: (balances) {
              final summary = balances.accounts.where((a) => a.account.id == widget.accountId).firstOrNull;
              if (summary == null) {
                return AppPage(
                  title: 'Bank book',
                  body: EmptyState(
                    icon: Icons.account_balance_outlined,
                    title: 'This account isn\'t there any more',
                    actionLabel: 'All accounts',
                    onAction: () => context.go(OfficeRoutes.bankFor(widget.venueId)),
                  ),
                );
              }
              return _book(context, ref, scope, summary.account, [for (final a in balances.open) a.account]);
            },
          );
        }),
      );

  Widget _book(BuildContext context, WidgetRef ref, OfficeScope scope, BankAccount account, List<BankAccount> open) {
    final brand = context.brand;
    final today = BhutanTime.today();
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final query = (accountId: account.id, from: _from, to: _to);
    final period = _isMonth ? formatMonth(_from) : '${formatDate(_from)} to ${formatDate(_to)}';
    // Each card is the summary; a tap shows all that's behind it.
    void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);

    Future<void> entry([BankLine? line]) async {
      final saved = await showAppDialog<bool>(
        context: context,
        builder: (_) => _EntryDialog(
            account: account, others: [for (final a in open) if (a.id != account.id) a], line: line, branches: scope.branches),
      );
      if (saved == true) _refreshBank(ref, widget.venueId);
    }

    Future<void> change() async {
      final saved = await showAppDialog<bool>(
        context: context,
        builder: (_) => BankAccountDialog(venueId: widget.venueId, organisationName: scope.organisationName, account: account),
      );
      if (saved == true) _refreshBank(ref, widget.venueId);
    }

    Future<void> open_(BankLine line) async {
      if (!line.canMove) return entry(line);
      final moved = await showAppDialog<bool>(
        context: context,
        builder: (_) => _MoveDialog(venueId: widget.venueId, line: line, from: account, accounts: [for (final a in open) if (a.id != account.id) a]),
      );
      if (moved == true) _refreshBank(ref, widget.venueId);
    }

    return AppPage(
      title: account.title,
      body: AsyncValueView<BankBook>(
        value: ref.watch(bankBookProvider(query)),
        onRetry: () => ref.invalidate(bankBookProvider(query)),
        data: (book) {
          final rows = book.balanced;
          final q = _search.text.trim().toLowerCase();
          final shown = [
            for (final r in rows)
              if ((_incoming == null || r.line.moneyIn > 0 == _incoming) &&
                  (q.isEmpty || '${r.line.details} ${r.line.reference} ${r.line.branch ?? ''}'.toLowerCase().contains(q)))
                r,
          ];
          // Where each month ended, whatever the tab and search leave out.
          final ended = {for (final r in rows) monthOf(r.line.onDay): r.balance};
          void printBook() => printOfficePage(context, () => _bookPrint(scope, account, book, period, _from));
          final page = RefreshIndicator(
            onRefresh: () => ref.refresh(bankBookProvider(query).future),
            child: ListView(
              padding: pagePadding(context, top: 16, bottom: 40),
              children: [
                PageActions(
                  text: '${account.bankLabel} · ${account.accountName} · A/c ${account.accountNumber}',
                  children: [
                    if (wide) ...[
                      OutlinedButton.icon(
                        onPressed: change,
                        style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: ShortcutLabel('Account', OfficeKeys.change.label),
                      ),
                      OutlinedButton.icon(
                        onPressed: printBook,
                        style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                        icon: const Icon(Icons.print_outlined, size: 18),
                        label: ShortcutLabel('Print', OfficeKeys.print.label),
                      ),
                    ] else ...[
                      IconButton(tooltip: 'Change the account', onPressed: change, icon: const Icon(Icons.edit_outlined)),
                      IconButton(
                          tooltip: 'Print',
                          onPressed: printBook,
                          icon: const Icon(Icons.print_outlined)),
                    ],
                    ExportButton(
                      compact: MediaQuery.sizeOf(context).width < officeExportNamed,
                      fileName: '${account.bankShort} ${account.accountNumber} bank book ${isoDay(_from)} to ${isoDay(_to)}',
                      load: () async => _bookSheet(account, book, _from, _to),
                    ),
                    if (account.isActive && wide)
                      FilledButton.icon(
                        onPressed: entry,
                        style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: ShortcutLabel('Add entry', OfficeKeys.add.label),
                      )
                    else if (account.isActive)
                      IconButton.filled(tooltip: 'Add entry', onPressed: entry, icon: const Icon(Icons.add_rounded)),
                  ],
                ),
                Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  MonthStepper(month: _from, onChanged: _setMonth, first: account.openingOn),
                  TextButton.icon(
                    onPressed: () async {
                      final range = await showDateRangePicker(
                        context: context,
                        firstDate: account.openingOn,
                        lastDate: today,
                        initialDateRange: DateTimeRange(start: _from.isBefore(account.openingOn) ? account.openingOn : _from, end: _to),
                      );
                      if (range == null) return;
                      setState(() {
                        _from = BhutanTime.dateOnly(range.start);
                        _to = BhutanTime.dateOnly(range.end);
                      });
                    },
                    icon: const Icon(Icons.date_range_outlined, size: 18),
                    label: Text(_isMonth ? 'Choose days' : period),
                  ),
                ]),
                const SizedBox(height: 8),
                ConsoleCells(columns: MediaQuery.sizeOf(context).width >= 1000 ? 4 : 2, spacing: 12, children: [
                  PosStat(
                      icon: Icons.history_rounded, value: formatBalance(book.opening), label: 'Opening',
                      note: 'From before ${formatShortDate(_from.isBefore(account.openingOn) ? account.openingOn : _from)}',
                      onTap: () => details(_BookBalanceDetails(
                          title: 'Brought forward', icon: Icons.history_rounded, color: brand.muted, account: account, book: book,
                          from: _from, to: _to, period: period))),
                  PosStat(
                      icon: Icons.south_west_rounded, value: formatNu(book.moneyIn), label: 'Money in',
                      note: detailCount(rows.where((r) => r.line.moneyIn > 0).length, 'line'),
                      onTap: () => details(_BookFlowDetails(
                          incoming: true, account: account, book: book, from: _from, to: _to, period: period, scope: scope, onOpen: open_))),
                  PosStat(
                      icon: Icons.north_east_rounded, value: formatNu(book.moneyOut), label: 'Money out',
                      note: detailCount(rows.where((r) => r.line.moneyOut > 0).length, 'line'),
                      onTap: () => details(_BookFlowDetails(
                          incoming: false, account: account, book: book, from: _from, to: _to, period: period, scope: scope, onOpen: open_))),
                  PosStat(
                      icon: Icons.account_balance_outlined, value: formatBalance(book.closing), label: 'Balance',
                      note: 'On ${formatDate(_to)}',
                      onTap: () => details(_BookBalanceDetails(
                          title: 'Balance', icon: Icons.account_balance_outlined, color: brand.accent, account: account, book: book,
                          from: _from, to: _to, period: period))),
                ]),
                const SizedBox(height: 20),
                if (rows.isEmpty)
                  EmptyNote(
                    icon: Icons.receipt_long_outlined,
                    message: 'Nothing went through this account in $period.',
                    actionLabel: account.isActive ? 'Add entry' : null,
                    onAction: account.isActive ? entry : null,
                  )
                else ...[
                  PosFinder(
                    search: _search,
                    hint: 'Particulars, receipt or JRN',
                    focus: _searchFocus,
                    shortcut: OfficeKeys.find.label,
                    trailing: [if (ShortcutHint.shows(context)) const ShortcutsButton()],
                    onSearch: () => setState(() {}),
                    tabs: [
                      for (final (incoming, label) in const [(null, 'All'), (true, 'Money in'), (false, 'Money out')])
                        PosCategoryTab(
                          label: label,
                          count: incoming == null ? rows.length : rows.where((r) => r.line.moneyIn > 0 == incoming).length,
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
                    EmptyNote(icon: Icons.receipt_long_outlined, message: 'No money ${_incoming! ? 'in' : 'out'} in $period.')
                  else
                    PosTable<BalancedLine>(
                      // A fresh list, from its first lines, for other days, another tab or search.
                      key: ValueKey('$_from-$_to-$_incoming-$q'),
                      noun: 'line',
                      rows: shown,
                      band: (r) => formatMonth(r.line.onDay),
                      bandTotal: (list) => 'Ends at ${formatBalance(ended[monthOf(list.first.line.onDay)]!)}',
                      columns: [
                        PosColumn('Date', width: _dateWidth, sortBy: (r) => r.line.onDay),
                        const PosColumn('Particulars'),
                        const PosColumn('In', width: _moneyWidth, right: true),
                        const PosColumn('Out', width: _moneyWidth, right: true),
                        const PosColumn('Balance', width: _balanceWidth, right: true),
                      ],
                      row: (r, wide, full) => _LineRow(
                        row: r,
                        branch: scope.manyBranches ? r.line.branch : null,
                        wide: wide,
                        onTap: () => open_(r.line),
                      ),
                    ),
                ],
              ],
            ),
          );
          return PageShortcuts(
            title: account.title,
            shortcuts: [
              PageShortcut(OfficeKeys.find, 'Find a line', rows.isEmpty ? null : _searchFocus.requestFocus),
              if (account.isActive) PageShortcut(OfficeKeys.add, 'Add entry', entry),
              PageShortcut(OfficeKeys.change, 'Change the account', change),
              PageShortcut(OfficeKeys.print, 'Print', printBook),
            ],
            guides: [officeWindowGuide('With a form open', remove: 'Remove what it changes')],
            child: page,
          );
        },
      ),
    );
  }
}

/// An account's book as an Excel sheet, and as a page to print (the Cash Book
/// Statement of Reconciliation too).
Spreadsheet _bookSheet(BankAccount account, BankBook book, DateTime from, DateTime to) => Spreadsheet(
      sheetName: '${account.bankShort} ${account.masked.replaceAll('·', '')}',
      headings: const ['Date', 'Particulars', 'Reference', 'Branch', 'Money in', 'Money out', 'Balance'],
      rows: [
        [from, 'Balance brought forward', null, null, null, null, book.opening],
        for (final r in book.balanced)
          [r.line.onDay, r.line.details, r.line.reference, r.line.branch, r.line.moneyIn == 0 ? null : r.line.moneyIn,
            r.line.moneyOut == 0 ? null : r.line.moneyOut, r.balance],
        [to, 'Balance at the end', null, null, book.moneyIn, book.moneyOut, book.closing],
      ],
    );

String _bookPrint(OfficeScope scope, BankAccount account, BankBook book, String period, DateTime from) => officePrintHtml(
      organisation: scope.organisationName,
      title: 'Bank book',
      subtitle: '${account.bankLabel}${account.branch == null ? '' : ', ${account.branch}'} · ${account.accountName} · '
          'A/c ${account.accountNumber}',
      details: [
        ('Period', period),
        ('Brought forward', formatBalance(book.opening)),
        ('Money in', formatNu(book.moneyIn)),
        ('Money out', formatNu(book.moneyOut)),
        ('Balance', formatBalance(book.closing)),
      ],
      tables: [
        (
          heading: null,
          columns: const ['Date', 'Particulars', 'Reference', 'In', 'Out', 'Balance'],
          numeric: const {3, 4, 5},
          footer: true,
          rows: [
            [formatShortDate(from), 'Balance brought forward', '', '', '', formatBalance(book.opening)],
            for (final r in book.balanced)
              [
                formatShortDate(r.line.onDay),
                r.line.details,
                r.line.reference,
                r.line.moneyIn == 0 ? '' : formatNu(r.line.moneyIn),
                r.line.moneyOut == 0 ? '' : formatNu(r.line.moneyOut),
                formatBalance(r.balance),
              ],
            ['', 'Total', '', formatNu(book.moneyIn), formatNu(book.moneyOut), formatBalance(book.closing)],
          ],
        ),
      ],
    );

/// A line of a bank book: when, what it was, the money in or out, and the
/// balance after it. A payment or expense moves to another account; an entry
/// is changed.
class _LineRow extends StatelessWidget {
  final BalancedLine row;
  final String? branch;
  final bool wide;
  final VoidCallback onTap;

  const _LineRow({required this.row, this.branch, required this.wide, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final line = row.line;
    final isIn = line.moneyIn > 0;
    const figures = [FontFeature.tabularFigures()];
    final small = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: brand.muted, fontFeatures: figures);
    final strong = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: ink.heading, fontFeatures: figures);
    final plain = strong.copyWith(fontWeight: FontWeight.w500, color: ink.body);
    final green = strong.copyWith(fontWeight: FontWeight.w600, color: brand.readable(brand.success));
    final about = [if (!wide) formatShortDate(line.onDay), if (line.reference.isNotEmpty) line.reference, if (branch != null) branch!].join(' · ');
    final act = Tooltip(
      message: line.canMove ? 'Move to another account' : 'Change the entry',
      child: Icon(line.canMove ? Icons.swap_horiz_rounded : Icons.edit_outlined, size: 18, color: brand.muted),
    );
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
            SizedBox(width: _dateWidth, child: Text(formatShortDate(line.onDay), style: plain))
          else ...[
            PosIconMark(isIn ? Icons.south_west_rounded : Icons.north_east_rounded),
            const SizedBox(width: 12),
          ],
          Expanded(child: Padding(padding: const EdgeInsets.only(right: 12), child: words)),
          if (wide) ...[
            money(line.moneyIn, green),
            money(line.moneyOut, plain),
            SizedBox(width: _balanceWidth, child: Text(formatBalance(row.balance), textAlign: TextAlign.right, style: strong)),
            SizedBox(width: PosTable.openWidth, child: Align(alignment: Alignment.centerRight, child: act)),
          ] else ...[
            Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
              Text(isIn ? '+ ${formatNu(line.moneyIn)}' : '− ${formatNu(line.moneyOut)}', style: isIn ? green : strong),
              const SizedBox(height: 3),
              Text(formatBalance(row.balance), semanticsLabel: 'Balance ${formatBalance(row.balance)}', style: small),
            ]),
            const SizedBox(width: 8),
            act,
          ],
        ]),
      ),
    );
  }
}

/// A new entry in [account]'s book ([line] null) or changes to one: a
/// deposit, a withdrawal, charges, interest, a transfer to another account.
class _EntryDialog extends ConsumerStatefulWidget {
  final BankAccount account;
  final List<BankAccount> others;
  final BankLine? line;

  /// The branches whose cash can be deposited or withdrawn (one: it is not asked).
  final List<Venue> branches;

  /// A line of the bank's statement the book doesn't have: its day and money
  /// are the bank's, and saving matches the two.
  final BankStatementLine? statement;

  const _EntryDialog({required this.account, required this.others, this.line, this.branches = const [], this.statement});

  @override
  ConsumerState<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends ConsumerState<_EntryDialog> {
  final _form = GlobalKey<FormState>();
  late final BankLine? _old = widget.line;
  late final BankStatementLine? _said = widget.statement;
  late BankEntryKind? _kind = _old?.entryKind ?? _said?.likelyEntry;
  late DateTime _on = _old?.onDay ?? _said?.onDay ?? BhutanTime.today();
  late final _amount = TextEditingController(text: _old == null ? '' : '${_old.moneyIn + _old.moneyOut}');
  late final _ref = TextEditingController(text: _old?.ref ?? _said?.reference ?? _said?.chequeNo ?? '');
  late final _text = TextEditingController(
      text: _old == null ? _said?.description ?? '' : (_old.details == _old.entryKind?.label ? '' : _old.details));
  late String? _to = widget.others.length == 1 ? widget.others.first.id : null;

  /// Other money out that was spending goes into Expenses, as [_spentOn].
  late bool _spending = _old == null || _old.expenseKind != null;
  late ExpenseKind? _spentOn = _old?.expenseKind;
  late MoneyFor? _for = _old?.moneyFor;
  late String? _cashBranch = _old?.cashBranchId;
  bool _saving = false;
  bool _pickKind = false;
  bool _pickSpentOn = false;

  bool get _editing => _old != null;
  bool get _transfer => _old?.transferId != null;
  bool get _cash => _kind == BankEntryKind.deposit || _kind == BankEntryKind.withdrawal;

  /// What money that is no expense can be for; none for the other kinds.
  List<MoneyFor> get _reasons => _kind == BankEntryKind.moneyIn
      ? MoneyFor.moneyIn
      : _kind == BankEntryKind.moneyOut && !_spending
          ? MoneyFor.moneyOut
          : const [];

  bool get _intoExpenses => _kind == BankEntryKind.moneyOut && _spending;

  @override
  void dispose() {
    for (final c in [_amount, _ref, _text]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final valid = _form.currentState!.validate();
    if (_kind == null) setState(() => _pickKind = true);
    if (_intoExpenses && _spentOn == null) setState(() => _pickSpentOn = true);
    if (!valid || _kind == null || (_intoExpenses && _spentOn == null)) return;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () {
        final repo = ref.read(officeRepositoryProvider);
        final details = {
          'kind': _kind!.value,
          'reference': _ref.text.trim(),
          'description': _text.text.trim(),
          if (_kind == BankEntryKind.transferOut && !_transfer) 'to_account_id': _to,
          if (_intoExpenses) 'expense_category': _spentOn!.value,
          if (_reasons.contains(_for)) 'against': _for!.value,
          if (_cash && _cashBranch != null) 'cash_branch_id': _cashBranch,
        };
        if (_said != null) return repo.addToBook(_said.id, details);
        return repo.saveBankEntry(widget.account.id, {'entry_on': isoDay(_on), 'amount': amountOf(_amount), ...details}, entryId: _old?.id);
      },
      success: _editing ? 'Saved' : (_kind == BankEntryKind.charges || _intoExpenses ? 'Added to the book and Expenses' : 'Added to the book'),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final sure = await confirmAction(
      context,
      title: 'Remove this entry?',
      message: _transfer ? 'Both sides of the transfer go.' : '${_old!.details}, ${formatNu(_old.moneyIn + _old.moneyOut)}.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!sure || !mounted) return;
    final ok = await runAction(context, () => ref.read(officeRepositoryProvider).deleteBankEntry(_old!.id), success: 'Removed');
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final today = BhutanTime.today();
    final save = _saving ? null : _save;
    final window = AppDialog(
      scrollable: true,
      icon: Icons.edit_note_rounded,
      title: Text(_editing ? (_transfer ? 'Transfer' : 'Entry') : (_said != null ? 'Add to the book' : 'New entry')),
      subtitle: 'In ${widget.account.title}: what the bank shows that the app doesn\'t know.',
      width: 540,
      busy: _saving,
      footerStart: _editing
          ? RemoveButton(onPressed: _saving ? null : _delete)
          : null,
      content: Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_transfer)
            Text(_old!.details, style: TextStyle(fontWeight: FontWeight.w700, color: brand.ink))
          else ...[
            const FieldLabel('What it was *'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final k in BankEntryKind.choosable)
                if ((k != BankEntryKind.transferOut || widget.others.isNotEmpty) && (_said == null || k.isIn == _said.moneyIn > 0))
                  ChoiceChip(
                    avatar: Icon(k.isIn ? Icons.south_west_rounded : Icons.north_east_rounded, size: 16),
                    label: Text(k.label),
                    selected: _kind == k,
                    onSelected: (_) => setState(() {
                      _kind = k;
                      _pickKind = false;
                    }),
                  ),
            ]),
            if (_pickKind)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Choose what it was', style: TextStyle(color: brand.danger, fontSize: 12)),
              ),
          ],
          if (_kind == BankEntryKind.transferOut && !_transfer) ...[
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _to,
              decoration: const InputDecoration(labelText: 'To the account *'),
              items: [for (final a in widget.others) DropdownMenuItem(value: a.id, child: Text('${a.title} · ${a.accountName}'))],
              onChanged: (v) => setState(() => _to = v),
              validator: (v) => v == null ? 'Choose the account it went to' : null,
            ),
          ],
          const SizedBox(height: 14),
          if (_said != null)
            Text('${formatDate(_said.onDay)} · ${_said.moneyIn > 0 ? 'in' : 'out'} ${formatChhetrum(_said.net.abs())}'
                '${_said.net % 100 == 0 ? '' : ', in the book to the nearest Ngultrum'}', style: TextStyle(fontWeight: FontWeight.w700, color: brand.ink))
          else
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: OfficeDateField(
                label: 'Day',
                value: _on,
                required: true,
                firstDate: widget.account.openingOn,
                lastDate: today,
                onChanged: (d) => setState(() => _on = d ?? _on),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: AmountField(controller: _amount, label: 'Amount', min: 1)),
          ]),
          const SizedBox(height: 4),
          TextFormField(
            controller: _ref,
            maxLength: 60,
            decoration: const InputDecoration(labelText: 'Cheque or journal number'),
          ),
          TextFormField(
            controller: _text,
            maxLength: 200,
            decoration: InputDecoration(labelText: 'Particulars', hintText: _kind?.label ?? 'Cash from the counter, SMS charges...'),
          ),
          if (_cash && widget.branches.length > 1) ...[
            const SizedBox(height: 4),
            DropdownButtonFormField<String?>(
              initialValue: widget.branches.any((b) => b.id == _cashBranch) ? _cashBranch : null,
              decoration: InputDecoration(labelText: _kind == BankEntryKind.deposit ? 'From the cash of' : 'Into the cash of'),
              items: [
                const DropdownMenuItem(value: null, child: Text('The main branch')),
                for (final b in widget.branches) DropdownMenuItem(value: b.id, child: Text(b.name)),
              ],
              onChanged: (v) => setState(() => _cashBranch = v),
            ),
          ],
          if (_kind == BankEntryKind.charges)
            const FormHint('Bank charges go into Expenses by themselves, at the main branch.'),
          if (_kind == BankEntryKind.moneyOut) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _spending,
              onChanged: (v) => setState(() {
                _spending = v;
                _pickSpentOn = false;
              }),
              title: const Text('Add to Expenses', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(_spending
                  ? 'Spending, at the main branch'
                  : 'Not spending: a loan repaid, the owner\'s drawings, PF or TDS paid over (already in Expenses from Payroll)'),
            ),
            if (_spending) ...[
              const FieldLabel('Spent on *'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final k in ExpenseKind.values)
                  ChoiceChip(
                    label: Text(k.label),
                    selected: _spentOn == k,
                    onSelected: (_) => setState(() {
                      _spentOn = k;
                      _pickSpentOn = false;
                    }),
                  ),
              ]),
              if (_pickSpentOn)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Choose what it was spent on', style: TextStyle(color: brand.danger, fontSize: 12)),
                ),
            ],
          ],
          if (_reasons.isNotEmpty) ...[
            const FieldLabel('What for'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final r in _reasons)
                ChoiceChip(label: Text(r.label), selected: _for == r, onSelected: (on) => setState(() => _for = on ? r : null)),
            ]),
            const SizedBox(height: 6),
            const FormHint('Puts it in the right place in Accounts. Left empty, it waits there under To be sorted.'),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        FilledButton(onPressed: save, child: ShortcutLabel(_editing ? 'Save' : 'Add', OfficeKeys.save.label)),
      ],
    );
    return PageShortcuts(shortcuts: [PageShortcut(OfficeKeys.save, _editing ? 'Save' : 'Add', save)], child: window);
  }
}

/// Moves a payment or an expense into another of the organisation's
/// accounts (the one it really went through).
class _MoveDialog extends ConsumerStatefulWidget {
  final String venueId;
  final BankLine line;
  final BankAccount from;
  final List<BankAccount> accounts;

  const _MoveDialog({required this.venueId, required this.line, required this.from, required this.accounts});

  @override
  ConsumerState<_MoveDialog> createState() => _MoveDialogState();
}

class _MoveDialogState extends ConsumerState<_MoveDialog> {
  late String? _to = widget.accounts.length == 1 ? widget.accounts.first.id : null;
  bool _saving = false;

  Future<void> _move() async {
    if (_to == null) return;
    setState(() => _saving = true);
    final ok = await runAction(context, () => ref.read(officeRepositoryProvider).moveBankLine(widget.venueId, widget.line, _to!),
        success: 'Moved');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final l = widget.line;
    final save = _saving || _to == null ? null : _move;
    final window = AppDialog(
      scrollable: true,
      icon: Icons.swap_horiz_rounded,
      title: const Text('Move to another account'),
      subtitle: 'When it went through another of your accounts.',
      width: 500,
      busy: _saving,
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l.details, style: TextStyle(fontWeight: FontWeight.w700, color: brand.ink)),
        const SizedBox(height: 2),
        Text(
          [formatDate(l.onDay), l.moneyIn > 0 ? 'In ${formatNu(l.moneyIn)}' : 'Out ${formatNu(l.moneyOut)}', if (l.reference.isNotEmpty) l.reference]
              .join(' · '),
          style: TextStyle(color: brand.muted),
        ),
        const SizedBox(height: 14),
        if (widget.accounts.isEmpty)
          Text('Add another bank account first.', style: TextStyle(color: brand.muted))
        else
          RadioGroup<String>(
            groupValue: _to,
            onChanged: (v) => setState(() => _to = v),
            child: Column(children: [
              for (final a in widget.accounts)
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: a.id,
                  secondary: BankBadge(account: a, size: 34),
                  title: Text('${a.bankLabel} ${a.masked}'),
                  subtitle: Text(a.accountName),
                ),
            ]),
          ),
      ]),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        FilledButton(onPressed: save, child: ShortcutLabel('Move', OfficeKeys.save.label)),
      ],
    );
    return PageShortcuts(shortcuts: [PageShortcut(OfficeKeys.save, 'Move', save)], child: window);
  }
}
