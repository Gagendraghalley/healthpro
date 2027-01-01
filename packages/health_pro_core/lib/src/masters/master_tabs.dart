import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../access/access.dart';
import '../router/core_routes.dart';
import '../theme/brand.dart';
import '../widgets/page_tabs.dart';
import '../widgets/shortcuts.dart';

/// One of Master data's pages: the lists the rest of Health Pro picks from.
typedef MasterPage = ({String label, IconData icon, String route, String permission});

/// Master data's pages, each a tab, in their order. Each keeps its own
/// address and its own permission.
const masterPages = <MasterPage>[
  (label: 'Places', icon: Icons.map_outlined, route: CoreRoutes.adminMasters, permission: PlatformPermission.masters),
  (
    label: 'Service types',
    icon: Icons.category_outlined,
    route: CoreRoutes.adminServiceTypes,
    permission: PlatformPermission.masters,
  ),
  (
    label: 'Services offered',
    icon: Icons.playlist_add_check_rounded,
    route: CoreRoutes.adminServicesOffered,
    permission: PlatformPermission.masters,
  ),
  (
    label: 'Organisations',
    icon: Icons.apartment_rounded,
    route: CoreRoutes.adminOrganisations,
    permission: PlatformPermission.organisations,
  ),
  (
    label: 'Organisation plans',
    icon: Icons.workspace_premium_outlined,
    route: CoreRoutes.adminPlans,
    permission: PlatformPermission.plans,
  ),
];

/// The Master data pages [access] may open, in their order.
List<MasterPage> masterPagesFor(PlatformAccess access) => [for (final p in masterPages) if (access.can(p.permission)) p];

/// Master data's tabs, at the top of each of its pages ([route] is the one
/// it's on): only the pages [access] may open, and none when that's one.
/// A tab opens its page in place of this one.
class MasterTabs extends StatelessWidget {
  final PlatformAccess access;
  final String route;

  const MasterTabs({super.key, required this.access, required this.route});

  @override
  Widget build(BuildContext context) {
    final pages = masterPagesFor(access);
    if (pages.length < 2) return const SizedBox.shrink();
    final at = pages.indexWhere((p) => p.route == route).clamp(0, pages.length - 1);
    final row = Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: DefaultTabController(
        length: pages.length,
        initialIndex: at,
        child: TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          padding: EdgeInsets.zero,
          dividerColor: context.brand.glassBorder,
          onTap: (i) {
            if (i != at) context.go(pages[i].route);
          },
          tabs: [
            for (final (i, p) in pages.indexed)
              Tab(
                height: 46,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [Icon(p.icon, size: 18), const SizedBox(width: 8), Text(p.label), if (i != at) ShortcutHint(pageTabKeys[i].label)],
                ),
              ),
          ],
        ),
      ),
    );
    return PageShortcuts(
      group: 'Pages at the top',
      shortcuts: [for (final (i, p) in pages.indexed) PageShortcut(pageTabKeys[i], p.label, i == at ? null : () => context.go(p.route))],
      child: row,
    );
  }
}
