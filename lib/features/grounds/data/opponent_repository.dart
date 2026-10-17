import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_client.dart';
import '../../../shared/models/opponent_post.dart';

/// Talks to Supabase about teams that need an opponent (supabase/updates.sql,
/// section 19). Every change goes through a database function, which checks
/// who may make it and tells the others. Postgres errors: KH431, the match
/// isn't looking for an opponent (any more); 23505, this player has asked to
/// play it already; 23P01, the game has a search already; KH402, the
/// ground's subscription has ended.
class OpponentRepository {
  final SupabaseClient _db;
  OpponentRepository(this._db);

  /// How long past searches stay on the manager's list, as for bookings.
  static const _managerHistory = Duration(days: 30);

  // Everyone

  /// Open matches still to come, soonest first: in [dzongkhag] (null: all
  /// of Bhutan), or at one venue ([venueId]). Visitors who haven't logged
  /// in see them too.
  Future<List<OpenMatch>> getOpenMatches({String? dzongkhag, String? venueId}) async {
    var query = _db.from('opponent_wanted').select();
    if (dzongkhag != null) query = query.eq('venue_dzongkhag', dzongkhag);
    if (venueId != null) query = query.eq('venue_id', venueId);
    final rows = await query.order('starts_at').limit(100);
    return rows.map(OpenMatch.fromJson).toList();
  }

  // Players

  /// Asks to play an open match as [team], with a [phone] (+975XXXXXXXX)
  /// for the team they'd play (once chosen) and the manager. Returns the
  /// request's ID.
  Future<String> reply({required String postId, required String team, required String phone, String? note}) async {
    final id = await _db.rpc('reply_to_opponent_post', params: {
      'post': postId,
      'team': team,
      'phone': phone,
      'note': note,
    });
    return id as String;
  }

  /// Takes back a request to play: waiting, or chosen (they can't play after all).
  Future<void> withdrawReply(String replyId) async {
    await _db.rpc('withdraw_opponent_reply', params: {'reply': replyId});
  }

  /// The player's requests to play, latest first.
  Future<List<MyOpponentReply>> getMyReplies() async {
    final rows = await _db.from('my_opponent_replies').select().order('starts_at', ascending: false).limit(100);
    return rows.map(MyOpponentReply.fromJson).toList();
  }

  // The team that booked

  /// Searches for the player's own bookings, latest first, each with the
  /// teams that asked to play it (a team's number only once it's chosen) and,
  /// once there is one, its opponent's number.
  Future<List<OpponentPost>> getMyBookingPosts() async {
    final rows = await _db.from('my_opponent_posts').select().order('created_at', ascending: false).limit(100);
    if (rows.isEmpty) return const [];
    final replies = await _db
        .from('my_opponent_post_replies')
        .select()
        .inFilter('post_id', [for (final row in rows) row['id'] as String])
        .order('created_at');
    final byPost = <String, List<OpponentReply>>{};
    for (final reply in replies.map(OpponentReply.fromJson)) {
      byPost.putIfAbsent(reply.postId, () => []).add(reply);
    }
    return [for (final row in rows) OpponentPost.fromJson(row, replies: byPost[row['id']] ?? const [])];
  }

  /// Posts the player's booking still to come for an opponent: open at once,
  /// under Find a match. Returns the search's ID.
  Future<String> askForOpponent({required String bookingId, required String team, String? note}) async {
    final id = await _db.rpc('ask_for_opponent', params: {'booking': bookingId, 'team': team, 'note': note});
    return id as String;
  }

  /// The team that booked stops the search for its game.
  Future<void> withdrawRequest(String postId) async {
    await _db.rpc('withdraw_opponent_request', params: {'post': postId});
  }

  // The ground's manager (and admins)

  /// The venue's searches from the last 30 days on, soonest first, each
  /// with the teams that asked to play it.
  Future<List<OpponentPost>> getVenuePosts(String venueId) async {
    final rows = await _db
        .from('opponent_posts')
        .select()
        .eq('venue_id', venueId)
        .gte('ends_at', DateTime.now().subtract(_managerHistory).toUtc().toIso8601String())
        .order('starts_at')
        .limit(200);
    if (rows.isEmpty) return const [];
    final replies = await _db
        .from('opponent_replies')
        .select()
        .inFilter('post_id', [for (final row in rows) row['id'] as String])
        .order('created_at');
    final byPost = <String, List<OpponentReply>>{};
    for (final reply in replies.map(OpponentReply.fromJson)) {
      byPost.putIfAbsent(reply.postId, () => []).add(reply);
    }
    return [for (final row in rows) OpponentPost.fromJson(row, replies: byPost[row['id']] ?? const [])];
  }

  /// Posts that [team] needs an opponent from [start] to [end] (whole hours,
  /// Bhutan time) on [groundId]: [bookingId]'s game, or one by hand (a
  /// regular booking's day). [contact] and [phone] are who to call (from the
  /// booking unless given). Returns the search's ID.
  Future<String> post({
    required String groundId,
    required DateTime start,
    required DateTime end,
    required String team,
    String? note,
    String? bookingId,
    String? contact,
    String? phone,
  }) async {
    final id = await _db.rpc('post_opponent_wanted', params: {
      'ground': groundId,
      'start_time': start.toUtc().toIso8601String(),
      'end_time': end.toUtc().toIso8601String(),
      'team': team,
      'note': note,
      'booking': bookingId,
      'contact': contact,
      'phone': phone,
    });
    return id as String;
  }

  /// Posts a search a team asked for, or changes an open one.
  Future<void> publish(String postId, {required String team, String? note}) async {
    await _db.rpc('publish_opponent_post', params: {'post': postId, 'team': team, 'note': note});
  }

  /// [replyId]'s team plays: everyone is told. The team that booked, or the
  /// ground's manager.
  Future<void> choose(String postId, String replyId) async {
    await _db.rpc('choose_opponent', params: {'post': postId, 'reply': replyId});
  }

  /// A team that called is the opponent.
  Future<void> setOpponent(String postId, {required String team, String? contact, String? phone}) async {
    await _db.rpc('set_opponent', params: {'post': postId, 'team': team, 'contact': contact, 'phone': phone});
  }

  /// The opponent can't play after all: the search is open again. The team
  /// that booked, or the ground's manager.
  Future<void> reopen(String postId) async {
    await _db.rpc('reopen_opponent_post', params: {'post': postId});
  }

  /// Stops a search, or says no to one a team asked for; [reason] is shown to that team.
  Future<void> close(String postId, {String? reason}) async {
    await _db.rpc('close_opponent_post', params: {'post': postId, 'reason': reason});
  }
}

final opponentRepositoryProvider = Provider<OpponentRepository>((ref) => OpponentRepository(ref.watch(supabaseProvider)));
