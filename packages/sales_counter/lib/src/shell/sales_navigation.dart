import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/sales_models.dart';
import '../data/sales_repository.dart';
import '../sales_permissions.dart';
import '../sales_routes.dart';
import '../screens/sales_overview_screen.dart' show receiptsSalesDetails, receiptsTakingsDetails;
import '../screens/sales_widgets.dart' show showSale;

/// The organisations the signed-in person sells or manages sales at: any
/// type (a gym, a pool, a wellness centre...), as their role there allows.
final mySalesVenuesProvider = Provider<AsyncValue<List<MyVenue>>>(
  (ref) => ref.watch(myVenuesProvider).whenData((all) => [
        for (final v in all)
          if (v.access.can(SalesPermission.counter) || v.access.can(SalesPermission.manage) || v.access.can(SalesPermission.stock)) v,
      ]),
);

/// The organisation last opened in Sales, so the menu stays on it. Forgotten
/// on sign-out.
final rememberedSalesVenueProvider = StateProvider<String?>((ref) {
  ref.watch(currentUserIdProvider);
  return null;
});

/// The one in [pathId] (the page's address), else the one last opened, else
/// the first.
MyVenue? currentSalesVenue(List<MyVenue> venues, {String? pathId, String? remembered}) {
  if (venues.isEmpty) return null;
  MyVenue? find(String? id) => id == null ? null : venues.where((v) => v.venue.id == id).firstOrNull;
  return find(pathId) ?? find(remembered) ?? venues.first;
}

/// Where someone lands in Sales, as at a till: the counter for anyone who
/// sells there, else (a manager who doesn't) the overview.
String salesHomeFor(VenueAccess access) =>
    access.can(SalesPermission.counter)
        ? SalesRoutes.counterFor(access.venue.id)
        : access.can(SalesPermission.manage) || !access.can(SalesPermission.stock)
            ? SalesRoutes.overviewFor(access.venue.id)
            : SalesRoutes.itemsFor(access.venue.id);

/// Sales & counter's section of the side menu: the organisation (a switcher
/// for someone at several), its pages as their role allows, and shortcuts.
/// Nothing for someone who sells nowhere (members never see it).
ServiceNav? salesNavigation(WidgetRef ref, String location,
    {required String name, required IconData icon, required Color color}) {
  final venues = ref.watch(mySalesVenuesProvider).valueOrNull ?? const <MyVenue>[];
  final v = currentSalesVenue(venues, pathId: SalesRoutes.venueIdIn(location), remembered: ref.watch(rememberedSalesVenueProvider));
  if (v == null) return null;
  final id = v.venue.id;
  final a = v.access;
  final manage = a.can(SalesPermission.manage);
  final counter = a.can(SalesPermission.counter);
  final stock = SalesPermission.canStock(a);
  // Their own cash drawer, Open or Closed, for someone who sells; nothing
  // while it loads.
  final drawer = counter ? ref.watch(myOpenShiftProvider(id)) : null;
  final drawerStatus = drawer == null || !drawer.hasValue
      ? null
      : (drawer.value == null ? const NavStatus('Closed') : const NavStatus('Open', on: true));
  // A POS menu, in the order of the day: sell, the drawer, what was sold,
  // the goods, the tax. Pages that belong together are one entry with tabs.
  final sections = [
    NavSection(items: [
      if (counter)
        NavDestination(label: 'Point of sale', icon: Icons.point_of_sale_rounded, art: Art3D.coin, route: SalesRoutes.counterFor(id)),
      if (counter || manage)
        NavDestination(
            label: 'Cash drawer',
            icon: Icons.account_balance_wallet_outlined,
            art: Art3D.moneyBag,
            route: SalesRoutes.shiftsFor(id),
            status: drawerStatus),
      ...NavDestination.tabbed(label: 'Sales', icon: Icons.receipt_long_outlined, art: Art3D.receipt, tabs: [
        if (counter || manage)
          NavDestination(label: 'Receipts', icon: Icons.receipt_long_outlined, art: Art3D.receipt, route: SalesRoutes.historyFor(id)),
        if (manage)
          NavDestination(
              label: 'Sales reports', icon: Icons.insights_rounded, art: Art3D.chartIncreasing, route: SalesRoutes.overviewFor(id), exact: true),
      ]),
      ...NavDestination.tabbed(label: 'Inventory', icon: Icons.inventory_2_outlined, art: Art3D.package, tabs: [
        if (manage || stock)
          NavDestination(label: 'Items & stock', icon: Icons.inventory_2_outlined, art: Art3D.package, route: SalesRoutes.itemsFor(id)),
        if (manage)
          NavDestination(label: 'Categories', icon: Icons.category_outlined, art: Art3D.cardFileBox, route: SalesRoutes.categoriesFor(id)),
      ]),
      ...NavDestination.tabbed(label: 'GST', icon: Icons.percent_rounded, art: Art3D.classicalBuilding, tabs: [
        if (manage) ...[
          NavDestination(label: 'GST report', icon: Icons.summarize_outlined, art: Art3D.classicalBuilding, route: SalesRoutes.gstFor(id)),
          NavDestination(label: 'GST settings', icon: Icons.percent_rounded, art: Art3D.gear, route: SalesRoutes.settingsFor(id)),
        ],
      ]),
    ]),
  ];
  return ServiceNav(
    key: salesModuleKey,
    name: name,
    shortName: 'Sales',
    art: Art3D.priceTag,
    icon: icon,
    color: color,
    tagline: v.roleName,
    homeRoute: salesHomeFor(a),
    scope: ServiceScope(
      currentId: id,
      label: v.venue.name,
      detail: v.venue.place,
      options: [for (final o in venues) ServiceScopeOption(id: o.venue.id, label: o.venue.name, detail: o.venue.place)],
      onSelect: (venueId) {
        ref.read(rememberedSalesVenueProvider.notifier).state = venueId;
        final next = venues.where((o) => o.venue.id == venueId).firstOrNull;
        return next == null ? SalesRoutes.counterFor(venueId) : salesHomeFor(next.access);
      },
    ),
    sections: [for (final s in sections) if (s.items.isNotEmpty) s],
    actionsInBar: false,
    phonePages: [
      if (counter) NavDestination(label: 'Counter', icon: Icons.point_of_sale_rounded, route: SalesRoutes.counterFor(id)),
      if (counter || manage) ...[
        NavDestination(label: 'Receipts', icon: Icons.receipt_long_outlined, route: SalesRoutes.historyFor(id)),
        NavDestination(label: 'Cash drawer', icon: Icons.account_balance_wallet_outlined, route: SalesRoutes.shiftsFor(id)),
      ],
      if (manage || stock) NavDestination(label: 'Stock', icon: Icons.inventory_2_outlined, route: SalesRoutes.itemsFor(id)),
    ],
    actions: [
      if (counter)
        ServiceAction(
            label: 'New sale', icon: Icons.point_of_sale_rounded, art: Art3D.coin, route: SalesRoutes.counterFor(id), hint: 'Ring it up at the counter'),
      if (manage)
        ServiceAction(
            label: 'Add an item',
            icon: Icons.add_shopping_cart_rounded,
            art: Art3D.priceTag,
            route: SalesRoutes.itemsFor(id, add: true),
            hint: 'A product or a service'),
    ],
  );
}

/// A Sales page only the organisation's staff with [permission] (or
/// [orPermission]; any Sales right when both are null), or whoever [allow]
/// says, may open.
class SalesStaffPage extends ConsumerWidget {
  final String venueId;
  final String title;
  final String? permission;
  final String? orPermission;
  final bool Function(VenueAccess access)? allow;
  final Widget Function(BuildContext context, VenueAccess access) builder;

  const SalesStaffPage(
      {super.key, required this.venueId, required this.title, required this.builder, this.permission, this.orPermission, this.allow});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncValueView<VenueAccess?>(
      value: ref.watch(venueAccessProvider(venueId)),
      onRetry: () => ref.invalidate(myVenuesProvider),
      data: (access) {
        final sells = access != null && (access.can(SalesPermission.counter) || access.can(SalesPermission.manage));
        final allowed = access != null && (allow?.call(access) ?? false) ||
            sells && (permission != null || allow == null) &&
            (permission == null || access.can(permission!) || (orPermission != null && access.can(orPermission!)));
        if (!allowed) {
          return AppPage(
            title: title,
            body: EmptyState(
              icon: Icons.lock_outline_rounded,
              title: sells ? "Your role here doesn't include this" : "You don't sell at this organisation",
              message: 'Ask its owner if you need it.',
            ),
          );
        }
        if (ref.read(rememberedSalesVenueProvider) != venueId) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) ref.read(rememberedSalesVenueProvider.notifier).state = venueId;
          });
        }
        return builder(context, access);
      },
    );
  }
}

/// Sales & counter's card on Overview and My services: today's takings at
/// the organisation, and the way in; for someone with none, how to start.
class SalesOverviewCard extends ConsumerWidget {
  final String name;
  final String description;
  final IconData icon;
  final Color color;

  const SalesOverviewCard({super.key, required this.name, required this.description, required this.icon, required this.color});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final venues = ref.watch(mySalesVenuesProvider).valueOrNull ?? const <MyVenue>[];
    final v = currentSalesVenue(venues, remembered: ref.watch(rememberedSalesVenueProvider));
    if (v == null) {
      return ServiceCard(
        icon: icon,
        color: color,
        name: name,
        subtitle: description,
        status: StatusChip(label: 'Comes with every organisation', color: context.colors.tertiary),
        onOpen: () => context.go(CoreRoutes.registerVenue),
        actions: [
          FilledButton.icon(
            onPressed: () => context.go(CoreRoutes.registerVenue),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            icon: const Icon(Icons.rocket_launch_outlined, size: 18),
            label: const Text('Set up your service'),
          ),
        ],
      );
    }
    final id = v.venue.id;
    final a = v.access;
    final today = BhutanTime.today();
    final sales = ref.watch(salesProvider((venueId: id, from: today, to: today))).valueOrNull;
    final summary = sales == null ? null : summarizeSales(sales);
    final shift = a.can(SalesPermission.counter) ? ref.watch(myOpenShiftProvider(id)).valueOrNull : null;
    // Each number is today's summary; a tap opens Sales overview's details.
    void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);
    return ServiceCard(
      icon: icon,
      color: color,
      name: name,
      subtitle: '${v.venue.name} · ${v.roleName}',
      status: shift == null ? null : StatusChip(label: 'Your cash drawer is open', color: context.brand.success, icon: Icons.lock_open_rounded),
      onOpen: () => context.go(salesHomeFor(a)),
      actions: [
        if (a.can(SalesPermission.counter))
          FilledButton.icon(
            onPressed: () => context.go(SalesRoutes.counterFor(id)),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            icon: const Icon(Icons.point_of_sale_rounded, size: 18),
            label: const Text('Open point of sale'),
          ),
        if (a.can(SalesPermission.manage))
          OutlinedButton.icon(
            onPressed: () => context.go(SalesRoutes.overviewFor(id)),
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
            icon: const Icon(Icons.insights_rounded, size: 18),
            label: const Text('Sales reports'),
          ),
      ],
      child: summary == null
          ? const Shimmer(child: SkeletonBox(height: 64, radius: 14))
          : ServiceStats(stats: [
              ServiceStat(
                label: 'Sales today',
                value: summary.count,
                color: BrandColors.blue,
                onTap: () => details(receiptsSalesDetails(
                    period: SalesPeriod.today,
                    today: today,
                    sales: sales!,
                    venueId: id,
                    toAllSales: true,
                    onOpen: (s) => showSale(context, ref, s, canVoid: a.can(SalesPermission.manage)))),
              ),
              ServiceStat(
                label: 'Taken today',
                value: summary.total,
                format: (n) => formatNu(n.round()),
                color: BrandColors.green,
                onTap: () => details(receiptsTakingsDetails(period: SalesPeriod.today, today: today, sales: sales!)),
              ),
            ]),
    );
  }
}
