import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/books.dart';
import '../data/office_models.dart';
import '../data/office_repository.dart';
import '../data/purchases.dart';
import '../office_permissions.dart';
import '../shell/office_navigation.dart';
import '../widgets/office_form.dart';
import '../widgets/office_widgets.dart';

part 'purchase_details.dart';
part 'purchase_forms.dart';

enum _Show { open, completed, cancelled, all }

Color _statusColor(BuildContext context, PurchaseStatus s) {
  final brand = context.brand;
  return switch (s) {
    PurchaseStatus.ordered || PurchaseStatus.toInvoice => brand.warning,
    PurchaseStatus.confirmed || PurchaseStatus.partReceived => brand.accent,
    PurchaseStatus.toPay || PurchaseStatus.returning => brand.warning,
    PurchaseStatus.completed => brand.success,
    PurchaseStatus.cancelled => brand.muted,
  };
}

void _refreshPurchases(WidgetRef ref, OfficeScope scope) {
  ref.invalidate(purchasesProvider(scope.venueId));
  ref.invalidate(assetsProvider(scope.organisationId));
  ref.invalidate(assetEventsProvider(scope.organisationId));
  refreshBooks(ref);
}

/// Purchases: what the organisation buys from its suppliers, from the
/// purchase order through the supplier's sales order and invoice to what was
/// received, paid and sent back.
class PurchasesScreen extends StatelessWidget {
  final String venueId;
  final bool add;

  const PurchasesScreen({super.key, required this.venueId, this.add = false});

  @override
  Widget build(BuildContext context) => OfficePage(
        venueId: venueId,
        title: 'Purchases',
        permissions: const [OfficePermission.assets],
        builder: (context, scope) => _PurchasesPage(scope: scope, add: add),
      );
}

class _PurchasesPage extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final bool add;

  const _PurchasesPage({required this.scope, required this.add});

  @override
  ConsumerState<_PurchasesPage> createState() => _PurchasesPageState();
}

class _PurchasesPageState extends ConsumerState<_PurchasesPage> {
  _Show _show = _Show.open;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  /// The purchase open beside the list.
  String? _opened;
  final _rowKeys = RowKeys();

  OfficeScope get _scope => widget.scope;

  @override
  void initState() {
    super.initState();
    if (widget.add) WidgetsBinding.instance.addPostFrameCallback((_) => _new());
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _new() async {
    if (!mounted) return;
    final saved = await showAppDialog<bool>(context: context, builder: (_) => PurchaseOrderDialog(scope: _scope));
    if (saved == true) _refreshPurchases(ref, _scope);
  }

  void _suppliers() => showAppDialog<void>(context: context, builder: (_) => SuppliersDialog(scope: _scope));

  void _open(PurchaseOrder o, {required bool roomy}) => roomy
      ? SidePanelLayout.keepInPlace(_rowKeys.of(o.id), () => setState(() => _opened = o.id))
      : showAppDialog<void>(context: context, builder: (_) => PurchaseDialog(scope: _scope, orderId: o.id));

  bool _shows(PurchaseOrder o) => switch (_show) {
        _Show.open => o.status.isOpen,
        _Show.completed => o.status == PurchaseStatus.completed,
        _Show.cancelled => o.cancelled,
        _Show.all => true,
      };

  @override
  Widget build(BuildContext context) {
    final provider = purchasesProvider(_scope.venueId);
    return AppPage(
      title: 'Purchases',
      body: AsyncValueView<Purchases>(
        value: ref.watch(provider),
        onRetry: () => ref.invalidate(provider),
        data: (all) {
          final today = BhutanTime.today();
          final orders = all.orders;
          final coming = [for (final o in orders) if (!o.cancelled && o.toCome > 0) o];
          final owing = [for (final o in orders) if (o.owed > 0) o];
          final returning = [for (final o in orders) if (o.returns.any((r) => r.waiting)) o];
          final year = [for (final o in orders) if (!o.cancelled && o.orderedOn.year == today.year) o];
          final late = coming.where((o) => o.expectedOn?.isBefore(today) ?? false).length;
          final q = _search.text.trim().toLowerCase();
          final rows = [
            for (final o in orders)
              if (_shows(o) &&
                  (q.isEmpty ||
                      '${o.code} ${all.supplierName(o)} ${o.salesOrderNo ?? ''} ${o.invoiceNo ?? ''} ${o.lines.map((l) => l.name).join(' ')}'
                          .toLowerCase()
                          .contains(q)))
                o,
          ];
          int count(bool Function(PurchaseOrder) test) => orders.where(test).length;
          Widget content(BuildContext context, bool roomy) {
            final wide = MediaQuery.sizeOf(context).width >= 700;
            void open(PurchaseOrder o) => _open(o, roomy: roomy);
            void details(IconData icon, String title, String subtitle, List<PurchaseOrder> list, int Function(PurchaseOrder) amount,
                    String Function(PurchaseOrder) note, {bool money = true}) =>
                showAppDialog<void>(
                  context: context,
                  builder: (_) => _OrdersDetails(
                      icon: icon, title: title, subtitle: subtitle, all: all, orders: list, amount: amount, note: note, money: money, onOpen: open),
                );
            return RefreshIndicator(
              onRefresh: () async => _refreshPurchases(ref, _scope),
              child: ListView(
                padding: pagePadding(context, top: 16, bottom: 40),
                children: [
                  PageActions(
                    text: 'What ${_scope.organisationName} buys from its suppliers: ordered, invoiced, received, paid and sent back.',
                    children: [
                      if (wide)
                        OutlinedButton.icon(
                          onPressed: _suppliers,
                          style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                          icon: const Icon(Icons.storefront_outlined, size: 18),
                          label: ShortcutLabel('Suppliers', OfficeKeys.suppliers.label),
                        )
                      else
                        IconButton(tooltip: 'Suppliers', onPressed: _suppliers, icon: const Icon(Icons.storefront_outlined)),
                      ExportButton(
                        compact: MediaQuery.sizeOf(context).width < officeExportNamed,
                        fileName: '${_scope.organisationName} purchases ${isoDay(today)}',
                        load: () async => _sheet(all),
                      ),
                      FilledButton.icon(
                        onPressed: _new,
                        style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: ShortcutLabel(wide ? 'New order' : 'New', OfficeKeys.add.label),
                      ),
                    ],
                  ),
                  if (orders.isEmpty)
                    EmptyState(
                      icon: Icons.local_shipping_outlined,
                      art: Art3D.truck,
                      title: 'No purchases yet',
                      message: 'Order from a supplier, then record their sales order and invoice, what you receive, and anything you send back. '
                          'Assets go into the register, supplies into the branch\'s stock, and what you owe into Payables, by themselves.',
                      actionLabel: 'New purchase order',
                      onAction: _new,
                    )
                  else ...[
                    ConsoleCells(columns: MediaQuery.sizeOf(context).width >= 900 ? 4 : 2, spacing: 12, children: [
                      PosStat(
                        icon: Icons.local_shipping_outlined,
                        value: '${coming.length}',
                        label: 'To come',
                        note: late > 0 ? '$late later than expected' : 'Orders not all received',
                        onTap: () => details(Icons.local_shipping_outlined, 'Still to come', 'Ordered, and not all received', coming, (o) => o.toCome,
                            (o) => o.expectedOn == null ? 'to come' : 'by ${formatShortDate(o.expectedOn!)}',
                            money: false),
                      ),
                      PosStat(
                        icon: Icons.account_balance_wallet_outlined,
                        value: formatNu(owing.fold(0, (n, o) => n + o.owed)),
                        label: 'Owed',
                        note: detailCount(owing.length, 'supplier invoice'),
                        onTap: () => details(Icons.account_balance_wallet_outlined, 'Owed to suppliers', 'Invoices on credit, not paid yet', owing,
                            (o) => o.owed, (o) => creditDueText(o.toPay?.dueOn)),
                      ),
                      PosStat(
                        icon: Icons.assignment_return_outlined,
                        value: '${returning.length}',
                        label: 'Returns',
                        note: 'Not credited yet',
                        onTap: () => details(Icons.assignment_return_outlined, 'Returns waiting', 'Sent back; the supplier\'s sales return is to come',
                            returning, (o) => o.returns.where((r) => r.waiting).fold(0, (n, r) => n + r.value), (o) => 'to be credited'),
                      ),
                      PosStat(
                        icon: Icons.shopping_bag_outlined,
                        value: formatNu(year.fold(0, (n, o) => n + o.cost)),
                        label: 'Bought',
                        note: 'This year, ${detailCount(year.length, 'order')}',
                        onTap: () => details(Icons.shopping_bag_outlined, 'Bought this year', 'Every order of ${today.year}, less what was credited', year,
                            (o) => o.cost, (o) => o.status.label),
                      ),
                    ]),
                    const SizedBox(height: 20),
                    PosFinder(
                      search: _search,
                      hint: 'Supplier, item or number',
                      focus: _searchFocus,
                      shortcut: OfficeKeys.find.label,
                      trailing: [if (ShortcutHint.shows(context)) const ShortcutsButton()],
                      onSearch: () => setState(() {}),
                      tabs: [
                        for (final (show, label, n) in [
                          (_Show.open, 'Open', count((o) => o.status.isOpen)),
                          (_Show.completed, 'Completed', count((o) => o.status == PurchaseStatus.completed)),
                          (_Show.cancelled, 'Cancelled', count((o) => o.cancelled)),
                          (_Show.all, 'All', orders.length),
                        ])
                          PosCategoryTab(label: label, count: n, selected: _show == show, onTap: () => setState(() => _show = show)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (rows.isEmpty && q.isNotEmpty)
                      EmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'No purchase found',
                        message: 'Nothing here matches "${_search.text.trim()}".',
                        actionLabel: 'Clear the search',
                        onAction: () => setState(_search.clear),
                      )
                    else if (rows.isEmpty)
                      EmptyNote(icon: Icons.local_shipping_outlined, message: _show == _Show.open ? 'No open orders.' : 'Nothing here.')
                    else
                      // A fresh list, from its first orders, for another tab or search.
                      _PurchaseTable(key: ValueKey('$_show-$q'), scope: _scope, all: all, orders: rows, opened: roomy ? _opened : null, rowKey: (o) => _rowKeys.of(o.id), onTap: open),
                  ],
                ],
              ),
            );
          }

          return PageShortcuts(
            title: 'Purchases',
            shortcuts: [
              PageShortcut(OfficeKeys.find, 'Find a purchase', orders.isEmpty ? null : _searchFocus.requestFocus),
              PageShortcut(OfficeKeys.add, 'New order', _new),
              PageShortcut(OfficeKeys.suppliers, 'Suppliers', _suppliers),
            ],
            guides: [
              (title: 'With the suppliers open', keys: [(OfficeKeys.add.label, 'Add supplier')]),
              officeWindowGuide('With an order or a form open', change: 'Change the order, until it is invoiced', remove: 'Cancel the order, or remove its invoice'),
            ],
            child: SidePanelLayout(
              builder: content,
              panel: _opened == null ? null : PurchaseDialog(key: ValueKey(_opened), scope: _scope, orderId: _opened!),
              onClose: () => SidePanelLayout.keepInPlace(_opened == null ? null : _rowKeys.of(_opened!), () => setState(() => _opened = null)),
            ),
          );
        },
      ),
    );
  }

  Spreadsheet _sheet(Purchases all) => Spreadsheet(
        sheetName: 'Purchases',
        headings: const ['Order', 'Supplier', 'Branch', 'For', 'Ordered on', 'Status', 'Item', 'Ordered', 'Agreed', 'Received', 'Sent back', 'Price of one',
          'Sales order', 'Invoice', 'Invoice date', 'Invoice total', 'Owed', 'Credited'],
        rows: [
          for (final o in all.orders)
            for (final (i, l) in o.lines.indexed)
              [o.code, all.supplierName(o), _scope.branchName(o.venueId), o.category.label, o.orderedOn, o.status.label, l.name, l.quantity,
                l.agreedQuantity, l.received, l.returned, l.price, o.salesOrderNo, o.invoiceNo, o.invoicedOn,
                // The order's own amounts once, on its first item: a column adds up.
                i == 0 ? o.invoiceTotal : null, i == 0 ? o.owed : null, i == 0 ? o.credited : null],
        ],
      );
}

/// The widths of the purchases' columns at a computer.
const _orderedWidth = 126.0;
const _statusWidth = 190.0;
const _moneyWidth = 124.0;

/// The purchases as one table, each month a band, the newest first.
class _PurchaseTable extends StatelessWidget {
  final OfficeScope scope;
  final Purchases all;
  final List<PurchaseOrder> orders;
  final ValueChanged<PurchaseOrder> onTap;

  /// The one open beside them.
  final String? opened;
  final Key Function(PurchaseOrder) rowKey;

  const _PurchaseTable({super.key, required this.scope, required this.all, required this.orders, this.opened, required this.rowKey, required this.onTap});

  @override
  Widget build(BuildContext context) => PosTable<PurchaseOrder>(
        noun: 'order',
        selected: (o) => o.id == opened,
        rowKey: rowKey,
        rows: [...orders]..sort((a, b) {
            final day = b.orderedOn.compareTo(a.orderedOn);
            return day != 0 ? day : b.number.compareTo(a.number);
          }),
        band: (o) => formatMonth(o.orderedOn),
        // A cancelled order was never bought.
        bandTotal: (list) => formatNu(list.fold(0, (n, o) => o.cancelled ? n : n + o.total)),
        columns: [
          PosColumn('Supplier', sortBy: (o) => all.supplierName(o).toLowerCase()),
          PosColumn('Ordered', width: _orderedWidth, fullOnly: true, sortBy: (o) => o.orderedOn),
          PosColumn('Status', width: _statusWidth, sortBy: (o) => o.status.index),
          PosColumn('Owed', width: _moneyWidth, right: true, fullOnly: true, sortBy: (o) => o.owed),
          PosColumn('Total', width: _moneyWidth, right: true, sortBy: (o) => o.total),
        ],
        row: (o, wide, full) => _PurchaseRow(
          order: o,
          supplier: all.supplierName(o),
          branch: scope.manyBranches ? scope.branchName(o.venueId) : null,
          wide: wide,
          full: full,
          onTap: () => onTap(o),
        ),
      );
}

/// A purchase: its supplier, number and items, where it stands, and what it
/// costs and is still owed.
class _PurchaseRow extends StatelessWidget {
  final PurchaseOrder order;
  final String supplier;
  final String? branch;
  final bool wide;

  /// Room for the day and what is owed in columns of their own.
  final bool full;
  final VoidCallback onTap;

  const _PurchaseRow({required this.order, required this.supplier, this.branch, required this.wide, required this.full, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final o = order;
    final on = !o.cancelled;
    const figures = [FontFeature.tabularFigures()];
    final small = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: brand.muted, fontFeatures: figures);
    final strong = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: on ? ink.heading : brand.muted, fontFeatures: figures);
    final plain = strong.copyWith(fontWeight: FontWeight.w500, color: on ? ink.body : brand.muted);
    final about = [o.code, if (!full) formatShortDate(o.orderedOn), o.lines.map((l) => l.name).join(', '), if (branch != null) branch!].join(' · ');
    final mark = Opacity(opacity: on ? 1 : 0.55, child: PosMonogram(name: supplier));
    // A quiet dot once it's over, so what is still to do stands out.
    final status = o.status.isOpen
        ? StatusChip(label: o.status.label, color: _statusColor(context, o.status))
        : PosQuietStatus(o.status.label, on: on);
    final owed = Text('${formatNu(o.owed)} owed', style: small.copyWith(fontSize: 12));
    Widget money(String text, TextStyle style) =>
        SizedBox(width: _moneyWidth, child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: style));
    final total = formatNu(o.total);
    final open = Icon(Icons.chevron_right_rounded, size: 20, color: brand.muted);
    final name = Text(supplier, maxLines: wide ? 1 : 2, overflow: TextOverflow.ellipsis, style: strong);
    return InkWell(
      onTap: onTap,
      hoverColor: brand.accent.withValues(alpha: brand.isLight ? 0.04 : 0.08),
      child: wide
          ? Padding(
              padding: PosTable.rowPadding,
              child: Row(children: [
                mark,
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      name,
                      const SizedBox(height: 2),
                      Text(about, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
                    ]),
                  ),
                ),
                if (full) SizedBox(width: _orderedWidth, child: Text(formatShortDate(o.orderedOn), style: plain)),
                SizedBox(width: _statusWidth, child: Align(alignment: Alignment.centerLeft, child: status)),
                if (full) money(o.owed == 0 ? '–' : formatNu(o.owed), plain),
                if (full)
                  money(total, strong)
                else
                  SizedBox(
                    width: _moneyWidth,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(total, style: strong), if (o.owed > 0) owed]),
                  ),
                SizedBox(width: PosTable.openWidth, child: Align(alignment: Alignment.centerRight, child: open)),
              ]),
            )
          : Padding(
              padding: const EdgeInsets.fromLTRB(14, 11, 8, 11),
              child: Row(children: [
                mark,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: name),
                      const SizedBox(width: 12),
                      Text(total, style: strong),
                    ]),
                    const SizedBox(height: 3),
                    Text(about, maxLines: 2, overflow: TextOverflow.ellipsis, style: small),
                    const SizedBox(height: 6),
                    // The whole width, so the longest status fits; what's owed goes under it if it must.
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [status, if (o.owed > 0) owed],
                      ),
                    ),
                  ]),
                ),
                const SizedBox(width: 2),
                open,
              ]),
            ),
    );
  }
}
