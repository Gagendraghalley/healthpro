import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../access/access.dart';
import '../access/access_repository.dart';
import '../supabase/supabase_provider.dart';
import '../venues/venue_type.dart';
import 'app_module_row.dart';
import 'health_pro_module.dart';

/// Every module the app is built with, in main.dart's order. main.dart
/// overrides this:
///   registeredModulesProvider.overrideWithValue([GymModule()])
final registeredModulesProvider = Provider<List<HealthProModule>>((ref) => const []);

final moduleRepositoryProvider = Provider<ModuleRepository>((ref) => ModuleRepository(ref.watch(supabaseProvider)));

/// app_modules, which everyone can read.
final appModulesProvider = FutureProvider<List<AppModuleRow>>((ref) => ref.watch(moduleRepositoryProvider).list());

/// The modules to show, in app_modules' order: those turned on, and, for
/// whoever turns modules on and off, those turned off too (so they can try
/// one before it goes live). A module with no app_modules row stays hidden.
final enabledModulesProvider = FutureProvider<List<HealthProModule>>((ref) async {
  final rows = await ref.watch(appModulesProvider.future);
  final access = await ref.watch(myAccessProvider.future);
  return visibleModules(ref.watch(registeredModulesProvider), rows, isAdmin: access.can(PlatformPermission.modules));
});

/// Where someone who wants to work as a trainer starts (an enabled module's
/// trainerSignUpRoute); null when no service has trainers.
final trainerSignUpRouteProvider = Provider<String?>((ref) {
  final modules = ref.watch(enabledModulesProvider).valueOrNull ?? const [];
  return modules.map((m) => m.trainerSignUpRoute).nonNulls.firstOrNull;
});

/// The module that runs venues of [type] (the Service types master
/// says which), among the enabled ones.
final moduleForVenueTypeProvider = Provider.family<HealthProModule?, String>((ref, type) {
  final modules = ref.watch(enabledModulesProvider).valueOrNull ?? const [];
  final moduleKey = venueTypeOf(ref.watch(venueTypesProvider).valueOrNull ?? const [], type)?.moduleKey;
  for (final m in modules) {
    if (m.key == moduleKey || m.servesVenueType(type)) return m;
  }
  return null;
});

/// [registered] modules that [rows] turn on (or every one with a row, for
/// admins), sorted by sort_order.
List<HealthProModule> visibleModules(List<HealthProModule> registered, List<AppModuleRow> rows,
    {required bool isAdmin}) {
  final byKey = {for (final r in rows) r.key: r};
  final visible = registered.where((m) {
    final row = byKey[m.key];
    return row != null && (row.isEnabled || isAdmin);
  }).toList();
  visible.sort((a, b) => byKey[a.key]!.sortOrder.compareTo(byKey[b.key]!.sortOrder));
  return visible;
}

class ModuleRepository {
  ModuleRepository(this._client);
  final SupabaseClient _client;

  Future<List<AppModuleRow>> list() async {
    final rows = await _client.from('app_modules').select().order('sort_order', ascending: true);
    return rows.map(AppModuleRow.fromJson).toList();
  }
}
