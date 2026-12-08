import 'package:flutter/material.dart';

import '../theme/brand.dart';

/// The Health Pro logo, as it is in the brand file (the splash's), with no
/// card behind it: the green heart and cross, 'Health' green, 'Pro' teal. On
/// dark backgrounds the heart's outline and 'Health' are white and 'Pro' a
/// lighter teal (the `_on_dark` pictures); the cross is the same.
///
/// One logo in both themes (the user's call, 8 Dec 2026: the splash's 3D
/// picture, never redrawn in code). The pictures: the heart with the cross
/// (the mark) and the name; and the mark alone; each also for dark.
/// Made from the brand file in tool/brand/ by tool/brand_images.dart, which
/// also prints the sizes below.
class HealthProLogo extends StatelessWidget {
  final double height;

  /// Just the mark (the heart with the cross), without the name.
  final bool markOnly;

  /// Whether it sits on something dark: the white lettering. Null
  /// follows the theme; true for places that are navy in both themes (the
  /// side menu, the splash screen).
  final bool? onDark;

  const HealthProLogo({super.key, this.height = 56, this.markOnly = false, this.onDark});

  /// Width over height of the whole logo, and of the mark alone.
  static const aspectRatio = 1169 / 375;
  static const markAspectRatio = 1.0;

  /// The package the pictures are in, and each picture: 'mark' or
  /// 'mark_on_dark', and 'logo' or 'logo_on_dark'.
  static const package = 'health_pro_core';
  static const parts = ['mark', 'mark_on_dark', 'logo', 'logo_on_dark'];
  static String assetFor(String part) => 'assets/images/$part.webp';
  static String logoFor({required bool onDark}) => assetFor(onDark ? 'logo_on_dark' : 'logo');

  @override
  Widget build(BuildContext context) {
    final dark = onDark ?? Theme.of(context).brightness == Brightness.dark;
    Widget fallback(BuildContext context, Object error, StackTrace? stack) => Text(
          'Health Pro',
          style: TextStyle(
            fontSize: height * 0.4,
            fontWeight: FontWeight.w900,
            color: dark ? Colors.white : BrandColors.navy,
          ),
        );
    if (markOnly) {
      return Image.asset(
        assetFor(dark ? 'mark_on_dark' : 'mark'),
        package: package,
        width: height * markAspectRatio,
        height: height,
        fit: BoxFit.contain,
        semanticLabel: 'Health Pro',
        errorBuilder: fallback,
      );
    }
    final width = height * aspectRatio;
    return Semantics(
      label: 'Health Pro',
      image: true,
      child: SizedBox(
        width: width,
        height: height,
        child: FittedBox(
          child: SizedBox(
            width: width,
            height: height,
            child: Image.asset(
              logoFor(onDark: dark),
              package: package,
              fit: BoxFit.fill,
              excludeFromSemantics: true,
              errorBuilder: fallback,
            ),
          ),
        ),
      ),
    );
  }
}

/// The logo for a bar (the welcome page's): the heart and the name side by
/// side, without the tagline, which is a smudge that small. Made by
/// tool/brand_images.dart at exactly the pixels it covers on 1x, 2x and 3x
/// screens and drawn as made, so it stays sharp: the whole logo shrunk six
/// times over looked blurred there. [onDark]: 'Health' white, for the
/// footer's dark ground.
class HealthProBarLogo extends StatelessWidget {
  /// Its size, in logical pixels; the tool checks [width].
  static const height = 48.0;
  static const width = 150;

  final bool onDark;

  const HealthProBarLogo({super.key, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      HealthProLogo.assetFor(onDark ? 'bar_logo_on_dark' : 'bar_logo'),
      package: HealthProLogo.package,
      width: width.toDouble(),
      height: height,
      semanticLabel: 'Health Pro',
      errorBuilder: (context, error, stack) => HealthProLogo(height: height, onDark: onDark),
    );
  }
}
