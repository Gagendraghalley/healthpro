import '../../core/constants/app_constants.dart';
import '../../core/utils/geo_utils.dart';

/// A sports ground found on the web before its manager is on Kuzu Help
/// (supabase/updates.sql, section 23; scripts/ground_leads.ts), for admins
/// to call and invite to Register your ground. Only admins read or change
/// them. [kind] is a GroundLeadKind value, [status] a GroundLeadStatus one,
/// [confidence] a GroundLeadConfidence one (null: not said).
class GroundLead {
  final String id;
  final String name;
  final String kind;
  final List<String> sports; // Sport values
  final String dzongkhag;
  final String? town; // its area, e.g. Babesa
  final String? address;
  final String? phone; // +975…, the one it gives for bookings
  final List<String> links; // its Facebook page, website or map
  final bool? isIndoor; // null: not known
  final int? pricePerHourNu;
  final String? notes; // what the research found worth knowing
  final List<String> sources; // the pages it was found on
  final String? confidence;
  final String status;
  final String? adminNote; // how the calls went
  final String? venueId; // the ground it became, once it joined
  final DateTime? updatedAt;

  const GroundLead({
    required this.id,
    required this.name,
    this.kind = GroundLeadKind.business,
    this.sports = const [],
    required this.dzongkhag,
    this.town,
    this.address,
    this.phone,
    this.links = const [],
    this.isIndoor,
    this.pricePerHourNu,
    this.notes,
    this.sources = const [],
    this.confidence,
    this.status = GroundLeadStatus.fresh,
    this.adminNote,
    this.venueId,
    this.updatedAt,
  });

  static const columns = 'id, name, kind, sports, dzongkhag, town, address, phone, links, is_indoor, '
      'price_per_hour_nu, notes, sources, confidence, status, admin_note, venue_id, updated_at';

  factory GroundLead.fromJson(Map<String, dynamic> json) => GroundLead(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        kind: json['kind'] as String? ?? GroundLeadKind.business,
        sports: (json['sports'] as List?)?.cast<String>() ?? const [],
        dzongkhag: json['dzongkhag'] as String? ?? '',
        town: json['town'] as String?,
        address: json['address'] as String?,
        phone: json['phone'] as String?,
        links: (json['links'] as List?)?.cast<String>() ?? const [],
        isIndoor: json['is_indoor'] as bool?,
        pricePerHourNu: (json['price_per_hour_nu'] as num?)?.toInt(),
        notes: json['notes'] as String?,
        sources: (json['sources'] as List?)?.cast<String>() ?? const [],
        confidence: json['confidence'] as String?,
        status: json['status'] as String? ?? GroundLeadStatus.fresh,
        adminNote: json['admin_note'] as String?,
        venueId: json['venue_id'] as String?,
        updatedAt: json['updated_at'] == null ? null : DateTime.parse(json['updated_at'] as String),
      );

  /// What admins change: everything but where it was found, and its
  /// dzongkhag (which, with its name, tells it from the others).
  Map<String, dynamic> toUpdateJson() => {
        'name': name,
        'kind': kind,
        'sports': sports,
        'town': town,
        'address': address,
        'phone': phone,
        'is_indoor': isIndoor,
        'price_per_hour_nu': pricePerHourNu,
        'notes': notes,
        'status': status,
        'admin_note': adminNote,
      };

  /// Its area and dzongkhag: 'Babesa, Thimphu'.
  String get location => [town, dzongkhag].whereType<String>().where((s) => s.trim().isNotEmpty).toSet().join(', ');

  /// The research only half found it: an old page, or a passing mention.
  bool get isUnconfirmed => confidence == GroundLeadConfidence.low;

  /// Where it is, from a Google Maps link (or coordinates) among its links
  /// and the pages it was found on: the first in Bhutan; null without one.
  GeoPoint? get mapPlace => [...links, ...sources]
      .map(MapsLink.parse)
      .firstWhere((place) => place != null && place.isInBhutan, orElse: () => null);

  /// Its first OpenStreetMap page (Mapcarta's, as the research finds them),
  /// which says where it is once OpenStreetMap is asked (LocationService.osmPlace).
  String? get osmLink => [...links, ...sources].where((link) => MapsLink.osmElement(link) != null).firstOrNull;

  /// Still to win: not joined, declined or wrong.
  bool get isOpen => const [GroundLeadStatus.fresh, GroundLeadStatus.called, GroundLeadStatus.interested]
      .contains(status);

  /// Where the team is with it, and its note ([clearNote]: none any more).
  GroundLead copyWith({String? status, String? adminNote, bool clearNote = false}) => GroundLead(
        id: id,
        name: name,
        kind: kind,
        sports: sports,
        dzongkhag: dzongkhag,
        town: town,
        address: address,
        phone: phone,
        links: links,
        isIndoor: isIndoor,
        pricePerHourNu: pricePerHourNu,
        notes: notes,
        sources: sources,
        confidence: confidence,
        status: status ?? this.status,
        adminNote: clearNote ? null : adminNote ?? this.adminNote,
        venueId: venueId,
        updatedAt: updatedAt,
      );

  /// Its details as an admin put them right: every one as given, null
  /// included. Its status and note stay.
  GroundLead withDetails({
    required String name,
    required String kind,
    required List<String> sports,
    required String? town,
    required String? address,
    required String? phone,
    required bool? isIndoor,
    required int? pricePerHourNu,
    required String? notes,
  }) =>
      GroundLead(
        id: id,
        name: name,
        kind: kind,
        sports: sports,
        dzongkhag: dzongkhag,
        town: town,
        address: address,
        phone: phone,
        links: links,
        isIndoor: isIndoor,
        pricePerHourNu: pricePerHourNu,
        notes: notes,
        sources: sources,
        confidence: confidence,
        status: status,
        adminNote: adminNote,
        venueId: venueId,
        updatedAt: updatedAt,
      );
}
