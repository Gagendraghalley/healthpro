import 'package:flutter/material.dart';

import '../theme/brand.dart';

/// The Health Pro logo, as it is in the brand file, with no card behind it.
/// On dark backgrounds 'Health' is white (the `logo_on_dark` picture); the
/// cross and 'Pro' are the same.
///
/// Two logos: the green one (green heart and cross, teal 'Pro') in the light
/// theme, the green theme; the original (navy heart, blue cross, gold 'Pro')
/// in the dark theme and on the splash, the launch screens and the app icons.
/// One picture each: the heart with the cross (the mark) and the name; and
/// the mark alone, the same on light and dark. The pictures are made from
/// the brand files in tool/brand/ by tool/brand_images.dart, which also
/// prints the sizes below.
class HealthProLogo extends StatelessWidget {
  final double height;

  /// Just the mark (the heart with the cross), without the name.
  final bool markOnly;

  /// Whether it sits on something dark: the white lettering. Null
  /// follows the theme; true for places that are navy in both themes (the
  /// side menu, the splash screen).
  final bool? onDark;

  /// Whether it is the green logo. Null follows the theme: green in the
  /// light theme, the original in the dark. False for the splash, which
  /// matches the launch screens.
  final bool? green;

  const HealthProLogo({super.key, this.height = 56, this.markOnly = false, this.onDark, this.green});

  /// Width over height of the whole original logo, of the green one, and of
  /// the mark alone.
  static const aspectRatio = 920 / 237;
  static const greenAspectRatio = 1169 / 375;
  static const markAspectRatio = 1.0;

  static double aspectRatioFor({required bool green}) => green ? greenAspectRatio : aspectRatio;

  /// Whether [context]'s theme shows the green logo: the light one.
  static bool greenIn(BuildContext context) => Theme.of(context).brightness == Brightness.light;

  /// The package the pictures are in, and each picture: 'mark', and 'logo'
  /// or 'logo_on_dark'; the green logo's are in images/green/.
  static const package = 'health_pro_core';
  static const parts = ['mark', 'logo', 'logo_on_dark'];
  static String assetFor(String part, {bool green = false}) =>
      green ? 'assets/images/green/$part.webp' : 'assets/images/$part.webp';
  static String logoFor({required bool onDark, bool green = false}) =>
      assetFor(onDark ? 'logo_on_dark' : 'logo', green: green);

  @override
  Widget build(BuildContext context) {
    final dark = onDark ?? Theme.of(context).brightness == Brightness.dark;
    final isGreen = green ?? greenIn(context);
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
        assetFor('mark', green: isGreen),
        package: package,
        height: height,
        fit: BoxFit.contain,
        semanticLabel: 'Health Pro',
        errorBuilder: fallback,
      );
    }
    final width = height * aspectRatioFor(green: isGreen);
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
              logoFor(onDark: dark, green: isGreen),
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
/// footer's dark ground. Green in the light theme, as [HealthProLogo].
class HealthProBarLogo extends StatelessWidget {
  /// Its size, in logical pixels, of the original and of the green; the tool
  /// checks [width] and [greenWidth].
  static const height = 48.0;
  static const width = 187;
  static const greenWidth = 150;

  final bool onDark;

  const HealthProBarLogo({super.key, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final green = HealthProLogo.greenIn(context);
    final folder = green ? 'assets/images/green' : 'assets/images';
    return Image.asset(
      onDark ? '$folder/bar_logo_on_dark.webp' : '$folder/bar_logo.webp',
      package: HealthProLogo.package,
      width: (green ? greenWidth : width).toDouble(),
      height: height,
      semanticLabel: 'Health Pro',
      errorBuilder: (context, error, stack) => HealthProLogo(height: height, onDark: onDark, green: green),
    );
  }
}
