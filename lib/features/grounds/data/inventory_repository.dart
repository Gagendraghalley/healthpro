import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_client.dart';
import '../../../shared/models/inventory_item.dart';
import '../logic/inventory_catalogue.dart';

/// Talks to Supabase about a ground's inventory (supabase/updates.sql,
/// section 17). Only the ground's manager and admins read or change it;
/// every change goes through a database function, which checks who may make
/// it and notes it in the item's history. Postgres errors: KH451, not that
/// many on the shelf; KH452, some are lent out.
class InventoryRepository {
  final SupabaseClient _db;
  InventoryRepository(this._db);

  /// Everything at [venueId], and what's lent out now.
  Future<Inventory> getInventory(String venueId) async {
    final (items, loans) = await (
      _db.from('venue_inventory_items').select().eq('venue_id', venueId).order('name').limit(1000),
      _db.from('venue_inventory_loans').select().eq('venue_id', venueId).isFilter('returned_at', null).limit(1000),
    ).wait;
    return Inventory.from(items.map(InventoryItem.fromJson).toList(), loans.map(InventoryLoan.fromJson).toList());
  }

  /// The most usable of each item at [venueId] has had, from its history:
  /// how many to buy to get back there.
  Future<Map<String, int>> getPeaks(String venueId) async {
    final rows = await _db
        .from('venue_inventory_events')
        .select('item_id, quantity, damaged')
        .eq('venue_id', venueId)
        .order('created_at', ascending: false)
        .limit(5000);
    return RestockLine.peaksFrom([
      for (final r in rows)
        (itemId: r['item_id'] as String, quantity: r['quantity'] as int, damaged: r['damaged'] as int),
    ]);
  }

  /// The latest changes at [venueId], or to one item ([itemId]), newest first.
  Future<List<InventoryEvent>> getHistory(String venueId, {String? itemId, int max = 100}) async {
    final rows = await _db.rpc('inventory_history', params: {'venue': venueId, 'item': itemId, 'max_rows': max}) as List;
    return rows.cast<Map<String, dynamic>>().map(InventoryEvent.fromJson).toList();
  }

  /// Adds [item] to [venueId]'s inventory, or saves the changes to it when
  /// it has an ID. KH452: fewer than are lent out, with the damaged ones.
  Future<void> saveItem(String venueId, InventoryItem item) async {
    await _db.rpc('save_inventory_item', params: {
      'venue': venueId,
      'item': item.id.isEmpty ? null : item.id,
      'name': item.name,
      'category': item.category,
      'quantity': item.quantity,
      'damaged': item.damaged,
      'low_at': item.lowAt,
      'note': item.note,
    });
  }

  /// Adds a starter set at once: each [items] with how many there are.
  Future<void> addItems(String venueId, List<({CatalogueItem item, int quantity})> items) async {
    await _db.rpc('add_inventory_items', params: {
      'venue': venueId,
      'items': [
        for (final (:item, :quantity) in items)
          {'name': item.name, 'category': item.category, 'quantity': quantity, 'low_at': item.lowAt},
      ],
    });
  }

  /// Removes an item and its history. KH452: some are lent out.
  Future<void> removeItem(String itemId) async {
    await _db.rpc('remove_inventory_item', params: {'item': itemId});
  }

  /// Adds [change] to the item's count, or takes it away when negative
  /// (adjust_inventory_item); returns the new count.
  Future<int> adjust(String itemId, int change) async {
    final count = await _db.rpc('adjust_inventory_item', params: {'item': itemId, 'change': change});
    return count as int;
  }

  /// [amount] of an item damaged, repaired, or (damaged ones) thrown away:
  /// [action] is InventoryEventKind.damaged, repaired or discarded. KH451:
  /// not that many on the shelf to damage.
  Future<void> setDamage(String itemId, String action, int amount) async {
    await _db.rpc('set_inventory_damage', params: {'item': itemId, 'action': action, 'amount': amount});
  }

  /// Lends [items] (each with how many) to [borrower], for [bookingId]'s
  /// game if any, until [dueAt]. KH451: not that many on the shelf.
  Future<void> lend({
    required String venueId,
    required List<({String itemId, int quantity})> items,
    required String borrower,
    String? phone,
    String? bookingId,
    DateTime? dueAt,
    String? note,
  }) async {
    await _db.rpc('lend_inventory', params: {
      'venue': venueId,
      'items': [for (final (:itemId, :quantity) in items) {'item': itemId, 'quantity': quantity}],
      'borrower': borrower,
      'phone': phone,
      'booking': bookingId,
      'due_at': dueAt?.toUtc().toIso8601String(),
      'note': note,
    });
  }

  /// Everything in [groupId] is back; [problems] says how many of each loan
  /// came back damaged or not at all (the rest are fine).
  Future<void> markReturned(String groupId, Map<String, ({int damaged, int lost})> problems) async {
    await _db.rpc('return_inventory', params: {
      'loan_group': groupId,
      'items': [
        for (final MapEntry(key: loan, value: (:damaged, :lost)) in problems.entries)
          {'loan': loan, 'damaged': damaged, 'lost': lost},
      ],
    });
  }
}

final inventoryRepositoryProvider =
    Provider<InventoryRepository>((ref) => InventoryRepository(ref.watch(supabaseProvider)));
