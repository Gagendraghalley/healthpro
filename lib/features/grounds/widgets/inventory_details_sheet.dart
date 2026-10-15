import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../shared/models/inventory_item.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../data/inventory_repository.dart';
import '../providers/inventory_providers.dart';
import 'count_stepper.dart';
import 'inventory_history.dart';
import 'status_pill.dart';

/// What the item's page asks the inventory screen to open next.
enum InventoryItemAction { lend, edit }

/// One item: how many in all, on the shelf, lent out and damaged; lending
/// some, marking some damaged, repaired or thrown away; editing it; and its
/// latest changes. Closes with an [InventoryItemAction] for the screen to
/// open the lend or edit sheet.
class InventoryDetailsSheet extends ConsumerStatefulWidget {
  final String venueId;
  final String itemId;

  const InventoryDetailsSheet({super.key, required this.venueId, required this.itemId});

  @override
  ConsumerState<InventoryDetailsSheet> createState() => _InventoryDetailsSheetState();
}

class _InventoryDetailsSheetState extends ConsumerState<InventoryDetailsSheet> {
  bool _saving = false;

  /// How many to mark damaged, repaired or thrown away (up to [max]): asked
  /// in a small dialog, then saved.
  Future<void> _damage(InventoryItem item, String action, int max) async {
    final (title, hint) = switch (action) {
      InventoryEventKind.damaged => (AppStrings.howManyDamaged, null),
      InventoryEventKind.repaired => (AppStrings.howManyRepaired, null),
      _ => (AppStrings.howManyThrownAway, AppStrings.thrownAwayHint),
    };
    final amount = await showDialog<int>(
      context: context,
      builder: (context) {
        var n = 1;
        return StatefulBuilder(
          builder: (context, setState) => AlertDialog(
            title: Text(title),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (hint != null) Text(hint),
                const SizedBox(height: 8),
                CountStepper(value: n, min: 1, max: max, label: item.name, onChanged: (v) => setState(() => n = v)),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text(AppStrings.cancel)),
              FilledButton(
                onPressed: () => Navigator.pop(context, n),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                child: const Text(AppStrings.save),
              ),
            ],
          ),
        );
      },
    );
    if (amount == null || !mounted) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(inventoryRepositoryProvider).setDamage(item.id, action, amount);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(
        content: Text(switch (action) {
          InventoryEventKind.damaged => AppStrings.markedDamaged(amount),
          InventoryEventKind.repaired => AppStrings.markedRepaired(amount),
          _ => AppStrings.markedThrownAway(amount),
        }),
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text(e is PostgrestException && e.code == 'KH451' ? AppStrings.notEnoughOnShelf : ErrorMessages.from(e)),
      ));
    } finally {
      invalidateInventory(ref.invalidate, widget.venueId);
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final item = ref.watch(inventoryProvider(widget.venueId)).valueOrNull?.item(widget.itemId);
    if (item == null) {
      return const SafeArea(child: Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())));
    }
    final history = ref.watch(inventoryHistoryProvider((venueId: widget.venueId, itemId: item.id))).valueOrNull;
    Widget stat(String label, int n, {Color? color}) => Expanded(
          child: Column(
            children: [
              Text('$n', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color)),
              Text(label, textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12.5)),
            ],
          ),
        );
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          children: [
            SheetTitle(item.name),
            Text(
              [AppStrings.inventoryCategoryLabel(item.kindKey), if (item.note case final note?) note].join(' · '),
              style: TextStyle(color: p.muted),
            ),
            if (item.isLow) ...[
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: StatusPill(label: AppStrings.runningLow, color: p.danger),
              ),
            ],
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    stat(AppStrings.inAll, item.quantity),
                    stat(AppStrings.onTheShelf, item.available, color: item.isLow ? p.danger : null),
                    stat(AppStrings.lentOut, item.out),
                    stat(AppStrings.damagedLabel, item.damaged),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_saving)
              const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()))
            else ...[
              FilledButton.icon(
                icon: const Icon(Icons.outbox_outlined),
                label: const Text(AppStrings.lend),
                onPressed: item.available > 0 ? () => Navigator.pop(context, InventoryItemAction.lend) : null,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (item.available > 0)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.heart_broken_outlined),
                      label: const Text(AppStrings.markDamaged),
                      onPressed: () => _damage(item, InventoryEventKind.damaged, item.available),
                    ),
                  if (item.damaged > 0) ...[
                    OutlinedButton.icon(
                      icon: const Icon(Icons.build_outlined),
                      label: const Text(AppStrings.markRepaired),
                      onPressed: () => _damage(item, InventoryEventKind.repaired, item.damaged),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.delete_sweep_outlined),
                      label: const Text(AppStrings.throwAwayDamaged),
                      onPressed: () => _damage(item, InventoryEventKind.discarded, item.damaged),
                    ),
                  ],
                  OutlinedButton.icon(
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text(AppStrings.edit),
                    onPressed: () => Navigator.pop(context, InventoryItemAction.edit),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            Text(AppStrings.history, style: Theme.of(context).textTheme.titleSmall),
            if (history == null)
              const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
            else if (history.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(AppStrings.noHistory, style: TextStyle(color: p.muted)),
              )
            else
              for (final e in history.take(10)) InventoryEventTile(event: e),
          ],
        ),
      ),
    );
  }
}
