import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/router/route_names.dart';
import '../features/auth/data/auth_repository.dart';
import 'web_auth_frame.dart';
import 'web_layout.dart';
import 'web_mobile_frame.dart';
import 'web_public_frame.dart';
import 'web_sidebar.dart';

/// On the web, every page opens inside [WebShell]; elsewhere [routes] are
/// left as they are, so the phone apps don't change.
List<RouteBase> webShellRoutes(List<RouteBase> routes) => kIsWeb
    ? [ShellRoute(builder: (context, state, child) => WebShell(state: state, child: child), routes: routes)]
    : routes;

/// The frame around the page [child] in a wide browser window, picked by
/// where the page is:
/// - log in and sign-up: the brand on the left, the form on the right;
/// - grounds and tournaments for visitors: a bar across the top with
///   Log in and Get started;
/// - everything once logged in: the sidebar, and the page beside it.
/// A narrow window gets the page as on a phone, with the sidebar's places
/// along the bottom once logged in (WebMobileFrame); the splash, the page alone.
class WebShell extends ConsumerWidget {
  final GoRouterState state;
  final Widget child;

  const WebShell({super.key, required this.state, required this.child});

  /// The pages of logging in, which open in [WebAuthFrame]. Welcome is a
  /// landing page of its own (WebWelcomePage).
  static const _authPages = {Routes.login, Routes.verifyOtp, Routes.deactivated};

  /// Forms and short pages, which read best narrow.
  static const _formPages = {
    Routes.workerSetup,
    Routes.workerServices,
    Routes.workerVerification,
    Routes.workerPending,
    Routes.writeReview,
    Routes.reportWorker,
    Routes.requestJob,
    Routes.writeVenueReview,
    Routes.addVenue,
    Routes.editVenue,
    Routes.bookGround,
    Routes.registerTeam,
    Routes.addTournament,
    Routes.editTournament,
    Routes.matchResult,
    Routes.notifications,
  };

  /// Lists of cards, which show as a grid; and pages with a panel beside
  /// their content (a ground's timings beside the week at a glance,
  /// settings and the profile beside who's logged in, a new password
  /// beside its checks).
  static const _gridPages = {
    Routes.venueTimings,
    Routes.settings,
    Routes.editProfile,
    Routes.setPassword,
    Routes.customerHome,
    Routes.playerHome,
    Routes.grounds,
    Routes.searchGrounds,
    Routes.workerList,
    Routes.searchWorkers,
    Routes.savedWorkers,
    Routes.tournaments,
    Routes.adminVenues,
    Routes.users,
    Routes.adminBilling,
    Routes.reports,
    Routes.myBookings,
    Routes.venueBookings,
    Routes.venueRecords,
    Routes.venueInventory,
    Routes.venueTournaments,
    Routes.tournamentEntries,
  };

  static double _widthFor(String pattern) => _formPages.contains(pattern)
      ? WebLayout.formWidth
      : _gridPages.contains(pattern)
          ? WebLayout.gridWidth
          : WebLayout.pageWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pattern = state.fullPath ?? state.uri.path;
    if (pattern == Routes.splash || pattern == Routes.welcome) return child;

    final auth = ref.watch(authRepositoryProvider);
    // A new account sets its first password as part of signing up.
    final loggingIn = _authPages.contains(pattern) || (pattern == Routes.setPassword && !auth.hasPassword);

    // A phone's browser: the app's screens, with the sidebar's places along
    // the bottom once logged in (WebMobileFrame).
    if (!WebLayout.isWide(context)) {
      return auth.isLoggedIn && !loggingIn ? WebMobileFrame(path: state.uri.path, child: child) : child;
    }

    if (loggingIn) return WebAuthFrame(child: child);

    final page = _PageWidth(maxWidth: _widthFor(pattern), child: child);
    final path = state.uri.path;
    return auth.isLoggedIn ? WebAppFrame(path: path, child: page) : WebPublicFrame(path: path, child: page);
  }
}

/// The page, centred, no wider than [maxWidth].
class _PageWidth extends StatelessWidget {
  final double maxWidth;
  final Widget child;

  const _PageWidth({required this.maxWidth, required this.child});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: WebLayout.pageGutter),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child),
        ),
      ),
    );
  }
}

/// What the pages inside a web frame need to know about it: [title], the
/// sidebar's name for the page (for the home screens' headers, which show
/// the logo on a phone), and whether the frame already has the bell and
/// Settings ([hasShortcuts]), so the pages' headers needn't.
class WebShellScope extends InheritedWidget {
  final String? title;
  final bool hasShortcuts;

  const WebShellScope({super.key, required this.title, required this.hasShortcuts, required super.child});

  static WebShellScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<WebShellScope>();

  /// The frame shows the bell and Settings itself.
  static bool hasShortcutsOf(BuildContext context) => kIsWeb && (maybeOf(context)?.hasShortcuts ?? false);

  @override
  bool updateShouldNotify(WebShellScope oldWidget) =>
      oldWidget.title != title || oldWidget.hasShortcuts != hasShortcuts;
}
