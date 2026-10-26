import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// On the website, 'Continue with Google' and 'Continue with Apple' leave the
/// page for Google's or Apple's own and come back to it reloaded, logged in
/// (AuthRepository.signInOnWeb): the phones' account pickers aren't there in
/// a browser. What the splash (A1) needs from before is kept in the browser
/// meanwhile: whether it was a sign-up, and where to go back to (a ground's
/// booking). Logging in with Google's own button there, which stays on the
/// page, keeps it the same way, so that a new account becomes a player
/// (AuthActions.continueWithGoogleAccount). Only the website uses this.
abstract final class WebSocialSignIn {
  static const _key = 'web_social_sign_in';

  /// Older than this, it was left at Google's or Apple's page and is forgotten.
  static const _expiry = Duration(minutes: 15);

  static Future<void> save({required bool signingUp, String? back}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key,
        jsonEncode({'signingUp': signingUp, 'back': back, 'at': DateTime.now().millisecondsSinceEpoch}),
      );
    } catch (_) {
      // Not kept: they come back logged in all the same, at their home.
    }
  }

  /// What [save] kept, once; null when nothing was, or it's too old.
  static Future<({bool signingUp, String? back})?> take() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_key);
      if (saved == null) return null;
      await prefs.remove(_key);
      final map = jsonDecode(saved) as Map<String, dynamic>;
      final at = DateTime.fromMillisecondsSinceEpoch(map['at'] as int? ?? 0);
      if (DateTime.now().difference(at) > _expiry) return null;
      return (signingUp: map['signingUp'] == true, back: map['back'] as String?);
    } catch (_) {
      return null;
    }
  }
}
