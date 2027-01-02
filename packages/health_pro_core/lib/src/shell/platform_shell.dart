import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../access/access.dart';
import '../access/access_repository.dart';
import '../admin/admin_repository.dart';
import '../masters/master_tabs.dart';
import '../module/module_providers.dart';
import '../module/health_pro_module.dart';
import '../push/push_notifications.dart';
import '../router/core_routes.dart';
import '../search/global_search.dart';
import '../theme/brand.dart';
import '../theme/theme_mode.dart';
import '../utils/launch.dart';
import '../widgets/art3d.dart';
import '../widgets/motion.dart';
import '../widgets/shortcuts.dart';
import 'app_shell.dart';
import 'menu_frame.dart';
import 'phone_menu_bar.dart';
import 'service_nav.dart';
import 'side_menu_fold.dart';
import 'start_page.dart';

/// Widths at which the menu shows beside the page; under it, a drawer.
const sideMenuFrom = 1100.0;

/// The panel of the open space's pages, beside the rail.
const sideMenuPanelWidth = 244.0;

/// The side menu's widths: the rail and its panel, and folded to the rail.
const sideMenuWidth = MenuFrame.column + sideMenuPanelWidth;
const sideMenuFoldedWidth = MenuFrame.column + 20;

/// The key of Home, the space of everyone's own pages.
const homeSpaceKey = 'home';

/// The platform's frame around every signed-in page, after soft paper: a
/// rail down the side with a space for each part of Health Pro (Home, each
/// service, Administration), the open space's pages in a panel beside it,
/// and the page on a sheet next to them (a drawer on a phone; folded on a
/// computer, the rail alone).
///
/// The menu is made of services, not features: choosing one in the rail
/// goes to its first page and lists its pages beside it, with what it's
/// working on (a gym of several). The space of the page open is the one
/// raised in the rail.
class PlatformShell extends ConsumerStatefulWidget {
  /// The page's path, for the menu to mark it.
  final String location;
  final Widget child;

  const PlatformShell({super.key, required this.location, required this.child});

  @override
  ConsumerState<PlatformShell> createState() => _PlatformShellState();
}

class _PlatformShellState extends ConsumerState<PlatformShell> with SingleTickerProviderStateMixin {
  final _scaffold = GlobalKey<ScaffoldState>();

  /// Where the rail's knob is, for the sheet to curve round.
  final _knob = MenuKnob();

  /// The frame coming in, once, as the person arrives: the rail swells from
  /// a drop and stretches, its icons appear, the knob pops out and the sheet
  /// settles beside it.
  late final AnimationController _entrance = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  /// What the search finds without asking the services: the menu's pages
  /// and shortcuts, as of the last build.
  List<SearchHit> _pages = const [];
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    // After signing in, not on first opening: notifications on this device?
    // On the phone apps, a tapped notification also opens its page from here.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (reduceMotion(context)) {
        _entrance.value = 1;
      } else {
        _entrance.forward();
      }
      if (!PushNotifications.configured) return;
      PushNotifications.listen(context, ref);
      PushNotifications.maybeAsk(context, ref);
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _entrance.dispose();
    _knob.dispose();
    super.dispose();
  }

  /// Ctrl K (⌘ K) opens the search, unless something is open over the page.
  bool _onKey(KeyEvent event) {
    if (!isSearchShortcut(event) || !mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    _openSearch();
    return true;
  }

  void _openSearch() {
    if (_searching) return;
    _searching = true;
    showGlobalSearch(context, pages: _pages).whenComplete(() => _searching = false);
  }

  @override
  Widget build(BuildContext context) {
    final location = widget.location;
    final access = ref.watch(myAccessProvider).valueOrNull ?? PlatformAccess.none;
    final platformPages = hasPlatformPages(access);
    // The super admin sees every service; anyone else only those they work
    // in, not the way to start one.
    final services = [
      for (final s in serviceNavs(ref, location))
        if (platformPages || s.nav.isSetUp) s,
    ];
    final admin = adminNav(access, pending: ref.watch(_pendingCountProvider));
    final memberItems = [
      for (final m in ref.watch(enabledModulesProvider).valueOrNull ?? const <HealthProModule>[])
        for (final item in m.playerMenuItems(ref))
          if (item.route != null) item,
    ];
    // The service holding the page: its name over the page's title, its shortcuts.
    final active = [
      for (final s in services)
        if (s.nav.isOpenAt(location) || s.module.ownsPath(location)) s.nav,
      if (admin != null && admin.isOpenAt(location)) admin,
    ].firstOrNull;
    final home = homeNav(platformPages: platformPages, memberItems: memberItems);
    final spaces = [if (home != null) home, for (final s in services) s.nav, if (admin != null) admin];
    // The space raised in the rail, its pages beside it: the one listing the
    // page (Home's My services, though under the gym's paths), else the
    // service holding it, else Home.
    final open = spaces.where((s) => s.isOpenAt(location)).firstOrNull ?? active ?? home ?? spaces.firstOrNull;
    _pages = searchablePages(
      platformPages: platformPages,
      services: [for (final s in services) s.nav],
      admin: admin,
      memberItems: memberItems,
    );

    final ink = SideInk.of(context);
    final beside = MediaQuery.sizeOf(context).width >= sideMenuFrom;
    final folded = beside && ref.watch(sideMenuFoldProvider);
    void fold() => ref.read(sideMenuFoldProvider.notifier).toggle();
    Widget menu({required bool inDrawer}) => PlatformSidebar(
          location: location,
          spaces: spaces,
          open: open,
          inDrawer: inDrawer,
          knob: _knob,
          entrance: inDrawer ? null : _entrance,
          onFold: inDrawer ? null : fold,
        );

    // A phone: the most used pages at the bottom, on the menu's own pages; one
    // further in (a member, a form) has the whole screen.
    final bar = beside || !spaces.any((s) => s.pages.any((d) => d.route == location))
        ? const <NavDestination>[]
        : phoneBarPages([for (final s in services) s.nav]);

    final page = AppShellScope(
      menuInBar: bar.isNotEmpty,
      openMenu: beside ? null : () => _scaffold.currentState?.openDrawer(),
      openSearch: _openSearch,
      service: active,
      location: location,
      // Each page fades up into place, quick enough not to wait for,
      // and builds itself up: its cards step in one after another.
      child: FadeSlideIn(key: ValueKey(location), offset: 14, duration: Motion.page, child: PageReveal(child: widget.child)),
    );

    // A phone: the page alone, the menu in a drawer (the rail and its panel,
    // on their own sheet).
    if (!beside) {
      final pad = MediaQuery.paddingOf(context);
      return Scaffold(
        key: _scaffold,
        backgroundColor: context.brand.background,
        drawer: Drawer(
          width: sideMenuWidth,
          backgroundColor: ink.ground.first,
          child: CustomPaint(
            painter: MenuGroundPainter(
              ink: ink,
              knob: _knob,
              sheet: EdgeInsets.fromLTRB(MenuFrame.column, pad.top + 10, 0, pad.bottom + 10),
              rightRadius: 0,
            ),
            child: menu(inDrawer: true),
          ),
        ),
        extendBody: true,
        bottomNavigationBar: bar.isEmpty
            ? null
            : PhoneMenuBar(
                pages: bar,
                location: location,
                more: spaces.fold(0, (n, s) => n + s.badge) - bar.fold(0, (n, d) => n + d.badge),
                onOpen: (d) => context.go(d.route!),
                onMore: () => _scaffold.currentState?.openDrawer(),
              ),
        // Light or dark at the content's right edge, staying put as pages change.
        body: Builder(builder: (context) {
          // The page's own buttons and bars stand clear of the bar.
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(viewPadding: media.viewPadding.copyWith(bottom: math.max(media.viewPadding.bottom, media.padding.bottom))),
            child: WithThemeSwitch(child: page),
          );
        }),
      );
    }

    // A computer: the rail on the ground, and one sheet holding the open
    // space's pages and the page, curving round the rail's knob.
    const m = MenuFrame.sheetMargin;
    final pad = MediaQuery.paddingOf(context);
    final pageIn = CurvedAnimation(parent: _entrance, curve: const Interval(0.45, 1, curve: Motion.ease));
    return Scaffold(
      key: _scaffold,
      backgroundColor: ink.ground.last,
      body: PageShortcuts(
        group: 'Menu',
        shortcuts: [PageShortcut(sideMenuKey, folded ? 'Expand menu' : 'Collapse menu', fold)],
        child: CustomPaint(
          painter: MenuGroundPainter(
            ink: ink,
            knob: _knob,
            entrance: _entrance,
            sheet: EdgeInsets.fromLTRB(MenuFrame.column, pad.top + m, pad.right + m, pad.bottom + m),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnimatedContainer(
                duration: Motion.of(context, const Duration(milliseconds: 280)),
                curve: Motion.easeInOut,
                width: folded ? sideMenuFoldedWidth : sideMenuWidth,
                child: menu(inDrawer: false),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(0, pad.top + m, pad.right + m, pad.bottom + m),
                  child: FadeTransition(
                    opacity: pageIn,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(0.012, 0), end: Offset.zero).animate(pageIn),
                      // Light or dark at the sheet's right edge, staying put as pages change.
                      child: WithThemeSwitch(
                        child: ClipRRect(
                          borderRadius: BorderRadius.horizontal(
                            left: Radius.circular(folded ? 18 : 0),
                            right: const Radius.circular(MenuFrame.sheetRadius),
                          ),
                          child: MediaQuery.removePadding(
                              context: context, removeTop: true, removeRight: true, removeBottom: true, child: page),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Home in the rail: the super admin's Overview and Modules, then
/// everyone's own pages from the services (My services, Services, a
/// trainer's). Null with none of them.
ServiceNav? homeNav({required bool platformPages, List<ModuleMenuItem> memberItems = const []}) {
  final items = [
    if (platformPages) ...[
      const NavDestination(
          label: 'Overview', icon: Icons.space_dashboard_rounded, art: Art3D.house, route: CoreRoutes.home, exact: true),
      const NavDestination(label: 'Modules', icon: Icons.apps_rounded, art: Art3D.puzzle, route: CoreRoutes.services, exact: true),
    ],
    // My dashboard is no longer in the menu (the user's call, 10 Dec 2026);
    // their alerts are the bell at the top.
    for (final item in memberItems)
      if (item.route != null) NavDestination(label: item.title, icon: item.icon, art: item.art, route: item.route, exact: true),
  ];
  if (items.isEmpty) return null;
  return ServiceNav(
    key: homeSpaceKey,
    name: 'Home',
    icon: Icons.home_rounded,
    art: Art3D.house,
    color: BrandColors.orange,
    tagline: 'My Health Pro',
    sections: [NavSection(items: items)],
  );
}

/// Venues waiting for the team to verify them, for those who verify.
final _pendingCountProvider = Provider<int>((ref) {
  final access = ref.watch(myAccessProvider).valueOrNull ?? PlatformAccess.none;
  if (!access.can(PlatformPermission.venuesVerify)) return 0;
  return ref.watch(pendingVenuesProvider).valueOrNull?.length ?? 0;
});

/// The Health Pro team's pages, as a section like a service's: what [access]
/// allows. Null for those not on the team.
ServiceNav? adminNav(PlatformAccess access, {int pending = 0}) {
  if (!access.isTeam) return null;
  final masters = masterPagesFor(access);
  return ServiceNav(
    key: 'platform_admin',
    name: 'Health Pro admin',
    shortName: 'Admin',
    art: Art3D.classicalBuilding,
    icon: Icons.admin_panel_settings_rounded,
    color: BrandColors.blue,
    tagline: access.isSuperAdmin ? 'Super admin' : 'Health Pro team',
    homeRoute: CoreRoutes.admin,
    sections: [
      NavSection(items: [
        const NavDestination(
            label: 'Admin home', icon: Icons.home_work_outlined, art: Art3D.officeBuilding, route: CoreRoutes.admin, exact: true),
        if (access.can(PlatformPermission.users))
          const NavDestination(label: 'Users', icon: Icons.people_alt_outlined, art: Art3D.person, route: CoreRoutes.adminUsers),
        if (access.can(PlatformPermission.roles))
          const NavDestination(
              label: 'Roles & permissions', icon: Icons.verified_user_outlined, art: Art3D.key, route: CoreRoutes.adminRoles),
        if (access.can(PlatformPermission.venuesVerify))
          NavDestination(
              label: 'Organisations to verify',
              icon: Icons.fact_check_outlined,
              art: Art3D.magnifier,
              route: CoreRoutes.adminVenues,
              badge: pending),
        // Places, service types, organisations and organisation plans: one
        // page with a tab each (MasterTabs), each tab its own permission.
        if (masters.isNotEmpty)
          NavDestination(
              label: 'Master data',
              icon: Icons.account_tree_outlined,
              art: Art3D.cardFileBox,
              route: masters.first.route,
              alsoUnder: [for (final p in masters.skip(1)) p.route]),
        if (access.can(PlatformPermission.modules))
          const NavDestination(
              label: 'Services on/off', icon: Icons.toggle_on_outlined, art: Art3D.plug, route: CoreRoutes.adminModules),
        if (access.can(PlatformPermission.errors))
          const NavDestination(
              label: 'App errors', icon: Icons.bug_report_outlined, art: Art3D.ladybird, route: CoreRoutes.adminErrors),
        if (access.can(PlatformPermission.reviews))
          const NavDestination(
              label: 'Health Pro reviews', icon: Icons.reviews_outlined, art: Art3D.speechBalloon, route: CoreRoutes.adminReviews),
        if (access.can(PlatformPermission.revenue))
          const NavDestination(
              label: 'Subscription income',
              icon: Icons.account_balance_wallet_outlined,
              art: Art3D.moneyBag,
              route: CoreRoutes.adminIncome),
        if (access.can(PlatformPermission.revenue))
          const NavDestination(
              label: 'Plans & invoices', icon: Icons.receipt_long_outlined, art: Art3D.receipt, route: CoreRoutes.adminBilling),
      ]),
    ],
  );
}

/// The menu's colours, soft paper: a sage-grey ground, the rail and knob
/// raised off it in white, the sheet the page's own cream; deep navy in the
/// dark. Mixed while the theme switches, so the menu glides with the page.
class SideInk {
  /// 0 light, 1 dark ([Brand.darkness]).
  final double t;

  const SideInk(this.t);

  factory SideInk.of(BuildContext context) => SideInk(context.brand.darkness);

  bool get dark => t >= 0.5;

  /// A strength for the light and one for the dark (glows, tints and washes
  /// in a space's colour read stronger on the navy), mixed by [t].
  double mix(double light, double dark) => lerpDouble(light, dark, t)!;

  Color _pick(Color light, Color dark) => Color.lerp(light, dark, t)!;
  Color _white(Color light, double alpha) => _pick(light, Colors.white.withValues(alpha: alpha));

  /// Daylight falling on the ground from the top left; a faint cool glow in
  /// the dark.
  Color get daylight => _pick(Colors.white.withValues(alpha: 0.7), const Color(0xFF8FB0FF).withValues(alpha: 0.08));

  /// The rail's rim: caught by the light along its top, shaded underneath.
  Color get rimLight => _pick(Colors.white, Colors.white.withValues(alpha: 0.16));
  Color get rimShade => _pick(const Color(0x1F1E3A2C), Colors.black.withValues(alpha: 0.35));

  /// Behind everything, top left to bottom right.
  List<Color> get ground =>
      [_pick(const Color(0xFFEDF1EE), const Color(0xFF0A1226)), _pick(const Color(0xFFE1E7E3), BrandColors.night)];

  /// The sheet the panel and the page lie on (the page's own background),
  /// its edge and its shadow on the ground.
  Color get sheet => _pick(LightColors.background, BrandColors.navy);
  Color get sheetEdge => _white(const Color(0xFFDDE6DF), 0.07);
  Color get sheetShadow => _pick(const Color(0x1F1E3A2C), Colors.black.withValues(alpha: 0.5));

  /// The rail, lit from the top left; its edge and shadow.
  List<Color> get rail => [_pick(Colors.white, const Color(0xFF1F2B49)), _pick(const Color(0xFFF2F6F3), BrandColors.slateNavy)];
  Color get railEdge => _white(const Color(0xFFE3EAE5), 0.08);
  Color get railShadow => _pick(const Color(0x2B1E3A2C), Colors.black.withValues(alpha: 0.55));

  /// The knob: the open space's raised button in the rail.
  List<Color> get knob => [_pick(Colors.white, const Color(0xFF2C3A5C)), _pick(const Color(0xFFF1F5F2), const Color(0xFF222E4D))];

  /// The open page's raised pill in the panel, and its shadow.
  Color get pill => _white(Colors.white, 0.09);
  Color get pillShadow => _pick(const Color(0x1C1E3A2C), Colors.black.withValues(alpha: 0.35));

  /// A service's name, the page that's open, what's being worked on.
  Color get strong => _pick(LightColors.ink, Colors.white);

  /// A page's name, and under the mouse.
  Color get label => _white(const Color(0xFF4F5566), 0.72);
  Color get labelHover => _white(LightColors.ink, 0.92);

  /// Taglines, details, the company line.
  Color get quiet => _white(LightColors.muted, 0.5);

  /// Small icons at a line's end (a chevron, opens elsewhere).
  Color get faint => _white(const Color(0xFFB0A994), 0.6);

  /// Behind a line under the mouse.
  Color get hover => _white(WelcomeColors.pale, 0.05);

  /// The gym's initials in the switcher, and their edge.
  Color get sectionOpen => _white(LightColors.background, 0.06);
  Color get wellEdge => _white(LightColors.border, 0.08);

  /// The hairline between the panel and the page, and over the company.
  Color get rule => _white(LightColors.border, 0.08);
}

/// The menu: the rail of spaces ([MenuRail]) and, beside it, the open
/// space's panel: its name and the person's role in it, what it's working on
/// (a gym of several, with a switcher), its pages in groups that open and
/// close under their headings ([navGroupsProvider]), and the company at the
/// foot. Choosing a space in the rail goes to its first page; folded to the
/// rail, it opens the space's pages in a menu beside it.
class PlatformSidebar extends ConsumerStatefulWidget {
  final String location;

  /// Home, each service, Administration: what the rail holds.
  final List<ServiceNav> spaces;

  /// The space whose pages the panel shows.
  final ServiceNav? open;

  /// In the phone's drawer, which closes before a page opens.
  final bool inDrawer;

  /// Folds the menu to its rail and back; null for no button (a drawer).
  final VoidCallback? onFold;

  /// Told where the rail's knob is, for the sheet behind to curve round.
  final MenuKnob? knob;

  /// The frame's first showing, as the person arrives.
  final Animation<double>? entrance;

  const PlatformSidebar({
    super.key,
    required this.location,
    required this.spaces,
    required this.open,
    this.inDrawer = false,
    this.onFold,
    this.knob,
    this.entrance,
  });

  /// Whether the menu around [context] shows only its rail.
  static bool isFolded(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_Folded>()?.folded ?? false;

  @override
  ConsumerState<PlatformSidebar> createState() => _PlatformSidebarState();
}

class _PlatformSidebarState extends ConsumerState<PlatformSidebar> {
  void _open(String route) {
    if (widget.inDrawer) Navigator.of(context).pop();
    context.go(route);
  }

  void _external(Uri url) {
    if (widget.inDrawer) Navigator.of(context).pop();
    openExternal(context, url);
  }

  void _go(NavDestination d) => d.isExternal ? _external(d.externalUrl!) : _open(d.route!);

  /// A space chosen in the rail: its first page (in a drawer, which stays
  /// open on its pages); folded, its pages in a menu beside the rail.
  void _choose(ServiceNav space, BuildContext at, {required bool folded}) {
    if (folded) {
      _flyout(space, at);
      return;
    }
    final route = space.startRoute;
    if (route != null && route != widget.location) context.go(route);
  }

  Future<void> _flyout(ServiceNav nav, BuildContext at) async {
    final box = at.findRenderObject()! as RenderBox;
    final overlay = Overlay.of(at).context.findRenderObject()! as RenderBox;
    final where = box.localToGlobal(Offset(box.size.width + 8, 0), ancestor: overlay);
    final location = widget.location;
    final chosen = await showMenu<NavDestination>(
      context: at,
      position: RelativeRect.fromLTRB(where.dx, where.dy, overlay.size.width - where.dx, 0),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      items: [
        PopupMenuItem<NavDestination>(
          enabled: false,
          child: Text(
            nav.scope == null ? nav.name : '${nav.name} · ${nav.scope!.label}',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        const PopupMenuDivider(),
        for (final s in nav.sections) ...[
          if (s.title != null)
            PopupMenuItem<NavDestination>(
              enabled: false,
              height: 34,
              child: Row(children: [
                Icon(s.icon ?? Icons.folder_outlined, size: 16, color: context.brand.muted),
                const SizedBox(width: 8),
                Text(s.title!, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
              ]),
            ),
          for (final d in s.items)
            CheckedPopupMenuItem<NavDestination>(value: d, checked: d.isOpenAt(location), child: Text(d.label)),
        ],
      ],
    );
    if (chosen != null && mounted) _go(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final open = widget.open;
    final top = MediaQuery.paddingOf(context).top;
    final fold = widget.onFold;
    return SafeArea(
      right: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Folded, or folding: the rail alone; the panel fades as it narrows.
          final room = constraints.maxWidth - MenuFrame.column;
          final folded = room < 120;
          final panelShows = (room - 20) / (sideMenuPanelWidth - 20);
          return _Folded(
            folded: folded,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: MenuFrame.column,
                  child: MenuRail(
                    spaces: widget.spaces,
                    open: open?.key,
                    knob: widget.knob,
                    knobOffset: top,
                    entrance: widget.entrance,
                    onChoose: (space, at) => _choose(space, at, folded: folded),
                    foot: fold == null ? null : _FoldButton(folded: folded, onPressed: fold),
                  ),
                ),
                Expanded(
                  child: open == null || panelShows <= 0
                      ? const SizedBox.shrink()
                      : ClipRect(
                          child: OverflowBox(
                            alignment: Alignment.topLeft,
                            minWidth: sideMenuPanelWidth,
                            maxWidth: sideMenuPanelWidth,
                            child: Opacity(
                              opacity: panelShows.clamp(0.0, 1.0),
                              child: _SpacePanel(
                                nav: open,
                                location: widget.location,
                                entrance: widget.entrance,
                                knob: widget.knob,
                                knobTop: top,
                                onOpen: _open,
                                onGo: _go,
                              ),
                            ),
                          ),
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The open space's panel on the sheet: its name and the person's role,
/// what it's working on, its pages, the company at the foot. Choosing
/// another space, the panel opens out of the knob as a circle, as the knob
/// glides there, and its lines step in afresh.
class _SpacePanel extends StatelessWidget {
  final ServiceNav nav;
  final String location;
  final Animation<double>? entrance;
  final ValueChanged<String> onOpen;
  final ValueChanged<NavDestination> onGo;

  /// The rail's knob, and the rail's top in its heights (the safe area).
  final MenuKnob? knob;
  final double knobTop;

  const _SpacePanel({
    required this.nav,
    required this.location,
    required this.onOpen,
    required this.onGo,
    this.entrance,
    this.knob,
    this.knobTop = 0,
  });

  /// The panel's padding: its pages' top left from the panel's.
  static const _inset = Offset(20, MenuFrame.sheetMargin + 18);

  @override
  Widget build(BuildContext context) {
    final ink = SideInk.of(context);
    const m = MenuFrame.sheetMargin;
    final knob = this.knob;
    Widget panel = Padding(
      padding: EdgeInsets.fromLTRB(_inset.dx, _inset.dy, 12, m + 12),
      child: AnimatedSwitcher(
        // As long as the knob's glide; fast at first, so the pages show at once.
        // The panel it replaces stays under it till the circle has covered it.
        duration: Motion.of(context, Motion.slide),
        switchInCurve: Motion.ease,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topLeft,
          children: [...previous, if (current != null) current],
        ),
        transitionBuilder: (child, animation) => KnobReveal(
          animation: animation,
          color: themeTone(context, nav.color),
          backing: ink.sheet,
          // Where the knob is heading: the space just chosen.
          center: () => switch (knob?.target) {
            final y? => Offset(MenuFrame.knobX - MenuFrame.column, y - knobTop) - _inset,
            null => null,
          },
          child: child,
        ),
        child: Column(
          key: ValueKey(nav.key),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SpaceHeader(nav: nav),
            const SizedBox(height: 14),
            if (nav.scope case final scope?) ...[
              _ScopeSwitcher(scope: scope, color: nav.color, onOpen: onOpen),
              const SizedBox(height: 8),
            ],
            Expanded(
              // Its lines come in from the left one after another, top to bottom.
              child: PageReveal(
                sweep: false,
                child: ListView(
                  padding: const EdgeInsets.only(top: 2, bottom: 8),
                  children: [
                    for (final line in spacePages(nav, location, onGo)) StepIn(fromLeft: true, offset: 12, child: line),
                  ],
                ),
              ),
            ),
            const _Company(),
          ],
        ),
      ),
    );
    // Coming in after the sheet, as the person arrives.
    final entrance = this.entrance;
    if (entrance != null) {
      panel = FadeTransition(
        opacity: CurvedAnimation(parent: entrance, curve: const Interval(0.5, 1, curve: Motion.ease)),
        child: panel,
      );
    }
    // A hairline between the panel and the page.
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(right: BorderSide(color: ink.rule))),
      child: panel,
    );
  }
}

/// The space's name, large, and the person's role in it ('Owner').
class _SpaceHeader extends StatelessWidget {
  final ServiceNav nav;

  const _SpaceHeader({required this.nav});

  @override
  Widget build(BuildContext context) {
    final ink = SideInk.of(context);
    final accent = themeTone(context, nav.color);
    // The role sits in a chip of the space's colour, its dot glowing; its
    // word the colour deepened in the light, lifted in the dark.
    final roleInk = Color.lerp(Color.lerp(accent, LightColors.ink, 0.35), Color.lerp(accent, Colors.white, 0.4), ink.t)!;
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            nav.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: ink.strong, fontSize: 17, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -0.4),
          ),
          if (nav.tagline != null) ...[
            const SizedBox(height: 7),
            Container(
              padding: const EdgeInsets.fromLTRB(8, 3, 10, 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(colors: [
                  accent.withValues(alpha: ink.mix(0.13, 0.2)),
                  accent.withValues(alpha: ink.mix(0.05, 0.07)),
                ]),
                border: Border.all(color: accent.withValues(alpha: ink.mix(0.2, 0.3)), width: 0.8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: accent.withValues(alpha: ink.mix(0.55, 0.7)), blurRadius: 6, spreadRadius: 0.5)],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      nav.tagline!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: roleInk, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.2),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Folded extends InheritedWidget {
  final bool folded;

  const _Folded({required this.folded, required super.child});

  @override
  bool updateShouldNotify(_Folded oldWidget) => oldWidget.folded != folded;
}

/// The round button under the rail that folds the menu to it, or opens
/// it out: raised like the rail, its key beside it.
class _FoldButton extends StatefulWidget {
  final bool folded;
  final VoidCallback onPressed;

  const _FoldButton({required this.folded, required this.onPressed});

  @override
  State<_FoldButton> createState() => _FoldButtonState();
}

class _FoldButtonState extends State<_FoldButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final ink = SideInk.of(context);
    final button = Tooltip(
      message: widget.folded ? 'Expand menu' : 'Collapse menu',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.hover),
            curve: Motion.ease,
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: ink.rail, begin: Alignment.topLeft, end: Alignment.bottomRight),
              border: Border.all(color: ink.railEdge),
              boxShadow: [
                BoxShadow(color: ink.railShadow, blurRadius: _hover ? 14 : 9, offset: Offset(1, _hover ? 5 : 3)),
              ],
            ),
            child: AnimatedRotation(
              turns: widget.folded ? 0.5 : 0,
              duration: Motion.of(context, const Duration(milliseconds: 280)),
              curve: Motion.easeInOut,
              child: Icon(Icons.keyboard_double_arrow_left_rounded, size: 19, color: _hover ? ink.labelHover : ink.label),
            ),
          ),
        ),
      ),
    );
    return Row(mainAxisSize: MainAxisSize.min, children: [button, const SizedBox(width: 6), Keycaps(sideMenuKey.label)]);
  }
}

/// The menu's one grid, top to bottom: every line's icon (a page's, a
/// service's tile, the gym's initials, a group's tile) centred on the same
/// column, every name starting at [label], every page's line the same height.
abstract final class _MenuGrid {
  /// A page's icon (its 3D icon, or a flat one centred in the same square):
  /// its left edge, and its size.
  static const inset = 8.0;
  static const icon = 28.0;

  /// The column every icon and tile is centred on.
  static const column = inset + icon / 2;

  /// Where every name starts.
  static const label = 46.0;

  /// Above and below a page's icon.
  static const rowPad = 7.0;
  static const text = 14.0;

  /// A group's pages, set in from its heading: they start under the
  /// heading's icon ([column]), with a smaller icon and text.
  static const childIcon = 24.0;
  static const childInset = 6.0;
  static const childText = 13.5;
}

/// One line of the menu: an icon and a label, marked when it's the page
/// open (a soft light and a bar in [accent]). Folded, the icon alone.
class SideNavTile extends StatefulWidget {
  final IconData icon;

  /// Its 3D icon, in place of [icon].
  final Art3D? art;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final int badge;

  /// A dot and a word at the end of the line (a cash drawer Open); folded, a
  /// dot on the icon when it's on.
  final NavStatus? status;

  /// The bar's and icon's colour when it's open: the service's.
  final Color accent;

  final bool external;

  /// One of a group's pages: set in under the group's heading, a size smaller.
  final bool nested;

  const SideNavTile({
    super.key,
    required this.icon,
    this.art,
    required this.label,
    required this.onTap,
    this.nested = false,
    this.selected = false,
    this.badge = 0,
    this.status,
    this.accent = BrandColors.orange,
    this.external = false,
  });

  @override
  State<SideNavTile> createState() => _SideNavTileState();
}

class _SideNavTileState extends State<SideNavTile> with SingleTickerProviderStateMixin {
  bool _hover = false;

  // The open page's light glides from the line that was open to the new one,
  // so the eye follows it from page to page: it stretches out to the new line
  // (its front edge there first) and its back edge catches up. A menu has one
  // open line: the one that just closed is kept here until the new one has
  // been laid out.
  static _SideNavTileState? _left;
  static DateTime? _leftAt;
  late final AnimationController _slide = AnimationController(vsync: this, duration: Motion.slide);

  /// Where the line it comes from starts, from this line's top; and how much
  /// taller this line is than that one.
  double _from = 0;
  double _grow = 0;

  /// Newly open, the light waits a frame to learn where it slides from.
  bool _waiting = false;

  @override
  void initState() {
    super.initState();
    if (widget.selected) _arrive();
  }

  @override
  void didUpdateWidget(SideNavTile old) {
    super.didUpdateWidget(old);
    if (old.selected && !widget.selected) {
      _left = this;
      _leftAt = DateTime.now();
    } else if (!old.selected && widget.selected) {
      _arrive();
    }
  }

  @override
  void dispose() {
    if (_left == this) _left = null;
    _slide.dispose();
    super.dispose();
  }

  RenderBox? _box() {
    final box = context.findRenderObject();
    return box is RenderBox && box.attached && box.hasSize ? box : null;
  }

  double? _top() => _box()?.localToGlobal(Offset.zero).dy;

  // After the frame both lines are laid out, so the gap between them is known.
  void _arrive() {
    _waiting = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final left = _left, at = _leftAt;
      _left = null;
      double? from;
      var grow = 0.0;
      if (left != null && left != this && left.mounted && at != null &&
          DateTime.now().difference(at) < const Duration(milliseconds: 600) && !reduceMotion(context)) {
        final a = left._top(), b = _top();
        if (a != null && b != null && (a - b).abs() >= 1) {
          from = a - b;
          grow = (_box()?.size.height ?? 0) - (left._box()?.size.height ?? 0);
        }
      }
      setState(() {
        _waiting = false;
        if (from != null) {
          _from = from;
          _grow = grow;
          _slide.forward(from: 0);
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final ink = SideInk.of(context);
    final folded = PlatformSidebar.isFolded(context);
    final selected = widget.selected;
    final text = selected ? ink.strong : (_hover ? ink.labelHover : ink.label);
    // The brand's orange (a service's colour) shows as the colour they picked.
    final accent = themeTone(context, widget.accent);
    final iconColor = selected ? accent : text;
    final badgeColor = context.brand.accent;
    final badge = widget.badge;
    final status = widget.status;
    final lit = status?.on ?? false;
    final statusColor = lit ? context.brand.success : ink.faint;
    final nested = widget.nested && !folded;
    final iconSize = nested ? _MenuGrid.childIcon : _MenuGrid.icon;
    final inset = nested ? _MenuGrid.childInset : _MenuGrid.inset;
    // The page's 3D icon (the flat one where there's none), as in the search
    // and on the cards.
    final art = widget.art;
    final Widget glyph = SizedBox.square(
      dimension: iconSize,
      child: Center(
        child: art == null
            ? Icon(widget.icon, size: nested ? 18 : 20, color: iconColor)
            : Art3DIcon(art, size: nested ? 21 : 23, fallback: widget.icon, fallbackColor: iconColor),
      ),
    );
    final Widget content;
    if (folded) {
      content = Center(
        child: Badge(
            isLabelVisible: badge > 0 || lit, backgroundColor: badge > 0 ? badgeColor : statusColor, smallSize: 8, child: glyph),
      );
    } else {
      content = Row(
        children: [
          // The icon leans in a touch under the mouse.
          AnimatedScale(
            scale: _hover && !selected && !reduceMotion(context) ? 1.1 : 1,
            duration: Motion.hover,
            curve: Motion.ease,
            child: glyph,
          ),
          const SizedBox(width: _MenuGrid.label - _MenuGrid.inset - _MenuGrid.icon),
          Expanded(
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: text,
                // A group's pages a step lighter than its heading (w800).
                fontWeight: selected ? FontWeight.w700 : (nested ? FontWeight.w500 : FontWeight.w600),
                fontSize: nested ? _MenuGrid.childText : _MenuGrid.text,
              ),
            ),
          ),
          if (widget.external)
            Icon(Icons.open_in_new_rounded, size: 14, color: ink.dark ? Colors.white.withValues(alpha: 0.45) : ink.faint),
          if (status != null) ...[
            const SizedBox(width: 6),
            Container(width: 6, height: 6, decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle)),
            const SizedBox(width: 5),
            Text(status.label, style: TextStyle(color: ink.label, fontSize: 12, fontWeight: FontWeight.w500)),
          ],
          if (badge > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(color: badgeColor, borderRadius: BorderRadius.circular(20)),
              child: Text('$badge', style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800)),
            ),
        ],
      );
    }
    // The open page's raised pill, soft paper lifted off the sheet, as one
    // layer that glides in from the line open before (_arrive), or fades in
    // on its own. It floats a little high, edged and washed faintly in the
    // service's colour, a short bar of it glowing at its left edge.
    final light = IgnorePointer(
      child: AnimatedOpacity(
        opacity: selected && !_waiting ? 1 : 0,
        duration: _slide.isAnimating || _waiting ? Duration.zero : const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: ink.pill,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: accent.withValues(alpha: ink.mix(0.18, 0.3))),
            boxShadow: [
              BoxShadow(
                  color: ink.pillShadow.withValues(alpha: ink.pillShadow.a * ink.mix(0.55, 0.6)),
                  blurRadius: 26,
                  offset: const Offset(0, 10)),
              BoxShadow(color: ink.pillShadow, blurRadius: 12, offset: const Offset(0, 4)),
              BoxShadow(color: ink.pillShadow, blurRadius: 1.5, offset: const Offset(0, 0.5)),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        stops: const [0, 0.6],
                        colors: [accent.withValues(alpha: ink.mix(0.09, 0.16)), accent.withValues(alpha: 0)],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: Container(
                      width: 3.5,
                      height: nested ? 14 : 18,
                      decoration: BoxDecoration(
                        borderRadius: const BorderRadius.horizontal(right: Radius.circular(3)),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color.lerp(accent, Colors.white, 0.3)!, accent],
                        ),
                        boxShadow: [BoxShadow(color: accent.withValues(alpha: ink.mix(0.45, 0.7)), blurRadius: 6)],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final tile = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Stack(
        // The light reaches back to the line it comes from as it glides.
        clipBehavior: Clip.none,
        children: [
          AnimatedBuilder(
            animation: _slide,
            builder: (context, child) {
              if (!_slide.isAnimating) return Positioned.fill(child: child!);
              final v = _slide.value;
              // The edge going towards this line leads; the other trails.
              final lead = Motion.ease.transform((v / 0.6).clamp(0.0, 1.0));
              final trail = Motion.easeInOut.transform(((v - 0.12) / 0.88).clamp(0.0, 1.0));
              final down = _from < 0;
              final top = down ? trail : lead, bottom = down ? lead : trail;
              return Positioned(
                left: 0,
                right: 0,
                top: _from * (1 - top),
                bottom: (_grow - _from) * (1 - bottom),
                child: child!,
              );
            },
            child: light,
          ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              color: !selected && _hover ? ink.hover : ink.hover.withValues(alpha: 0),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: widget.onTap,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: folded
                      ? const EdgeInsets.symmetric(vertical: _MenuGrid.rowPad)
                      : EdgeInsets.fromLTRB(inset, _MenuGrid.rowPad, 10, _MenuGrid.rowPad),
                  child: content,
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Semantics(
        button: true,
        selected: selected,
        label: folded ? [widget.label, if (badge > 0) '$badge', if (status != null) status.label].join(', ') : null,
        child: folded ? Tooltip(message: widget.label, preferBelow: false, child: tile) : tile,
      ),
    );
  }
}

/// A space's pages in its panel, line by line: the first, unheaded ones,
/// then its groups, each heading opening and closing its pages, one group
/// open at a time: the page's, or the one opened by hand
/// ([navGroupsProvider]). A closed group shows its pages' counts together.
List<Widget> spacePages(ServiceNav nav, String location, ValueChanged<NavDestination> onGo) => [
      for (final s in nav.sections)
        if (s.title == null)
          for (final d in s.items) _page(nav, d, location, onGo)
        else
          _SpaceGroup(nav: nav, section: s, location: location, onGo: onGo),
    ];

Widget _page(ServiceNav nav, NavDestination d, String location, ValueChanged<NavDestination> onGo, {bool nested = false}) =>
    SideNavTile(
      icon: d.icon,
      art: d.art,
      label: d.label,
      nested: nested,
      external: d.isExternal,
      badge: d.badge,
      status: d.status,
      accent: nav.color,
      selected: d.isOpenAt(location),
      onTap: () => onGo(d),
    );

/// One of a space's groups: its heading, and its pages opening under it.
class _SpaceGroup extends ConsumerWidget {
  final ServiceNav nav;
  final NavSection section;
  final String location;
  final ValueChanged<NavDestination> onGo;

  const _SpaceGroup({required this.nav, required this.section, required this.location, required this.onGo});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(navGroupsProvider);
    final groups = ref.read(navGroupsProvider.notifier);
    final s = section;
    final open = groups.openIn(nav, location) == s.keyIn(nav);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _GroupHeading(
          section: s,
          color: s.color ?? nav.color,
          open: open,
          here: s.isOpenAt(location),
          onTap: () => groups.choose(nav.key, open ? null : s.keyIn(nav), at: location),
        ),
        Collapsible(
          open: open,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (j, d) in s.items.indexed) CollapsibleItem(index: j, child: _page(nav, d, location, onGo, nested: true)),
            ],
          ),
        ),
      ],
    );
  }
}

/// A group's heading in a service's section: its icon, plain (darker while
/// one of its pages is open), its name in bold and a chevron; closed, its
/// pages' counts together.
class _GroupHeading extends StatefulWidget {
  final NavSection section;
  final Color color;
  final bool open;
  final bool here;
  final VoidCallback onTap;

  const _GroupHeading(
      {required this.section, required this.color, required this.open, required this.here, required this.onTap});

  @override
  State<_GroupHeading> createState() => _GroupHeadingState();
}

class _GroupHeadingState extends State<_GroupHeading> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final ink = SideInk.of(context);
    final s = widget.section;
    final color = themeTone(context, widget.color);
    final here = widget.here;
    final badge = widget.open ? 0 : s.badge;
    const tile = 30.0;
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Semantics(
        button: true,
        expanded: widget.open,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            onHover: (h) => setState(() => _hover = h),
            borderRadius: BorderRadius.circular(10),
            hoverColor: ink.hover,
            child: Padding(
              // Its tile on the menu's icon column, its name where every name starts.
              padding: const EdgeInsets.fromLTRB(_MenuGrid.column - tile / 2, 7, 10, 7),
              child: Row(
                children: [
                  // Its 3D icon, as its pages have; the flat one where there's none.
                  SizedBox.square(
                    dimension: tile,
                    child: Center(
                      child: s.art == null
                          ? Icon(s.icon ?? Icons.folder_outlined, size: 19, color: here ? ink.strong : ink.label)
                          : Art3DIcon(s.art!, size: 23, fallback: s.icon, fallbackColor: ink.label),
                    ),
                  ),
                  const SizedBox(width: _MenuGrid.label - _MenuGrid.column - tile / 2),
                  Expanded(
                    child: Text(
                      s.title!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: ink.strong,
                          fontWeight: FontWeight.w700,
                          fontSize: _MenuGrid.text,
                          letterSpacing: -0.15),
                    ),
                  ),
                  // Closed over the page that's open: a dot says it's in here.
                  if (here && !widget.open)
                    Container(
                      width: 7,
                      height: 7,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                    ),
                  if (badge > 0)
                    Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                      decoration: BoxDecoration(color: context.brand.accent, borderRadius: BorderRadius.circular(20)),
                      child: Text('$badge',
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  // The chevron, in the light in a small round well that takes
                  // the group's colour while it's open.
                  AnimatedContainer(
                    duration: Motion.of(context, Motion.hover),
                    curve: Motion.ease,
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.open
                          ? color.withValues(alpha: ink.mix(0.12, 0.2))
                          : (_hover ? ink.sectionOpen : ink.sectionOpen.withValues(alpha: 0)),
                    ),
                    child: AnimatedRotation(
                      turns: widget.open ? 0.5 : 0,
                      duration: Motion.of(context, Motion.dropdown),
                      curve: Motion.ease,
                      child: Icon(
                        Icons.expand_more_rounded,
                        size: 18,
                        color: widget.open
                            ? color
                            : (_hover ? ink.label : ink.faint),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A service's icon on a tile of its colour: solid when it's the one in
/// use, and then glossy, like a 3D icon: lit from the top left, a shine
/// across its top and the icon raised off it.
class ServiceIconTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final bool filled;
  final double size;

  const ServiceIconTile({super.key, required this.icon, required this.color, this.filled = false, this.size = 34});

  /// How much colour a glossy tile keeps (1 = the colour as given).
  static const saturation = 0.7;

  /// [color] toned down for a glossy tile, so it doesn't glare.
  static Color muted(Color color) {
    final hsl = HSLColor.fromColor(color);
    return hsl.withSaturation(hsl.saturation * saturation).toColor();
  }

  /// A glossy tile of [color]: lighter at the top left, deeper at the
  /// bottom right.
  static Gradient gloss(Color color) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color.lerp(color, Colors.white, 0.26)!, color, Color.lerp(color, Colors.black, 0.16)!],
        stops: const [0, 0.5, 1],
      );

  /// The shine across a glossy tile's top half, laid over it.
  static BoxDecoration shine(BorderRadius radius) => BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.center,
          colors: [Colors.white.withValues(alpha: 0.36), Colors.white.withValues(alpha: 0)],
        ),
      );

  /// White on a glossy tile, raised off it by a soft shadow of its colour.
  static List<Shadow> raised(Color color, double size) =>
      [Shadow(color: Color.lerp(color, Colors.black, 0.5)!.withValues(alpha: 0.45), blurRadius: size * 0.08, offset: Offset(0, size * 0.04))];

  @override
  Widget build(BuildContext context) {
    // Softer in the light: a paler tint, and a shorter glow under it.
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(size * 0.3);
    final color = filled ? muted(this.color) : this.color;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: filled ? null : color.withValues(alpha: dark ? 0.18 : 0.12),
        gradient: filled ? gloss(color) : null,
        borderRadius: radius,
        boxShadow: filled
            ? [
                dark
                    ? BoxShadow(color: color.withValues(alpha: 0.4), blurRadius: 12, offset: const Offset(0, 4))
                    : BoxShadow(color: color.withValues(alpha: 0.28), blurRadius: 8, offset: const Offset(0, 3)),
              ]
            : null,
      ),
      foregroundDecoration: filled ? shine(radius) : null,
      child: Icon(icon, size: size * 0.55, color: filled ? Colors.white : color, shadows: filled ? raised(color, size) : null),
    );
  }
}

/// What the service is working on (the gym); a menu to switch, and to add
/// another.
class _ScopeSwitcher extends StatefulWidget {
  final ServiceScope scope;

  /// The service's colour, for the initials' tile in the light.
  final Color color;
  final ValueChanged<String> onOpen;

  const _ScopeSwitcher({required this.scope, required this.color, required this.onOpen});

  @override
  State<_ScopeSwitcher> createState() => _ScopeSwitcherState();
}

class _ScopeSwitcherState extends State<_ScopeSwitcher> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final ink = SideInk.of(context);
    final scope = widget.scope;
    final onOpen = widget.onOpen;
    final several = scope.options.length > 1 || scope.addRoute != null;
    final initials = scope.label.trim().split(RegExp(r'\s+')).take(2).map((w) => w.isEmpty ? '' : w[0]).join().toUpperCase();
    // The initials stand white on a glossy tile of the service's colour.
    final accent = themeTone(context, widget.color);
    final deep = Color.lerp(accent, Colors.black, 0.22)!;
    final hover = _hover && several;
    // On the menu's grid: the initials on the icon column (inside the card's
    // edge), the name where every name starts.
    const avatar = 28.0;
    final card = AnimatedContainer(
      duration: Motion.of(context, Motion.hover),
      curve: Motion.ease,
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.fromLTRB(_MenuGrid.column - avatar / 2 - 1, 8, 8, 8),
      transform: Matrix4.translationValues(0, hover && !reduceMotion(context) ? -1 : 0, 0),
      decoration: BoxDecoration(
        color: ink.pill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: hover ? accent.withValues(alpha: ink.mix(0.35, 0.45)) : ink.railEdge),
        boxShadow: [
          BoxShadow(
              color: ink.pillShadow.withValues(alpha: ink.pillShadow.a * ink.mix(0.55, 0.6)),
              blurRadius: hover ? 28 : 22,
              offset: Offset(0, hover ? 12 : 9)),
          BoxShadow(color: ink.pillShadow, blurRadius: hover ? 12 : 10, offset: Offset(0, hover ? 4 : 3)),
        ],
      ),
      child: Row(
        children: [
          // The organisation's initials on their tile.
          Container(
            width: avatar,
            height: avatar,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [accent, deep],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: ink.mix(0.35, 0.22))),
              boxShadow: [BoxShadow(color: accent.withValues(alpha: ink.mix(0.35, 0.45)), blurRadius: 8, offset: const Offset(0, 3))],
            ),
            child: Text(initials,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5, letterSpacing: 0.3)),
          ),
          const SizedBox(width: _MenuGrid.label - _MenuGrid.column - avatar / 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(scope.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: ink.strong, fontWeight: FontWeight.w700, fontSize: 13)),
                if (scope.detail != null)
                  Text(scope.detail!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: ink.dark ? Colors.white.withValues(alpha: 0.55) : ink.quiet, fontSize: 11.5)),
              ],
            ),
          ),
          // To switch: the arrows in a small round well, which takes the
          // service's colour under the mouse.
          if (several)
            AnimatedContainer(
              duration: Motion.of(context, Motion.hover),
              curve: Motion.ease,
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: hover ? accent.withValues(alpha: ink.mix(0.12, 0.2)) : ink.sectionOpen,
                border: Border.all(color: hover ? accent.withValues(alpha: ink.mix(0.25, 0.35)) : ink.wellEdge),
              ),
              child: Icon(Icons.unfold_more_rounded, color: hover ? accent : ink.label, size: 16),
            ),
        ],
      ),
    );
    if (!several) return card;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: _scopeMenu(scope, onOpen, card),
    );
  }

  Widget _scopeMenu(ServiceScope scope, ValueChanged<String> onOpen, Widget card) {
    return PopupMenuButton<String>(
      tooltip: scope.options.length > 1 ? 'Switch' : scope.label,
      position: PopupMenuPosition.under,
      onSelected: (value) => onOpen(value == '+' ? scope.addRoute! : scope.onSelect(value)),
      itemBuilder: (_) => [
        for (final o in scope.options)
          CheckedPopupMenuItem(
            value: o.id,
            checked: o.id == scope.currentId,
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(o.label, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: o.detail == null ? null : Text(o.detail!, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
        if (scope.addRoute != null) ...[
          const PopupMenuDivider(),
          PopupMenuItem(
            value: '+',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.add_business_outlined),
              title: Text(scope.addLabel ?? 'Add another'),
            ),
          ),
        ],
      ],
      child: card,
    );
  }
}

/// A section's pages: they slide open and fold away. Opening, its lines
/// ([CollapsibleItem]) come in one after another; closing, they fade
/// together. Folded, they're gone from the tree (not just hidden), once the
/// fold has finished.
class Collapsible extends StatefulWidget {
  final bool open;
  final Widget child;

  const Collapsible({super.key, required this.open, required this.child});

  @override
  State<Collapsible> createState() => _CollapsibleState();
}

class _CollapsibleState extends State<Collapsible> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: Motion.card, reverseDuration: Motion.dropdown, value: widget.open ? 1 : 0);
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: Motion.ease, reverseCurve: Motion.easeIn);

  @override
  void didUpdateWidget(Collapsible oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.open == widget.open) return;
    if (reduceMotion(context)) {
      _c.value = widget.open ? 1 : 0;
    } else if (widget.open) {
      _c.forward();
    } else {
      _c.reverse();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _Unfolding(
      progress: _c,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) => _c.isDismissed
            ? const SizedBox.shrink()
            : ClipRect(
                child: Align(
                  alignment: Alignment.topCenter,
                  heightFactor: _t.value,
                  // Opening, each line fades in itself.
                  child: Opacity(opacity: _c.status == AnimationStatus.forward ? 1 : _t.value, child: child),
                ),
              ),
        child: widget.child,
      ),
    );
  }
}

class _Unfolding extends InheritedWidget {
  final Animation<double> progress;

  const _Unfolding({required this.progress, required super.child});

  @override
  bool updateShouldNotify(_Unfolding oldWidget) => progress != oldWidget.progress;
}

/// A line of a [Collapsible]: as it opens, each comes in a moment after the
/// one above, easing in from the left. Still when the section is already
/// open, or when motion is reduced.
class CollapsibleItem extends StatelessWidget {
  final int index;
  final Widget child;

  const CollapsibleItem({super.key, required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    final progress = context.dependOnInheritedWidgetOfExactType<_Unfolding>()?.progress;
    if (progress == null) return child;
    final start = (index * 0.05).clamp(0.0, 0.4);
    final curve = Interval(start, start + 0.6, curve: Motion.ease);
    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) {
        final t = progress.status == AnimationStatus.forward ? curve.transform(progress.value) : 1.0;
        return Opacity(opacity: t, child: Transform.translate(offset: Offset(-14 * (1 - t), 0), child: child));
      },
      child: child,
    );
  }
}

/// The company behind Health Pro, at the foot of the menu: 'Developed by'
/// quiet, 'Innovates' in the brand's orange. Folded, just the name (the
/// whole line as its tooltip). Who is signed in is at the top right of the
/// page (AccountButton).
class _Company extends StatelessWidget {
  const _Company();

  static const _company = 'Innovates';

  @override
  Widget build(BuildContext context) {
    final ink = SideInk.of(context);
    // The orange that reads as text on the white menu; the brand's on navy.
    final name = TextStyle(
        color: ink.dark ? context.brand.highlight : context.brand.accentText,
        fontWeight: FontWeight.w800,
        fontSize: 13,
        letterSpacing: 0.2);
    final quiet = TextStyle(color: ink.quiet, fontWeight: FontWeight.w500, fontSize: 12);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.only(top: 14, bottom: 2),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: ink.rule))),
      child: PlatformSidebar.isFolded(context)
          ? Tooltip(
              message: 'Developed by $_company',
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(_company, maxLines: 1, style: name)),
            )
          : Text.rich(
              TextSpan(children: [
                TextSpan(text: 'Developed by ', style: quiet),
                TextSpan(text: _company, style: name),
              ]),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
    );
  }
}
