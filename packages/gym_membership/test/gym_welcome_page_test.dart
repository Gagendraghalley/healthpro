import 'dart:async';
import 'dart:math' as math;
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gym_membership/gym_membership.dart';
import 'package:gym_membership/src/screens/public_screens.dart';
import 'package:gym_membership/src/welcome/bhutan_map_data.dart';
import 'package:gym_membership/src/welcome/gym_welcome_page.dart';
import 'package:gym_membership/src/welcome/town_map.dart';
import 'package:gym_membership/src/widgets/gym_art.dart';
import 'package:health_pro_core/health_pro_core.dart';

/// The client's words, each phrase held on one line, left of the photo (the
/// user's design: none on the photo, and no Right near you.).
const words1 = 'Better\u00A0mind.';
const words2 = 'Stronger\u00A0body.';
const gone = 'Right\u00A0near\u00A0you.';

Venue placeAt(String id, String name, double lat, double lng,
        {String type = gymVenueType, String dzongkhag = 'Thimphu', String? town}) =>
    Venue.fromJson({
      'id': id,
      'type': type,
      'name': name,
      'dzongkhag': dzongkhag,
      'town': town,
      'latitude': lat,
      'longitude': lng,
      'verification_status': 'verified',
      'created_at': '2026-11-01T00:00:00Z',
    });

// Three places in Thimphu (two areas), one in Paro; a kind with none yet.
final places = [
  placeAt('a', 'Alpha Gym', 27.4655, 89.6420, town: 'Changzamtog'),
  placeAt('b', 'Olakha Fitness', 27.4410, 89.6555, town: 'Olakha'),
  placeAt('p', 'Blue Lane Pool', 27.4640, 89.6400, type: 'swimming', town: 'Changzamtog'),
  placeAt('c', 'Chhu Gym', 27.4305, 89.4133, dzongkhag: 'Paro', town: 'Bondey'),
];
const kinds = [
  VenueType(key: gymVenueType, moduleKey: gymModuleKey, name: 'Gym', sortOrder: 10),
  VenueType(key: 'swimming', moduleKey: gymModuleKey, name: 'Swimming Pool', icon: 'pool', sortOrder: 20),
  VenueType(key: 'massage', moduleKey: gymModuleKey, name: 'Massage', icon: 'wellness', sortOrder: 30),
];

/// The places and kinds above; and the visitor standing at [here], when given.
List<Override> withPlaces({LatLng? here}) => [
      moduleVenuesProvider.overrideWith((ref, module) async => places),
      venueTypesProvider.overrideWith((ref) async => kinds),
      if (here != null) myLocationProvider.overrideWith((ref) => here),
    ];

/// One of the page's private widgets, by its name ('_PlacesMap', '_LiveStrip').
Finder named(String name) => find.byWidgetPredicate((w) => w.runtimeType.toString() == name);

void main() {
  // The bar's logo light never stops, so the page would never settle
  // (pumpAndSettle): held still here; its own test lets it run.
  setUp(() => debugLogoBeamStill = true);
  tearDown(() => debugLogoBeamStill = false);

  Future<void> show(WidgetTester tester, Size size, {bool dark = false, List<Override> overrides = const []}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(theme: dark ? AppTheme.dark : AppTheme.light, home: const GymWelcomePage()),
      ),
    );
  }

  /// [finder] within one of the page's sections, by its widget's name
  /// ('_Services', '_TownBand'): a kind's or dzongkhag's name shows in more
  /// than one.
  Finder inSection(String section, Finder finder) =>
      find.descendant(of: find.byWidgetPredicate((w) => w.runtimeType.toString() == section), matching: finder);

  /// Scrolls [finder] to mid-screen, clear of the bar over the page's top.
  /// Scrolled to, a section rises into place; a second look finds it there.
  Future<void> centre(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 2; i++) {
      await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
      await tester.pumpAndSettle();
    }
  }

  group("the user's layout", () {
    // Once the places have loaded, and asking for the location has failed
    // (tests have no location service).
    Future<void> open(WidgetTester tester, Size size, List<Override> overrides) async {
      await show(tester, size, overrides: overrides);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(seconds: 1));
    }

    /// Opens the area drop-down, showing [label] (from the top: a choice goes down to the map).
    Future<void> openAreas(WidgetTester tester, String label) async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      tester.widget<SingleChildScrollView>(find.byType(SingleChildScrollView).first).controller!.jumpTo(0);
      await tester.pump();
      await tester.tap(find.text(label));
      await tester.pump();
    }

    /// [label] in the open drop-down (a dzongkhag's name is under the search too).
    Finder entry(String label) => find.widgetWithText(MenuItemButton, label);

    /// Chooses [label] in the open drop-down (scrolled to, when its list is long).
    Future<void> choose(WidgetTester tester, String label) async {
      await tester.ensureVisible(entry(label));
      await tester.tap(entry(label));
      await tester.pump(); // a menu item acts after the frame that closes it
      await tester.pump();
    }

    testWidgets('until it knows where you are: no place named; Thimphu\'s first areas and those with places, in one drop-down',
        (tester) async {
      await open(tester, const Size(1440, 900), withPlaces());
      expect(find.text(words1), findsOneWidget);
      expect(find.text(words2), findsOneWidget);
      expect(find.text(gone), findsNothing, reason: 'the user took Right near you. out');
      // On the left, the photo on the right; nothing written on the photo.
      // The photo's room (the photo in it draws slowly closer, clipped there).
      final photo = tester.getTopLeft(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_HeroPhoto')).dx;
      for (final line in [words1, words2]) {
        expect(tester.getTopRight(find.text(line)).dx, lessThanOrEqualTo(photo), reason: line);
      }
      expect(find.text('HEALTH & WELLNESS IN BHUTAN'), findsNothing, reason: 'the user took the label over it out');
      expect(find.text('Where are you looking?'), findsOneWidget);
      expect(find.text('Where in Thimphu are you looking?'), findsNothing, reason: "the user's call: no fixed place");
      // Every kind of service under it, all told.
      // Its last words as the page's accent: serif italic, a little bigger, held together.
      expect(find.text('your\u00A0needs'), findsOneWidget);
      final accent = tester.widget<Text>(find.text('your\u00A0needs')).style!;
      expect((accent.fontFamily, accent.fontStyle), (accentSerifFont, FontStyle.italic));
      expect(tester.widget<Text>(find.text(words2)).style!.fontFamily, accentSerifFont, reason: '"Stronger body." too');
      expect(find.text('3 places'), findsOneWidget);
      expect(find.text('1 place'), findsOneWidget);
      expect(find.text('Coming soon'), findsOneWidget);
      expect(find.text('Olakha'), findsNothing, reason: 'the areas wait in the drop-down');
      await openAreas(tester, 'Choose your area');
      // The client's first areas, every town with a place, the other dzongkhags.
      for (final area in ['Use my location', 'All of Thimphu', 'Babesa', 'Changzamtog', 'Motithang', 'Olakha', 'Paro']) {
        expect(entry(area), findsOneWidget, reason: area);
      }
      expect(find.text('Bondey'), findsNothing, reason: "Paro's areas wait until Paro is chosen");
      expect(tester.takeException(), isNull);
    });

    testWidgets('under the search, a tap away: the dzongkhags with the most places, the most first', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, const Size(1440, 900), withPlaces());
      expect(find.text('Jump to'), findsOneWidget);
      final (thimphu, paro) = (find.bySemanticsLabel('Thimphu, 3 places'), find.bySemanticsLabel('Paro, 1 place'));
      expect(thimphu, findsOneWidget);
      expect(paro, findsOneWidget);
      expect(tester.getTopLeft(thimphu).dx, lessThan(tester.getTopLeft(paro).dx), reason: 'the most first');
      // Choices, not a guess at where they are: the question names no place yet.
      expect(find.text('Where are you looking?'), findsOneWidget);
      await tester.tap(paro);
      await tester.pump();
      expect(find.text('Where in Paro are you looking?'), findsOneWidget);
      expect(find.text('All of Paro'), findsOneWidget);
      // Straight down to the map of the area chosen.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.getTopLeft(named('_PlacesMap')).dy, inInclusiveRange(0, 900));
      semantics.dispose();
    });

    testWidgets('in Olakha: "in Thimphu", Olakha chosen, each kind counted there (else in Thimphu)', (tester) async {
      await open(tester, const Size(1440, 900), withPlaces(here: const LatLng(27.4400, 89.6560)));
      expect(find.text('Where in Thimphu are you looking?'), findsOneWidget);
      expect(find.text('1 place in Olakha'), findsOneWidget);
      // None in Olakha itself: never "none", how many in its dzongkhag.
      expect(find.text('1 place in Thimphu'), findsOneWidget);
      expect(find.textContaining('None'), findsNothing);
      await openAreas(tester, 'Olakha');
      expect(find.text('Motithang'), findsOneWidget);
      expect(find.text('Use my location'), findsNothing);
    });

    testWidgets('in Bumthang, with no places yet: "in Bumthang", and how many in Bhutan', (tester) async {
      await open(tester, const Size(1440, 900), withPlaces(here: const LatLng(27.549, 90.752)));
      expect(find.text('Where in Bumthang are you looking?'), findsOneWidget);
      expect(find.text('All of Bumthang'), findsOneWidget);
      expect(find.text('3 places in Bhutan'), findsOneWidget);
      expect(find.textContaining('None'), findsNothing);
    });

    testWidgets('choosing an area counts each kind there, and Find services starts in it', (tester) async {
      await open(tester, const Size(1440, 900), withPlaces());
      await openAreas(tester, 'Choose your area');
      await choose(tester, 'Paro');
      expect(find.text('Where in Paro are you looking?'), findsOneWidget);
      await openAreas(tester, 'All of Paro');
      await choose(tester, 'Thimphu');
      expect(find.text('2 places in Thimphu'), findsOneWidget);
      // One of the client's first areas, with no place yet.
      await openAreas(tester, 'All of Thimphu');
      await choose(tester, 'Motithang');
      expect(find.text('2 places in Thimphu'), findsOneWidget);
      await openAreas(tester, 'Motithang');
      await choose(tester, 'Olakha');
      expect(find.text('1 place in Olakha'), findsOneWidget);
      expect(find.text('1 place in Thimphu'), findsOneWidget);
      final container = ProviderScope.containerOf(tester.element(find.byType(GymWelcomePage)));
      expect(container.read(servicesAreaProvider), (dzongkhag: 'Thimphu', town: 'Olakha'));
    });

    /// A photo in the top, by name.
    Finder heroPhoto(String name) => find.descendant(
          of: find.byWidgetPredicate((w) => w.runtimeType.toString() == '_HeroPhoto'),
          matching: find.byWidgetPredicate((w) => w is GymPhoto && w.name == name),
        );

    testWidgets("the top shows only the design's photo, never turning; no sample member card or check-in", (tester) async {
      for (final size in const [Size(1440, 900), Size(390, 844)]) {
        await open(tester, size, withPlaces());
        await tester.pump(const Duration(seconds: 2)); // in
        await Scrollable.ensureVisible(tester.element(heroPhoto('hero_bhutan')));
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(seconds: 2));
        }
        // The user's call: no slider (no other photo, no dots).
        expect(heroPhoto('hero_bhutan'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byWidgetPredicate((w) => w.runtimeType.toString() == '_HeroPhoto'),
            matching: find.byType(GymPhoto),
          ),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel(RegExp('^Show ')), findsNothing);
        expect(find.byWidgetPredicate((w) => w is GymPhoto && w.name == 'active'), findsNothing, reason: "the user's call: no small circle");
        for (final gone in ['Example member card', 'Checked in', 'Sample']) {
          expect(find.text(gone), findsNothing, reason: gone);
        }
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('nothing over the photo, even with Yoga & Meditation offered', (tester) async {
      await open(tester, const Size(1440, 900), [
        moduleVenuesProvider.overrideWith((ref, module) async => [
              ...places,
              placeAt('y', 'Calm Yoga', 27.4700, 89.6400, type: 'yoga_meditation', town: 'Changzamtog'),
            ]),
        venueTypesProvider.overrideWith((ref) async => [
              ...kinds,
              const VenueType(key: 'yoga_meditation', moduleKey: gymModuleKey, name: 'Yoga & Meditation', sortOrder: 40),
            ]),
      ]);
      await tester.pump(const Duration(seconds: 2));
      expect(heroPhoto('hero_bhutan'), findsOneWidget);
      // The user's call: no kind's name or count on it.
      expect(inSection('_HeroPhoto', find.byType(Text)), findsNothing);
      expect(inSection('_HeroPhoto', find.byType(InkWell)), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('under the search, what it has: real counts, counted up', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, const Size(1440, 900), withPlaces());
      await tester.pump(const Duration(seconds: 2)); // counted up
      for (final label in ['Verified places only', '4 Organisations', '2 Dzongkhags', '2 Kinds of service']) {
        expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
      }
      expect(find.text('4'), findsWidgets);
      expect(find.bySemanticsLabel('Across Bhutan'), findsNothing);
      semantics.dispose();
    });

    testWidgets('before any place is on Health Pro, nothing counted', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, const Size(1440, 900), [
        moduleVenuesProvider.overrideWith((ref, module) async => const <Venue>[]),
        venueTypesProvider.overrideWith((ref) async => kinds),
      ]);
      expect(find.bySemanticsLabel(RegExp(r'^\d+ Organisation')), findsNothing);
      expect(find.bySemanticsLabel('Verified places only'), findsNothing, reason: 'no row of counts at all');
      semantics.dispose();
    });

    testWidgets('a row of ones would undersell it: the counts show only once three are more than one', (tester) async {
      final semantics = tester.ensureSemantics();
      // Two gyms in Thimphu: two organisations, but one dzongkhag and one kind.
      await open(tester, const Size(1440, 900), [
        moduleVenuesProvider.overrideWith((ref, module) async => places.where((v) => v.type == gymVenueType && v.dzongkhag == 'Thimphu').toList()),
        venueTypesProvider.overrideWith((ref) async => kinds),
      ]);
      await tester.pump(const Duration(seconds: 2));
      for (final label in ['Verified places only', '2 Organisations', '1 Dzongkhag', '1 Kind of service']) {
        expect(find.bySemanticsLabel(label), findsNothing, reason: label);
      }
      semantics.dispose();
    });

    testWidgets('back to top once the top is out of sight', (tester) async {
      await open(tester, const Size(1440, 900), withPlaces());
      double backToTop() => tester
          .widget<AnimatedOpacity>(find.ancestor(of: find.byTooltip('Back to top'), matching: find.byType(AnimatedOpacity)).first)
          .opacity;
      final page = tester.widget<SingleChildScrollView>(find.byType(SingleChildScrollView).first).controller!;
      expect(backToTop(), 0);
      page.jumpTo(2000);
      await tester.pump(const Duration(seconds: 1));
      expect(backToTop(), 1);
      await tester.tap(find.byTooltip('Back to top'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(page.offset, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(backToTop(), 0);
    });

    testWidgets("a kind's card opens its places", (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const GymWelcomePage()),
        GoRoute(path: GymRoutes.gyms, builder: (_, state) => Text('Places: ${state.uri.queryParameters['type']}')),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: withPlaces(),
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(seconds: 1));
      final card = inSection('_Services', find.text('Swimming Pool'));
      await Scrollable.ensureVisible(tester.element(card), alignment: 0.5);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(card);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(find.text('Places: swimming'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('six kinds of service at most, those with places first; View all services opens them all', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // Six kinds still to come, listed first by the team, then the gym and the pool (which have places).
      final many = [
        for (var i = 1; i <= 6; i++) VenueType(key: 'new$i', moduleKey: gymModuleKey, name: 'New kind $i', sortOrder: i),
        ...kinds.take(2),
      ];
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const GymWelcomePage()),
        GoRoute(path: GymRoutes.gyms, builder: (_, __) => const Text('Every kind of service')),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          moduleVenuesProvider.overrideWith((ref, module) async => places),
          venueTypesProvider.overrideWith((ref) async => many),
        ],
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(seconds: 1));
      // Those with places first, then the first four still to come, in the team's order.
      for (final shown in ['Gym', 'Swimming Pool', 'New kind 1', 'New kind 2', 'New kind 3', 'New kind 4']) {
        expect(inSection('_Services', find.text(shown)), findsOneWidget, reason: shown);
      }
      for (final waiting in ['New kind 5', 'New kind 6']) {
        expect(find.text(waiting), findsNothing, reason: waiting);
      }
      await Scrollable.ensureVisible(tester.element(find.text('View all services')), alignment: 0.5);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('View all services'));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(find.text('Every kind of service'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets("the forest-green design's kinds first, read across, each with the design's photo", (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // Listed first by the team, with no places: three others, then three of the design's kinds.
      final many = [
        for (var i = 1; i <= 3; i++) VenueType(key: 'other$i', moduleKey: gymModuleKey, name: 'Other kind $i', sortOrder: i),
        const VenueType(key: 'trekking', moduleKey: gymModuleKey, name: 'Trekking & Hiking', sortOrder: 40),
        const VenueType(key: 'yoga_meditation', moduleKey: gymModuleKey, name: 'Yoga & Meditation', sortOrder: 41),
        const VenueType(key: 'cycling', moduleKey: gymModuleKey, name: 'Cycling', sortOrder: 42),
        ...kinds.take(2),
      ];
      await tester.pumpWidget(ProviderScope(
        overrides: [
          moduleVenuesProvider.overrideWith((ref, module) async => places),
          venueTypesProvider.overrideWith((ref) async => many),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const GymWelcomePage()),
      ));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(seconds: 1));
      Offset at(String name) => tester.getCenter(inSection('_Services', find.text(name)));
      // Gym, Swimming, Cycling across the top; Yoga and Outdoor under them; then the team's first other kind.
      expect(at('Gym').dx, lessThan(at('Swimming Pool').dx));
      expect(at('Swimming Pool').dx, lessThan(at('Cycling').dx));
      expect(at('Yoga & Meditation').dy, greaterThan(at('Gym').dy));
      expect(at('Trekking & Hiking').dx, greaterThan(at('Yoga & Meditation').dx));
      expect(inSection('_Services', find.text('Other kind 1')), findsOneWidget);
      expect(find.text('Other kind 2'), findsNothing);
      // The cards keep the old photos: the gym's own on Gym, none of the design's cut-outs.
      expect(inSection('_Services', find.byWidgetPredicate((w) => w is GymPhoto && w.name == 'gym')), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is GymPhoto && w.name.startsWith('kind_')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    group('the search bar', () {
      /// The page under a router: Find services says what it was opened with.
      Future<void> openRouted(WidgetTester tester, {LatLng? here}) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final router = GoRouter(routes: [
          GoRoute(path: '/', builder: (_, __) => const GymWelcomePage()),
          GoRoute(path: GymRoutes.gyms, builder: (_, state) => Text('Places: ${state.uri.queryParameters['type']}')),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(ProviderScope(
          overrides: withPlaces(here: here),
          child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
        ));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(seconds: 1));
      }

      Future<void> settle(WidgetTester tester) async {
        for (var i = 0; i < 3; i++) {
          await tester.pump(const Duration(milliseconds: 400));
        }
      }

      testWidgets('no search by service there (the user\'s call): just the area', (tester) async {
        await openRouted(tester);
        expect(find.byType(TextField), findsNothing);
        expect(find.byTooltip('Explore services'), findsOneWidget);
      });

      testWidgets('Use my location beside the area, until the browser has told where they are', (tester) async {
        await openRouted(tester);
        expect(find.byTooltip('Use my location'), findsOneWidget);
        expect(find.text('AREA'), findsOneWidget);
      });

      testWidgets('found: the area near them, and the button looks again', (tester) async {
        await openRouted(tester, here: const LatLng(27.4400, 89.6560));
        expect(find.byTooltip('Find me again'), findsOneWidget);
        expect(find.text('NEAR YOU'), findsOneWidget);
        expect(find.text('Olakha'), findsOneWidget);
      });

      /// Taps [count] under the search and checks its details hold [parts].
      Future<void> openCount(WidgetTester tester, String count, String title, List<String> parts) async {
        await tester.tap(find.text(count).first);
        await settle(tester);
        final dialog = find.byType(DetailsDialog);
        expect(dialog, findsOneWidget, reason: count);
        expect(find.descendant(of: dialog, matching: find.text(title)), findsWidgets, reason: '$count opens $title');
        for (final part in parts) {
          expect(find.descendant(of: dialog, matching: find.textContaining(part)), findsWidgets, reason: '$count shows $part');
        }
        expect(tester.takeException(), isNull, reason: count);
      }

      testWidgets("each count opens all that's behind it: Verified, then Organisations on to every place", (tester) async {
        await openRouted(tester);
        await tester.pump(const Duration(seconds: 2)); // counted up
        await openCount(tester, 'places only', 'Verified places only',
            ['HOW A PLACE COMES TO BE HERE', 'only its own staff can see it', 'THE NEWEST ON HEALTH PRO', 'Alpha Gym']);
        await tester.tap(find.byTooltip('Close'));
        await settle(tester);
        await openCount(tester, 'Organisations', 'Organisations',
            ['BY KIND OF SERVICE', 'Swimming Pool', '3 places', 'EVERY ORGANISATION', 'Chhu Gym', 'Gym · Bondey, Paro']);
        await tester.tap(find.text('See every one'));
        await settle(tester);
        expect(find.text('Places: all'), findsOneWidget);
      });

      testWidgets('Dzongkhags: the places in each and their areas, and on to the areas', (tester) async {
        await openRouted(tester);
        await tester.pump(const Duration(seconds: 2)); // counted up
        await openCount(tester, 'Dzongkhags', 'Dzongkhags', ['PLACES IN EACH DZONGKHAG', 'Thimphu', 'Changzamtog, Olakha', 'Bondey']);
        await tester.tap(find.text('Choose a dzongkhag or area'));
        await settle(tester);
        expect(find.byType(DetailsDialog), findsNothing);
        expect(find.text('All of Thimphu'), findsOneWidget);
      });

      testWidgets('Kinds of service: each kind and where it is, a tap finding that kind', (tester) async {
        await openRouted(tester);
        await tester.pump(const Duration(seconds: 2)); // counted up
        await openCount(tester, 'Kinds of service', 'Kinds of service', ['EACH KIND', 'Gym', 'In Thimphu, Paro', 'Swimming Pool']);
        await tester.tap(find.descendant(of: find.byType(DetailsDialog), matching: find.text('Swimming Pool')));
        await settle(tester);
        expect(find.text('Places: swimming'), findsOneWidget);
      });
    });

    for (final MapEntry(key: name, value: size)
        in const {'phone': Size(390, 844), 'tablet': Size(820, 1180), 'computer': Size(1440, 900)}.entries) {
      testWidgets('with places it still fits a $name', (tester) async {
        await open(tester, size, withPlaces(here: const LatLng(27.4400, 89.6560)));
        expect(tester.takeException(), isNull);
        expect(find.text(words1), findsOneWidget);
        expect(find.text(words2), findsOneWidget);
        expect(find.text(gone), findsNothing);
      });
    }

    testWidgets('the counts under the search: four side by side on a computer, two by two on a phone', (tester) async {
      for (final (size, phone) in const [(Size(1440, 900), false), (Size(390, 844), true)]) {
        await open(tester, size, withPlaces());
        await tester.pump(const Duration(seconds: 2)); // counted up
        expect(tester.takeException(), isNull, reason: '$size');
        double top(String label) => tester.getTopLeft(find.text(label).first).dy;
        final (organisations, dzongkhags, services) = (top('Organisations'), top('Dzongkhags'), top('Kinds of service'));
        // Side by side within a few points (each count's words centred in it).
        expect((services - dzongkhags).abs(), lessThan(12), reason: '$size');
        if (phone) {
          expect(dzongkhags - organisations, greaterThan(40), reason: 'on a phone, under Verified and Organisations');
        } else {
          expect((dzongkhags - organisations).abs(), lessThan(12), reason: 'on a computer, all four in a row');
        }
      }
    });

    testWidgets('while the kinds and their places load, the cards wait: none chosen from half the list', (tester) async {
      final semantics = tester.ensureSemantics();
      final placesLater = Completer<List<Venue>>();
      await show(tester, const Size(1440, 900), overrides: [
        moduleVenuesProvider.overrideWith((ref, module) => placesLater.future),
        venueTypesProvider.overrideWith((ref) async => kinds),
      ]);
      await tester.pump(const Duration(seconds: 1));
      for (final kind in kinds) {
        expect(find.text(kind.name), findsNothing, reason: kind.name);
      }
      expect(find.text('Services open soon.'), findsNothing);
      // Scrolled to, the section rises in (not pumpAndSettle: the waiting
      // cards' light keeps passing).
      await tester.ensureVisible(find.text('View all services'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.bySemanticsLabel('Loading the services'), findsOneWidget);
      placesLater.complete(places);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(inSection('_Services', find.text('Gym')), findsOneWidget);
      expect(inSection('_Services', find.text('3 places')), findsOneWidget);
      expect(find.bySemanticsLabel('Loading the services'), findsNothing);
      semantics.dispose();
    });

    testWidgets("a kind's name gets smaller on a narrow card when a word wouldn't fit, rather than break inside it", (tester) async {
      const physio = VenueType(key: 'physio', moduleKey: gymModuleKey, name: 'Physiotherapy & Rehab', icon: 'wellness', sortOrder: 25);
      await open(tester, const Size(820, 1180), [
        moduleVenuesProvider.overrideWith(
            (ref, module) async => [...places, placeAt('x', 'Back in Motion', 27.4655, 89.6420, type: 'physio', town: 'Changzamtog')]),
        venueTypesProvider.overrideWith((ref) async => [...kinds, physio]),
      ]);
      double sizeOf(String name) => tester.widget<Text>(find.text(name)).style!.fontSize!;
      expect(sizeOf('Gym'), 19, reason: 'the featured card, short words: its full size');
      expect(sizeOf(physio.name), lessThan(15), reason: 'the third card, the narrowest: "Physiotherapy" has no room at 15');
      expect(tester.takeException(), isNull);
    });

    testWidgets('on a phone the bar shows the whole logo, not just the heart', (tester) async {
      await open(tester, const Size(390, 844), withPlaces());
      // The whole logo, in the bar.
      final logos = find.byWidgetPredicate((w) => w is HealthProLogo && !w.markOnly, skipOffstage: false);
      final tops = [for (final e in logos.evaluate()) (e.renderObject! as RenderBox).localToGlobal(Offset.zero).dy];
      expect(tops.where((y) => y < 80), hasLength(1), reason: 'in the bar');
      expect(tester.takeException(), isNull);
    });

    testWidgets('on a tablet the words and the photo stand side by side; on a phone the photo runs edge to edge under them',
        (tester) async {
      for (final (size, beside) in const [(Size(820, 1180), true), (Size(390, 844), false)]) {
        await open(tester, size, withPlaces());
        expect(tester.takeException(), isNull, reason: '$size');
        final words = tester.getRect(find.text(words2));
        final photo = tester.getRect(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_HeroPhoto'));
        if (beside) {
          expect(photo.left, greaterThan(words.right), reason: 'right of the words');
        } else {
          expect(photo.top, greaterThan(words.bottom), reason: 'under the words');
          expect(photo.width, moreOrLessEquals(size.width, epsilon: 1), reason: 'edge to edge, as the green design opens out');
          expect(photo.height, lessThan(250), reason: 'low, so the services come sooner');
        }
      }
    });

    testWidgets('three across, the first kind is the large featured card; on a phone they are even', (tester) async {
      Size cardOf(String name) => tester.getSize(find.ancestor(of: find.text(name), matching: find.byType(InkWell)).first);
      await open(tester, const Size(1440, 900), withPlaces());
      expect(cardOf('Gym').width, greaterThan(cardOf('Swimming Pool').width * 1.4));
      expect(cardOf('Gym').height, greaterThan(cardOf('Swimming Pool').height), reason: 'standing taller');
      await open(tester, const Size(390, 844), withPlaces());
      expect(cardOf('Gym').width, moreOrLessEquals(cardOf('Swimming Pool').width, epsilon: 1));
    });

    testWidgets('six kinds three across: one leaning block, the featured card the largest, no two neighbours lined up',
        (tester) async {
      final six = [for (var i = 1; i <= 6; i++) VenueType(key: 'k$i', moduleKey: gymModuleKey, name: 'Kind $i', sortOrder: i)];
      await open(tester, const Size(1440, 900), [
        moduleVenuesProvider.overrideWith(
            (ref, module) async => [for (var i = 1; i <= 6; i++) placeAt('v$i', 'Place $i', 27.4655, 89.6420, type: 'k$i')]),
        venueTypesProvider.overrideWith((ref) async => six),
      ]);
      Rect cardOf(int i) =>
          tester.getRect(find.ancestor(of: inSection('_Services', find.text('Kind $i')), matching: find.byType(InkWell)).first);
      final featured = cardOf(1).width * cardOf(1).height;
      for (var i = 2; i <= 6; i++) {
        expect(cardOf(i).width * cardOf(i).height, lessThan(featured), reason: 'Kind $i');
      }
      // Read across: the top row, then the one under it.
      expect(cardOf(1).left, lessThan(cardOf(2).left));
      expect(cardOf(2).left, lessThan(cardOf(3).left));
      expect(cardOf(2).top, lessThan(cardOf(5).top));
      // The columns' cards interlock: the bottom row's tops don't line up.
      expect((cardOf(4).top - cardOf(5).top).abs(), greaterThan(20));
      expect((cardOf(5).top - cardOf(6).top).abs(), greaterThan(20));
      expect(tester.takeException(), isNull);
    });

    testWidgets('why choose us: four cards alike, each with a line on what it means', (tester) async {
      await open(tester, const Size(1440, 900), withPlaces());
      for (final line in ['checked by our team', 'Ask to join online', 'Classes, trainers and', 'visits and progress']) {
        expect(find.textContaining(line), findsOneWidget, reason: line);
      }
      // One icon look, as the steps have: no 3D emoji pictures.
      expect(find.byType(Art3DIcon), findsNothing);
    });

    testWidgets('Use my location says Near me on a computer; on a phone, the crosshair alone', (tester) async {
      await open(tester, const Size(1440, 900), withPlaces());
      expect(find.text('Near me'), findsOneWidget);
      await open(tester, const Size(390, 844), withPlaces());
      expect(find.text('Near me'), findsNothing);
      expect(find.byTooltip('Use my location'), findsOneWidget);
    });

    testWidgets('the keyboard reaches what the mouse can, and lights it as the mouse does', (tester) async {
      await open(tester, const Size(1440, 900), withPlaces());
      Future<void> focus(Finder target) async {
        Focus.of(tester.element(target)).requestFocus();
        await tester.pump();
      }

      await focus(find.text('Organisations').first);
      expect(tester.widget<Text>(find.text('Organisations').first).style!.color, WelcomeColors.navy, reason: 'a count');
      await tester.ensureVisible(find.text('FAQs'));
      await tester.pump(const Duration(seconds: 1));
      Color footerInk() => DefaultTextStyle.of(tester.element(find.text('FAQs'))).style.color!;
      expect(footerInk().a, lessThan(1), reason: 'a footer link, pale');
      await focus(find.text('FAQs'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(footerInk(), Colors.white, reason: 'a footer link, lit');
    });
  });

  const sizes = {
    'phone': Size(390, 844),
    'tablet': Size(820, 1180),
    'computer': Size(1440, 900),
    'big screen': Size(1920, 1080),
    'very big screen': Size(2560, 1440),
  };

  // The user's calls: a big screen shows the page full, not small in the
  // middle, and its type only a little bigger.
  testWidgets('a wider screen fills with the page, its words only a little bigger', (tester) async {
    late double size, share;
    for (final width in [1440.0, 1920.0, 2560.0, 3600.0]) {
      await show(tester, Size(width, width * 9 / 16));
      expect(tester.takeException(), isNull, reason: '$width');
      final button = find.text('Log in / Sign up');
      // As it shows on the screen (getSize is before scaling).
      final shown = tester.getTopRight(button).dx - tester.getTopLeft(button).dx;
      final room = width - tester.getTopRight(button).dx;
      if (width == 1440) (size, share) = (shown, room / width);
      final grown = shown / size;
      expect(grown, inInclusiveRange(1, 1 + (width / 1440 - 1) * 0.4 + 0.01), reason: '$width: the words grow a little');
      expect(grown, lessThanOrEqualTo(1.5 + 1e-9), reason: '$width: never more than half as big again');
      // Up to 2560 the sides keep the share of the screen they have at 1440.
      if (width <= 2560) expect(room / width, lessThan(share + 0.01), reason: '$width: no wide empty sides');
    }
  });

  testWidgets("on a big screen the footer's FAQs still scrolls up to the questions", (tester) async {
    await show(tester, sizes['big screen']!);
    await tester.ensureVisible(find.text('FAQs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('FAQs'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Have questions?')).dy, inInclusiveRange(0, 400 * 1920 / 1440));
  });

  for (final MapEntry(key: name, value: size) in sizes.entries) {
    for (final dark in [false, true]) {
      testWidgets('Welcome fits a $name, in the ${dark ? 'dark' : 'light'}', (tester) async {
        await show(tester, size, dark: dark);
        // The whole page is laid out (it scrolls as one), so an overflow
        // anywhere on it fails here.
        expect(tester.takeException(), isNull);
        final page = tester.widget<Scaffold>(find.byType(Scaffold).first);
        if (dark) {
          expect(page.backgroundColor!.computeLuminance(), lessThan(0.02), reason: 'a deep green night');
        } else {
          expect(page.backgroundColor, LightColors.cream, reason: "the design's cream, the logo's paper");
        }
        // Light or dark at the side, half way down the right edge.
        final side = find.byType(ThemeSideSwitch);
        expect(side, findsOneWidget);
        expect(tester.getTopRight(side).dx, greaterThan(size.width - 30));
        // Each heading in sentence case (the user's call), its last two words held together; not a
        // two-word one, which would then break inside a word in a narrow column ("Have questions" / "?").
        // The members' plans are hidden for now (the user's call); with no organisation plans yet, so is theirs.
        expect(find.text('Choose your perfect\u00A0plan'), findsNothing);
        expect(find.text('Plans for your\u00A0organisation'), findsNothing);
        expect(find.text('Have questions?'), findsOneWidget);
        expect(find.text('Get started in 3 simple\u00A0steps'), findsOneWidget);
        // Its last words as the page's accent (serif italic), held together.
        expect(find.text('wellness\u00A0journey?'), findsOneWidget);
      });
    }
  }

  for (final MapEntry(key: name, value: size) in sizes.entries) {
    testWidgets("on a $name the bar has just the logo and Log in / Sign up (the user's call)", (tester) async {
      await show(tester, size);
      expect(find.text('Log in / Sign up'), findsOneWidget);
      for (final gone in [find.text('Ask AI'), find.byTooltip('Ask AI'), find.byType(GlobalSearchBox),
        find.byTooltip('Search services'), find.byTooltip('Register as a professional')]) {
        expect(gone, findsNothing);
      }
      // No links to the page's sections in the bar: only in the footer, far below it.
      for (final link in ['Home', 'About us', 'Organisations', 'FAQs', 'Register as a professional']) {
        expect(find.text(link), findsOneWidget, reason: link);
        expect(tester.getTopLeft(find.text(link)).dy, greaterThan(1000), reason: link);
      }
    });
  }

  testWidgets("a light runs round the heart of the bar's logo; the footer's logo stays still", (tester) async {
    debugLogoBeamStill = false;
    await show(tester, sizes['computer']!);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(HealthProBarLogo), findsNWidgets(2), reason: "the bar's and the footer's");
    expect(find.descendant(of: find.byType(LogoBeam), matching: find.byType(HealthProBarLogo)), findsOneWidget);
    expect(tester.getTopLeft(find.byType(LogoBeam)).dy, lessThan(100), reason: "the bar's");
  });

  testWidgets("the footer's FAQs scrolls up to the questions", (tester) async {
    await show(tester, sizes['computer']!);
    final page = tester.widget<SingleChildScrollView>(find.byType(SingleChildScrollView).first).controller!;
    await tester.ensureVisible(find.text('FAQs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('FAQs'));
    await tester.pumpAndSettle();
    expect(page.offset, greaterThan(1500));
    expect(tester.getTopLeft(find.text('Have questions?')).dy, inInclusiveRange(0, 400));
  });

  testWidgets("beside the questions, members' reviews of Health Pro once the team shows some", (tester) async {
    AppReview said(String id, String name, int stars, String words) =>
        AppReview(id: id, shortName: name, rating: stars, comment: words, status: AppReviewStatus.shown, createdAt: DateTime(2026, 11, 20));
    await show(tester, sizes['computer']!, overrides: [
      shownAppReviewsProvider.overrideWith((ref) async => [
            said('1', 'Dechen W.', 5, 'Health Pro has made it so easy to find nearby fitness and wellness services.'),
            said('2', 'Karma T.', 4, 'One QR code works at every place I go to.'),
          ]),
    ]);
    await tester.pump(const Duration(seconds: 1));
    await centre(tester, find.text('Dechen W.'));
    expect(find.textContaining('so easy to find nearby'), findsOneWidget);
    expect(find.text('DW'), findsOneWidget);
    expect(find.bySemanticsLabel('5 out of 5 stars'), findsOneWidget);
    expect(find.text('Still have a question?'), findsNothing);
    // ‹ › page through them, round again after the last.
    await tester.tap(find.byTooltip('Next review'));
    await tester.pumpAndSettle();
    expect(find.text('Karma T.'), findsOneWidget);
    expect(find.text('Dechen W.'), findsNothing);
    await tester.tap(find.byTooltip('Next review'));
    await tester.pumpAndSettle();
    expect(find.text('Dechen W.'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous review'));
    await tester.pumpAndSettle();
    expect(find.text('Karma T.'), findsOneWidget);
    // A slider: the next slides in by itself after a while, and a swipe pages.
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.text('Dechen W.'), findsOneWidget);
    expect(find.text('Karma T.'), findsNothing);
    await tester.fling(find.textContaining('so easy to find nearby'), const Offset(-200, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Karma T.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the "(Test)" sample reviews show for now, named without "(Test)"', (tester) async {
    await show(tester, sizes['computer']!, overrides: [
      shownAppReviewsProvider.overrideWith((ref) async => [
            AppReview(
              id: '1',
              shortName: 'Dechen W. (Test)',
              rating: 5,
              comment: 'Health Pro has made it so easy to find nearby fitness and wellness services.',
              status: AppReviewStatus.shown,
              createdAt: DateTime(2026, 12, 2),
            ),
          ]),
    ]);
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('(Test)'), findsNothing);
    expect(find.text('Dechen W.'), findsOneWidget);
    expect(find.textContaining('so easy to find nearby'), findsOneWidget);
    expect(find.text('Still have a question?'), findsNothing);
  });

  testWidgets('until the Health Pro team shows a review, where else to ask', (tester) async {
    await show(tester, sizes['computer']!, overrides: [shownAppReviewsProvider.overrideWith((ref) async => const [])]);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Still have a question?'), findsOneWidget);
    expect(find.text('WHAT MEMBERS SAY'), findsNothing);
  });

  for (final name in ['tablet', 'computer']) {
    testWidgets('on a $name, every question closed, the card beside them still fits', (tester) async {
      await show(tester, sizes[name]!, overrides: [shownAppReviewsProvider.overrideWith((ref) async => const [])]);
      const first = 'How do I join a service?';
      await centre(tester, find.text(first));
      await tester.tap(find.text(first));
      await tester.pumpAndSettle();
      expect(find.textContaining('the front desk registers you'), findsNothing, reason: 'all closed');
      expect(find.text('Still have a question?'), findsOneWidget);
      expect(find.text('Directions on the map'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a question opens to its answer', (tester) async {
    await show(tester, sizes['computer']!);
    const question = 'What payment methods are accepted?';
    // Scrolled to, the questions rise into place; then they're where a
    // second look finds them.
    await centre(tester, find.text(question));
    expect(find.textContaining('enter the journal number (JRN)'), findsNothing);
    await tester.tap(find.text(question));
    await tester.pumpAndSettle();
    expect(find.textContaining('enter the journal number (JRN)'), findsOneWidget);
  });

  testWidgets('the first answer shows from the start, as gyms work today: the front desk registers members', (tester) async {
    await show(tester, sizes['computer']!);
    const question = 'How do I join a service?';
    await centre(tester, find.text(question));
    expect(find.textContaining('the front desk registers you'), findsOneWidget);
    // For every kind of service, not just gyms.
    expect(find.textContaining('choose Gym'), findsNothing);
    for (final old in ['ask to join', 'Open My gym', 'the day after the current one ends', 'cancel a request']) {
      expect(find.textContaining(old), findsNothing, reason: old);
    }
  });

  for (final MapEntry(key: name, value: size) in {'computer': sizes['computer']!, 'phone': sizes['phone']!}.entries) {
    testWidgets('on a $name the light walks through the steps, one every two seconds', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(tester, size);
      // The dots under the steps say which one is lit.
      Finder dot(int step) => find.bySemanticsLabel(RegExp('^Step $step: '));
      int lit() {
        final on = [
          for (var i = 1; i <= 3; i++)
            if (containsSemantics(isSelected: true).matches(tester.getSemantics(dot(i)), {})) i,
        ];
        expect(on, hasLength(1));
        return on.single;
      }

      await tester.ensureVisible(find.text('Reach your goals'));
      await tester.pumpAndSettle();
      // Mid-screen, clear of the bar along the top.
      await Scrollable.ensureVisible(tester.element(dot(3)), alignment: 0.5);
      await tester.pumpAndSettle();
      // Tapping a dot moves the light there, and it walks on from it.
      await tester.tap(dot(2));
      await tester.pump();
      expect(lit(), 2);
      for (var i = 1; i <= 3; i++) {
        await tester.pump(const Duration(seconds: 2));
        // After the goal it starts again from signing up.
        expect(lit(), (1 + i) % 3 + 1);
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }

  testWidgets('no animated what-it-does panel: the user took it out', (tester) async {
    await show(tester, sizes['computer']!);
    expect(find.text('Membership Management'), findsNothing);
  });

  group('plans for organisations, as the team sets them (Admin -> Organisation plans)', () {
    const all = [
      OrganisationPlan(
        id: 's',
        name: 'Starter',
        tagline: 'For one small place',
        price: 0,
        priceNote: 'No card needed',
        features: ['Members and check-in'],
        excluded: ['Online payments'],
      ),
      OrganisationPlan(
        id: 'g',
        name: 'Growth',
        tagline: 'Most places',
        icon: 'rocket',
        badge: 'Most popular',
        price: 1500,
        comparePrice: 2000,
        featured: true,
        features: ['Everything in Starter', 'Packages and online payments by bank QR'],
      ),
      OrganisationPlan(
        id: 'm',
        name: 'Multi-branch',
        tagline: 'Several places',
        badge: 'New',
        buttonLabel: 'Talk to us',
        buttonLink: 'mailto:hello@healthpro.bt',
        features: ['One account for every branch'],
      ),
      OrganisationPlan(id: 'y', name: 'Yearly', price: 15000, period: PlanPeriod.year),
    ];

    for (final MapEntry(key: name, value: size) in sizes.entries) {
      for (final count in [1, 3, 4]) {
        testWidgets('on a $name, $count of them fit, as set', (tester) async {
          final plans = all.take(count).toList();
          await show(tester, size, overrides: [shownOrganisationPlansProvider.overrideWith((ref) async => plans)]);
          await tester.pump();
          expect(tester.takeException(), isNull);
          // The section's own words, as the team left them (here the first ones).
          expect(find.text('FOR ORGANISATIONS'), findsOneWidget);
          expect(find.text('Plans for your\u00A0organisation'), findsOneWidget);
          expect(inSection('_OrgPlans', find.text('Register your organisation')), findsOneWidget);
          for (final plan in plans) {
            expect(find.text(plan.name), findsOneWidget);
          }
          expect(find.textContaining('Free'), findsOneWidget, reason: 'a price of 0 is free');
          expect(find.text('No card needed'), findsOneWidget);
          expect(find.text('Online\u00A0payments'), findsOneWidget, reason: 'what it does not include, crossed out');
          if (count >= 3) {
            expect(find.textContaining('Nu.\u00A01,500'), findsOneWidget);
            expect(find.textContaining('Nu.\u00A02,000'), findsOneWidget, reason: 'the price it was');
            expect(find.textContaining('/\u00A0month'), findsOneWidget);
            expect(find.textContaining('Ask\u00A0us'), findsOneWidget, reason: 'no price: ask us');
            expect(find.text('Most popular'), findsOneWidget);
            expect(find.text('New'), findsOneWidget);
            expect(find.text('Talk to us'), findsOneWidget, reason: "the plan's own button");
            expect(find.byIcon(Icons.rocket_launch_rounded), findsOneWidget, reason: "the plan's own icon");
          }
          expect(inSection('_OrgPlans', find.text('Get started')), findsNWidgets(count >= 3 ? count - 1 : count));
          if (count == 4) expect(find.textContaining('/\u00A0year'), findsOneWidget);
        });
      }
    }

    testWidgets("the team's own words, and no button when they leave it empty", (tester) async {
      const words = OrganisationPlansPage(
        eyebrow: 'FOR GYMS',
        title: 'Grow with Health Pro',
        accent: 'Health Pro',
        intro: 'Everything a place needs.',
        buttonLabel: null,
      );
      await show(tester, sizes['computer']!, overrides: [
        shownOrganisationPlansProvider.overrideWith((ref) async => all.take(2).toList()),
        organisationPlansPageProvider.overrideWith((ref) async => words),
      ]);
      await tester.pump();
      expect(find.text('FOR GYMS'), findsOneWidget);
      expect(find.text('Grow with Health\u00A0Pro'), findsOneWidget);
      expect(find.textContaining('Everything a place'), findsOneWidget);
      expect(inSection('_OrgPlans', find.text('Register your organisation')), findsNothing);
    });

    testWidgets('the team can hide the whole section', (tester) async {
      await show(tester, sizes['computer']!, overrides: [
        shownOrganisationPlansProvider.overrideWith((ref) async => all.take(2).toList()),
        organisationPlansPageProvider.overrideWith((ref) async => const OrganisationPlansPage(visible: false)),
      ]);
      await tester.pump();
      expect(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_OrgPlanCard'), findsNothing);
      expect(find.text('FOR ORGANISATIONS'), findsNothing);
    });

    testWidgets('with no plan showing, the section is left out', (tester) async {
      await show(tester, sizes['computer']!, overrides: [shownOrganisationPlansProvider.overrideWith((ref) async => [])]);
      await tester.pump();
      expect(find.text('FOR ORGANISATIONS'), findsNothing);
    });
  });

  testWidgets('it claims no member counts, ratings or prices', (tester) async {
    await show(tester, sizes['computer']!);
    for (final madeUp in ['10K+', '10,000', '4.8', 'Nu ', 'Rated']) {
      expect(find.textContaining(madeUp), findsNothing, reason: madeUp);
    }
  });

  group("Bhutan's map, flying into the town (Organisations near you)", () {
    test('every town has its roads and rivers from OpenStreetMap, measured from its centre', () {
      for (final town in MapTown.all) {
        final file = File('assets/welcome/town_${town.key}.bin');
        expect(file.existsSync(), isTrue, reason: town.key);
        final roads = TownRoads.parse(ByteData.sublistView(file.readAsBytesSync()));
        expect(roads.lat, closeTo(town.lat, 1e-9), reason: town.key);
        expect(roads.lng, closeTo(town.lng, 1e-9), reason: town.key);
        expect(roads.roads, isNotEmpty, reason: town.key);
        expect(roads.roads.every((road) => road.kind >= 0 && road.kind <= 4 && road.points.length >= 4), isTrue);
      }
      final thimphu = TownRoads.parse(ByteData.sublistView(File('assets/welcome/town_thimphu.bin').readAsBytesSync()));
      expect(thimphu.roads.length, greaterThan(1000));
      expect(thimphu.roads.where((road) => road.kind == 4), isNotEmpty, reason: 'the Wang Chhu');
    });

    test('a town for every dzongkhag: its main one, or the one nearest the visitor', () {
      for (final dzongkhag in dzongkhags) {
        expect(MapTown.pick(dzongkhag: dzongkhag).dzongkhag, dzongkhag);
      }
      expect(MapTown.pick().name, 'Thimphu');
      expect(MapTown.pick(dzongkhag: 'Paro').name, 'Paro');
      expect(MapTown.pick(dzongkhag: 'Chhukha').name, 'Phuentsholing');
      expect(MapTown.pick(dzongkhag: 'Chhukha', here: const LatLng(26.925, 89.52)).name, 'Gedu');
      expect(MapTown.pick(dzongkhag: 'Sarpang').name, 'Gelephu');
      expect(MapTown.pick(dzongkhag: 'Chhukha', here: const LatLng(27.47, 89.64)).name, 'Phuentsholing');
      expect(MapTown.thimphu.metres(27.4728 + 1 / 110.54, 89.6393).dy, closeTo(-1000, 1));
    });

    test("the 20 dzongkhags from Natural Earth, in the app's spellings, small enough to ship", () {
      final file = File('assets/welcome/bhutan_map.json');
      expect(file.lengthSync(), lessThan(30 * 1024));
      final map = BhutanMapData.parse(file.readAsStringSync());
      expect(map.regions.keys.toSet(), dzongkhags.toSet());
      for (final region in map.regions.values) {
        expect(map.whole.contains(region.label), isTrue, reason: region.name);
        expect(region.bounds.width, greaterThan(20), reason: region.name);
      }
      // Each main town lands in its own dzongkhag (Samdrup Jongkhar's stands
      // on the border, just outside the outline at this scale).
      for (final (name, lat, lng) in dzongkhagTowns) {
        if (name == 'Samdrup Jongkhar') continue;
        expect(map.regionAt(map.project(lat, lng)), name, reason: '$name ($lat, $lng)');
      }
      expect(map.regionAt(map.project(26.95, 91.6)), 'Samdrup Jongkhar');
      // About 1000 units across, longitude scaled by cos(mid-latitude).
      expect(map.size.width, inInclusiveRange(1000, 1100));
      expect(map.cos, closeTo(math.cos(27.45 * math.pi / 180), 0.01));
    });

    test('its paths: relative moves and lines, closed', () {
      final square = parseSvgPath('M10 10l10 0 0 10-10 0z');
      expect(square.getBounds(), const Rect.fromLTWH(10, 10, 10, 10));
      expect(square.contains(const Offset(15, 15)), isTrue);
      final small = parseSvgPath('M1.5 .5l-.5.5.5-.5z');
      expect(small.getBounds().left, closeTo(1, 1e-9));
      expect(small.getBounds().bottom, closeTo(1, 1e-9));
    });

    test('flying in, the town never leaves the frame; far apart, it draws back over both', () {
      const country = Rect.fromLTWH(0, 0, 1048, 786);
      final town = Rect.fromCenter(center: const Offset(260, 330), width: 24, height: 18);
      var width = double.infinity;
      for (var i = 0; i <= 200; i++) {
        final view = flightAt(country, town, i / 200);
        expect(view.contains(town.center), isTrue, reason: 'step $i');
        expect(view.width, lessThanOrEqualTo(width + 1e-9));
        width = view.width;
      }
      final end = flightAt(country, town, 1);
      expect(end.center.dx, closeTo(town.center.dx, 1e-6));
      expect(end.width, closeTo(town.width, 1e-6));
      // Out again: the whole country at the end.
      expect(flightAt(town, country, 1).width, closeTo(country.width, 1e-6));
      // Thimphu to Trashigang: back out until both show, then in.
      final east = Rect.fromCenter(center: const Offset(900, 380), width: 24, height: 18);
      final over = flightOver(town, east)!;
      final middle = flightAt(town, east, 0.5, over: over);
      expect(middle.contains(town.center) && middle.contains(east.center), isTrue);
      expect(flightOver(town, town.shift(const Offset(5, 0))), isNull, reason: 'close by: straight there');
    });

    Future<GoRouter> open(WidgetTester tester, {LatLng? here, bool still = false, bool wait = true}) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const GymWelcomePage()),
        GoRoute(path: GymRoutes.gym, builder: (_, state) => Text('Place ${state.pathParameters['id']}')),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: withPlaces(here: here),
        child: MaterialApp.router(
          theme: AppTheme.light,
          routerConfig: router,
          builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: still), child: child!),
        ),
      ));
      // The map's shapes and the town's streets come from the package's files.
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(seconds: 1));
      await Scrollable.ensureVisible(tester.element(named('_PlacesMap')), alignment: 0.5);
      await tester.pump();
      if (wait) {
        // In view: the dzongkhags rise, then it flies in by itself and the pins drop in.
        for (var i = 0; i < 70; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          if (i == 30) await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        }
      }
      return router;
    }

    Finder pin(String label) => find.bySemanticsLabel(label);
    Finder inBar(String label) => find.descendant(of: named('_MapBar'), matching: find.bySemanticsLabel(label));

    testWidgets('in view, it flies by itself into the busiest dzongkhag; its pins open their places', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      // The bar: all of Bhutan, then each dzongkhag with places, the most first.
      expect(inBar('Bhutan'), findsOneWidget);
      expect(inBar('Thimphu, 3 places'), findsOneWidget);
      expect(inBar('Paro, 1 place'), findsOneWidget);
      expect(tester.getTopLeft(inBar('Thimphu, 3 places')).dx, lessThan(tester.getTopLeft(inBar('Paro, 1 place')).dx));
      // In the town its streets show, with their credit.
      expect(find.semantics.byLabel('© OpenStreetMap'), findsOne);
      expect(find.text('© OpenStreetMap').hitTestable(), findsOneWidget);
      // Zoomed into Thimphu: its three pins, no clusters.
      for (final name in ['Alpha Gym, Changzamtog', 'Olakha Fitness, Olakha', 'Blue Lane Pool, Changzamtog']) {
        expect(pin(name), findsOneWidget, reason: name);
      }
      expect(find.bySemanticsLabel(RegExp(r'Zoom in$')).hitTestable(), findsNothing);
      await tester.tap(pin('Blue Lane Pool, Changzamtog'));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(find.text('Place p'), findsOneWidget);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('the keyboard reaches each pin, and Enter opens its place', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      Focus.of(tester.element(find.descendant(of: named('_Pin'), matching: find.byType(GestureDetector)).first)).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(find.textContaining('Place '), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a row in the list and its pin light together', (tester) async {
      await open(tester);
      final row = find.descendant(of: named('_PlacesList'), matching: find.text('Alpha Gym'));
      final map = named('_PlacesMap');
      expect(find.descendant(of: map, matching: find.text('Alpha Gym')), findsNothing);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(row));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      // Its card over its pin, and the pin grown.
      expect(find.descendant(of: map, matching: find.text('Alpha Gym')), findsOneWidget);
      final grown = tester.widgetList<AnimatedScale>(find.descendant(of: named('_Pin'), matching: find.byType(AnimatedScale)));
      expect(grown.where((s) => s.scale > 1).length, 1);
      // And the other way: a pin under the mouse lights its row.
      await mouse.moveTo(tester.getCenter(pin('Olakha Fitness, Olakha')) + const Offset(0, -4));
      await tester.pump(const Duration(milliseconds: 300));
      final lit = tester.widgetList<AnimatedContainer>(find.descendant(of: named('_PlaceRow'), matching: find.byType(AnimatedContainer)));
      expect(lit.where((c) => (c.decoration as BoxDecoration).border!.top.color != Colors.transparent).length, 1);
      await mouse.removePointer();
    });

    testWidgets('back out to Bhutan: each dzongkhag with places beckons; one without offers to register one there', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      // The list follows the map: in Thimphu, only Thimphu's places.
      Finder listed(String name) => find.descendant(of: named('_PlacesList'), matching: find.text(name));
      expect(listed('Alpha Gym'), findsOneWidget);
      expect(listed('Chhu Gym'), findsNothing);
      await tester.tap(inBar('Bhutan'));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(listed('Alpha Gym'), findsOneWidget);
      expect(listed('Chhu Gym'), findsOneWidget, reason: 'all of Bhutan again');
      expect(find.bySemanticsLabel('Thimphu, 3 places. Zoom in'), findsOneWidget);
      expect(find.bySemanticsLabel('Paro, 1 place. Zoom in'), findsOneWidget);
      expect(pin('Alpha Gym, Changzamtog').hitTestable(), findsNothing, reason: 'no pins from afar');
      expect(find.semantics.byLabel('© OpenStreetMap'), findsNothing, reason: 'no streets, no credit');
      expect(find.text('© OpenStreetMap').hitTestable(), findsNothing);
      // Gasa has none: its note, and the way to register one.
      await tester.tap(find.descendant(of: named('_PlacesMap'), matching: find.text('Gasa')));
      await tester.pump();
      expect(find.text('No places in Gasa yet'), findsOneWidget);
      expect(find.text('Register it'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pump();
      expect(find.text('No places in Gasa yet'), findsNothing);
      // Paro's cluster flies in.
      await tester.tap(find.bySemanticsLabel('Paro, 1 place. Zoom in'));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(pin('Chhu Gym, Bondey'), findsOneWidget);
      expect(listed('Chhu Gym'), findsOneWidget);
      expect(listed('Alpha Gym'), findsNothing, reason: "only Paro's places");
      // And back to all of Bhutan from the list.
      await tester.tap(find.bySemanticsLabel('Show all of Bhutan'));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(listed('Alpha Gym'), findsOneWidget);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('where the visitor is, it flies there instead', (tester) async {
      await open(tester, here: const LatLng(27.4300, 89.4150));
      await tester.tap(find.descendant(of: named('_Pin'), matching: find.byType(CustomPaint)).hitTestable().first);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(find.text('Place c'), findsOneWidget, reason: "Paro's one place");
    });

    testWidgets('with Reduce motion it opens on the town at once', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, still: true, wait: false);
      await tester.pump();
      expect(pin('Alpha Gym, Changzamtog').hitTestable(), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'Zoom in$')).hitTestable(), findsNothing);
      semantics.dispose();
    });
  });
}
