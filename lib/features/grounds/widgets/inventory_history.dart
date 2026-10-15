import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/models/inventory_item.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../providers/inventory_providers.dart';

/// One change in an inventory's history: what happened (to which item, with
/// [showItem]), who did it and when, and the count after it.
class InventoryEventTile extends StatelessWidget {
  final InventoryEvent event;
  final bool showItem;

  const InventoryEventTile({super.key, required this.event, this.showItem = false});

  static IconData _icon(String kind) => switch (kind) {
        InventoryEventKind.added => Icons.add_box_outlined,
        InventoryEventKind.adjusted => Icons.exposure_rounded,
        InventoryEventKind.damaged => Icons.heart_broken_outlined,
        InventoryEventKind.repaired => Icons.build_outlined,
        InventoryEventKind.discarded || InventoryEventKind.lost => Icons.remove_circle_outline_rounded,
        InventoryEventKind.lent => Icons.outbox_outlined,
        InventoryEventKind.returned => Icons.move_to_inbox_outlined,
        _ => Icons.edit_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final what = AppStrings.inventoryEventLabel(event.kind, event.amount, event.detail);
    final bad = event.kind == InventoryEventKind.lost || event.kind == InventoryEventKind.damaged;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(_icon(event.kind), color: bad ? p.danger : p.muted),
      title: Text(showItem ? '${event.itemName}: ${what[0].toLowerCase()}${what.substring(1)}' : what),
      subtitle: Text(AppStrings.inventoryEventMeta(event.byName, event.createdAt)),
      trailing: Text(AppStrings.countAfter(event.quantity), style: TextStyle(color: p.muted)),
    );
  }
}

/// Every recent change at a venue, newest first: who did what, and when.
class InventoryHistorySheet extends ConsumerWidget {
  final String venueId;

  const InventoryHistorySheet({super.key, required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(inventoryHistoryProvider((venueId: venueId, itemId: null)));
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          children: [
            const SheetTitle(AppStrings.history),
            const SizedBox(height: 8),
            ...switch (history) {
              AsyncData(value: final events) when events.isEmpty => [
                  Text(AppStrings.noHistory, style: TextStyle(color: context.palette.muted)),
                ],
              AsyncData(value: final events) => [for (final e in events) InventoryEventTile(event: e, showItem: true)],
              AsyncError() => [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(AppStrings.genericError),
                    trailing: TextButton(
                      onPressed: () => ref.invalidate(inventoryHistoryProvider((venueId: venueId, itemId: null))),
                      child: const Text(AppStrings.retry),
                    ),
                  ),
                ],
              _ => [const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))],
            },
          ],
        ),
      ),
    );
  }
}
