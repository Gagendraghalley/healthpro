import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../access/organisation_screens.dart';
import '../access/role_screens.dart';
import '../access/user_screens.dart';
import '../admin/admin_screens.dart';
import '../admin/app_errors_screen.dart';
import '../admin/billing_screen.dart';
import '../admin/app_reviews_screen.dart';
import '../admin/organisation_plans_screen.dart';
import '../admin/subscription_income_screen.dart';
import '../masters/master_screens.dart';
import '../masters/service_catalogue_screens.dart';
import '../masters/service_type_screens.dart';
import '../auth/auth_repository.dart';
import '../auth/auth_screens.dart';
import '../auth/auth_sheet.dart';
import '../auth/code_check.dart';
import '../auth/sign_in_return.dart';
import '../errors/error_reporter.dart';
import '../legal/legal_pages.dart';
import '../module/module_providers.dart';
import '../notifications/notifications_screen.dart';
import '../org_plans/venue_plan_screen.dart';
import '../people/my_qr_screen.dart';
import '../profiles/account_screens.dart';
import '../shell/app_shell.dart';
import '../shell/home_screen.dart';
import '../shell/not_found_screen.dart';
import '../shell/services_screen.dart';
import '../shell/start_page.dart';
import '../theme/welcome_theme.dart';
import '../venues/venue_screens.dart';
import '../venues/venue_staff_screen.dart';
import '../widgets/logo.dart';
import '../widgets/motion.dart';
import '../widgets/open_from_link.dart';
import 'core_routes.dart';
import 'route_guard.dart';

/// A sign-in page, as go_router's own page would be but slid in from the
/// right over the page it was opened from (AuthSheetPage); opened on its own
/// on a computer (the page reloaded), over the Welcome page.
Page<void> _authPage(GoRouterState s, Widget child) => AuthSheetPage<void>(
      key: s.pageKey,
      name: s.name ?? s.path,
      restorationId: s.pageKey.value,
      under: CoreRoutes.welcome,
      location: s.uri.toString(),
      child: child,
    );

/// Signed in with Google: "Signing you in…" with Google's 'G' in the ring,
/// then Login successful with its tick over the page that opens, as signing
/// in with a code shows (CodeCheck). Not with less motion.
void _showGoogleCheck(GlobalKey<NavigatorState> navigatorKey) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final overlay = navigatorKey.currentState?.overlay;
    if (overlay == null || !overlay.mounted || reduceMotion(overlay.context)) return;
    CodeCheck.showAlone(
      overlay,
      title: 'Signing you in…',
      message: 'Checking your Google account securely.',
      mark: Image.asset('assets/auth/google_g.png', package: HealthProLogo.package, width: 20, height: 20),
    ).letIn(title: 'Login successful', message: 'Welcome back. Taking you in…');
  });
}

/// The app's router: the core's pages and every registered module's. Hash
/// URLs on the web (/#/gyms), so links work on any static host.
final appRouterProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authRepositoryProvider);
  final modules = ref.watch(registeredModulesProvider);
  final refresh = _RouterRefresh(auth.changes);
  ref.onDispose(refresh.dispose);
  ref.listen(
    enabledModulesProvider,
    (_, next) => refresh.enabledKeys = next.valueOrNull?.map((m) => m.key).toSet(),
    fireImmediately: true,
  );

  final publicPatterns = {...CoreRoutes.publicPaths, for (final m in modules) ...m.publicPaths};

  // A page opened with push shows in the address too, so a reload or a
  // copied link opens that page rather than the one under it.
  GoRouter.optionURLReflectsImperativeAPIs = true;

  // Signed in at the last redirect: a page that finds them signed out now
  // has just seen them sign out.
  var wasSignedIn = auth.isLoggedIn;

  // Supabase.initialize has already read a sign-in's result; one that failed
  // (an account that's turned off, Google cancelled, an old email link) stays
  // in the address ('?error=...', '#error=...'). The sign-in page says why
  // (SignInReturn); with no page after the '#', the app starts there.
  final startedWithoutPage = kIsWeb && hasNonPageFragment(Uri.base);
  SignInReturn.capture();

  final navigatorKey = GlobalKey<NavigatorState>();
  final router = GoRouter(
    navigatorKey: navigatorKey,
    initialLocation: SignInReturn.hasError ? CoreRoutes.signIn : CoreRoutes.root,
    overridePlatformDefaultLocation: startedWithoutPage,
    refreshListenable: refresh,
    redirect: (context, state) {
      String? moduleKey;
      for (final m in modules) {
        if (m.ownsPath(state.uri.path)) moduleKey = m.key;
      }
      final signedIn = auth.isLoggedIn;
      final justSignedOut = wasSignedIn && !signedIn;
      wasSignedIn = signedIn;
      // Just back from Google, signed in: the code's check plays over the page they go to.
      if (signedIn && SignInReturn.takeGoogle()) _showGoogleCheck(navigatorKey);
      return guardRoute(
        uri: state.uri,
        pattern: state.fullPath ?? state.uri.path,
        signedIn: signedIn,
        publicPatterns: publicPatterns,
        moduleKey: moduleKey,
        enabledModuleKeys: refresh.enabledKeys,
        mustChooseCode: auth.mustChooseCode,
        mustAddPhone: auth.mustAddPhone,
        justSignedOut: justSignedOut,
        nextAfterSignIn: signedIn ? auth.takeNextAfterGoogle() : null,
      );
    },
    errorBuilder: (context, state) => const NotFoundScreen(),
    routes: [
      GoRoute(path: CoreRoutes.root, builder: (_, __) => const NotFoundScreen()),
      // The pages outside the shell build themselves up as they open, as the
      // shell's do (PageReveal); the sign-in panels slide in on their own. The
      // Welcome page does it itself, once its splash has gone.
      GoRoute(path: CoreRoutes.welcome, builder: (_, __) => const WelcomeScreen()),
      // A panel over the page they were opened from (AuthSheetPage).
      GoRoute(
        path: CoreRoutes.signIn,
        pageBuilder: (_, s) => _authPage(s, SignInScreen(next: safeNext(s.uri.queryParameters['next']))),
      ),
      GoRoute(
        path: CoreRoutes.signUp,
        pageBuilder: (_, s) => _authPage(s, SignUpScreen(next: safeNext(s.uri.queryParameters['next']))),
      ),
      GoRoute(path: CoreRoutes.verify, pageBuilder: (_, s) => _authPage(s, const VerifyCodeScreen())),
      GoRoute(
        path: CoreRoutes.setCode,
        builder: (_, s) =>
            PageReveal(child: WelcomeTheme(child: SetCodeScreen(next: safeNext(s.uri.queryParameters['next'])))),
      ),
      GoRoute(
        path: CoreRoutes.addPhone,
        builder: (_, s) =>
            PageReveal(child: WelcomeTheme(child: AddPhoneScreen(next: safeNext(s.uri.queryParameters['next'])))),
      ),
      GoRoute(path: CoreRoutes.privacy, builder: (_, __) => const PageReveal(child: PrivacyPolicyScreen())),
      GoRoute(path: CoreRoutes.terms, builder: (_, __) => const PageReveal(child: TermsScreen())),
      // Signed in, in the platform's frame: its menu of services stays while
      // the page beside it changes.
      ShellRoute(
        builder: (_, state, child) => AppShell(location: state.uri.path, child: child),
        routes: [
          // The super admin's; anyone else goes on to their own first page.
          GoRoute(path: CoreRoutes.home, builder: (_, __) => const PlatformPage(child: HomeScreen())),
          GoRoute(path: CoreRoutes.services, builder: (_, __) => const PlatformPage(child: ServicesScreen())),
          GoRoute(path: CoreRoutes.account, builder: (_, __) => const AccountScreen()),
          GoRoute(path: CoreRoutes.editProfile, builder: (_, __) => const EditProfileScreen()),
          GoRoute(path: CoreRoutes.notifications, builder: (_, __) => const NotificationsScreen()),
          GoRoute(path: CoreRoutes.myQr, builder: (_, __) => const MyQrScreen()),
          GoRoute(path: CoreRoutes.registerVenue, builder: (_, s) => RegisterVenueScreen(planId: s.uri.queryParameters['plan'])),
          GoRoute(
            path: CoreRoutes.registerVenueForm,
            builder: (_, s) => VenueFormScreen(type: s.pathParameters['type'], planId: s.uri.queryParameters['plan']),
          ),
          GoRoute(path: CoreRoutes.manage, builder: (_, __) => const MyVenuesScreen()),
          GoRoute(path: CoreRoutes.venueManage, builder: (_, s) => VenueManageScreen(venueId: s.pathParameters['id']!)),
          GoRoute(path: CoreRoutes.editVenue, builder: (_, s) => VenueFormScreen(venueId: s.pathParameters['id'])),
          GoRoute(
              path: CoreRoutes.venueStaff,
              builder: (_, s) => VenueStaffScreen(venueId: s.pathParameters['id']!, openId: s.uri.queryParameters[openParam])),
          GoRoute(path: CoreRoutes.venueRoles, builder: (_, s) => VenueRolesScreen(venueId: s.pathParameters['id']!)),
          GoRoute(path: CoreRoutes.venuePlan, builder: (_, s) => VenuePlanScreen(venueId: s.pathParameters['id']!)),
          // Before ':roleId', so 'new' isn't taken for a role's id.
          GoRoute(
            path: CoreRoutes.venueRoleNew,
            builder: (_, s) => VenueRoleEditorScreen(venueId: s.pathParameters['id']!),
          ),
          GoRoute(
            path: CoreRoutes.venueRole,
            builder: (_, s) => VenueRoleEditorScreen(venueId: s.pathParameters['id']!, roleId: s.pathParameters['roleId']),
          ),
          GoRoute(path: CoreRoutes.admin, builder: (_, __) => const AdminScreen()),
          GoRoute(path: CoreRoutes.adminVenues, builder: (_, __) => const AdminVenuesScreen()),
          GoRoute(path: CoreRoutes.adminModules, builder: (_, __) => const AdminModulesScreen()),
          GoRoute(
            path: CoreRoutes.adminUsers,
            builder: (_, s) => AdminUsersScreen(organisationId: s.uri.queryParameters['org']),
          ),
          GoRoute(path: CoreRoutes.adminUser, builder: (_, s) => AdminUserScreen(userId: s.pathParameters['id']!)),
          GoRoute(
            path: CoreRoutes.adminRoles,
            builder: (_, s) => AdminRolesScreen(organisationId: s.uri.queryParameters['org']),
          ),
          // Before ':id', so 'new' isn't taken for a role's id.
          GoRoute(
            path: CoreRoutes.adminRoleNew,
            builder: (_, s) =>
                RoleEditorScreen(scope: s.uri.queryParameters['scope'], organisationId: s.uri.queryParameters['org']),
          ),
          GoRoute(
            path: CoreRoutes.adminRole,
            builder: (_, s) =>
                RoleEditorScreen(roleId: s.pathParameters['id'], organisationId: s.uri.queryParameters['org']),
          ),
          GoRoute(path: CoreRoutes.adminMasters, builder: (_, __) => const AdminMastersScreen()),
          GoRoute(path: CoreRoutes.adminServiceTypes, builder: (_, __) => const ServiceTypesScreen()),
          GoRoute(path: CoreRoutes.adminServicesOffered, builder: (_, __) => const ServicesOfferedScreen()),
          GoRoute(path: CoreRoutes.adminOrganisations, builder: (_, __) => const AdminOrganisationsScreen()),
          GoRoute(
            path: CoreRoutes.adminOrganisation,
            builder: (_, s) => AdminOrganisationScreen(organisationId: s.pathParameters['id']!),
          ),
          GoRoute(path: CoreRoutes.adminErrors, builder: (_, __) => const AdminErrorsScreen()),
          GoRoute(path: CoreRoutes.adminReviews, builder: (_, __) => const AdminAppReviewsScreen()),
          GoRoute(path: CoreRoutes.adminPlans, builder: (_, __) => const AdminOrganisationPlansScreen()),
          GoRoute(path: CoreRoutes.adminIncome, builder: (_, __) => const AdminSubscriptionIncomeScreen()),
          GoRoute(path: CoreRoutes.adminBilling, builder: (_, __) => const AdminBillingScreen()),
          for (final m in modules) ...m.routes,
        ],
      ),
      for (final m in modules) ...m.fullScreenRoutes,
    ],
  );
  // An error report says which page it happened on: its path only.
  ErrorReporter.currentPage = () => router.routerDelegate.currentConfiguration.uri.path;
  return router;
});

/// Tells the router to check its redirect again: on every sign-in and
/// sign-out, and when the enabled modules change.
class _RouterRefresh extends ChangeNotifier {
  _RouterRefresh(Stream<void> authChanges) {
    _subscription = authChanges.listen((_) => notifyListeners());
  }

  late final StreamSubscription<void> _subscription;
  Set<String>? _enabledKeys;

  Set<String>? get enabledKeys => _enabledKeys;
  set enabledKeys(Set<String>? keys) {
    if (setEquals(keys, _enabledKeys)) return;
    _enabledKeys = keys;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
