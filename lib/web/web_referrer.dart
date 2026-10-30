import 'web_referrer_stub.dart' if (dart.library.js_interop) 'web_referrer_web.dart' as page;

/// Where a visitor to the website came from, for counting visits
/// (ContactRepository.recordSiteVisit).
abstract final class WebReferrer {
  /// The website the page was opened from, its name only ('facebook.com',
  /// 'google.com'); null when it was typed in, opened from an app that
  /// doesn't say, came from this website itself, or this isn't the website.
  static String? host() {
    final from = Uri.tryParse(page.documentReferrer() ?? '');
    final host = _bare(from?.host ?? '');
    if (host.isEmpty || host == _bare(Uri.base.host)) return null;
    return host;
  }

  static String _bare(String host) => host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
}
