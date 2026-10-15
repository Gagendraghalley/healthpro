import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../shared/models/inventory_item.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../data/inventory_repository.dart';
import '../providers/inventory_providers.dart';
import 'contact_row.dart';
import 'count_stepper.dart';

/// What was lent to someone comes back: all of it fine (one tap), or with
/// how many of each came back damaged or not at all. The counts follow:
/// damaged ones are marked damaged, lost ones are no longer counted.
class InventoryReturnSheet extends ConsumerStatefulWidget {
  final String venueId;
  final LoanGroup group;

  const InventoryReturnSheet({super.key, required this.venueId, required this.group});

  @override
  ConsumerState<InventoryReturnSheet> createState() => _InventoryReturnSheetState();
}

class _InventoryReturnSheetState extends ConsumerState<InventoryReturnSheet> {
  final _damaged = <String, int>{};
  final _lost = <String, int>{};
  bool _saving = false;
  String? _error;

  Future<void> _return() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final group = widget.group;
    try {
      await ref.read(inventoryRepositoryProvider).markReturned(group.id, {
        for (final (:loan, item: _) in group.loans)
          if ((_damaged[loan.id] ?? 0) + (_lost[loan.id] ?? 0) > 0)
            loan.id: (damaged: _damaged[loan.id] ?? 0, lost: _lost[loan.id] ?? 0),
      });
      invalidateInventory(ref.invalidate, widget.venueId);
      navigator.pop();
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(AppStrings.returnedDone(group.borrower))));
    } catch (e) {
      if (mounted) setState(() => _error = ErrorMessages.from(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    final muted = TextStyle(color: context.palette.muted);
    final phone = group.phone;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetTitle(AppStrings.backFrom(group.borrower)),
            const SizedBox(height: 8),
            const InfoNote(icon: Icons.move_to_inbox_outlined, text: AppStrings.returnHint),
            if (phone != null) ...[
              const SizedBox(height: 12),
              ContactRow(phone: phone),
            ],
            for (final (:loan, :item) in group.loans) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        AppStrings.loanItems([(name: item?.name ?? '', quantity: loan.quantity)]),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Row(
                        children: [
                          Expanded(child: Text(AppStrings.damagedOnReturn, style: muted)),
                          CountStepper(
                            value: _damaged[loan.id] ?? 0,
                            max: loan.quantity - (_lost[loan.id] ?? 0),
                            label: '${item?.name ?? ''}, ${AppStrings.damagedOnReturn}',
                            onChanged: (n) => setState(() => _damaged[loan.id] = n),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(child: Text(AppStrings.lostOnReturn, style: muted)),
                          CountStepper(
                            value: _lost[loan.id] ?? 0,
                            max: loan.quantity - (_damaged[loan.id] ?? 0),
                            label: '${item?.name ?? ''}, ${AppStrings.lostOnReturn}',
                            onChanged: (n) => setState(() => _lost[loan.id] = n),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              FormError(_error!),
            ],
            const SizedBox(height: 16),
            PrimaryButton(label: AppStrings.markReturned, isLoading: _saving, onPressed: _return),
          ],
        ),
      ),
    );
  }
}
