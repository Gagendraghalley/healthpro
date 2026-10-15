import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/constants/app_constants.dart';
import '../core/router/route_names.dart';
import '../core/strings/app_strings.dart';
import '../core/theme/app_tokens.dart';
import '../core/theme/theme_mode.dart';
import '../features/auth/providers/auth_providers.dart';
import '../features/grounds/providers/venue_providers.dart';
import '../features/notifications/providers/notification_providers.dart';
import '../features/profile/providers/profile_providers.dart';
import '../shared/models/profile.dart';
import '../shared/widgets/avatar_image.dart';
import '../shared/widgets/confirm_dialog.dart';
import 'web_command_palette.dart';
import 'web_layout.dart';
import 'web_nav.dart';
import 'web_shell.dart';
import 'web_strings.dart';
import 'web_widgets.dart';

/// Logged in, in a wide window: the sidebar with the places the user goes,
/// the top bar (search, light or dark, notifications, the account), and the
/// page ([child]) under it. [path] is where the user is. ⌘K / Ctrl K opens
/// the search from anywhere.
class WebAppFrame extends ConsumerWidget {
  final String path;
  final Widget child;

  const WebAppFrame({super.key, required this.path, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final profile = ref.watch(myProfileProvider).valueOrNull;
    final venues =
        profile?.role == UserRole.groundManager ? ref.watch(myVenuesProvider).valueOrNull ?? const [] : const <Never>[];
    final sections = profile == null ? const <WebNavSection>[] : webNavFor(profile, venues: venues);
    final current = webNavItemFor(path, sections);
    final full = WebLayout.hasFullSidebar(context);

    void openSearch() => showWebCommandPalette(context, _commands(context, ref, profile, sections));

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): openSearch,
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): openSearch,
      },
      child: Focus(
        autofocus: true,
        child: Material(
          color: p.canvas,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Sidebar(full: full, sections: sections, current: current, profile: profile),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TopBar(profile: profile, onSearch: openSearch),
                    Expanded(child: WebShellScope(title: current?.label, hasShortcuts: true, child: child)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Every page in the sidebar, then the searches and the theme.
  static List<WebCommand> _commands(
      BuildContext context, WidgetRef ref, Profile? profile, List<WebNavSection> sections) {
    final router = GoRouter.of(context);
    final dark = ref.read(themeModeProvider) == ThemeMode.dark;
    return [
      for (final section in sections)
        for (final item in section.items)
          WebCommand(
            icon: item.icon,
            label: item.label,
            hint: section.title ?? WebStrings.pages,
            run: () => router.go(item.route),
          ),
      for (final item in webNavFooter)
        WebCommand(icon: item.icon, label: item.label, hint: WebStrings.pages, run: () => router.go(item.route)),
      WebCommand(
        icon: Icons.travel_explore_rounded,
        label: WebStrings.searchGrounds,
        hint: WebStrings.actions,
        run: () => router.push(Routes.searchGrounds),
      ),
      if (profile?.role == UserRole.groundManager)
        WebCommand(
          icon: Icons.emoji_events_outlined,
          label: AppStrings.tournaments,
          hint: WebStrings.pages,
          run: () => router.go(Routes.tournaments),
        ),
      WebCommand(
        icon: Icons.person_outline,
        label: AppStrings.editProfile,
        hint: WebStrings.actions,
        run: () => router.push(Routes.editProfile),
      ),
      WebCommand(
        icon: dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
        label: WebStrings.toggleTheme,
        hint: WebStrings.actions,
        run: () => ref.read(themeModeProvider.notifier).setDark(!dark),
      ),
    ];
  }
}

/// Where the logo leads: the user's own home on the website (sports only).
String _homeOf(Profile? profile) => profile?.role == UserRole.groundManager ? Routes.managerHome : Routes.playerHome;

class _Sidebar extends StatelessWidget {
  final bool full;
  final List<WebNavSection> sections;
  final WebNavItem? current;
  final Profile? profile;

  const _Sidebar({required this.full, required this.sections, required this.current, required this.profile});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final gap = full ? 12.0 : 10.0;

    Widget item(WebNavItem item) => _NavTile(
          item: item,
          full: full,
          selected: item.route == current?.route,
          onTap: () => context.go(item.route),
        );

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      width: full ? 256 : 76,
      decoration: BoxDecoration(color: p.surface, border: Border(right: BorderSide(color: p.line))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 64,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: full ? 20 : 0),
              child: full
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: WebLogo(size: 32, onTap: () => context.go(_homeOf(profile))),
                    )
                  : Center(child: WebLogo(size: 32, markOnly: true, onTap: () => context.go(_homeOf(profile)))),
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(gap, 8, gap, 12),
              children: [
                for (final (i, section) in sections.indexed) ...[
                  if (section.title case final title?)
                    full
                        ? Padding(
                            padding: EdgeInsets.fromLTRB(10, i == 0 ? 4 : 20, 10, 6),
                            child: Text(
                              title.toUpperCase(),
                              style: TextStyle(
                                color: p.muted,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.9,
                              ),
                            ),
                          )
                        : Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                            child: Divider(height: 1, color: p.line),
                          ),
                  for (final navItem in section.items) item(navItem),
                ],
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(gap, 0, gap, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Divider(height: 1, color: p.line),
                const SizedBox(height: 10),
                item(webNavFooter[1]), // Settings; the bell is in the top bar
                if (full) ...[
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      WebStrings.copyright(DateTime.now().year),
                      style: TextStyle(color: p.muted.withValues(alpha: 0.8), fontSize: 11.5),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One place in the sidebar: tinted, its icon in the brand's orange, when
/// the user is there; a soft wash under the pointer.
class _NavTile extends StatefulWidget {
  final WebNavItem item;
  final bool full;
  final bool selected;
  final VoidCallback onTap;

  const _NavTile({required this.item, required this.full, required this.selected, required this.onTap});

  @override
  State<_NavTile> createState() => _NavTileState();
}

class _NavTileState extends State<_NavTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final item = widget.item;
    final selected = widget.selected;
    final icon = Icon(
      selected ? item.activeIcon : item.icon,
      size: 19,
      color: selected ? p.brand : (_hovered ? p.ink : p.muted),
    );

    final tile = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      height: 40,
      margin: const EdgeInsets.only(bottom: 3),
      decoration: BoxDecoration(
        color: selected
            ? null
            : _hovered
                ? p.surfaceSunken
                : Colors.transparent,
        gradient: selected
            ? LinearGradient(colors: [p.brandTint, Color.alphaBlend(p.brandTint.withValues(alpha: 0.4), p.surface)])
            : null,
        borderRadius: BorderRadius.circular(Radii.lg),
      ),
      child: Stack(
        // The icon and label in the middle of the tile's height, not at its top.
        alignment: AlignmentDirectional.centerStart,
        children: [
          // The brand's orange at the edge of where the user is.
          if (selected)
            Positioned(
              left: 0,
              top: 9,
              bottom: 9,
              child: Container(
                width: 3,
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.horizontal(right: Radius.circular(3)),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [p.accent, p.brand],
                  ),
                ),
              ),
            ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: widget.full ? 12 : 0),
            child: widget.full
                ? Row(
                    children: [
                      icon,
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: selected ? p.onBrandTint : (_hovered ? p.ink : p.inkSoft),
                            fontSize: 14,
                            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  )
                : Center(child: icon),
          ),
        ],
      ),
    );

    final target = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: widget.onTap, child: tile),
    );
    return Semantics(
      selected: selected,
      button: true,
      label: widget.full ? null : item.label,
      // Icons only: the name shows under the pointer.
      child: widget.full
          ? target
          : Tooltip(message: item.label, waitDuration: const Duration(milliseconds: 250), child: target),
    );
  }
}

/// Across the top of the page: the search, light or dark, notifications
/// with how many are unread, and the account.
class _TopBar extends ConsumerWidget {
  final Profile? profile;
  final VoidCallback onSearch;

  const _TopBar({required this.profile, required this.onSearch});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final unread = ref.watch(unreadNotificationCountProvider);
    final dark = ref.watch(themeModeProvider) == ThemeMode.dark;
    final profile = this.profile;

    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      decoration: BoxDecoration(color: p.surface, border: Border(bottom: BorderSide(color: p.line))),
      child: Row(
        children: [
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: _SearchTrigger(onTap: onSearch),
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: WebStrings.toggleTheme,
            icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, size: 21),
            onPressed: () => ref.read(themeModeProvider.notifier).setDark(!dark),
          ),
          const SizedBox(width: 2),
          IconButton(
            tooltip: AppStrings.notifications,
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text(unread > 9 ? '9+' : '$unread'),
              backgroundColor: p.brand,
              textColor: p.onBrand,
              child: Icon(unread > 0 ? Icons.notifications_rounded : Icons.notifications_outlined, size: 21),
            ),
            onPressed: () => context.go(Routes.notifications),
          ),
          const SizedBox(width: Space.xs),
          Container(width: 1, height: 28, color: p.line),
          const SizedBox(width: Space.xs),
          if (profile != null) _AccountMenu(profile: profile),
        ],
      ),
    );
  }
}

/// Looks like a search box; opens the search ([showWebCommandPalette]).
class _SearchTrigger extends StatefulWidget {
  final VoidCallback onTap;

  const _SearchTrigger({required this.onTap});

  @override
  State<_SearchTrigger> createState() => _SearchTriggerState();
}

class _SearchTriggerState extends State<_SearchTrigger> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: WebStrings.searchTrigger,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 40,
            padding: const EdgeInsets.fromLTRB(14, 0, 8, 0),
            decoration: BoxDecoration(
              color: _hovered ? p.surface : p.canvas,
              borderRadius: BorderRadius.circular(Radii.pill),
              border: Border.all(color: _hovered ? p.outline : p.line),
              boxShadow: _hovered ? webShadow(p) : null,
            ),
            child: Row(
              children: [
                Icon(Icons.search_rounded, size: 19, color: p.muted),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    WebStrings.searchTrigger,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.muted, fontSize: 14),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(Radii.pill),
                    border: Border.all(color: p.outline),
                  ),
                  child: Text(
                    webSearchShortcutLabel,
                    style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _AccountAction { editProfile, changePassword, settings, logOut }

/// The user's photo and name; opens their account: profile, password,
/// Settings, log out.
class _AccountMenu extends ConsumerWidget {
  final Profile profile;

  const _AccountMenu({required this.profile});

  Future<void> _logOut(BuildContext context, WidgetRef ref) async {
    final ok = await confirm(context, title: AppStrings.logoutConfirm, confirmLabel: AppStrings.logout);
    if (!ok) return;
    try {
      await ref.read(authActionsProvider).signOut();
    } catch (_) {
      // The router moves on by itself once logged out; nothing else to do here.
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final email = profile.email;

    PopupMenuItem<_AccountAction> entry(_AccountAction value, IconData icon, String label, {Color? color}) =>
        PopupMenuItem(
          value: value,
          height: 42,
          child: Row(
            children: [
              Icon(icon, size: 19, color: color ?? p.muted),
              const SizedBox(width: 12),
              Text(label, style: TextStyle(color: color ?? p.ink, fontWeight: FontWeight.w500, fontSize: 14)),
            ],
          ),
        );

    return PopupMenuButton<_AccountAction>(
      tooltip: WebStrings.account,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 8),
      constraints: const BoxConstraints(minWidth: 260),
      onSelected: (action) => switch (action) {
        _AccountAction.editProfile => context.push(Routes.editProfile),
        _AccountAction.changePassword => context.push(Routes.setPassword),
        _AccountAction.settings => context.go(Routes.settings),
        _AccountAction.logOut => _logOut(context, ref),
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          enabled: false,
          height: 64,
          child: Row(
            children: [
              AvatarImage(url: profile.avatarUrl, name: profile.fullName, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(profile.fullName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.ink, fontWeight: FontWeight.w700, fontSize: 14.5)),
                    if (email != null)
                      Text(email,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        entry(_AccountAction.editProfile, Icons.person_outline_rounded, AppStrings.editProfile),
        entry(_AccountAction.changePassword, Icons.lock_outline_rounded, AppStrings.changePassword),
        entry(_AccountAction.settings, Icons.settings_outlined, AppStrings.settings),
        const PopupMenuDivider(),
        entry(_AccountAction.logOut, Icons.logout_rounded, AppStrings.logout, color: p.danger),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AvatarImage(url: profile.avatarUrl, name: profile.fullName, size: 34),
            if (WebLayout.hasFullSidebar(context)) ...[
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.ink, fontWeight: FontWeight.w700, fontSize: 13.5, height: 1.2),
                    ),
                    Text(
                      // The website is the sports side: customers and workers book as players.
                      AppStrings.roleLabel(switch (profile.role) {
                        UserRole.groundManager || UserRole.admin => profile.role,
                        _ => UserRole.player,
                      }),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.muted, fontSize: 12, height: 1.3),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.expand_more_rounded, size: 18, color: p.muted),
            ],
          ],
        ),
      ),
    );
  }
}
