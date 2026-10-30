import '../../shared/models/profile.dart';
import '../constants/app_constants.dart';
import 'route_names.dart';

/// Where users start: their home.
const homeRoutes = {Routes.managerHome, Routes.playerHome};

/// A1: the first screen for a user when the app opens or they log in.
/// [profile] is null when nobody is logged in.
String startRouteFor(Profile? profile) {
  if (profile == null) return Routes.welcome;
  // The person who runs a sports venue: their venue.
  if (profile.role == UserRole.groundManager) return Routes.managerHome;
  // Players, and admins (Settings has what's theirs).
  return Routes.playerHome;
}
