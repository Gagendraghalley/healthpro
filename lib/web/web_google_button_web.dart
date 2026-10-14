import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_sign_in_web/web_only.dart' as google;

/// 'Continue with Google' on the website: Google's own button, as Google asks
/// for in a browser, where the phones' picker isn't. It opens Google's
/// window; the account picked there arrives on
/// AuthRepository.googleAccountsOnWeb, and logs in as on the phones. The
/// app's words, as wide as the form (up to Google's 400 px), a pill like the
/// website's buttons, and dark in dark mode. Shown once [ready].
class WebGoogleButton extends StatefulWidget {
  final Future<void> ready;

  const WebGoogleButton({super.key, required this.ready});

  @override
  State<WebGoogleButton> createState() => _WebGoogleButtonState();
}

class _WebGoogleButtonState extends State<WebGoogleButton> {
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: 54, // as the app's GoogleButton, so nothing moves as it's drawn
      child: LayoutBuilder(
        builder: (context, constraints) => FutureBuilder<void>(
          future: widget.ready,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done || snapshot.hasError) {
              return const SizedBox.shrink();
            }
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
