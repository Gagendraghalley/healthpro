import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/sales_models.dart';
import '../data/sales_repository.dart';
import '../sales_permissions.dart';
import '../shell/sales_navigation.dart';
import 'item_categories.dart';
import 'items_import.dart';
import 'pos_kit.dart';
import 'sales_widgets.dart';

/// Items & stock: what the counter sells (products and services), each with
/// its price, and how many are left of those tracked, what they cost and
/// earned. Sales management sees and changes the prices; the right to stock
/// shows the costs and records what comes in and goes out. Sales keep the name
/// and price they were sold at.
class ItemsScreen extends StatelessWidget {
  final String venueId;

  /// Opens the form for a new item ('Add an item').
  final bool add;

  /// Opens on this category's items (from Categories).
  final String? category;

  const ItemsScreen({super.key, required this.venueId, this.add = false, this.category});

  @override
  Widget build(BuildContext context) => SalesStaffPage(
        venueId: venueId,
        title: 'Items & stock',
        allow: (a) => a.can(SalesPermission.manage) || SalesPermission.canStock(a),
        builder: (context, access) => _Items(key: ValueKey(category), access: access, add: add, category: category),
      );
}

enum _Show {
  all('All'),
  low('Low stock'),
  untracked('Not tracked'),
  offSale('Not on sale');

  const _Show(this.label);
  final String label;
}

/// How an item stands.
enum _Level { offSale, untracked, out, low, ok }

/// An item and its stock: [stock] only for those with the right to it, and
/// null for what was never tracked.
class _Line {
  final SalesItem item;
  final GoodsStock? stock;

  const _Line(this.item, this.stock);

  String get category => (item.category ?? '').trim().isEmpty ? 'Other' : item.category!.trim();
  bool get tracked => stock?.isActive ?? item.inStock != null;
  int? get quantity => tracked ? stock?.quantity ?? item.inStock : null;
  String? get left => !tracked ? null : stock?.amount ?? item.stockText;
  bool get isLow => tracked && ((quantity ?? 0) <= 0 || (stock?.isLow ?? false));
  GoodsStock? get counted => tracked ? stock : null;

  _Level get level => !item.isActive
      ? _Level.offSale
      : !tracked
          ? _Level.untracked
          : (quantity ?? 0) <= 0
              ? _Level.out
              : isLow
                  ? _Level.low
                  : _Level.ok;
}

final _findKey = ShortcutKeys.character('/');
final _addKey = ShortcutKeys.character('N');

class _Items extends ConsumerStatefulWidget {
  final VenueAccess access;
  final bool add;
  final String? category;

  const _Items({super.key, required this.access, required this.add, this.category});

  @override
  ConsumerState<_Items> createState() => _ItemsState();
}

class _ItemsState extends ConsumerState<_Items> {
  String get _id => widget.access.venue.id;
  bool get _canPrice => widget.access.can(SalesPermission.manage);

  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  _Show _show = _Show.all;
  late String? _category = widget.category;

  /// The stock as last read; null without the right to it.
  GoodsStockView? _stock;

  /// The item open beside the list, and how many it had: what is recorded there
  /// shows at the counter too.
  String? _opened;
  int? _openedHad;
  final _rowKeys = RowKeys();

  /// There is room for one beside the list.
  bool _roomy = false;

  GoodsStockBook? get _book => SalesPermission.canStock(widget.access) ? ref.read(goodsStockBookProvider) : null;

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget.add && _canPrice) WidgetsBinding.instance.addPostFrameCallback((_) => _edit());
  }

  /// The form for [itemId], as it is now, or a new item. True if it was removed.
  Future<bool> _edit([String? itemId, bool track = false]) async {
    if (!mounted) return false;
    final items = ref.read(salesItemsProvider(_id)).valueOrNull ?? const <SalesItem>[];
    final item = items.where((i) => i.id == itemId).firstOrNull;
    if (itemId != null && item == null) return false;
    final done = await showAppDialog<_Done>(
      context: context,
      builder: (_) => _ItemDialog(
        venueId: _id,
        item: item,
        track: track,
        stock: _stock?.items.where((s) => s.itemId == itemId).firstOrNull,
        // What is tracked must be known before it is changed.
        canStock: _book != null && (item == null || _stock != null),
      ),
    );
    if (done != null && mounted) _book?.refresh(ref);
    return done == _Done.removed;
  }

  Widget _details(GoodsStockBook book, _Line line) => book.details(
      key: ValueKey(line.item.id),
      venueId: _id,
      stockId: line.stock!.id,
      facts: (ref) {
        final gst = ref.watch(salesGstProvider(_id)).valueOrNull;
        final item = ref.watch(salesItemsProvider(_id)).valueOrNull?.where((i) => i.id == line.item.id).firstOrNull ?? line.item;
        return [
          (formatNu(item.price), !(gst?.charged ?? false) ? 'Price' : gst!.included ? 'Price with GST' : 'Price before GST'),
          if (_canPrice) (_Line(item, null).category, 'Category'),
          if (_canPrice) (item.isActive ? 'On sale' : 'Not on sale', 'Counter'),
        ];
      },
      onChange: _canPrice ? () => _edit(line.item.id) : null);

  /// Its stock for who may see it (beside the list, or a window), or else its form.
  Future<void> _open(_Line line) async {
    final book = _book;
    final stock = line.stock;
    if (book != null && stock != null) {
      if (_roomy) {
        return SidePanelLayout.keepInPlace(_rowKeys.of(line.item.id), () => setState(() {
              _opened = line.item.id;
              _openedHad = null;
            }));
      }
      await showAppDialog<void>(context: context, builder: (_) => _details(book, line));
    } else if (_canPrice) {
      await _edit(line.item.id);
      return;
    } else if (book != null) {
      await book.track(context, ref, venueId: _id, itemId: line.item.id, name: line.item.name);
    }
    // What was recorded shows at the counter too.
    if (mounted) ref.invalidate(salesItemsProvider(_id));
  }

  /// The form with its stock turned on, for an item that isn't counted.
  Future<void> _track(_Line line) async {
    if (!_canPrice) return _open(line);
    await _edit(line.item.id, true);
  }

  Future<void> _stockIn(_Line line) async {
    await _book?.stockIn(context, ref, venueId: _id, stockId: line.stock!.id);
    // How many are left shows at the counter too.
    if (mounted) ref.invalidate(salesItemsProvider(_id));
  }

  Future<void> _import(List<SalesItem> items) async {
    final book = _book;
    if (!_canPrice) return book?.import(context, ref, _id);
    final saved = await showItemsImport(context, ref,
        venue: widget.access.venue, items: items, stocked: book == null ? null : {for (final s in _stock?.items ?? const <GoodsStock>[]) s.itemId});
    if (!saved || !mounted) return;
    ref.invalidate(salesItemsProvider(_id));
    book?.refresh(ref);
  }

  @override
  Widget build(BuildContext context) {
    final gst = ref.watch(salesGstProvider(_id)).valueOrNull;
    final book = SalesPermission.canStock(widget.access) ? ref.watch(goodsStockBookProvider) : null;
    final stock = book?.watch(ref, _id);
    final prices = ref.watch(salesItemsProvider(_id));
    void retry() {
      ref.invalidate(salesItemsProvider(_id));
      book?.refresh(ref);
    }

    return AppPage(
      title: 'Items & stock',
      body: AsyncValueView<List<SalesItem>>(
        value: prices,
        onRetry: retry,
        data: (items) => stock == null
            ? _page(context, items, null, gst)
            : AsyncValueView<GoodsStockView>(value: stock, onRetry: retry, data: (view) => _page(context, items, view, gst)),
      ),
    );
  }

  List<_Line> _lines(List<SalesItem> items, GoodsStockView? view) {
    final stock = {for (final s in view?.items ?? const <GoodsStock>[]) s.itemId: s};
    int byName(_Line a, _Line b) => a.item.name.toLowerCase().compareTo(b.item.name.toLowerCase());
    if (_canPrice || view == null) return [for (final i in items) _Line(i, stock[i.id])]..sort(byName);
    // The price list is Sales management's: the rest know it by its stock.
    SalesItem item(String id, String name, int price) => SalesItem(id: id, venueId: _id, name: name, price: price);
    return [
      for (final s in view.items) _Line(item(s.itemId, s.name, s.price), s),
      for (final p in view.untracked) _Line(item(p.id, p.name, p.price), null),
    ]..sort(byName);
  }

  Widget _page(BuildContext context, List<SalesItem> items, GoodsStockView? view, SalesGst? gst) {
    _stock = view;
    final lines = _lines(items, view);
    final gstRate = (gst?.charged ?? false) ? gst!.rate : 0;
    final included = gst?.included ?? false;
    final categories = _canPrice ? itemsByCategory(items).keys.toList() : const <String>[];
    // A category whose last item was moved or removed is no longer picked.
    final category = categories.contains(_category) ? _category : null;
    bool has(_Show show, _Line l) => switch (show) {
          _Show.all => true,
          _Show.low => l.isLow,
          _Show.untracked => !l.tracked,
          _Show.offSale => !l.item.isActive,
        };
    final q = _search.text.trim().toLowerCase();
    final shown = [
      for (final l in lines)
        if (has(_show, l) && (category == null || l.category == category) && (q.isEmpty || l.item.name.toLowerCase().contains(q) || (_canPrice && l.category.toLowerCase().contains(q)))) l,
    ];
    // One moved to supplies, or removed, has nothing more to show.
    final opened = lines.where((l) => l.item.id == _opened && l.stock != null).firstOrNull;
    final quantity = opened?.stock?.quantity;
    if (_openedHad != null && _openedHad != quantity) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.invalidate(salesItemsProvider(_id));
      });
    }
    _openedHad = quantity;
    final book = _book;

    Widget content(BuildContext context, bool roomy) {
      _roomy = roomy;
      final width = MediaQuery.sizeOf(context).width;
      return ListView(
        padding: pagePadding(context, top: 16, bottom: 40),
        children: [
          PageActions(
            text: 'What ${widget.access.venue.name} sells, the prices and how many are left.'
                '${gstRate == 0 ? '' : included ? ' These prices have $gstRate% GST in them.' : ' The counter adds $gstRate% GST to these prices.'}',
            children: [
              ExportButton(
                  compact: width < 1200,
                  fileName: '${widget.access.venue.name} items and stock ${BhutanTime.formatIsoDate(BhutanTime.today())}',
                  load: () async => _sheet(lines, gstRate, included: included, withStock: view != null)),
              ImportButton(compact: width < 1000, onPressed: () => _import(items)),
              if (_canPrice)
                FilledButton.icon(
                  onPressed: () => _edit(),
                  style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: ShortcutLabel(width >= 700 ? 'Add item' : 'Add', _addKey.label),
                ),
            ],
          ),
          if (lines.isEmpty)
            EmptyState(
              icon: Icons.inventory_2_outlined,
              art: Art3D.package,
              title: 'No items yet',
              message: _canPrice
                  ? 'Add what you sell at the counter: drinks, towels, a day pass, a physio session...'
                  : 'Someone with Sales management adds what is sold here, with its price.',
              actionLabel: _canPrice ? 'Add item' : null,
              onAction: _canPrice ? () => _edit() : null,
            )
          else ...[
            if (view != null && view.items.isNotEmpty) ...[_StockFigures(lines: lines, onTap: _open, roomy: roomy), const SizedBox(height: 20)],
            PosFinder(
              search: _search,
              hint: 'Find an item',
              focus: _searchFocus,
              shortcut: _findKey.label,
              searchWidth: categories.length > 1 ? 230 : null,
              trailing: [
                if (categories.length > 1)
                  SizedBox(
                    width: 168,
                    child: SearchableDropdown<String>(
                      options: [const DropdownOption('', 'All categories'), for (final c in categories) DropdownOption(c, c)],
                      value: category ?? '',
                      onChanged: (c) => setState(() => _category = c == null || c.isEmpty ? null : c),
                      decoration: const InputDecoration(
                          isDense: true,
                          contentPadding: EdgeInsets.fromLTRB(14, 12, 0, 12),
                          suffixIconConstraints: BoxConstraints(minWidth: 34, minHeight: 40)),
                      searchHint: 'Find a category',
                    ),
                  ),
                if (ShortcutHint.shows(context)) const ShortcutsButton(),
              ],
              onSearch: () => setState(() {}),
              tabs: [
                for (final s in _Show.values)
                  if (s != _Show.offSale || _canPrice)
                    PosCategoryTab(label: s.label, count: lines.where((l) => has(s, l)).length, selected: _show == s, onTap: () => setState(() => _show = s)),
              ],
            ),
            const SizedBox(height: 14),
            if (shown.isEmpty && q.isNotEmpty)
              EmptyState(
                icon: Icons.search_off_rounded,
                title: 'No item found',
                message: 'Nothing here matches "${_search.text.trim()}".',
                actionLabel: 'Clear the search',
                onAction: () => setState(_search.clear),
              )
            else if (shown.isEmpty)
              EmptyNote(
                  icon: Icons.inventory_2_outlined,
                  message: switch (_show) {
                    _Show.low => 'Nothing is low on stock.',
                    _Show.untracked => 'Every item here is tracked.',
                    _Show.offSale => 'Everything here is on sale.',
                    _Show.all => 'Nothing here.',
                  })
            else
              _ItemsTable(
                  key: ValueKey('${_show.name}-$category-$q'), lines: shown, gstRate: gstRate, gstIncluded: included, withStock: view != null, byCategory: categories.length > 1, onTap: _open, onTrack: _show == _Show.untracked ? _track : null, onStockIn: _stockIn,
                  opened: roomy ? opened?.item.id : null, rowKey: (l) => _rowKeys.of(l.item.id)),
          ],
        ],
      );
    }

    return PageShortcuts(
      title: 'Items & stock',
      shortcuts: [
        PageShortcut(_findKey, 'Find an item', lines.isEmpty ? null : _searchFocus.requestFocus),
        if (_canPrice) PageShortcut(_addKey, 'Add item', () => _edit()),
      ],
      child: SidePanelLayout(
        builder: content,
        panel: opened == null || book == null ? null : _details(book, opened),
        onClose: () => SidePanelLayout.keepInPlace(_opened == null ? null : _rowKeys.of(_opened!), () => setState(() {
              _opened = null;
              _openedHad = null;
            })),
      ),
    );
  }

  Spreadsheet _sheet(List<_Line> lines, int gstRate, {required bool included, required bool withStock}) => Spreadsheet(
        sheetName: 'Items',
        headings: [
          'Item', if (_canPrice) 'Category', gstRate == 0 ? 'Selling price' : 'Selling price ${included ? 'with' : 'before'} GST', if (gstRate > 0 && _canPrice) included ? 'Before GST' : 'With GST', if (_canPrice) 'On sale', 'On hand',
          if (withStock) ...['Unit', 'Reorder level', 'Unit cost (average)', 'Stock value', 'Units sold this month', 'Sales this month', 'Cost of goods this month', 'Gross profit this month'],
        ],
        rows: [
          for (final l in lines)
            [
              l.item.name, if (_canPrice) l.category, l.item.price, if (gstRate > 0 && _canPrice) included ? l.item.price - _gstIn(l.item, gstRate) : _withGst(l.item, gstRate), if (_canPrice) l.item.isActive ? 'Yes' : 'No', l.quantity,
              if (withStock) ...[
                l.counted?.unit, l.counted?.lowAt, l.counted?.cost, l.counted?.value, l.counted?.sold, l.counted?.takings, l.counted?.costSold, l.counted?.profit,
              ],
            ],
        ],
      );
}

/// ' (with GST)' or ' (before GST)'; nothing where none is charged.
String _gstWord(SalesGst? gst) => !(gst?.charged ?? false) ? '' : gst!.included ? ' (with GST)' : ' (before GST)';

/// The GST in its price, when prices have it in them.
int _gstIn(SalesItem i, int rate) => i.gstExempt ? 0 : gstInside(i.price, rate);

int _withGst(SalesItem i, int rate) => i.price + (i.gstExempt ? 0 : gstOn(subtotal: i.price, taxable: i.price, discount: 0, rate: rate));

/// Below 0 too: a stock sold before it was received, or sold at a loss.
String _balance(num amount) => amount < 0 ? '- ${formatNu(-amount)}' : formatNu(amount);

/// What the stock is worth, what to reorder, and what it earned this month;
/// each opens its items.
class _StockFigures extends StatelessWidget {
  final List<_Line> lines;
  final ValueChanged<_Line> onTap;

  /// An item opens beside the list, not in a window.
  final bool roomy;

  const _StockFigures({required this.lines, required this.onTap, required this.roomy});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final kept = [for (final l in lines) if (l.counted != null) l];
    final low = [for (final l in kept) if (l.isLow) l];
    final sold = [for (final l in lines) if (l.stock != null && (l.stock!.sold != 0 || l.stock!.takings != 0)) l]
      ..sort((a, b) => b.stock!.profit.compareTo(a.stock!.profit));
    int sum(Iterable<_Line> list, int Function(GoodsStock) of) => list.fold(0, (n, l) => n + of(l.stock!));
    final month = formatMonth(BhutanTime.today());
    final out = low.where((l) => l.stock!.isOut).length;
    void details(IconData icon, Color color, String title, String subtitle, List<_Line> list, String Function(GoodsStock) value, String Function(GoodsStock) note,
            List<(String, String)> facts, String empty) =>
        showAppDialog<void>(
          context: context,
          builder: (context) => DetailsDialog(icon: icon, color: color, title: title, subtitle: subtitle, children: [
            DetailFacts(facts),
            if (list.isEmpty) DetailEmpty(empty) else const DetailHeading('Items'),
            if (list.isNotEmpty)
              DetailRows([
                for (final l in list)
                  DetailRow(title: l.item.name, subtitle: note(l.stock!), value: value(l.stock!), onTap: () {
                    // Beside the list it would open behind this window.
                    if (roomy) Navigator.pop(context);
                    onTap(l);
                  }),
              ]),
          ]),
        );
    return ConsoleCells(columns: MediaQuery.sizeOf(context).width >= 900 ? 4 : 2, spacing: 12, children: [
      PosStat(
        icon: Icons.inventory_2_outlined,
        value: formatNu(sum(kept, (s) => s.value)),
        label: 'Stock value',
        note: detailCount(kept.length, 'item'),
        onTap: () => details(
            Icons.inventory_2_outlined, brand.accent, 'Stock value', 'What everything on hand cost to buy', [...kept]..sort((a, b) => b.stock!.value.compareTo(a.stock!.value)),
            (s) => _balance(s.value), (s) => '${s.amount} at ${formatNu(s.cost)} on average',
            [(formatNu(sum(kept, (s) => s.value)), 'Cost'), (formatNu(sum(kept, (s) => s.quantity > 0 ? s.quantity * s.price : 0)), 'If sold at the counter')],
            'Nothing in stock.'),
      ),
      PosStat(
        icon: Icons.warning_amber_rounded,
        value: '${low.length}',
        label: 'Low stock',
        note: low.isEmpty ? 'Nothing to reorder' : '$out out of stock',
        onTap: () => details(Icons.warning_amber_rounded, brand.warning, 'Low stock', 'At or under the reorder level, or out of stock', low,
            (s) => '${s.quantity} on hand', (s) => s.lowAt == null ? 'Out of stock' : 'Reorder level ${s.lowAt}',
            [('${low.length}', 'Low stock'), ('$out', 'Out of stock')], 'Nothing is low on stock.'),
      ),
      PosStat(
        icon: Icons.point_of_sale_rounded,
        value: formatNu(sum(sold, (s) => s.takings)),
        label: 'Sales',
        note: 'This month, tracked items',
        onTap: () => details(Icons.point_of_sale_rounded, brand.accent, 'Sales this month', '$month at the counter, before discounts and GST',
            [...sold]..sort((a, b) => b.stock!.takings.compareTo(a.stock!.takings)), (s) => formatNu(s.takings), (s) => '${s.sold} sold',
            [(formatNu(sum(sold, (s) => s.takings)), 'Sales'), ('${sum(sold, (s) => s.sold)}', 'Units sold')], 'Nothing in stock was sold in $month.'),
      ),
      PosStat(
        icon: Icons.trending_up_rounded,
        value: _balance(sum(sold, (s) => s.profit)),
        label: 'Gross profit',
        note: 'Sales less cost of goods',
        onTap: () => details(Icons.trending_up_rounded, brand.success, 'Gross profit', '$month, the best first', sold, (s) => _balance(s.profit),
            (s) => '${s.sold} sold for ${formatNu(s.takings)}, cost ${formatNu(s.costSold)}',
            [
              (formatNu(sum(sold, (s) => s.takings)), 'Sales'),
              (formatNu(sum(sold, (s) => s.costSold)), 'Cost of goods'),
              (_balance(sum(sold, (s) => s.profit)), 'Profit'),
            ], 'Nothing in stock was sold in $month.'),
      ),
    ]);
  }
}

/// The widths of the list's columns at a computer.
const _statusWidth = 126.0;
const _handWidth = 104.0;
const _priceWidth = 124.0;
const _categoryWidth = 140.0;
const _moneyWidth = 112.0;
const _actionWidth = 116.0;

/// The items as one plain table, A to Z; on a phone the columns fold. What one
/// cost and earned is in its window, the figures and Excel.
class _ItemsTable extends StatelessWidget {
  final List<_Line> lines;

  /// 0 where no GST is charged.
  final int gstRate;
  final bool gstIncluded;

  /// What it is worth, for those with the right to stock.
  final bool withStock;

  /// Says each one's category.
  final bool byCategory;
  final ValueChanged<_Line> onTap;

  /// Starts counting one that isn't; null (but on Not tracked) leaves it to its form.
  final ValueChanged<_Line>? onTrack;
  final ValueChanged<_Line> onStockIn;

  /// The one open beside them.
  final String? opened;
  final Key Function(_Line) rowKey;

  const _ItemsTable(
      {super.key, required this.lines, required this.gstRate, required this.gstIncluded, required this.withStock, required this.byCategory, required this.onTap, required this.onTrack, required this.onStockIn, this.opened, required this.rowKey});

  @override
  Widget build(BuildContext context) => PosTable<_Line>(
        noun: 'item',
        rows: lines,
        selected: (l) => l.item.id == opened,
        rowKey: rowKey,
        columns: [
          PosColumn('Item', sortBy: (l) => l.item.name.toLowerCase()),
          if (byCategory) PosColumn('Category', width: _categoryWidth, fullOnly: true, sortBy: (l) => l.category.toLowerCase()),
          PosColumn('Status', width: _statusWidth, sortBy: (l) => l.level.index),
          PosColumn('On hand', width: _handWidth, right: true, sortBy: (l) => l.quantity ?? 1 << 30),
          PosColumn('Selling price', width: _priceWidth, right: true, sortBy: (l) => l.item.price),
          if (withStock) PosColumn('Stock value', width: _moneyWidth, right: true, fullOnly: true, sortBy: (l) => l.counted?.value ?? 0),
          if (withStock) const PosColumn('', width: _actionWidth),
        ],
        row: (l, wide, full) => _ItemRow(
            line: l, wide: wide, full: full, gstRate: gstRate, gstIncluded: gstIncluded, withStock: withStock, byCategory: byCategory, onTap: () => onTap(l),
            onAction: !withStock ? null : l.tracked ? () => onStockIn(l) : onTrack == null ? null : () => onTrack!(l)),
      );
}

/// An item: its initials (as at the counter), its name, how it stands, how
/// many are left, its price (and with the GST the counter adds, or the GST in it), and what the
/// stock is worth.
class _ItemRow extends StatelessWidget {
  final _Line line;
  final bool wide;

  /// Room for its category and what it is worth.
  final bool full;
  final int gstRate;
  final bool gstIncluded;
  final bool withStock;
  final bool byCategory;
  final VoidCallback onTap;

  /// More came in, or starts counting one that isn't; null for no button.
  final VoidCallback? onAction;

  const _ItemRow(
      {required this.line, required this.wide, required this.full, required this.gstRate, required this.gstIncluded, required this.withStock, required this.byCategory, required this.onTap, this.onAction});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final item = line.item;
    final stock = line.counted;
    final on = item.isActive;
    const figures = [FontFeature.tabularFigures()];
    final small = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: brand.muted, fontFeatures: figures);
    final strong = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: on ? ink.heading : brand.muted, fontFeatures: figures);
    final mark = Opacity(opacity: on ? 1 : 0.55, child: PosMonogram(name: item.name));
    final title = Text(item.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: strong);
    // Under its name where its column has no room.
    final name = !byCategory || (wide && full)
        ? title
        : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            title,
            const SizedBox(height: 2),
            Text(line.category, maxLines: 1, overflow: TextOverflow.ellipsis, style: small.copyWith(fontSize: 11.5)),
          ]);
    final tax = gstRate == 0 ? null : item.gstExempt ? 'No GST' : gstIncluded ? 'Incl. ${formatNu(_gstIn(item, gstRate))} GST' : '${formatNu(_withGst(item, gstRate))} with GST';
    final open = Icon(Icons.chevron_right_rounded, size: 20, color: brand.muted);
    // A quiet dot for the usual, so what to reorder stands out.
    final status = switch (line.level) {
      _Level.out => StatusChip(label: 'Out of stock', color: brand.danger, icon: Icons.error_outline_rounded),
      _Level.low => StatusChip(label: 'Low stock', color: brand.warning, icon: Icons.warning_amber_rounded),
      _Level.ok => const PosQuietStatus('In stock'),
      _Level.untracked => const PosQuietStatus('Not tracked', on: false),
      _Level.offSale => const PosQuietStatus('Not on sale', on: false),
    };
    Widget cell(String text, TextStyle style, double width) =>
        SizedBox(width: width, child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: style));
    final price = Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
      Text(formatNu(item.price), style: strong),
      if (tax != null) ...[const SizedBox(height: 2), Text(tax, maxLines: 1, overflow: TextOverflow.ellipsis, style: small.copyWith(fontSize: 11.5))],
    ]);
    // Nothing to say of one that isn't counted.
    final none = small.copyWith(color: brand.muted.withValues(alpha: 0.6));
    final onHand = Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
      Text(line.left ?? '–', maxLines: 1, overflow: TextOverflow.ellipsis, style: line.tracked ? strong : none),
      if (stock?.lowAt != null) ...[const SizedBox(height: 2), Text('Reorder at ${stock!.lowAt}', style: small.copyWith(fontSize: 11.5))],
    ]);
    const compact = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600);
    final action = onAction == null
        ? null
        : line.tracked
            ? OutlinedButton.icon(
                onPressed: onAction,
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36), padding: const EdgeInsets.symmetric(horizontal: 10), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Stock in', maxLines: 1, style: compact),
              )
            : TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                    minimumSize: const Size(0, 36), padding: const EdgeInsets.symmetric(horizontal: 6), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                child: const Text('Start tracking', maxLines: 1, style: compact),
              );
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
                    child: name,
                  ),
                ),
                if (byCategory && full)
                  SizedBox(
                    width: _categoryWidth,
                    child: Padding(
                        padding: const EdgeInsets.only(right: 12), child: Text(line.category, maxLines: 1, overflow: TextOverflow.ellipsis, style: small.copyWith(fontSize: 13))),
                  ),
                SizedBox(width: _statusWidth, child: Align(alignment: Alignment.centerLeft, child: status)),
                SizedBox(width: _handWidth, child: onHand),
                SizedBox(width: _priceWidth, child: price),
                if (withStock && full) cell(stock == null ? '–' : _balance(stock.value), stock == null ? none : strong, _moneyWidth),
                if (withStock) SizedBox(width: _actionWidth, child: Align(alignment: Alignment.centerRight, child: action)),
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
                    const SizedBox(height: 4),
                    Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      status,
                      if (line.left != null)
                        Text(stock == null ? line.left! : '${line.left} on hand', style: small.copyWith(fontWeight: FontWeight.w600, color: ink.body)),
                    ]),
                    if (action != null) ...[const SizedBox(height: 8), action],
                  ]),
                ),
                const SizedBox(width: 12),
                price,
                const SizedBox(width: 2),
                open,
              ]),
            ),
    );
  }
}

enum _Done { saved, removed }

class _ItemDialog extends ConsumerStatefulWidget {
  final String venueId;
  final SalesItem? item;
  /// Its stock, if it was ever tracked.
  final GoodsStock? stock;

  /// Opens with its stock turned on.
  final bool track;

  /// May keep stock: the form has it too.
  final bool canStock;

  const _ItemDialog({required this.venueId, required this.canStock, this.item, this.stock, this.track = false});

  @override
  ConsumerState<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends ConsumerState<_ItemDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.item?.name ?? '');
  late String? _category = (widget.item?.category ?? '').trim().isEmpty ? null : widget.item!.category!.trim();
  late final _price = MoneyController(text: widget.item == null ? '' : '${widget.item!.price}');
  late bool _active = widget.item?.isActive ?? true;
  late bool _noGst = widget.item?.gstExempt ?? false;
  late final _unit = TextEditingController(text: widget.stock?.unit ?? 'piece');
  late final _low = TextEditingController(text: '${widget.stock?.lowAt ?? ''}');
  final _quantity = TextEditingController();
  final _cost = MoneyController();
  late bool _track = widget.canStock && (widget.track || (widget.stock?.isActive ?? widget.item == null));
  bool _saving = false;

  bool get _editing => widget.item != null;

  @override
  void dispose() {
    for (final c in [_name, _price, _unit, _low, _quantity, _cost]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => ref.read(salesRepositoryProvider).saveItem(
            widget.venueId,
            SalesItem.details(
                name: _name.text,
                category: _category,
                price: _price.amount!,
                isActive: _active,
                gstExempt: _noGst,
                // Off for what was never tracked says nothing.
                trackStock: !widget.canStock || (!_track && widget.stock == null) ? null : _track,
                quantity: int.tryParse(_quantity.text.trim()) ?? 0,
                unitCost: _cost.amount ?? 0,
                unit: _unit.text,
                lowAt: int.tryParse(_low.text.trim())),
            itemId: widget.item?.id,
          ),
      success: _editing ? 'Saved' : 'Item added',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) return;
    ref.invalidate(salesItemsProvider(widget.venueId));
    Navigator.pop(context, _Done.saved);
  }

  Future<void> _delete() async {
    final sure = await confirmAction(
      context,
      title: 'Remove ${widget.item!.name}?',
      message: 'The counter no longer sells it. Sales of it keep its name and price.'
          '${widget.stock == null ? '' : ' What is left of it goes to Office → Supplies stock.'}',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!sure || !mounted) return;
    final ok = await runAction(context, () => ref.read(salesRepositoryProvider).deleteItem(widget.item!.id));
    if (!ok || !mounted) return;
    ref.invalidate(salesItemsProvider(widget.venueId));
    Navigator.pop(context, _Done.removed);
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    return PosDialog(
      // Its key at the counter, its initials changing as the name is typed.
      leading: PosMonogram(name: _name.text, size: 44, lit: true),
      title: _editing ? widget.item!.name : 'New item',
      subtitle: _editing
          ? 'Its name, price${_gstWord(ref.watch(salesGstProvider(widget.venueId)).valueOrNull)}, whether the counter sells it${widget.canStock ? ', and its stock' : ''}.'
          : 'A product or a service the counter sells.',
      width: 500,
      busy: _saving,
      footerStart: _editing
          ? RemoveButton(onPressed: _saving ? null : _delete)
          : null,
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        PosPrimaryButton(label: _editing ? 'Save' : 'Add', submits: true, expand: false, height: 48, busy: _saving, onPressed: _save),
      ],
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _name,
              autofocus: !_editing,
              maxLength: 80,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Name *', hintText: 'Bottled water, day pass, massage (30 min)...'),
              validator: (v) => (v ?? '').trim().length < 2 ? 'Give it a name (2 characters or more)' : null,
            ),
            const SizedBox(height: 4),
            CategoryField(venueId: widget.venueId, value: _category, onChanged: (v) => setState(() => _category = v)),
            const SizedBox(height: 18),
            MoneyField(controller: _price, label: 'Price *', min: 1, large: true),
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(color: ink.tint, borderRadius: BorderRadius.circular(14), border: Border.all(color: brand.glassBorder)),
              child: SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
                secondary: Icon(_active ? Icons.storefront_rounded : Icons.visibility_off_outlined, color: _active ? brand.accentText : brand.muted),
                title: Text('On sale', style: TextStyle(fontWeight: FontWeight.w700, color: ink.heading)),
                subtitle: const Text('Shown at the counter'),
              ),
            ),
            if (widget.canStock) ...[
              const SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(color: ink.tint, borderRadius: BorderRadius.circular(14), border: Border.all(color: brand.glassBorder)),
                child: SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  value: _track,
                  onChanged: (v) => setState(() => _track = v),
                  secondary: Icon(Icons.inventory_2_outlined, color: _track ? brand.accentText : brand.muted),
                  title: Text('Track stock', style: TextStyle(fontWeight: FontWeight.w700, color: ink.heading)),
                  subtitle: const Text('Each one sold is taken off what is left. Turn off for a service.'),
                ),
              ),
              // How many there are is counted once; after that, by what is recorded.
              if (_track && widget.stock == null) ...[
                const SizedBox(height: 12),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: TextFormField(
                      controller: _quantity,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Quantity now', hintText: '0'),
                      validator: (v) => (v ?? '').trim().isEmpty ? null : Validators.wholeNumber(v, min: 0, max: 100000),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _cost,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Unit cost (Nu.)', hintText: '0'),
                      validator: (v) => (v ?? '').trim().isEmpty ? null : Validators.wholeNumber(v, min: 0, max: 1000000),
                    ),
                  ),
                ]),
                const SizedBox(height: 6),
                Text('Leave the cost empty when what you paid is already in Expenses, or it counts twice.',
                    style: TextStyle(fontSize: 12.5, height: 1.4, color: brand.muted)),
              ],
              if (_track) ...[
                const SizedBox(height: 12),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: TextFormField(
                      controller: _unit,
                      maxLength: 20,
                      decoration: const InputDecoration(labelText: 'Unit', hintText: 'piece, bottle, kg', counterText: ''),
                    ),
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
              ],
            ],
            // Only where GST is charged (an item keeps its choice either way).
            if (ref.watch(salesGstProvider(widget.venueId)).valueOrNull?.charged ?? false) ...[
              const SizedBox(height: 10),
              NoGstSwitch(value: _noGst, onChanged: (v) => setState(() => _noGst = v)),
            ],
          ],
        ),
      ),
    );
  }
}
