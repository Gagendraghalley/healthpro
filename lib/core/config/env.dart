import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Values passed at build time with --dart-define-from-file=config/dev.json
class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  // Push notifications (optional; see the README). From the Firebase console:
  // Project settings -> Your apps, or the app's google-services.json.
  static const _firebaseProjectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const _firebaseSenderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  static const _firebaseAndroidAppId = String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
  static const _firebaseAndroidApiKey = String.fromEnvironment('FIREBASE_ANDROID_API_KEY');
  static const _firebaseIosAppId = String.fromEnvironment('FIREBASE_IOS_APP_ID');
  static const _firebaseIosApiKey = String.fromEnvironment('FIREBASE_IOS_API_KEY');

  // Continue with Google (optional; see the README). From Google Cloud >
  // APIs & Services > Credentials: the Web client's ID, which Supabase checks
  // too, and the iOS client's ID.
  static const _googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
  static const _googleIosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

  /// The website signs in with Google's own button, as the phones do with
  /// Google's picker: with the Web client, whose Authorized JavaScript
  /// origins need the website's address (see the README). Null on the
  /// phones, and when config/dev.json has no Web client ID.
  static String? get googleWebClientIdOnWeb =>
      kIsWeb && _googleWebClientId.isNotEmpty && !_googleWebClientId.startsWith('YOUR-') ? _googleWebClientId : null;

  /// Whether the website has 'Continue with Google'. Always false on the phones.
  static bool get googleOnWeb => googleWebClientIdOnWeb != null;

  // The website's address that stays (optional; README, 'Showing up on
  // Google'), e.g. https://kuzuhelp.com: links shared from the app and the
  // grounds' QR posters open its pages.
  static const _siteUrl = String.fromEnvironment('SITE_URL');

  /// The website's address, without a slash at the end; null when it isn't
  /// set (or still has the example value).
  static String? get siteUrl {
    final url = _siteUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    return url.isEmpty || url.contains('YOUR-') ? null : url;
  }

  /// 'Continue with Apple' on the website: true once Supabase's Apple
  /// provider has a Services ID and secret key (see the README). Always false
  /// on the phones, which have Apple's own sheet.
  static const appleOnWeb = kIsWeb && bool.fromEnvironment('APPLE_ON_WEB');

  static void check() {
    if (supabaseUrl.isEmpty || supabaseAnonKey.isEmpty) {
      throw StateError(
        'Missing Supabase config. Run with --dart-define-from-file=config/dev.json',
      );
    }
    if (supabaseUrl.contains('YOUR-PROJECT-ID') || supabaseAnonKey.startsWith('YOUR-')) {
      throw StateError(
        'config/dev.json still has the example values. '
        'Put in your Supabase Project URL and anon (publishable) key.',
      );
    }
  }

  /// Firebase for this phone's platform, or null when config/dev.json has no
  /// Firebase keys for it (or still has the example values): then there are
  /// no push notifications, and everything else works as before. Always null
  /// on the website: there defaultTargetPlatform is the browser's system, and
  /// a phone's browser would otherwise take its app's keys, asking to show
  /// notifications and slowing logging out (PushRepository.unregister).
  static FirebaseOptions? get firebaseOptions {
    if (kIsWeb) return null;
    final (appId, apiKey) = switch (defaultTargetPlatform) {
      TargetPlatform.android => (_firebaseAndroidAppId, _firebaseAndroidApiKey),
      TargetPlatform.iOS => (_firebaseIosAppId, _firebaseIosApiKey),
      _ => ('', ''),
    };
    final values = [_firebaseProjectId, _firebaseSenderId, appId, apiKey];
    if (values.any((v) => v.isEmpty || v.startsWith('YOUR-'))) return null;
    return FirebaseOptions(
      apiKey: apiKey,
      appId: appId,
      messagingSenderId: _firebaseSenderId,
      projectId: _firebaseProjectId,
    );
  }

  /// The Google client IDs for this phone's platform, or null when
  /// config/dev.json has none for it (or still has the example values): then
  /// the log in screen has no 'Continue with Google' button. Android only
  /// needs the Web client's ID; iOS needs its own client's ID as well.
  static ({String webClientId, String? iosClientId})? get googleClientIds {
    final needed = switch (defaultTargetPlatform) {
      TargetPlatform.android => [_googleWebClientId],
      TargetPlatform.iOS => [_googleWebClientId, _googleIosClientId],
      _ => [''],
    };
    if (needed.any((v) => v.isEmpty || v.startsWith('YOUR-'))) return null;
    return (
      webClientId: _googleWebClientId,
      iosClientId: defaultTargetPlatform == TargetPlatform.iOS ? _googleIosClientId : null,
    );
  }
}
