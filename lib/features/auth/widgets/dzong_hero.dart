import 'package:flutter/material.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/brand_pattern.dart';

/// The brand's roof over Welcome and the log in, sign-up and password screens
/// (A2–A5): the logo's orange-to-maroon gradient under a faint lattice of the
/// diamonds beneath the logo, and a bottom edge that sweeps up at both ends
/// like a dzong's eaves, with a gold trim. [child] sits on it; its text is
/// white. [lift] is how much higher the eaves are than the middle of the
/// bottom edge: lower on forms, so the fields come up sooner. [bleed] is how
/// far the roof reaches up above it, behind a bar pinned over its top
/// (Welcome's logo and Log in), so the two read as one roof.
class DzongHero extends StatelessWidget {
  final Widget child;
  final double lift;
  final double bleed;

  const DzongHero({super.key, required this.child, this.lift = eaveLift, this.bleed = 0});

  /// The usual lift, for Welcome.
  static const eaveLift = 44.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return CustomPaint(
      painter: _DzongPainter(gradient: p.hero, gold: p.gold, lift: lift, bleed: bleed),
      child: Padding(padding: EdgeInsets.only(bottom: lift + 24), child: child),
    );
  }
}

class _DzongPainter extends CustomPainter {
  final Gradient gradient;
  final Color gold;
  final double lift;
  final double bleed;

  const _DzongPainter({required this.gradient, required this.gold, required this.lift, required this.bleed});

  /// The bottom edge, from the right eave to the left one, [raise] higher.
  Path _eaves(Size size, {double raise = 0}) {
    final w = size.width;
    final h = size.height - raise;
    return Path()
      ..moveTo(w, h - lift)
      ..cubicTo(w * 0.86, h - lift * 0.25, w * 0.68, h, w / 2, h)
      ..cubicTo(w * 0.32, h, w * 0.14, h - lift * 0.25, 0, h - lift);
  }

  @override
  void paint(Canvas canvas, Size box) {
    // The whole roof, from [bleed] above the box down to its eaves.
    canvas.save();
    canvas.translate(0, -bleed);
    _paintRoof(canvas, Size(box.width, box.height + bleed));
    canvas.restore();
  }

  void _paintRoof(Canvas canvas, Size size) {
    final w = size.width;
    final bounds = Offset.zero & size;
    final roof = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..extendWithPath(_eaves(size), Offset.zero) // down the right side, along the eaves
      ..close();

    canvas.save();
    canvas.clipPath(roof);
    canvas.drawRect(bounds, Paint()..shader = gradient.createShader(bounds));

    // Warm light on the top corner.
    final glow = Rect.fromCircle(center: Offset(w * 0.92, 0), radius: w * 0.65);
    canvas.drawRect(
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: [gold.withValues(alpha: 0.26), gold.withValues(alpha: 0)],
        ).createShader(glow),
    );

    // The diamonds, in staggered rows that fade out towards the eaves.
    paintDiamondLattice(canvas, size);
    canvas.restore();

    // Gold trim just inside the eaves.
    canvas.drawPath(
      _eaves(size, raise: 7),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = gold.withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(_DzongPainter oldDelegate) =>
      oldDelegate.gradient != gradient ||
      oldDelegate.gold != gold ||
      oldDelegate.lift != lift ||
      oldDelegate.bleed != bleed;
}
