import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/constants/app_images.dart';
import '../core/strings/app_strings.dart';

/// The splash (A1) on the website: the mark in a turning ring of the brand's
/// orange, a soft glow breathing behind it and a gold light circling, then
/// the name. The page's own loader (web/index.html) draws the same, in the
/// same place and at the same pace, and fades out over this, so the
/// hand-over from the page to the app can't be seen. White in light and dark
/// mode alike, as the loader can't know which.
class WebSplash extends StatefulWidget {
  const WebSplash({super.key});

  @override
  State<WebSplash> createState() => _WebSplashState();
}

class _WebSplashState extends State<WebSplash> with SingleTickerProviderStateMixin {
  /// Long enough for the ring (1.6 s), the glow (2.4 s) and the gold light
  /// (3.6 s) each to come round a whole number of times.
  static const _period = Duration(milliseconds: 14400);

  late final _controller = AnimationController(vsync: this, duration: _period)..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.12),
          radius: 0.9,
          colors: [Color(0xFFFFF5EC), Color(0xFFFFFFFF)],
          stops: [0, 0.72],
        ),
      ),
      child: Center(
        child: Semantics(
          label: AppStrings.appName,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: 152,
                child: still
                    ? _orb(ring: 0, glow: 0.5, orbit: 0, still: true)
                    : AnimatedBuilder(
                        animation: _controller,
                        builder: (context, _) {
                          final seconds = _controller.value * _period.inMilliseconds / 1000;
                          return _orb(
                            ring: (seconds % 1.6) / 1.6,
                            glow: (seconds % 2.4) / 2.4,
                            orbit: (seconds % 3.6) / 3.6,
                          );
                        },
                      ),
              ),
              const SizedBox(height: 30),
              Image.asset(AppImages.wordmark, width: 176, excludeFromSemantics: true),
            ],
          ),
        ),
      ),
    );
  }

  /// The ring, glow, light and mark, each [0, 1) of the way round its cycle.
  Widget _orb({required double ring, required double glow, required double orbit, bool still = false}) {
    // In and out, as CSS's ease-in-out: 0 → 1 → 0 over the cycle.
    final breath = (1 - math.cos(glow * 2 * math.pi)) / 2;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          left: 10,
          top: 10,
          right: 10,
          bottom: 10,
          child: Opacity(
            opacity: 0.7 + 0.3 * breath,
            child: Transform.scale(
              scale: 0.9 + 0.22 * breath,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [Color(0x4DF08A24), Color(0x00F08A24)], stops: [0, 0.7]),
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(child: CustomPaint(painter: _RingPainter(ring, still: still))),
        // The gold light, going the other way round, just outside the ring.
        Positioned(
          left: -9,
          top: -9,
          right: -9,
          bottom: -9,
          child: Transform.rotate(
            angle: -orbit * 2 * math.pi,
            child: Align(
              alignment: Alignment.topCenter,
              child: Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFFF5B82E),
                  boxShadow: [BoxShadow(color: Color(0xB3F5B82E), blurRadius: 12, spreadRadius: 2)],
                ),
              ),
            ),
          ),
        ),
        Transform.scale(
          scale: 1 + 0.05 * breath,
          child: Image.asset(AppImages.mark, width: 84, height: 84, excludeFromSemantics: true),
        ),
      ],
    );
  }
}

/// The ring's pale track, and its arc of orange deepening to maroon, which
/// grows round the ring and shrinks again as it turns ([t] of the way
/// through its cycle), as the page's loader's does.
class _RingPainter extends CustomPainter {
  final double t;
  final bool still;

  const _RingPainter(this.t, {this.still = false});

  static const _length = 440.0; // the ring's length, as the loader measures it

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 * (70 / 76);
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = const Color(0xFFFBE9DA),
    );

    // As the loader's keyframes: the arc 1 → 250 → 1 long, its start moving
    // on 0 → 60 → 438, each half eased in and out.
    double ease(double x) => (1 - math.cos(x * math.pi)) / 2;
    final double dash;
    final double offset;
    if (still) {
      dash = 300;
      offset = 0;
    } else if (t < 0.5) {
      final e = ease(t * 2);
      dash = 1 + 249 * e;
      offset = 60 * e;
    } else {
      final e = ease((t - 0.5) * 2);
      dash = 250 - 249 * e;
      offset = 60 + 378 * e;
    }

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(still ? 0 : t * 2 * math.pi);
    canvas.translate(-center.dx, -center.dy);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFF7A443), Color(0xFFE2581C), Color(0xFF8A2E14)],
        stops: [0, 0.55, 1],
      ).createShader(Offset.zero & size);
    canvas.drawArc(rect, offset / _length * 2 * math.pi, dash / _length * 2 * math.pi, false, arc);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) => oldDelegate.t != t || oldDelegate.still != still;
}
