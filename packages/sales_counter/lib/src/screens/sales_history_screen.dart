import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/sales_models.dart';
import '../data/sales_repository.dart';
import '../sales_permissions.dart';
import '../shell/sales_navigation.dart';
import 'sales_overview_screen.dart' show receiptsDiscountDetails, receiptsSalesDetails, receiptsTakingsDetails, receiptsVoidedDetails;
import 'sales_widgets.dart';

/// Every sale of the last 90 days (at the counter, only the person's own):
/// found by item, customer or receipt number, by period and whether voided;
/// each opens in full, and the owner and managers can void it.
class SalesHistoryScreen extends StatelessWidget {
  final String venueId;

  const SalesHistoryScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context) => SalesStaffPage(
        venueId: venueId,
        title: 'Receipts',
        builder: (context, access) => _History(access: access),
      );
}

enum _Show {
  all('All'),
  completed('Paid'),
  voided('Voided');

  const _Show(this.label);
  final String label;
}

class _History extends ConsumerStatefulWidget {
  final VenueAccess access;

  const _History({required this.access});

  @override
  ConsumerState<_History> createState() => _HistoryState();
}

class _HistoryState extends ConsumerState<_History> {
  SalesPeriod _period = SalesPeriod.week;
  _Show _show = _Show.all;
  String _query = '';

  String get _id => widget.access.venue.id;

  bool _matches(Sale s) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return '${s.receiptNo ?? ''}' == q.replaceAll('#', '') ||
        (s.customerName ?? '').toLowerCase().contains(q) ||
        (s.sellerName ?? '').toLowerCase().contains(q) ||
        s.lines.any((l) => l.name.toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final today = BhutanTime.today();
    final query = recentSalesQuery(_id, today);
    final manage = widget.access.can(SalesPermission.manage);
    return AppPage(
      title: 'Receipts',
      body: RefreshIndicator(
        onRefresh: () async {
          refreshSales(ref, _id);
          await ref.read(salesProvider(query).future);
        },
        child: AsyncValueView<List<Sale>>(
          value: ref.watch(salesProvider(query)),
          onRetry: () => ref.invalidate(salesProvider(query)),
          data: (all) {
            final inPeriod = salesBetween(all, _period.from(today), today).toList();
            final shown = [
              for (final s in inPeriod)
                if (_matches(s) && (_show == _Show.all || (_show == _Show.voided) == s.isVoided)) s,
            ];
            final matching = inPeriod.where(_matches).toList();
            final summary = summarizeSales(matching);
            // Each number is a summary of the period (and search); a tap shows
            // all that's behind it. A sale there opens as on the page.
            void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);
            void openSale(Sale s) => showSale(context, ref, s, canVoid: manage);
            final brand = context.brand;
            // The receipts by day, the latest first.
            final days = <DateTime, List<Sale>>{};
            for (final s in shown) {
              final at = BhutanTime.toBhutan(s.createdAt);
              (days[DateTime(at.year, at.month, at.day)] ??= []).add(s);
            }
            final order = days.keys.toList()..sort((a, b) => b.compareTo(a));
            return LayoutBuilder(
              builder: (context, c) => ListView(
                padding: pagePadding(context, top: 16, bottom: 40),
                children: [
                  PageActions(
                    text: manage ? 'Every sale at ${widget.access.venue.name}.' : 'Your sales at ${widget.access.venue.name}.',
                    stretch: false,
                    children: [
                      ConsoleRangePicker<SalesPeriod>(
                        values: SalesPeriod.values,
                        value: _period,
                        label: (p) => p.label,
                        onChanged: (p) => setState(() => _period = p),
                      ),
                    ],
                  ),
                  ConsoleCells(
                    columns: c.maxWidth >= 900 ? 4 : 2,
                    spacing: 12,
                    children: [
                      PosStat(
                        icon: Icons.receipt_long_rounded,
                        label: 'Sales',
                        value: '${summary.count}',
                        note: summary.count == 0 ? 'None yet' : 'Paid receipts',
                        onTap: () => details(
                            receiptsSalesDetails(period: _period, today: today, sales: matching, venueId: _id, onOpen: openSale)),
                      ),
                      PosStat(
                        icon: Icons.payments_rounded,
                        label: 'Taken',
                        value: formatNu(summary.total),
                        note: summary.gst > 0 ? 'Incl. ${formatNu(summary.gst)} GST' : 'After discounts',
                        onTap: () => details(receiptsTakingsDetails(period: _period, today: today, sales: matching)),
                      ),
                      PosStat(
                        icon: Icons.local_offer_rounded,
                        label: 'Discounts',
                        value: formatNu(summary.discounts),
                        note: 'Off the list prices',
                        onTap: () => details(receiptsDiscountDetails(period: _period, today: today, sales: matching, onOpen: openSale)),
                      ),
                      PosStat(
                        icon: Icons.block_rounded,
                        label: 'Voided',
                        value: '${summary.voided}',
                        note: summary.voided == 0 ? 'None' : 'Left out of the totals',
                        onTap: () => details(receiptsVoidedDetails(period: _period, today: today, sales: matching, onOpen: openSale)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: c.maxWidth < 400 ? c.maxWidth - 32 : 360,
                        child: TextField(
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search_rounded),
                            hintText: 'Item, customer, seller or receipt no.',
                          ),
                          onChanged: (q) => setState(() => _query = q),
                        ),
                      ),
                      ConsoleRangePicker<_Show>(
                        values: _Show.values,
                        value: _show,
                        label: (s) => s.label,
                        onChanged: (s) => setState(() => _show = s),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  PosPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (shown.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 28),
                            child: Text(
                              _query.trim().isEmpty ? 'No sales in this period.' : 'No sale matches "${_query.trim()}".',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: brand.muted),
                            ),
                          )
                        else ...[
                          const SaleTableHeader(),
                          for (final day in order) ...[
                            _DayStrip(day: day, today: today, sales: days[day]!),
                            for (final (i, s) in days[day]!.indexed) ...[
                              if (i > 0) Divider(height: 1, color: brand.glassBorder),
                              SaleRow(sale: s, onTap: () => showSale(context, ref, s, canVoid: manage)),
                            ],
                            const SizedBox(height: 6),
                          ],
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A day in the list of receipts: its name, how many sales and the takings.
class _DayStrip extends StatelessWidget {
  final DateTime day;
  final DateTime today;
  final List<Sale> sales;

  const _DayStrip({required this.day, required this.today, required this.sales});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final summary = summarizeSales(sales);
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 2),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: ink.tint, borderRadius: BorderRadius.circular(10)),
      child: Row(children: [
        Icon(Icons.calendar_today_rounded, size: 15, color: brand.muted),
        const SizedBox(width: 8),
        Expanded(child: Text(salesDayName(day, today), style: TextStyle(fontWeight: FontWeight.w800, color: ink.heading))),
        Text(
          '${summary.count} ${summary.count == 1 ? 'sale' : 'sales'} · ${formatNu(summary.total)}',
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: brand.muted, fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      ]),
    );
  }
}
