import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/constants/app_constants.dart';
import '../core/strings/app_strings.dart';
import '../core/theme/app_tokens.dart';
import '../features/auth/providers/auth_providers.dart';
import '../features/grounds/providers/venue_providers.dart';
import '../features/notifications/providers/notification_providers.dart';
import '../features/profile/providers/profile_providers.dart';
import '../shared/models/profile.dart';
import '../shared/widgets/avatar_image.dart';
import '../shared/widgets/confirm_dialog.dart';
import 'web_nav.dart';
import 'web_strings.dart';

/// Logged in, in a phone's browser: the app's screens ([child]), with the
/// sidebar's places (webNavFor) along the bottom, as phones have them. The
/// first four are there to tap; Menu opens all of them, with Notifications,
/// Settings, the account and Log out. The bar shows on those places
/// themselves ([path]), not on the pages opened from them (a booking's form),
/// nor while the keyboard is up.
class WebMobileFrame extends ConsumerWidget {
  final String path;
  final Widget child;

  const WebMobileFrame({super.key, required this.path, required this.child});

  /// How many places the bar has room for, before Menu.
  static const _onBar = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final profile = ref.watch(myProfileProvider).valueOrNull;
    final venues =
        profile?.role == UserRole.groundManager ? ref.watch(myVenuesProvider).valueOrNull ?? const [] : const <Never>[];
    final sections = profile == null ? const <WebNavSection>[] : webNavFor(profile, venues: venues);
    final items = [for (final section in sections) ...section.items];
    final onBar = items.take(_onBar).toList();
    final atPlace = [...items, ...webNavFooter].any((item) => item.route == path);
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final showBar = profile != null && atPlace && !typing;

    final current = webNavItemFor(path, sections);
    final index = onBar.indexWhere((item) => item.route == current?.route);
    final unread = ref.watch(unreadNotificationCountProvider);

    return Material(
      color: p.canvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            // The bar keeps the phone's bottom edge clear itself.
            child: MediaQuery.removePadding(context: context, removeBottom: showBar, child: child),
          ),
          if (showBar)
            DecoratedBox(
              decoration: BoxDecoration(
                color: p.surface,
                border: Border(top: BorderSide(color: p.line)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: p.isDark ? 0.3 : 0.05),
                    blurRadius: 16,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: NavigationBarTheme(
                data: NavigationBarThemeData(
                  height: 66,
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  indicatorColor: p.brandTint,
                  labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                  labelTextStyle: WidgetStateProperty.resolveWith(
                    (states) => TextStyle(
                      fontSize: 11.5,
                      fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
                      color: states.contains(WidgetState.selected) ? p.onBrandTint : p.muted,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  iconTheme: WidgetStateProperty.resolveWith(
                    (states) => IconThemeData(
                      size: 23,
                      color: states.contains(WidgetState.selected) ? p.brand : p.muted,
                    ),
                  ),
                ),
                child: NavigationBar(
                  // Somewhere only Menu lists: Menu is lit.
                  selectedIndex: index >= 0 ? index : onBar.length,
                  onDestinationSelected: (i) => i < onBar.length
                      ? context.go(onBar[i].route)
                      : _openMenu(context, sections: sections, current: current, profile: profile),
                  destinations: [
                    for (final item in onBar)
                      NavigationDestination(
                        icon: Icon(item.icon),
                        selectedIcon: Icon(item.activeIcon),
                        label: item.shortLabel,
                        tooltip: item.label,
                      ),
                    NavigationDestination(
                      icon: Badge(isLabelVisible: unread > 0, smallSize: 8, child: const Icon(Icons.menu_rounded)),
                      label: WebStrings.menu,
                      tooltip: WebStrings.menu,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _openMenu(
    BuildContext context, {
    required List<WebNavSection> sections,
    required WebNavItem? current,
    required Profile? profile,
  }) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _Menu(sections: sections, current: current, profile: profile),
    );
  }
}

/// Every place the sidebar has, by its sections, then Notifications and
/// Settings, under the account; Log out at the foot.
class _Menu extends ConsumerWidget {
  final List<WebNavSection> sections;
  final WebNavItem? current;
  final Profile? profile;

  const _Menu({required this.sections, required this.current, required this.profile});

  Future<void> _logOut(BuildContext context, WidgetRef ref) async {
    final ok = await confirm(context, title: AppStrings.logoutConfirm, confirmLabel: AppStrings.logout);
    if (!ok || !context.mounted) return;
    // Read before the sheet closes: it can't be read from after.
    final actions = ref.read(authActionsProvider);
    Navigator.pop(context);
    try {
      await actions.signOut();
    } catch (_) {
      // The router moves on by itself once logged out; nothing else to do here.
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final profile = this.profile;
    final unread = ref.watch(unreadNotificationCountProvider);

    void go(String route) {
      Navigator.pop(context);
      context.go(route);
    }

    Widget tile(WebNavItem item, {Widget? trailing}) {
      final selected = item.route == current?.route;
      return ListTile(
        selected: selected,
        selectedTileColor: p.brandTint,
        selectedColor: p.onBrandTint,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
        leading: Icon(selected ? item.activeIcon : item.icon, color: selected ? p.brand : p.muted),
        title: Text(item.label, style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.w600)),
        trailing: trailing,
        onTap: () => go(item.route),
      );
    }

    Widget heading(String title) => Padding(
          padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, Space.xxs),
          child: Text(
            title.toUpperCase(),
            style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.9),
          ),
        );

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.sm, 0, Space.sm, Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (profile != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.sm),
                child: Row(
                  children: [
                    AvatarImage(url: profile.avatarUrl, name: profile.fullName, size: 44),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile.fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.ink, fontSize: 16, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            // The website is the sports side: customers and workers book as players.
                            AppStrings.roleLabel(switch (profile.role) {
                              UserRole.groundManager || UserRole.admin => profile.role,
                              _ => UserRole.player,
                            }),
                            style: TextStyle(color: p.muted, fontSize: 13.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            Divider(height: 1, color: p.line),
            for (final section in sections) ...[
              if (section.title case final title?) heading(title) else const SizedBox(height: Space.xs),
              for (final item in section.items) tile(item),
            ],
            const SizedBox(height: Space.xs),
            Divider(height: 1, color: p.line),
            const SizedBox(height: Space.xs),
            tile(
              webNavFooter[0],
              trailing: unread > 0
                  ? Badge(
                      label: Text(unread > 9 ? '9+' : '$unread'),
                      backgroundColor: p.brand,
                      textColor: p.onBrand,
                    )
                  : null,
            ),
            tile(webNavFooter[1]),
            ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
              leading: Icon(Icons.logout_rounded, color: p.danger),
              title: Text(AppStrings.logout, style: TextStyle(color: p.danger, fontWeight: FontWeight.w600)),
              onTap: () => _logOut(context, ref),
            ),
          ],
        ),
      ),
    );
  }
}
