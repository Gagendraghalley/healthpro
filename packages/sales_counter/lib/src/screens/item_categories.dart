import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/sales_models.dart';
import '../data/sales_repository.dart';

/// The category of an item, picked from the branch's list, or a new one added
/// to it on the spot.
class CategoryField extends ConsumerWidget {
  final String venueId;

  /// Null for none (the item is under Other).
  final String? value;
  final ValueChanged<String?> onChanged;

  const CategoryField({super.key, required this.venueId, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = {
      for (final c in ref.watch(salesCategoriesProvider(venueId)).valueOrNull ?? const <SalesCategory>[]) c.name,
      // Its own while the list loads.
      if (value != null) value!,
    };
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: SearchableDropdown<String>(
          options: [const DropdownOption('', 'No category', detail: 'Under Other'), for (final n in names) DropdownOption(n, n)],
          value: value ?? '',
          onChanged: (v) => onChanged(v == null || v.isEmpty ? null : v),
          decoration: const InputDecoration(labelText: 'Category'),
          searchHint: 'Find a category',
        ),
      ),
      const SizedBox(width: 10),
      SizedBox(
        height: 48,
        child: OutlinedButton.icon(
          onPressed: () async {
            final name = await showAppDialog<String>(context: context, builder: (_) => _CategoryDialog(venueId: venueId));
            if (name != null) onChanged(name);
          },
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('New'),
        ),
      ),
    ]);
  }
}

/// The branch's categories: how many items each has; added, renamed, and
/// removed when empty.
class CategoriesDialog extends ConsumerWidget {
  final String venueId;
  final String venueName;

  const CategoriesDialog({super.key, required this.venueId, required this.venueName});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    final items = ref.watch(salesItemsProvider(venueId)).valueOrNull ?? const <SalesItem>[];
    int count(String name) => items.where((i) => i.category?.toLowerCase() == name.toLowerCase()).length;
    final without = items.where((i) => (i.category ?? '').trim().isEmpty).length;
    void form([SalesCategory? category]) => showAppDialog<String>(context: context, builder: (_) => _CategoryDialog(venueId: venueId, category: category));

    Future<void> remove(SalesCategory c) async {
      final sure = await confirmAction(context, title: 'Remove ${c.name}?', message: 'No item is in it.', confirmLabel: 'Remove', destructive: true);
      if (!sure || !context.mounted) return;
      final ok = await runAction(context, () => ref.read(salesRepositoryProvider).deleteCategory(c.id), success: 'Removed');
      if (ok) ref.invalidate(salesCategoriesProvider(venueId));
    }

    return DetailsDialog(
      icon: Icons.category_outlined,
      color: brand.accent,
      title: 'Categories',
      subtitle: 'What the items of $venueName are grouped by, here and at the counter.',
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        FilledButton.icon(onPressed: form, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Add category')),
      ],
      children: [
        ref.watch(salesCategoriesProvider(venueId)).when(
              loading: () => const Center(child: Padding(padding: EdgeInsets.all(20), child: HealthProLoader())),
              error: (e, _) => DetailEmpty(friendlyError(e)),
              data: (list) => list.isEmpty
                  ? const DetailEmpty('None yet. Add one, like Drinks, Supplements or Clothing.')
                  : DetailRows([
                      for (final c in list)
                        DetailRow(
                          title: c.name,
                          subtitle: detailCount(count(c.name), 'item'),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(tooltip: 'Rename ${c.name}', icon: const Icon(Icons.edit_outlined, size: 20), onPressed: () => form(c)),
                            IconButton(
                                tooltip: count(c.name) == 0 ? 'Remove ${c.name}' : 'Move its items to another category first',
                                icon: const Icon(Icons.delete_outline_rounded, size: 20),
                                onPressed: count(c.name) == 0 ? () => remove(c) : null),
                          ]),
                        ),
                    ]),
            ),
        if (without > 0)
          DetailNote(
              icon: Icons.info_outline_rounded,
              text: '${detailCount(without, 'item')} with no category ${without == 1 ? 'is' : 'are'} under Other. Open an item and press Change item to pick one.'),
      ],
    );
  }
}

/// A new category, or another name for one. Gives back its name.
class _CategoryDialog extends ConsumerStatefulWidget {
  final String venueId;
  final SalesCategory? category;

  const _CategoryDialog({required this.venueId, this.category});

  @override
  ConsumerState<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends ConsumerState<_CategoryDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.category?.name);
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final name = _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    final ok = await runAction(context, () => ref.read(salesRepositoryProvider).saveCategory(widget.venueId, name, categoryId: widget.category?.id),
        success: widget.category == null ? 'Category added' : 'Renamed');
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) return;
    ref.invalidate(salesCategoriesProvider(widget.venueId));
    if (widget.category != null) ref.invalidate(salesItemsProvider(widget.venueId));
    Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => AppDialog(
        icon: Icons.category_outlined,
        width: 420,
        title: Text(widget.category == null ? 'New category' : 'Rename ${widget.category!.name}'),
        subtitle: widget.category == null ? 'To group items by, here and at the counter.' : 'Its items move to the new name.',
        busy: _saving,
        content: Form(
          key: _form,
          child: TextFormField(
            controller: _name,
            autofocus: true,
            maxLength: 40,
            onFieldSubmitted: (_) => _save(),
            decoration: const InputDecoration(labelText: 'Category name *', hintText: 'Drinks, Supplements, Clothing...'),
            validator: (v) => (v ?? '').trim().length < 2 ? 'Give it a name (2 characters or more)' : null,
          ),
        ),
        actions: [
          TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Cancel')),
          SubmitButton(widget.category == null ? 'Add category' : 'Rename', onPressed: _saving ? null : _save),
        ],
      );
}
