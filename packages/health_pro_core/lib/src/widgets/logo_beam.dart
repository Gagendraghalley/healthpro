import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'motion.dart';
import 'splash.dart';

/// The logo's light (the user's call, 25 Dec 2026: a "border beam" made for
/// the heart): one light running clockwise round the heart, a lap every [lap]
/// at a steady pace, never stopping. A white head, a tail fading out behind it
/// over a third of the way round, and two glows spilling just off the heart: a
/// close bright one and a wide one. It goes behind the cross (the heart's
/// hidden side) for about a quarter of each lap. Green on the light logo, the
/// app's orange on the dark one.
///
/// On the splash's logo, the Welcome page's top bar and, signed in, the side
/// menu's heart (2 Jan 2027, [markOnly]); the footer's logo stays still. Gone, not frozen, when the device asks for less motion.
/// web/index.html (.logo-beam) draws the same light from the same moment
/// ([HealthProSplash.phaseOf]), so the handover doesn't jump: change one,
/// change the other.
///
/// [child] is the whole logo picture ([HealthProLogo] or [HealthProBarLogo],
/// 1169 × 375), or the heart alone ([markOnly]); it keeps its size, and the
/// light lies on its heart.
class LogoBeam extends StatefulWidget {
  final Widget child;

  /// Whether the logo is the dark one (the white heart): the orange light.
  /// Null follows the theme, as [HealthProLogo] does.
  final bool? onDark;

  /// [child] is the heart alone ([HealthProLogo.markOnly]).
  final bool markOnly;

  const LogoBeam({super.key, required this.child, this.onDark, this.markOnly = false});

  /// One lap round the heart.
  static const lap = Duration(seconds: 3);

  @override
  State<LogoBeam> createState() => _LogoBeamState();
}

/// Holds every [LogoBeam] still (gone, as with less motion), for widget tests
/// that wait for their page to settle: a light that never stops never lets it.
/// Read in debug builds only.
bool debugLogoBeamStill = false;

class _LogoBeamState extends State<LogoBeam> with SingleTickerProviderStateMixin {
  late final AnimationController _lap = AnimationController(vsync: this, duration: LogoBeam.lap);

  bool get _still {
    var still = reduceMotion(context);
    assert(() {
      still = still || debugLogoBeamStill;
      return true;
    }());
    return still;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_still) {
      _lap.stop();
    } else if (!_lap.isAnimating) {
      _lap
        ..value = HealthProSplash.phaseOf(LogoBeam.lap)
        ..repeat();
    }
  }

  @override
  void dispose() {
    _lap.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_still) return widget.child;
    final dark = widget.onDark ?? Theme.of(context).brightness == Brightness.dark;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(painter: _BeamPainter(lap: _lap, look: dark ? _BeamLook.dark : _BeamLook.light, markOnly: widget.markOnly)),
          ),
        ),
      ],
    );
  }
}

/// The light's colours: on the light logo a mint tail with a green glow; on
/// the dark one (the white heart) the app's orange. The head is white on both.
class _BeamLook {
  final Color tail, close, wide;

  const _BeamLook({required this.tail, required this.close, required this.wide});

  static const light = _BeamLook(tail: Color(0xFF96E8AC), close: Color(0xF2E8FFEE), wide: Color(0xBF4CC46E));
  static const dark = _BeamLook(tail: Color(0xFFFF8A2A), close: Color(0xF2FFECD6), wide: Color(0xBFFF8A2A));
}

/// A sweep of light turning round the heart's middle, drawn only on a band
/// along the heart's tube: as web/index.html's conic gradient turning behind
/// its mask.
class _BeamPainter extends CustomPainter {
  final Animation<double> lap;
  final _BeamLook look;
  final bool markOnly;

  _BeamPainter({required this.lap, required this.look, required this.markOnly}) : super(repaint: lap);

  /// The middle of the heart's tube in the logo picture (1169 × 375 pixels,
  /// HealthProLogo.aspectRatio), where it shows: from its end on the left,
  /// over both bumps, down to the point behind the cross. web/index.html's
  /// path is the same curve.
  static const _source = 1169.0;

  /// The heart's own picture, as a square of the logo's (tool/brand_images.dart:
  /// 1.06 of the heart's width, round its middle).
  static const _mark = Rect.fromLTWH(10.4, -0.6, 375.2, 375.2);
  static const _points = [
    Offset(68, 156), Offset(66, 118), Offset(72, 88), Offset(86, 64), Offset(106, 48), Offset(135, 40),
    Offset(164, 46), Offset(188, 60), Offset(206, 80), Offset(228, 58), Offset(255, 44), Offset(285, 40),
    Offset(313, 48), Offset(332, 70), Offset(343, 100), Offset(347, 132), Offset(344, 162), Offset(334, 186),
    Offset(318, 210), Offset(298, 232), Offset(274, 256), Offset(246, 281), Offset(218, 302), Offset(190, 318),
  ];

  /// A smooth curve through the points (Catmull-Rom).
  static final Path _heart = () {
    const p = _points;
    final path = Path()..moveTo(p[0].dx, p[0].dy);
    for (var i = 0; i < p.length - 1; i++) {
      final c1 = p[i] + (p[i + 1] - p[math.max(i - 1, 0)]) / 6;
      final c2 = p[i + 1] - (p[math.min(i + 2, p.length - 1)] - p[i]) / 6;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p[i + 1].dx, p[i + 1].dy);
    }
    return path;
  }();

  /// Where the sweep turns: where its pace along the heart is most even
  /// (within 14%). The band: the tube is 34 wide, a touch more catches its
  /// edges. The reach: past the heart's farthest point. The heart's size, for
  /// the wide glow's blur (0.8 px and 4.7% of it, as the web's).
  static const _centre = Offset(203, 151);
  static const _band = 38.0;
  static const _reach = 190.0;
  static const _size = 320.0;

  /// Round the turn from the top: nothing to 62%, the tail to 90%, the white
  /// head at 97%, gone by the end (3% ahead of the head).
  static const _stops = [0.0, 0.62, 0.90, 0.97, 1.0];

  /// The heart's two ends, where the tube goes behind the cross: the light
  /// fades out over the last 20 pixels (from the first point to the second),
  /// within the rectangle. web/index.html's mask fades the same.
  static const _fades = [
    (Offset(68, 136), Offset(68, 156), Rect.fromLTWH(30, 120, 80, 80)),
    (Offset(207.4, 308.1), Offset(190, 318), Rect.fromLTWH(165, 280, 60, 65)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / (markOnly ? _mark.width : _source);
    canvas.save();
    if (markOnly) canvas.translate(-_mark.left * scale, -_mark.top * scale);
    final heart = _heart.transform(Matrix4.diagonal3Values(scale, scale, 1).storage);
    final box = Rect.fromCircle(center: _centre * scale, radius: _reach * scale);
    // A sweep gradient starts at the right; the web's conic one at the top.
    final turn = GradientRotation(2 * math.pi * lap.value - math.pi / 2);
    final glow = 0.8 + 0.047 * _size * scale;
    canvas.saveLayer(box.inflate(glow * 3), Paint());

    // A glow, as CSS's drop-shadow: the band blurred (its blur is twice the
    // sigma), as strong as the light is there.
    List<Color> shade(Color c, List<double> strength) => [for (final s in strength) c.withValues(alpha: c.a * s)];
    const strength = [0.0, 0.0, 0.8, 1.0, 0.0];
    Paint band(List<Color> colors, [double blur = 0]) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _band * scale
      ..shader = SweepGradient(colors: colors, stops: _stops, transform: turn).createShader(box)
      ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur / 2) : null;

    canvas.drawPath(heart, band(shade(look.wide, strength), glow));
    canvas.drawPath(heart, band(shade(look.close, strength), glow / 3));
    final clear = look.tail.withValues(alpha: 0);
    canvas.drawPath(
      heart,
      band([clear, clear, look.tail.withValues(alpha: 0.8), Colors.white, Colors.white.withValues(alpha: 0)]),
    );
    for (final (from, to, area) in _fades) {
      canvas.drawRect(
        Rect.fromLTRB(area.left * scale, area.top * scale, area.right * scale, area.bottom * scale),
        Paint()
          ..blendMode = BlendMode.dstOut
          ..shader = ui.Gradient.linear(from * scale, to * scale, const [Color(0x00000000), Color(0xFF000000)]),
      );
    }
    canvas
      ..restore()
      ..restore();
  }

  @override
  bool shouldRepaint(_BeamPainter old) => old.lap != lap || old.look != look || old.markOnly != markOnly;
}
