import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/sales_models.dart';
import '../data/sales_repository.dart';
import '../sales_permissions.dart';
import '../sales_routes.dart';
import '../shell/sales_navigation.dart';
import 'items_import.dart';
import 'pos_kit.dart';
import 'sales_widgets.dart';

/// The price list: what the counter sells (products and services), by
/// category, each with its price and whether it's on sale now. Sales keep the
/// name and price they were sold at.
class ItemsScreen extends StatelessWidget {
  final String venueId;

  /// Opens the form for a new item ('Add an item').
  final bool add;

  const ItemsScreen({super.key, required this.venueId, this.add = false});

  @override
  Widget build(BuildContext context) => SalesStaffPage(
        venueId: venueId,
        title: 'Items & prices',
        permission: SalesPermission.manage,
        builder: (context, access) => _Items(access: access, add: add),
      );
}

class _Items extends ConsumerStatefulWidget {
  final VenueAccess access;
  final bool add;

  const _Items({required this.access, required this.add});

  @override
  ConsumerState<_Items> createState() => _ItemsState();
}

class _ItemsState extends ConsumerState<_Items> {
  String get _id => widget.access.venue.id;

  final _search = TextEditingController();
  String? _category;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget.add) WidgetsBinding.instance.addPostFrameCallback((_) => _edit());
  }

  Future<void> _edit([SalesItem? item]) async {
    if (!mounted) return;
    final categories = {
      for (final i in ref.read(salesItemsProvider(_id)).valueOrNull ?? const <SalesItem>[])
        if ((i.category ?? '').trim().isNotEmpty) i.category!.trim(),
    }.toList()
      ..sort();
    await showAppDialog<bool>(
      context: context,
      builder: (_) => _ItemDialog(venueId: _id, item: item, categories: categories),
    );
  }

  Future<void> _import(List<SalesItem> items) async {
    final saved = await showItemsImport(context, ref, venue: widget.access.venue, items: items);
    if (saved && mounted) ref.invalidate(salesItemsProvider(_id));
  }

  @override
  Widget build(BuildContext context) {
    final gst = ref.watch(salesGstProvider(_id)).valueOrNull;
    return AppPage(
      title: 'Items & prices',
      body: AsyncValueView<List<SalesItem>>(
        value: ref.watch(salesItemsProvider(_id)),
        onRetry: () => ref.invalidate(salesItemsProvider(_id)),
        data: (items) {
          final groups = itemsByCategory(items);
          // A category whose last item was moved or removed is no longer picked.
          final category = groups.containsKey(_category) ? _category : null;
          final q = _search.text.trim().toLowerCase();
          final shown = {
            for (final e in groups.entries)
              if (category == null || e.key == category)
                e.key: [for (final i in e.value) if (q.isEmpty || i.name.toLowerCase().contains(q) || e.key.toLowerCase().contains(q)) i],
          }..removeWhere((_, list) => list.isEmpty);
          return ListView(
            padding: pagePadding(context, top: 16, bottom: 40),
            children: [
              PageActions(
                text: 'What the counter at ${widget.access.venue.name} sells, and the prices.',
                children: [
                  ImportButton(onPressed: () => _import(items)),
                  FilledButton.icon(
                    onPressed: () => _edit(),
                    style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add item'),
                  ),
                ],
              ),
              if (gst != null) ...[
                _GstPanel(gst: gst, venueId: _id),
                const SizedBox(height: 16),
              ],
              if (items.isEmpty)
                EmptyState(
                  icon: Icons.sell_outlined,
                  title: 'No items yet',
                  message: 'Add what you sell at the counter: drinks, towels, a day pass, a physio session...',
                  actionLabel: 'Add item',
                  onAction: () => _edit(),
                )
              else ...[
                PosFinder(
                  search: _search,
                  hint: 'Find an item',
                  onSearch: () => setState(() {}),
                  tabs: groups.length < 2
                      ? const []
                      : [
                          PosCategoryTab(label: 'All', count: items.length, selected: category == null, onTap: () => setState(() => _category = null)),
                          for (final e in groups.entries)
                            PosCategoryTab(
                                label: e.key, count: e.value.length, selected: category == e.key, onTap: () => setState(() => _category = e.key)),
                        ],
                ),
                const SizedBox(height: 14),
                if (shown.isEmpty)
                  EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'No item found',
                    message: 'Nothing${category == null ? '' : ' in $category'} matches "${_search.text.trim()}".',
                    actionLabel: 'Clear the search',
                    onAction: () => setState(_search.clear),
                  )
                else
                  _PriceTable(key: ValueKey(category), groups: shown, gstRate: (gst?.charged ?? false) ? gst!.rate : 0, onTap: _edit),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// GST at the organisation: on (its rate added at the counter, the TPN on
/// every tax invoice) or off, and the way to Back office → GST settings.
class _GstPanel extends StatelessWidget {
  final SalesGst gst;
  final String venueId;

  const _GstPanel({required this.gst, required this.venueId});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final on = gst.charged;
    final text = on
        ? 'The counter adds ${gst.rate}% to each price. Receipts are tax invoices with TPN ${gst.gstNumber}.'
        : 'Registered for GST? Turn it on in GST settings, and the counter adds ${gst.percent}% to these prices.';
    final action = OutlinedButton.icon(
      onPressed: () => context.go(SalesRoutes.settingsFor(venueId)),
      style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
      icon: const Icon(Icons.percent_rounded, size: 18),
      label: const Text('GST settings'),
    );
    return PosPanel(
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 560;
        final about = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: ink.tint, borderRadius: BorderRadius.circular(11), border: Border.all(color: brand.glassBorder)),
            child: Icon(Icons.account_balance_outlined, size: 18, color: on ? brand.accentText : brand.muted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text('GST', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: ink.heading)),
                on
                    ? StatusChip(label: 'On · ${gst.rate}%', color: brand.success, icon: Icons.check_circle_rounded)
                    : StatusChip(label: 'Off', color: brand.muted, icon: Icons.remove_circle_outline_rounded),
              ]),
              const SizedBox(height: 3),
              Text(text, style: TextStyle(fontSize: 12.5, height: 1.4, color: brand.muted)),
            ]),
          ),
        ]);
        if (wide) return Row(children: [Expanded(child: about), const SizedBox(width: 16), action]);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          about,
          const SizedBox(height: 12),
          Align(alignment: Alignment.centerRight, child: action),
        ]);
      }),
    );
  }
}

/// The widths of the price list's columns at a computer.
const _statusWidth = 130.0;
const _stockWidth = 130.0;
const _priceWidth = 120.0;
const _withGstWidth = 120.0;
const _openWidth = 34.0;

/// The price list as one table: column names, then each category as a band
/// with its items under it. On a phone the columns fold under the name.
class _PriceTable extends StatelessWidget {
  final Map<String, List<SalesItem>> groups;

  /// 0 where no GST is charged: no column for it.
  final int gstRate;
  final ValueChanged<SalesItem> onTap;

  const _PriceTable({super.key, required this.groups, required this.gstRate, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final stock = groups.values.any((l) => l.any((i) => i.stockText != null));
    final line = Divider(height: 1, thickness: 1, color: brand.glassBorder);
    Widget name(String text, {double? width, bool right = false}) {
      final label = PosColumnName(text, align: right ? TextAlign.right : TextAlign.left);
      return width == null ? Expanded(child: label) : SizedBox(width: width, child: label);
    }

    return PosPanel(
      padding: EdgeInsets.zero,
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 720;
        Widget band(String category) => Container(
              color: ink.tint,
              padding: EdgeInsets.fromLTRB(wide ? 18 : 14, 9, 14, 9),
              child: Row(children: [
                Flexible(
                  child: Text(category,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ink.heading)),
                ),
                const SizedBox(width: 8),
                Text('${groups[category]!.length} ${groups[category]!.length == 1 ? 'item' : 'items'}', style: TextStyle(fontSize: 12.5, color: brand.muted)),
              ]),
            );
        final list = PagedList(
          items: [for (final e in groups.entries) for (final item in e.value) (e.key, item)],
          builder: (context, page) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (n, (category, item)) in page.indexed) ...[
              if (n == 0 || page[n - 1].$1 != category) ...[
                if (n > 0) line,
                band(category),
              ],
              line,
              _ItemRow(item: item, wide: wide, withStock: stock, gstRate: gstRate, onTap: () => onTap(item)),
            ],
            line,
          ]),
        );
        if (!wide) return list;
        return PinnedHeader(
          header: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 14, 12),
              child: Row(children: [
                name('Item'),
                name('Counter', width: _statusWidth),
                if (stock) name('Stock', width: _stockWidth),
                name(gstRate > 0 ? 'Before GST' : 'Price', width: _priceWidth, right: true),
                if (gstRate > 0) name('With GST', width: _withGstWidth, right: true),
                const SizedBox(width: _openWidth),
              ]),
            ),
            line,
          ]),
          child: list,
        );
      }),
    );
  }
}

/// A price-list line: the item's initials (as on its row at the counter), its
/// name, whether the counter sells it, what's left of it, and its price, also
/// with the GST the counter adds.
class _ItemRow extends StatelessWidget {
  final SalesItem item;
  final bool wide;
  final bool withStock;

  /// 0 where no GST is charged; an exempt item says so where it is.
  final int gstRate;
  final VoidCallback onTap;

  const _ItemRow({required this.item, required this.wide, required this.withStock, required this.gstRate, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final on = item.isActive;
    final exempt = gstRate > 0 && item.gstExempt;
    final stock = item.stockText;
    final full = item.price + (exempt ? 0 : gstOn(subtotal: item.price, taxable: item.price, discount: 0, rate: gstRate));
    const figures = [FontFeature.tabularFigures()];
    final small = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: brand.muted, fontFeatures: figures);
    final stockStyle = small.copyWith(fontWeight: FontWeight.w600, color: (item.inStock ?? 1) > 0 ? ink.body : brand.readable(brand.danger));
    final strong = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: on ? ink.heading : brand.muted, fontFeatures: figures);
    final title = Text(item.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: strong);
    final mark = Opacity(opacity: on ? 1 : 0.55, child: PosMonogram(name: item.name, size: 36));
    // A quiet dot for the usual, so the one off sale stands out.
    final status = Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: on ? brand.success : Colors.transparent,
          shape: BoxShape.circle,
          border: on ? null : Border.all(color: brand.muted, width: 1.5),
        ),
      ),
      const SizedBox(width: 7),
      Flexible(
        child: Text(on ? 'On sale' : 'Not on sale',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: small.copyWith(color: on ? ink.body : brand.muted)),
      ),
    ]);
    final open = Icon(Icons.chevron_right_rounded, size: 20, color: brand.muted);
    return InkWell(
      onTap: onTap,
      hoverColor: brand.accent.withValues(alpha: brand.isLight ? 0.04 : 0.08),
      child: wide
          ? Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 14, 10),
              child: Row(children: [
                mark,
                const SizedBox(width: 12),
                Expanded(child: Padding(padding: const EdgeInsets.only(right: 12), child: title)),
                SizedBox(width: _statusWidth, child: status),
                if (withStock)
                  SizedBox(
                    width: _stockWidth,
                    child: Text(stock ?? 'Not counted', style: stock == null ? small : stockStyle),
                  ),
                SizedBox(
                  width: _priceWidth,
                  child: Text(formatNu(item.price), textAlign: TextAlign.right, style: gstRate > 0 ? strong.copyWith(fontWeight: FontWeight.w500, color: on ? ink.body : brand.muted) : strong),
                ),
                if (gstRate > 0)
                  SizedBox(
                    width: _withGstWidth,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                      Text(formatNu(full), style: strong),
                      if (exempt) Text('No GST', style: small.copyWith(fontSize: 11.5)),
                    ]),
                  ),
                SizedBox(width: _openWidth, child: Align(alignment: Alignment.centerRight, child: open)),
              ]),
            )
          : Padding(
              padding: const EdgeInsets.fromLTRB(14, 11, 8, 11),
              child: Row(children: [
                mark,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    title,
                    const SizedBox(height: 3),
                    Wrap(spacing: 10, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      status,
                      if (stock != null) Text(stock, style: stockStyle),
                    ]),
                  ]),
                ),
                const SizedBox(width: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                  Text(formatNu(item.price), style: strong),
                  if (gstRate > 0) ...[
                    const SizedBox(height: 3),
                    Text(exempt ? 'No GST' : '${formatNu(full)} with GST', style: small.copyWith(fontSize: 12)),
                  ],
                ]),
                const SizedBox(width: 2),
                open,
              ]),
            ),
    );
  }
}

class _ItemDialog extends ConsumerStatefulWidget {
  final String venueId;
  final SalesItem? item;
  final List<String> categories;

  const _ItemDialog({required this.venueId, required this.categories, this.item});

  @override
  ConsumerState<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends ConsumerState<_ItemDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.item?.name ?? '');
  late final _category = TextEditingController(text: widget.item?.category ?? '');
  late final _price = TextEditingController(text: widget.item == null ? '' : '${widget.item!.price}');
  late bool _active = widget.item?.isActive ?? true;
  late bool _noGst = widget.item?.gstExempt ?? false;
  bool _saving = false;

  bool get _editing => widget.item != null;

  @override
  void dispose() {
    for (final c in [_name, _category, _price]) {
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
                category: _category.text,
                price: int.parse(_price.text.trim()),
                isActive: _active,
                gstExempt: _noGst),
            itemId: widget.item?.id,
          ),
      success: _editing ? 'Saved' : 'Item added',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) return;
    ref.invalidate(salesItemsProvider(widget.venueId));
    Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final sure = await confirmAction(
      context,
      title: 'Remove ${widget.item!.name}?',
      message: 'The counter no longer sells it. Sales of it keep its name and price.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!sure || !mounted) return;
    final ok = await runAction(context, () => ref.read(salesRepositoryProvider).deleteItem(widget.item!.id));
    if (!ok || !mounted) return;
    ref.invalidate(salesItemsProvider(widget.venueId));
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final chosen = _category.text.trim();
    return PosDialog(
      // Its key at the counter, its initials changing as the name is typed.
      leading: PosMonogram(name: _name.text, size: 44, lit: true),
      title: _editing ? widget.item!.name : 'New item',
      subtitle: _editing
          ? 'Its name, category, price (before GST) and whether the counter sells it.'
          : 'A product or a service the counter sells.',
      width: 500,
      busy: _saving,
      footerStart: _editing
          ? TextButton.icon(
              onPressed: _saving ? null : _delete,
              style: TextButton.styleFrom(foregroundColor: brand.danger),
              icon: const Icon(Icons.delete_outline_rounded, size: 19),
              label: const Text('Remove'),
            )
          : null,
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        PosPrimaryButton(label: _editing ? 'Save' : 'Add', expand: false, height: 48, busy: _saving, onPressed: _save),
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
            TextFormField(
              controller: _category,
              maxLength: 40,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Category', hintText: 'Drinks, Services, Rentals...'),
            ),
            if (widget.categories.isNotEmpty)
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final c in widget.categories)
                  ChoiceChip(
                    label: Text(c),
                    selected: chosen == c,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _category.text = c),
                  ),
              ]),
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
