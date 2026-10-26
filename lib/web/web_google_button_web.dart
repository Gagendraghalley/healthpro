import 'dart:js_interop';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_sign_in_web/web_only.dart' as google;

import '../features/auth/widgets/google_button.dart';
import 'web_strings.dart';

@JS('navigator.userAgent')
external String get _userAgent;

/// 'Continue with Google' on the website: Google's own button, as Google asks
/// for in a browser, where the phones' picker isn't. It opens Google's
/// window; the account picked there arrives on
/// AuthRepository.googleAccountsOnWeb, and logs in as on the phones. The
/// app's words, as wide as the form (up to Google's 400 px), a pill like the
/// website's buttons, and dark in dark mode. Shown once [ready].
/// Where Google's button can't work, the app's GoogleButton instead, which
/// gives [onUnavailable] the reason when tapped: in another app's own
/// browser, or when Google's script doesn't come (a blocker, or no internet).
class WebGoogleButton extends StatefulWidget {
  final Future<void> ready;
  final void Function(String why) onUnavailable;

  const WebGoogleButton({super.key, required this.ready, required this.onUnavailable});

  @override
  State<WebGoogleButton> createState() => _WebGoogleButtonState();
}

class _WebGoogleButtonState extends State<WebGoogleButton> {
  /// Google's script normally comes in a second or two.
  static const _loadLimit = Duration(seconds: 15);

  /// Facebook's, Messenger's, Instagram's, WeChat's, LINE's, TikTok's and
  /// other apps' own browsers, and Android's in-app WebView: Google turns
  /// signing in away there ('disallowed_useragent').
  static final _inAppBrowser = RegExp(
      r'FBAN|FBAV|FB_IAB|FBIOS|Messenger|Instagram|MicroMessenger|Line/|musical_ly|BytedanceWebview|TikTok|'
      r'Snapchat|Twitter|LinkedInApp|; wv\)');

  late final Future<void> _ready = widget.ready.timeout(_loadLimit);
  late final bool _inApp = _inAppBrowser.hasMatch(_userAgent);

  /// Google's button draws itself afresh for each new configuration, so it's
  /// made again only when its width or theme changes.
  Widget? _button;
  (double, bool)? _madeFor;

  Widget _buttonFor(double width, bool dark) {
    if (_madeFor != (width, dark)) {
      _madeFor = (width, dark);
      _button = google.renderButton(
        configuration: google.GSIButtonConfiguration(
          type: google.GSIButtonType.standard,
          theme: dark ? google.GSIButtonTheme.filledBlack : google.GSIButtonTheme.outline,
          size: google.GSIButtonSize.large,
          text: google.GSIButtonText.continueWith,
          shape: google.GSIButtonShape.pill,
          logoAlignment: google.GSIButtonLogoAlignment.center,
          minimumWidth: width,
          locale: 'en',
        ),
      );
    }
    return _button!;
  }

  @override
  Widget build(BuildContext context) {
    if (_inApp) return GoogleButton(onPressed: () => widget.onUnavailable(WebStrings.googleInAppBrowser));
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: 54, // as the app's GoogleButton, so nothing moves as it's drawn
      child: LayoutBuilder(
        builder: (context, constraints) => FutureBuilder<void>(
          future: _ready,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return GoogleButton(onPressed: () => widget.onUnavailable(WebStrings.googleDidntLoad));
            }
            if (snapshot.connectionState != ConnectionState.done) return const SizedBox.shrink();
            final width = math.min(constraints.maxWidth, 400.0).floorToDouble();
            // The package says 'Getting ready' for a moment first: unseen.
            return DefaultTextStyle.merge(
              style: const TextStyle(color: Color(0x00000000)),
              child: Center(child: _buttonFor(width, dark)),
            );
          },
        ),
      ),
    );
  }
}
