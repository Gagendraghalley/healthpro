import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/router/route_names.dart';
import 'package:sports_services/core/router/start_route.dart';
import 'package:sports_services/shared/models/profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Profile profile(String role) => Profile(id: 'user-1', fullName: 'Test', role: role);

  test('logged-out users go to Welcome', () {
    expect(startRouteFor(null), Routes.welcome);
  });

  test('ground managers go to their venue', () {
    expect(startRouteFor(profile(UserRole.groundManager)), Routes.managerHome);
  });

  test('players and admins go to the grounds', () {
    expect(startRouteFor(profile(UserRole.player)), Routes.playerHome);
    expect(startRouteFor(profile(UserRole.admin)), Routes.playerHome);
  });
}
