import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../shared/models/contact_activity.dart';
import '../../../web/web_referrer.dart';

/// Where someone getting in touch is, roughly (supabase/updates.sql, section
/// 24): their dzongkhag, and their area in it when known.
typedef ContactArea = ({String? dzongkhag, String? town});

/// The only place that talks to Supabase about people getting in touch with
/// grounds through Kuzu Help, and the records of it (supabase/updates.sql,
/// section 24); and about the website's visits (section 29).
class ContactRepository {
  final SupabaseClient _db;
  ContactRepository(this._db);

  static const _visitorKey = 'contact_visitor_id';

  /// Someone tapped Call or WhatsApp (a ContactMethod value) on a ground's
  /// page, logged in or not, here (ContactSource.current).
  Future<void> recordVenueContact(String venueId, String method, {ContactArea? area}) async {
    await _db.rpc('record_venue_contact', params: {
      'venue': venueId,
      'method': method,
      'visitor': await _visitorId(),
      'dzongkhag': area?.dzongkhag,
      'town': area?.town,
      'source': ContactSource.current,
    });
  }

  /// The website, as it opens: one visit, with the page opened and the
  /// website they came from (WebReferrer). The database counts the same
  /// browser again within 30 minutes once, and admins' visits not at all.
  Future<void> recordSiteVisit() async {
    final page = Uri.base;
    await _db.rpc('record_site_visit', params: {
      'visitor': await _browserId(),
      // Pages are in the address's #/... part (the app's routes).
      'path': page.fragment.startsWith('/') ? page.fragment : page.path,
      'referrer': WebReferrer.host(),
    });
  }

  /// Admins: the website's visits since [since] (ever, when null).
  Future<SiteVisitSummary> getSiteVisits({DateTime? since}) async {
    final summary = await _db.rpc('site_visit_summary', params: {'since': since?.toUtc().toIso8601String()});
    return SiteVisitSummary.fromJson((summary as Map?)?.cast<String, dynamic>() ?? const {});
  }

  /// A random ID this browser or phone keeps for a visitor who isn't logged
  /// in, so their same tap again within the hour counts once. Null once
  /// they're logged in.
  Future<String?> _visitorId() async => _db.auth.currentUser != null ? null : _browserId();

  /// The random ID this browser or phone keeps, made the first time.
  Future<String> _browserId() async {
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
