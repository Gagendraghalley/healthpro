part of 'expenses_screen.dart';

// What's behind each card of Expenses & profit: the card is the month's
// summary, a tap opens the whole of it.

IconData _methodIcon(PaymentMethod m) => switch (m) {
      PaymentMethod.cash => Icons.payments_outlined,
      PaymentMethod.bank => Icons.account_balance_outlined,
      PaymentMethod.other => Icons.more_horiz_rounded,
      PaymentMethod.credit => Icons.schedule_rounded,
    };

/// Where a payment came from, as the payments book names it.
String _sourceOf(Payment p) => switch (p.moduleKey) {
      gymModuleKey => 'Memberships',
      counterModuleKey => 'Counter sales',
      _ => 'Other',
    };

IconData _sourceIcon(String source) => switch (source) {
      'Memberships' => Icons.card_membership_outlined,
      'Counter sales' => Icons.point_of_sale_outlined,
      _ => Icons.more_horiz_rounded,
    };

String _signedNu(int amount) => amount < 0 ? '- ${formatNu(-amount)}' : formatNu(amount);

String _plural(int n, String one) => '$n ${n == 1 ? one : '${one}s'}';

/// [items] added up by [key]: (key, amount, how many), the largest first.
List<(K, int, int)> _totalsBy<T, K>(Iterable<T> items, K Function(T) key, int Function(T) amount) {
  final sums = <K, (int, int)>{};
  for (final item in items) {
    final (sum, count) = sums[key(item)] ?? (0, 0);
    sums[key(item)] = (sum + amount(item), count + 1);
  }
  return [for (final e in sums.entries) (e.key, e.value.$1, e.value.$2)]..sort((a, b) => b.$2.compareTo(a.$2));
}

/// A month's payments in: the figures, where they came from, how they were
/// paid, and every payment.
class _PaymentsDetails extends StatelessWidget {
  final MonthMoney month;

  /// The month's, as [paymentsIn] gives them.
  final List<Payment> payments;

  const _PaymentsDetails({required this.month, required this.payments});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final total = month.income;
    final owed = payments.where((p) => p.isOwed).fold(0, (sum, p) => sum + p.amount);
    final sources = _totalsBy(payments, _sourceOf, (p) => p.amount);
    final methods = _totalsBy(payments, (p) => p.method, (p) => p.amount);
    return DetailsDialog(
      icon: Icons.payments_outlined,
      color: brand.success,
      title: 'Payments in',
      subtitle: formatMonth(month.month),
      children: [
        DetailFacts([
          (formatNu(total), 'In all'),
          ('${payments.length}', payments.length == 1 ? 'Payment' : 'Payments'),
          (payments.isEmpty ? '–' : formatNu((total / payments.length).round()), 'On average'),
        ]),
        if (owed > 0) DetailNote(icon: Icons.schedule_rounded, text: '${formatNu(owed)} of it was sold on credit and is still owed.'),
        if (payments.isEmpty)
          DetailEmpty('No payments in ${formatMonth(month.month)}.')
        else ...[
          const DetailHeading('Where it came from'),
          for (final (source, amount, count) in sources)
            DetailShare(
                icon: _sourceIcon(source),
                label: source,
                note: _plural(count, 'payment'),
                value: formatNu(amount),
                share: DetailShare.of(amount, total),
                color: brand.success),
          const DetailHeading('How it was paid'),
          for (final (method, amount, count) in methods)
            DetailShare(
                icon: _methodIcon(method),
                label: method.label,
                note: _plural(count, 'payment'),
                value: formatNu(amount),
                share: DetailShare.of(amount, total),
                color: brand.success),
          const DetailHeading('Every payment', trailing: 'Latest first'),
          DetailRows([for (final p in payments) _PaymentLine(payment: p)]),
        ],
      ],
    );
  }
}

/// A month's expenses: the figures, what they went on, how they were paid,
/// and every expense, which opens to change it ([onOpen]).
class _ExpensesDetails extends StatelessWidget {
  final MonthMoney month;
  final List<GymExpense> expenses;
  final void Function(GymExpense) onOpen;

  /// Opens Payables, when some of it is still owed.
  final VoidCallback onPayables;

  const _ExpensesDetails({required this.month, required this.expenses, required this.onOpen, required this.onPayables});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final total = month.expenses;
    // Assets whose cost is spread as depreciation aren't in the total; depreciation is, but no money paid it.
    final counted = [for (final e in expenses) if (!e.spread) e];
    final spread = expenses.where((e) => e.spread).fold(0, (sum, e) => sum + e.amount);
    final categories = _totalsBy(counted, (e) => e.category, (e) => e.amount);
    final money = [for (final e in expenses) if (e.isMoney) e];
    final paid = money.fold(0, (sum, e) => sum + e.amount);
    final methods = _totalsBy(money, (e) => e.method, (e) => e.amount);
    int of(ExpenseKind kind) => counted.where((e) => e.category.kind == kind).fold(0, (sum, e) => sum + e.amount);
    final owed = expenses.where((e) => e.isOwed).fold(0, (sum, e) => sum + e.amount);
    final latest = [...expenses]..sort((a, b) => b.spentOn.compareTo(a.spentOn));
    return DetailsDialog(
      icon: Icons.receipt_long_outlined,
      color: brand.danger,
      title: 'Expenses',
      subtitle: formatMonth(month.month),
      actions: owed == 0
          ? null
          : [
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  onPayables();
                },
                child: const Text('Open Payables'),
              ),
              FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
            ],
      children: [
        DetailFacts([
          (formatNu(total), 'In all'),
          for (final kind in ExpenseKind.values) (formatNu(of(kind)), kind.short),
        ]),
        if (owed > 0) DetailNote(icon: Icons.schedule_rounded, text: '${formatNu(owed)} of it was bought on credit and is still to be paid.'),
        if (spread > 0)
          DetailNote(
              icon: Icons.trending_down_rounded,
              text: '${formatNu(spread)} of assets bought is not in the total: it is counted month by month as depreciation.'),
        if (expenses.isEmpty)
          DetailEmpty('Nothing spent in ${formatMonth(month.month)}.')
        else ...[
          for (final kind in ExpenseKind.values)
            if (of(kind) > 0) ...[
              DetailHeading(kind.label, trailing: formatNu(of(kind))),
              for (final (category, amount, count) in categories)
                if (category.kind == kind)
                  DetailShare(
                      icon: _iconOf(category),
                      label: category.label,
                      note: category == ExpenseCategory.depreciation ? 'What the assets lost in value' : _plural(count, 'expense'),
                      value: formatNu(amount),
                      share: DetailShare.of(amount, total),
                      color: brand.danger),
            ],
          if (methods.isNotEmpty) const DetailHeading('How it was paid'),
          for (final (method, amount, count) in methods)
            DetailShare(
                icon: _methodIcon(method),
                label: method.label,
                note: _plural(count, 'expense'),
                value: formatNu(amount),
                share: DetailShare.of(amount, paid),
                color: brand.danger),
          const DetailHeading('Every expense', trailing: 'Tap one to open it'),
          DetailRows([
            for (final e in latest)
              _ExpenseRow(
                expense: e,
                onTap: () {
                  Navigator.pop(context);
                  onOpen(e);
                },
              ),
          ]),
        ],
      ],
    );
  }
}

/// A month's profit (or loss): how it adds up, payments in less expenses, and
/// the month next to the last 12.
class _ProfitDetails extends StatelessWidget {
  final MonthMoney month;

  /// The last 12 months, oldest first ([moneyByMonth]).
  final List<MonthMoney> months;

  /// The month's payments ([paymentsIn]) and what it spent on ([spentByCategory]).
  final List<Payment> payments;
  final List<(ExpenseCategory, int)> spent;

  const _ProfitDetails({required this.month, required this.months, required this.payments, required this.spent});

  static const _letters = ['J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'];

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final profit = month.profit;
    final loss = profit < 0;
    final color = loss ? brand.danger : brand.success;
    final at = months.indexWhere((m) => m.month == month.month);
    final before = at > 0 ? months[at - 1] : null;
    final change = before == null ? 0 : profit - before.profit;
    final kept = months.fold(0, (sum, m) => sum + m.profit);
    final best = months.reduce((a, b) => b.profit > a.profit ? b : a);
    final sources = _totalsBy(payments, _sourceOf, (p) => p.amount);
    return DetailsDialog(
      icon: loss ? Icons.trending_down_rounded : Icons.trending_up_rounded,
      color: color,
      title: loss ? 'Loss' : 'Profit',
      subtitle: formatMonth(month.month),
      children: [
        DetailFacts([
          (_signedNu(profit), loss ? 'Loss' : 'Profit'),
          (month.income == 0 ? '–' : '${(profit * 100 / month.income).round()}%', 'Of payments kept'),
          if (before == null)
            ('–', 'No month before to compare')
          else
            (
              formatNu(change.abs()),
              change == 0
                  ? 'Same as ${formatMonth(before.month)}'
                  : '${change > 0 ? 'More' : 'Less'} than ${formatMonth(before.month)}',
            ),
        ]),
        const DetailHeading('How it adds up'),
        DetailBox([
          DetailLine('Payments in', _signedNu(month.income), bold: true),
          for (final (source, amount, count) in sources) DetailLine(source, _signedNu(amount), note: _plural(count, 'payment'), indent: true),
          for (final kind in ExpenseKind.values) ...[
            DetailLine(kind.label, _signedNu(-spentOfKind(spent, kind).$2), bold: true),
            for (final (category, amount) in spentOfKind(spent, kind).$1) DetailLine(category.label, _signedNu(-amount), indent: true),
            if (kind == ExpenseKind.direct)
              DetailLine('Left after direct expenses', _signedNu(month.income - spentOfKind(spent, kind).$2), note: 'Gross profit', bold: true),
          ],
          const Divider(height: 14),
          DetailLine(loss ? 'Loss' : 'Profit', _signedNu(profit), bold: true, total: true, color: brand.readable(color)),
        ]),
        const DetailHeading('The last 12 months'),
        DetailBars(
          bars: [for (final m in months) (label: _letters[m.month.month - 1], tip: '${formatMonth(m.month)}: ${_signedNu(m.profit)}', value: m.profit)],
          selected: at < 0 ? null : at,
          color: brand.success,
          downColor: brand.danger,
          empty: 'No money in or out in these months.',
        ),
        const SizedBox(height: 14),
        DetailFacts([
          (_signedNu(kept), kept < 0 ? 'Lost in all' : 'Kept in all'),
          (_signedNu((kept / months.length).round()), 'A month, on average'),
          (_signedNu(best.profit), 'Best: ${formatMonth(best.month)}'),
        ]),
      ],
    );
  }
}

/// One payment: who, when, from where, its receipt and how it was paid.
class _PaymentLine extends StatelessWidget {
  final Payment payment;

  const _PaymentLine({required this.payment});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final p = payment;
    final name = (p.payerName ?? '').trim();
    final reference = (p.reference ?? '').trim();
    final sub = [
      formatMoment(p.createdAt),
      p.moduleKey == counterModuleKey ? 'Counter' : 'Membership',
      if (p.receiptNo != null) 'Receipt ${p.receiptNo}',
      p.method.label,
      if (p.method == PaymentMethod.credit)
        p.creditPaidAt == null
            ? (p.isOwed ? 'Still owed${p.dueOn == null ? '' : ', ${creditDueText(p.dueOn)}'}' : 'On credit')
            : 'Paid ${formatShortDate(BhutanTime.toBhutan(p.creditPaidAt!))}'
                '${p.creditPaidMethod == null ? '' : ' by ${p.creditPaidMethod!.label}'}',
      if (reference.isNotEmpty) 'Ref. $reference',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: brand.success.withValues(alpha: 0.1),
            child: Icon(_methodIcon(p.method), size: 18, color: brand.readable(brand.success)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name.isEmpty ? 'Walk-in' : name,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: ink.heading)),
                Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.muted, fontSize: 12.5)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(formatNu(p.amount),
              style: TextStyle(fontWeight: FontWeight.w700, color: p.isOwed ? brand.readable(brand.warning) : ink.heading)),
        ],
      ),
    );
  }
}
