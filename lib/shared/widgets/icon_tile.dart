import 'package:flutter/material.dart';

import '../../core/theme/app_tokens.dart';

/// An icon in a square of [size] that keeps lists and notes aligned: the
/// icon alone in [color] (the brand's by default), on a faint square with
/// tight corners, not a soft blob.
class IconTile extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final double size;

  const IconTile({super.key, required this.icon, this.color, this.size = 40});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = this.color ?? p.brand;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: p.isDark ? 0.12 : 0.07),
        borderRadius: BorderRadius.circular(Radii.sm),
      ),
      child: Icon(icon, color: color, size: size * 0.55),
    );
  }
}
