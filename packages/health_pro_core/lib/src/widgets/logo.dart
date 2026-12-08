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

  /// The green logo drawn flat, in code (see [_FlatLogo]): sharp at every
  /// size, where the 3D picture went muddy small. False keeps the 3D
  /// picture: the splash, as the launch screens show it. The original logo
  /// (the dark theme) is always the picture.
  final bool flat;

  const HealthProLogo({super.key, this.height = 56, this.markOnly = false, this.onDark, this.green, this.flat = true});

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
    if (isGreen && flat) return _FlatLogo(height: height, markOnly: markOnly, onDark: dark);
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
/// footer's dark ground. In the light theme, the green logo drawn flat
/// ([HealthProLogo]) at the same height.
class HealthProBarLogo extends StatelessWidget {
  /// Its size, in logical pixels, of the original's picture; the tool checks
  /// [width].
  static const height = 48.0;
  static const width = 187;

  final bool onDark;

  const HealthProBarLogo({super.key, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    // The green one is drawn flat, sharp at any size: no picture needed.
    if (HealthProLogo.greenIn(context)) return HealthProLogo(height: height, onDark: onDark, green: true);
    return Image.asset(
      onDark ? 'assets/images/bar_logo_on_dark.webp' : 'assets/images/bar_logo.webp',
      package: HealthProLogo.package,
      width: width.toDouble(),
      height: height,
      semanticLabel: 'Health Pro',
      errorBuilder: (context, error, stack) => HealthProLogo(height: height, onDark: onDark, green: false),
    );
  }
}

/// The green logo, flat: the heart's outline and the cross (the mark), then
/// 'Health' in the forest green and 'Pro' in teal, in the serif. The same
/// shapes and colours as the 3D brand file, without its bevels and shadows,
/// which went muddy at the sizes the menu and the bars show it. On dark
/// ([onDark]) the heart and 'Health' are white, as the 3D one's. It fills the
/// same box as the 3D picture ([HealthProLogo.greenAspectRatio]), so nothing
/// around it moves.
class _FlatLogo extends StatelessWidget {
  final double height;
  final bool markOnly;
  final bool onDark;

  const _FlatLogo({required this.height, required this.markOnly, required this.onDark});

  @override
  Widget build(BuildContext context) {
    final ink = onDark ? Colors.white : LightColors.logoNavy;
    // The mark is drawn 100 x 90; the name is set beside it at that scale.
    final mark = CustomPaint(size: const Size(100, 90), painter: _FlatMark(outline: ink));
    final Widget drawing = markOnly
        ? mark
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              mark,
              const SizedBox(width: 12),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: 'Health', style: TextStyle(color: ink)),
                  const TextSpan(text: ' Pro', style: TextStyle(color: LightColors.logoTeal)),
                ]),
                style: const TextStyle(
                    fontFamily: serifFont,
                    fontSize: 56,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.8,
                    height: 1,
                    decoration: TextDecoration.none),
              ),
            ],
          );
    return Semantics(
      label: 'Health Pro',
      image: true,
      child: SizedBox(
        width: markOnly ? height : height * HealthProLogo.greenAspectRatio,
        height: height,
        // A little in from the edges, as the picture's own margin.
        child: Padding(
          padding: EdgeInsets.all(height * 0.06),
          child: FittedBox(child: ExcludeSemantics(child: drawing)),
        ),
      ),
    );
  }
}

/// The mark, flat, in a 100 x 90 box: the heart's open outline in [outline],
/// from the little curl at its left down round to its point, and the cross in
/// the leaf green over its lower left, as in the brand file.
class _FlatMark extends CustomPainter {
  final Color outline;

  const _FlatMark({this.outline = LightColors.logoNavy});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 90);
    final heart = Path()
      ..moveTo(15, 33)
      ..cubicTo(9, 32, 5, 27, 6, 20)
      ..cubicTo(7, 10, 16, 3.5, 27, 3.5)
      ..cubicTo(37, 3.5, 45, 9, 49, 15)
      ..cubicTo(54, 8, 63, 3.5, 73, 3.5)
      ..cubicTo(87, 3.5, 97, 13, 96, 26)
      ..cubicTo(95, 45, 70, 68, 44, 84);
    canvas.drawPath(
      heart,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = outline,
    );
    final cross = Paint()..color = LightColors.logoGold;
    const corner = Radius.circular(5);
    canvas.drawRRect(RRect.fromLTRBR(23.2, 19, 43.8, 85, corner), cross);
    canvas.drawRRect(RRect.fromLTRBR(1.5, 38.7, 66, 59.3, corner), cross);
  }

  @override
  bool shouldRepaint(_FlatMark old) => old.outline != outline;
}
