import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../shared/models/inventory_item.dart';
import '../../../shared/models/regular_booking.dart';
import '../data/inventory_repository.dart';
import 'booking_providers.dart';
import 'venue_providers.dart';

// Riverpod providers: a ground's inventory, for its manager and admins.

/// Everything at a venue, and what's lent out. Invalidate after any change.
final inventoryProvider = FutureProvider.autoDispose.family<Inventory, String>(
    (ref, venueId) => ref.watch(inventoryRepositoryProvider).getInventory(venueId));

/// How many items at a venue are running low, for the card on its home.
final lowInventoryCountProvider = Provider.autoDispose.family<int, String>(
    (ref, venueId) => ref.watch(inventoryProvider(venueId)).valueOrNull?.low.length ?? 0);

/// How many lots lent out at a venue should be back by now.
final overdueLoanCountProvider = Provider.autoDispose.family<int, String>(
    (ref, venueId) => ref.watch(inventoryProvider(venueId)).valueOrNull?.overdueCount() ?? 0);

/// The most usable each item has had (from its history), for 'To buy'.
final inventoryPeaksProvider = FutureProvider.autoDispose.family<Map<String, int>, String>(
    (ref, venueId) => ref.watch(inventoryRepositoryProvider).getPeaks(venueId));

/// The latest changes at a venue, or to one item.
final inventoryHistoryProvider = FutureProvider.autoDispose.family<List<InventoryEvent>, ({String venueId, String? itemId})>(
    (ref, q) => ref.watch(inventoryRepositoryProvider).getHistory(q.venueId, itemId: q.itemId));

/// Someone with the ground today, to lend to: a booking (in the app or by
/// phone) or a regular booking, whose game isn't over yet.
typedef PlayingToday = ({
  String borrower, // their team, or their name
  String? phone,
  DateTime startsAt,
  DateTime endsAt,
  String? bookingId, // null: a regular booking
});

/// Who plays at a venue today and isn't done yet, earliest first: the
/// people the manager most likely lends balls and bibs to.
final playingTodayProvider = FutureProvider.autoDispose.family<List<PlayingToday>, String>((ref, venueId) async {
  final today = BhutanTime.today();
  final now = DateTime.now();
  final ground = (await ref.watch(venueDetailsProvider(venueId).future))?.grounds.firstOrNull;
  final (bookings, regulars) = await (
    ref.watch(dayBookingsProvider((venueId: venueId, day: today)).future),
    ground == null ? Future.value(const <RegularBooking>[]) : ref.watch(regularBookingsProvider(ground.id).future),
  ).wait;
  String who(String? team, String name) => switch (team?.trim()) { final t? when t.isNotEmpty => t, _ => name };
  final playing = <PlayingToday>[
    for (final b in bookings)
      if ((b.status == BookingStatus.confirmed || b.status == BookingStatus.completed) && b.endsAt.isAfter(now))
        (borrower: who(b.teamName, b.contactName), phone: b.contactPhone, startsAt: b.startsAt, endsAt: b.endsAt, bookingId: b.id),
    for (final r in regulars)
      if (r.weekday == BhutanTime.weekdayOf(today) && BhutanTime.at(today, r.endHour).isAfter(now))
        (
          borrower: who(r.teamName, r.name),
          phone: r.phone,
          startsAt: BhutanTime.at(today, r.startHour),
          endsAt: BhutanTime.at(today, r.endHour),
          bookingId: null,
        ),
  ];
  return playing..sort((a, b) => a.startsAt.compareTo(b.startsAt));
});

/// After any change at a venue: its inventory, what to buy and its history
/// load again. [invalidate] is a WidgetRef's or a ProviderContainer's.
void invalidateInventory(void Function(ProviderOrFamily) invalidate, String venueId) {
  invalidate(inventoryProvider(venueId));
  invalidate(inventoryPeaksProvider(venueId));
  invalidate(inventoryHistoryProvider);
}
