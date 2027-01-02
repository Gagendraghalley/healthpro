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
      ExpenseCategory.goods => Icons.shopping_basket_outlined,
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
                // Membership fees can have GST in them too, counter or not.
                data: (payments) => AsyncValueView<List<GstMonth>>(
                  value: ref.watch(gymGstProvider(id)),
                  onRetry: () => ref.invalidate(gymGstProvider(id)),
                  data: (gst) => !counterOn
                      ? _content(context, access, expenses, payments, gst, today, wide)
                      : AsyncValueView<List<Payment>>(
                          value: ref.watch(venuePaymentsProvider(counterQuery)),
                          onRetry: () => ref.invalidate(venuePaymentsProvider(counterQuery)),
                          data: (sales) => _content(context, access, expenses, [...payments, ...sales], gst, today, wide),
                        ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _content(
      BuildContext context, VenueAccess access, List<GymExpense> expenses, List<Payment> payments, List<GstMonth> gst, DateTime today, bool wide) {
    final brand = context.brand;
    final months = moneyByMonth(payments, expenses, today, gst: gst);
    final tax = gst.where((g) => g.month == _month).firstOrNull;
    final month = months.firstWhere((m) => m.month == _month, orElse: () => months.last);
    final first = months.first.month;
    final thisMonth = DateTime(today.year, today.month);
    // The month before, for the trends: only its same days while this month goes on.
    final last = DateTime(_month.year, _month.month - 1);
    final goingOn = _month == thisMonth;
    bool sameDays(DateTime d) => !goingOn || d.day <= today.day;
    final before = last.isBefore(first)
        ? null
        : moneyByMonth([for (final p in payments) if (sameDays(BhutanTime.toBhutan(p.createdAt))) p],
                [for (final e in expenses) if (sameDays(e.spentOn)) e], today, gst: gst)
            .firstWhere((m) => m.month == last);
    final against = 'Against ${goingOn ? 'the same days of ' : ''}${formatMonth(last)}';
    final shown = [for (final m in months) if (!m.month.isAfter(_month)) m];
    List<num> line(int Function(MonthMoney) of) => [for (final m in shown.skip(shown.length > 6 ? shown.length - 6 : 0)) of(m)];
    final spent = spentByCategory(expenses, _month);
    final list = expenses.where((e) => e.spentOn.year == _month.year && e.spentOn.month == _month.month).toList();
    // Each card is the summary; a tap shows all that's behind it.
    void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);

    // Depreciation and the cost of stock: expenses no money was paid for.
    final noMoney = [for (final e in list) if (!e.isMoney) e];

    final picker = Container(
      decoration: BoxDecoration(
          color: ConsoleInk.of(context).card, borderRadius: BorderRadius.circular(14), border: Border.all(color: brand.glassBorder)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Month before',
            onPressed: _month.isAfter(first) ? () => setState(() => _month = DateTime(_month.year, _month.month - 1)) : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          // As wide for May as for September, so the arrows stay put.
          SizedBox(
            width: 132,
            child: Text(formatMonth(_month), textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, color: brand.ink)),
          ),
          IconButton(
            tooltip: 'Month after',
            onPressed: _month.isBefore(thisMonth) ? () => setState(() => _month = DateTime(_month.year, _month.month + 1)) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(gymExpensesProvider(widget.venueId));
        ref.invalidate(gymGstProvider(widget.venueId));
        ref.invalidate(venuePaymentsProvider(_paymentsQuery(today)));
        ref.invalidate(venuePaymentsProvider(_paymentsQuery(today, counterModuleKey)));
      },
      child: ListView(
        padding: pagePadding(context, bottom: 40),
        children: [
          PageActions(
            text: 'What came in, what was spent and what is left, month by month.',
            children: [
              ExportButton(
                compact: !wide,
                label: 'Export expenses',
                fileName: '${access.venue.name} expenses ${isoDateOf(today)}',
                load: () async => expensesSheet(expenses),
              ),
              PageShortcuts(
                group: PageShortcuts.ownPage,
                shortcuts: [PageShortcut(gymAddKey, 'Add expense', _edit)],
                child: FilledButton.icon(
                  onPressed: _edit,
                  style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: ShortcutLabel('Add expense', gymAddKey.label),
                ),
              ),
            ],
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 4,
            children: [
              picker,
              ButtonShortcut(
                'H',
                label: 'How it is counted',
                child: TextButton.icon(
                  onPressed: () => details(const _HowItIsCounted()),
                  icon: const Icon(Icons.help_outline_rounded, size: 18),
                  label: ShortcutLabel('How it is counted', 'H'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ConsoleCells(
            columns: wide ? 3 : 1,
            spacing: 16,
            children: [
              PosStat(
                icon: Icons.payments_outlined,
                value: formatNu(month.income),
                count: month.income,
                format: (v) => formatNu(v.round()),
                label: 'Payments in',
                trailing: before == null ? null : ConsoleTrend.between(month.income, before.income, tooltip: against),
                spark: line((m) => m.income),
                note: tax == null || tax.charged == 0 ? formatMonth(_month) : 'Incl. ${formatNu(tax.charged)} GST',
                onTap: () => details(_PaymentsDetails(month: month, payments: paymentsIn(payments, _month))),
              ),
              PosStat(
                icon: Icons.receipt_long_outlined,
                value: formatNu(month.expenses),
                count: month.expenses,
                format: (v) => formatNu(v.round()),
                label: 'Expenses',
                trailing: before == null ? null : ConsoleTrend.between(month.expenses, before.expenses, moreIsWorse: true, tooltip: against),
                spark: line((m) => m.expenses),
                note: 'Direct ${formatNu(spentOfKind(spent, ExpenseKind.direct).$2)} · Indirect ${formatNu(spentOfKind(spent, ExpenseKind.indirect).$2)}',
                onTap: () => details(_ExpensesDetails(
                    month: month, expenses: list, onOpen: _edit, onPayables: () => context.push(GymRoutes.payablesFor(widget.venueId)))),
              ),
              PosStat(
                icon: month.profit < 0 ? Icons.trending_down_rounded : Icons.trending_up_rounded,
                value: month.profit < 0 ? '- ${formatNu(-month.profit)}' : formatNu(month.profit),
                label: month.profit < 0 ? 'Loss' : 'Profit',
                // A month's GST is only known whole.
                trailing: before == null || goingOn && (before.gst != 0 || month.gst != 0)
                    ? null
                    : ConsoleTrend.between(month.profit, before.profit, tooltip: against),
                spark: line((m) => m.profit),
                note: month.income == 0 ? 'No payments in ${formatMonth(_month)}' : month.profit < 0 ? 'More spent than came in' : '${(month.profit * 100 / month.income).round()}% of payments kept${month.gst > 0 ? ', GST left out' : ''}',
                onTap: () => details(_ProfitDetails(
                  month: month,
                  months: months,
                  payments: paymentsIn(payments, _month),
                  spent: spent,
                  tax: tax,
                )),
              ),
            ],
          ),
          if (month.gst != 0) ...[const SizedBox(height: 14), _Explain(_gstText(tax!), icon: Icons.percent_rounded)],
          if (noMoney.isNotEmpty) ...[
            const SizedBox(height: 14),
            _Explain(_noMoneyText(noMoney)),
          ],
          const SizedBox(height: 6),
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
                  SectionCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _GroupHeader(title: title, note: note, amount: group.fold(0, (sum, e) => sum + e.amount)),
                        PagedList(
                          key: ValueKey('$_month $title'),
                          items: group.indexed.toList(),
                          builder: (context, page) => Column(
                            children: [
                              for (final (i, e) in page) ...[
                                const Divider(height: 1),
                                SerialRow(serial: i + 1, child: _ExpenseRow(expense: e, onTap: () => _edit(e))),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
            ],
            second: [
              const SectionTitle('Expenses by category'),
              SectionCard(
                padding: const EdgeInsets.all(16),
                child: spent.isEmpty
                    ? Text('Nothing spent in ${formatMonth(_month)}.', style: TextStyle(color: brand.muted))
                    : Column(
                        children: [
                          for (final kind in ExpenseKind.values)
                            for (final (i, (category, amount)) in spentOfKind(spent, kind).$1.indexed) ...[
                              if (i == 0) _GroupTitle(title: kind.label, amount: spentOfKind(spent, kind).$2),
                              DetailShare(
                                icon: _iconOf(category),
                                label: category.label,
                                value: formatNu(amount),
                                share: DetailShare.of(amount, month.expenses),
                                color: brand.accent,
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
                    const Divider(height: 9),
                    _MonthLine(
                      name: 'Total',
                      month: MonthMoney(
                        month: months.last.month,
                        income: months.fold(0, (sum, m) => sum + m.income),
                        expenses: months.fold(0, (sum, m) => sum + m.expenses),
                        gst: months.fold(0, (sum, m) => sum + m.gst),
                      ),
                    ),
                    if (months.any((m) => m.gst != 0))
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                        child: Text('Payments in have GST in them; the profit leaves it out (${_signedNu(months.fold(0, (sum, m) => sum + m.gst))} in all).',
                            style: TextStyle(color: brand.muted, fontSize: 12.5, height: 1.35)),
                      ),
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
/// and the assets and stock whose cost is counted later.
List<(String, String?, List<GymExpense>)> _groupsOf(List<GymExpense> list) => [
      for (final kind in ExpenseKind.values) (kind.label, null, [for (final e in list) if (!e.spread && e.category.kind == kind) e]),
      ('Assets and stock bought', 'Paid for, but not counted in this month\'s expenses: assets count a little each month as depreciation, stock when it is sold or used.', [for (final e in list) if (e.spread) e]),
    ].where((g) => g.$3.isNotEmpty).toList();

/// Why the month's profit isn't simply payments in less expenses.
String _gstText(GstMonth g) => [
      if (g.charged > 0) '${formatNu(g.charged)} of the payments in is GST. It is owed to the tax office, so it is not in the profit.',
      if (g.claimed > 0) '${formatNu(g.claimed)} of GST claimed back on purchases is put back.',
    ].join(' ');

/// Why some of the month's expenses, [lines], took no money out.
String _noMoneyText(List<GymExpense> lines) {
  int of(ExpenseCategory c) => lines.where((e) => e.category == c).fold(0, (sum, e) => sum + e.amount);
  final (worn, goods) = (of(ExpenseCategory.depreciation), of(ExpenseCategory.goods));
  final total = '${formatNu(worn + goods)} of the expenses is not money paid out:';
  if (goods == 0) return '$total it is value the assets lost (depreciation).';
  if (worn == 0) return '$total it is what the stock sold, used or lost had cost.';
  return '$total ${formatNu(worn)} is value the assets lost (depreciation), and ${formatNu(goods)} is what the stock sold, used or lost had cost.';
}

/// Something to know about the figures, in plain words, on a soft band.
class _Explain extends StatelessWidget {
  final String text;
  final IconData icon;

  const _Explain(this.text, {this.icon = Icons.info_outline_rounded});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: brand.highlight.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: brand.highlight.withValues(alpha: 0.16)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: brand.readable(brand.highlight)),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: TextStyle(color: brand.ink, fontSize: 13, height: 1.4))),
      ]),
    );
  }
}

/// The top of a section's card: its name, what it adds up to, and a [note].
class _GroupHeader extends StatelessWidget {
  final String title;
  final String? note;
  final int amount;

  const _GroupHeader({required this.title, required this.amount, this.note});

  @override
  Widget build(BuildContext context) => Container(
        color: ConsoleInk.of(context).tint,
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
        child: _GroupTitle(title: title, note: note, amount: amount),
      );
}

/// A section's name and what it adds up to.
class _GroupTitle extends StatelessWidget {
  final String title;
  final String? note;
  final int amount;

  const _GroupTitle({required this.title, required this.amount, this.note});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final style = TextStyle(fontWeight: FontWeight.w800, color: brand.ink, fontFeatures: const [FontFeature.tabularFigures()]);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Expanded(child: Text(title, style: style)), Text(formatNu(amount), style: style)]),
        if (note != null)
          Padding(padding: const EdgeInsets.only(top: 2), child: Text(note!, style: TextStyle(color: brand.muted, fontSize: 12.5, height: 1.35))),
      ]),
    );
  }
}

/// '2026-11-18'.
String isoDateOf(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// 'Dec 2026'.
String _shortMonth(DateTime m) => '${formatMonth(m).substring(0, 3)} ${m.year}';

/// One month in the 12-month table: in, out, and what's left.
class _MonthLine extends StatelessWidget {
  final MonthMoney? month;

  /// In place of the month's own name ('Total').
  final String? name;
  final bool selected;
  final VoidCallback? onTap;

  const _MonthLine({required this.month, this.name, this.selected = false, this.onTap});

  static Widget heading(BuildContext context) => const _MonthLine(month: null);

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final m = month;
    final style = m == null ? TextStyle(color: brand.muted, fontSize: 12, fontWeight: FontWeight.w700) : const TextStyle(fontSize: 13.5);
    Widget cell(String text, {Color? color, bool bold = false}) => Expanded(
          flex: bold ? 4 : 3,
          // One line always: a long amount shrinks a little on a phone.
          child: Padding(
            padding: const EdgeInsets.only(left: 8),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(text,
                  style: style.copyWith(
                      color: color, fontWeight: bold ? FontWeight.w700 : null, fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ),
        );
    final profit = m?.profit ?? 0;
    return InkWell(
      onTap: onTap,
      child: Container(
        color: selected ? brand.highlight.withValues(alpha: 0.08) : null,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Expanded(flex: 3, child: Text(m == null ? 'Month' : name ?? _shortMonth(m.month),
                    maxLines: 1, style: name == null && !selected ? style : style.copyWith(fontWeight: FontWeight.w700))),
            cell(m == null ? 'Payments in' : formatNu(m.income)),
            cell(m == null ? 'Expenses' : formatNu(m.expenses)),
            cell(m == null ? 'Profit' : (profit < 0 ? '- ${formatNu(-profit)}' : formatNu(profit)),
                color: m == null ? null : (profit == 0 ? brand.muted : brand.readable(profit < 0 ? brand.danger : brand.success)), bold: true),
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
    final owed = e.isOwed;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: LayoutBuilder(builder: (context, box) {
          // How it was paid has its own column when there's room, else it's in the line under the name.
          final wide = box.maxWidth >= 520;
          final sub = [
            formatDate(e.spentOn),
            if (e.source != null) e.source!.label,
            if (e.paidTo != null) e.paidTo!,
            if (!wide) e.methodText,
            if (e.note != null) e.note!,
          ].join(' · ');
          final tone = owed ? brand.readable(brand.warning) : brand.muted;
          return Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: brand.accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(11)),
                child: Icon(_iconOf(e.category), size: 19, color: brand.readable(brand.accent)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.category.label, style: TextStyle(fontWeight: FontWeight.w600, color: brand.ink)),
                    const SizedBox(height: 1),
                    Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.muted, fontSize: 12.5)),
                  ],
                ),
              ),
              if (wide) ...[
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: tone.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
                  child: Text(e.methodText, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tone)),
                ),
              ],
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: BoxConstraints(minWidth: wide ? 96 : 0),
                child: Text(formatNu(e.amount),
                    textAlign: TextAlign.end,
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: owed ? brand.readable(brand.warning) : brand.ink,
                        fontFeatures: const [FontFeature.tabularFigures()])),
              ),
              Icon(Icons.chevron_right_rounded, size: 20, color: brand.muted),
            ],
          );
        }),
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
  late final _amount = MoneyController(text: _old == null ? '' : '${_old.amount}');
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
      amount: _amount.amount!,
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
    final paid = await showSettleCreditDialog(context, paymentId: e.id, amount: e.amount, who: e.paidTo, dueOn: e.dueOn, payable: true);
    if (paid && mounted) Navigator.pop(context, true);
  }

  Widget _voucher(GymExpense e) {
    final place = ref.watch(venueAccessProvider(widget.venueId)).valueOrNull?.venue.name ?? 'Health Pro';
    return PrintReceiptButton(receipt: () => expenseVoucher(place, e));
  }

  @override
  Widget build(BuildContext context) {
    if (widget.expense?.locked ?? false) return _KeptDetails(expense: widget.expense!, voucher: _voucher(widget.expense!));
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
                    total: _amount.amount ?? 0,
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
        if (widget.expense?.isOwed ?? false) ButtonShortcut(
          'Y',
          label: 'Mark as paid',
          child: TextButton(onPressed: _saving ? null : _settle, child: ShortcutLabel('Mark as paid', 'Y')),
        ),
        if (_editing)
          ButtonShortcut.remove(
            label: 'Delete',
            child: TextButton(
              onPressed: _saving ? null : _delete,
              style: TextButton.styleFrom(foregroundColor: brand.danger),
              child: ShortcutLabel('Delete', WindowKeys.remove.label),
            ),
          ),
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton(_editing ? 'Save' : 'Add', onPressed: _saving ? null : _save),
      ],
    );
  }
}
