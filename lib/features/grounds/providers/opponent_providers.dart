import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/dzongkhags.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../shared/models/opponent_post.dart';
import '../../../shared/models/regular_booking.dart';
import '../../auth/data/auth_repository.dart';
import '../../customer/providers/search_providers.dart';
import '../data/opponent_repository.dart';
import 'booking_providers.dart';
import 'venue_providers.dart';

// Riverpod providers: teams that need an opponent (supabase/updates.sql,
// section 19). Everyone sees open matches; players their requests to play
// and their own games' searches; a ground's manager all of its searches.

/// Open matches in the area chosen for grounds (the same choice as for
/// venues), soonest first.
final openMatchesProvider = FutureProvider.autoDispose<List<OpenMatch>>((ref) async {
  final area = await ref.watch(selectedDzongkhagProvider.future);
  return ref.watch(opponentRepositoryProvider).getOpenMatches(dzongkhag: area == kAllDzongkhags ? null : area);
});

/// Open matches at one venue, for its page.
final venueOpenMatchesProvider = FutureProvider.autoDispose.family<List<OpenMatch>, String>(
    (ref, venueId) => ref.watch(opponentRepositoryProvider).getOpenMatches(venueId: venueId));

/// The player's requests to play. Visitors who haven't logged in have none.
final myOpponentRepliesProvider = FutureProvider.autoDispose<List<MyOpponentReply>>((ref) async {
  if (!ref.watch(authRepositoryProvider).isLoggedIn) return const [];
  return ref.watch(opponentRepositoryProvider).getMyReplies();
});

/// The search for each of the player's bookings, by booking ID: the one
/// going on, else the latest.
final myBookingOpponentsProvider = FutureProvider.autoDispose<Map<String, OpponentPost>>((ref) async {
  if (!ref.watch(authRepositoryProvider).isLoggedIn) return const {};
  final posts = await ref.watch(opponentRepositoryProvider).getMyBookingPosts(); // latest first
  return _byBooking(posts);
});

/// A venue's searches, with the teams that asked to play (its manager and
/// admins). Invalidate after any change.
final venueOpponentPostsProvider = FutureProvider.autoDispose.family<List<OpponentPost>, String>(
    (ref, venueId) => ref.watch(opponentRepositoryProvider).getVenuePosts(venueId));

/// How many searches need the manager: teams asking for one, and teams
/// waiting for an answer.
final opponentsToAnswerCountProvider = Provider.autoDispose.family<int, String>((ref, venueId) =>
    ref.watch(venueOpponentPostsProvider(venueId)).valueOrNull?.where((p) => p.needsManager()).length ?? 0);

/// The search for one of a venue's bookings (its manager): the one going
/// on, else the latest.
final bookingOpponentPostProvider = Provider.autoDispose.family<OpponentPost?, ({String venueId, String bookingId})>(
    (ref, q) {
  final posts = ref.watch(venueOpponentPostsProvider(q.venueId)).valueOrNull ?? const <OpponentPost>[];
  return _byBooking(posts.reversed)[q.bookingId];
});

/// [posts] (latest first) by their booking: the one going on, else the latest.
Map<String, OpponentPost> _byBooking(Iterable<OpponentPost> posts) {
  final byBooking = <String, OpponentPost>{};
  for (final p in posts) {
    final bookingId = p.bookingId;
    if (bookingId == null) continue;
    final had = byBooking[bookingId];
    if (had == null || (!OpponentStatus.isLive(had.status) && OpponentStatus.isLive(p.status))) {
      byBooking[bookingId] = p;
    }
  }
  return byBooking;
}

/// A game at a venue that could look for an opponent: a booking (in the app
/// or by phone) or a regular booking's day, in the week ahead.
typedef OpponentGame = ({
  String team, // their team, or their name
  String? contact,
  String? phone,
  DateTime startsAt,
  DateTime endsAt,
  String? bookingId, // null: a regular booking
  bool byPhone,
});

/// The games at a venue still to come in the week ahead that have no search
/// going on, soonest first: what the manager most likely finds an opponent for.
final opponentGamesProvider = FutureProvider.autoDispose.family<List<OpponentGame>, String>((ref, venueId) async {
  final now = DateTime.now();
  final today = BhutanTime.today();
  final ground = (await ref.watch(venueDetailsProvider(venueId).future))?.grounds.firstOrNull;
  final (bookings, regulars, posts) = await (
    ref.watch(venueBookingsProvider(venueId).future),
    ground == null ? Future.value(const <RegularBooking>[]) : ref.watch(regularBookingsProvider(ground.id).future),
    ref.watch(venueOpponentPostsProvider(venueId).future),
  ).wait;
  final live = [for (final p in posts) if (OpponentStatus.isLive(p.status)) p];
  bool searching(DateTime start, DateTime end) => live.any((p) => p.startsAt.isBefore(end) && p.endsAt.isAfter(start));
  String who(String? team, String name) => switch (team?.trim()) { final t? when t.isNotEmpty => t, _ => name };

  final games = <OpponentGame>[
    for (final b in bookings)
      if (!b.isBlock && b.isOpen && b.startsAt.isAfter(now) && !searching(b.startsAt, b.endsAt))
        (
          team: who(b.teamName, b.contactName),
          contact: b.contactName,
          phone: b.contactPhone,
          startsAt: b.startsAt,
          endsAt: b.endsAt,
          bookingId: b.id,
          byPhone: b.isPhone,
        ),
  ];
  // Each regular booking's days in the week ahead.
  for (var i = 0; i < AppConstants.bookingDaysAhead; i++) {
    final day = today.add(Duration(days: i));
    for (final r in regulars.where((r) => r.weekday == BhutanTime.weekdayOf(day))) {
      final start = BhutanTime.at(day, r.startHour);
      final end = BhutanTime.at(day, r.endHour);
      if (!start.isAfter(now) || searching(start, end)) continue;
      games.add((
        team: who(r.teamName, r.name),
        contact: r.name,
        phone: r.phone,
        startsAt: start,
        endsAt: end,
        bookingId: null,
        byPhone: false,
      ));
    }
  }
  return games..sort((a, b) => a.startsAt.compareTo(b.startsAt));
});

/// After any change to a search: everything that shows searches loads
/// again. [invalidate] is a WidgetRef's or a ProviderContainer's.
void invalidateOpponents(void Function(ProviderOrFamily) invalidate, {String? venueId}) {
  invalidate(openMatchesProvider);
  invalidate(venueOpenMatchesProvider);
  invalidate(myOpponentRepliesProvider);
  invalidate(myBookingOpponentsProvider);
  invalidate(venueId == null ? venueOpponentPostsProvider : venueOpponentPostsProvider(venueId));
}
