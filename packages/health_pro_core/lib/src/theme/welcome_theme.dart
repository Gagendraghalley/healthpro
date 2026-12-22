import 'package:flutter/material.dart';

import '../widgets/motion.dart';
import 'app_theme.dart';
import 'brand.dart';

/// The Welcome page's look over [child] (AppTheme.welcome): the pages a
/// visitor meets after it (signing in and up, Find services) carry on its
/// cream, navy, blue and gold. Light theme only: in the dark, [child] keeps
/// the app's own colours.
class WelcomeTheme extends StatelessWidget {
  final Widget child;

  const WelcomeTheme({super.key, required this.child});

  /// Whether [context] is in the welcome look.
  static bool on(BuildContext context) => context.brand.background == WelcomeColors.cream;

  @override
  Widget build(BuildContext context) {
    if (Theme.of(context).brightness == Brightness.dark) return child;
    return Theme(data: AppTheme.welcome, child: child);
  }
}

/// A section's label over its heading, as on the Welcome page: — VERIFIED
/// PLACES —, small spaced capitals in navy between two short gold rules that
/// draw out from the words as it shows.
class WelcomeEyebrow extends StatelessWidget {
  final String text;

  /// Navy words on cream; light ones on navy.
  final bool onDark;

  const WelcomeEyebrow(this.text, {super.key, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    Widget rule(Alignment from) => TweenAnimationBuilder<double>(
          tween: Tween(begin: reduceMotion(context) ? 1 : 0, end: 1),
          duration: Motion.of(context, const Duration(milliseconds: 700)),
          curve: Curves.easeOutCubic,
          child: Container(width: 18, height: 1.6, color: WelcomeColors.gold),
          builder: (context, t, rule) => Transform.scale(scaleX: t, alignment: from, child: rule),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        rule(Alignment.centerRight),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            text.toUpperCase(),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.3,
              color: onDark ? WelcomeColors.goldLight : WelcomeColors.navy,
            ),
          ),
        ),
        const SizedBox(width: 10),
        rule(Alignment.centerLeft),
      ],
    );
  }
}

/// A heading as on the Welcome page: bold ink, its last words ([accent], how
/// [title] ends) in gold as the logo's "Pro" follows its navy "Health", and
/// polished: each line lit at the top and deeper at its foot.
class WelcomeHeading extends StatelessWidget {
  final String title;
  final String? accent;
  final double size;
  final Color color;
  final Color gold;
  final TextAlign? align;

  const WelcomeHeading(
    this.title, {
    super.key,
    this.accent,
    required this.size,
    this.color = WelcomeColors.ink,
    this.gold = WelcomeColors.goldDeep,
    this.align,
  });

  /// The Welcome page's heading type: Inter Display from 18 px up.
  static TextStyle style(double size, {Color color = WelcomeColors.ink}) => TextStyle(
        fontFamily: size >= 18 ? displayFont : brandFont,
        fontSize: size,
        fontWeight: FontWeight.w700,
        height: 1.2,
        letterSpacing: -size * (size >= 18 ? 0.005 : 0.01),
        color: color,
      );

  @override
  Widget build(BuildContext context) {
    final style = WelcomeHeading.style(size, color: color);
    final accent = this.accent;
    final words = accent == null || !title.endsWith(accent)
        ? Text(title, textAlign: align, style: style)
        : Text.rich(
            TextSpan(children: [
              TextSpan(text: title.substring(0, title.length - accent.length)),
              TextSpan(text: accent, style: TextStyle(color: gold)),
            ]),
            textAlign: align,
            style: style,
          );
    final line = size * style.height!;
    return Semantics(
      header: true,
      child: ShaderMask(
        // Only where the words are: their colour, lit or deepened.
        blendMode: BlendMode.srcATop,
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.32),
            Colors.white.withValues(alpha: 0),
            Colors.black.withValues(alpha: 0),
            Colors.black.withValues(alpha: 0.14),
          ],
          stops: const [0.22, 0.5, 0.6, 0.86],
          tileMode: TileMode.repeated,
        ).createShader(Rect.fromLTWH(0, 0, bounds.width, line)),
        child: words,
      ),
    );
  }
}

/// A soft round glow of [color], fading to nothing at its edge: the Welcome
/// page's blue and gold light behind its hero.
class WelcomeGlow extends StatelessWidget {
  final Color color;
  final double size;

  const WelcomeGlow({super.key, required this.color, required this.size});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
        ),
      ),
    );
  }
}
