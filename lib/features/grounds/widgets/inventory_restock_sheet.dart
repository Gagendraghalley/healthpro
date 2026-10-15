import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../shared/models/inventory_item.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../data/inventory_repository.dart';
import '../providers/inventory_providers.dart';
import 'inventory_icon.dart';

/// To buy: every item running low, with how many to buy to get back to the
/// most it has had (or twice where it runs low), the most first. The list
/// can be copied to send by WhatsApp, and 'Got them' adds what was bought.
class InventoryRestockSheet extends ConsumerStatefulWidget {
  final String venueId;
  final String? venueName;

  const InventoryRestockSheet({super.key, required this.venueId, this.venueName});

  @override
  ConsumerState<InventoryRestockSheet> createState() => _InventoryRestockSheetState();
}

class _InventoryRestockSheetState extends ConsumerState<InventoryRestockSheet> {
  final _adding = <String>{};

  Future<void> _gotThem(RestockLine line) async {
    setState(() => _adding.add(line.item.id));
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(inventoryRepositoryProvider).adjust(line.item.id, line.buy);
      invalidateInventory(ref.invalidate, widget.venueId);
      messenger.showSnackBar(SnackBar(content: Text(AppStrings.restocked(line.item.name, line.buy))));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
    } finally {
      if (mounted) setState(() => _adding.remove(line.item.id));
    }
  }

  Future<void> _copy(List<RestockLine> lines) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(
      text: AppStrings.toBuyText(widget.venueName, [for (final l in lines) (name: l.item.name, buy: l.buy)]),
    ));
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(const SnackBar(content: Text(AppStrings.listCopied)));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final inventory = ref.watch(inventoryProvider(widget.venueId)).valueOrNull;
    // Before the history loads, as if it had none: twice where each runs low.
    final peaks = ref.watch(inventoryPeaksProvider(widget.venueId)).valueOrNull ?? const {};
    final lines = inventory == null ? const <RestockLine>[] : RestockLine.suggest(inventory.items, peaks);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          children: [
            const SheetTitle(AppStrings.toBuy),
            const SizedBox(height: 8),
            if (lines.isEmpty)
              const InfoNote(icon: Icons.check_circle_outline_rounded, text: AppStrings.nothingToBuy)
            else ...[
              const InfoNote(icon: Icons.shopping_cart_outlined, text: AppStrings.toBuyHint),
              const SizedBox(height: 8),
              for (final line in lines)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(inventoryIcon(line.item.category), color: p.danger),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(line.item.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                            ),
                            Text(AppStrings.buyCount(line.buy),
                                style: TextStyle(fontWeight: FontWeight.w800, color: p.brand, fontSize: 16)),
                            const SizedBox(width: 8),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.only(left: 36, top: 2),
                          child: Text(AppStrings.buyReason(line.target, fromHistory: line.fromHistory),
                              style: TextStyle(color: p.muted)),
                        ),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: _adding.contains(line.item.id)
                              ? const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                                )
                              : TextButton.icon(
                                  icon: const Icon(Icons.add_shopping_cart_rounded),
                                  label: Text(AppStrings.gotThem(line.buy)),
                                  onPressed: () => _gotThem(line),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.copy_rounded),
                label: const Text(AppStrings.copyList),
                onPressed: () => _copy(lines),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
