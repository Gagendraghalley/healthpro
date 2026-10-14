import 'package:flutter/services.dart';

import '../core/theme/app_theme.dart';
import 'web_fetch.dart';

/// The website's typeface: Inter for text, and its Display cut, drawn for
/// large sizes, for headings (by Rasmus Andersson, SIL Open Font License,
/// web/fonts/OFL-Inter.txt). The files are in web/fonts, cut down to Latin
/// letters, so only the website serves them: the phone apps don't carry
/// them and stay in Plus Jakarta Sans. Text the fonts haven't reached yet,
/// or Dzongkha, which they don't have, falls back to the app's typefaces.
abstract final class WebFonts {
  static const text = 'Inter';
  static const display = 'InterDisplay';
  static const fallback = [AppTheme.fontFamily, AppTheme.dzongkhaFont];

  static const _files = {
    text: ['Inter-Regular', 'Inter-Medium', 'Inter-SemiBold', 'Inter-Bold', 'Inter-ExtraBold'],
    display: ['InterDisplay-SemiBold', 'InterDisplay-Bold', 'InterDisplay-ExtraBold'],
  };

  /// Fetches the fonts and makes them ready to draw with; started before the
  /// first frame so the page opens in them. Gives up waiting after [wait], so
  /// a slow line doesn't hold the page (they're swapped in when they come);
  /// a font that can't be fetched leaves its text in the fallback.
  static Future<void> load({Duration wait = const Duration(seconds: 4)}) async {
    final loading = Future.wait([
      for (final MapEntry(key: family, value: files) in _files.entries) _load(family, files),
    ]);
    try {
      await loading.timeout(wait);
    } catch (_) {}
  }

  static Future<void> _load(String family, List<String> files) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(fetchBytes('fonts/$file.ttf'));
    }
    return loader.load();
  }
}
