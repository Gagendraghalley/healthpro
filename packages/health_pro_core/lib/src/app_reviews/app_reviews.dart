import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_repository.dart';
import '../supabase/supabase_provider.dart';
import '../utils/every_row.dart';

/// Health Pro reviews: members' reviews of Health Pro itself (app_reviews),
/// not of a place or a trainer. A member writes one from My dashboard; the
/// team shows or hides each (Admin -> Health Pro reviews); the Welcome page
/// quotes those shown. See supabase/migrations/20261202000001.

/// Where a review stands: waiting for the team (new or changed), shown on
/// the Welcome page, or hidden by the team.
enum AppReviewStatus {
  waiting,
  shown,
  hidden;

  static AppReviewStatus of(String? key) => values.firstWhere((s) => s.name == key, orElse: () => waiting);
}

/// A member's review of Health Pro. [shortName] is how the Welcome page
/// names them ('Dechen W.'); [writer] and [email] reach the team only.
class AppReview {
  final String id;
  final String shortName;
  final int rating;
  final String comment;
  final AppReviewStatus status;
  final DateTime createdAt;
  final String? writer;
  final String? email;

  const AppReview({
    required this.id,
    required this.shortName,
    required this.rating,
    required this.comment,
    required this.status,
    required this.createdAt,
    this.writer,
    this.email,
  });

  factory AppReview.fromJson(Map<String, dynamic> json) {
    final profile = json['profiles'] as Map<String, dynamic>?;
    return AppReview(
      id: json['id'] as String,
      shortName: (json['short_name'] as String?)?.trim().isNotEmpty == true ? json['short_name'] as String : 'Member',
      rating: (json['rating'] as num).toInt(),
      comment: json['comment'] as String? ?? '',
      status: AppReviewStatus.of(json['status'] as String?),
      createdAt: DateTime.parse(json['created_at'] as String),
      writer: (profile?['full_name'] as String?)?.trim(),
      email: profile?['email'] as String?,
    );
  }

  /// For the round mark beside a quote: 'DW' for 'Dechen W.'.
  String get initials {
    final words = shortName.replaceAll('.', ' ').trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final letters = words.take(2).map((w) => String.fromCharCode(w.runes.first).toUpperCase()).join();
    return letters.isEmpty ? 'M' : letters;
  }
}

class AppReviewRepository {
  final SupabaseClient _client;

  const AppReviewRepository(this._client);

  /// The reviews the team shows, newest first: anyone may read them.
  Future<List<AppReview>> shown({int max = 10}) async {
    final rows = await _client.rpc('shown_app_reviews', params: {'max_count': max}) as List;
    return [for (final r in rows) AppReview.fromJson({...Map<String, dynamic>.from(r as Map), 'status': 'shown'})];
  }

  /// Whether the signed-in person may review Health Pro: a member, with a
  /// package at a place now or before.
  Future<bool> canReview() async => (await _client.rpc('can_review_app')) == true;

  /// The signed-in person's own review, or null.
  Future<AppReview?> mine(String userId) async {
    final row = await _client.from('app_reviews').select().eq('user_id', userId).maybeSingle();
    return row == null ? null : AppReview.fromJson(row);
  }

  /// Saves theirs, new or changed (1 to 5 stars, 10 to 500 characters): it
  /// waits for the team again either way.
  Future<void> save(int rating, String comment) =>
      _client.rpc('save_app_review', params: {'stars': rating, 'words': comment});

  /// Takes theirs down.
  Future<void> deleteMine() => _client.rpc('delete_my_app_review');

  /// Every review, with who wrote it, newest first ('reviews.manage').
  Future<List<AppReview>> all() async {
    final rows = await everyRow((from, to) => _client
        .from('app_reviews')
        .select('*, profiles(full_name, email)')
        .order('created_at', ascending: false)
        .order('id')
        .range(from, to), most: maxListRows);
    return rows.map(AppReview.fromJson).toList();
  }

  /// Shows [id] on the Welcome page, or hides it ('reviews.manage').
  Future<void> setStatus(String id, AppReviewStatus status) =>
      _client.rpc('set_app_review_status', params: {'review': id, 'new_status': status.name});
}

final appReviewRepositoryProvider = Provider<AppReviewRepository>((ref) => AppReviewRepository(ref.watch(supabaseProvider)));

/// The reviews the Welcome page quotes.
final shownAppReviewsProvider = FutureProvider<List<AppReview>>((ref) => ref.watch(appReviewRepositoryProvider).shown());

/// Whether the signed-in person may review Health Pro.
final canReviewAppProvider = FutureProvider<bool>((ref) async {
  if (ref.watch(currentUserIdProvider) == null) return false;
  return ref.watch(appReviewRepositoryProvider).canReview();
});

/// The signed-in person's own review, or null.
final myAppReviewProvider = FutureProvider<AppReview?>((ref) async {
  final id = ref.watch(currentUserIdProvider);
  if (id == null) return null;
  return ref.watch(appReviewRepositoryProvider).mine(id);
});

/// Admin -> Health Pro reviews: every review.
final allAppReviewsProvider = FutureProvider<List<AppReview>>((ref) => ref.watch(appReviewRepositoryProvider).all());
