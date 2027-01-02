import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/sales_models.dart';
import '../data/sales_repository.dart';
import '../sales_permissions.dart';
import '../sales_routes.dart';
import '../shell/sales_navigation.dart';
import 'sales_widgets.dart';

part 'sales_overview_details.dart';

/// For the owner and managers: takings over a period, the number of sales
/// and the average, best sellers, how people paid, cash drawers open now, and the
/// latest sales. Every number from the organisation's own sales.
class SalesOverviewScreen extends StatelessWidget {
  final String venueId;

  const SalesOverviewScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context) => SalesStaffPage(
        venueId: venueId,
        title: 'Sales reports',
        permission: SalesPermission.manage,
        builder: (context, access) => _Overview(access: access),
      );
}

class _Overview extends ConsumerStatefulWidget {
  final VenueAccess access;

  const _Overview({required this.access});

  @override
  ConsumerState<_Overview> createState() => _OverviewState();
}

class _OverviewState extends ConsumerState<_Overview> {
  SalesPeriod _period = SalesPeriod.month;

  String get _id => widget.access.venue.id;

  @override
  Widget build(BuildContext context) {
    final today = BhutanTime.today();
    final query = recentSalesQuery(_id, today);
    return AppPage(
      title: 'Sales reports',
      body: RefreshIndicator(
        onRefresh: () async {
          refreshSales(ref, _id);
          await ref.read(salesProvider(query).future);
        },
        child: AsyncValueView<List<Sale>>(
          value: ref.watch(salesProvider(query)),
          onRetry: () => ref.invalidate(salesProvider(query)),
          data: (sales) => LayoutBuilder(builder: (context, c) => _content(context, sales, today, c.maxWidth)),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, List<Sale> all, DateTime today, double width) {
    final pad = pageGutter(context);
    final inner = width - pad * 2;
    final period = salesBetween(all, _period.from(today), today).toList();
    final summary = summarizeSales(period);
    // The same length just before, for a fair trend.
    final days = BhutanTime.daysBetween(_period.from(today), today) + 1;
    final before = summarizeSales(salesBetween(
      all,
      DateTime(today.year, today.month, today.day - (2 * days - 1)),
      DateTime(today.year, today.month, today.day - days),
    ));
    // With the days before only part of what was read, nothing to compare.
    final against = _period == SalesPeriod.quarter ? null : 'Against the $days days before';
    final line = days < 3 ? null : dailyTakings(all, today, days);
    final change = before.total == 0 ? null : (summary.total - before.total) / before.total;
    final shifts = ref.watch(salesShiftsProvider(_id)).valueOrNull ?? const <SalesShift>[];
    final open = shifts.where((s) => s.isOpen).toList();

    // Each card is the summary; a tap shows all that's behind it. A sale in
    // the details opens as on the page, once the details have closed.
    void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);
    void openSale(Sale s) => showSale(context, ref, s, canVoid: true);

    // The figures as the till's tiles.
    final kpis = [
      PosStat(
        icon: Icons.payments_rounded,
        value: formatNu(summary.total),
        count: summary.total,
        format: (v) => formatNu(v.round()),
        label: 'Takings',
        note: summary.gst > 0 ? 'Incl. ${formatNu(summary.gst)} GST' : 'Sales ${_period.description}',
        trailing: change == null || _period == SalesPeriod.quarter
            ? null
            : ConsoleTrend.percent(change, tooltip: against),
        spark: line,
        onTap: () => details(
            _TakingsDetails(period: _period, today: today, sales: period, summary: summary, change: change, days: days)),
      ),
      PosStat(
        icon: Icons.receipt_long_rounded,
        value: '${summary.count}',
        count: summary.count,
        label: 'Sales',
        note: summary.voided == 0 ? 'None voided' : '${summary.voided} voided',
        trailing: against == null ? null : ConsoleTrend.between(summary.count, before.count, tooltip: against),
        onTap: () => details(_SalesCountDetails(
            period: _period, today: today, sales: period, summary: summary, venueId: _id, onOpen: openSale)),
      ),
      PosStat(
        icon: Icons.shopping_basket_rounded,
        value: formatNu(summary.average),
        count: summary.average,
        format: (v) => formatNu(v.round()),
        label: 'Average sale',
        note: summary.count == 0 ? 'No sales yet' : 'Per receipt',
        trailing: against == null || summary.count == 0 ? null : ConsoleTrend.between(summary.average, before.average, tooltip: against),
        onTap: () => details(_AverageDetails(period: _period, today: today, sales: period, summary: summary, onOpen: openSale)),
      ),
      PosStat(
        icon: Icons.local_offer_rounded,
        value: formatNu(summary.discounts),
        count: summary.discounts,
        format: (v) => formatNu(v.round()),
        label: 'Discounts given',
        note: summary.total == 0 ? '–' : '${summary.discountShare}% off the list',
        onTap: () => details(_DiscountDetails(period: _period, today: today, sales: period, summary: summary, onOpen: openSale)),
      ),
    ];

    final chartDays = _period == SalesPeriod.today || _period == SalesPeriod.week ? 7 : (_period == SalesPeriod.month ? today.day.clamp(7, 31) : 30);
    final takings = dailyTakings(all, today, chartDays);
    String dayOf(int i) => formatShortDate(DateTime(today.year, today.month, today.day - (takings.length - 1 - i)));
    final taken = takings.fold<int>(0, (n, v) => n + v);
    final bestDay = takings.indexed.fold<(int, int)>((0, 0), (b, d) => d.$2 > b.$2 ? d : b);
    final chart = PosSection(
      title: 'Takings by day',
      note: 'Last $chartDays days',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _ChartFigure(label: 'Total', value: formatNu(taken)),
          _ChartFigure(label: 'Daily average', value: formatNu((taken / chartDays).round())),
          _ChartFigure(label: taken == 0 ? 'Best day' : 'Best day, ${dayOf(bestDay.$1)}', value: taken == 0 ? '–' : formatNu(bestDay.$2)),
        ]),
        const SizedBox(height: 14),
        ConsoleBarChart(
          name: 'Takings by day',
          height: 210,
          color: context.brand.accent,
          highlight: takings.length - 1,
          points: [
            for (var i = 0; i < takings.length; i++)
              (label: dayOf(i), value: takings[i]),
          ],
          format: (v) => formatNu(v.round()),
        ),
      ]),
    );
    final best = _BestSellers(items: summary.items);
    final methods = _Methods(byMethod: summary.byMethod, total: summary.total, owed: summary.owed);
    final shiftsCard = _OpenShifts(open: open, sales: all, venueId: _id);
    final latest = PosSection(
      flush: all.isNotEmpty,
      title: 'Latest sales',
      trailing: ConsoleLink(label: 'All sales', onPressed: () => context.go(SalesRoutes.historyFor(_id))),
      child: all.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: EmptyNote(icon: Icons.receipt_long_outlined, art: Art3D.receipt, message: 'No sales yet. Sales rung up at the counter show here.'),
            )
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SaleTableHeader(showDate: true, flush: true),
              for (final (i, s) in all.take(8).indexed) ...[
                if (i > 0) Divider(height: 1, color: context.brand.glassBorder),
                SaleRow(serial: i + 1, sale: s, showDate: true, flush: true, onTap: () => openSale(s)),
              ],
            ]),
    );

    Widget pair(Widget a, Widget b, {int fa = 1, int fb = 1}) => inner >= 900
        ? IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(flex: fa, child: a),
              const SizedBox(width: 16),
              Expanded(flex: fb, child: b),
            ]),
          )
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 16), b]);

    return ListView(
      padding: pagePadding(context, horizontal: pad, top: 16, bottom: 40),
      children: [
        PageActions(
          text: 'Sales at ${widget.access.venue.name}: the counter\'s takings, from its own receipts.',
          stretch: false,
          children: [
            ConsoleRangePicker<SalesPeriod>(
              values: SalesPeriod.values,
              value: _period,
              label: (p) => p.label,
              onChanged: (p) => setState(() => _period = p),
            ),
            if (widget.access.can(SalesPermission.counter))
              ButtonShortcut(
                'O',
                label: 'Open the counter',
                child: FilledButton.icon(
                  onPressed: () => context.go(SalesRoutes.counterFor(_id)),
                  style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                  icon: const Icon(Icons.point_of_sale_rounded, size: 18),
                  label: ShortcutLabel('Open the counter', 'O'),
                ),
              ),
          ],
        ),
        ConsoleCells(columns: inner >= 900 ? 4 : 2, spacing: 12, children: staggered(kpis)),
        const SizedBox(height: 16),
        FadeSlideIn(delay: const Duration(milliseconds: 100), child: pair(chart, best, fa: 3, fb: 2)),
        const SizedBox(height: 16),
        FadeSlideIn(delay: const Duration(milliseconds: 160), child: pair(methods, shiftsCard)),
        const SizedBox(height: 16),
        FadeSlideIn(delay: const Duration(milliseconds: 220), child: latest),
      ],
    );
  }
}

/// A figure over the chart: its label, and the amount.
class _ChartFigure extends StatelessWidget {
  final String label;
  final String value;

  const _ChartFigure({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Padding(
          padding: const EdgeInsets.only(right: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.brand.muted)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value,
                  maxLines: 1,
                  style: TextStyle(
                      fontFamily: displayFont,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                      color: ConsoleInk.of(context).heading,
                      fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ]),
        ),
      );
}

/// A line of a ranking: its mark, its name over a thin bar of its [share],
/// the amount and a [note] under it. One colour for every bar.
class _ShareLine extends StatelessWidget {
  final Widget mark;
  final String label;
  final String value;
  final String note;
  final double share;

  const _ShareLine({required this.mark, required this.label, required this.value, required this.note, required this.share});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    const figures = [FontFeature.tabularFigures()];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(children: [
        mark,
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: ink.heading)),
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: share.clamp(0, 1).toDouble()),
                duration: Motion.of(context, Motion.chart),
                curve: Motion.ease,
                builder: (context, v, _) =>
                    LinearProgressIndicator(value: v, minHeight: 5, color: brand.accent, backgroundColor: brand.accent.withValues(alpha: 0.12)),
              ),
            ),
          ]),
        ),
        const SizedBox(width: 16),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 76),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(value, style: TextStyle(fontWeight: FontWeight.w700, color: ink.heading, fontFeatures: figures)),
            const SizedBox(height: 1),
            Text(note, style: TextStyle(fontSize: 12, color: brand.muted, fontFeatures: figures)),
          ]),
        ),
      ]),
    );
  }
}

class _BestSellers extends StatelessWidget {
  final List<ItemSales> items;

  const _BestSellers({required this.items});

  @override
  Widget build(BuildContext context) {
    final top = items.fold<int>(0, (n, i) => i.amount > n ? i.amount : n);
    return PosSection(
      title: 'Best sellers',
      note: items.length > 5 ? 'Top 5 of ${items.length}' : null,
      child: items.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text('Nothing sold in this period.', style: TextStyle(color: context.brand.muted)),
            )
          : Column(children: [
              // Each bar against the best seller's.
              for (final (i, it) in items.take(5).indexed)
                _ShareLine(
                  mark: PosMonogram(name: it.name, size: 34, lit: i == 0),
                  label: it.name,
                  value: formatNu(it.amount),
                  note: '${it.quantity} sold',
                  share: top == 0 ? 0 : it.amount / top,
                ),
            ]),
    );
  }
}

class _Methods extends StatelessWidget {
  final Map<PaymentMethod, int> byMethod;
  final int total;

  /// Sold on credit and not paid yet.
  final int owed;

  const _Methods({required this.byMethod, required this.total, this.owed = 0});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    String percent(int v) {
      final p = v * 100 / total;
      return p > 0 && p < 1 ? 'Under 1%' : '${p.round()}%';
    }

    return PosSection(
      title: 'How people paid',
      child: total == 0
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: EmptyNote(icon: Icons.payments_outlined, art: Art3D.creditCard, message: 'No payments in this period.'),
            )
          : Column(children: [
              for (final m in PaymentMethod.values)
                if ((byMethod[m] ?? 0) > 0)
                  _ShareLine(
                    mark: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(color: ink.tint, borderRadius: BorderRadius.circular(10), border: Border.all(color: brand.glassBorder)),
                      child: Icon(methodIcon(m), size: 17, color: brand.muted),
                    ),
                    label: m.label,
                    value: formatNu(byMethod[m]!),
                    note: percent(byMethod[m]!),
                    share: byMethod[m]! / total,
                  ),
              if (owed > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(children: [
                    Icon(Icons.schedule_rounded, size: 16, color: brand.danger),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text('${formatNu(owed)} on credit still owed. Open the sale in Receipts to mark it paid.',
                          style: TextStyle(color: brand.body, fontSize: 12.5)),
                    ),
                  ]),
                ),
            ]),
    );
  }
}

/// Cash drawers open now, lit like the counter's: who, since when, and the
/// cash the drawer should hold.
class _OpenShifts extends ConsumerWidget {
  final List<SalesShift> open;
  final List<Sale> sales;
  final String venueId;

  const _OpenShifts({required this.open, required this.sales, required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    return PosSection(
      title: 'At the counter now',
      trailing: ConsoleLink(label: 'All cash drawers', onPressed: () => context.go(SalesRoutes.shiftsFor(venueId))),
      child: open.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: EmptyNote(icon: Icons.point_of_sale_rounded, art: Art3D.key, message: 'No cash drawer is open.'),
            )
          : Column(children: [
              for (final s in open)
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: ink.tint,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: brand.glassBorder),
                  ),
                  child: Row(children: [
                    PersonAvatar(name: s.openerName ?? 'Staff', radius: 18),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.openerName ?? 'Staff',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: ink.heading)),
                        const SizedBox(height: 2),
                        Row(children: [
                          const SizedBox(width: 3),
                          const LiveDot(size: 7),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text('Since ${formatMoment(s.openedAt)}',
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: brand.muted)),
                          ),
                        ]),
                      ]),
                    ),
                    const SizedBox(width: 12),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(formatNu(expectedCash(s, sales)),
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ink.heading, fontFeatures: const [FontFeature.tabularFigures()])),
                      Text('in the drawer', style: TextStyle(fontSize: 12, color: brand.muted)),
                    ]),
                  ]),
                ),
            ]),
    );
  }
}
