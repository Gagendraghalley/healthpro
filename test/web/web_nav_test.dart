import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sports_services/core/strings/app_strings.dart';
import 'package:sports_services/web/pages/web_welcome_page.dart';
import 'package:sports_services/web/web_strings.dart';
import 'package:sports_services/web/web_theme.dart';

import '../helpers/fakes.dart';

// The website's bar (lib/web/pages/web_welcome_page.dart), in its own font,
// Inter (web/fonts), so the widths are the browser's.

Future<void> loadInter() async {
  final loader = FontLoader('Inter');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    final bytes = File('web/fonts/Inter-$weight.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
  }
  await loader.load();
}

/// [text] on the bar itself, not in the menu or further down the page.
Finder onBar(WidgetTester tester, String text) =>
    find.byWidgetPredicate((w) => w is Text && w.data == text && tester.getTopLeft(find.byWidget(w)).dy < 60);

void main() {
  testWidgets('Register your ground is on the bar at every width, and nothing runs off it', (tester) async {
    await tester.runAsync(loadInter);
    var registered = 0;
    await pumpApp(
      tester,
      app: MaterialApp(
        theme: WebTheme.dark,
        home: WebWelcomePage(onLogIn: () {}, onSignUp: () {}, onRegisterGround: () => registered++),
      ),
    );

    // Larger text too, as a browser set to bigger text, or before the font has come.
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final scale in [1.3, 1.6]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      for (final width in [900.0, 1000.0, 1104.0, 1280.0, 1920.0]) {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull, reason: 'the bar fits at $width, text at $scale');
        expect(onBar(tester, AppStrings.registerGround), findsOneWidget, reason: 'on the bar at $width, text at $scale');
      }
    }
    tester.platformDispatcher.clearTextScaleFactorTestValue();

    for (final width in [900.0, 1000.0, 1100.0, 1280.0, 1920.0]) {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull, reason: 'the bar fits at $width');
      expect(onBar(tester, AppStrings.registerGround), findsOneWidget, reason: 'on the bar at $width');
      // Room to spare beside Log in, for text before the font has come.
      final gap = tester.getTopLeft(onBar(tester, AppStrings.logIn)).dx -
          tester.getTopRight(onBar(tester, AppStrings.registerGround)).dx;
      expect(gap, greaterThan(70), reason: 'room beside Log in at $width');
    }
    // Light or dark, on the bar where there's room (1920 wide, as left above).
    expect(find.byTooltip(AppStrings.switchTheme(toDark: false)), findsOneWidget);

    await tester.tap(onBar(tester, AppStrings.registerGround));
    expect(registered, 1);

    // A phone's browser: in the menu.
    tester.view.physicalSize = const Size(400, 900);
    await tester.pump(const Duration(milliseconds: 500));
    expect(onBar(tester, AppStrings.registerGround), findsNothing);
    await tester.tap(find.byTooltip(WebStrings.menu));
    await tester.pump(); // the sheet starts up, then is all the way up
    await tester.pump(const Duration(milliseconds: 500));
    // Light or dark is in the menu, the bar having no room for it.
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text(AppStrings.switchTheme(toDark: false))),
        findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text(AppStrings.registerGround)));
    await tester.pump(const Duration(milliseconds: 500));
    expect(registered, 2);
  });

  testWidgets('the features guide is offered for venue owners and in the footer, and comes with the website',
      (tester) async {
    await pumpApp(
      tester,
      app: MaterialApp(
        theme: WebTheme.dark,
        home: WebWelcomePage(onLogIn: () {}, onSignUp: () {}, onRegisterGround: () {}),
      ),
    );
    expect(find.text(WebStrings.featuresGuide, skipOffstage: false), findsOneWidget);
    expect(find.text(WebStrings.footerFeaturesGuide, skipOffstage: false), findsOneWidget);

    // What the links open: web/ is copied into the website as it is.
    final guide = File('web/kuzu-help-features.pdf').readAsBytesSync();
    expect(String.fromCharCodes(guide.take(5)), '%PDF-');
  });
}
