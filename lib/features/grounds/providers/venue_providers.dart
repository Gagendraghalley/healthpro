import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/dzongkhags.dart';
import '../../../shared/models/contact_activity.dart';
import '../../../shared/models/ground_booking.dart';
import '../../../shared/models/venue.dart';
import '../../../shared/models/venue_review.dart';
import '../data/contact_repository.dart';
import 'area_providers.dart';
import '../data/venue_repository.dart';

// Riverpod providers: venues customers can book, one venue's page, free
// times, reviews; the venues a manager runs; every venue (admins).
// Screens watch these; these call the repositories in ../data/.

/// Sports grounds: listed venues in the dzongkhag chosen on the player's home.
final venuesProvider = FutureProvider.autoDispose<List<Venue>>((ref) async {
  final repo = ref.watch(venueRepositoryProvider);
  final area = await ref.watch(selectedDzongkhagProvider.future);
  return repo.getVenues(dzongkhag: area == kAllDzongkhags ? null : area);
});

/// Every listed sports ground in Bhutan, best rated first: Welcome on the
/// phones. Not narrowed to an area, so the first screen doesn't ask for the
/// phone's location (that comes once someone looks at the grounds).
final topVenuesProvider = FutureProvider.autoDispose<List<Venue>>((ref) async {
  final venues = await ref.watch(venueRepositoryProvider).getVenues();
  return [...venues]..sort((a, b) {
      final byRating = b.avgRating.compareTo(a.avgRating);
      return byRating != 0 ? byRating : b.reviewCount.compareTo(a.reviewCount);
    });
});

/// Only venues with this Sport value; null: every sport.
final sportFilterProvider = StateProvider<String?>((ref) => null);

/// Venues nearest first, once the phone's place is known (else best rated first).
final nearestFirstProvider = StateProvider<bool>((ref) => false);

/// 'See how far each ground is' closed with its ✕: hidden until the app is closed.
final distancePromptClosedProvider = StateProvider<bool>((ref) => false);

/// Search grounds (from the player's home): what's typed, and the venues found.
final venueSearchProvider = StateProvider.autoDispose<String>((ref) => '');

final venueSearchResultsProvider = FutureProvider.autoDispose<List<Venue>>((ref) {
  final query = ref.watch(venueSearchProvider).trim();
  if (query.length < 2) return const [];
  return ref.watch(venueRepositoryProvider).searchVenues(query);
});

/// A venue's page, and the screens that run it. Invalidate
/// after changing the venue or its grounds.
final venueDetailsProvider = FutureProvider.autoDispose.family<VenueDetails?, String>(
    (ref, venueId) => ref.watch(venueRepositoryProvider).getVenue(venueId));

/// The times taken on a ground on a Bhutan day.
final availabilityProvider = FutureProvider.autoDispose.family<List<BusyTime>, ({String groundId, DateTime day})>(
    (ref, key) => ref.watch(venueRepositoryProvider).getAvailability(key.groundId, key.day));

/// Play tonight: the times still free on a Bhutan day at every listed
/// ground in the area chosen for grounds, soonest first.
final freeTimesProvider = FutureProvider.autoDispose.family<List<FreeTime>, DateTime>((ref, day) async {
  final area = await ref.watch(selectedDzongkhagProvider.future);
  return ref.watch(venueRepositoryProvider).getFreeTimes(day, dzongkhag: area == kAllDzongkhags ? null : area);
});

final venueReviewsProvider = FutureProvider.autoDispose.family<List<VenueReview>, String>(
    (ref, venueId) => ref.watch(venueRepositoryProvider).getReviews(venueId));

final myVenueReviewProvider = FutureProvider.autoDispose.family<VenueReview?, String>(
    (ref, venueId) => ref.watch(venueRepositoryProvider).getMyReview(venueId));

/// A venue manager's home: the venues they run. Invalidate after changing one.
final myVenuesProvider =
    FutureProvider.autoDispose<List<Venue>>((ref) => ref.watch(venueRepositoryProvider).getMyVenues());

/// Settings -> Sports venues (admins): every venue, with its manager.
/// Invalidate after adding a venue or changing its manager.
final allVenuesProvider =
    FutureProvider.autoDispose<List<Venue>>((ref) => ref.watch(venueRepositoryProvider).getAllVenues());

/// A venue's 'Through Kuzu Help' (its manager and admins): how many got in
/// touch in the Bhutan month that starts on [month], and from where.
final venueContactSummaryProvider =
    FutureProvider.autoDispose.family<ContactSummary, ({String venueId, DateTime month})>((ref, q) {
  final lastDay = DateTime.utc(q.month.year, q.month.month + 1, 0);
  return ref.watch(contactRepositoryProvider).getVenueSummary(q.venueId, q.month, lastDay);
});
