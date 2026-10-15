import 'dart:math' as math;

import '../../core/constants/app_constants.dart';

/// One kind of thing a ground has, in its manager's inventory
/// (venue_inventory_items, supabase/updates.sql section 17): 'Match ball'
/// ×12, 2 of them damaged, 4 lent out. Only the ground's manager and admins
/// read it.
class InventoryItem {
  final String id;
  final String venueId;
  final String name;
  final String category; // an InventoryCategory value
  final int quantity; // how many there are, damaged and lent ones included
  final int damaged;
  final int? lowAt; // running low at this many usable or fewer; null: never
  final String? note;
  final int out; // lent out now (from the open loans, Inventory.from)

  const InventoryItem({
    required this.id,
    required this.venueId,
    required this.name,
    this.category = InventoryCategory.other,
    required this.quantity,
    this.damaged = 0,
    this.lowAt,
    this.note,
    this.out = 0,
  });

  factory InventoryItem.fromJson(Map<String, dynamic> json) => InventoryItem(
        id: json['id'] as String,
        venueId: json['venue_id'] as String,
        name: json['name'] as String? ?? '',
        category: json['category'] as String? ?? InventoryCategory.other,
        quantity: json['quantity'] as int? ?? 0,
        damaged: json['damaged'] as int? ?? 0,
        lowAt: json['low_at'] as int?,
        note: json['note'] as String?,
      );

  InventoryItem _with({int? quantity, int? damaged, int? out}) => InventoryItem(
        id: id,
        venueId: venueId,
        name: name,
        category: category,
        quantity: quantity ?? this.quantity,
        damaged: damaged ?? this.damaged,
        lowAt: lowAt,
        note: note,
        out: out ?? this.out,
      );

  /// The ones that can be used, lent ones too: not damaged.
  int get usable => quantity - damaged;

  /// On the shelf now: not damaged, not lent out. Only these can be lent.
  int get available => quantity - damaged - out;

  /// Usable ones are down to [lowAt] or fewer. Lent ones count: they come back.
  bool get isLow {
    final lowAt = this.lowAt;
    return lowAt != null && usable <= lowAt;
  }

  /// [quantity] changed by [change], as the database does
  /// (adjust_inventory_item): never fewer than are lent out, and damaged
  /// ones stay at most the rest.
  InventoryItem adjusted(int change) {
    final count = math.max(math.min(quantity + change, 100000), out);
    return _with(quantity: count, damaged: math.min(damaged, count - out));
  }

  /// Its [category], or 'other' for one this version of the app doesn't know.
  String get kindKey => InventoryCategory.all.contains(category) ? category : InventoryCategory.other;

  /// [items] by category, in InventoryCategory.all's order, each by name;
  /// only categories with some.
  static Map<String, List<InventoryItem>> byCategory(List<InventoryItem> items) => {
        for (final category in InventoryCategory.all)
          if (items.where((i) => i.kindKey == category).toList() case final list when list.isNotEmpty)
            category: list..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
      };
}

/// Some of an item lent to a team (or anyone), until it's back
/// (venue_inventory_loans). Those lent together share [groupId].
class InventoryLoan {
  final String id;
  final String groupId;
  final String itemId;
  final int quantity;
  final String borrower;
  final String? phone; // +975XXXXXXXX
  final String? bookingId;
  final DateTime? dueAt; // null: no set time
  final DateTime lentAt;
  final String? note;

  const InventoryLoan({
    required this.id,
    required this.groupId,
    required this.itemId,
    required this.quantity,
    required this.borrower,
    this.phone,
    this.bookingId,
    this.dueAt,
    required this.lentAt,
    this.note,
  });

  factory InventoryLoan.fromJson(Map<String, dynamic> json) => InventoryLoan(
        id: json['id'] as String,
        groupId: json['group_id'] as String,
        itemId: json['item_id'] as String,
        quantity: json['quantity'] as int,
        borrower: json['borrower'] as String? ?? '',
        phone: json['phone'] as String?,
        bookingId: json['booking_id'] as String?,
        dueAt: DateTime.tryParse(json['due_at'] as String? ?? ''),
        lentAt: DateTime.parse(json['lent_at'] as String),
        note: json['note'] as String?,
      );
}

/// Everything lent to someone at once: 2 match balls and 10 bibs to Karma FC.
class LoanGroup {
  final String id;
  final List<({InventoryLoan loan, InventoryItem? item})> loans;

  const LoanGroup({required this.id, required this.loans});

  InventoryLoan get first => loans.first.loan;
  String get borrower => first.borrower;
  String? get phone => first.phone;
  DateTime? get dueAt => first.dueAt;
  DateTime get lentAt => first.lentAt;

  /// Should be back by now.
  bool isOverdue({DateTime? now}) {
    final due = dueAt;
    return due != null && (now ?? DateTime.now()).isAfter(due);
  }
}

/// A ground's whole inventory: its items, each with how many are lent out,
/// and what's lent out now.
class Inventory {
  final List<InventoryItem> items;
  final List<InventoryLoan> openLoans;

  const Inventory({this.items = const [], this.openLoans = const []});

  /// [items] as the database has them, with how many [openLoans] has of each.
  factory Inventory.from(List<InventoryItem> items, List<InventoryLoan> openLoans) {
    final out = <String, int>{};
    for (final loan in openLoans) {
      out[loan.itemId] = (out[loan.itemId] ?? 0) + loan.quantity;
    }
    return Inventory(items: [for (final i in items) i._with(out: out[i.id] ?? 0)], openLoans: openLoans);
  }

  InventoryItem? item(String id) => items.where((i) => i.id == id).firstOrNull;

  List<InventoryItem> get low => [for (final i in items) if (i.isLow) i];

  /// What's lent out, by who has it: overdue first, then the soonest due,
  /// then the latest lent.
  List<LoanGroup> get loanGroups {
    final byGroup = <String, List<InventoryLoan>>{};
    for (final loan in openLoans) {
      byGroup.putIfAbsent(loan.groupId, () => []).add(loan);
    }
    final groups = [
      for (final e in byGroup.entries)
        LoanGroup(id: e.key, loans: [for (final loan in e.value) (loan: loan, item: item(loan.itemId))]),
    ];
    return groups
      ..sort((a, b) {
        final (x, y) = (a.dueAt, b.dueAt);
        if (x != null && y != null) return x.compareTo(y);
        if (x != null || y != null) return x != null ? -1 : 1;
        return b.lentAt.compareTo(a.lentAt);
      });
  }

  int overdueCount({DateTime? now}) => loanGroups.where((g) => g.isOverdue(now: now)).length;
}

/// A change to an item, in its history (venue_inventory_events, read with
/// inventory_history).
class InventoryEvent {
  final String id;
  final String itemId;
  final String itemName;
  final String kind; // an InventoryEventKind value
  final int amount; // signed for added, edited and adjusted; otherwise how many
  final String? detail; // who borrowed them
  final int quantity; // the item's count after it
  final int damaged;
  final String? byName;
  final DateTime createdAt;

  const InventoryEvent({
    required this.id,
    required this.itemId,
    required this.itemName,
    required this.kind,
    required this.amount,
    this.detail,
    required this.quantity,
    required this.damaged,
    this.byName,
    required this.createdAt,
  });

  factory InventoryEvent.fromJson(Map<String, dynamic> json) => InventoryEvent(
        id: json['id'] as String,
        itemId: json['item_id'] as String,
        itemName: json['item_name'] as String? ?? '',
        kind: json['kind'] as String,
        amount: json['amount'] as int? ?? 0,
        detail: json['detail'] as String?,
        quantity: json['quantity'] as int? ?? 0,
        damaged: json['damaged'] as int? ?? 0,
        byName: json['by_name'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  /// Usable ones after it.
  int get usable => quantity - damaged;
}

/// How many of a running-low item to buy, and the number that brings it
/// back to: the most usable it has had ([fromHistory]), or else twice where
/// it runs low.
class RestockLine {
  final InventoryItem item;
  final int buy;
  final int target;
  final bool fromHistory;

  const RestockLine({required this.item, required this.buy, required this.target, required this.fromHistory});

  /// Every running-low item in [items], given the most usable each has had
  /// ([peaks], from its history), the most to buy first.
  static List<RestockLine> suggest(List<InventoryItem> items, Map<String, int> peaks) {
    final lines = <RestockLine>[];
    for (final item in items) {
      final lowAt = item.lowAt;
      if (lowAt == null || !item.isLow) continue;
      final peak = math.max(peaks[item.id] ?? 0, item.usable);
      // Back above where it runs low, with room to spare.
      final fromHistory = peak > lowAt;
      final target = fromHistory ? peak : math.max(lowAt * 2, lowAt + 1);
      lines.add(RestockLine(item: item, buy: math.max(target - item.usable, 1), target: target, fromHistory: fromHistory));
    }
    return lines..sort((a, b) => b.buy.compareTo(a.buy));
  }

  /// The most usable of each item over [events] (its history).
  static Map<String, int> peaksFrom(Iterable<({String itemId, int quantity, int damaged})> events) {
    final peaks = <String, int>{};
    for (final e in events) {
      peaks[e.itemId] = math.max(peaks[e.itemId] ?? 0, e.quantity - e.damaged);
    }
    return peaks;
  }
}
