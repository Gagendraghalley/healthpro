import 'dart:js_interop';

@JS('healthProSplashTime')
external JSFunction? get _splashTime;

/// How long web/index.html's splash has been running, in milliseconds (its
/// bar's animation), so HealthProSplash carries on in step; null once it has
/// gone.
double? pageSplashElapsedMs() {
  final read = _splashTime;
  if (read == null) return null;
  final ms = read.callAsFunction().dartify();
  return ms is num ? ms.toDouble() : null;
}
