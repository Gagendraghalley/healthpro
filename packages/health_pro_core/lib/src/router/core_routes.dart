import '../widgets/open_from_link.dart';

/// The core's pages. Modules add their own (HealthProModule.routes).
abstract final class CoreRoutes {
  static const root = '/';

  // Signing in: one account for the website and the apps.
  static const welcome = '/welcome';
  static const signIn = '/sign-in';
  static const signUp = '/sign-up';
  static const verify = '/verify';
  static const setCode = '/set-code';

  /// Once, after signing up with Google (which doesn't share a phone number).
  static const addPhone = '/add-phone';

  /// How Health Pro looks after people's data, and the rules for using it:
  /// open to everyone, signed in or not (the app stores link to them).
  static const privacy = '/privacy';
  static const terms = '/terms';

  /// The platform's Overview, and every service on it.
  static const home = '/home';
  static const services = '/services';
  static const account = '/account';
  static const editProfile = '/account/edit';
  static const notifications = '/notifications';

  /// The signed-in person's Health Pro QR code, for the front desk of any
  /// gym. Where members and trainers start.
  static const myQr = '/my-qr';

  // Venues: registering one (any type a module serves) and running it.
  static const registerVenue = '/register-venue';
  static const registerVenueForm = '/register-venue/:type';
  static const manage = '/manage';
  static const venueManage = '/manage/:id';
  static const editVenue = '/manage/:id/edit';
  static const venueStaff = '/manage/:id/staff';

  /// The venue's organisation's roles, and what each may do there.
  static const venueRoles = '/manage/:id/roles';

  /// The venue's organisation's plan and invoices, for its owners.
  static const venuePlan = '/manage/:id/plan';
  static const venueRoleNew = '/manage/:id/roles/new';
  static const venueRole = '/manage/:id/roles/:roleId';

  // The Health Pro team.
  static const admin = '/admin';
  static const adminVenues = '/admin/venues';
  static const adminModules = '/admin/modules';
  static const adminUsers = '/admin/users';
  static const adminUser = '/admin/users/:id';
  static const adminRoles = '/admin/roles';
  static const adminRoleNew = '/admin/roles/new';
  static const adminRole = '/admin/roles/:id';
  static const adminMasters = '/admin/masters';

  /// The kinds of service on Health Pro (Gym, Swimming Pool...).
  static const adminServiceTypes = '/admin/service-types';

  /// The groups of services organisations offer and who offers what.
  static const adminServicesOffered = '/admin/services-offered';
  static const adminOrganisations = '/admin/organisations';
  static const adminOrganisation = '/admin/organisations/:id';

  /// Errors the app hit on people's phones and browsers.
  static const adminErrors = '/admin/errors';

  /// Members' reviews of Health Pro, to show on the welcome page or hide.
  static const adminReviews = '/admin/reviews';

  /// What Health Pro offers organisations, as the Welcome page shows it.
  static const adminPlans = '/admin/plans';

  /// What organisations paid Health Pro for their plans, split 80/20.
  static const adminIncome = '/admin/income';

  /// Each organisation's plan, where it stands, and its invoices.
  static const adminBilling = '/admin/billing';

  static String adminUserFor(String id) => '/admin/users/$id';

  /// Users: everyone, or the people who work at [organisation]'s venues.
  static String adminUsersFor(String? organisation) =>
      organisation == null ? adminUsers : '$adminUsers?org=$organisation';

  /// Roles and permissions: Health Pro-wide, or as [organisation] has them.
  static String adminRolesFor(String? organisation) =>
      organisation == null ? adminRoles : '$adminRoles?org=$organisation';

  /// A role; for an organisation, as it has the role.
  static String adminRoleFor(String id, {String? organisation}) =>
      organisation == null ? '/admin/roles/$id' : '/admin/roles/$id?org=$organisation';

  /// A new role of [scope]; with [organisation], that organisation's own.
  static String adminRoleNewFor(String scope, {String? organisation}) =>
      '$adminRoleNew?scope=$scope${organisation == null ? '' : '&org=$organisation'}';

  static String adminOrganisationFor(String id) => '/admin/organisations/$id';

  /// Register a place of [type]; [plan] chosen already (from the Welcome page's plans).
  static String registerVenueFor(String type, {String? plan}) =>
      plan == null ? '/register-venue/$type' : '/register-venue/$type?plan=${Uri.encodeQueryComponent(plan)}';

  /// Register your organisation, with [plan] chosen already.
  static String registerVenueWithPlan(String plan) => '$registerVenue?plan=${Uri.encodeQueryComponent(plan)}';
  static String venueManageFor(String id) => '/manage/$id';
  static String editVenueFor(String id) => '/manage/$id/edit';
  /// With [open], that person (by user id) opens.
  static String venueStaffFor(String id, {String? open}) => withOpen('/manage/$id/staff', open);
  static String venueRolesFor(String id) => '/manage/$id/roles';
  static String venuePlanFor(String id) => '/manage/$id/plan';
  static String venueRoleNewFor(String id) => '/manage/$id/roles/new';
  static String venueRoleFor(String id, String roleId) => '/manage/$id/roles/$roleId';

  static String signInFor(String next) => '$signIn?next=${Uri.encodeComponent(next)}';
  static String addPhoneFor(String next) => next == home ? addPhone : '$addPhone?next=${Uri.encodeComponent(next)}';
  static String signUpFor(String? next) => next == null ? signUp : '$signUp?next=${Uri.encodeComponent(next)}';

  /// Pages visitors can open without an account.
  static const publicPaths = {welcome, signIn, signUp, verify, registerVenue, privacy, terms};

  /// Pages only for visitors: signed-in users go on to their page.
  static const signedOutOnly = {welcome, signIn, signUp};

  /// Pages outside the app, always light: dark is for inside it only
  /// (themeModeProvider, HealthProApp).
  static const alwaysLight = {welcome, signIn, signUp, verify, setCode, addPhone, privacy, terms};
}
