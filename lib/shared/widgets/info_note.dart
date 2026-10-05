import 'package:flutter/material.dart';

import '../../core/theme/app_tokens.dart';
import 'icon_tile.dart';

/// A short explanation in a box tinted by [iconColor]: warm for tips (the
/// default), green for reassurance, red for warnings.
class InfoNote extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? iconColor;

  const InfoNote({super.key, required this.icon, required this.text, this.iconColor});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = iconColor ?? p.brand;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Color.alphaBlend(color.withValues(alpha: p.isDark ? 0.10 : 0.05), p.surface),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: p.isDark ? 0.28 : 0.16)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(icon: icon, color: color, size: 36),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(text, style: TextStyle(color: p.inkSoft, height: 1.45)),
            ),
          ),
        ],
      ),
    );
  }
}
