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
  final _search = TextEditingController();
  String get _query => _search.text;

  String get _id => widget.access.venue.id;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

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
            final line = Divider(height: 1, thickness: 1, color: context.brand.glassBorder);
            final searched = _query.trim().isNotEmpty;
            // The receipts by day, the latest first.
            final days = <DateTime, List<Sale>>{};
            for (final s in shown) {
              final at = BhutanTime.toBhutan(s.createdAt);
              (days[DateTime(at.year, at.month, at.day)] ??= []).add(s);
            }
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
                  PosFinder(
                    search: _search,
                    hint: 'Item, customer, seller or receipt no.',
                    onSearch: () => setState(() {}),
                    tabs: [
                      for (final v in _Show.values)
                        PosCategoryTab(
                          label: v.label,
                          count: switch (v) {
                            _Show.all => matching.length,
                            _Show.completed => matching.length - summary.voided,
                            _Show.voided => summary.voided,
                          },
                          selected: _show == v,
                          onTap: () => setState(() => _show = v),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (shown.isEmpty)
                    EmptyState(
                      icon: searched ? Icons.search_off_rounded : Icons.receipt_long_outlined,
                      title: searched ? 'No receipt found' : (_show == _Show.voided ? 'No voided sales' : 'No sales yet'),
                      message: searched ? 'No sale matches "${_query.trim()}".' : 'No sales to show in this period.',
                      actionLabel: searched ? 'Clear the search' : null,
                      onAction: searched ? () => setState(_search.clear) : null,
                    )
                  else
                    PosPanel(
                      padding: EdgeInsets.zero,
                      child: PinnedHeader(
                        header: const SaleTableHeader(flush: true),
                        child: PagedList(
                          key: ValueKey('$_period $_show'),
                          items: [for (final day in days.keys.toList()..sort((a, b) => b.compareTo(a))) for (final s in days[day]!) (day, s)].indexed.toList(),
                          builder: (context, page) => Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final (n, (i, (day, s))) in page.indexed) ...[
                                // The day's totals are the whole day's, on every page it runs over.
                                if (n == 0 || page[n - 1].$2.$1 != day) ...[
                                  if (n > 0) line,
                                  SaleDayBand(day: day, today: today, sales: days[day]!),
                                ],
                                line,
                                SaleRow(serial: i + 1, sale: s, flush: true, onTap: () => openSale(s)),
                              ],
                              line,
                            ],
                          ),
                        ),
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
