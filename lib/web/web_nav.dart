import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';
import '../core/router/route_names.dart';
import '../core/strings/app_strings.dart';
import '../features/grounds/widgets/sport_icon.dart';
import '../shared/models/profile.dart';
import '../shared/models/venue.dart';
import 'web_strings.dart';

/// One place in the sidebar. [also]: other pages under it, so it stays
/// lit on them (a venue's page under Sports grounds). [short]: its name on
/// a phone's bottom bar (WebMobileFrame), where a long one doesn't fit.
class WebNavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final String? short;
  final String route;
  final List<String> also;

  const WebNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.route,
    this.short,
    this.also = const [],
  });

  String get shortLabel => short ?? label;

  /// How closely [path] belongs here: the length of the route it's under,
  /// or -1 when it isn't. The closest item is the one lit.
  int matchLength(String path) {
    var best = -1;
    for (final route in [route, ...also]) {
      if ((path == route || path.startsWith('$route/')) && route.length > best) best = route.length;
    }
    return best;
  }
}

/// A group of [items] under an optional [title].
class WebNavSection {
  final String? title;
  final List<WebNavItem> items;

  const WebNavSection({this.title, required this.items});
}

/// What the sidebar offers [profile]: the sports side of Kuzu Help, as the
/// website is (WebLayout.sportsOnly). A venue manager runs their venue (and
/// gets its pages too when they have one, [venues]); everyone else books
/// grounds and follows the tournaments, as a player does; admins also get
/// the admin pages for venues and accounts.
List<WebNavSection> webNavFor(Profile profile, {List<Venue> venues = const []}) {
  if (profile.role == UserRole.groundManager) {
    final venue = venues.length == 1 ? venues.single : null;
    return [
      const WebNavSection(items: [
        WebNavItem(
          icon: Icons.stadium_outlined,
          activeIcon: Icons.stadium_rounded,
          label: AppStrings.myVenues,
          route: Routes.managerHome,
        ),
      ]),
      if (venue != null)
        WebNavSection(title: WebStrings.venueSection, items: [
          WebNavItem(
            icon: Icons.calendar_month_outlined,
            activeIcon: Icons.calendar_month_rounded,
            label: AppStrings.bookings,
            route: Routes.venueBookingsFor(venue.id),
          ),
          WebNavItem(
            icon: Icons.history_rounded,
            activeIcon: Icons.history_rounded,
            label: AppStrings.bookingRecords,
            short: WebStrings.records,
            route: Routes.venueRecordsFor(venue.id),
          ),
          WebNavItem(
            icon: Icons.payments_outlined,
            activeIcon: Icons.payments_rounded,
            label: AppStrings.income,
            route: Routes.venueIncomeFor(venue.id),
          ),
          if (venue.hostsTournaments)
            WebNavItem(
              icon: Icons.emoji_events_outlined,
              activeIcon: Icons.emoji_events_rounded,
              label: AppStrings.tournaments,
              route: Routes.venueTournamentsFor(venue.id),
            ),
          WebNavItem(
            icon: Icons.handshake_outlined,
            activeIcon: Icons.handshake_rounded,
            label: AppStrings.opponents,
            route: Routes.venueOpponentsFor(venue.id),
          ),
          WebNavItem(
            icon: Icons.inventory_2_outlined,
            activeIcon: Icons.inventory_2_rounded,
            label: AppStrings.inventory,
            route: Routes.venueInventoryFor(venue.id),
          ),
          WebNavItem(
            icon: Icons.workspace_premium_outlined,
            activeIcon: Icons.workspace_premium_rounded,
            label: AppStrings.subscription,
            route: Routes.venueSubscriptionFor(venue.id),
          ),
        ]),
    ];
  }

  return [
    const WebNavSection(items: [
      WebNavItem(
        icon: Icons.space_dashboard_outlined,
        activeIcon: Icons.space_dashboard_rounded,
        label: AppStrings.home,
        route: Routes.playerHome,
      ),
      WebNavItem(
        icon: anySportIcon,
        activeIcon: anySportIcon,
        label: AppStrings.sportsGrounds,
        short: WebStrings.navGrounds,
        route: Routes.grounds,
      ),
      WebNavItem(
        icon: Icons.event_available_outlined,
        activeIcon: Icons.event_available_rounded,
        label: AppStrings.myBookings,
        route: Routes.myBookings,
      ),
      WebNavItem(
        icon: Icons.nights_stay_outlined,
        activeIcon: Icons.nights_stay_rounded,
        label: AppStrings.playTonight,
        route: Routes.playTonight,
      ),
      WebNavItem(
        icon: Icons.handshake_outlined,
        activeIcon: Icons.handshake_rounded,
        label: AppStrings.findMatch,
        route: Routes.findMatch,
      ),
      WebNavItem(
        icon: Icons.emoji_events_outlined,
        activeIcon: Icons.emoji_events_rounded,
        label: AppStrings.tournaments,
        route: Routes.tournaments,
      ),
    ]),
    if (profile.role == UserRole.admin)
      const WebNavSection(title: WebStrings.adminSection, items: [
        WebNavItem(
          icon: Icons.stadium_outlined,
          activeIcon: Icons.stadium_rounded,
          label: WebStrings.venues,
          route: Routes.adminVenues,
          also: ['/venues'],
        ),
        WebNavItem(
          icon: Icons.receipt_long_outlined,
          activeIcon: Icons.receipt_long_rounded,
          label: AppStrings.billing,
          route: Routes.adminBilling,
        ),
        WebNavItem(
          icon: Icons.campaign_outlined,
          activeIcon: Icons.campaign_rounded,
          label: AppStrings.contactActivity,
          short: WebStrings.navContacts,
          route: Routes.contactActivity,
        ),
        WebNavItem(
          icon: Icons.manage_accounts_outlined,
          activeIcon: Icons.manage_accounts_rounded,
          label: AppStrings.users,
          route: Routes.users,
        ),
      ]),
  ];
}

/// Notifications and Settings, at the foot of every sidebar.
const webNavFooter = [
  WebNavItem(
    icon: Icons.notifications_outlined,
    activeIcon: Icons.notifications_rounded,
    label: AppStrings.notifications,
    route: Routes.notifications,
  ),
  WebNavItem(
    icon: Icons.settings_outlined,
    activeIcon: Icons.settings_rounded,
    label: AppStrings.settings,
    route: Routes.settings,
  ),
];

/// The page [path] is on, as the sidebar names it; null when none matches.
WebNavItem? webNavItemFor(String path, List<WebNavSection> sections) {
  WebNavItem? best;
  var bestLength = -1;
  for (final item in [for (final s in sections) ...s.items, ...webNavFooter]) {
    final length = item.matchLength(path);
    if (length > bestLength) {
      best = item;
      bestLength = length;
    }
  }
  return best;
}
