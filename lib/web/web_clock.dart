// loaderSeconds: how long the page's loader (web/index.html) has been
// animating, so the splash carries on from the same moment. Elsewhere
// there's no loader, so it counts from when first asked.
export 'web_clock_stub.dart' if (dart.library.js_interop) 'web_clock_web.dart';
