import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/storage_paths.dart';
import '../../../shared/models/ground.dart';
import '../../../shared/models/venue.dart';
import '../../../shared/models/venue_application.dart';

/// What approving a ground did (the review-venue-application Edge Function).
/// [password]: the new account's temporary one, which they replace when they
/// first log in (null: their email had an account, and they log in as
/// before). [emailError]: why their login couldn't be emailed (null: it was).
typedef GroundApproval = ({String venueId, String email, String? password, String? emailError});

/// Talks to Supabase about grounds sent for approval (supabase/updates.sql,
/// section 22): anyone sends one, with no account; admins approve it (their
/// account is made, the ground registered, and their login emailed) or send
/// it back, through the review-venue-application Edge Function.
class VenueApplicationRepository {
  final SupabaseClient _db;
  VenueApplicationRepository(this._db);

  static const _linkSeconds = 10 * 60;

  // Anyone, logged in or not

  /// Uploads [photos] (the first is the cover), then sends the ground for
  /// approval (submit_venue_application): what Register a ground takes, and
  /// who will run it. Postgres error 23505: one sent with this email is
  /// waiting already; KH429: too many were sent lately.
  Future<void> submit({
    required VenueDraft venue,
    required GroundDraft ground,
    required String managerName,
    required String managerEmail,
    required String managerPhone,
    required List<Uint8List> photos,
  }) async {
    final folder = _newFolder();
    final bucket = _db.storage.from(Buckets.venueApplications);
    final paths = <String>[];
    for (final (i, photo) in photos.indexed) {
      final path = StoragePaths.venueApplicationPhoto(folder, i);
      await bucket.uploadBinary(path, photo, fileOptions: const FileOptions(contentType: 'image/jpeg'));
      paths.add(path);
    }
    await _db.rpc('submit_venue_application', params: {
      'details': {...venue.toJson(), 'venue_type': VenueType.sportsGround, 'ground': ground.toJson()},
      'manager_name': managerName,
      'manager_email': managerEmail,
      'manager_phone': managerPhone,
      'photo_paths': paths,
    });
  }

  /// A random ID for one application's photos, shaped as the upload rule expects.
  static String _newFolder() {
    final random = Random.secure();
    final hex = List.generate(32, (_) => random.nextInt(16).toRadixString(16)).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  // Admins

  /// Those waiting for an answer, the longest waiting first, then the ones
  /// answered lately; each with a link to its cover photo.
  Future<List<VenueApplication>> getAll() async {
    final rows = await _db
        .from('venue_applications')
        .select(VenueApplication.columns)
        .order('created_at', ascending: false)
        .limit(100);
    final all = await Future.wait([
      for (final row in rows)
        _withPhotos(row, (row['photo_paths'] as List?)?.cast<String>().take(1).toList() ?? const []),
    ]);
    return [...all.where((a) => a.isPending).toList().reversed, ...all.where((a) => !a.isPending)];
  }

  /// One application, with links to all its photos.
  Future<VenueApplication?> getOne(String id) async {
    final row = await _db.from('venue_applications').select(VenueApplication.columns).eq('id', id).maybeSingle();
    return row == null ? null : _withPhotos(row, (row['photo_paths'] as List?)?.cast<String>() ?? const []);
  }

  Future<VenueApplication> _withPhotos(Map<String, dynamic> row, List<String> paths) async {
    final bucket = _db.storage.from(Buckets.venueApplications);
    final urls = await Future.wait([for (final path in paths) bucket.createSignedUrl(path, _linkSeconds)]);
    return VenueApplication.fromJson(row, photoUrls: urls);
  }

  /// Their account is made (or the one their email has is used), the ground
  /// registered with them as its manager, and their login emailed. Throws
  /// FunctionException: its details' 'message' says why, for the admin (409:
  /// answered already, or the email's account can't run a ground).
  Future<GroundApproval> approve(String id) async {
    final data = await _review(id, 'approve');
    return (
      venueId: data['venue_id'] as String,
      email: data['email'] as String? ?? '',
      password: data['password'] as String?,
      emailError: data['email_error'] as String?,
    );
  }

  /// Sent back with [note], which is emailed to them. Returns why the email
  /// couldn't be sent, or null.
  Future<String?> reject(String id, String note) async {
    final data = await _review(id, 'reject', note: note);
    return data['email_error'] as String?;
  }

  Future<Map<String, dynamic>> _review(String id, String action, {String? note}) async {
    final response = await _db.functions.invoke('review-venue-application', body: {
      'application_id': id,
      'action': action,
      if (note != null) 'note': note,
    });
    return response.data as Map<String, dynamic>;
  }
}

final venueApplicationRepositoryProvider =
    Provider<VenueApplicationRepository>((ref) => VenueApplicationRepository(ref.watch(supabaseProvider)));
