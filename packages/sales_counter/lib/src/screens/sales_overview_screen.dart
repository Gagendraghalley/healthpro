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
        title: 'Sales overview',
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
      title: 'Sales overview',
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
    final pad = width >= 900 ? 32.0 : 16.0;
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
    final change = before.total == 0 ? null : (summary.total - before.total) / before.total;
    final shifts = ref.watch(salesShiftsProvider(_id)).valueOrNull ?? const <SalesShift>[];
    final open = shifts.where((s) => s.isOpen).toList();

    // Each card is the summary; a tap shows all that's behind it. A sale in
    // the details opens as on the page, once the details have closed.
    void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);
    void openSale(Sale s) => showSale(context, ref, s, canVoid: true);

    // The figures as the till's tiles: each its colour down the edge.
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
            : ConsoleTrend.percent(change, tooltip: 'Against the $days days before'),
        onTap: () => details(
            _TakingsDetails(period: _period, today: today, sales: period, summary: summary, change: change, days: days)),
      ),
      PosStat(
        icon: Icons.receipt_long_rounded,
        value: '${summary.count}',
        count: summary.count,
        label: 'Sales',
        note: summary.voided == 0 ? 'None voided' : '${summary.voided} voided',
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
    final chart = ConsoleCard(
      icon: Icons.bar_chart_rounded,
      title: 'Takings by day',
      trailing: Text('Last $chartDays days', style: TextStyle(fontSize: 12.5, color: context.brand.muted)),
      child: ConsoleBarChart(
        name: 'Takings by day',
        height: 220,
        color: BrandColors.green,
        highlight: takings.length - 1,
        points: [
          for (var i = 0; i < takings.length; i++)
            (label: formatShortDate(DateTime(today.year, today.month, today.day - (takings.length - 1 - i))), value: takings[i]),
        ],
        format: (v) => formatNu(v.round()),
      ),
    );
    final best = _BestSellers(items: summary.items, total: summary.total);
    final methods = _Methods(byMethod: summary.byMethod, total: summary.total, owed: summary.owed);
    final shiftsCard = _OpenShifts(open: open, sales: all, venueId: _id);
    final latest = ConsoleCard(
      icon: Icons.history_rounded,
      title: 'Latest sales',
      trailing: ConsoleLink(label: 'All sales', onPressed: () => context.go(SalesRoutes.historyFor(_id))),
      child: all.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: EmptyNote(icon: Icons.receipt_long_outlined, art: Art3D.receipt, message: 'No sales yet. Sales rung up at the counter show here.'),
            )
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SaleTableHeader(showDate: true),
              for (final (i, s) in all.take(8).indexed) ...[
                if (i > 0) Divider(height: 1, color: context.brand.glassBorder),
                SaleRow(sale: s, showDate: true, onTap: () => showSale(context, ref, s, canVoid: true)),
              ],
            ]),
    );

    Widget pair(Widget a, Widget b, {int fa = 1, int fb = 1}) => inner >= 900
        ? IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(flex: fa, child: a),
              const SizedBox(width: 20),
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
              FilledButton.icon(
                onPressed: () => context.go(SalesRoutes.counterFor(_id)),
                style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                icon: const Icon(Icons.point_of_sale_rounded, size: 18),
                label: const Text('Open the counter'),
              ),
          ],
        ),
        ConsoleCells(columns: inner >= 900 ? 4 : 2, spacing: 14, children: staggered(kpis)),
        const SizedBox(height: 20),
        FadeSlideIn(delay: const Duration(milliseconds: 100), child: pair(chart, best, fa: 3, fb: 2)),
        const SizedBox(height: 20),
        FadeSlideIn(delay: const Duration(milliseconds: 160), child: pair(methods, shiftsCard)),
        const SizedBox(height: 20),
        FadeSlideIn(delay: const Duration(milliseconds: 220), child: latest),
      ],
    );
  }
}

class _BestSellers extends StatelessWidget {
  final List<ItemSales> items;
  final int total;

  const _BestSellers({required this.items, required this.total});

  @override
  Widget build(BuildContext context) {
    return ConsoleCard(
      icon: Icons.emoji_events_rounded,
      title: 'Best sellers',
      child: items.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text('Nothing sold in this period.', style: TextStyle(color: context.brand.muted)),
            )
          : Column(children: [
              for (final (i, it) in items.take(6).indexed)
                ConsoleShareRow(
                  color: chartColor(context, i),
                  label: '${it.name} · ${it.quantity} sold',
                  value: formatNu(it.amount),
                  share: total == 0 ? 0 : it.amount / total,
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
    return ConsoleCard(
      icon: Icons.account_balance_wallet_rounded,
      title: 'How people paid',
      child: total == 0
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: EmptyNote(icon: Icons.payments_outlined, art: Art3D.creditCard, message: 'No payments in this period.'),
            )
          : Column(children: [
              for (final m in PaymentMethod.values)
                if ((byMethod[m] ?? 0) > 0)
                  ConsoleShareRow(
                    color: context.brand.accent,
                    label: m.label,
                    value: formatNu(byMethod[m]!),
                    share: byMethod[m]! / total,
                  ),
              if (owed > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(children: [
                    Icon(Icons.schedule_rounded, size: 16, color: context.brand.danger),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text('${formatNu(owed)} on credit still owed. Open the sale in Receipts to mark it paid.',
                          style: TextStyle(color: context.brand.body, fontSize: 12.5)),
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
    return ConsoleCard(
      icon: Icons.lock_open_rounded,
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
                    color: brand.success.withValues(alpha: brand.isLight ? 0.07 : 0.14),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: brand.success.withValues(alpha: 0.3)),
                  ),
                  child: Row(children: [
                    const LiveDot(),
                    const SizedBox(width: 12),
                    PersonAvatar(name: s.openerName ?? 'Staff', radius: 18),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.openerName ?? 'Staff', style: TextStyle(fontWeight: FontWeight.w700, color: ink.heading)),
                        Text('Since ${formatMoment(s.openedAt)}', style: TextStyle(fontSize: 12.5, color: brand.muted)),
                      ]),
                    ),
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
