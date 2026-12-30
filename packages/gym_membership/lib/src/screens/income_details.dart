part of 'staff_screens.dart';

// What's behind each card of Payments & income: the card is the period's
// summary, a tap opens the whole of it. A payment opens its receipt, as in
// the table.

const _shortDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Rows listed at most in one list; the export has the rest.
const _listed = 200;

String _count(int n, String one, String many) => '$n ${n == 1 ? one : many}';

/// The Bhutan day of [p].
DateTime _paidOn(Payment p) => BhutanTime.dateOnly(BhutanTime.toBhutan(p.createdAt));

String _sourceOf(Payment p) => p.moduleKey == counterModuleKey ? 'Counter sales' : 'Memberships';

/// Who paid, as the table says it.
String _who(Payment p) {
  final name = (p.payerName ?? '').trim();
  return name.isNotEmpty ? name : (p.moduleKey == counterModuleKey ? 'Walk-in' : 'Member');
}

int _sum(Iterable<Payment> payments) => payments.fold(0, (s, p) => s + p.amount);

/// '+12%' or '-8%' (of [before]); null with nothing to compare.
String? _changeText(int now, int before) => before == 0 ? null : '${now >= before ? '+' : ''}${((now - before) * 100 / before).round()}%';

IconData _methodIcon(PaymentMethod m) => switch (m) {
      PaymentMethod.cash => Icons.payments_outlined,
      PaymentMethod.mbob => Icons.qr_code_2_rounded,
      PaymentMethod.bank => Icons.account_balance_outlined,
      PaymentMethod.other => Icons.more_horiz_rounded,
      PaymentMethod.credit => Icons.schedule_rounded,
    };

/// '6 AM'.
String _hourName(int h) => '${h % 12 == 0 ? 12 : h % 12} ${h % 24 < 12 ? 'AM' : 'PM'}';

/// What [_timeBars] cuts the period into, as a heading.
String _barsHeading(_IncomePeriod kind, DateTime from, DateTime to) => kind == _IncomePeriod.daily
    ? 'Hour by hour'
    : BhutanTime.daysBetween(from, to) < 62
        ? 'Day by day'
        : 'Month by month';

/// [payments] over the period [from]..[to]: hour by hour for a day, day by
/// day up to two months, else month by month; the money, or how many when
/// [counting].
List<DetailBar> _timeBars(List<Payment> payments, _IncomePeriod kind, DateTime from, DateTime to, {bool counting = false}) {
  String say(Iterable<Payment> part) => counting ? _count(part.length, 'payment', 'payments') : formatNu(_sum(part));
  int measure(Iterable<Payment> part) => counting ? part.length : _sum(part);
  if (kind == _IncomePeriod.daily) {
    final hours = [for (final p in payments) BhutanTime.toBhutan(p.createdAt).hour];
    var first = 6, last = 21;
    for (final h in hours) {
      if (h < first) first = h;
      if (h > last) last = h;
    }
    return [
      for (var h = first; h <= last; h++)
        () {
          final part = payments.where((p) => BhutanTime.toBhutan(p.createdAt).hour == h);
          return (
            label: h % 3 == 0 ? '${h % 12 == 0 ? 12 : h % 12}${h < 12 ? 'a' : 'p'}' : '',
            tip: '${_hourName(h)} – ${_hourName(h + 1)}: ${say(part)}',
            value: measure(part),
          );
        }(),
    ];
  }
  final days = BhutanTime.daysBetween(from, to) + 1;
  if (days <= 62) {
    return [
      for (var i = 0; i < days; i++)
        () {
          final day = DateTime(from.year, from.month, from.day + i);
          final part = payments.where((p) => _paidOn(p) == day);
          return (
            label: days <= 7 ? _shortDays[day.weekday - 1] : (day.day == 1 || day.day % 5 == 0 ? '${day.day}' : ''),
            tip: '${formatShortDate(day)}: ${say(part)}',
            value: measure(part),
          );
        }(),
    ];
  }
  final months = [for (var m = DateTime(from.year, from.month); !m.isAfter(to); m = DateTime(m.year, m.month + 1)) m];
  return [
    for (final m in months)
      () {
        final part = payments.where((p) {
          final d = _paidOn(p);
          return d.year == m.year && d.month == m.month;
        });
        return (label: _monthNames[m.month - 1], tip: '${formatMonth(m)}: ${say(part)}', value: measure(part));
      }(),
  ];
}

/// A payment as a row: who, when, from where, its receipt and how; a tap
/// opens it ([onOpen], once the details close).
Widget _paymentRow(BuildContext context, Payment p, void Function(Payment) onOpen, {bool showSource = false}) {
  final brand = context.brand;
  final tone = methodColor(context, p.method);
  final reference = (p.reference ?? '').trim();
  return DetailRow(
    leading: CircleAvatar(
      radius: 17,
      backgroundColor: tone.withValues(alpha: 0.12),
      child: Icon(_methodIcon(p.method), size: 17, color: brand.readable(tone)),
    ),
    title: _who(p),
    subtitle: [
      formatMoment(p.createdAt),
      if (showSource) p.moduleKey == counterModuleKey ? 'Counter sale' : 'Membership',
      if (p.receiptNo != null) 'Receipt ${p.receiptNo}',
      paymentMethodText(p),
      if (reference.isNotEmpty) 'Ref. $reference',
    ].join(' · '),
    value: formatNu(p.amount),
    valueColor: p.isOwed ? brand.readable(brand.warning) : null,
    onTap: () {
      Navigator.pop(context);
      onOpen(p);
    },
  );
}

/// How [payments] were paid, the most first, each in its colour.
List<Widget> _byMethod(BuildContext context, List<Payment> payments, {bool counting = false}) {
  final total = counting ? payments.length : _sum(payments);
  return [
    for (final (method, sum, n) in detailTotals(payments, (p) => p.method, (p) => p.amount))
      DetailShare(
        icon: _methodIcon(method),
        label: method.label,
        note: counting ? formatNu(sum) : _count(n, 'payment', 'payments'),
        value: counting ? '$n' : formatNu(sum),
        share: DetailShare.of(counting ? n : sum, total),
        color: methodColor(context, method),
      ),
  ];
}

/// Memberships and counter sales, when both are in [payments].
List<Widget> _bySource(BuildContext context, List<Payment> payments) {
  final sources = detailTotals(payments, _sourceOf, (p) => p.amount);
  if (sources.length < 2) return const [];
  final total = _sum(payments);
  return [
    const DetailHeading('Where it came from'),
    for (final (source, sum, n) in sources)
      DetailShare(
        icon: source == 'Counter sales' ? Icons.point_of_sale_outlined : Icons.card_membership_outlined,
        label: source,
        note: _count(n, 'payment', 'payments'),
        value: formatNu(sum),
        share: DetailShare.of(sum, total),
        color: context.brand.success,
      ),
  ];
}

DetailNote _owedNote(int owed) => DetailNote(
    icon: Icons.schedule_rounded, text: '${formatNu(owed)} on credit is still owed. Filter by Credit on the page, open one and mark it paid.');

/// Received: over the period, where it came from, what it paid for, how,
/// who paid most, and every payment.
class _ReceivedDetails extends ConsumerWidget {
  /// The period's, latest first.
  final List<Payment> payments;
  final String period;
  final _IncomePeriod kind;
  final DateTime from;
  final DateTime to;
  final String venueId;

  /// Against the month before (by month only).
  final double? change;
  final void Function(Payment) onOpen;

  const _ReceivedDetails({
    required this.payments,
    required this.period,
    required this.kind,
    required this.from,
    required this.to,
    required this.venueId,
    required this.change,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orange = themeTone(context, BrandColors.orange);
    final total = _sum(payments);
    final owed = payments.where((p) => p.isOwed).fold(0, (s, p) => s + p.amount);
    final both = payments.map(_sourceOf).toSet().length > 1;
    // A membership's payment names its package (read once they're in).
    final subs = ref.watch(gymSubscriptionsProvider(venueId)).valueOrNull;
    final plans = {for (final s in subs ?? const <GymSubscription>[]) s.id: s.planName};
    String forWhat(Payment p) => p.moduleKey == counterModuleKey ? 'Counter sales' : plans[p.referenceId] ?? 'Other';
    final named = [for (final p in payments) if ((p.payerName ?? '').trim().isNotEmpty) p];
    return DetailsDialog(
      icon: Icons.account_balance_wallet_rounded,
      color: BrandColors.orange,
      title: 'Received',
      subtitle: period,
      children: [
        DetailFacts([
          (formatNu(total), 'Received'),
          ('${payments.length}', payments.length == 1 ? 'Payment' : 'Payments'),
          if (change != null)
            ('${change! >= 0 ? '+' : ''}${(change! * 100).round()}%', 'Against the month before')
          else
            (payments.isEmpty ? '–' : formatNu((total / payments.length).round()), 'A payment, on average'),
        ]),
        if (owed > 0) _owedNote(owed),
        if (payments.isEmpty)
          DetailEmpty('No payments in $period.')
        else ...[
          DetailHeading(_barsHeading(kind, from, to)),
          DetailBars(bars: _timeBars(payments, kind, from, to), color: orange, empty: 'No payments in $period.'),
          ..._bySource(context, payments),
          if (subs != null) ...[
            const DetailHeading('What it paid for'),
            for (final (what, sum, n) in detailTotals(payments, forWhat, (p) => p.amount))
              DetailShare(
                icon: switch (what) {
                  'Counter sales' => Icons.point_of_sale_outlined,
                  'Other' => Icons.more_horiz_rounded,
                  _ => Icons.card_membership_outlined,
                },
                label: what,
                note: _count(n, 'payment', 'payments'),
                value: formatNu(sum),
                share: DetailShare.of(sum, total),
                color: orange,
              ),
          ],
          const DetailHeading('How it was paid'),
          ..._byMethod(context, payments),
          if (named.isNotEmpty) ...[
            const DetailHeading('Who paid most', trailing: 'The top 5'),
            for (final (name, sum, n) in detailTotals(named, _who, (p) => p.amount).take(5))
              DetailShare(
                icon: Icons.person_outline_rounded,
                label: name,
                note: _count(n, 'payment', 'payments'),
                value: formatNu(sum),
                share: DetailShare.of(sum, total),
                color: orange,
              ),
          ],
          DetailHeading('Every payment', trailing: payments.length > _listed ? 'The latest $_listed' : 'Latest first'),
          DetailRows([for (final p in payments.take(_listed)) _paymentRow(context, p, onOpen, showSource: both)]),
        ],
      ],
    );
  }
}

/// Payments, counted: by size, when they came in, how, the largest, and what
/// is still owed.
class _PaymentsCountDetails extends StatelessWidget {
  final List<Payment> payments;
  final String period;
  final _IncomePeriod kind;
  final DateTime from;
  final DateTime to;
  final void Function(Payment) onOpen;

  const _PaymentsCountDetails(
      {required this.payments, required this.period, required this.kind, required this.from, required this.to, required this.onOpen});

  static const _sizes = [(0, 999, 'Under Nu. 1,000'), (1000, 2999, 'Nu. 1,000 to 2,999'), (3000, 9999, 'Nu. 3,000 to 9,999'), (10000, null, 'Nu. 10,000 or more')];

  @override
  Widget build(BuildContext context) {
    final blue = themeTone(context, BrandColors.blue);
    final n = payments.length;
    final largest = [...payments]..sort((a, b) => b.amount.compareTo(a.amount));
    final owed = [for (final p in payments) if (p.isOwed) p];
    final both = payments.map(_sourceOf).toSet().length > 1;
    final byDay = [
      for (var d = 1; d <= 7; d++) (_shortDays[d - 1], payments.where((p) => _paidOn(p).weekday == d).length),
    ];
    return DetailsDialog(
      icon: Icons.receipt_long_rounded,
      color: BrandColors.blue,
      title: 'Payments',
      subtitle: period,
      children: [
        DetailFacts([
          ('$n', n == 1 ? 'Payment' : 'Payments'),
          (n == 0 ? '–' : formatNu((_sum(payments) / n).round()), 'On average'),
          (n == 0 ? '–' : formatNu(largest.first.amount), 'The largest'),
        ]),
        if (payments.isEmpty)
          DetailEmpty('No payments in $period.')
        else ...[
          DetailHeading(_barsHeading(kind, from, to), trailing: 'How many'),
          DetailBars(bars: _timeBars(payments, kind, from, to, counting: true), color: blue, empty: 'No payments in $period.'),
          const DetailHeading('By size'),
          for (final (low, high, label) in _sizes)
            if (payments.any((p) => p.amount >= low && (high == null || p.amount <= high)))
              () {
                final part = payments.where((p) => p.amount >= low && (high == null || p.amount <= high));
                return DetailShare(
                    icon: Icons.straighten_rounded, label: label, note: formatNu(_sum(part)), value: '${part.length}', share: DetailShare.of(part.length, n), color: blue);
              }(),
          if (kind != _IncomePeriod.daily && BhutanTime.daysBetween(from, to) >= 6) ...[
            const DetailHeading('Day of the week'),
            for (final (day, count) in byDay)
              DetailShare(icon: Icons.calendar_today_outlined, label: day, value: '$count', share: DetailShare.of(count, n), color: blue),
          ],
          const DetailHeading('How they paid', trailing: 'How many'),
          ..._byMethod(context, payments, counting: true),
          DetailHeading('The largest', trailing: n > 10 ? 'The top 10' : null),
          DetailRows([for (final p in largest.take(10)) _paymentRow(context, p, onOpen, showSource: both)]),
          if (owed.isNotEmpty) ...[
            DetailHeading('On credit, still owed', trailing: formatNu(_sum(owed))),
            DetailRows([for (final p in owed.take(_listed)) _paymentRow(context, p, onOpen, showSource: both)]),
          ],
        ],
      ],
    );
  }
}

/// The month against the one before: side by side, by the same day when the
/// month isn't over, and the twelve months as bars.
class _MonthBeforeDetails extends StatelessWidget {
  final DateTime month;

  /// The month before, if it is among the twelve.
  final DateTime? before;

  /// The book's, all twelve months.
  final List<Payment> paid;
  final List<DateTime> months;
  final List<int> totals;
  final DateTime today;
  final void Function(DateTime) onShowMonth;

  const _MonthBeforeDetails({
    required this.month,
    required this.before,
    required this.paid,
    required this.months,
    required this.totals,
    required this.today,
    required this.onShowMonth,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final green = themeTone(context, BrandColors.green);
    bool inMonth(Payment p, DateTime m) {
      final d = _paidOn(p);
      return d.year == m.year && d.month == m.month;
    }

    final now = [for (final p in paid) if (inMonth(p, month)) p];
    final then = before == null ? const <Payment>[] : [for (final p in paid) if (before != null && inMonth(p, before!)) p];
    final nowTotal = _sum(now), thenTotal = _sum(then);
    final running = month.year == today.year && month.month == today.month;
    // The month before up to the same day, for a month still running.
    final sameDay = [for (final p in then) if (_paidOn(p).day <= today.day) p];
    final methods = [for (final m in PaymentMethod.values) if ([...now, ...then].any((p) => p.method == m)) m];
    final selected = months.indexOf(month);
    String side(int a, int b) => '${formatNu(a)}  →  ${formatNu(b)}';
    return DetailsDialog(
      icon: Icons.history_rounded,
      color: BrandColors.green,
      title: 'Month before',
      subtitle: before == null ? formatMonth(month) : '${formatMonth(before!)} and ${formatMonth(month)}',
      actions: [
        if (before != null)
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              onShowMonth(before!);
            },
            child: Text('Show ${formatMonth(before!)}'),
          ),
      ],
      children: [
        DetailFacts([
          (formatNu(nowTotal), formatMonth(month)),
          (before == null ? '–' : formatNu(thenTotal), before == null ? 'No month before here' : formatMonth(before!)),
          (_changeText(nowTotal, thenTotal) ?? '–', 'Change'),
        ]),
        if (running && before != null && sameDay.isNotEmpty)
          DetailNote(
            icon: Icons.info_outline_rounded,
            text: '${formatMonth(month)} runs to today. By the same day, ${formatMonth(before!)} had ${formatNu(_sum(sameDay))}'
                '${_changeText(nowTotal, _sum(sameDay)) == null ? '' : ': ${_changeText(nowTotal, _sum(sameDay))} now'}.',
            color: brand.muted,
          ),
        if (before == null)
          DetailEmpty('${formatMonth(month)} is the first of the twelve months shown.')
        else ...[
          DetailHeading('Side by side', trailing: '${_monthNames[before!.month - 1]} → ${_monthNames[month.month - 1]}'),
          DetailBox([
            DetailLine('Payments', '${then.length}  →  ${now.length}'),
            DetailLine('A payment, on average',
                '${then.isEmpty ? '–' : formatNu((thenTotal / then.length).round())}  →  ${now.isEmpty ? '–' : formatNu((nowTotal / now.length).round())}'),
            for (final m in methods)
              DetailLine(m.label, side(_sum(then.where((p) => p.method == m)), _sum(now.where((p) => p.method == m))), indent: true),
            if ({...now.map(_sourceOf), ...then.map(_sourceOf)}.length > 1)
              for (final source in const ['Memberships', 'Counter sales'])
                DetailLine(source, side(_sum(then.where((p) => _sourceOf(p) == source)), _sum(now.where((p) => _sourceOf(p) == source))),
                    indent: true),
            const Divider(height: 14),
            DetailLine('Received', side(thenTotal, nowTotal), bold: true, total: true),
          ]),
        ],
        const DetailHeading('The last 12 months'),
        DetailBars(
          bars: [
            for (var i = 0; i < months.length; i++)
              (label: _monthNames[months[i].month - 1], tip: '${formatMonth(months[i])}: ${formatNu(totals[i])}', value: totals[i]),
          ],
          selected: selected < 0 ? null : selected,
          color: green,
          empty: 'No payments in the last 12 months.',
        ),
      ],
    );
  }
}

/// The year so far: month by month (each opens on the page), how it was
/// paid, and where it came from.
class _YearDetails extends StatelessWidget {
  /// The book's, all twelve months.
  final List<Payment> paid;
  final List<DateTime> months;
  final List<int> totals;
  final DateTime month;
  final DateTime today;
  final void Function(DateTime) onShowMonth;

  const _YearDetails(
      {required this.paid, required this.months, required this.totals, required this.month, required this.today, required this.onShowMonth});

  @override
  Widget build(BuildContext context) {
    final purple = themeTone(context, const Color(0xFF7C4DFF));
    final year = today.year;
    final mine = [for (var i = 0; i < months.length; i++) if (months[i].year == year) (months[i], totals[i])];
    final payments = [for (final p in paid) if (_paidOn(p).year == year) p];
    final total = _sum(payments);
    final best = mine.isEmpty ? null : mine.reduce((a, b) => b.$2 > a.$2 ? b : a);
    final selected = mine.indexWhere((m) => m.$1 == month);
    return DetailsDialog(
      icon: Icons.calendar_month_rounded,
      color: const Color(0xFF7C4DFF),
      title: 'This year so far',
      subtitle: '1 January to ${formatDate(today)}',
      children: [
        DetailFacts([
          (formatNu(total), 'Since 1 January'),
          (best == null || best.$2 == 0 ? '–' : formatNu(best.$2), best == null || best.$2 == 0 ? 'Best month' : 'Best: ${formatMonth(best.$1)}'),
          (mine.isEmpty ? '–' : formatNu((total / mine.length).round()), 'A month, on average'),
        ]),
        const DetailHeading('Month by month'),
        DetailBars(
          bars: [for (final (m, sum) in mine) (label: _monthNames[m.month - 1], tip: '${formatMonth(m)}: ${formatNu(sum)}', value: sum)],
          selected: selected < 0 ? null : selected,
          color: purple,
          valueLabel: mine.length <= 6 ? (v) => compactNu(v) : null,
          empty: 'No payments yet in $year.',
        ),
        if (payments.isNotEmpty) ...[
          ..._bySource(context, payments),
          const DetailHeading('How it was paid'),
          ..._byMethod(context, payments),
        ],
        const DetailHeading('Each month', trailing: 'Tap one to show it'),
        DetailRows([
          for (final (i, (m, sum)) in mine.indexed.toList().reversed)
            DetailRow(
              title: formatMonth(m),
              subtitle: _count(payments.where((p) => _paidOn(p).month == m.month).length, 'payment', 'payments'),
              value: formatNu(sum),
              valueNote: i == 0 ? null : _changeText(sum, mine[i - 1].$2),
              onTap: () {
                Navigator.pop(context);
                onShowMonth(m);
              },
            ),
        ]),
      ],
    );
  }
}

/// One way of paying over a day or dates (bank transfers, cash): over the
/// period, where it came from, and each payment; Show only shows them in the
/// table.
class _MethodDetails extends StatelessWidget {
  final PaymentMethod method;

  /// All the period's payments.
  final List<Payment> payments;
  final String period;
  final _IncomePeriod kind;
  final DateTime from;
  final DateTime to;
  final void Function(Payment) onOpen;
  final VoidCallback onFilter;

  const _MethodDetails({
    required this.method,
    required this.payments,
    required this.period,
    required this.kind,
    required this.from,
    required this.to,
    required this.onOpen,
    required this.onFilter,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final tone = methodColor(context, method);
    final mine = [for (final p in payments) if (p.method == method) p];
    final total = _sum(mine);
    final all = _sum(payments);
    final noReference = method == PaymentMethod.bank ? mine.where((p) => (p.reference ?? '').trim().isEmpty).length : 0;
    final both = mine.map(_sourceOf).toSet().length > 1;
    final label = method == PaymentMethod.bank ? 'Bank transfer' : '${method.label} received';
    return DetailsDialog(
      icon: _methodIcon(method),
      color: tone,
      title: label,
      subtitle: period,
      actions: [
        if (mine.isNotEmpty)
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              onFilter();
            },
            child: Text('Show only ${method.label}'),
          ),
      ],
      children: [
        DetailFacts([
          (formatNu(total), 'Received'),
          ('${mine.length}', mine.length == 1 ? 'Payment' : 'Payments'),
          (all == 0 ? '–' : '${(total * 100 / all).round()}%', 'Of all received'),
        ]),
        if (noReference > 0)
          DetailNote(
              icon: Icons.tag_rounded, text: '${_count(noReference, 'transfer has', 'transfers have')} no journal number: open it to check.'),
        if (mine.isEmpty)
          DetailEmpty('No ${method == PaymentMethod.bank ? 'bank transfers' : method.label.toLowerCase()} in $period.')
        else ...[
          DetailHeading(_barsHeading(kind, from, to)),
          DetailBars(bars: _timeBars(mine, kind, from, to), color: brand.readable(tone), empty: 'None in $period.'),
          ..._bySource(context, mine),
          DetailHeading('Each one', trailing: mine.length > _listed ? 'The latest $_listed' : 'Latest first'),
          DetailRows([for (final p in mine.take(_listed)) _paymentRow(context, p, onOpen, showSource: both)]),
        ],
      ],
    );
  }
}

/// The Overview's Income this month: the membership payments of this month
/// (as the figure counts them), in Income's Received details, read as they
/// open; [onOpen] shows a payment's receipt once they've closed.
class GymIncomeThisMonthDetails extends ConsumerWidget {
  final String venueId;
  final void Function(Payment) onOpen;

  const GymIncomeThisMonthDetails({super.key, required this.venueId, required this.onOpen});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = BhutanTime.today();
    final month = DateTime(today.year, today.month);
    final payments = ref
        .watch(venuePaymentsProvider((
          venueId: venueId,
          moduleKey: gymModuleKey,
          from: bhutanMidnightUtc(month),
          to: bhutanMidnightUtc(DateTime(month.year, month.month + 1)),
        )))
        .valueOrNull;
    if (payments == null) {
      return DetailsDialog(
        icon: Icons.account_balance_wallet_rounded,
        color: BrandColors.orange,
        title: 'Received',
        subtitle: formatMonth(month),
        children: const [Padding(padding: EdgeInsets.only(top: 8), child: LoadingSkeleton.rows())],
      );
    }
    final paid = [...payments.where((p) => p.isCompleted)]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return _ReceivedDetails(
      payments: paid,
      period: formatMonth(month),
      kind: _IncomePeriod.monthly,
      from: month,
      to: today,
      venueId: venueId,
      change: null,
      onOpen: onOpen,
    );
  }
}
