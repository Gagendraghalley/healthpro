import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../shared/models/contact_activity.dart';

/// Where someone getting in touch is, roughly (supabase/updates.sql, section
/// 24): their dzongkhag, and their area in it when known.
typedef ContactArea = ({String? dzongkhag, String? town});

/// The only place in this feature that talks to Supabase about people
/// getting in touch through Kuzu Help: with workers (supabase/updates.sql,
/// sections 5g and 7) and grounds, and the records of it (section 24).
class ContactRepository {
  final SupabaseClient _db;
  ContactRepository(this._db);

  static const _visitorKey = 'contact_visitor_id';

  /// C3: the customer tapped Call or WhatsApp (a ContactMethod value). The
  /// worker is told someone is getting in touch, at most once a day.
  Future<void> recordContact(String workerId, String method, {ContactArea? area}) async {
    await _db.rpc('record_contact', params: {
      'worker_id': workerId,
      'method': method,
      'dzongkhag': area?.dzongkhag,
      'town': area?.town,
    });
  }

  /// Someone tapped Call or WhatsApp (a ContactMethod value) on a ground's
  /// page, logged in or not.
  Future<void> recordVenueContact(String venueId, String method, {ContactArea? area}) async {
    await _db.rpc('record_venue_contact', params: {
      'venue': venueId,
      'method': method,
      'visitor': await _visitorId(),
      'dzongkhag': area?.dzongkhag,
      'town': area?.town,
    });
  }

  /// A random ID this browser or phone keeps for a visitor who isn't logged
  /// in, so their same tap again within the hour counts once. Null once
  /// they're logged in.
  Future<String?> _visitorId() async {
    if (_db.auth.currentUser != null) return null;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_visitorKey) case final kept?) return kept;
    final id = _newUuid();
    await prefs.setString(_visitorKey, id);
    return id;
  }

  /// A random UUID (version 4), as the database keeps it.
  static String _newUuid() {
    final random = Random.secure();
    final b = List.generate(16, (_) => random.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final hex = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  /// C4: customers can only review workers they have called, messaged or
  /// sent a job request.
  Future<bool> hasContacted(String workerId) async {
    final row = await _db
        .from('worker_contacts')
        .select('worker_id')
        .eq('worker_id', workerId)
        .eq('customer_id', _db.auth.currentUser!.id)
        .maybeSingle();
    return row != null;
  }

  /// A ground's manager (or an admin): how many got in touch with [venueId]
  /// from [firstDay] to [lastDay] (Bhutan days), and from where.
  Future<ContactSummary> getVenueSummary(String venueId, DateTime firstDay, DateTime lastDay) async {
    final rows = await _db.rpc('venue_contact_summary', params: {
      'venue': venueId,
      'first_day': BhutanTime.isoDate(firstDay),
      'last_day': BhutanTime.isoDate(lastDay),
    }) as List;
    return ContactSummary.fromRows(rows.cast<Map<String, dynamic>>());
  }

  /// Admins (Settings -> Contacts and bookings): everyone who got in touch,
  /// since [since] (ever, when null), newest first; at most [limit].
  Future<List<ContactActivity>> getActivity({DateTime? since, int limit = 500}) async {
    var query = _db.from('contact_activity').select();
    if (since != null) query = query.gte('created_at', since.toUtc().toIso8601String());
    final rows = await query.order('created_at', ascending: false).limit(limit);
    return rows.map(ContactActivity.fromJson).toList();
  }
}

final contactRepositoryProvider = Provider<ContactRepository>((ref) => ContactRepository(ref.watch(supabaseProvider)));
