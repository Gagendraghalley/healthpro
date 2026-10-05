import 'package:flutter/material.dart';

import '../../core/theme/app_tokens.dart';
import 'brand_pattern.dart';

/// Orange-to-maroon panel (AppPalette.hero) at the top of the home screens,
/// under the brand's faint diamond lattice, with a soft circle of saffron
/// light for depth. Text on it is white (4.9:1 or better everywhere).
class BrandPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const BrandPanel({super.key, required this.child, this.padding = const EdgeInsets.all(Space.lg)});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final radius = BorderRadius.circular(Radii.xxl);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: p.hero,
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: (p.isDark ? Colors.black : p.heading).withValues(alpha: p.isDark ? 0.4 : 0.22),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            const Positioned.fill(child: DiamondLattice(opacity: 0.07)),
            Positioned(right: -48, top: -64, child: _Glow(size: 180, color: p.gold, alpha: 0.18)),
            Positioned(left: -40, bottom: -90, child: const _Glow(size: 160, color: Colors.white, alpha: 0.06)),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  final double size;
  final Color color;
  final double alpha;

  const _Glow({required this.size, required this.color, required this.alpha});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: alpha)),
    );
  }
}
