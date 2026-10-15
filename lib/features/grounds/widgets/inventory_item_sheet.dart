import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/text_utils.dart';
import '../../../shared/models/inventory_item.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/required_label.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../data/inventory_repository.dart';
import '../logic/inventory_catalogue.dart';
import '../providers/inventory_providers.dart';
import 'inventory_icon.dart';

/// Adding an item to a ground's inventory, or editing one ([item]): what it
/// is, its kind, how many there are, how many of those are damaged, when
/// it's running low, and a note. While a new one's name is typed, things
/// grounds usually have are suggested (with their kind and when they run
/// low), and the kind is guessed from the name. Editing also removes it.
class InventoryItemSheet extends ConsumerStatefulWidget {
  final String venueId;
  final InventoryItem? item; // null: a new one
  final String? sport; // the ground's (a Sport value), for suggestions
  final Set<String> takenNames; // the venue's other items

  const InventoryItemSheet({super.key, required this.venueId, this.item, this.sport, this.takenNames = const {}});

  @override
  ConsumerState<InventoryItemSheet> createState() => _InventoryItemSheetState();
}

class _InventoryItemSheetState extends ConsumerState<InventoryItemSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.item?.name);
  late String _category = widget.item?.category ?? InventoryCategory.other;
  // Picked by hand (or an item being edited): the name doesn't change it.
  late bool _categoryChosen = widget.item != null;
  late final _quantity = TextEditingController(text: widget.item?.quantity.toString());
  late final _damaged = TextEditingController(text: switch (widget.item?.damaged) { final n? when n > 0 => '$n', _ => '' });
  late final _lowAt = TextEditingController(text: widget.item?.lowAt?.toString());
  late final _note = TextEditingController(text: widget.item?.note);
  bool _saving = false;
  String? _error;

  int get _out => widget.item?.out ?? 0;

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    _damaged.dispose();
    _lowAt.dispose();
    _note.dispose();
    super.dispose();
  }

  static int? _count(String text) => int.tryParse(text.trim());

  void _nameChanged(String name) {
    if (_categoryChosen) return;
    final guess = InventoryCatalogue.guessCategory(name);
    if (guess != null && guess != _category) setState(() => _category = guess);
  }

  void _useSuggestion(CatalogueItem suggestion) => setState(() {
        _name.text = suggestion.name;
        _category = suggestion.category;
        if (_lowAt.text.trim().isEmpty && suggestion.lowAt != null) _lowAt.text = '${suggestion.lowAt}';
      });

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) {
      setState(() => _error = AppStrings.fixFieldsMarked);
      revealFirstError(_formKey);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final existing = widget.item;
    final item = InventoryItem(
      id: existing?.id ?? '',
      venueId: widget.venueId,
      name: _name.text.trim(),
      category: _category,
      quantity: _count(_quantity.text)!,
      damaged: _count(_damaged.text) ?? 0,
      lowAt: _count(_lowAt.text),
      note: _note.text.orNull,
    );
    try {
      await ref.read(inventoryRepositoryProvider).saveItem(widget.venueId, item);
      invalidateInventory(ref.invalidate, widget.venueId);
      navigator.pop();
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
          SnackBar(content: Text(existing == null ? AppStrings.itemAdded(item.name) : AppStrings.itemSaved)));
    } catch (e) {
      if (!mounted) return;
      if (e is PostgrestException && e.code == 'KH452') invalidateInventory(ref.invalidate, widget.venueId);
      setState(() => _error = switch (e) {
            PostgrestException(code: 'KH452') => AppStrings.quantityBelowLent(_out),
            _ => ErrorMessages.from(e),
          });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _remove() async {
    final item = widget.item!;
    final ok = await confirm(
      context,
      title: AppStrings.removeItemTitle(item.name),
      message: AppStrings.removeItemMessage,
      confirmLabel: AppStrings.remove,
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await ref.read(inventoryRepositoryProvider).removeItem(item.id);
      invalidateInventory(ref.invalidate, widget.venueId);
      navigator.pop();
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(AppStrings.itemRemoved(item.name))));
    } catch (e) {
      if (mounted) {
        setState(() => _error = switch (e) {
              PostgrestException(code: 'KH452') => AppStrings.someLentOut,
              _ => ErrorMessages.from(e),
            });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final digits = [FilteringTextInputFormatter.digitsOnly];
    final muted = TextStyle(color: context.palette.muted, fontSize: 12.5);
    final taken = {for (final name in widget.takenNames) name.toLowerCase()};
    // A column, not a lazy list: every field is built, so every one is checked on save.
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetTitle(widget.item == null ? AppStrings.addInventoryItem : AppStrings.editInventoryItem),
              const SizedBox(height: 8),
              const RequiredNote(),
              TextFormField(
                controller: _name,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  label: RequiredLabel(AppStrings.itemName),
                  hintText: AppStrings.itemNameHint,
                  counterText: '',
                ),
                onChanged: _nameChanged,
                validator: (v) {
                  final name = v?.trim() ?? '';
                  if (name.isEmpty) return AppStrings.enterItemName;
                  if (taken.contains(name.toLowerCase())) return AppStrings.alreadyHaveItem(name);
                  return null;
                },
              ),
              // Things grounds usually have, as the name is typed: tapping
              // one fills in its name, kind and when it runs low.
              if (widget.item == null)
                ValueListenableBuilder(
                  valueListenable: _name,
                  builder: (context, value, _) {
                    final suggestions =
                        InventoryCatalogue.suggest(value.text, sport: widget.sport, taken: widget.takenNames);
                    if (suggestions.isEmpty) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final s in suggestions)
                            ActionChip(
                              avatar: Icon(inventoryIcon(s.category), size: 18),
                              label: Text(s.name),
                              onPressed: () => _useSuggestion(s),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              const SizedBox(height: 16),
              Text(AppStrings.itemCategory, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final category in InventoryCategory.all)
                    ChoiceChip(
                      avatar: Icon(inventoryIcon(category), size: 18),
                      label: Text(AppStrings.inventoryCategoryLabel(category)),
                      selected: _category == category,
                      onSelected: (_) => setState(() {
                        _category = category;
                        _categoryChosen = true;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _quantity,
                      keyboardType: TextInputType.number,
                      inputFormatters: digits,
                      maxLength: 5,
                      decoration: const InputDecoration(label: RequiredLabel(AppStrings.itemQuantity), counterText: ''),
                      validator: (v) {
                        final n = _count(v ?? '');
                        if (n == null) return AppStrings.enterItemQuantity;
                        if (n < _out) return AppStrings.quantityBelowLent(_out);
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _lowAt,
                      keyboardType: TextInputType.number,
                      inputFormatters: digits,
                      maxLength: 5,
                      decoration: const InputDecoration(
                        labelText: AppStrings.itemLowAt,
                        hintText: AppStrings.itemLowAtHint,
                        counterText: '',
                      ),
                      validator: (v) =>
                          (v ?? '').trim().isEmpty || (_count(v!) ?? 0) >= 1 ? null : AppStrings.lowAtTooSmall,
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                child: Text(AppStrings.itemLowAtHelp, style: muted),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _damaged,
                keyboardType: TextInputType.number,
                inputFormatters: digits,
                maxLength: 5,
                decoration: const InputDecoration(
                  labelText: AppStrings.itemDamaged,
                  helperText: AppStrings.itemDamagedHelp,
                  counterText: '',
                ),
                validator: (v) {
                  final damaged = _count(v ?? '');
                  final quantity = _count(_quantity.text);
                  if (damaged == null || quantity == null || damaged <= quantity - _out) return null;
                  return _out > 0 ? AppStrings.damagedTooManyLent(_out) : AppStrings.damagedTooMany;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _note,
                maxLength: 300,
                maxLines: 2,
                minLines: 1,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: AppStrings.noteLabel, hintText: AppStrings.itemNoteHint),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                FormError(_error!),
              ],
              const SizedBox(height: 16),
              PrimaryButton(label: AppStrings.save, isLoading: _saving, onPressed: _save),
              if (widget.item != null) ...[
                const SizedBox(height: 4),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: context.palette.danger),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text(AppStrings.removeItem),
                  onPressed: _saving ? null : _remove,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
