import 'dart:js_interop';

@JS('performance')
external _Performance get _performance;

extension type _Performance._(JSObject _) implements JSObject {
  external double now();
}

/// When the loader's animations began, on the page's clock (set in
/// web/index.html); missing if they never ran, as with reduced motion.
@JS('khT0')
external double? get _loaderStart;

final double _firstAsked = _performance.now();

/// Seconds since the page's loader started animating, or since first asked
/// if it didn't.
double loaderSeconds() => (_performance.now() - (_loaderStart ?? _firstAsked)) / 1000;
