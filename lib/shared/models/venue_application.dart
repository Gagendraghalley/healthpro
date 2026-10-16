import '../../core/constants/app_constants.dart';
import 'ground.dart';
import 'venue.dart';

/// A ground sent for approval from Register your ground (supabase/updates.sql,
/// section 22), by someone with no account yet: its details as an admin
/// registers a ground, photos of it, and who will run it. Only admins read
/// them. [status] is a VerificationStatus value, as for workers: pending,
/// approved or rejected (sent back).
class VenueApplication {
  final String id;
  final String status;
  final VenueDraft venue;
  final GroundDraft ground;
  final String managerName;
  final String managerEmail; // their login is emailed here once it's approved
  final String managerPhone; // +975XXXXXXXX
  final List<String> photoPaths; // in the private venue-applications bucket; the first is the cover
  final List<String> photoUrls; // links to them that work for a while (the repository makes them)
  final String? adminNote; // why it was sent back
  final String? venueId; // the ground made from it, once approved
  final DateTime createdAt;

  const VenueApplication({
    required this.id,
    required this.status,
    required this.venue,
    required this.ground,
    required this.managerName,
    required this.managerEmail,
    required this.managerPhone,
    required this.photoPaths,
    this.photoUrls = const [],
    this.adminNote,
    this.venueId,
    required this.createdAt,
  });

  static const columns =
      'id, status, details, manager_name, manager_email, manager_phone, photo_paths, admin_note, venue_id, created_at';

  factory VenueApplication.fromJson(Map<String, dynamic> json, {List<String> photoUrls = const []}) {
    final details = json['details'] as Map<String, dynamic>? ?? const {};
    return VenueApplication(
      id: json['id'] as String,
      status: json['status'] as String? ?? VerificationStatus.pending,
      venue: VenueDraft.fromJson(details),
      ground: GroundDraft.fromJson(details['ground'] as Map<String, dynamic>? ?? const {}),
      managerName: json['manager_name'] as String? ?? '',
      managerEmail: json['manager_email'] as String? ?? '',
      managerPhone: json['manager_phone'] as String? ?? '',
      photoPaths: (json['photo_paths'] as List?)?.cast<String>() ?? const [],
      photoUrls: photoUrls,
      adminNote: json['admin_note'] as String?,
      venueId: json['venue_id'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  bool get isPending => status == VerificationStatus.pending;
  bool get isApproved => status == VerificationStatus.approved;
  bool get isRejected => status == VerificationStatus.rejected;
}
