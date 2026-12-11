import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/sales_models.dart';
import '../data/sales_repository.dart';
import '../sales_permissions.dart';
import '../shell/sales_navigation.dart';
import 'pos_kit.dart';
import 'sales_widgets.dart';

/// The price list: what the counter sells (products and services), by
/// category, each with its price and whether it's on sale now. Sales keep the
/// name and price they were sold at.
class ItemsScreen extends StatelessWidget {
  final String venueId;

  /// Opens the form for a new item ('Add to the price list').
  final bool add;

  const ItemsScreen({super.key, required this.venueId, this.add = false});

  @override
  Widget build(BuildContext context) => SalesStaffPage(
        venueId: venueId,
        title: 'Price list',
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

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: 'Price list',
      body: AsyncValueView<List<SalesItem>>(
        value: ref.watch(salesItemsProvider(_id)),
        onRetry: () => ref.invalidate(salesItemsProvider(_id)),
        data: (items) {
          final groups = itemsByCategory(items);
          return ListView(
            padding: pagePadding(context, top: 16, bottom: 40),
            children: [
              PageActions(
                text: 'What the counter at ${widget.access.venue.name} sells, and the prices.',
                children: [
                  FilledButton.icon(
                    onPressed: () => _edit(),
                    style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add item'),
                  ),
                ],
              ),
              if (items.isEmpty)
                EmptyState(
                  icon: Icons.sell_outlined,
                  title: 'Nothing on the price list yet',
                  message: 'Add what you sell at the counter: drinks, towels, a day pass, a physio session...',
                  actionLabel: 'Add item',
                  onAction: () => _edit(),
                )
              else
                for (final e in groups.entries) ...[
                  PosGroupHeader(title: e.key, count: e.value.length),
                  PosPanel(
                    padding: EdgeInsets.zero,
                    child: Column(children: [
                      for (final (i, item) in e.value.indexed) ...[
                        if (i > 0) Divider(height: 1, color: context.brand.glassBorder),
                        _ItemRow(item: item, onTap: () => _edit(item)),
                      ],
                    ]),
                  ),
                  const SizedBox(height: 20),
                ],
            ],
          );
        },
      ),
    );
  }
}

/// A price-list line: the item's initials (as on its key at the counter),
/// the name, whether it's off sale, and the price.
class _ItemRow extends StatelessWidget {
  final SalesItem item;
  final VoidCallback onTap;

  const _ItemRow({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final on = item.isActive;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        child: Row(children: [
          Opacity(opacity: on ? 1 : 0.55, child: PosMonogram(name: item.name, size: 34)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(item.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: on ? ink.heading : brand.muted)),
          ),
          if (!on) ...[
            StatusChip(label: 'Not on sale', color: brand.muted, icon: Icons.visibility_off_outlined),
            const SizedBox(width: 10),
          ],
          Text(formatNu(item.price),
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w800, color: on ? ink.heading : brand.muted, fontFeatures: const [FontFeature.tabularFigures()])),
          const SizedBox(width: 6),
          Icon(Icons.chevron_right_rounded, color: brand.muted),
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
            SalesItem.details(name: _name.text, category: _category.text, price: int.parse(_price.text.trim()), isActive: _active),
            itemId: widget.item?.id,
          ),
      success: _editing ? 'Saved' : 'Added to the price list',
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
      message: 'It leaves the price list. Sales of it keep its name and price.',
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
      subtitle: _editing ? 'Its name, category, price and whether the counter sells it.' : 'A product or a service the counter sells.',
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
          ],
        ),
      ),
    );
  }
}
