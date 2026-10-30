import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../shared/models/contact_activity.dart';
import '../../../shared/models/ground_lead.dart';
import '../../../shared/models/profile.dart';
import '../../grounds/data/contact_repository.dart';
import '../../profile/providers/profile_providers.dart';
import '../data/admin_repository.dart';

// Riverpod providers: who is an admin, the Users list, grounds to invite,
// contacts and bookings, and the website's visits.
// Screens watch these; these call the repositories in ../data/.

final isAdminProvider = Provider.autoDispose<bool>(
    (ref) => ref.watch(myProfileProvider).valueOrNull?.role == UserRole.admin);

/// Settings -> Users: what's typed in the search box.
final userSearchProvider = StateProvider.autoDispose<String>((ref) => '');

/// Settings -> Users: the role shown, or everyone (null).
final userRoleFilterProvider = StateProvider.autoDispose<String?>((ref) => null);

final usersProvider = FutureProvider.autoDispose<List<Profile>>((ref) => ref
    .watch(adminRepositoryProvider)
    .getUsers(search: ref.watch(userSearchProvider), role: ref.watch(userRoleFilterProvider)));

/// Sports grounds -> Grounds to invite: every ground found, for the list to pick from.
final groundLeadsProvider =
    FutureProvider.autoDispose<List<GroundLead>>((ref) => ref.watch(adminRepositoryProvider).getGroundLeads());

/// One of them, to call and note how it went, or put its details right.
final groundLeadProvider = FutureProvider.autoDispose.family<GroundLead?, String>(
    (ref, id) => ref.watch(adminRepositoryProvider).getGroundLead(id));

/// Grounds to invite: the GroundLeadStatus shown, or every one (null). Those
/// not called yet first.
final groundLeadStatusFilterProvider = StateProvider.autoDispose<String?>((ref) => GroundLeadStatus.fresh);

/// Grounds to invite: one dzongkhag's, or every dzongkhag's (null).
final groundLeadDzongkhagProvider = StateProvider.autoDispose<String?>((ref) => null);

/// Grounds to invite: only businesses (the ones to invite), or every kind.
final groundLeadBusinessesOnlyProvider = StateProvider.autoDispose<bool>((ref) => true);

/// Grounds to invite: what's typed in the search box.
final groundLeadSearchProvider = StateProvider.autoDispose<String>((ref) => '');

/// Settings -> Contacts and bookings: how many days back; null: all time.
final contactActivityDaysProvider = StateProvider.autoDispose<int?>((ref) => 30);

/// Everyone who got in touch through Kuzu Help in that time, newest first.
final contactActivityProvider = FutureProvider.autoDispose<List<ContactActivity>>((ref) {
  final days = ref.watch(contactActivityDaysProvider);
  return ref
      .watch(contactRepositoryProvider)
      .getActivity(since: days == null ? null : DateTime.now().subtract(Duration(days: days)));
});

/// The website's visits in that time.
final siteVisitsProvider = FutureProvider.autoDispose<SiteVisitSummary>((ref) {
  final days = ref.watch(contactActivityDaysProvider);
  return ref
      .watch(contactRepositoryProvider)
      .getSiteVisits(since: days == null ? null : DateTime.now().subtract(Duration(days: days)));
});
