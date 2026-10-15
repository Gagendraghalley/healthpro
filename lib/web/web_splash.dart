import 'package:flutter/material.dart';

import '../core/constants/app_images.dart';
import '../core/strings/app_strings.dart';
import 'web_clock.dart';

/// The splash (A1) on the website: the app icon, a white tile floating over
/// its soft shadow with a glint of light crossing the mark now and then, the
/// name, and a slim bar running underneath. The page's own loader
/// (web/index.html) draws the same, in the same place, and fades out over
/// this; both keep time from when the loader started ([loaderSeconds]), so
/// the hand-over can't be seen. Sizes, colours and timings mirror the
/// loader's CSS. White in light and dark mode alike, as the loader can't know
/// which.
class WebSplash extends StatefulWidget {
  const WebSplash({super.key});

  @override
  State<WebSplash> createState() => _WebSplashState();
}

class _WebSplashState extends State<WebSplash> with SingleTickerProviderStateMixin {
  /// Only to redraw every frame: where everything is comes from [loaderSeconds].
  late final _frames = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();

  @override
  void dispose() {
    _frames.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return ColoredBox(
      color: Colors.white,
      child: SizedBox.expand(
        child: Stack(
          alignment: Alignment.center,
          children: [
            // The warm glow behind, 720 across whatever the screen.
            const OverflowBox(
              maxWidth: 720,
              maxHeight: 720,
              child: SizedBox.square(
                dimension: 720,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(colors: [Color(0xFFFFF3E6), Color(0x00FFF3E6)]),
                  ),
                ),
              ),
            ),
            Semantics(
              label: AppStrings.appName,
              child: still
                  ? _scene(null)
                  : AnimatedBuilder(animation: _frames, builder: (context, _) => _scene(loaderSeconds())),
            ),
          ],
        ),
      ),
    );
  }

  /// Everything as it is [s] seconds after the loader started, or at rest
  /// (as with reduced motion) when null.
  Widget _scene(double? s) {
    // [0, 1) of the way through a cycle of [period] seconds.
    double cycle(double period) => s == null ? 0 : (s % period) / period;
    // 0 → 1 over the loader's way in: [duration] seconds after [delay].
    double entered(double delay, double duration, Curve curve) =>
        s == null ? 1 : curve.transform(((s - delay) / duration).clamp(0.0, 1.0));

    final stageIn = entered(0, 0.8, _enter);
    final wordIn = entered(0.15, 0.8, _enter);
    final barIn = entered(0.35, 0.6, Curves.easeOut);

    // The float, up and back down (0 → 1 → 0) every 4 s, eased each way.
    final f = cycle(4);
    final lift = Curves.easeInOut.transform(f < 0.5 ? f * 2 : (1 - f) * 2);

    // The glint, in tile widths: off to the left, across from 45% to 80% of
    // each 3.2 s, then off to the right.
    final g = cycle(3.2);
    final sheen = s == null || g < 0.45
        ? -1.3
        : g >= 0.8
            ? 1.3
            : -1.3 + 2.6 * Curves.easeInOut.transform((g - 0.45) / 0.35);

    // The bar's 44 px run across its 120 px track every 1.6 s.
    final barLeft = s == null ? 38.0 : -44 + 164 * Curves.easeInOutCubic.transform(cycle(1.6));

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Opacity(
          opacity: stageIn,
          child: Transform.translate(
            offset: Offset(0, 12 * (1 - stageIn)),
            child: Transform.scale(
              scale: 0.92 + 0.08 * stageIn,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform.translate(offset: Offset(0, -6 * lift), child: _tile(sheen)),
                  const SizedBox(height: 14),
                  Opacity(
                    opacity: 1 - 0.4 * lift,
                    child: Transform.scale(scale: 1 - 0.16 * lift, child: _groundShadow),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 22),
        Opacity(
          opacity: wordIn,
          child: Transform.translate(
            offset: Offset(0, 8 * (1 - wordIn)),
            child: Image.asset(AppImages.wordmark, width: 156, height: 32, excludeFromSemantics: true),
          ),
        ),
        const SizedBox(height: 34),
        Opacity(opacity: barIn, child: _bar(barLeft)),
      ],
    );
  }

  /// The app icon: the mark on a white tile, with the glint [sheen] tile
  /// widths across.
  Widget _tile(double sheen) {
    return Container(
      width: 112,
      height: 112,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: _tileShadows,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Image.asset(AppImages.mark, width: 88, height: 88, excludeFromSemantics: true),
            Positioned.fill(
              child: FractionalTranslation(
                translation: Offset(sheen, 0),
                child: const DecoratedBox(decoration: BoxDecoration(gradient: _sheenGradient)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The track, and the bar [left] px along it.
  Widget _bar(double left) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: SizedBox(
        width: 120,
        height: 3,
        child: ColoredBox(
          color: const Color(0xFFF3E8DE),
          child: Stack(
            children: [
              Positioned(
                left: left,
                top: 0,
                bottom: 0,
                width: 44,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(2),
                    gradient: const LinearGradient(
                      colors: [Color(0xFFF5B82E), Color(0xFFEE7B1F), Color(0xFFB8461C)],
                      stops: [0, 0.55, 1],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// CSS's cubic-bezier(.16, 1, .3, 1): quick, then settling gently.
const _enter = Cubic(0.16, 1, 0.3, 1);

/// The loader's box-shadow; a CSS blur of b is a blurRadius of (b / 2 - 0.5) / 0.57735.
const _tileShadows = [
  BoxShadow(color: Color(0x0D5E1A0F), spreadRadius: 1),
  BoxShadow(color: Color(0x0F5E1A0F), offset: Offset(0, 2), blurRadius: 2.6),
  BoxShadow(color: Color(0x385E1A0F), offset: Offset(0, 12), blurRadius: 23.4, spreadRadius: -10),
];

/// CSS's 105deg, its line as long as CSS makes it across a square.
const _sheenGradient = LinearGradient(
  begin: Alignment(-1.183, -0.317),
  end: Alignment(1.183, 0.317),
  colors: [Color(0x00FFFFFF), Color(0x8CFFFFFF), Color(0x00FFFFFF)],
  stops: [0.35, 0.5, 0.65],
);

/// The tile's shadow on the ground, an ellipse 96 by 14 (a circle's gradient,
/// squashed, as Flutter's are round).
final _groundShadow = SizedBox(
  width: 96,
  height: 14,
  child: OverflowBox(
    maxHeight: 96,
    child: Transform(
      alignment: Alignment.center,
      transform: Matrix4.diagonal3Values(1, 14 / 96, 1),
      child: const SizedBox.square(
        dimension: 96,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(colors: [Color(0x335E1A0F), Color(0x005E1A0F)]),
          ),
        ),
      ),
    ),
  ),
);
