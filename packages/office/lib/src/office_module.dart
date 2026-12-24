import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import 'data/office_models.dart';
import 'office_permissions.dart';
import 'office_routes.dart';
import 'screens/asset_screens.dart';
import 'screens/bank_screens.dart';
import 'screens/payroll_screen.dart';
import 'screens/staff_screens.dart';
import 'shell/office_navigation.dart';

/// Office: every organisation's back office, whatever its type. Its bank
/// book (an account each at BoB, BNB, T Bank..., mBoB and bank money filed
/// into them by itself, deposits, withdrawals and balances), its asset
/// register (maintenance, damage, loss), and its staff: the daily
/// attendance register and the monthly payroll. For the owner, and anyone
/// they give it to. It runs beside the module that runs the organisation,
/// never in its place: it serves no venue type ([servesVenue] stays false).
class OfficeModule extends HealthProModule {
  const OfficeModule();

  @override
  String get key => officeModuleKey;

  @override
  String get name => 'Office';

  @override
  String get description => 'Bank book, assets, staff attendance and payroll, for the owner.';

  @override
  IconData get icon => Icons.business_center_rounded;

  @override
  Color get color => BrandColors.blue;

  @override
  List<String> get basePaths => const [OfficeRoutes.base];

  @override
  List<RouteBase> get routes => [
        GoRoute(path: OfficeRoutes.bank, builder: (_, s) => BankScreen(venueId: s.pathParameters['id']!)),
        GoRoute(
          path: OfficeRoutes.bankBook,
          builder: (_, s) => BankBookScreen(venueId: s.pathParameters['id']!, accountId: s.pathParameters['accountId']!),
        ),
        GoRoute(path: OfficeRoutes.assetReports, builder: (_, s) => AssetReportsScreen(venueId: s.pathParameters['id']!)),
        GoRoute(
          path: OfficeRoutes.assets,
          builder: (_, s) => AssetsScreen(venueId: s.pathParameters['id']!, add: s.uri.queryParameters['new'] == '1'),
        ),
        GoRoute(
          path: OfficeRoutes.staff,
          builder: (_, s) => StaffScreen(venueId: s.pathParameters['id']!, add: s.uri.queryParameters['new'] == '1'),
        ),
        GoRoute(path: OfficeRoutes.attendance, builder: (_, s) => AttendanceScreen(venueId: s.pathParameters['id']!)),
        GoRoute(path: OfficeRoutes.payroll, builder: (_, s) => PayrollScreen(venueId: s.pathParameters['id']!)),
        GoRoute(path: OfficeRoutes.home, builder: (_, s) => OfficeHome(venueId: s.pathParameters['id']!)),
      ];

  @override
  ServiceNav? navigation(WidgetRef ref, String location) =>
      officeNavigation(ref, location, name: name, icon: icon, color: color);

  @override
  Widget? buildOverviewCard(BuildContext context) =>
      OfficeOverviewCard(name: name, description: description, icon: icon, color: color);

  /// On a venue's Manage page.
  @override
  List<ModuleMenuItem> managerMenuItems(Venue venue, VenueAccess access) => [
        if (access.can(OfficePermission.bank))
          ModuleMenuItem(
            title: 'Bank book',
            subtitle: 'Each bank account, its deposits, withdrawals and balance',
            icon: Icons.account_balance_outlined,
            route: OfficeRoutes.bankFor(venue.id),
          ),
        if (access.can(OfficePermission.attendance))
          ModuleMenuItem(
            title: 'Staff attendance',
            subtitle: 'Who worked each day',
            icon: Icons.event_available_outlined,
            route: OfficeRoutes.attendanceFor(venue.id),
          ),
        if (access.can(OfficePermission.payroll))
          ModuleMenuItem(
            title: 'Payroll',
            subtitle: "Each month's payslips, and paying them",
            icon: Icons.payments_outlined,
            route: OfficeRoutes.payrollFor(venue.id),
          ),
        if (access.can(OfficePermission.assets))
          ModuleMenuItem(
            title: 'Assets',
            subtitle: 'Equipment and its maintenance, damage and loss',
            icon: Icons.inventory_2_outlined,
            route: OfficeRoutes.assetsFor(venue.id),
          ),
      ];
}
