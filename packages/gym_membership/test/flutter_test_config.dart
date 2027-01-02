import 'dart:async';

import 'package:health_pro_core/health_pro_core.dart';

/// The logo's light (the side menu's heart) never stops, so a page with it
/// would never settle: held still unless a test is about it.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  debugLogoBeamStill = true;
  await testMain();
}
