import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import 'data/sales_models.dart';
import 'sales_permissions.dart';
import 'sales_routes.dart';
import 'screens/categories_screen.dart';
import 'screens/counter_screen.dart';
import 'screens/gst_report_screen.dart';
import 'screens/gst_settings_screen.dart';
import 'screens/items_screen.dart';
import 'screens/sales_history_screen.dart';
import 'screens/sales_overview_screen.dart';
import 'screens/shifts_screen.dart';
import 'shell/sales_navigation.dart';

/// Sales & counter: every organisation on Health Pro, whatever its type,
/// sells what is on its price list at the counter, in cash shifts, with
/// numbered receipts; the owner sees takings, best sellers, how people paid,
/// and any cash short or over. It runs beside the module that runs the
/// organisation (memberships), never in its place: it serves no venue type
/// ([servesVenue] stays false), so a venue's home stays that module's.
class SalesModule extends HealthProModule {
  const SalesModule();

  @override
  String get key => salesModuleKey;

  @override
  String get name => 'Sales & counter';

  @override
  String get description => 'Sell products and services at the counter from a cash drawer, and track every sale.';

  @override
  IconData get icon => Icons.point_of_sale_rounded;

  @override
  Color get color => BrandColors.green;

  @override
  List<String> get basePaths => const [SalesRoutes.base];

  @override
  List<RouteBase> get routes => [
        GoRoute(path: SalesRoutes.counter, builder: (_, s) => CounterScreen(venueId: s.pathParameters['id']!)),
        GoRoute(path: SalesRoutes.history, builder: (_, s) => SalesHistoryScreen(venueId: s.pathParameters['id']!)),
        GoRoute(path: SalesRoutes.shifts, builder: (_, s) => ShiftsScreen(venueId: s.pathParameters['id']!)),
        GoRoute(path: SalesRoutes.categories, builder: (_, s) => CategoriesScreen(venueId: s.pathParameters['id']!)),
        GoRoute(
          path: SalesRoutes.items,
          builder: (_, s) => ItemsScreen(
              venueId: s.pathParameters['id']!, add: s.uri.queryParameters['new'] == '1', category: s.uri.queryParameters['category']),
        ),
        // Stock was a page of its own: its links (notifications too) open Items & stock.
        GoRoute(path: SalesRoutes.stock, redirect: (_, s) => SalesRoutes.itemsFor(s.pathParameters['id']!)),
        GoRoute(path: SalesRoutes.gst, builder: (_, s) => GstReportScreen(venueId: s.pathParameters['id']!)),
        GoRoute(path: SalesRoutes.settings, builder: (_, s) => GstSettingsScreen(venueId: s.pathParameters['id']!)),
        GoRoute(path: SalesRoutes.overview, builder: (_, s) => SalesOverviewScreen(venueId: s.pathParameters['id']!)),
      ];

  @override
  ServiceNav? navigation(WidgetRef ref, String location) =>
      salesNavigation(ref, location, name: name, icon: icon, color: color);

  @override
  Widget? buildOverviewCard(BuildContext context) =>
      SalesOverviewCard(name: name, description: description, icon: icon, color: color);

  /// On a venue's Manage page.
  @override
  List<ModuleMenuItem> managerMenuItems(Venue venue, VenueAccess access) => [
        if (access.can(SalesPermission.manage))
          ModuleMenuItem(
            title: 'Sales reports',
            subtitle: 'Takings, best sellers, how people paid and the cash drawers',
            icon: Icons.insights_rounded,
            route: SalesRoutes.overviewFor(venue.id),
          ),
        if (access.can(SalesPermission.counter))
          ModuleMenuItem(
            title: 'Point of sale',
            subtitle: 'Ring up products and services from your cash drawer',
            icon: Icons.point_of_sale_rounded,
            route: SalesRoutes.counterFor(venue.id),
          ),
        if (access.can(SalesPermission.manage) || SalesPermission.canStock(access))
          ModuleMenuItem(
            title: 'Items & stock',
            subtitle: 'What the counter sells, the prices and how many are left',
            icon: Icons.inventory_2_outlined,
            route: SalesRoutes.itemsFor(venue.id),
          ),
      ];
}
