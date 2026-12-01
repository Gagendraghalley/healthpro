import 'core_routes.dart';

/// Where to send someone opening [uri] instead, or null to let them in.
///
/// - '/' is home for signed-in users and Welcome for visitors.
/// - A module's pages are closed while it's turned off ([moduleKey] not in
///   [enabledModuleKeys]; null while app_modules is still loading).
/// - Someone still on the code their account was made with
///   ([mustChooseCode]) chooses their own before anything else opens.
/// - Someone just signed up with Google ([mustAddPhone]) is asked for their
///   phone once, then goes on to the page they were opening (?next=).
/// - Sign-in pages send signed-in users on (to ?next= when it's one of ours).
///   Back from Google in the apps, the page they left stays open; where
///   they were going waits in [nextAfterSignIn] and goes first.
/// - Signing out ([justSignedOut]) goes to Welcome from any page, public ones
///   too, rather than staying on a service's page or asking to sign in again;
///   so whoever uses this device next isn't sent to the last person's page.
/// - Everything not in [publicPatterns] needs an account: visitors sign in
///   first and come back.
///
/// [pattern] is the matched route's pattern ('/gyms/:id'), so public pages
/// with ids match.
String? guardRoute({
  required Uri uri,
  required String pattern,
  required bool signedIn,
  required Set<String> publicPatterns,
  String? moduleKey,
  Set<String>? enabledModuleKeys,
  bool mustChooseCode = false,
  bool mustAddPhone = false,
  bool justSignedOut = false,
  String? nextAfterSignIn,
}) {
  if (signedIn && mustChooseCode) return uri.path == CoreRoutes.setCode ? null : CoreRoutes.setCode;
  final onward = safeNext(nextAfterSignIn) ?? safeNext(uri.queryParameters['next']) ?? CoreRoutes.home;
  if (signedIn && mustAddPhone && uri.path != CoreRoutes.addPhone) {
    final arriving = uri.path == CoreRoutes.root || uri.path.isEmpty || CoreRoutes.signedOutOnly.contains(pattern);
    return CoreRoutes.addPhoneFor(arriving ? onward : uri.toString());
  }
  final start = signedIn ? CoreRoutes.home : CoreRoutes.welcome;
  if (!signedIn && justSignedOut) return uri.path == CoreRoutes.welcome ? null : CoreRoutes.welcome;
  if (uri.path == CoreRoutes.root || uri.path.isEmpty) return start;
  if (moduleKey != null && enabledModuleKeys != null && !enabledModuleKeys.contains(moduleKey)) return start;
  if (signedIn && CoreRoutes.signedOutOnly.contains(pattern)) return onward;
  if (!signedIn && !publicPatterns.contains(pattern)) return CoreRoutes.signInFor(uri.toString());
  return null;
}

/// Whether the web address carries something other than a page after the '#',
/// such as Supabase's '#error=access_denied&...' when an email link has
/// expired. Pages are '#/...'; the router can't open anything else.
bool hasNonPageFragment(Uri uri) => uri.fragment.isNotEmpty && !uri.fragment.startsWith('/');

/// [next] when it's a page of this app ('/gyms/1'), not another site.
String? safeNext(String? next) =>
    next != null && next.startsWith('/') && !next.startsWith('//') && !next.contains('://') ? next : null;
