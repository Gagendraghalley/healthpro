import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:health_pro_core/src/auth/auth_screens.dart' show WelcomeScreen;

/// The image the mark asked for.
String shownImage(WidgetTester tester) {
  final image = tester.widget<Image>(find.byType(Image)).image;
  return (image as AssetImage).assetName;
}

/// Every picture the logo shows.
List<String> shownImages(WidgetTester tester) =>
    [for (final image in tester.widgetList<Image>(find.byType(Image))) (image.image as AssetImage).assetName];

void main() {
  // These are about the logo's light too.
  setUp(() => debugLogoBeamStill = false);
  tearDown(() => debugLogoBeamStill = true);

  group('the logo', () {
    testWidgets('as it is in light, white lettering in dark, no tile', (tester) async {
      await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const HealthProLogo()));
      expect(shownImages(tester), ['assets/images/logo.webp']);
      expect(find.bySemanticsLabel('Health Pro'), findsOneWidget);

      await tester.pumpWidget(MaterialApp(theme: AppTheme.dark, home: const HealthProLogo(markOnly: true)));
      await tester.pumpAndSettle(); // the theme fades from light to dark
      expect(shownImage(tester), 'assets/images/mark_on_dark.webp'); // its outline white, as the whole logo's
      expect(find.byType(DecoratedBox), findsNothing);
    });

    testWidgets('the same logo, the 3D picture, in both themes', (tester) async {
      for (final (theme, picture) in [(AppTheme.light, 'logo.webp'), (AppTheme.dark, 'logo_on_dark.webp')]) {
        await tester.pumpWidget(MaterialApp(theme: theme, home: const Center(child: HealthProLogo())));
        await tester.pumpAndSettle();
        expect(shownImages(tester), ['assets/images/$picture'], reason: 'never drawn in code');
        expect(tester.getSize(find.byType(HealthProLogo)).width, closeTo(56 * HealthProLogo.aspectRatio, 0.01));
      }
      await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const Center(child: HealthProLogo(markOnly: true))));
      await tester.pumpAndSettle(); // the theme fades back to light
      expect(shownImage(tester), 'assets/images/mark.webp');
      expect(tester.getSize(find.byType(HealthProLogo)), const Size(56, 56));
    });

    testWidgets('the bar logo too, at the pixels it was made for', (tester) async {
      await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const Center(child: HealthProBarLogo())));
      expect(shownImage(tester), 'assets/images/bar_logo.webp');
      expect(tester.getSize(find.byType(Image)), Size(HealthProBarLogo.width.toDouble(), HealthProBarLogo.height));
      await tester.pumpWidget(MaterialApp(theme: AppTheme.dark, home: const Center(child: HealthProBarLogo(onDark: true))));
      await tester.pumpAndSettle();
      expect(shownImage(tester), 'assets/images/bar_logo_on_dark.webp');
      expect(tester.getSize(find.byType(Image)).width, HealthProBarLogo.width);
    });

    testWidgets('places that are navy in both themes ask for the white one', (tester) async {
      await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const HealthProLogo(onDark: true)));
      expect(shownImages(tester), ['assets/images/logo_on_dark.webp']);
    });

    testWidgets('is as wide as its shape, and shrinks to fit a narrow place', (tester) async {
      Widget page(Widget child) => Directionality(textDirection: TextDirection.ltr, child: Center(child: child));
      await tester.pumpWidget(page(const HealthProLogo(height: 54, onDark: true)));
      expect(tester.getSize(find.byType(HealthProLogo)), const Size(54 * HealthProLogo.aspectRatio, 54));
      await tester.pumpWidget(page(const SizedBox(width: 120, child: HealthProLogo(height: 54, onDark: true))));
      expect(tester.getSize(find.byType(HealthProLogo)).width, 120);
      expect(tester.takeException(), isNull);
    });

    testWidgets('stands still, so it is never caught half-way where it is saved as a picture', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: HealthProLogo(onDark: true)));
      await tester.pump(const Duration(seconds: 3));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    test('every picture it can ask for is in the package', () {
      for (final part in HealthProLogo.parts) {
        final path = HealthProLogo.assetFor(part);
        expect(File(path).existsSync(), isTrue, reason: path);
      }
    });
  });

  group('the splash', () {
    Future<void> showSplash(WidgetTester tester, Size screen, {ThemeData? theme}) async {
      tester.view.physicalSize = screen;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(theme: theme, home: const HealthProSplash()));
    }

    testWidgets('the logo is dead centre, 240 wide on a phone, as the launch screens draw it', (tester) async {
      await showSplash(tester, const Size(390, 844));
      final logo = tester.getRect(find.byType(HealthProLogo));
      expect(logo.center, const Offset(195, 422));
      expect(logo.width, 240);
      expect(logo.height, closeTo(240 * 375 / 1169, 0.01));
    });

    testWidgets('in dark, the same logo at the same size', (tester) async {
      await showSplash(tester, const Size(390, 844), theme: AppTheme.dark);
      final logo = tester.getRect(find.byType(HealthProLogo));
      expect(logo.center, const Offset(195, 422));
      expect(logo.width, 240);
      expect(logo.height, closeTo(240 * 375 / 1169, 0.01));
    });

    testWidgets('320 wide on a computer', (tester) async {
      await showSplash(tester, const Size(1440, 900));
      final logo = tester.getRect(find.byType(HealthProLogo));
      expect(logo.center, const Offset(720, 450));
      expect(logo.width, 320);
    });

    /// The splash's background.
    Color background(WidgetTester tester) => tester
        .widget<ColoredBox>(find.descendant(of: find.byType(HealthProSplash), matching: find.byType(ColoredBox)).first)
        .color;

    testWidgets('in the light, the logo on white, as the launch screens', (tester) async {
      await showSplash(tester, const Size(390, 844), theme: AppTheme.light);
      await tester.pump(const Duration(seconds: 1));
      expect(shownImages(tester), ['assets/images/logo.webp']);
      expect(background(tester), HealthProSplash.lightBackground);
    });

    testWidgets('in the dark, its logo on the app\'s navy, as web/index.html', (tester) async {
      await showSplash(tester, const Size(390, 844), theme: AppTheme.dark);
      await tester.pump(const Duration(seconds: 1));
      expect(shownImages(tester), ['assets/images/logo_on_dark.webp']);
      expect(background(tester), HealthProSplash.darkBackground);
      expect(HealthProSplash.darkBackground, BrandColors.navy);
    });

    testWidgets('it says it is loading, the bar under the logo', (tester) async {
      final semantics = tester.ensureSemantics();
      await showSplash(tester, const Size(390, 844), theme: AppTheme.light);
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      // The bar sits under the logo.
      final logo = tester.getRect(find.byType(HealthProLogo));
      final bar = tester.getRect(find.bySemanticsLabel('Loading'));
      expect(bar.top, closeTo(logo.bottom + HealthProSplash.barGap, 0.001));
      expect(bar.center.dx, logo.center.dx);
      semantics.dispose();
    });
  });

  testWidgets('the gate shows the splash until ready, then fades to the page', (tester) async {
    Widget gate(bool ready) => MaterialApp(home: SplashGate(ready: ready, builder: (_) => const Text('the page')));
    await tester.pumpWidget(gate(false));
    expect(find.byType(HealthProSplash), findsOneWidget);
    expect(find.text('the page'), findsNothing);

    await tester.pumpWidget(gate(true));
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byType(HealthProSplash), findsOneWidget, reason: 'still fading out');
    expect(find.text('the page'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byType(HealthProSplash), findsNothing);
    expect(find.text('the page'), findsOneWidget);
  });

  testWidgets('the logo comes alive while it waits (a light round the heart), gone with less motion', (tester) async {
    Widget splash({required bool still}) => MaterialApp(
          builder: (context, child) =>
              MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: still), child: child!),
          home: const HealthProSplash(),
        );
    final light = find.descendant(of: find.byType(LogoBeam), matching: find.byType(CustomPaint));
    await tester.pumpWidget(splash(still: false));
    final logo = tester.getSize(find.byType(HealthProLogo));
    await tester.pump(const Duration(milliseconds: 700));
    expect(light, findsOneWidget);
    expect(tester.getSize(find.byType(LogoBeam)), logo, reason: 'the light keeps the logo its size');

    await tester.pumpWidget(splash(still: true));
    expect(light, findsNothing, reason: 'no frozen light');
    expect(find.byType(HealthProLogo), findsOneWidget);
  });

  test('every splash runs on one clock, so the next carries on from the last rather than starting again', () async {
    const cycle = Duration(seconds: 1);
    final first = HealthProSplash.phaseOf(cycle);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final later = HealthProSplash.phaseOf(cycle);
    expect((later - first + 1) % 1, closeTo(0.3, 0.1));
  });

  testWidgets('the Welcome page\'s splash shows at once; only the page builds itself up', (tester) async {
    final modules = Completer<List<HealthProModule>>();
    await tester.pumpWidget(ProviderScope(
      overrides: [enabledModulesProvider.overrideWith((ref) => modules.future)],
      child: const MaterialApp(home: WelcomeScreen()),
    ));
    expect(find.byType(HealthProSplash), findsOneWidget);
    expect(find.ancestor(of: find.byType(HealthProSplash), matching: find.byType(PageReveal)), findsNothing);

    modules.complete(const []);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(HealthProSplash), findsNothing);
    expect(find.byType(PageReveal), findsOneWidget);
  });

  testWidgets('signed in, the frame shows the splash while the modules load', (tester) async {
    final modules = Completer<List<HealthProModule>>();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('u1'),
        enabledModulesProvider.overrideWith((ref) => modules.future),
      ],
      child: const MaterialApp(home: AppShell(location: '/home', child: Text('the page'))),
    ));
    expect(find.byType(HealthProSplash), findsOneWidget);
    expect(find.text('the page'), findsNothing);

    modules.complete(const []);
    await tester.pumpAndSettle();
    expect(find.byType(HealthProSplash), findsNothing);
    expect(find.text('the page'), findsOneWidget);
  });

  testWidgets('the loader spins, and says what it is waiting for', (tester) async {
    final semantics = tester.ensureSemantics();
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: const Center(child: HealthProLoader(size: 56, semanticsLabel: 'Loading gyms')),
      ));
      expect(tester.getSize(find.byType(HealthProLoader)), const Size(56, 56));
      expect(find.bySemanticsLabel('Loading gyms'), findsOneWidget);
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
      expect(tester.binding.hasScheduledFrame, isTrue);
    }
    // Small: the orange arc alone.
    await tester.pumpWidget(const MaterialApp(home: Center(child: HealthProLoader(size: 20))));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets("pages waiting on data show the shape of what's coming, shimmering", (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: AsyncValueView<int>(value: const AsyncLoading(), data: (n) => Text('$n')),
    ));
    expect(find.byType(LoadingSkeleton), findsOneWidget);
    expect(find.byType(Shimmer), findsOneWidget);
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
  });

  testWidgets('a skeleton fits a small box and a list alike', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Column(children: [SizedBox(height: 60, child: LoadingSkeleton()), LoadingSkeleton.rows()]),
    ));
    expect(tester.takeException(), isNull);
  });
}
