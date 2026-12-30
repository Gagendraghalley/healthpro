import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/office_models.dart';
import '../data/office_repository.dart';
import '../office_permissions.dart';
import '../office_routes.dart';
import '../shell/office_navigation.dart';
import '../widgets/office_widgets.dart';

part 'bank_details.dart';

void _refreshBank(WidgetRef ref, String venueId) {
  ref.invalidate(bankBalancesProvider(venueId));
  ref.invalidate(bankBookProvider);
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
          final brand = context.brand;
          final open = balances.open;
          final monthIn = open.fold(0, (s, a) => s + a.monthIn);
          final monthOut = open.fold(0, (s, a) => s + a.monthOut);
          // Each card is the summary; a tap shows all that's behind it.
          void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);
          void openBook(BankAccount a) => context.go(OfficeRoutes.bankBookFor(id, a.id));
          return RefreshIndicator(
            onRefresh: () => ref.refresh(bankBalancesProvider(id).future),
            child: ListView(
              padding: pagePadding(context, top: 16, bottom: 40),
              children: [
                PageActions(
                  text: "${scope.organisationName}'s bank accounts, what each holds, and every deposit and withdrawal.",
                  children: [
                    FilledButton.icon(
                      onPressed: () => _edit(context, ref),
                      style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add bank account'),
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
                    message: 'Add your Bank of Bhutan, BNB or T Bank account with its balance today. mBoB payments, bank transfers '
                        'and expenses paid by bank then go into its book by themselves.',
                    actionLabel: 'Add bank account',
                    onAction: () => _edit(context, ref),
                  )
                else ...[
                  KpiCells(children: [
                    ConsoleKpi(
                      icon: Icons.account_balance_outlined,
                      color: brand.accent,
                      value: formatBalance(balances.total),
                      count: balances.total,
                      format: (v) => formatBalance(v.round()),
                      label: 'In the bank',
                      note: '${open.length} open ${open.length == 1 ? 'account' : 'accounts'}',
                      onTap: () => details(_InTheBankDetails(balances: balances, onOpen: openBook)),
                    ),
                    ConsoleKpi(
                      icon: Icons.south_west_rounded,
                      color: brand.success,
                      value: formatNu(monthIn),
                      count: monthIn,
                      format: (v) => formatNu(v.round()),
                      label: 'Money in',
                      note: formatMonth(BhutanTime.today()),
                      onTap: () => details(_BankMonthDetails(incoming: true, balances: balances, onOpen: openBook)),
                    ),
                    ConsoleKpi(
                      icon: Icons.north_east_rounded,
                      color: brand.danger,
                      value: formatNu(monthOut),
                      count: monthOut,
                      format: (v) => formatNu(v.round()),
                      label: 'Money out',
                      note: formatMonth(BhutanTime.today()),
                      onTap: () => details(_BankMonthDetails(incoming: false, balances: balances, onOpen: openBook)),
                    ),
                  ]),
                  const SizedBox(height: 22),
                  const SectionTitle('Accounts'),
                  LayoutBuilder(builder: (context, c) {
                    final columns = c.maxWidth >= 900 ? 3 : (c.maxWidth >= 560 ? 2 : 1);
                    return ConsoleCells(columns: columns, spacing: 16, children: [
                      for (final a in balances.accounts)
                        _AccountCard(
                          summary: a,
                          onOpen: () => context.go(OfficeRoutes.bankBookFor(id, a.account.id)),
                          onEdit: () => _edit(context, ref, a.account),
                        ),
                    ]);
                  }),
                  const SizedBox(height: 16),
                  const FormHint('mBoB payments go into the account marked for mBoB (or your only Bank of Bhutan account), bank '
                      'transfers into the one marked for transfers (or your only account), and expenses paid by mBoB or bank '
                      'come out the same way. Move any line to another account from its book.'),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  final BankAccountSummary summary;
  final VoidCallback onOpen;
  final VoidCallback onEdit;

  const _AccountCard({required this.summary, required this.onOpen, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final a = summary.account;
    return Opacity(
      opacity: a.isActive ? 1 : 0.6,
      child: SectionCard(
        onTap: onOpen,
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            BankBadge(account: a),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(a.bankLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, color: ink.heading)),
                Text('${a.accountName} · ${a.masked}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: brand.muted)),
              ]),
            ),
            IconButton(tooltip: 'Change the account', onPressed: onEdit, icon: Icon(Icons.edit_outlined, size: 19, color: brand.muted)),
          ]),
          const SizedBox(height: 12),
          Text(formatBalance(summary.balance),
              style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: summary.balance < 0 ? brand.danger : ink.heading,
                  fontFeatures: const [FontFeature.tabularFigures()])),
          const SizedBox(height: 4),
          Text(
            [
              'In ${formatNu(summary.monthIn)} · out ${formatNu(summary.monthOut)} this month',
              if (summary.lastOn != null) 'last ${formatShortDate(summary.lastOn!)}',
            ].join(' · '),
            style: TextStyle(fontSize: 12.5, color: brand.muted),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            if (!a.isActive) StatusChip(label: 'Closed', color: brand.muted, icon: Icons.block_rounded),
            if (a.receivesMbob) StatusChip(label: 'Takes mBoB', color: brand.accent, icon: Icons.phone_iphone_rounded),
            if (a.receivesTransfers) StatusChip(label: 'Takes transfers', color: brand.accent, icon: Icons.swap_horiz_rounded),
          ]),
        ]),
      ),
    );
  }
}

/// mBoB or bank lines from before any account was marked for them.
class _UnfiledNotice extends ConsumerWidget {
  final int count;
  final OfficeScope scope;
  final List<BankAccount> accounts;

  const _UnfiledNotice({required this.count, required this.scope, required this.accounts});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    return SectionCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(children: [
        Icon(Icons.move_to_inbox_outlined, color: brand.warning),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            count == 1
                ? '1 mBoB or bank payment or expense is in no bank book yet.'
                : '$count mBoB or bank payments and expenses are in no bank book yet.',
            style: TextStyle(color: brand.ink, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton(
          onPressed: accounts.isEmpty
              ? null
              : () async {
                  final done = await showAppDialog<bool>(
                      context: context, builder: (_) => _FileLinesDialog(venueId: scope.venueId, accounts: accounts));
                  if (done == true) _refreshBank(ref, scope.venueId);
                },
          child: const Text('File them'),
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
    return AppDialog(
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
            : Column(mainAxisSize: MainAxisSize.min, children: [
                for (final l in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(l.details, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text(
                              [formatDate(l.onDay), l.method == 'mbob' ? 'mBoB' : 'Bank transfer', if (l.reference.isNotEmpty) l.reference]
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
                          initialValue: _chosen[l.id] ?? _guess(l),
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Into', isDense: true),
                          items: [for (final a in widget.accounts) DropdownMenuItem(value: a.id, child: Text(a.title))],
                          onChanged: (v) => setState(() => _chosen[l.id] = v!),
                        ),
                      ),
                    ]),
                  ),
              ]),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: _saving || !lines.hasValue ? null : () => _file(lines.value!), child: const Text('File them')),
      ],
    );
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
  late bool _mbob = _old?.receivesMbob ?? false;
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
              receivesMbob: _mbob,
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
    final brand = context.brand;
    final today = BhutanTime.today();
    Widget toggle(String title, String subtitle, bool value, ValueChanged<bool>? onChanged) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: value,
          onChanged: onChanged,
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle),
        );
    return AppDialog(
      scrollable: true,
      icon: Icons.account_balance_outlined,
      title: Text(_editing ? _old!.title : 'New bank account'),
      subtitle: _editing ? 'Its details, its balance on a day, and what it takes.' : 'One of the organisation\'s bank accounts.',
      width: 560,
      busy: _saving,
      footerStart: _editing
          ? TextButton.icon(
              onPressed: _saving ? null : _delete,
              style: TextButton.styleFrom(foregroundColor: brand.danger),
              icon: const Icon(Icons.delete_outline_rounded, size: 19),
              label: const Text('Remove'),
            )
          : null,
      content: Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const FieldLabel('Bank *'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final b in BhutanBank.values)
              ChoiceChip(label: Text(b.label), selected: _bank == b, onSelected: (_) => setState(() => _bank = b)),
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
          toggle('Takes mBoB payments', 'mBoB money comes into this account by itself', _mbob,
              _active ? (v) => setState(() => _mbob = v) : null),
          toggle('Takes bank transfers', 'Bank transfers and online payments come in here', _transfers,
              _active ? (v) => setState(() => _transfers = v) : null),
          if (_editing)
            toggle('Open', 'A closed account keeps its book but takes nothing new', _active, (v) => setState(() {
                  _active = v;
                  if (!v) _mbob = _transfers = false;
                })),
          TextFormField(controller: _note, maxLength: 300, decoration: const InputDecoration(labelText: 'Note')),
        ]),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_editing ? 'Save' : 'Add')),
      ],
    );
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
        builder: (_) => _EntryDialog(account: account, others: [for (final a in open) if (a.id != account.id) a], line: line),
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
          return RefreshIndicator(
            onRefresh: () => ref.refresh(bankBookProvider(query).future),
            child: ListView(
              padding: pagePadding(context, top: 16, bottom: 40),
              children: [
                PageActions(
                  text: '${account.bankLabel} · ${account.accountName} · A/c ${account.accountNumber}',
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        final saved = await showAppDialog<bool>(
                          context: context,
                          builder: (_) =>
                              BankAccountDialog(venueId: widget.venueId, organisationName: scope.organisationName, account: account),
                        );
                        if (saved == true) _refreshBank(ref, widget.venueId);
                      },
                      style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: Text(wide ? 'Account' : 'Edit'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => printOfficePage(context, () => _printHtml(scope, account, book, period)),
                      style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                      icon: const Icon(Icons.print_outlined, size: 18),
                      label: const Text('Print'),
                    ),
                    ExportButton(
                      compact: !wide,
                      fileName: '${account.bankShort} ${account.accountNumber} bank book ${isoDay(_from)} to ${isoDay(_to)}',
                      load: () async => _sheet(account, book),
                    ),
                    if (account.isActive)
                      FilledButton.icon(
                        onPressed: entry,
                        style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add entry'),
                      ),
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
                KpiCells(children: [
                  ConsoleKpi(
                      icon: Icons.history_rounded, color: brand.muted, value: formatBalance(book.opening), label: 'Brought forward',
                      note: 'At the start of ${formatDate(_from.isBefore(account.openingOn) ? account.openingOn : _from)}',
                      onTap: () => details(_BookBalanceDetails(
                          title: 'Brought forward', icon: Icons.history_rounded, color: brand.muted, account: account, book: book,
                          from: _from, to: _to, period: period))),
                  ConsoleKpi(
                      icon: Icons.south_west_rounded, color: brand.success, value: formatNu(book.moneyIn), label: 'Money in',
                      note: '${rows.where((r) => r.line.moneyIn > 0).length} lines',
                      onTap: () => details(_BookFlowDetails(
                          incoming: true, account: account, book: book, from: _from, to: _to, period: period, scope: scope, onOpen: open_))),
                  ConsoleKpi(
                      icon: Icons.north_east_rounded, color: brand.danger, value: formatNu(book.moneyOut), label: 'Money out',
                      note: '${rows.where((r) => r.line.moneyOut > 0).length} lines',
                      onTap: () => details(_BookFlowDetails(
                          incoming: false, account: account, book: book, from: _from, to: _to, period: period, scope: scope, onOpen: open_))),
                  ConsoleKpi(
                      icon: Icons.account_balance_outlined, color: brand.accent, value: formatBalance(book.closing), label: 'Balance',
                      note: 'At the end of ${formatDate(_to)}',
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
                else
                  DataGrid<BalancedLine>(
                    noun: 'lines',
                    pageSizes: const [25, 50, 100],
                    rows: rows,
                    onRowTap: (r) => open_(r.line),
                    rowLabel: (r) => r.line.details,
                    columns: [
                      GridColumn(
                          key: 'date',
                          label: 'Date',
                          width: 104,
                          showFrom: 560,
                          sortBy: (r) => r.line.onDay,
                          cell: (_, r) => Text(formatShortDate(r.line.onDay))),
                      // On a phone the date and the money in or out move under the particulars.
                      GridColumn(
                        key: 'details',
                        label: 'Particulars',
                        flex: wide ? 4 : 3,
                        cell: (context, r) {
                          final narrow = !DataGrid.shows(context, 'in');
                          final sub = [
                            if (narrow) formatShortDate(r.line.onDay),
                            r.line.reference,
                            if (scope.manyBranches && r.line.branch != null) r.line.branch!,
                          ].where((s) => s.isNotEmpty).join(' · ');
                          final money = r.line.moneyIn > 0 ? '+ ${formatNu(r.line.moneyIn)}' : '− ${formatNu(r.line.moneyOut)}';
                          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(r.line.details, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                            if (sub.isNotEmpty)
                              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: brand.muted)),
                            if (narrow)
                              Text(money,
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: brand.readable(r.line.moneyIn > 0 ? brand.success : brand.danger))),
                          ]);
                        },
                      ),
                      GridColumn(
                        key: 'in',
                        label: 'In',
                        flex: 2,
                        alignEnd: true,
                        showFrom: 560,
                        cell: (_, r) => Text(r.line.moneyIn == 0 ? '' : formatNu(r.line.moneyIn),
                            style: TextStyle(color: brand.readable(brand.success), fontWeight: FontWeight.w600)),
                      ),
                      GridColumn(
                        key: 'out',
                        label: 'Out',
                        flex: 2,
                        alignEnd: true,
                        showFrom: 560,
                        cell: (_, r) => Text(r.line.moneyOut == 0 ? '' : formatNu(r.line.moneyOut),
                            style: TextStyle(color: brand.readable(brand.danger), fontWeight: FontWeight.w600)),
                      ),
                      GridColumn(
                        key: 'balance',
                        label: 'Balance',
                        flex: 2,
                        alignEnd: true,
                        cell: (_, r) => Text(formatBalance(r.balance), style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                      GridColumn.actions(
                        cell: (_, r) => GridOpenButton(
                          onPressed: () => open_(r.line),
                          label: r.line.canMove ? 'Move' : 'Change',
                          icon: r.line.canMove ? Icons.swap_horiz_rounded : Icons.edit_outlined,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Spreadsheet _sheet(BankAccount account, BankBook book) => Spreadsheet(
        sheetName: '${account.bankShort} ${account.masked.replaceAll('·', '')}',
        headings: const ['Date', 'Particulars', 'Reference', 'Branch', 'Money in', 'Money out', 'Balance'],
        rows: [
          [_from, 'Balance brought forward', null, null, null, null, book.opening],
          for (final r in book.balanced)
            [r.line.onDay, r.line.details, r.line.reference, r.line.branch, r.line.moneyIn == 0 ? null : r.line.moneyIn,
              r.line.moneyOut == 0 ? null : r.line.moneyOut, r.balance],
          [_to, 'Balance at the end', null, null, book.moneyIn, book.moneyOut, book.closing],
        ],
      );

  String _printHtml(OfficeScope scope, BankAccount account, BankBook book, String period) => officePrintHtml(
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
              [formatShortDate(_from), 'Balance brought forward', '', '', '', formatBalance(book.opening)],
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
}

/// A new entry in [account]'s book ([line] null) or changes to one: a
/// deposit, a withdrawal, charges, interest, a transfer to another account.
class _EntryDialog extends ConsumerStatefulWidget {
  final BankAccount account;
  final List<BankAccount> others;
  final BankLine? line;

  const _EntryDialog({required this.account, required this.others, this.line});

  @override
  ConsumerState<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends ConsumerState<_EntryDialog> {
  final _form = GlobalKey<FormState>();
  late final BankLine? _old = widget.line;
  late BankEntryKind? _kind = _old?.entryKind;
  late DateTime _on = _old?.onDay ?? BhutanTime.today();
  late final _amount = TextEditingController(text: _old == null ? '' : '${_old.moneyIn + _old.moneyOut}');
  late final _ref = TextEditingController(text: _old?.ref ?? '');
  late final _text = TextEditingController(text: _old == null || _old.details == _old.entryKind?.label ? '' : _old.details);
  late String? _to = widget.others.length == 1 ? widget.others.first.id : null;

  /// Other money out that was spending goes into Expenses, as [_spentOn].
  late bool _spending = _old == null || _old.expenseKind != null;
  late ExpenseKind? _spentOn = _old?.expenseKind;
  bool _saving = false;
  bool _pickKind = false;
  bool _pickSpentOn = false;

  bool get _editing => _old != null;
  bool get _transfer => _old?.transferId != null;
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
      () => ref.read(officeRepositoryProvider).saveBankEntry(
        widget.account.id,
        {
          'entry_on': isoDay(_on),
          'kind': _kind!.value,
          'amount': amountOf(_amount),
          'reference': _ref.text.trim(),
          'description': _text.text.trim(),
          if (_kind == BankEntryKind.transferOut && !_transfer) 'to_account_id': _to,
          if (_intoExpenses) 'expense_category': _spentOn!.value,
        },
        entryId: _old?.id,
      ),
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
    return AppDialog(
      scrollable: true,
      icon: Icons.edit_note_rounded,
      title: Text(_editing ? (_transfer ? 'Transfer' : 'Entry') : 'New entry'),
      subtitle: 'In ${widget.account.title}: what the bank shows that the app doesn\'t know.',
      width: 540,
      busy: _saving,
      footerStart: _editing
          ? TextButton.icon(
              onPressed: _saving ? null : _delete,
              style: TextButton.styleFrom(foregroundColor: brand.danger),
              icon: const Icon(Icons.delete_outline_rounded, size: 19),
              label: const Text('Remove'),
            )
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
                if (k != BankEntryKind.transferOut || widget.others.isNotEmpty)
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
        ]),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_editing ? 'Save' : 'Add')),
      ],
    );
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
    return AppDialog(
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
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: _saving || _to == null ? null : _move, child: const Text('Move')),
      ],
    );
  }
}
