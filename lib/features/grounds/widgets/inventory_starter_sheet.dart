import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/utils/error_messages.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/required_label.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../data/inventory_repository.dart';
import '../logic/inventory_catalogue.dart';
import '../providers/inventory_providers.dart';
import 'count_stepper.dart';

/// An empty inventory starts with what a ground where [sport] is played
/// usually has, each with a usual count and when it runs low: the manager
/// unticks what they don't have, sets how many they do, and adds them all
/// at once.
class InventoryStarterSheet extends ConsumerStatefulWidget {
  final String venueId;
  final String? sport; // a Sport value

  const InventoryStarterSheet({super.key, required this.venueId, this.sport});

  @override
  ConsumerState<InventoryStarterSheet> createState() => _InventoryStarterSheetState();
}

class _InventoryStarterSheetState extends ConsumerState<InventoryStarterSheet> {
  late final _items = InventoryCatalogue.starterFor(widget.sport);
  late final _counts = {for (final item in _items) item: item.starter!};
  late final _ticked = {..._items};
  bool _saving = false;
  String? _error;

  Future<void> _add() async {
    if (_saving) return;
    if (_ticked.isEmpty) {
      setState(() => _error = AppStrings.chooseStarterItems);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final chosen = [for (final item in _items) if (_ticked.contains(item)) (item: item, quantity: _counts[item]!)];
    try {
      await ref.read(inventoryRepositoryProvider).addItems(widget.venueId, chosen);
      invalidateInventory(ref.invalidate, widget.venueId);
      navigator.pop();
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(AppStrings.starterAdded(chosen.length))));
    } catch (e) {
      if (mounted) setState(() => _error = ErrorMessages.from(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // A column, not a lazy list: a short checklist, all of it there at once.
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetTitle(AppStrings.starterSet),
            const SizedBox(height: 8),
            InfoNote(icon: Icons.auto_awesome_outlined, text: AppStrings.starterSetHint(widget.sport)),
            const SizedBox(height: 8),
            for (final item in _items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Checkbox(
                  value: _ticked.contains(item),
                  onChanged: (on) => setState(() => on == true ? _ticked.add(item) : _ticked.remove(item)),
                ),
                title: Text(item.name),
                trailing: CountStepper(
                  value: _counts[item]!,
                  min: 1,
                  max: 999,
                  label: item.name,
                  onChanged: _ticked.contains(item) ? (n) => setState(() => _counts[item] = n) : null,
                ),
                onTap: () => setState(() => _ticked.contains(item) ? _ticked.remove(item) : _ticked.add(item)),
              ),
            if (_error == AppStrings.chooseStarterItems)
              const InlineError(AppStrings.chooseStarterItems)
            else if (_error != null) ...[
              const SizedBox(height: 8),
              FormError(_error!),
            ],
            const SizedBox(height: 16),
            PrimaryButton(label: AppStrings.addStarterItems(_ticked.length), isLoading: _saving, onPressed: _add),
          ],
        ),
      ),
    );
  }
}
