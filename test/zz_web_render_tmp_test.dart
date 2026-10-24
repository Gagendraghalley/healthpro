// TEMPORARY: renders web pages at desktop width, printed as base64 PNG. Delete after.
@TestOn('browser')
library;

import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sports_services/app.dart';
import 'package:sports_services/core/constants/app_constants.dart';
import 'package:sports_services/core/router/route_names.dart';

import 'helpers/fakes.dart';

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> assets) async {
    final loader = FontLoader(family);
    for (final a in assets) {
      loader.addFont(rootBundle.load(a));
    }
    await loader.load();
  }

  await load('PlusJakartaSans', [
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) 'assets/fonts/PlusJakartaSans-$w.ttf',
  ]);
}

Future<void> _shot(WidgetTester tester, String name) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final b64 = base64Encode(bytes!.buffer.asUint8List());
    // ignore: avoid_print
    print('PNG-BEGIN $name');
    for (var i = 0; i < b64.length; i += 4000) {
      // ignore: avoid_print
      print('PNG-LINE ${b64.substring(i, i + 4000 > b64.length ? b64.length : i + 4000)}');
    }
    // ignore: avoid_print
    print('PNG-END $name');
  });
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  Future<void> open(WidgetTester tester, String route, {String role = UserRole.player}) async {
    await tester.runAsync(() => _loadFonts().timeout(const Duration(seconds: 20), onTimeout: () {
          // ignore: avoid_print
          print('FONTS TIMED OUT');
        }));
    final mine = venue(manager: role == UserRole.groundManager ? me : 'tashi');
    await pumpApp(tester,
        role: role,
        loggedIn: true,
        hasPassword: true,
        venues: [mine],
        grounds: [ground()],
        app: const BhutanServicesApp());
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    await _settle(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go(route);
    await _settle(tester);
  }

  testWidgets('book', (tester) async {
    await open(tester, Routes.bookGroundFor('venue-1', 'ground-1'));
    await _shot(tester, 'web_book');
  });

  testWidgets('venue page', (tester) async {
    await open(tester, Routes.venueDetailsFor('venue-1'));
    await _shot(tester, 'web_venue');
  });

  testWidgets('manager home', (tester) async {
    await open(tester, Routes.managerHome, role: UserRole.groundManager);
    await _shot(tester, 'web_manager');
  });

  testWidgets('tournament form', (tester) async {
    await open(tester, Routes.addTournamentFor('venue-1'), role: UserRole.groundManager);
    await _shot(tester, 'web_tournament_form');
  });

  testWidgets('grounds list', (tester) async {
    await open(tester, Routes.grounds);
    await _shot(tester, 'web_grounds');
  });
}
