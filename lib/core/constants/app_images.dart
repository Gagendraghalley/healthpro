import 'package:flutter/foundation.dart' show kIsWeb;

/// Logo images in assets/images/. Two logos: the phone app, for home
/// services, has the dzong, from the 3D brand pack in
/// assets/images/logo/Kuzu Help Logo Pack 3D/ (also its app icons and launch
/// screens); the website, which runs sports grounds and tournaments, has a
/// ground seen from above with a gold ball on its centre spot, a maroon tile
/// with a gold rim (scripts/build_logo.mjs, also web/'s icons). [mark] and [wordmark] are
/// those of where the app is running.
class AppImages {
  static const logoStacked = 'assets/images/logo_stacked.png'; // mark above the name: the phone's splash
  static const mark = kIsWeb ? webMark : 'assets/images/logo_mark.png'; // the symbol alone
  static const wordmark = kIsWeb ? 'assets/images/web_logo_wordmark.png' : 'assets/images/logo_wordmark.png';
  static const webMark = 'assets/images/web_logo_mark.png';
}
