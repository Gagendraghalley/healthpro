import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/office_models.dart';
import '../data/office_repository.dart';
import '../office_permissions.dart';
import '../office_routes.dart';
import '../screens/bank_screens.dart' show officeInTheBankDetails;
import '../screens/staff_screens.dart' show officeStaffDetails;

/// Someone has an Office right here.
bool hasOfficeRight(VenueAccess access) => OfficePermission.all.any(access.can);

/// The organisations the signed-in person keeps the office of: one branch
/// each (the books are the organisation's, whichever branch opens them).
final myOfficeVenuesProvider = Provider<AsyncValue<List<MyVenue>>>(
  (ref) => ref.watch(myVenuesProvider).whenData((all) {
    final seen = <String>{};
    return [
      for (final v in all)
        if (hasOfficeRight(v.access) && seen.add(v.venue.organisationId ?? v.venue.id)) v,
    ];
  }),
);

/// The organisation last opened in Office, so the menu stays on it.
/// Forgotten on sign-out.
final rememberedOfficeVenueProvider = StateProvider<String?>((ref) {
  ref.watch(currentUserIdProvider);
  return null;
});

/// The one in [pathId] (a branch of it), else the one last opened, else the
/// first.
MyVenue? currentOfficeVenue(List<MyVenue> venues, List<MyVenue> all, {String? pathId, String? remembered}) {
  if (venues.isEmpty) return null;
  MyVenue? find(String? id) {
    if (id == null) return null;
    final org = all.where((v) => v.venue.id == id).firstOrNull?.venue.organisationId;
    return venues.where((v) => v.venue.id == id || (org != null && v.venue.organisationId == org)).firstOrNull;
  }

  return find(pathId) ?? find(remembered) ?? venues.first;
}

/// Where someone lands in Office: the bank book, else the register, else
/// payroll, else the assets, else the accounts.
String officeHomeFor(VenueAccess access) {
  final id = access.venue.id;
  if (access.can(OfficePermission.bank)) return OfficeRoutes.bankFor(id);
  if (access.can(OfficePermission.attendance)) return OfficeRoutes.attendanceFor(id);
  if (access.can(OfficePermission.payroll)) return OfficeRoutes.payrollFor(id);
  if (access.can(OfficePermission.assets) || !access.can(OfficePermission.accounts)) return OfficeRoutes.assetsFor(id);
  return OfficeRoutes.accountsFor(id);
}

/// The organisation's name, as the Office menu shows it.
String officeName(MyVenue v) => v.organisationName ?? v.venue.name;

/// The Office's section of the side menu: the organisation (a switcher for
/// someone at several), its pages as their rights allow, and shortcuts.
/// Nothing for someone without an Office right (members, desk staff).
ServiceNav? officeNavigation(WidgetRef ref, String location,
    {required String name, required IconData icon, required Color color}) {
  final venues = ref.watch(myOfficeVenuesProvider).valueOrNull ?? const <MyVenue>[];
  final all = ref.watch(myVenuesProvider).valueOrNull ?? const <MyVenue>[];
  final v = currentOfficeVenue(venues, all,
      pathId: OfficeRoutes.venueIdIn(location), remembered: ref.watch(rememberedOfficeVenueProvider));
  if (v == null) return null;
  final id = v.venue.id;
  final a = v.access;
  final bank = a.can(OfficePermission.bank);
  final attendance = a.can(OfficePermission.attendance);
  final payroll = a.can(OfficePermission.payroll);
  final assets = a.can(OfficePermission.assets);
  // Four entries, each with its pages as tabs: the money, what is bought,
  // what is owned, and the people.
  final sections = [
    NavSection(items: [
      ...NavDestination.tabbed(label: 'Finance', icon: Icons.account_balance_outlined, art: Art3D.classicalBuilding, tabs: [
        if (bank)
          NavDestination(
              label: 'Bank book', tabLabel: 'Bank', icon: Icons.account_balance_outlined, art: Art3D.classicalBuilding, route: OfficeRoutes.bankFor(id)),
        if (bank)
          NavDestination(
              label: 'Bank reconciliation', tabLabel: 'Reconciliation', icon: Icons.fact_check_outlined, art: Art3D.checkMark, route: OfficeRoutes.reconcileFor(id)),
        if (bank)
          NavDestination(label: 'Cash book', tabLabel: 'Cash', icon: Icons.payments_outlined, art: Art3D.coin, route: OfficeRoutes.cashFor(id)),
        if (a.can(OfficePermission.accounts))
          NavDestination(label: 'Accounts', icon: Icons.balance_outlined, art: Art3D.barChart, route: OfficeRoutes.accountsFor(id)),
      ]),
      if (assets) ...[
        ...NavDestination.tabbed(label: 'Purchasing', icon: Icons.local_shipping_outlined, art: Art3D.truck, tabs: [
          NavDestination(label: 'Purchases', icon: Icons.local_shipping_outlined, art: Art3D.truck, route: OfficeRoutes.purchasesFor(id)),
          NavDestination(label: 'Supplies stock', icon: Icons.inventory_outlined, art: Art3D.package, route: OfficeRoutes.stockFor(id)),
        ]),
        ...NavDestination.tabbed(label: 'Assets', icon: Icons.inventory_2_outlined, art: Art3D.cardFileBox, tabs: [
          NavDestination(
              label: 'Asset register', tabLabel: 'Register', icon: Icons.inventory_2_outlined, art: Art3D.cardFileBox,
              route: OfficeRoutes.assetsFor(id), exact: true),
          NavDestination(
              label: 'Asset reports', tabLabel: 'Reports', icon: Icons.build_circle_outlined, art: Art3D.tools, route: OfficeRoutes.assetReportsFor(id)),
        ]),
      ],
      ...NavDestination.tabbed(label: 'Staff & payroll', icon: Icons.badge_outlined, art: Art3D.officeWorker, tabs: [
        if (attendance)
          NavDestination(label: 'Attendance', icon: Icons.event_available_outlined, art: Art3D.calendar, route: OfficeRoutes.attendanceFor(id)),
        if (payroll) NavDestination(label: 'Payroll', icon: Icons.payments_outlined, art: Art3D.moneyBag, route: OfficeRoutes.payrollFor(id)),
        if (attendance || payroll)
          NavDestination(label: 'Staff list', icon: Icons.badge_outlined, art: Art3D.idCard, route: OfficeRoutes.staffFor(id)),
      ]),
    ]),
  ];
  return ServiceNav(
    key: officeModuleKey,
    name: name,
    shortName: 'Office',
    art: Art3D.officeWorker,
    icon: icon,
    color: color,
    tagline: v.roleName,
    homeRoute: officeHomeFor(a),
    scope: ServiceScope(
      currentId: id,
      label: officeName(v),
      detail: v.venue.place,
      options: [for (final o in venues) ServiceScopeOption(id: o.venue.id, label: officeName(o), detail: o.venue.place)],
      onSelect: (venueId) {
        ref.read(rememberedOfficeVenueProvider.notifier).state = venueId;
        final next = venues.where((o) => o.venue.id == venueId).firstOrNull;
        return next == null ? OfficeRoutes.homeFor(venueId) : officeHomeFor(next.access);
      },
    ),
    sections: [for (final s in sections) if (s.items.isNotEmpty) s],
    actionsInBar: false,
    actions: [
      if (attendance)
        ServiceAction(
            label: 'Mark attendance', icon: Icons.event_available_outlined, art: Art3D.calendar, route: OfficeRoutes.attendanceFor(id),
            hint: "Today's register"),
      if (attendance || payroll)
        ServiceAction(
            label: 'Add an employee', icon: Icons.person_add_alt_1_outlined, art: Art3D.idCard, route: OfficeRoutes.staffFor(id, add: true),
            hint: 'Someone who works here'),
      if (assets)
        ServiceAction(
            label: 'Add an asset', icon: Icons.add_box_outlined, art: Art3D.cardFileBox, route: OfficeRoutes.assetsFor(id, add: true),
            hint: 'Equipment, a machine, furniture...'),
      if (assets)
        ServiceAction(
            label: 'New purchase order', icon: Icons.local_shipping_outlined, art: Art3D.truck, route: OfficeRoutes.purchasesFor(id, add: true),
            hint: 'Order from a supplier'),
    ],
  );
}

/// What an Office page works on: the person's access at the branch they
/// opened it from, their organisation, and its branches they see.
class OfficeScope {
  final VenueAccess access;
  final String organisationId;
  final String organisationName;

  /// The organisation's branches the person works at (the one opened first).
  final List<Venue> branches;

  const OfficeScope({required this.access, required this.organisationId, required this.organisationName, required this.branches});

  String get venueId => access.venue.id;
  bool can(String permission) => access.can(permission);

  /// The name of the branch [venueId], or 'Another branch'.
  String branchName(String venueId) => branches.where((b) => b.id == venueId).firstOrNull?.name ?? 'Another branch';

  bool get manyBranches => branches.length > 1;
}

/// The Office scope of [mine], among all the places the person works [all].
OfficeScope officeScopeFor(MyVenue mine, List<MyVenue> all) {
  final org = mine.venue.organisationId ?? mine.venue.id;
  return OfficeScope(
    access: mine.access,
    organisationId: org,
    organisationName: officeName(mine),
    branches: [
      mine.venue,
      for (final v in all)
        if (v.venue.id != mine.venue.id && (v.venue.organisationId ?? v.venue.id) == org) v.venue,
    ],
  );
}

/// An Office page only those with one of [permissions] (any Office right
/// when empty) may open.
class OfficePage extends ConsumerWidget {
  final String venueId;
  final String title;
  final List<String> permissions;
  final Widget Function(BuildContext context, OfficeScope scope) builder;

  const OfficePage({super.key, required this.venueId, required this.title, required this.builder, this.permissions = const []});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncValueView<List<MyVenue>>(
      value: ref.watch(myVenuesProvider),
      onRetry: () => ref.invalidate(myVenuesProvider),
      data: (all) {
        final mine = all.where((v) => v.venue.id == venueId).firstOrNull;
        final access = mine?.access;
        final any = access != null && (hasOfficeRight(access) || permissions.any(access.can));
        final allowed = any && (permissions.isEmpty || permissions.any(access.can));
        if (!allowed) {
          return AppPage(
            title: title,
            body: EmptyState(
              icon: Icons.lock_outline_rounded,
              title: any ? "Your role here doesn't include this" : "You don't keep this organisation's office",
              message: 'Ask its owner if you need it.',
            ),
          );
        }
        if (ref.read(rememberedOfficeVenueProvider) != venueId) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) ref.read(rememberedOfficeVenueProvider.notifier).state = venueId;
          });
        }
        return builder(context, officeScopeFor(mine!, all));
      },
    );
  }
}

/// /office/:id: on to the first page the person may open.
class OfficeHome extends ConsumerWidget {
  final String venueId;

  const OfficeHome({super.key, required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) => OfficePage(
        venueId: venueId,
        title: 'Office',
        builder: (context, scope) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) context.go(officeHomeFor(scope.access));
          });
          return const AppPage(title: 'Office', body: Center(child: HealthProLoader()));
        },
      );
}

/// The Office's card on Overview and My services: the bank balance and the
/// staff, and the way in; for someone with none, what it is.
class OfficeOverviewCard extends ConsumerWidget {
  final String name;
  final String description;
  final IconData icon;
  final Color color;

  const OfficeOverviewCard({super.key, required this.name, required this.description, required this.icon, required this.color});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final venues = ref.watch(myOfficeVenuesProvider).valueOrNull ?? const <MyVenue>[];
    final all = ref.watch(myVenuesProvider).valueOrNull ?? const <MyVenue>[];
    final v = currentOfficeVenue(venues, all, remembered: ref.watch(rememberedOfficeVenueProvider));
    if (v == null) {
      return ServiceCard(
        icon: icon,
        color: color,
        name: name,
        subtitle: description,
        status: StatusChip(label: 'Comes with every organisation', color: context.colors.tertiary),
        onOpen: () => context.go(CoreRoutes.registerVenue),
      );
    }
    final id = v.venue.id;
    final a = v.access;
    final bank = a.can(OfficePermission.bank) ? ref.watch(bankBalancesProvider(id)).valueOrNull : null;
    final org = v.venue.organisationId;
    final staff = org != null && (a.can(OfficePermission.attendance) || a.can(OfficePermission.payroll))
        ? ref.watch(employeesProvider(org)).valueOrNull
        : null;
    final today = BhutanTime.today();
    // Each number is a summary; a tap opens the Office page's details.
    void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);
    return ServiceCard(
      icon: icon,
      color: color,
      name: name,
      subtitle: '${officeName(v)} · ${v.roleName}',
      onOpen: () => context.go(officeHomeFor(a)),
      actions: [
        FilledButton.icon(
          onPressed: () => context.go(officeHomeFor(a)),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          icon: const Icon(Icons.business_center_outlined, size: 18),
          label: const Text('Open the office'),
        ),
      ],
      child: ServiceStats(stats: [
        if (bank != null)
          ServiceStat(
            label: 'In the bank',
            value: bank.total,
            format: (n) => formatBalance(n.round()),
            color: BrandColors.blue,
            onTap: () => details(officeInTheBankDetails(balances: bank, onOpen: (a) => context.go(OfficeRoutes.bankBookFor(id, a.id)))),
          ),
        if (staff != null)
          ServiceStat(
            label: 'Staff',
            value: staff.where((e) => e.current(today)).length,
            color: BrandColors.green,
            onTap: () => details(officeStaffDetails(
                all: staff, today: today, scope: officeScopeFor(v, all), onOpen: (_) => context.go(OfficeRoutes.staffFor(id)))),
          ),
      ]),
    );
  }
}
