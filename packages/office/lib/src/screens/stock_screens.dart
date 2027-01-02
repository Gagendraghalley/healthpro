import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/books.dart';
import '../data/office_models.dart';
import '../data/office_repository.dart';
import '../office_permissions.dart';
import '../office_routes.dart';
import '../shell/office_navigation.dart';
import '../widgets/office_form.dart';
import '../widgets/office_widgets.dart';
import 'stock_import.dart';

enum _Show { all, low, off }

/// What a branch uses up. What it sells is in Sales & counter → Items & stock
/// ([StockDialog] is the window of both).
class StockScreen extends StatelessWidget {
  final String venueId;
  final bool add;

  const StockScreen({super.key, required this.venueId, this.add = false});

  @override
  Widget build(BuildContext context) => OfficePage(
        venueId: venueId,
        title: 'Supplies stock',
        permissions: const [OfficePermission.assets],
        builder: (context, scope) => _StockPage(scope: scope, add: add),
      );
}

class _StockPage extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final bool add;

  const _StockPage({required this.scope, required this.add});

  @override
  ConsumerState<_StockPage> createState() => _StockPageState();
}

class _StockPageState extends ConsumerState<_StockPage> {
  /// Each branch keeps its own stock: one at a time.
  String? _picked;
  String get _branch => _picked ?? _scope.venueId;
  _Show _show = _Show.all;

  /// The item open beside the list.
  String? _opened;
  final _rowKeys = RowKeys();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  OfficeScope get _scope => widget.scope;

  @override
  void initState() {
    super.initState();
    if (widget.add) WidgetsBinding.instance.addPostFrameCallback((_) => _edit());
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _edit() async {
    if (!mounted) return;
    final saved = await showAppDialog<bool>(context: context, builder: (_) => StockItemDialog(scope: _scope, branchId: _branch));
    if (saved == true) refreshBooks(ref);
  }

  Future<void> _import(Stock stock) async {
    final saved = await showStockImport(context, ref, scope: _scope, branchId: _branch, stock: stock, goods: false);
    if (saved && mounted) refreshBooks(ref);
  }

  void _open(StockItem i, {required bool roomy}) => roomy
      ? SidePanelLayout.keepInPlace(_rowKeys.of(i.id), () => setState(() => _opened = i.id))
      : showAppDialog<void>(context: context, builder: (_) => StockDialog(scope: _scope, itemId: i.id));

  @override
  Widget build(BuildContext context) {
    final provider = stockProvider(_scope.venueId);
    return AppPage(
      title: 'Supplies stock',
      body: AsyncValueView<Stock>(
        value: ref.watch(provider),
        onRetry: () => ref.invalidate(provider),
        data: (stock) {
          final brand = context.brand;
          final items = [for (final i in stock.items) if (i.venueId == _branch && !i.isGoods) i];
          final kept = [for (final i in items) if (i.isActive) i];
          final low = [for (final i in kept) if (i.isLow || i.isOut) i];
          final q = _search.text.trim().toLowerCase();
          final rows = [
            for (final i in switch (_show) { _Show.all => kept, _Show.low => low, _Show.off => [for (final i in items) if (!i.isActive) i] })
              if (q.isEmpty || i.name.toLowerCase().contains(q)) i,
          ];
          int sum(Iterable<StockItem> list, int Function(StockItem) of) => list.fold(0, (n, i) => n + of(i));
          void toGoods() => context.go(OfficeRoutes.goodsFor(_branch));
          Widget content(BuildContext context, bool roomy) {
            final wide = MediaQuery.sizeOf(context).width >= 700;
            void open(StockItem i) => _open(i, roomy: roomy);
            void details(IconData icon, Color color, String title, String subtitle, List<StockItem> list, String Function(StockItem) value,
                    String Function(StockItem) note, List<(String, String)> facts, String empty) =>
                showAppDialog<void>(
                  context: context,
                  builder: (context) => DetailsDialog(icon: icon, color: color, title: title, subtitle: subtitle, children: [
                    DetailFacts(facts),
                    if (list.isEmpty) DetailEmpty(empty) else const DetailHeading('Items'),
                    if (list.isNotEmpty)
                      DetailRows([
                        for (final i in list)
                          DetailRow(title: i.name, subtitle: note(i), value: value(i), onTap: () {
                            // Beside the list it would open behind this window.
                            if (roomy) Navigator.pop(context);
                            open(i);
                          }),
                      ]),
                  ]),
                );
            return RefreshIndicator(
              onRefresh: () async => refreshBooks(ref),
              child: ListView(padding: pagePadding(context, top: 16, bottom: 40), children: [
                PageActions(
                  text: 'Supplies on hand at the branch. Goods sold at the counter are in Sales & counter → Items & stock.',
                  children: [
                    if (!wide)
                      IconButton(
                        tooltip: 'Goods to sell',
                        onPressed: toGoods,
                        icon: const Icon(Icons.point_of_sale_rounded),
                      )
                    else
                      OutlinedButton.icon(
                        onPressed: toGoods,
                        style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                        icon: const Icon(Icons.point_of_sale_rounded, size: 18),
                        label: ShortcutLabel('Goods to sell', OfficeKeys.goods.label),
                      ),
                    ExportButton(
                        compact: MediaQuery.sizeOf(context).width < officeExportNamed, fileName: '${_scope.branchName(_branch)} supplies ${isoDay(BhutanTime.today())}', load: () async => _sheet(items)),
                    ImportButton(compact: MediaQuery.sizeOf(context).width < 1100, onPressed: () => _import(stock)),
                    FilledButton.icon(
                      onPressed: _edit,
                      style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: ShortcutLabel(wide ? 'Add item' : 'Add', OfficeKeys.add.label),
                    ),
                  ],
                ),
                if (_scope.manyBranches) ...[
                  BranchField(branches: _scope.branches, value: _branch, onChanged: (v) => setState(() => _picked = v ?? _picked)),
                  const SizedBox(height: 16),
                ],
                if (items.isEmpty)
                  EmptyState(
                    icon: Icons.inventory_outlined,
                    art: Art3D.package,
                    title: 'No supplies yet',
                    message: 'Add what this branch uses up, like towels or cleaning supplies, with how many there are now.',
                    actionLabel: 'Add an item',
                    onAction: _edit,
                  )
                else ...[
                  ConsoleCells(columns: 2, spacing: 12, children: [
                    PosStat(
                      icon: Icons.inventory_2_outlined,
                      value: formatNu(sum(kept, (i) => i.value)),
                      label: 'Stock value',
                      note: detailCount(kept.length, 'item'),
                      onTap: () => details(
                          Icons.inventory_2_outlined, brand.accent, 'Stock value', 'What everything on hand cost to buy',
                          [...kept]..sort((a, b) => b.value.compareTo(a.value)),
                          (i) => formatBalance(i.value), (i) => '${i.amount} at ${formatNu(i.cost)} on average',
                          [(formatNu(sum(kept, (i) => i.value)), 'Cost')],
                          'Nothing in stock.'),
                    ),
                    PosStat(
                      icon: Icons.warning_amber_rounded,
                      value: '${low.length}',
                      label: 'Low stock',
                      note: low.isEmpty ? 'Nothing to reorder' : '${low.where((i) => i.isOut).length} out of stock',
                      onTap: () => details(Icons.warning_amber_rounded, brand.warning, 'Low stock', 'At or under the reorder level, or out of stock', low,
                          (i) => '${i.quantity} on hand', (i) => i.lowAt == null ? 'Out of stock' : 'Reorder level ${i.lowAt}',
                          [('${low.length}', 'Low stock'), ('${low.where((i) => i.isOut).length}', 'Out of stock')], 'Nothing is low on stock.'),
                    ),
                  ]),
                  const SizedBox(height: 20),
                  PosFinder(
                    search: _search,
                    hint: 'Find an item',
                    focus: _searchFocus,
                    shortcut: OfficeKeys.find.label,
                    trailing: [if (ShortcutHint.shows(context)) const ShortcutsButton()],
                    onSearch: () => setState(() {}),
                    tabs: [
                      for (final (show, label, count) in [
                        (_Show.all, 'All', kept.length),
                        (_Show.low, 'Low stock', low.length),
                        (_Show.off, 'Inactive', items.length - kept.length),
                      ])
                        PosCategoryTab(label: label, count: count, selected: _show == show, onTap: () => setState(() => _show = show)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (rows.isEmpty && q.isNotEmpty)
                    EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'No item found',
                      message: 'Nothing here matches "${_search.text.trim()}".',
                      actionLabel: 'Clear the search',
                      onAction: () => setState(_search.clear),
                    )
                  else if (rows.isEmpty)
                    EmptyNote(icon: Icons.inventory_outlined, message: _show == _Show.low ? 'Nothing is low on stock.' : 'Nothing here.')
                  else
                    // A fresh list, from its first items, for another tab, branch or search.
                    _StockTable(key: ValueKey('$_branch-$_show-$q'), items: rows, opened: roomy ? _opened : null, rowKey: (i) => _rowKeys.of(i.id), onTap: open),
                ],
              ]),
            );
          }

          return PageShortcuts(
            title: 'Supplies stock',
            shortcuts: [
              PageShortcut(OfficeKeys.find, 'Find an item', items.isEmpty ? null : _searchFocus.requestFocus),
              PageShortcut(OfficeKeys.add, 'Add item', _edit),
              PageShortcut(OfficeKeys.goods, 'Goods to sell', toGoods),
            ],
            guides: [officeWindowGuide('With an item or a form open', change: 'Change item')],
            child: SidePanelLayout(
              builder: content,
              // Of this branch, and still a supply.
              panel: items.any((i) => i.id == _opened) ? StockDialog(key: ValueKey(_opened), scope: _scope, itemId: _opened!) : null,
              onClose: () => SidePanelLayout.keepInPlace(_opened == null ? null : _rowKeys.of(_opened!), () => setState(() => _opened = null)),
            ),
          );
        },
      ),
    );
  }

  Spreadsheet _sheet(List<StockItem> items) => Spreadsheet(
        sheetName: 'Supplies',
        headings: [
          'Item', 'Branch', 'Unit', 'On hand', 'Reorder level', 'Average cost', 'Stock value',
        ],
        rows: [
          for (final i in items)
            [
              i.name, _scope.branchName(i.venueId), i.unit, i.quantity, i.lowAt, i.cost, i.value,
            ],
        ],
      );
}

/// How an item stands, the ones to reorder first.
enum _Level {
  out('Out of stock'),
  low('Low stock'),
  ok('In stock'),
  off('Inactive');

  const _Level(this.label);
  final String label;

  static _Level of(StockItem i) => !i.isActive ? off : i.isOut ? out : i.isLow ? low : ok;
}

/// The widths of the stock list's columns at a computer.
const _statusWidth = 140.0;
const _handWidth = 130.0;
const _moneyWidth = 124.0;

/// The stock as one table, in bands by how each item stands, what is out first.
class _StockTable extends StatelessWidget {
  final List<StockItem> items;
  final ValueChanged<StockItem> onTap;

  /// The one open beside them.
  final String? opened;
  final Key Function(StockItem) rowKey;

  const _StockTable({super.key, required this.items, this.opened, required this.rowKey, required this.onTap});

  @override
  Widget build(BuildContext context) => PosTable<StockItem>(
        noun: 'item',
        selected: (i) => i.id == opened,
        rowKey: rowKey,
        rows: [for (final level in _Level.values) for (final i in items) if (_Level.of(i) == level) i],
        band: (i) => _Level.of(i).label,
        bandTotal: (list) => formatBalance(list.fold(0, (n, i) => n + i.value)),
        columns: [
          PosColumn('Item', sortBy: (i) => i.name.toLowerCase()),
          const PosColumn('Status', width: _statusWidth),
          PosColumn('On hand', width: _handWidth, right: true, sortBy: (i) => i.quantity),
          PosColumn('Average cost', width: _moneyWidth + 10, right: true, fullOnly: true, sortBy: (i) => i.cost),
          PosColumn('Stock value', width: _moneyWidth, right: true, sortBy: (i) => i.value),
        ],
        row: (i, wide, full) => _StockRow(item: i, wide: wide, full: full, onTap: () => onTap(i)),
      );
}

/// A line of the stock: the item's initials (as at the counter), its name, how it stands, how many, and what they're worth.
class _StockRow extends StatelessWidget {
  final StockItem item;
  final bool wide;

  /// Room for the average cost too.
  final bool full;
  final VoidCallback onTap;

  const _StockRow({required this.item, required this.wide, required this.full, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final level = _Level.of(item);
    final on = item.isActive;
    const figures = [FontFeature.tabularFigures()];
    final small = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: brand.muted, fontFeatures: figures);
    final strong = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: on ? ink.heading : brand.muted, fontFeatures: figures);
    final plain = strong.copyWith(fontWeight: FontWeight.w500, color: on ? ink.body : brand.muted);
    final about = item.lowAt == null ? 'Used here' : 'Reorder level ${item.lowAt}';
    final mark = Opacity(opacity: on ? 1 : 0.55, child: PosMonogram(name: item.name));
    // A quiet dot for the usual, so what to reorder stands out.
    final status = switch (level) {
      _Level.out => StatusChip(label: level.label, color: brand.danger, icon: Icons.error_outline_rounded),
      _Level.low => StatusChip(label: level.label, color: brand.warning, icon: Icons.warning_amber_rounded),
      _ => PosQuietStatus(level.label, on: on),
    };
    Widget money(String text, TextStyle style, [double width = _moneyWidth]) =>
        SizedBox(width: width, child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: style));
    final open = Icon(Icons.chevron_right_rounded, size: 20, color: brand.muted);
    final name = Text(item.name, maxLines: wide ? 1 : 2, overflow: TextOverflow.ellipsis, style: strong);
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
                SizedBox(width: _statusWidth, child: Align(alignment: Alignment.centerLeft, child: status)),
                money(item.amount, strong, _handWidth),
                if (full) money(formatNu(item.cost), plain, _moneyWidth + 10),
                money(formatBalance(item.value), strong),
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
                    name,
                    const SizedBox(height: 3),
                    Text(about, maxLines: 2, overflow: TextOverflow.ellipsis, style: small),
                  ]),
                ),
                const SizedBox(width: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                  Text(item.amount, style: strong),
                  const SizedBox(height: 3),
                  Text(formatBalance(item.value), style: small),
                ]),
                const SizedBox(width: 2),
                open,
              ]),
            ),
    );
  }
}

/// One item: how many, what they cost, everything that happened to it, and
/// what to record next. Beside its list on a wide window ([SidePanelLayout]),
/// else a window over it.
class StockDialog extends ConsumerWidget {
  final OfficeScope scope;
  final String itemId;

  /// For what is sold ([GoodsStockBook.details]): what its seller says of it, and
  /// its form there.
  final List<(String, String)> Function(WidgetRef ref)? facts;
  final Future<bool> Function()? onChange;

  const StockDialog({super.key, required this.scope, required this.itemId, this.facts, this.onChange});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    final item = ref.watch(stockProvider(scope.venueId)).valueOrNull?.items.where((i) => i.id == itemId).firstOrNull;
    if (item == null) {
      return const DetailsDialog(
          icon: Icons.inventory_outlined, color: BrandColors.blue, title: 'Stock', subtitle: 'Reading it...', children: [Center(child: HealthProLoader())]);
    }
    final moves = ref.watch(stockMovesProvider(itemId));
    Future<void> form(Widget dialog) async {
      final saved = await showAppDialog<bool>(context: context, builder: (_) => dialog);
      if (saved == true && context.mounted) refreshBooks(ref);
    }

    Future<void> undo(StockMove m) async {
      final sure = await confirmAction(context,
          title: 'Undo this?',
          message: '${m.change} × ${item.name} bought for ${formatNu(m.value)} leave the stock, and the expense goes too.',
          confirmLabel: 'Undo',
          destructive: true);
      if (!sure || !context.mounted) return;
      final ok = await runAction(context, () => ref.read(officeRepositoryProvider).undoStockBought(m.id), success: 'Undone');
      if (ok && context.mounted) refreshBooks(ref);
    }

    void record(StockMoveKind k) => form(StockRecordDialog(scope: scope, item: item, kind: k));
    Future<void> change() async {
      if (onChange == null) return form(StockItemDialog(scope: scope, branchId: item.venueId, item: item, goods: item.isGoods));
      final removed = await onChange!();
      if (removed && context.mounted) SidePanel.close(context);
    }

    Future<void> toSupplies() async {
      final sure = await confirmAction(context,
          title: 'Move ${item.name} to supplies?',
          message: 'Its stock goes to Office → Supplies stock, to be used up here. Its price stays, and selling it takes nothing out.',
          confirmLabel: 'Move');
      if (!sure || !context.mounted) return;
      final ok = await runAction(
          context,
          () => ref.read(officeRepositoryProvider).saveStockItem(
              scope.venueId, {'branch_id': item.venueId, 'name': item.name, 'unit': item.unit, 'low_at': '${item.lowAt ?? ''}', 'is_active': item.isActive},
              itemId: item.id),
          success: 'Moved to supplies');
      if (!ok || !context.mounted) return;
      refreshBooks(ref);
      SidePanel.close(context);
    }

    final about = facts?.call(ref) ?? const <(String, String)>[];
    final movable = onChange != null && item.isGoods && scope.can(OfficePermission.assets);
    final inPanel = SidePanel.maybeOf(context) != null;
    final window = DetailsDialog(
      icon: Icons.inventory_outlined,
      color: brand.accent,
      title: item.name,
      subtitle: [scope.branchName(item.venueId), if (item.price != null && about.isEmpty) 'sells for ${formatNu(item.price!)}', if (!item.isActive) item.isGoods ? 'not tracked' : 'inactive'].join(' · '),
      actions: [
        if (inPanel)
          FilledButton.icon(onPressed: change, icon: const Icon(Icons.edit_outlined, size: 18), label: ShortcutLabel('Change item', OfficeKeys.change.label))
        else
          TextButton(onPressed: change, child: ShortcutLabel('Change item', OfficeKeys.change.label)),
        if (!inPanel) FilledButton(onPressed: () => Navigator.pop(context), child: const ShortcutLabel('Close', WindowKeys.close)),
      ],
      children: [
        DetailFacts([
          (item.amount, 'On hand'),
          (formatNu(item.cost), 'Average cost'),
          (formatBalance(item.value), 'Stock value'),
          if (inPanel) ...about,
        ]),
        if (about.isNotEmpty && !inPanel) ...[const SizedBox(height: 10), DetailFacts(about)],
        if (item.quantity < 0)
          const DetailNote(
              icon: Icons.info_outline_rounded, text: 'More were sold than the book had. Record what was bought, or count what is on the shelf.'),
        if (item.sold != 0 || item.takings != 0)
          DetailNote(
              icon: Icons.trending_up_rounded,
              color: brand.success,
              text: 'This month ${item.sold} sold for ${formatNu(item.takings)}, cost ${formatNu(item.costSold)}: ${formatBalance(item.profit)} profit${item.takings > 0 ? ' (${(item.profit * 100 / item.takings).round()}% margin)' : ''}.'),
        const SizedBox(height: 14),
        DetailActions([
          for (final (i, k) in StockMoveKind.recorded.indexed)
            DetailAction(icon: _moveIcon(k), label: k.label, keys: TabKeys.keysAt(i)!.label, onPressed: () => record(k)),
          if (movable) DetailAction(icon: Icons.drive_file_move_outlined, label: 'Move to supplies', keys: 'M', onPressed: toSupplies),
        ]),
        const DetailHeading('Stock movements'),
        moves.when(
          loading: () => const Center(child: Padding(padding: EdgeInsets.all(20), child: HealthProLoader())),
          error: (e, _) => DetailEmpty(friendlyError(e)),
          data: (list) => list.isEmpty
              ? const DetailEmpty('Nothing yet.')
              : DetailRows([
                  for (final m in list)
                    DetailRow(
                      leading: Icon(_moveIcon(m.kind), size: 20, color: brand.muted),
                      title: m.undone ? '${m.kind.label} (undone)' : m.kind.label,
                      subtitle: [formatShortDate(m.day), if (m.note != null) m.note!, if (m.by != null) m.by!].join(' · '),
                      value: m.change == 0 ? formatBalance(m.value) : m.change > 0 ? '+${m.change}' : '${m.change}',
                      valueNote: m.change == 0 ? 'cost adjusted' : '${m.after} on hand · ${formatNu(m.value.abs())}',
                      valueColor: m.change > 0 ? brand.readable(brand.success) : null,
                      trailing: m.kind == StockMoveKind.bought && !m.undone
                          ? IconButton(tooltip: 'Undo', icon: const Icon(Icons.undo_rounded, size: 20), onPressed: () => undo(m))
                          : null,
                    ),
                ]),
        ),
      ],
    );
    return PageShortcuts(shortcuts: [
      PageShortcut(OfficeKeys.change, 'Change item', change),
      for (final (i, k) in StockMoveKind.recorded.indexed) PageShortcut(TabKeys.keysAt(i)!, k.label, () => record(k)),
      if (movable) PageShortcut(ShortcutKeys.character('M'), 'Move to supplies', toSupplies),
    ], child: window);
  }
}

IconData _moveIcon(StockMoveKind k) => switch (k) {
      StockMoveKind.opening => Icons.flag_outlined,
      StockMoveKind.purchase => Icons.local_shipping_outlined,
      StockMoveKind.returned => Icons.assignment_return_outlined,
      StockMoveKind.bought => Icons.add_shopping_cart_rounded,
      StockMoveKind.boughtUndone => Icons.undo_rounded,
      StockMoveKind.sale => Icons.point_of_sale_rounded,
      StockMoveKind.saleVoid => Icons.undo_rounded,
      StockMoveKind.used => Icons.front_hand_outlined,
      StockMoveKind.damaged => Icons.delete_outline_rounded,
      StockMoveKind.count => Icons.fact_check_outlined,
    };

/// A new item in [branchId]'s stock ([item] null), or changes to one. A new
/// one is a supply, or ([goods]) one in Items & stock already, tracked from
/// now under its name there; changing that moves it to the other page.
class StockItemDialog extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final String branchId;
  final StockItem? item;
  final bool goods;

  /// The price-list item to track, picked already.
  final ({String id, String name})? track;

  const StockItemDialog({super.key, required this.scope, required this.branchId, this.item, this.goods = false, this.track});

  @override
  ConsumerState<StockItemDialog> createState() => _StockItemDialogState();
}

enum _Sells { no, listed, add }

class _StockItemDialogState extends OfficeFormState<StockItemDialog> {
  late final StockItem? _old = widget.item;
  late final _name = TextEditingController(text: _old?.name ?? widget.track?.name);
  late final _unit = TextEditingController(text: _old?.unit ?? 'piece');
  late final _low = TextEditingController(text: _old?.lowAt == null ? '' : '${_old!.lowAt}');
  final _count = TextEditingController();
  final _cost = MoneyController();
  final _price = MoneyController();
  late _Sells _sells = widget.goods ? _Sells.listed : _Sells.no;
  late String? _salesItem = _old?.salesItemId ?? widget.track?.id;
  late bool _active = _old?.isActive ?? true;

  @override
  void dispose() {
    for (final c in [_name, _unit, _low, _count, _cost, _price]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final free = ref.watch(stockProvider(widget.scope.venueId)).valueOrNull?.priceList ?? const [];
    final listed = [
      if (_old?.salesItemId != null) DropdownOption(_old!.salesItemId!, '${_old.name} · ${formatNu(_old.price ?? 0)}'),
      for (final p in free) if (p.venueId == widget.branchId) DropdownOption(p.id, '${p.name} · ${formatNu(p.price)}'),
    ];
    // Adding to the price list is Sales management's.
    final canPrice = widget.scope.can('sales.manage');
    final tracking = _old == null && widget.goods;
    final pick = SearchableDropdown<String>(
      options: listed,
      value: listed.any((o) => o.value == _salesItem) ? _salesItem : null,
      onChanged: (v) => setState(() {
        _salesItem = v;
        if (tracking || _name.text.trim().isEmpty) _name.text = free.where((p) => p.id == v).firstOrNull?.name ?? '';
      }),
      decoration: const InputDecoration(labelText: 'Item sold *', helperText: 'Each one sold takes one out of the stock'),
      hint: listed.isEmpty ? 'Every item is tracked already' : 'Choose',
      validator: (v) => v == null ? 'Choose the item' : null,
    );
    return dialog(
      icon: Icons.inventory_outlined,
      title: _old != null ? 'Change ${_old.name}' : widget.goods ? 'Track an existing item' : 'New supply',
      subtitle: 'In the stock of ${widget.scope.branchName(widget.branchId)}.',
      save: _old != null ? 'Save' : widget.goods ? 'Track' : 'Add',
      onSave: () => submit(
          () => ref.read(officeRepositoryProvider).saveStockItem(
                widget.scope.venueId,
                {
                  'branch_id': widget.branchId,
                  'name': _name.text.trim(),
                  'unit': _unit.text.trim(),
                  'low_at': _low.text.trim(),
                  'is_active': _active,
                  if (_sells == _Sells.listed) 'sales_item_id': _salesItem,
                  if (_sells == _Sells.add) 'selling_price': '${amountOf(_price)}',
                  if (_old == null) 'opening_quantity': '${amountOf(_count)}',
                  if (_old == null) 'opening_cost': '${amountOf(_cost)}',
                },
                itemId: _old?.id,
              ),
          _old == null ? 'In stock' : 'Saved'),
      children: [
        if (tracking) pick else text(_name, 'Name', max: 100, required: true, hint: widget.goods ? 'Bottled water' : 'Hand towels'),
        formGap,
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: TextFormField(
                controller: _unit, maxLength: 20, decoration: const InputDecoration(labelText: 'Unit', hintText: 'piece, bottle, kg', counterText: '')),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextFormField(
              controller: _low,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Reorder level', hintText: '5', helperText: 'Tells you at this many'),
              validator: (v) => (v ?? '').trim().isEmpty ? null : Validators.wholeNumber(v, min: 0, max: 100000),
            ),
          ),
        ]),
        if (_old != null) const FieldLabel('Sold at the counter?'),
        if (_old != null) Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (s, label) in [if (widget.scope.can(OfficePermission.assets)) (_Sells.no, 'No, used here'), (_Sells.listed, 'In Items & stock'), if (canPrice) (_Sells.add, 'Add to Items & stock')])
            ChoiceChip(label: Text(label), selected: _sells == s, onSelected: (_) => setState(() => _sells = s)),
        ]),
        if (_old != null && (_sells != _Sells.no) != widget.goods) ...[
          const SizedBox(height: 6),
          FormHint(widget.goods ? 'It moves to Office → Supplies stock.' : 'It moves to Sales & counter → Items & stock.'),
        ],
        if (_old != null && _sells == _Sells.listed) ...[formGap, pick],
        if (_sells == _Sells.add) ...[formGap, AmountField(controller: _price, label: 'Price at the counter', max: 1000000)],
        if (_old == null) ...[
          const FieldLabel('Opening stock'),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: TextFormField(
                controller: _count,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Quantity', hintText: '0'),
                validator: (v) => (v ?? '').trim().isEmpty ? null : Validators.wholeNumber(v, min: 0, max: 100000),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: AmountField(controller: _cost, label: 'Unit cost', required: false, max: 1000000)),
          ]),
          const SizedBox(height: 6),
          const FormHint('Leave the cost empty when what you paid is already in Expenses, or it counts twice.'),
        ] else
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _active,
            onChanged: (v) => setState(() => _active = v),
            title: const Text('Track stock', style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: const Text('Off: it leaves the list, and the counter stops counting it'),
          ),
      ],
    );
  }
}

/// Bought without an order, used, damaged, or counted.
class StockRecordDialog extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final StockItem item;
  final StockMoveKind kind;

  const StockRecordDialog({super.key, required this.scope, required this.item, required this.kind});

  @override
  ConsumerState<StockRecordDialog> createState() => _StockRecordDialogState();
}

class _StockRecordDialogState extends OfficeFormState<StockRecordDialog> {
  late final StockItem _item = widget.item;
  late final StockMoveKind _kind = widget.kind;
  final _count = TextEditingController();
  final _amount = MoneyController();
  final _from = TextEditingController();
  final _note = TextEditingController();
  DateTime? _on = BhutanTime.today();
  PaymentMethod _method = PaymentMethod.cash;
  CreditTerms? _terms;
  String? _drawer;

  bool get _bought => _kind == StockMoveKind.bought;
  bool get _counting => _kind == StockMoveKind.count;
  bool get _cash => _method == PaymentMethod.cash || (_terms?.paid.any((p) => p.method == PaymentMethod.cash) ?? false);

  @override
  void dispose() {
    for (final c in [_count, _amount, _from, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final typed = _count.text.trim().isNotEmpty;
    final change = amountOf(_count) - _item.quantity;
    return dialog(
      icon: _moveIcon(_kind),
      title: switch (_kind) {
        StockMoveKind.bought => 'Stock in: ${_item.name}',
        StockMoveKind.used => '${_item.name} used',
        StockMoveKind.damaged => '${_item.name} damaged',
        _ => 'Stock count: ${_item.name}',
      },
      subtitle: switch (_kind) {
        StockMoveKind.bought => 'Bought without a purchase order. It goes into Expenses as stock too.',
        StockMoveKind.used => 'Used at the branch, not sold. ${_item.amount} in stock.',
        StockMoveKind.damaged => 'Broken, expired or thrown away. ${_item.amount} in stock.',
        _ => 'The book says ${_item.amount}. What is missing counts as lost.',
      },
      save: 'Record',
      onSave: () => submit(
          () => ref.read(officeRepositoryProvider).recordStock(_item.id, {
                'kind': _kind.value,
                'quantity': '${amountOf(_count)}',
                'on_day': isoDay(_on!),
                'note': _note.text.trim(),
                if (_bought) ...{
                  'amount': '${amountOf(_amount)}',
                  'paid_to': _from.text.trim(),
                  'method': CreditTerms.wireMethod(_method, _terms),
                  if (_terms != null) 'credit': _terms!.toJson(),
                  if (_cash && _drawer != null) 'drawer_id': _drawer,
                },
              }),
          'Recorded'),
      children: [
        CountField(
            controller: _count,
            label: _counting ? 'How many are there *' : 'How many *',
            min: _counting ? 0 : 1,
            max: _bought || _counting ? 100000 : _item.quantity.clamp(1, 100000),
            onChanged: () => setState(() {})),
        if (_counting && typed) ...[
          const SizedBox(height: 6),
          FormHint(change == 0 ? 'The same as the book.' : change < 0 ? '${-change} missing: about ${formatNu(-change * _item.cost)}.' : '$change more than the book.'),
        ],
        formGap,
        if (_bought) ...[
          AmountField(controller: _amount, label: 'What they cost in all', min: 1, max: 10000000, onChanged: (_) => setState(() {})),
          if (amountOf(_count) > 0 && amountOf(_amount) > 0) ...[
            const SizedBox(height: 6),
            FormHint('About ${formatNu((amountOf(_amount) / amountOf(_count)).round())} each.'),
          ],
          formGap,
          text(_from, 'Bought from', max: 100, required: _method == PaymentMethod.credit),
          formGap,
        ],
        // A count is of what is there now.
        if (!_counting) ...[day('Day', _on, (d) => _on = d), formGap],
        text(_note, 'Note', max: 300, maxLines: 3),
        if (_bought) ...[
          const FieldLabel('How it is paid *'),
          PaidWithFields(
            total: amountOf(_amount),
            method: _method,
            onChanged: (method, terms) => setState(() {
              _method = method;
              _terms = terms;
            }),
          ),
          if (_cash)
            DrawerField(
                venueId: widget.scope.venueId, branchId: _item.venueId, value: _drawer, onChanged: (v) => setState(() => _drawer = v)),
        ],
      ],
    );
  }
}
