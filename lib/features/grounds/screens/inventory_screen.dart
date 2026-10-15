import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../shared/models/inventory_item.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../web/web_card_grid.dart';
import '../data/inventory_repository.dart';
import '../providers/inventory_providers.dart';
import '../providers/venue_providers.dart';
import '../widgets/count_stepper.dart';
import '../widgets/inventory_details_sheet.dart';
import '../widgets/inventory_history.dart';
import '../widgets/inventory_icon.dart';
import '../widgets/inventory_item_sheet.dart';
import '../widgets/inventory_lend_sheet.dart';
import '../widgets/inventory_restock_sheet.dart';
import '../widgets/inventory_return_sheet.dart';
import '../widgets/inventory_starter_sheet.dart';
import '../widgets/status_pill.dart';

/// Inventory (a ground's manager, and admins)
/// Purpose: Everything the ground has, by kind (balls, bibs, cones, goals
/// and nets, first aid, ground care): how many of each, which are damaged,
/// what's running low and what's lent out. + and − change a count with one
/// tap; balls and bibs are lent to today's teams and marked back; To buy
/// says how many to get; History says who changed what.
/// Backend: venue_inventory_items, venue_inventory_loans and the functions
/// of supabase/updates.sql, section 17.
/// Done when: The manager knows what the ground has, what's out with whom,
/// and what to buy, without counting by hand.
class InventoryScreen extends ConsumerStatefulWidget {
  final String venueId;

  const InventoryScreen({super.key, required this.venueId});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

enum _Filter { all, low, damaged, lent }

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  final _search = TextEditingController();
  _Filter _filter = _Filter.all;

  String get _venueId => widget.venueId;

  String? get _sport => ref.read(venueDetailsProvider(_venueId)).valueOrNull?.grounds.firstOrNull?.sport;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<T?> _sheet<T>(WidgetBuilder builder) => showAppSheet<T>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        useSafeArea: true,
        builder: builder,
      );

  void _add(Inventory inventory, {InventoryItem? item}) => _sheet<void>((_) => InventoryItemSheet(
        venueId: _venueId,
        item: item,
        sport: _sport,
        takenNames: {for (final i in inventory.items) if (i.id != item?.id) i.name},
      ));

  void _lend(Inventory inventory, {String? itemId}) =>
      _sheet<void>((_) => InventoryLendSheet(venueId: _venueId, inventory: inventory, itemId: itemId));

  Future<void> _open(InventoryItem item) async {
    final action = await _sheet<InventoryItemAction>((_) => InventoryDetailsSheet(venueId: _venueId, itemId: item.id));
    final inventory = ref.read(inventoryProvider(_venueId)).valueOrNull;
    if (action == null || inventory == null || !mounted) return;
    final latest = inventory.item(item.id) ?? item;
    switch (action) {
      case InventoryItemAction.lend:
        _lend(inventory, itemId: latest.id);
      case InventoryItemAction.edit:
        _add(inventory, item: latest);
    }
  }

  bool _shows(InventoryItem item) {
    final words = _search.text.trim().toLowerCase();
    if (words.isNotEmpty && !'${item.name} ${item.note ?? ''}'.toLowerCase().contains(words)) return false;
    return switch (_filter) {
      _Filter.all => true,
      _Filter.low => item.isLow,
      _Filter.damaged => item.damaged > 0,
      _Filter.lent => item.out > 0,
    };
  }

  @override
  Widget build(BuildContext context) {
    final inventory = ref.watch(inventoryProvider(_venueId));
    final low = ref.watch(lowInventoryCountProvider(_venueId));
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.inventory),
        actions: [
          IconButton(
            tooltip: AppStrings.toBuy,
            icon: Badge(isLabelVisible: low > 0, label: Text('$low'), child: const Icon(Icons.shopping_cart_outlined)),
            onPressed: () => _sheet<void>((_) => InventoryRestockSheet(
                  venueId: _venueId,
                  venueName: ref.read(venueDetailsProvider(_venueId)).valueOrNull?.venue.name,
                )),
          ),
          IconButton(
            tooltip: AppStrings.history,
            icon: const Icon(Icons.history_rounded),
            onPressed: () => _sheet<void>((_) => InventoryHistorySheet(venueId: _venueId)),
          ),
        ],
      ),
      floatingActionButton: switch (inventory) {
        AsyncData(:final value) => FloatingActionButton.extended(
            icon: const Icon(Icons.add_rounded),
            label: const Text(AppStrings.addInventoryItem),
            onPressed: () => _add(value),
          ),
        _ => null,
      },
      body: SafeArea(
        child: AsyncView(
          value: inventory,
          onRetry: () => ref.invalidate(inventoryProvider(_venueId)),
          data: (inventory) => inventory.items.isEmpty
              ? EmptyState(
                  icon: inventoryCardIcon,
                  message: AppStrings.noInventory,
                  actionLabel: AppStrings.starterSet,
                  onAction: () => _sheet<void>((_) => InventoryStarterSheet(venueId: _venueId, sport: _sport)),
                )
              : RefreshIndicator(
                  onRefresh: () => Future.wait([
                    ref.refresh(inventoryProvider(_venueId).future),
                    ref.refresh(playingTodayProvider(_venueId).future),
                  ]),
                  child: _list(inventory),
                ),
        ),
      ),
    );
  }

  Widget _list(Inventory inventory) {
    final p = context.palette;
    final low = inventory.low;
    final loans = inventory.loanGroups;
    final shown = [for (final item in inventory.items) if (_shows(item)) item];
    final damaged = inventory.items.where((i) => i.damaged > 0).length;
    final lent = inventory.items.where((i) => i.out > 0).length;
    // Filters only once there's something to filter by (and the one chosen).
    final filters = [
      (_Filter.all, AppStrings.filterAll),
      if (low.isNotEmpty || _filter == _Filter.low) (_Filter.low, AppStrings.filterLow(low.length)),
      if (damaged > 0 || _filter == _Filter.damaged) (_Filter.damaged, AppStrings.filterDamaged(damaged)),
      if (lent > 0 || _filter == _Filter.lent) (_Filter.lent, AppStrings.filterLent(lent)),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), // room for the add button
      children: [
        const InfoNote(icon: inventoryCardIcon, text: AppStrings.inventoryHint),
        if (low.isNotEmpty) ...[
          const SizedBox(height: 8),
          InfoNote(
            icon: Icons.warning_amber_rounded,
            iconColor: p.danger,
            text: AppStrings.runningLowNote([for (final i in low) (name: i.name, left: i.usable)]),
          ),
        ],
        const SizedBox(height: 20),
        SectionHeader(
          AppStrings.lentOutNow,
          action: TextButton.icon(
            icon: const Icon(Icons.outbox_outlined),
            label: const Text(AppStrings.lendToTeam),
            onPressed: inventory.items.any((i) => i.available > 0) ? () => _lend(inventory) : null,
          ),
        ),
        const SizedBox(height: 8),
        if (loans.isEmpty)
          Text(AppStrings.nothingLentOut, style: TextStyle(color: p.muted))
        else
          ...webCards(context, [
            for (final group in loans)
              _LoanCard(
                group: group,
                onReturn: () => _sheet<void>((_) => InventoryReturnSheet(venueId: _venueId, group: group)),
              ),
          ], gap: 8),
        const SizedBox(height: 20),
        TextField(
          controller: _search,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: AppStrings.searchInventory,
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: AppStrings.close,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => setState(_search.clear),
                  ),
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (filters.length > 1) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final (filter, label) in filters)
                ChoiceChip(
                  label: Text(label),
                  selected: _filter == filter,
                  onSelected: (_) => setState(() => _filter = filter),
                ),
            ],
          ),
        ],
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Text(AppStrings.noMatchingItems, textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
          ),
        for (final MapEntry(key: category, value: group) in InventoryItem.byCategory(shown).entries) ...[
          const SizedBox(height: 20),
          SectionHeader(AppStrings.inventoryCategoryLabel(category)),
          const SizedBox(height: 10),
          ...webCards(context, [
            for (final item in group) _ItemCard(key: ValueKey(item.id), item: item, onTap: () => _open(item)),
          ], gap: 8),
        ],
      ],
    );
  }
}

/// What someone has borrowed, when it's due back (in red once it's late),
/// and the way to mark it back.
class _LoanCard extends StatelessWidget {
  final LoanGroup group;
  final VoidCallback onReturn;

  const _LoanCard({required this.group, required this.onReturn});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final due = group.dueAt;
    final overdue = group.isOverdue();
    return Card(
      color: overdue ? p.highlight : null,
      shape: overdue
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: p.danger.withValues(alpha: 0.4)),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const IconTile(icon: Icons.outbox_outlined),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(group.borrower, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                ),
                if (overdue) StatusPill(label: AppStrings.notBackYet, color: p.danger),
              ],
            ),
            const SizedBox(height: 8),
            Text(AppStrings.loanItems([for (final l in group.loans) (name: l.item?.name ?? '', quantity: l.loan.quantity)])),
            const SizedBox(height: 2),
            Text(
              [
                if (due != null) overdue ? AppStrings.overdueSince(due) : AppStrings.dueBack(due),
                AppStrings.lentAgo(group.lentAt),
              ].join(' · '),
              style: TextStyle(color: overdue ? p.danger : p.muted, fontWeight: overdue ? FontWeight.w600 : null),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                icon: const Icon(Icons.move_to_inbox_outlined),
                label: const Text(AppStrings.markReturned),
                onPressed: onReturn,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One item: what it is, whether it's running low, what's damaged or lent
/// out, and its count with − and + beside it. Tapping it opens it.
class _ItemCard extends ConsumerStatefulWidget {
  final InventoryItem item;
  final VoidCallback onTap;

  const _ItemCard({super.key, required this.item, required this.onTap});

  @override
  ConsumerState<_ItemCard> createState() => _ItemCardState();
}

class _ItemCardState extends ConsumerState<_ItemCard> {
  // Each tap is shown at once and sent straight away. Shown on top of the
  // item until the list has reloaded with them all.
  int _unsaved = 0;
  int _sending = 0; // taps not answered yet
  bool _reloading = false;
  // Outlives this card, so the list still reloads when the page is left
  // before the last tap is answered (the ground's home shows what's low).
  late ProviderContainer _container;

  InventoryItem get _shown => widget.item.adjusted(_unsaved);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _container = ProviderScope.containerOf(context, listen: false);
  }

  @override
  void didUpdateWidget(_ItemCard old) {
    super.didUpdateWidget(old);
    // The reloaded list has every tap in it now.
    if (_reloading && _sending == 0 && !identical(widget.item, old.item)) {
      _unsaved = 0;
      _reloading = false;
    }
  }

  Future<void> _adjust(int change) async {
    final item = widget.item;
    final repo = ref.read(inventoryRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _unsaved += change;
      _sending++;
    });
    try {
      await repo.adjust(item.id, change);
    } catch (e) {
      if (mounted) setState(() => _unsaved -= change);
      messenger.showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
    } finally {
      _sending--;
      if (_sending == 0) {
        _reloading = true;
        invalidateInventory(_container.invalidate, item.venueId);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = _shown;
    final p = context.palette;
    final details = [
      if (item.damaged > 0) AppStrings.damagedCount(item.damaged),
      if (item.out > 0) AppStrings.lentCount(item.out),
      if (item.note case final note?) note,
    ];
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
        leading: IconTile(icon: inventoryIcon(item.category), color: item.isLow ? p.danger : null, size: 44),
        title: Text(item.name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: details.isEmpty && !item.isLow
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (details.isNotEmpty) Text(details.join(' · ')),
                  if (item.isLow) ...[
                    const SizedBox(height: 4),
                    StatusPill(label: AppStrings.runningLow, color: p.danger),
                  ],
                ],
              ),
        // Lent ones can't be taken away here: they're marked back instead.
        trailing: CountStepper(
          value: item.quantity,
          min: item.out,
          max: 99999,
          label: item.name,
          onChanged: (n) => _adjust(n - item.quantity),
        ),
        onTap: widget.onTap,
      ),
    );
  }
}
