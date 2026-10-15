import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/router/route_names.dart';
import '../core/strings/app_strings.dart';
import '../core/theme/app_tokens.dart';
import 'web_app_picture.dart';
import 'web_art.dart';
import 'web_palette.dart';
import 'web_shell.dart';
import 'web_strings.dart';
import 'web_widgets.dart';

/// Log in, sign-up and the first password in a wide window, in the landing
/// page's light: on the left the logo, the headline and the picture of
/// booking a ground; on the right the page ([child]) at a form's width, on
/// white.
class WebAuthFrame extends StatelessWidget {
  final Widget child;

  const WebAuthFrame({super.key, required this.child});

  /// How wide the page on the right may be: its fields then come out at
  /// 400 px, the widest Google draws its button (WebGoogleButton), so the
  /// two line up.
  static const formWidth = 416.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    return Material(
      color: p.surface,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wide) const Expanded(flex: 11, child: _BrandPanel()),
          Expanded(
            flex: 9,
            child: ColoredBox(
              color: p.surface,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: formWidth),
                  // The form's page sits on the panel's white, not the canvas behind cards.
                  child: Theme(
                    data: theme.copyWith(scaffoldBackgroundColor: p.surface),
                    child: WebShellScope(title: null, hasShortcuts: false, child: child),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The brand's side: the night (WebNightPanel), inset from the window's
/// edges, with the logo, the headline and the picture of booking.
class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    final showPicture = height >= 780;

    return Padding(
      padding: const EdgeInsets.all(12),
      child: WebNightPanel(
        borderRadius: BorderRadius.circular(28),
        glow: const Alignment(0.7, 0.35),
        expand: true,
        art: [
          Positioned(
            right: -180,
            bottom: -200,
            width: 820,
            height: 480,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0011)
                ..rotateX(0.98)
                ..rotateZ(-0.12),
              child: CourtLines(color: Colors.white.withValues(alpha: 0.06), strokeWidth: 2.2),
            ),
          ),
        ],
        child: Padding(
          padding: const EdgeInsets.fromLTRB(48, 36, 48, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WebLogo(onNight: true, onTap: () => context.go(Routes.welcome)),
              const Spacer(),
              WebHeadline(AppStrings.welcomeTitle, size: showPicture ? 50 : 44, onNight: true),
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: const Text(
                  WebStrings.tagline,
                  style: TextStyle(color: WebNight.muted, fontSize: 17, height: 1.55, fontWeight: FontWeight.w500),
                ),
              ),
              if (showPicture) ...[
                const SizedBox(height: 36),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: const WebAppPicture(height: 430, onNight: true),
                ),
              ] else ...[
                const SizedBox(height: 26),
                const Wrap(
                  spacing: 22,
                  runSpacing: 10,
                  children: [
                    _Assurance(WebStrings.noAccountToBrowse),
                    _Assurance(WebStrings.verifiedVenues),
                    _Assurance(WebStrings.realReviews),
                  ],
                ),
              ],
              const Spacer(),
              Text(
                WebStrings.copyright(DateTime.now().year),
                style: const TextStyle(color: WebNight.muted, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Assurance extends StatelessWidget {
  final String label;

  const _Assurance(this.label);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(shape: BoxShape.circle, color: WebNight.gold.withValues(alpha: 0.16)),
          child: const Icon(Icons.check_rounded, size: 13, color: WebNight.goldLight),
        ),
        const SizedBox(width: 8),
        Text(label, style: const TextStyle(color: WebNight.inkSoft, fontSize: 14.5, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
