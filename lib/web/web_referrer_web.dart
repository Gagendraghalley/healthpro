import 'dart:js_interop';

@JS('document.referrer')
external String get _referrer;

@JS('sessionStorage.getItem')
external String? _sessionItem(String key);

/// The address of the page that linked here ('' when none said).
String? documentReferrer() => _referrer;

/// The address of the page a visitor came from before one of the pages for
/// Google, where they tapped on into the app (scripts/build_seo_pages.mjs
/// keeps it).
String? forwardedReferrer() {
  try {
    return _sessionItem('kuzu-referrer');
  } catch (_) {
    return null; // the browser blocks storage
  }
}
