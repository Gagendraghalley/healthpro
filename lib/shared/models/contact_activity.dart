import '../../core/constants/app_constants.dart';

/// Someone getting in touch through Kuzu Help (supabase/updates.sql, section
/// 24): a tap on Call or WhatsApp on a ground's or a worker's page, or a
/// ground booked in the app. Only admins read these (contact_activity).
/// [method] is a ContactMethod value; [userId] is null for a visitor who
/// wasn't logged in ([visitorId]), or an account since deleted.
class ContactActivity {
  final String id;
  final String method;
  final String? venueId; // a ground's page, or its booking
  final String? workerId; // a worker's page
  final String placeName; // the ground's or the worker's name
  final String? userId;
  final String? visitorId; // the random ID a visitor's browser or phone keeps
  final String? userName;
  final String? userPhone; // +975…: their profile's, or as given when booking
  final String? userEmail;
  final String? dzongkhag; // where they were, roughly
  final String? town;
  final String? bookingStatus; // a BookingStatus value, for a booking
  final DateTime createdAt;

  const ContactActivity({
    required this.id,
    required this.method,
    this.venueId,
    this.workerId,
    this.placeName = '',
    this.userId,
    this.visitorId,
    this.userName,
    this.userPhone,
    this.userEmail,
    this.dzongkhag,
    this.town,
    this.bookingStatus,
    required this.createdAt,
  });

  factory ContactActivity.fromJson(Map<String, dynamic> json) => ContactActivity(
        id: json['id'] as String,
        method: json['method'] as String? ?? ContactMethod.call,
        venueId: json['venue_id'] as String?,
        workerId: json['worker_id'] as String?,
        placeName: json['place_name'] as String? ?? '',
        userId: json['user_id'] as String?,
        visitorId: json['visitor_id'] as String?,
        userName: json['user_name'] as String?,
        userPhone: json['user_phone'] as String?,
        userEmail: json['user_email'] as String?,
        dzongkhag: json['dzongkhag'] as String?,
        town: json['town'] as String?,
        bookingStatus: json['booking_status'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  /// A ground's (its page or a booking), not a worker's.
  bool get isGround => venueId != null;

  /// Someone who wasn't logged in.
  bool get isVisitor => userId == null && visitorId != null;

  /// Who it was, to count each person once: their account, or their
  /// browser or phone; null for an account since deleted.
  String? get person => userId ?? visitorId;

  /// 'Babesa, Thimphu', or '' when not known.
  String get area => [town, dzongkhag].whereType<String>().where((s) => s.trim().isNotEmpty).toSet().join(', ');
}

/// How many got in touch with a ground through Kuzu Help over some time
/// (venue_contact_summary, supabase/updates.sql section 24), and from which
/// dzongkhags. Never who: that's for admins.
class ContactSummary {
  final int calls;
  final int whatsapps;
  final int bookings;
  final Map<String, int> byDzongkhag; // most first; those not known left out

  const ContactSummary({this.calls = 0, this.whatsapps = 0, this.bookings = 0, this.byDzongkhag = const {}});

  /// venue_contact_summary's rows, one for each dzongkhag.
  factory ContactSummary.fromRows(Iterable<Map<String, dynamic>> rows) {
    int count(Map<String, dynamic> row, String key) => (row[key] as num?)?.toInt() ?? 0;
    final areas = <String, int>{};
    var calls = 0, whatsapps = 0, bookings = 0;
    for (final row in rows) {
      final (c, w, b) = (count(row, 'calls'), count(row, 'whatsapps'), count(row, 'bookings'));
      calls += c;
      whatsapps += w;
      bookings += b;
      if (row['dzongkhag'] case final String dzongkhag when dzongkhag.isNotEmpty) {
        areas[dzongkhag] = (areas[dzongkhag] ?? 0) + c + w + b;
      }
    }
    final sorted = areas.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return ContactSummary(
      calls: calls,
      whatsapps: whatsapps,
      bookings: bookings,
      byDzongkhag: {for (final e in sorted) e.key: e.value},
    );
  }

  int get total => calls + whatsapps + bookings;
}
