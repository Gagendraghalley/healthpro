import 'package:flutter/material.dart';

import '../../core/theme/app_tokens.dart';

/// A short explanation set off by a coloured rule down its left edge, like a
/// note in the margin: [iconColor] warm for tips (the default), green for
/// reassurance, red for warnings. The icon sits in the line, not in a box.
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
      decoration: BoxDecoration(
        color: Color.alphaBlend(color.withValues(alpha: p.isDark ? 0.08 : 0.04), p.surface),
        border: Border(left: BorderSide(color: color, width: 3)),
      ),
      padding: const EdgeInsets.fromLTRB(Space.sm, Space.sm, Space.md, Space.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 19, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: p.inkSoft, height: 1.45))),
        ],
      ),
    );
  }
}
