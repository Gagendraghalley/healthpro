import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/gym_repository.dart';
import '../data/money.dart';
import '../data/receipts.dart' show receiptNumber;
import '../data/receivables.dart' show gymPayablesProvider;
import '../gym_routes.dart';
import '../widgets/gym_widgets.dart';
import '../widgets/package_fields.dart';

part 'expenses_details.dart';

IconData _iconOf(ExpenseCategory c) => switch (c) {
      ExpenseCategory.rent => Icons.home_work_outlined,
      ExpenseCategory.salaries => Icons.badge_outlined,
      ExpenseCategory.equipment => Icons.fitness_center_rounded,
      ExpenseCategory.maintenance => Icons.build_outlined,
      ExpenseCategory.utilities => Icons.bolt_outlined,
      ExpenseCategory.supplies => Icons.inventory_2_outlined,
      ExpenseCategory.marketing => Icons.campaign_outlined,
      ExpenseCategory.bankCharges => Icons.account_balance_outlined,
      ExpenseCategory.fees => Icons.card_membership_outlined,
      ExpenseCategory.other => Icons.receipt_long_outlined,
      ExpenseCategory.depreciation => Icons.trending_down_rounded,
    };

/// Expenses and profit, for those who see income: a month's payments in
/// (memberships and the counter), expenses out and what's left; the last 12
/// months side by side; what the money went on; and the month's expenses, to
/// add, change or remove.
class ExpensesScreen extends ConsumerStatefulWidget {
  final String venueId;

  /// The expense to open (a link's `?open=`).
  final String? openId;

  const ExpensesScreen({super.key, required this.venueId, this.openId});

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  late DateTime _month = () {
    final t = BhutanTime.today();
    return DateTime(t.year, t.month);
  }();

  ({String venueId, String moduleKey, DateTime from, DateTime to}) _paymentsQuery(DateTime today, [String moduleKey = gymModuleKey]) => (
        venueId: widget.venueId,
        moduleKey: moduleKey,
        from: bhutanMidnightUtc(DateTime(today.year, today.month - 11, 1)),
        to: bhutanMidnightUtc(DateTime(today.year, today.month, today.day + 1)),
      );

  Future<void> _edit([GymExpense? expense]) async {
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (_) => _ExpenseDialog(venueId: widget.venueId, expense: expense),
    );
    if (saved == true) {
      ref
        ..invalidate(gymExpensesProvider(widget.venueId))
        ..invalidate(gymPayablesProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.venueId;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    return GymStaffPage(
      venueId: id,
      title: 'Expenses & profit',
      permission: VenuePermission.income,
      builder: (context, access) {
        final today = BhutanTime.today();
        final query = _paymentsQuery(today);
        final counterQuery = _paymentsQuery(today, counterModuleKey);
        // Counter sales are payments in too, when Sales & counter is on.
        final counterOn = (ref.watch(enabledModulesProvider).valueOrNull ?? const <HealthProModule>[])
            .any((m) => m.key == counterModuleKey);
        return OpenFromLink<GymExpense>(
          id: widget.openId,
          items: ref.watch(gymExpensesProvider(id)).valueOrNull,
          idOf: (e) => e.id,
          // On its month, so its line is behind it.
          open: (e) {
            setState(() => _month = DateTime(e.spentOn.year, e.spentOn.month));
            _edit(e);
          },
          child: AppPage(
            title: 'Expenses & profit',
            body: AsyncValueView<List<GymExpense>>(
              value: ref.watch(gymExpensesProvider(id)),
              onRetry: () => ref.invalidate(gymExpensesProvider(id)),
              data: (expenses) => AsyncValueView<List<Payment>>(
                value: ref.watch(venuePaymentsProvider(query)),
                onRetry: () => ref.invalidate(venuePaymentsProvider(query)),
                data: (payments) => !counterOn
                    ? _content(context, access, expenses, payments, today, wide)
                    : AsyncValueView<List<Payment>>(
                        value: ref.watch(venuePaymentsProvider(counterQuery)),
                        onRetry: () => ref.invalidate(venuePaymentsProvider(counterQuery)),
                        data: (sales) => _content(context, access, expenses, [...payments, ...sales], today, wide),
                      ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _content(
      BuildContext context, VenueAccess access, List<GymExpense> expenses, List<Payment> payments, DateTime today, bool wide) {
    final brand = context.brand;
    final months = moneyByMonth(payments, expenses, today);
    final month = months.firstWhere((m) => m.month == _month, orElse: () => months.last);
    final first = months.first.month;
    final thisMonth = DateTime(today.year, today.month);
    final spent = spentByCategory(expenses, _month);
    final list = expenses.where((e) => e.spentOn.year == _month.year && e.spentOn.month == _month.month).toList();
    final profitColor = month.profit < 0 ? brand.danger : brand.success;
    // Each card is the summary; a tap shows all that's behind it.
    void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);

    final picker = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Month before',
          onPressed: _month.isAfter(first) ? () => setState(() => _month = DateTime(_month.year, _month.month - 1)) : null,
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Text(formatMonth(_month), style: const TextStyle(fontWeight: FontWeight.w700)),
        IconButton(
          tooltip: 'Month after',
          onPressed: _month.isBefore(thisMonth) ? () => setState(() => _month = DateTime(_month.year, _month.month + 1)) : null,
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(gymExpensesProvider(widget.venueId));
        ref.invalidate(venuePaymentsProvider(_paymentsQuery(today)));
        ref.invalidate(venuePaymentsProvider(_paymentsQuery(today, counterModuleKey)));
      },
      child: ListView(
        padding: pagePadding(context, bottom: 40),
        children: [
          PageActions(
            text: 'What the service spends, and what\'s left of the payments each month. Salaries paid in Payroll, '
                'bank charges, assets bought, their depreciation and the Health Pro plan come in by themselves.',
            children: [
              ExportButton(
                compact: !wide,
                label: 'Export expenses',
                fileName: '${access.venue.name} expenses ${isoDateOf(today)}',
                load: () async => expensesSheet(expenses),
              ),
              FilledButton.icon(
                onPressed: _edit,
                style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                icon: const Icon(Icons.add_rounded, size: 20),
                label: const Text('Add expense'),
              ),
            ],
          ),
          Align(alignment: Alignment.centerLeft, child: picker),
          const SizedBox(height: 8),
          ConsoleCells(
            columns: wide ? 3 : 1,
            spacing: 16,
            children: [
              ConsoleKpi(
                icon: Icons.payments_outlined,
                color: brand.success,
                value: formatNu(month.income),
                count: month.income,
                format: (v) => formatNu(v.round()),
                label: 'Payments in',
                note: formatMonth(_month),
                onTap: () => details(_PaymentsDetails(month: month, payments: paymentsIn(payments, _month))),
              ),
              ConsoleKpi(
                icon: Icons.receipt_long_outlined,
                color: brand.danger,
                value: formatNu(month.expenses),
                count: month.expenses,
                format: (v) => formatNu(v.round()),
                label: 'Expenses',
                note: 'Direct ${formatNu(spentOfKind(spent, ExpenseKind.direct).$2)} · Indirect ${formatNu(spentOfKind(spent, ExpenseKind.indirect).$2)}',
                onTap: () => details(_ExpensesDetails(
                    month: month, expenses: list, onOpen: _edit, onPayables: () => context.push(GymRoutes.payablesFor(widget.venueId)))),
              ),
              ConsoleKpi(
                icon: month.profit < 0 ? Icons.trending_down_rounded : Icons.trending_up_rounded,
                color: profitColor,
                value: month.profit < 0 ? '- ${formatNu(-month.profit)}' : formatNu(month.profit),
                label: month.profit < 0 ? 'Loss' : 'Profit',
                note: month.income == 0 ? 'No payments yet' : '${(month.profit * 100 / month.income).round()}% of payments',
                onTap: () => details(_ProfitDetails(
                  month: month,
                  months: months,
                  payments: paymentsIn(payments, _month),
                  spent: spent,
                )),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ResponsiveColumns(
            breakpoint: 1000,
            flex: (3, 2),
            first: [
              SectionTitle('Expenses in ${formatMonth(_month)}'),
              if (list.isEmpty)
                EmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: 'No expenses this month',
                  message: 'Add rent, salaries, equipment and the rest as you pay them, to see the service\'s profit.',
                  actionLabel: 'Add an expense',
                  onAction: _edit,
                )
              else
                for (final (title, note, group) in _groupsOf(list)) ...[
                  _GroupTitle(title: title, note: note, amount: group.fold(0, (sum, e) => sum + e.amount)),
                  SectionCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < group.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          _ExpenseRow(expense: group[i], onTap: () => _edit(group[i])),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
            ],
            second: [
              const SectionTitle('What it went on'),
              SectionCard(
                padding: const EdgeInsets.all(16),
                child: spent.isEmpty
                    ? Text('Nothing spent in ${formatMonth(_month)}.', style: TextStyle(color: brand.muted))
                    : Column(
                        children: [
                          for (final kind in ExpenseKind.values)
                            for (final (i, (category, amount)) in spentOfKind(spent, kind).$1.indexed) ...[
                              if (i == 0) _GroupTitle(title: kind.label, amount: spentOfKind(spent, kind).$2),
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(_iconOf(category), size: 18, color: brand.muted),
                                        const SizedBox(width: 8),
                                        Expanded(child: Text(category.label)),
                                        Text(formatNu(amount), style: const TextStyle(fontWeight: FontWeight.w700)),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: LinearProgressIndicator(
                                        value: amount / month.expenses,
                                        minHeight: 6,
                                        color: brand.danger,
                                        backgroundColor: brand.danger.withValues(alpha: 0.12),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                        ],
                      ),
              ),
              const SectionTitle('Last 12 months'),
              SectionCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    _MonthLine.heading(context),
                    for (final m in months.reversed)
                      _MonthLine(month: m, selected: m.month == _month, onTap: () => setState(() => _month = m.month)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A month's expenses in their sections, those with any: direct, indirect,
/// and the assets whose cost is spread as depreciation.
List<(String, String?, List<GymExpense>)> _groupsOf(List<GymExpense> list) => [
      for (final kind in ExpenseKind.values) (kind.label, null, [for (final e in list) if (!e.spread && e.category.kind == kind) e]),
      ('Assets bought', 'Not in the month\'s expenses: their cost is counted month by month as depreciation.', [for (final e in list) if (e.spread) e]),
    ].where((g) => g.$3.isNotEmpty).toList();

/// A section's name and what it adds up to.
class _GroupTitle extends StatelessWidget {
  final String title;
  final String? note;
  final int amount;

  const _GroupTitle({required this.title, required this.amount, this.note});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final style = TextStyle(fontWeight: FontWeight.w800, color: brand.ink);
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Expanded(child: Text(title, style: style)), Text(formatNu(amount), style: style)]),
        if (note != null) Text(note!, style: TextStyle(color: brand.muted, fontSize: 12.5)),
      ]),
    );
  }
}

/// '2026-11-18'.
String isoDateOf(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// One month in the 12-month table: in, out, and what's left.
class _MonthLine extends StatelessWidget {
  final MonthMoney? month;
  final bool selected;
  final VoidCallback? onTap;

  const _MonthLine({required this.month, this.selected = false, this.onTap});

  static Widget heading(BuildContext context) => const _MonthLine(month: null);

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final m = month;
    final style = m == null ? TextStyle(color: brand.muted, fontSize: 12, fontWeight: FontWeight.w700) : const TextStyle(fontSize: 13.5);
    Widget cell(String text, {Color? color, bool bold = false}) => Expanded(
          flex: 3,
          child: Text(text,
              textAlign: TextAlign.end,
              style: style.copyWith(color: color, fontWeight: bold ? FontWeight.w700 : null)),
        );
    final profit = m?.profit ?? 0;
    return InkWell(
      onTap: onTap,
      child: Container(
        color: selected ? brand.highlight.withValues(alpha: 0.08) : null,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Expanded(flex: 3, child: Text(m == null ? 'Month' : formatMonth(m.month), style: style)),
            cell(m == null ? 'In' : formatNu(m.income)),
            cell(m == null ? 'Out' : formatNu(m.expenses)),
            cell(m == null ? 'Profit' : (profit < 0 ? '- ${formatNu(-profit)}' : formatNu(profit)),
                color: m == null ? null : (profit < 0 ? brand.danger : brand.success), bold: m != null),
          ],
        ),
      ),
    );
  }
}

class _ExpenseRow extends StatelessWidget {
  final GymExpense expense;
  final VoidCallback onTap;

  const _ExpenseRow({required this.expense, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final e = expense;
    final sub = [
      formatDate(e.spentOn),
      if (e.source != null) e.source!.label,
      if (e.paidTo != null) e.paidTo!,
      e.methodText,
      if (e.note != null) e.note!,
    ].join(' · ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: brand.danger.withValues(alpha: 0.1),
              child: Icon(_iconOf(e.category), size: 18, color: brand.readable(brand.danger)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(e.category.label, style: TextStyle(fontWeight: FontWeight.w600, color: brand.ink)),
                  Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.muted, fontSize: 12.5)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(formatNu(e.amount), style: TextStyle(fontWeight: FontWeight.w700, color: e.isOwed ? brand.readable(brand.warning) : brand.ink)),
          ],
        ),
      ),
    );
  }
}

/// A new expense ([expense] null) or changes to one: the day, what for, how
/// much, how it was paid, to whom, and a note. Deleting is here too. True
/// once saved or deleted.
class _ExpenseDialog extends ConsumerStatefulWidget {
  final String venueId;
  final GymExpense? expense;

  const _ExpenseDialog({required this.venueId, this.expense});

  @override
  ConsumerState<_ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends ConsumerState<_ExpenseDialog> {
  final _form = GlobalKey<FormState>();
  late final ExpenseDetails? _old = widget.expense?.details;
  late DateTime _on = _old?.spentOn ?? BhutanTime.today();
  late ExpenseCategory? _category = _old?.category;
  late PaymentMethod _method = _old?.method ?? PaymentMethod.cash;
  late CreditTerms? _terms = _method == PaymentMethod.credit ? CreditTerms(dueOn: widget.expense?.dueOn) : null;

  /// On credit and paid since: how much and how it was paid stay.
  bool get _settled => widget.expense?.creditPaidAt != null;
  late final _amount = TextEditingController(text: _old == null ? '' : '${_old.amount}');
  late final _paidTo = TextEditingController(text: _old?.paidTo ?? '');
  late final _note = TextEditingController(text: _old?.note ?? '');
  late String? _account = widget.expense?.creditAccountId;
  bool _saving = false;
  bool _pickCategory = false;

  /// The organisation's bank accounts, to choose which one pays a credit; none while there is no choice.
  List<CreditAccount> get _accounts {
    final org = ref.watch(venueAccessProvider(widget.venueId)).valueOrNull?.venue.organisationId;
    final all = org == null ? null : ref.watch(creditReportSettingsProvider(org)).valueOrNull?.accounts;
    return all != null && all.length > 1 ? all : const [];
  }

  /// Some of it is on credit and not paid yet.
  bool get _owed => !_settled && _method == PaymentMethod.credit;

  bool get _editing => widget.expense != null;

  @override
  void dispose() {
    for (final c in [_amount, _paidTo, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final valid = _form.currentState!.validate();
    if (_category == null) setState(() => _pickCategory = true);
    if (!valid || _category == null) return;
    final details = ExpenseDetails(
      spentOn: _on,
      category: _category!,
      amount: int.parse(_amount.text.trim()),
      method: _method,
      paidTo: _paidTo.text,
      note: _note.text,
      credit: _terms,
    );
    setState(() => _saving = true);
    final ok = await runAction(context, () async {
      final id = await ref.read(gymMoneyRepositoryProvider).saveExpense(widget.venueId, details, expenseId: widget.expense?.id);
      if (_owed && _account != widget.expense?.creditAccountId) {
        await ref.read(paymentRepositoryProvider).setExpenseAccount(id, _account);
      }
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) return;
    showFeedback(context, _editing ? 'Saved' : 'Expense added');
    Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final sure = await confirmAction(
      context,
      title: 'Delete this expense?',
      message: '${widget.expense!.category.label}, ${formatNu(widget.expense!.amount)} on ${formatDate(widget.expense!.spentOn)}. '
          '${widget.expense!.splitId == null ? '' : 'It is part of a split payment: every part goes. '}It stays in the activity log.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!sure || !mounted) return;
    final ok = await runAction(context, () => ref.read(gymMoneyRepositoryProvider).deleteExpense(widget.expense!.id));
    if (ok && mounted) Navigator.pop(context, true);
  }

  /// Pays what is owed for it.
  Future<void> _settle() async {
    final e = widget.expense!;
    final paid = await showSettleCreditDialog(context, paymentId: e.id, amount: e.amount, who: e.paidTo, payable: true);
    if (paid && mounted) Navigator.pop(context, true);
  }

  Widget _voucher(GymExpense e) {
    final place = ref.watch(venueAccessProvider(widget.venueId)).valueOrNull?.venue.name ?? 'Health Pro';
    return PrintReceiptButton(receipt: () => expenseVoucher(place, e));
  }

  /// A line kept in step where it came from: shown, not changed.
  Widget _kept(BuildContext context, GymExpense e) {
    final brand = context.brand;
    Widget line(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 96, child: Text(label, style: TextStyle(color: brand.muted))),
            Expanded(child: Text(value, style: TextStyle(fontWeight: FontWeight.w600, color: brand.ink))),
          ]),
        );
    return AppDialog(
      icon: _iconOf(e.category),
      title: Text(e.category.label),
      subtitle: e.source!.label,
      content: SizedBox(
        width: 480,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: brand.highlight.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.lock_outline_rounded, size: 18, color: brand.readable(brand.highlight)),
              const SizedBox(width: 10),
              Expanded(child: Text(e.source!.keptBy!, style: TextStyle(color: brand.ink, fontSize: 13))),
            ]),
          ),
          const SizedBox(height: 10),
          line('Day', formatDate(e.spentOn)),
          line('Amount', formatNu(e.amount)),
          line('Paid with', e.methodText),
          for (final a in e.assets)
            line(formatNu(a.amount), '${a.quantity > 1 ? '${a.quantity} × ' : ''}${a.asset} · '
                '${a.gone ? 'lost or written off: what was left of it' : '${percentText(a.rate)} a year'}'),
          if (e.voucherNo != null) line('Voucher', receiptNumber(e.voucherNo!)),
          if (e.paidTo != null) line('Paid to', e.paidTo!),
          if (e.note != null && e.isMoney) line('Note', e.note!),
        ]),
      ),
      actions: [if (e.isMoney) _voucher(e), FilledButton(onPressed: () => Navigator.pop(context, false), child: const Text('Close'))],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.expense?.locked ?? false) return _kept(context, widget.expense!);
    final today = BhutanTime.today();
    final brand = context.brand;
    Widget label(String text) => Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text(text, style: TextStyle(fontWeight: FontWeight.w600, color: brand.ink)),
        );
    return AppDialog(
      icon: Icons.account_balance_wallet_outlined,
      title: Text(_editing ? 'Expense' : 'New expense'),
      subtitle: widget.expense?.voucherNo == null ? null : 'Voucher ${receiptNumber(widget.expense!.voucherNo!)}',
      content: SizedBox(
        width: 520,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DateField(
                  label: 'Day it was spent',
                  value: _on,
                  required: true,
                  firstDate: DateTime(today.year - 2),
                  lastDate: today,
                  onChanged: (d) => setState(() => _on = d ?? _on),
                ),
                label('What it was for *'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in ExpenseCategory.typed)
                      ChoiceChip(
                        avatar: Icon(_iconOf(c), size: 16),
                        label: Text(c.label),
                        selected: _category == c,
                        onSelected: (_) => setState(() {
                          _category = c;
                          _pickCategory = false;
                        }),
                      ),
                  ],
                ),
                if (_pickCategory)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('Choose what it was for', style: TextStyle(color: brand.danger, fontSize: 12)),
                  ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _amount,
                  enabled: !_settled,
                  onChanged: (_) => setState(() {}),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Amount *', prefixText: 'Nu. '),
                  validator: (v) => Validators.wholeNumber(v, min: 1, max: 10000000),
                ),
                label('Paid with'),
                if (_settled)
                  FormHint('On credit, paid ${formatDate(BhutanTime.toBhutan(widget.expense!.creditPaidAt!))} by '
                      '${(widget.expense!.creditPaidMethod ?? PaymentMethod.other).label}. The amount and how it was paid stay as they are.')
                else
                  PaidWithFields(
                    total: int.tryParse(_amount.text.trim()) ?? 0,
                    method: _method,
                    dueOn: widget.expense?.dueOn,
                    canSplit: !_editing,
                    onChanged: (method, terms) => setState(() {
                      _method = method;
                      _terms = terms;
                    }),
                  ),
                if (_owed && _accounts.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  CreditAccountField(
                    label: 'Bank account to pay it from',
                    none: 'The account expenses use',
                    accounts: _accounts,
                    value: _account,
                    onChanged: _saving ? null : (v) => setState(() => _account = v),
                  ),
                ],
                const SizedBox(height: 14),
                TextFormField(
                  controller: _paidTo,
                  maxLength: 100,
                  decoration: InputDecoration(
                      labelText: _method == PaymentMethod.credit ? 'Owed to *' : 'Paid to', hintText: 'The landlord, a trainer, a shop...'),
                  validator: (v) =>
                      _method == PaymentMethod.credit && (v ?? '').trim().isEmpty ? 'Say who is to be paid' : null,
                ),
                TextFormField(
                  controller: _note,
                  maxLength: 500,
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Note', hintText: 'November rent, new dumbbells...'),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (_editing) _voucher(widget.expense!),
        if (widget.expense?.isOwed ?? false) TextButton(onPressed: _saving ? null : _settle, child: const Text('Mark as paid')),
        if (_editing)
          TextButton(
            onPressed: _saving ? null : _delete,
            style: TextButton.styleFrom(foregroundColor: brand.danger),
            child: const Text('Delete'),
          ),
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_editing ? 'Save' : 'Add')),
      ],
    );
  }
}
