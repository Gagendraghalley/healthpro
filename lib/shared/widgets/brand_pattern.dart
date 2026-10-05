import 'package:flutter/material.dart';

/// The diamonds beneath the logo, in staggered rows across [size], white at
/// [opacity] at the top and fading out towards the bottom: the brand's quiet
/// pattern on the orange-to-maroon panels (DzongHero, BrandPanel).
void paintDiamondLattice(Canvas canvas, Size size, {double opacity = 0.09, double gap = 28, double radius = 3.5}) {
  final w = size.width;
  final h = size.height;
  if (h <= 0) return;
  for (var row = 0; row * gap / 2 <= h; row++) {
    final y = row * gap / 2;
    final diamonds = Path();
    for (var x = row.isOdd ? gap / 2 : 0.0; x <= w + radius; x += gap) {
      diamonds
        ..moveTo(x, y - radius)
        ..lineTo(x + radius, y)
        ..lineTo(x, y + radius)
        ..lineTo(x - radius, y)
        ..close();
    }
    canvas.drawPath(diamonds, Paint()..color = Colors.white.withValues(alpha: opacity * (1 - y / h)));
  }
}

/// [paintDiamondLattice] as a widget, to sit behind a panel's content.
class DiamondLattice extends StatelessWidget {
  final double opacity;

  const DiamondLattice({super.key, this.opacity = 0.09});

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _LatticePainter(opacity));
}

class _LatticePainter extends CustomPainter {
  final double opacity;

  const _LatticePainter(this.opacity);

  @override
  void paint(Canvas canvas, Size size) => paintDiamondLattice(canvas, size, opacity: opacity);

  @override
  bool shouldRepaint(_LatticePainter oldDelegate) => oldDelegate.opacity != opacity;
}
