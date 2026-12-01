import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gym_membership/gym_membership.dart';
import 'package:gym_membership/src/screens/public_screens.dart';
import 'package:gym_membership/src/welcome/gym_welcome_page.dart';
import 'package:gym_membership/src/welcome/town_map.dart';
import 'package:health_pro_core/health_pro_core.dart';

/// The client's words, each phrase held on one line, at the top of the green
/// (the user's call: none on the photos, and no Right near you.). Each phrase
/// rises out of its own line, so each is a line of its own.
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

void main() {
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

  /// A place's pin, by its name (its kind shows under it).
  Finder pinOf(String name) => find.byTooltip(RegExp('^$name'));

  group("the user's layout", () {
    // Once the places have loaded, and asking for the location has failed
    // (tests have no location service).
    Future<void> open(WidgetTester tester, Size size, List<Override> overrides) async {
      await show(tester, size, overrides: overrides);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(seconds: 1));
    }

    /// Opens the area drop-down, showing [label].
    Future<void> openAreas(WidgetTester tester, String label) async {
      await tester.tap(find.text(label));
      await tester.pump();
    }

    /// Chooses [label] in the open drop-down (scrolled to, when its list is long).
    Future<void> choose(WidgetTester tester, String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pump(); // a menu item acts after the frame that closes it
      await tester.pump();
    }

    testWidgets('until it knows where you are: no place named; Thimphu\'s first areas and those with places, in one drop-down',
        (tester) async {
      await open(tester, const Size(1440, 900), withPlaces());
      expect(find.text(words1), findsOneWidget);
      expect(find.text(words2), findsOneWidget);
      expect(find.text(gone), findsNothing, reason: 'the user took Right near you. out');
      // On the green, right of the photos; nothing written on the photos.
      for (final line in [words1, words2]) {
        expect(tester.getTopLeft(find.text(line)).dx, greaterThan(720), reason: line);
      }
      expect(find.text('HEALTH & WELLNESS IN BHUTAN'), findsNothing, reason: 'the user took the label over it out');
      expect(find.text('Where are you looking?'), findsOneWidget);
      expect(find.text('Where in Thimphu are you looking?'), findsNothing, reason: "the user's call: no fixed place");
      // Every kind of service under it, all told.
      expect(find.text('What are you'), findsOneWidget);
      expect(find.text('3 places'), findsOneWidget);
      expect(find.text('1 place'), findsOneWidget);
      expect(find.text('Coming soon'), findsOneWidget);
      expect(find.text('Olakha'), findsNothing, reason: 'the areas wait in the drop-down');
      await openAreas(tester, 'Choose your area');
      // The client's first areas, every town with a place, the other dzongkhags.
      for (final area in ['Use my location', 'All of Thimphu', 'Babesa', 'Changzamtog', 'Motithang', 'Olakha', 'Paro']) {
        expect(find.text(area), findsOneWidget, reason: area);
      }
      expect(find.text('Bondey'), findsNothing, reason: "Paro's areas wait until Paro is chosen");
      expect(tester.takeException(), isNull);
    });

    testWidgets('in Olakha: "in Thimphu", Olakha chosen, each kind counted there', (tester) async {
      await open(tester, const Size(1440, 900), withPlaces(here: const LatLng(27.4400, 89.6560)));
      expect(find.text('Where in Thimphu are you looking?'), findsOneWidget);
      expect(find.text('1 place in Olakha'), findsOneWidget);
      expect(find.text('None in Olakha · 1 elsewhere'), findsOneWidget);
      await openAreas(tester, 'Olakha');
      expect(find.text('Motithang'), findsOneWidget);
      expect(find.text('Use my location'), findsNothing);
    });

    testWidgets('in Bumthang, with no places yet: "in Bumthang", and none there', (tester) async {
      await open(tester, const Size(1440, 900), withPlaces(here: const LatLng(27.549, 90.752)));
      expect(find.text('Where in Bumthang are you looking?'), findsOneWidget);
      expect(find.text('All of Bumthang'), findsOneWidget);
      expect(find.text('None in Bumthang · 3 elsewhere'), findsOneWidget);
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
      expect(find.text('None in Motithang · 3 elsewhere'), findsOneWidget);
      await openAreas(tester, 'Motithang');
      await choose(tester, 'Olakha');
      expect(find.text('1 place in Olakha'), findsOneWidget);
      expect(find.text('None in Olakha · 1 elsewhere'), findsOneWidget);
      final container = ProviderScope.containerOf(tester.element(find.byType(GymWelcomePage)));
      expect(container.read(servicesAreaProvider), (dzongkhag: 'Thimphu', town: 'Olakha'));
    });

    testWidgets('the slides keep going round', (tester) async {
      await open(tester, const Size(1440, 900), withPlaces());
      // Three times through the five slides.
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(seconds: 6));
      }
      expect(find.byTooltip('Pause the slides'), findsOneWidget);
    });

    testWidgets('nothing covers the slides: no sample member card or check-in', (tester) async {
      for (final size in const [Size(1440, 900), Size(390, 844)]) {
        await open(tester, size, withPlaces());
        for (final gone in ['Example member card', 'Checked in', 'Sample']) {
          expect(find.text(gone), findsNothing, reason: gone);
        }
      }
    });

    testWidgets('no moving ribbons of kinds under the top (the user took them out); what it has counts up', (tester) async {
      await open(tester, const Size(1440, 900), withPlaces());
      expect(find.text('GYM'), findsNothing);
      expect(find.text('SWIMMING POOL'), findsNothing);
      // The number over each label, once its section has come into view.
      String counted(String label) => tester
          .widget<Text>(find
              .descendant(
                  of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first,
                  matching: find.byType(Text))
              .first)
          .data!;
      await tester.ensureVisible(find.text('What are you'));
      await tester.pump(); // it comes into view, and starts counting
      await tester.pump(const Duration(seconds: 2));
      expect(counted('PLACES'), '4');
      expect(counted('KINDS OF SERVICE'), '2');
      expect(counted('DZONGKHAGS'), '2');
    });

    testWidgets('under Explore services, what it has (real counts); back to top once the top is out of sight', (tester) async {
      await open(tester, const Size(1440, 900), withPlaces());
      await tester.pump(const Duration(seconds: 3)); // counted up
      expect(find.text('4 places on Health Pro'), findsOneWidget);
      expect(find.text('2 kinds of service in 2 dzongkhags'), findsOneWidget);
      // One picture for each kind with places, and none for the kind with none yet.
      expect(find.byTooltip('Gym'), findsOneWidget);
      expect(find.byTooltip('Swimming Pool'), findsOneWidget);
      expect(find.byTooltip('Massage'), findsNothing);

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
      await tester.ensureVisible(find.text('Swimming Pool'));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Swimming Pool'));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(find.text('Places: swimming'), findsOneWidget);
      expect(tester.takeException(), isNull);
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
  });

  const sizes = {'phone': Size(390, 844), 'tablet': Size(820, 1180), 'computer': Size(1440, 900)};

  for (final MapEntry(key: name, value: size) in sizes.entries) {
    for (final dark in [false, true]) {
      testWidgets('Welcome fits a $name, white even when the app is ${dark ? 'dark' : 'light'}', (tester) async {
        await show(tester, size, dark: dark);
        // The whole page is laid out (it scrolls as one), so an overflow
        // anywhere on it fails here.
        expect(tester.takeException(), isNull);
        final page = tester.widget<Scaffold>(find.byType(Scaffold).first);
        expect(page.backgroundColor, LightColors.background);
        expect(find.text('Perfect Plan'), findsOneWidget);
        expect(find.text('Questions?'), findsOneWidget);
      });
    }
  }

  for (final MapEntry(key: name, value: size) in sizes.entries) {
    testWidgets('on a $name the bar has only the logo and Log in / Sign up', (tester) async {
      await show(tester, size);
      expect(find.text('Log in / Sign up'), findsOneWidget);
      for (final gone in [find.text('Ask AI'), find.byTooltip('Ask AI'), find.byType(ThemeModeButton), find.byType(GlobalSearchBox),
        find.byTooltip('Search services'), find.byTooltip('Register as a professional')]) {
        expect(gone, findsNothing);
      }
      // Registering stays in the footer, far below the bar.
      expect(tester.getTopLeft(find.text('Register as a professional')).dy, greaterThan(1000));
    });
  }

  testWidgets('a question opens to its answer', (tester) async {
    await show(tester, sizes['computer']!);
    const question = 'What payment methods are accepted?';
    // Scrolled to, the questions rise into place; then they're where a
    // second look finds them.
    await tester.ensureVisible(find.text(question));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(question));
    await tester.pumpAndSettle();
    expect(find.textContaining('enter the journal number (JRN)'), findsNothing);
    await tester.tap(find.text(question));
    await tester.pumpAndSettle();
    expect(find.textContaining('enter the journal number (JRN)'), findsOneWidget);
  });

  testWidgets('the answers follow how gyms work today: the front desk registers members', (tester) async {
    await show(tester, sizes['computer']!);
    const question = 'How do I join a service?';
    await tester.ensureVisible(find.text(question));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(question));
    await tester.pumpAndSettle();
    await tester.tap(find.text(question));
    await tester.pumpAndSettle();
    expect(find.textContaining('the front desk registers you'), findsOneWidget);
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
          for (var i = 1; i <= 5; i++)
            if (containsSemantics(isSelected: true).matches(tester.getSemantics(dot(i)), {})) i,
        ];
        expect(on, hasLength(1));
        return on.single;
      }

      await tester.ensureVisible(find.text('Achieve Goals'));
      await tester.pumpAndSettle();
      // Mid-screen, clear of the bar along the top.
      await Scrollable.ensureVisible(tester.element(dot(5)), alignment: 0.5);
      await tester.pumpAndSettle();
      // Tapping a dot moves the light there, and it walks on from it.
      await tester.tap(dot(4));
      await tester.pump();
      expect(lit(), 4);
      for (var i = 1; i <= 5; i++) {
        await tester.pump(const Duration(seconds: 2));
        // After the goal it starts again from signing up.
        expect(lit(), (3 + i) % 5 + 1);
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

  testWidgets('it claims no member counts, ratings or prices', (tester) async {
    await show(tester, sizes['computer']!);
    for (final madeUp in ['10K+', '10,000', '4.8', 'Nu ', 'Rated']) {
      expect(find.textContaining(madeUp), findsNothing, reason: madeUp);
    }
  });

  group("the visitor's town on a map, under the top (the user's call)", () {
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
      // In Thimphu, having chosen Chhukha: its main town, not the one nearest.
      expect(MapTown.pick(dzongkhag: 'Chhukha', here: const LatLng(27.47, 89.64)).name, 'Phuentsholing');
      expect(MapTown.thimphu.metres(27.4728 + 1 / 110.54, 89.6393).dy, closeTo(-1000, 1));
    });

    Future<GoRouter> open(WidgetTester tester, {LatLng? here, List<Venue> more = const []}) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const GymWelcomePage()),
        GoRoute(path: GymRoutes.gym, builder: (_, state) => Text('Place ${state.pathParameters['id']}')),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          ...withPlaces(here: here),
          if (more.isNotEmpty) moduleVenuesProvider.overrideWith((ref, module) async => [...places, ...more]),
        ],
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(seconds: 1));
      await tester.ensureVisible(find.byType(TownMap));
      // The map settles and the pins drop in, frame by frame.
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      return router;
    }

    testWidgets("until it knows where you are: Bhutan's, no town named, over Thimphu's streets; each pin opens its place",
        (tester) async {
      await open(tester);
      expect(find.text('Bhutan’s most flexible fitness membership'), findsOneWidget);
      expect(find.textContaining('Thimphu’s'), findsNothing);
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
      expect(find.byTooltip('Find services in Thimphu'), findsOneWidget);
      // Every place in Thimphu, each with its kind; none from Paro.
      for (final name in ['Alpha Gym', 'Olakha Fitness', 'Blue Lane Pool']) {
        expect(pinOf(name), findsOneWidget, reason: name);
      }
      expect(find.byTooltip('Blue Lane Pool\nSwimming Pool'), findsOneWidget);
      expect(pinOf('Chhu Gym'), findsNothing);
      expect(find.textContaining('4 places on Health Pro across Bhutan'), findsOneWidget);
      await tester.tap(pinOf('Blue Lane Pool'));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(find.text('Place p'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets("in Thimphu: Thimphu's", (tester) async {
      await open(tester, here: const LatLng(27.4655, 89.6420));
      expect(find.text('Thimphu’s most flexible fitness membership'), findsOneWidget);
      expect(find.byTooltip('Find services in Thimphu'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('in Paro: Paro on the map, and its places pinned', (tester) async {
      await open(tester,
          here: const LatLng(27.4300, 89.4150),
          more: [placeAt('d', 'Paro Wellness', 27.4310, 89.4100, dzongkhag: 'Paro', town: 'Bondey')]);
      expect(find.text('Paro’s most flexible fitness membership'), findsOneWidget);
      expect(find.byTooltip('Find services in Paro'), findsOneWidget);
      // Chhu Gym stands by the town's centre, under the large pin: moved just clear of it.
      expect(pinOf('Paro Wellness'), findsOneWidget);
      expect(pinOf('Chhu Gym'), findsOneWidget);
      expect(pinOf('Blue Lane Pool'), findsNothing);
      expect(find.textContaining('2 places on Health Pro in Bondey'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a place far out of town in the area shown: the map draws back until it is on it', (tester) async {
      await open(tester,
          here: const LatLng(27.4300, 89.4150),
          more: [placeAt('e', 'Drukgyel Retreat', 27.4950, 89.3300, dzongkhag: 'Paro', town: 'Bondey')]);
      expect(pinOf('Drukgyel Retreat'), findsOneWidget);
      expect(pinOf('Chhu Gym'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
