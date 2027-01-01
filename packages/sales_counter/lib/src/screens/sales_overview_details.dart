part of 'sales_overview_screen.dart';

// What's behind each card of Sales overview: the card is the period's
// summary, a tap opens the whole of it. Each sale opens as on the page.

const _shortDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// The most sales listed in a dialog; All sales has every one.
const _listed = maxListRows;

String _count(int n, String one, String many) => '$n ${n == 1 ? one : many}';

/// '6 AM'.
String _hour(int h) => '${h % 12 == 0 ? 12 : h % 12} ${h < 12 ? 'AM' : 'PM'}';

/// '1 Dec to 29 Dec 2026', or 'Today, 29 Dec 2026'.
String _periodText(SalesPeriod period, DateTime today) => period == SalesPeriod.today
    ? 'Today, ${formatDate(today)}'
    : '${formatShortDate(period.from(today))} to ${formatDate(today)}';

String _seller(Sale s) => (s.sellerName ?? '').trim().isEmpty ? 'Not recorded' : s.sellerName!.trim();

DateTime _at(Sale s) => BhutanTime.toBhutan(s.createdAt);

/// [sales] added up by [key]: (key, amount, how many), the largest first.
List<(K, int, int)> _totalsBy<T, K>(Iterable<T> sales, K Function(T) key, int Function(T) amount) {
  final sums = <K, (int, int)>{};
  for (final s in sales) {
    final (sum, count) = sums[key(s)] ?? (0, 0);
    sums[key(s)] = (sum + amount(s), count + 1);
  }
  return [for (final e in sums.entries) (e.key, e.value.$1, e.value.$2)]..sort((a, b) => b.$2.compareTo(a.$2));
}

/// A footer button that closes the details and goes to [route].
class _GoButton extends StatelessWidget {
  final String label;
  final String route;

  const _GoButton(this.label, this.route);

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: () {
          final router = GoRouter.of(context);
          Navigator.pop(context);
          router.go(route);
        },
        child: Text(label),
      );
}

/// Sales as the page lists them, each opening as there ([onOpen], once the
/// details have closed).
Widget _saleRows(BuildContext context, Iterable<Sale> sales, void Function(Sale) onOpen) => DetailRows([
      for (final s in sales)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: SaleRow(
            sale: s,
            showDate: true,
            onTap: () {
              Navigator.pop(context);
              onOpen(s);
            },
          ),
        ),
    ]);

/// Takings: how they add up, over time, how people paid and who sold.
class _TakingsDetails extends StatelessWidget {
  final SalesPeriod period;
  final DateTime today;

  /// The period's sales, voided ones too.
  final List<Sale> sales;
  final SalesSummary summary;

  /// Against the same number of days just before ([days]); null when they
  /// took nothing.
  final double? change;
  final int days;

  const _TakingsDetails(
      {required this.period, required this.today, required this.sales, required this.summary, required this.change, required this.days});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final green = themeTone(context, BrandColors.green);
    final live = [for (final s in sales) if (!s.isVoided) s];
    final total = summary.total;
    final listPrice = live.fold(0, (sum, s) => sum + s.subtotal);
    final methods = _totalsBy([for (final s in live) ...s.parts], (p) => p.$1, (p) => p.$2);
    final sellers = _totalsBy(live, _seller, (s) => s.total);
    final from = period.from(today);
    final span = BhutanTime.daysBetween(from, today) + 1;
    final daily = dailyTakings(live, today, span);
    final best = daily.isEmpty ? 0 : daily.reduce((a, b) => b > a ? b : a);
    final bestAt = daily.indexOf(best);
    final open = daily.where((d) => d > 0).length;

    // Over time: hour by hour today, day by day for a week or a month, week
    // by week for 90 days (the first week a day short).
    final List<DetailBar> bars;
    if (period == SalesPeriod.quarter) {
      bars = [
        for (var w = 0; w < 13; w++)
          () {
            final end = span - 7 * (12 - w);
            final start = end - 7 < 0 ? 0 : end - 7;
            final first = DateTime(from.year, from.month, from.day + start);
            final amount = daily.sublist(start, end).fold(0, (a, b) => a + b);
            return (label: w % 4 == 0 ? formatShortDate(first) : '', tip: 'Week of ${formatShortDate(first)}: ${formatNu(amount)}', value: amount);
          }(),
      ];
    } else {
      bars = [
        for (var i = 0; i < span; i++)
          () {
            final day = DateTime(from.year, from.month, from.day + i);
            final label = period == SalesPeriod.week
                ? (i == span - 1 ? 'Today' : _shortDays[day.weekday - 1])
                : (day.day == 1 || day.day % 5 == 0 ? '${day.day}' : '');
            return (label: label, tip: '${formatShortDate(day)}: ${formatNu(daily[i])}', value: daily[i]);
          }(),
      ];
    }
    final hours = _totalsBy(live, (s) => _at(s).hour, (s) => s.total)..sort((a, b) => a.$1.compareTo(b.$1));

    return DetailsDialog(
      icon: Icons.payments_rounded,
      color: BrandColors.green,
      title: 'Takings',
      subtitle: _periodText(period, today),
      children: [
        DetailFacts([
          (formatNu(total), 'Takings'),
          ('${summary.count}', summary.count == 1 ? 'Sale' : 'Sales'),
          (
            change == null ? '–' : '${change! < 0 ? '-' : '+'}${(change!.abs() * 100).round()}%',
            change == null ? 'Nothing taken the $days days before' : 'Against the $days days before',
          ),
        ]),
        if (summary.owed > 0)
          DetailNote(icon: Icons.schedule_rounded, text: '${formatNu(summary.owed)} of it was sold on credit and is still owed.'),
        if (live.isEmpty)
          const DetailEmpty('Nothing sold in this period.')
        else ...[
          const DetailHeading('How it adds up'),
          DetailBox([
            DetailLine('List price', formatNu(listPrice), note: _count(summary.items.fold(0, (n, i) => n + i.quantity), 'item', 'items')),
            DetailLine('Discounts', '- ${formatNu(summary.discounts)}', indent: true),
            if (summary.gstAdded > 0) DetailLine('GST', '+ ${formatNu(summary.gstAdded)}', indent: true),
            const Divider(height: 14),
            DetailLine('Takings', formatNu(total), bold: true, total: true, color: brand.readable(brand.success)),
            if (summary.gst > summary.gstAdded) DetailLine('GST in the prices', formatNu(summary.gst - summary.gstAdded), note: 'For the tax office'),
          ]),
          if (period == SalesPeriod.today) ...[
            const DetailHeading('Hour by hour'),
            for (final (hour, amount, count) in hours)
              DetailShare(
                icon: Icons.schedule_rounded,
                label: '${_hour(hour)} – ${_hour((hour + 1) % 24)}',
                note: _count(count, 'sale', 'sales'),
                value: formatNu(amount),
                share: DetailShare.of(amount, total),
                color: green,
              ),
          ] else ...[
            DetailHeading(period == SalesPeriod.quarter ? 'Week by week' : 'Day by day'),
            DetailBars(bars: bars, color: green, empty: 'Nothing sold in this period.'),
            const SizedBox(height: 14),
            DetailFacts([
              (formatNu(best), 'Best day: ${formatShortDate(DateTime(from.year, from.month, from.day + bestAt))}'),
              (formatNu((total / span).round()), 'A day, on average'),
              ('$open of $span', 'Days with a sale'),
            ]),
          ],
          const DetailHeading('How people paid'),
          for (final (method, amount, count) in methods)
            DetailShare(
              icon: methodIcon(method),
              label: method.label,
              note: _count(count, 'sale', 'sales'),
              value: formatNu(amount),
              share: DetailShare.of(amount, total),
              color: green,
            ),
          const DetailHeading('Who sold'),
          for (final (seller, amount, count) in sellers)
            DetailShare(
              icon: Icons.person_outline_rounded,
              label: seller,
              note: _count(count, 'sale', 'sales'),
              value: formatNu(amount),
              share: DetailShare.of(amount, total),
              color: green,
            ),
        ],
      ],
    );
  }
}

/// The sales themselves: how many, when in the week and the day, the voided,
/// and every sale.
class _SalesCountDetails extends StatelessWidget {
  final SalesPeriod period;
  final DateTime today;

  /// The period's sales, voided ones too.
  final List<Sale> sales;
  final SalesSummary summary;
  final String venueId;
  final void Function(Sale) onOpen;

  /// Its All sales button (not on All sales itself).
  final bool toAllSales;

  const _SalesCountDetails(
      {required this.period,
      required this.today,
      required this.sales,
      required this.summary,
      required this.venueId,
      required this.onOpen,
      this.toAllSales = true});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final blue = themeTone(context, BrandColors.blue);
    final latest = [...sales]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final live = [for (final s in latest) if (!s.isVoided) s];
    final voided = [for (final s in latest) if (s.isVoided) s];
    final items = live.fold(0, (n, s) => n + s.itemCount);
    final weekdays = List.filled(7, 0);
    for (final s in live) {
      weekdays[_at(s).weekday - 1]++;
    }
    final hours = _totalsBy(live, (s) => _at(s).hour, (s) => 1)..sort((a, b) => a.$1.compareTo(b.$1));
    return DetailsDialog(
      icon: Icons.receipt_long_rounded,
      color: BrandColors.blue,
      title: 'Sales',
      subtitle: _periodText(period, today),
      actions: [if (toAllSales) _GoButton('All sales', SalesRoutes.historyFor(venueId))],
      children: [
        DetailFacts([
          ('${summary.count}', summary.count == 1 ? 'Sale' : 'Sales'),
          ('$items', items == 1 ? 'Item sold' : 'Items sold'),
          ('${summary.voided}', 'Voided'),
        ]),
        if (voided.isNotEmpty)
          DetailNote(
            icon: Icons.block_rounded,
            text: '${_count(voided.length, 'sale', 'sales')} voided, worth ${formatNu(voided.fold(0, (n, s) => n + s.total))}, '
                'left out of the takings. Open one to see why.',
            color: brand.danger,
          ),
        if (sales.isEmpty)
          const DetailEmpty('No sales in this period.')
        else ...[
          if (period != SalesPeriod.today && live.isNotEmpty) ...[
            const DetailHeading('By day of the week'),
            DetailBars(
              bars: [
                for (var d = 0; d < 7; d++) (label: _shortDays[d], tip: '${_shortDays[d]}: ${_count(weekdays[d], 'sale', 'sales')}', value: weekdays[d]),
              ],
              color: blue,
              valueLabel: (v) => '$v',
              empty: 'No sales in this period.',
            ),
          ],
          if (hours.isNotEmpty) ...[
            const DetailHeading('By time of day'),
            for (final (hour, _, count) in hours)
              DetailShare(
                icon: Icons.schedule_rounded,
                label: '${_hour(hour)} – ${_hour((hour + 1) % 24)}',
                value: '$count',
                share: DetailShare.of(count, live.length),
                color: blue,
              ),
          ],
          DetailHeading('Every sale', trailing: 'Latest first'),
          if (latest.length > _listed)
            DetailNote(
              icon: Icons.info_outline_rounded,
              text: 'Showing the latest $_listed of ${latest.length}. All sales has every one.',
              color: brand.muted,
            ),
          if (latest.length > _listed) const SizedBox(height: 10),
          _saleRows(context, latest.take(_listed), onOpen),
        ],
      ],
    );
  }
}

/// The average sale: the middle one, sale sizes, the average by how people
/// paid and by who sold, and the largest sales.
class _AverageDetails extends StatelessWidget {
  final SalesPeriod period;
  final DateTime today;
  final List<Sale> sales;
  final SalesSummary summary;
  final void Function(Sale) onOpen;

  const _AverageDetails({required this.period, required this.today, required this.sales, required this.summary, required this.onOpen});

  static const _sizes = [
    (0, 100, 'Under Nu. 100'),
    (100, 500, 'Nu. 100 to 499'),
    (500, 1000, 'Nu. 500 to 999'),
    (1000, 2500, 'Nu. 1,000 to 2,499'),
    (2500, null, 'Nu. 2,500 and over'),
  ];

  @override
  Widget build(BuildContext context) {
    final orange = themeTone(context, BrandColors.orange);
    final live = [for (final s in sales) if (!s.isVoided) s]..sort((a, b) => b.total.compareTo(a.total));
    final n = live.length;
    final middle = n == 0 ? 0 : (n.isOdd ? live[n ~/ 2].total : ((live[n ~/ 2 - 1].total + live[n ~/ 2].total) / 2).round());
    final items = live.fold(0, (sum, s) => sum + s.itemCount);
    final perSale = n == 0 ? 0.0 : items / n;
    List<(K, int, int)> averages<K>(K Function(Sale) key) {
      final sums = _totalsBy(live, key, (s) => s.total);
      return [for (final (k, sum, count) in sums) (k, (sum / count).round(), count)]..sort((a, b) => b.$2.compareTo(a.$2));
    }

    final byMethod = averages((s) => s.method);
    final bySeller = averages(_seller);
    final topMethod = byMethod.isEmpty ? 1 : byMethod.first.$2;
    final topSeller = bySeller.isEmpty ? 1 : bySeller.first.$2;
    return DetailsDialog(
      icon: Icons.shopping_basket_rounded,
      color: BrandColors.orange,
      title: 'Average sale',
      subtitle: _periodText(period, today),
      children: [
        DetailFacts([
          (formatNu(summary.average), 'Average sale'),
          (formatNu(middle), 'The middle sale'),
          (perSale == perSale.roundToDouble() ? '${perSale.round()}' : perSale.toStringAsFixed(1), 'Items in a sale, on average'),
        ]),
        if (live.isEmpty)
          const DetailEmpty('No sales in this period.')
        else ...[
          const DetailHeading('Sale sizes'),
          for (final (low, high, label) in _sizes)
            () {
              final within = live.where((s) => s.total >= low && (high == null || s.total < high));
              final count = within.length;
              return DetailShare(
                icon: Icons.receipt_outlined,
                label: label,
                note: formatNu(within.fold(0, (sum, s) => sum + s.total)),
                value: _count(count, 'sale', 'sales'),
                share: DetailShare.of(count, n),
                color: orange,
              );
            }(),
          const DetailHeading('Average by how people paid'),
          for (final (method, average, count) in byMethod)
            DetailShare(
              icon: methodIcon(method),
              label: method.label,
              note: _count(count, 'sale', 'sales'),
              value: formatNu(average),
              share: DetailShare.of(average, topMethod),
              color: orange,
              percent: false,
            ),
          const DetailHeading('Average by who sold'),
          for (final (seller, average, count) in bySeller)
            DetailShare(
              icon: Icons.person_outline_rounded,
              label: seller,
              note: _count(count, 'sale', 'sales'),
              value: formatNu(average),
              share: DetailShare.of(average, topSeller),
              color: orange,
              percent: false,
            ),
          const DetailHeading('The largest sales'),
          _saleRows(context, live.take(5), onOpen),
        ],
      ],
    );
  }
}

/// Discounts: how much, what share of the list price, who gave them, and
/// every sale with one.
class _DiscountDetails extends StatelessWidget {
  final SalesPeriod period;
  final DateTime today;
  final List<Sale> sales;
  final SalesSummary summary;
  final void Function(Sale) onOpen;

  const _DiscountDetails({required this.period, required this.today, required this.sales, required this.summary, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final red = themeTone(context, BrandColors.red);
    final discounted = [for (final s in sales) if (!s.isVoided && s.discount > 0) s]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final live = sales.where((s) => !s.isVoided).length;
    final sellers = _totalsBy(discounted, _seller, (s) => s.discount);
    final largest = discounted.isEmpty ? null : discounted.reduce((a, b) => b.discount > a.discount ? b : a);
    return DetailsDialog(
      icon: Icons.local_offer_rounded,
      color: BrandColors.red,
      title: 'Discounts given',
      subtitle: _periodText(period, today),
      children: [
        DetailFacts([
          (formatNu(summary.discounts), 'Given'),
          ('${summary.discountShare}%', 'Off the list price'),
          ('${discounted.length} of $live', 'Sales with a discount'),
        ]),
        if (discounted.isEmpty)
          const DetailEmpty('No discounts in this period.')
        else ...[
          DetailNote(
            icon: Icons.local_offer_outlined,
            text: 'The largest: ${formatNu(largest!.discount)} off ${formatNu(largest.subtotal)}, '
                '${formatShortDate(_at(largest))} by ${_seller(largest)}.',
            color: red,
          ),
          const DetailHeading('Who gave them'),
          for (final (seller, amount, count) in sellers)
            DetailShare(
              icon: Icons.person_outline_rounded,
              label: seller,
              note: _count(count, 'sale', 'sales'),
              value: formatNu(amount),
              share: DetailShare.of(amount, summary.discounts),
              color: red,
            ),
          DetailHeading('Every sale with a discount', trailing: _count(discounted.length, 'sale', 'sales')),
          if (discounted.length > _listed)
            DetailNote(icon: Icons.info_outline_rounded, text: 'Showing the latest $_listed of ${discounted.length}.', color: context.brand.muted),
          if (discounted.length > _listed) const SizedBox(height: 10),
          DetailRows([
            for (final s in discounted.take(_listed))
              _DiscountLine(
                sale: s,
                onTap: () {
                  Navigator.pop(context);
                  onOpen(s);
                },
              ),
          ]),
        ],
      ],
    );
  }
}

/// One sale with a discount: its receipt, what, when and by whom, and the
/// discount against its list price.
class _DiscountLine extends StatelessWidget {
  final Sale sale;
  final VoidCallback onTap;

  const _DiscountLine({required this.sale, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final s = sale;
    final sub = [
      '${formatShortDate(_at(s))}, ${formatTime(s.createdAt)}',
      if (s.customerName != null) s.customerName!,
      'by ${_seller(s)}',
    ].join(' · ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            ReceiptNo(s.receiptNo),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.summary, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: ink.heading)),
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: brand.muted)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('- ${formatNu(s.discount)}',
                    style: TextStyle(
                        fontWeight: FontWeight.w800, color: brand.readable(brand.danger), fontFeatures: const [FontFeature.tabularFigures()])),
                Text('off ${formatNu(s.subtotal)}', style: TextStyle(fontSize: 12, color: brand.muted)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Voided sales: how many and what they came to, why, who sold them, and each
/// one; left out of every total.
class _VoidedDetails extends StatelessWidget {
  final SalesPeriod period;
  final DateTime today;

  /// The period's sales, voided ones too.
  final List<Sale> sales;
  final void Function(Sale) onOpen;

  const _VoidedDetails({required this.period, required this.today, required this.sales, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final red = themeTone(context, BrandColors.red);
    final voided = [...sales.where((s) => s.isVoided)]..sort((a, b) => (b.voidedAt ?? b.createdAt).compareTo(a.voidedAt ?? a.createdAt));
    final amount = voided.fold(0, (n, s) => n + s.total);
    final reasons = _totalsBy(voided, (s) => (s.voidReason ?? '').trim().isEmpty ? 'No reason given' : s.voidReason!.trim(), (s) => 1);
    final sellers = _totalsBy(voided, _seller, (s) => 1);
    return DetailsDialog(
      icon: Icons.block_rounded,
      color: BrandColors.red,
      title: 'Voided',
      subtitle: _periodText(period, today),
      children: [
        DetailFacts([
          ('${voided.length}', voided.length == 1 ? 'Sale voided' : 'Sales voided'),
          (formatNu(amount), 'They came to'),
          (sales.isEmpty ? '–' : '${(DetailShare.of(voided.length, sales.length) * 100).round()}%', 'Of every receipt'),
        ]),
        if (voided.isEmpty)
          const DetailEmpty('No sale was voided in this period.')
        else ...[
          DetailNote(icon: Icons.info_outline_rounded, text: 'Voided sales are left out of every total.', color: context.brand.muted),
          const DetailHeading('Why', trailing: 'Times'),
          for (final (reason, n, _) in reasons)
            DetailShare(icon: Icons.notes_rounded, label: reason, value: '$n', share: DetailShare.of(n, voided.length), color: red),
          if (sellers.length > 1) ...[
            const DetailHeading('Who sold them'),
            for (final (who, n, _) in sellers)
              DetailShare(icon: Icons.person_outline_rounded, label: who, value: '$n', share: DetailShare.of(n, voided.length), color: red),
          ],
          DetailHeading('Each one', trailing: voided.length > _listed ? 'The latest $_listed' : 'Latest first'),
          _saleRows(context, voided.take(_listed), onOpen),
        ],
      ],
    );
  }
}

// For Receipts (and the Overview page's service card): their numbers open the
// same details as Sales overview's.

/// What was taken in [sales] (their search and period).
Widget receiptsTakingsDetails({required SalesPeriod period, required DateTime today, required List<Sale> sales}) => _TakingsDetails(
    period: period,
    today: today,
    sales: sales,
    summary: summarizeSales(sales),
    change: null,
    days: BhutanTime.daysBetween(period.from(today), today) + 1);

/// How many sales, when and who sold them; [toAllSales] adds the way to
/// Receipts.
Widget receiptsSalesDetails(
        {required SalesPeriod period,
        required DateTime today,
        required List<Sale> sales,
        required String venueId,
        required void Function(Sale) onOpen,
        bool toAllSales = false}) =>
    _SalesCountDetails(
        period: period, today: today, sales: sales, summary: summarizeSales(sales), venueId: venueId, onOpen: onOpen, toAllSales: toAllSales);

/// The discounts given.
Widget receiptsDiscountDetails({required SalesPeriod period, required DateTime today, required List<Sale> sales, required void Function(Sale) onOpen}) =>
    _DiscountDetails(period: period, today: today, sales: sales, summary: summarizeSales(sales), onOpen: onOpen);

/// The sales voided.
Widget receiptsVoidedDetails({required SalesPeriod period, required DateTime today, required List<Sale> sales, required void Function(Sale) onOpen}) =>
    _VoidedDetails(period: period, today: today, sales: sales, onOpen: onOpen);
