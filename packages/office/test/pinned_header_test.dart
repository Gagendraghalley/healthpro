import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:office/office.dart';
import 'package:office/src/screens/asset_screens.dart';

// In the app's own frame (the menu beside it, tabs in its bar) a table's
// column names stay whole under the bar.

const _id = '11111111-2222-3333-4444-555555555555';

void main() {
  for (final size in const [Size(1440, 800), Size(1300, 700)]) {
    testWidgets('the asset register at ${size.width}: its column names stay under the tabs', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final venue = Venue.fromJson({
        'id': _id, 'type': 'gym', 'name': 'Peak Fitness', 'dzongkhag': 'Thimphu', 'verification_status': 'verified',
        'created_at': '2026-11-01T00:00:00Z', 'organisation_id': 'o',
      });
      final path = OfficeRoutes.assetsFor(_id);
      final router = GoRouter(initialLocation: path, routes: [
        ShellRoute(
          builder: (_, state, child) => AppShell(location: state.uri.path, child: child),
          routes: [GoRoute(path: path, builder: (_, __) => const AssetsScreen(venueId: _id))],
        ),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          currentUserIdProvider.overrideWithValue('u1'),
          currentEmailProvider.overrideWithValue('pema@sportshub.bt'),
          myProfileProvider.overrideWith((ref) async => Profile.fromJson({'id': 'u1', 'full_name': 'Pema Dorji'})),
          myAccessProvider.overrideWith((ref) async => const PlatformAccess(isSuperAdmin: false, isActive: true, permissions: {})),
          enabledModulesProvider.overrideWith((ref) async => const [OfficeModule()]),
          pendingVenuesProvider.overrideWith((ref) async => const []),
          unreadCountProvider.overrideWithValue(0),
          myVenuesProvider.overrideWith((ref) async => [MyVenue(venue, VenueRole.owner, organisationName: 'Peak Fitness')]),
          assetsProvider.overrideWith((ref, _) async =>
              [for (var n = 1; n <= 40; n++) Asset(id: '$n', venueId: _id, name: 'Treadmill $n', category: AssetCategory.equipment, unitCost: 45000)]),
        ],
        child: MaterialApp.router(debugShowCheckedModeBanner: false, theme: AppTheme.light, routerConfig: router),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(PageTabs), findsOneWidget);
      final names = find.text('ASSET');
      final page = tester.stateList<ScrollableState>(find.ancestor(of: find.textContaining('What Peak Fitness owns'), matching: find.byType(Scrollable))).firstWhere((s) => s.position.axis == Axis.vertical);
      // Twice: the page's end is known once its table is built.
      for (var n = 0; n < 2; n++) {
        page.position.jumpTo(page.position.maxScrollExtent);
        await tester.pumpAndSettle();
      }
      final bar = tester.getBottomLeft(find.byType(PageTabs)).dy;
      expect(tester.getTopLeft(find.text('Treadmill 1')).dy, lessThan(bar), reason: 'scrolled past the first');
      expect(tester.getTopLeft(names).dy, inInclusiveRange(bar + 8, bar + 24));
      expect(tester.takeException(), isNull);
    });
  }
}
