import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/sales_models.dart';
import '../data/sales_repository.dart';
import '../sales_permissions.dart';
import '../sales_routes.dart';
import '../shell/sales_navigation.dart';
import 'item_categories.dart';

/// Inventory's second tab: what the branch's items are grouped by, here and at
/// the counter. Each opens its items; added, renamed, and removed when empty.
class CategoriesScreen extends StatelessWidget {
  final String venueId;

  const CategoriesScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context) => SalesStaffPage(
        venueId: venueId,
        title: 'Categories',
        permission: SalesPermission.manage,
        builder: (context, access) => _Categories(access: access),
      );
}

/// A category, how many items are in it and what their stock is worth (null
/// without the right to stock). [category] is null for Other: items with none.
class _Line {
  final SalesCategory? category;
  final int items;
  final int? value;

  const _Line(this.category, this.items, this.value);

  String get name => category?.name ?? 'Other';
}

final _findKey = ShortcutKeys.character('/');
final _addKey = ShortcutKeys.character('N');

class _Categories extends ConsumerStatefulWidget {
  final VenueAccess access;

  const _Categories({required this.access});

  @override
  ConsumerState<_Categories> createState() => _CategoriesState();
}

class _CategoriesState extends ConsumerState<_Categories> {
  String get _id => widget.access.venue.id;

  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _form([SalesCategory? category]) => showCategoryForm(context, venueId: _id, category: category);

  Future<void> _remove(SalesCategory c) async {
    final sure = await confirmAction(context, title: 'Remove ${c.name}?', message: 'No item is in it.', confirmLabel: 'Remove', destructive: true);
    if (!sure || !mounted) return;
    final ok = await runAction(context, () => ref.read(salesRepositoryProvider).deleteCategory(c.id), success: 'Removed');
    if (ok && mounted) ref.invalidate(salesCategoriesProvider(_id));
  }

  List<_Line> _lines(List<SalesCategory> categories, List<SalesItem> items, GoodsStockView? view) {
    final worth = {for (final s in view?.items ?? const <GoodsStock>[]) if (s.isActive) s.itemId: s.value};
    String key(String? name) => (name ?? '').trim().toLowerCase();
    final groups = <String, List<SalesItem>>{};
    for (final i in items) {
      (groups[key(i.category)] ??= []).add(i);
    }
    _Line line(SalesCategory? c) {
      final list = groups[key(c?.name)] ?? const <SalesItem>[];
      return _Line(c, list.length, view == null ? null : list.fold<int>(0, (n, i) => n + (worth[i.id] ?? 0)));
    }

    return [for (final c in categories) line(c), if (groups.containsKey('')) line(null)];
  }

  @override
  Widget build(BuildContext context) {
    final book = SalesPermission.canStock(widget.access) ? ref.watch(goodsStockBookProvider) : null;
    final stock = book?.watch(ref, _id);
    void retry() {
      ref.invalidate(salesCategoriesProvider(_id));
      ref.invalidate(salesItemsProvider(_id));
      book?.refresh(ref);
    }

    return AppPage(
      title: 'Categories',
      body: AsyncValueView<List<SalesCategory>>(
        value: ref.watch(salesCategoriesProvider(_id)),
        onRetry: retry,
        data: (categories) => AsyncValueView<List<SalesItem>>(
          value: ref.watch(salesItemsProvider(_id)),
          onRetry: retry,
          data: (items) => stock == null
              ? _page(context, _lines(categories, items, null), false)
              : AsyncValueView<GoodsStockView>(value: stock, onRetry: retry, data: (view) => _page(context, _lines(categories, items, view), true)),
        ),
      ),
    );
  }

  Widget _page(BuildContext context, List<_Line> lines, bool withStock) {
    final q = _search.text.trim().toLowerCase();
    final shown = [for (final l in lines) if (q.isEmpty || l.name.toLowerCase().contains(q)) l];
    // One page of them needs no search.
    final finds = lines.length > listPageSizes.first || q.isNotEmpty;
    return PageShortcuts(
      title: 'Categories',
      shortcuts: [
        PageShortcut(_findKey, 'Find a category', finds ? _searchFocus.requestFocus : null),
        PageShortcut(_addKey, 'Add category', _form),
      ],
      child: ListView(
        padding: pagePadding(context, top: 16, bottom: 40),
        children: [
          PageActions(
            text: 'What the items of ${widget.access.venue.name} are grouped by, here and at the counter. Open one to see its items.',
            children: [
              FilledButton.icon(
                onPressed: _form,
                style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: ShortcutLabel('Add category', _addKey.label),
              ),
            ],
          ),
          if (lines.isEmpty)
            EmptyState(
              icon: Icons.category_outlined,
              art: Art3D.cardFileBox,
              title: 'No categories yet',
              message: 'Add one, like Drinks, Supplements or Clothing, then pick it on each item.',
              actionLabel: 'Add category',
              onAction: _form,
            )
          else ...[
            if (finds) ...[
              PosFinder(
                  search: _search, hint: 'Find a category', focus: _searchFocus, shortcut: _findKey.label, onSearch: () => setState(() {}), tabs: const []),
              const SizedBox(height: 14),
            ],
            if (shown.isEmpty)
              EmptyState(
                icon: Icons.search_off_rounded,
                title: 'No category found',
                message: 'Nothing here matches "${_search.text.trim()}".',
                actionLabel: 'Clear the search',
                onAction: () => setState(_search.clear),
              )
            else
              PosTable<_Line>(
                key: ValueKey(q),
                noun: 'category',
                rows: shown,
                columns: [
                  PosColumn('Category', sortBy: (l) => l.name.toLowerCase()),
                  PosColumn('Items', width: _itemsWidth, right: true, sortBy: (l) => l.items),
                  if (withStock) PosColumn('Stock value', width: _valueWidth, right: true, sortBy: (l) => l.value ?? 0),
                  const PosColumn('', width: _actionsWidth),
                ],
                row: (l, wide, full) => _CategoryRow(
                  line: l,
                  wide: wide,
                  onTap: l.items == 0 ? null : () => context.go(SalesRoutes.itemsFor(_id, category: l.name)),
                  onRename: l.category == null ? null : () => _form(l.category),
                  onRemove: l.category == null || l.items > 0 ? null : () => _remove(l.category!),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

const _itemsWidth = 110.0;
const _valueWidth = 150.0;
const _actionsWidth = 120.0;

class _CategoryRow extends StatelessWidget {
  final _Line line;
  final bool wide;

  /// Its items; null while it has none.
  final VoidCallback? onTap;

  /// Null for Other, which is no category.
  final VoidCallback? onRename;

  /// Null while it has items.
  final VoidCallback? onRemove;

  const _CategoryRow({required this.line, required this.wide, required this.onTap, this.onRename, this.onRemove});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    const figures = [FontFeature.tabularFigures()];
    final strong = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: ink.heading, fontFeatures: figures);
    final small = TextStyle(fontSize: 12.5, color: brand.muted, fontFeatures: figures);
    final value = line.value == null ? null : line.value! < 0 ? '- ${formatNu(-line.value!)}' : formatNu(line.value!);
    final note = line.category == null
        ? 'Items with no category'
        : wide
            ? null
            : [detailCount(line.items, 'item'), if (value != null && line.value != 0) value].join(' · ');
    final name = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(line.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: strong),
      if (note != null) ...[const SizedBox(height: 2), Text(note, maxLines: 1, overflow: TextOverflow.ellipsis, style: small)],
    ]);
    final actions = line.category == null
        ? const SizedBox.shrink()
        : Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(tooltip: 'Rename ${line.name}', icon: const Icon(Icons.edit_outlined, size: 19), onPressed: onRename),
            IconButton(
                tooltip: onRemove == null ? 'Move its items to another category first' : 'Remove ${line.name}',
                icon: const Icon(Icons.delete_outline_rounded, size: 19),
                onPressed: onRemove),
          ]);
    final open = onTap == null ? const SizedBox(width: 20) : Icon(Icons.chevron_right_rounded, size: 20, color: brand.muted);
    return InkWell(
      onTap: onTap,
      hoverColor: brand.accent.withValues(alpha: brand.isLight ? 0.04 : 0.08),
      child: Padding(
        padding: wide ? PosTable.rowPadding : const EdgeInsets.fromLTRB(14, 9, 8, 9),
        child: Row(children: [
          const PosIconMark(Icons.category_outlined),
          const SizedBox(width: 12),
          Expanded(child: name),
          if (wide) ...[
            SizedBox(width: _itemsWidth, child: Text('${line.items}', textAlign: TextAlign.right, style: strong)),
            if (value != null)
              SizedBox(width: _valueWidth, child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: strong)),
            SizedBox(width: _actionsWidth, child: Align(alignment: Alignment.centerRight, child: actions)),
            SizedBox(width: PosTable.openWidth, child: Align(alignment: Alignment.centerRight, child: open)),
          ] else ...[
            actions,
            open,
          ],
        ]),
      ),
    );
  }
}
