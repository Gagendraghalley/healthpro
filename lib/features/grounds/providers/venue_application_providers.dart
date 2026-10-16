import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/models/venue_application.dart';
import '../data/venue_application_repository.dart';

// Riverpod providers: grounds sent for approval (Register your ground), for
// admins. Screens watch these; these call the repository in ../data/.

/// Every ground sent for approval, those waiting first.
final venueApplicationsProvider = FutureProvider.autoDispose<List<VenueApplication>>(
    (ref) => ref.watch(venueApplicationRepositoryProvider).getAll());

/// One application, to answer it.
final venueApplicationProvider = FutureProvider.autoDispose.family<VenueApplication?, String>(
    (ref, id) => ref.watch(venueApplicationRepositoryProvider).getOne(id));
