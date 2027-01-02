import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../supabase/supabase_provider.dart';

/// The services organisations offer (20261213000002_service_catalogue.sql):
/// groups (Fitness & Gyms...) of services (Personal Training...), kept by
/// the Health Pro team in Admin -> Master data -> Services offered. A branch
/// ticks the ones it offers; it never types its own.

final serviceCatalogueRepositoryProvider =
    Provider<ServiceCatalogueRepository>((ref) => ServiceCatalogueRepository(ref.watch(supabaseProvider)));

/// Every group with its services, in order. Turned-off ones only for whoever
/// keeps the lists.
final serviceCatalogueProvider =
    FutureProvider<List<ServiceCategory>>((ref) => ref.watch(serviceCatalogueRepositoryProvider).categories());

/// The services one branch offers (their ids).
final venueServicesProvider = FutureProvider.family<Set<String>, String>(
  (ref, venueId) => ref.watch(serviceCatalogueRepositoryProvider).venueServices(venueId),
);

/// Every branch's services and where it is, for the team.
final servicesOfferedProvider =
    FutureProvider.autoDispose<List<ServiceOffered>>((ref) => ref.watch(serviceCatalogueRepositoryProvider).offered());

/// A group of services, e.g. Fitness & Gyms.
class ServiceCategory {
  final String id;
  final String name;
  final String? description;
  final int sortOrder;
  final bool isActive;
  final List<ServiceOffering> offerings;

  const ServiceCategory({
    required this.id,
    required this.name,
    this.description,
    this.sortOrder = 100,
    this.isActive = true,
    this.offerings = const [],
  });

  /// Its services that are on, in order.
  List<ServiceOffering> get activeOfferings => [for (final o in offerings) if (o.isActive) o];

  /// A service_categories row, with `offerings:service_offerings(*)`.
  factory ServiceCategory.fromJson(Map<String, dynamic> json) => ServiceCategory(
        id: json['id'] as String,
        name: json['name'] as String,
        description: json['description'] as String?,
        sortOrder: (json['sort_order'] as num?)?.toInt() ?? 100,
        isActive: json['is_active'] as bool? ?? true,
        offerings: [
          for (final o in (json['offerings'] as List? ?? const [])) ServiceOffering.fromJson(o as Map<String, dynamic>),
        ]..sort(ServiceOffering.compare),
      );
}

/// One service in a group, e.g. Personal Training: 1-on-1 fitness coaching.
class ServiceOffering {
  final String id;
  final String categoryId;
  final String name;

  /// What it covers.
  final String? description;
  final int sortOrder;
  final bool isActive;

  const ServiceOffering({
    required this.id,
    required this.categoryId,
    required this.name,
    this.description,
    this.sortOrder = 100,
    this.isActive = true,
  });

  static int compare(ServiceOffering a, ServiceOffering b) =>
      a.sortOrder != b.sortOrder ? a.sortOrder.compareTo(b.sortOrder) : a.name.toLowerCase().compareTo(b.name.toLowerCase());

  factory ServiceOffering.fromJson(Map<String, dynamic> json) => ServiceOffering(
        id: json['id'] as String,
        categoryId: json['category_id'] as String,
        name: json['name'] as String,
        description: json['description'] as String?,
        sortOrder: (json['sort_order'] as num?)?.toInt() ?? 100,
        isActive: json['is_active'] as bool? ?? true,
      );
}

/// One branch offering one service, and where the branch is (service_providers()).
class ServiceOffered {
  final String offeringId;
  final String categoryId;
  final String venueId;
  final String venueName;
  final String? organisationName;
  final String dzongkhag;
  final String? town;
  final bool isVerified;

  const ServiceOffered({
    required this.offeringId,
    required this.categoryId,
    required this.venueId,
    required this.venueName,
    required this.dzongkhag,
    this.organisationName,
    this.town,
    this.isVerified = true,
  });

  /// 'Changzamtog, Thimphu'.
  String get place => [if (town != null && town!.trim().isNotEmpty) town!.trim(), dzongkhag].join(', ');

  factory ServiceOffered.fromJson(Map<String, dynamic> json) => ServiceOffered(
        offeringId: json['offering_id'] as String,
        categoryId: json['category_id'] as String,
        venueId: json['venue_id'] as String,
        venueName: json['venue_name'] as String,
        organisationName: json['organisation_name'] as String?,
        dzongkhag: json['dzongkhag'] as String? ?? '',
        town: json['town'] as String?,
        isVerified: json['verification_status'] == 'verified',
      );
}

class ServiceCatalogueRepository {
  ServiceCatalogueRepository(this._client);
  final SupabaseClient _client;

  Future<List<ServiceCategory>> categories() async {
    final rows = await _client
        .from('service_categories')
        .select('*, offerings:service_offerings(*)')
        .order('sort_order', ascending: true)
        .order('name', ascending: true);
    return rows.map(ServiceCategory.fromJson).toList();
  }

  Future<Set<String>> venueServices(String venueId) async {
    final rows = await _client.from('venue_services').select('offering_id').eq('venue_id', venueId);
    return {for (final r in rows) r['offering_id'] as String};
  }

  /// [venueId]'s services in [categoryId] become [offeringIds]; the others
  /// in that group are unticked.
  Future<void> setVenueServices(String venueId, String categoryId, Iterable<String> offeringIds) => _client.rpc(
        'set_venue_services',
        params: {'venue_id': venueId, 'category_id': categoryId, 'offering_ids': offeringIds.toList()},
      );

  Future<List<ServiceOffered>> offered() async {
    final rows = await _client.rpc('service_providers') as List;
    return [for (final r in rows) ServiceOffered.fromJson(r as Map<String, dynamic>)];
  }

  /// Adds a group ([id] null) or changes one.
  Future<void> saveCategory(String? id,
          {required String name, String? description, required int sortOrder, required bool active}) =>
      _client.rpc('save_service_category', params: {
        'category_id': id,
        'details': {'name': name, 'description': description, 'sort_order': '$sortOrder', 'active': active},
      });

  /// Adds a service ([id] null) or changes one.
  Future<void> saveOffering(String? id,
          {required String categoryId,
          required String name,
          String? description,
          required int sortOrder,
          required bool active}) =>
      _client.rpc('save_service_offering', params: {
        'offering_id': id,
        'details': {
          'category_id': categoryId,
          'name': name,
          'description': description,
          'sort_order': '$sortOrder',
          'active': active,
        },
      });

  Future<void> deleteCategory(String id) => _client.rpc('delete_service_category', params: {'category_id': id});

  Future<void> deleteOffering(String id) => _client.rpc('delete_service_offering', params: {'offering_id': id});
}
