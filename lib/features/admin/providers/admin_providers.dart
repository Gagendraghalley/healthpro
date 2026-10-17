import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../shared/models/ground_lead.dart';
import '../../../shared/models/profile.dart';
import '../../../shared/models/report.dart';
import '../../../shared/models/worker_listing.dart';
import '../../profile/providers/profile_providers.dart';
import '../data/admin_repository.dart';

// Riverpod providers: who is an admin, workers awaiting approval, their
// documents, the Users list, Reports and grounds to invite.
// Screens watch these; these call the repositories in ../data/.

final isAdminProvider = Provider.autoDispose<bool>(
    (ref) => ref.watch(myProfileProvider).valueOrNull?.role == UserRole.admin);

/// Settings -> 'Workers awaiting approval'.
final pendingWorkersProvider = FutureProvider.autoDispose<List<WorkerListing>>(
    (ref) => ref.watch(adminRepositoryProvider).getPendingWorkers());

/// C3 'Admin check': the worker's CID and certificate.
final workerDocumentsProvider = FutureProvider.autoDispose.family<WorkerDocuments?, String>(
    (ref, workerId) => ref.watch(adminRepositoryProvider).getDocuments(workerId));

/// Settings -> Users: what's typed in the search box.
final userSearchProvider = StateProvider.autoDispose<String>((ref) => '');

/// Settings -> Users: the role shown, or everyone (null).
final userRoleFilterProvider = StateProvider.autoDispose<String?>((ref) => null);

final usersProvider = FutureProvider.autoDispose<List<Profile>>((ref) => ref
    .watch(adminRepositoryProvider)
    .getUsers(search: ref.watch(userSearchProvider), role: ref.watch(userRoleFilterProvider)));

/// Settings -> Reports: which ReportStatus is shown. Open ones first.
final reportStatusFilterProvider = StateProvider.autoDispose<String>((ref) => ReportStatus.open);

final reportsProvider = FutureProvider.autoDispose<List<Report>>((ref) =>
    ref.watch(adminRepositoryProvider).getReports(status: ref.watch(reportStatusFilterProvider)));

/// Sports grounds -> Grounds to invite: every ground found, for the list to pick from.
final groundLeadsProvider =
    FutureProvider.autoDispose<List<GroundLead>>((ref) => ref.watch(adminRepositoryProvider).getGroundLeads());

/// One of them, to call and note how it went, or put its details right.
final groundLeadProvider = FutureProvider.autoDispose.family<GroundLead?, String>(
    (ref, id) => ref.watch(adminRepositoryProvider).getGroundLead(id));

/// Grounds to invite: the GroundLeadStatus shown, or every one (null). Those
/// not called yet first.
final groundLeadStatusFilterProvider = StateProvider.autoDispose<String?>((ref) => GroundLeadStatus.fresh);

/// Grounds to invite: only businesses (the ones to invite), or every kind.
final groundLeadBusinessesOnlyProvider = StateProvider.autoDispose<bool>((ref) => true);

/// Grounds to invite: what's typed in the search box.
final groundLeadSearchProvider = StateProvider.autoDispose<String>((ref) => '');
