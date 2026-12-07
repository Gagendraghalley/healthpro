import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:health_pro_core/src/venues/venue_screens.dart';

class _Module extends HealthProModule {
  const _Module();

  @override
  String get key => 'gym_membership';

  @override
  String get name => 'Gym';

  @override
  String get description => '';

  @override
  IconData get icon => Icons.star;
}

const _types = [
  VenueType(key: 'gym', moduleKey: 'gym_membership', name: 'Gym', description: 'Gyms and fitness centres'),
  VenueType(key: 'pool', moduleKey: 'gym_membership', name: 'Swimming Pool', description: 'Pools and lessons', color: 'teal'),
  VenueType(key: 'spa', moduleKey: 'gym_membership', name: 'Hot Stone Bath'),
  VenueType(key: 'off', moduleKey: 'gym_membership', name: 'Turned off', isActive: false),
];

void main() {
  Future<void> open(WidgetTester tester, {required ThemeData theme, required Size size}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: CoreRoutes.registerVenue,
      routes: [
        GoRoute(path: CoreRoutes.root, builder: (_, __) => const Scaffold(body: Text('Start'))),
        GoRoute(path: CoreRoutes.registerVenue, builder: (_, __) => const RegisterVenueScreen()),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        currentUserIdProvider.overrideWith((ref) => null),
        enabledModulesProvider.overrideWith((ref) async => const <HealthProModule>[_Module()]),
        venueTypesProvider.overrideWith((ref) async => _types),
      ],
      child: MaterialApp.router(theme: theme, routerConfig: router),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('Register your organisation: the types in use as cards, on a phone and a computer, in both themes',
      (tester) async {
    for (final (theme, size) in [(AppTheme.light, const Size(390, 844)), (AppTheme.dark, const Size(1440, 1000))]) {
      await open(tester, theme: theme, size: size);
      expect(tester.takeException(), isNull);
      expect(find.text('What kind of organisation do you run?'), findsOneWidget);
      expect(find.text('Checked by the Health Pro team before it goes live'), findsOneWidget);
      expect(find.text('3 types of organisation'), findsOneWidget);
      expect(find.text('Swimming Pool'), findsOneWidget);
      expect(find.text('Hot Stone Bath'), findsOneWidget);
      expect(find.text('Turned off'), findsNothing);
    }
  });

  testWidgets('Register your organisation: Back goes to the start when opened straight from a link', (tester) async {
    await open(tester, theme: AppTheme.light, size: const Size(1440, 1000));
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Start'), findsOneWidget);
  });
}
