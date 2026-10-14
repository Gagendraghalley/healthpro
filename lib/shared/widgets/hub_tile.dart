import 'package:flutter/material.dart';

import '../../core/theme/app_tokens.dart';
import 'icon_tile.dart';

/// One of a hub's tools (a tournament's, a venue's): what it is, where it
/// stands, and a count of what's waiting on the manager.
class HubTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final int badge;
  final VoidCallback onTap;

  const HubTile({super.key, required this.icon, required this.title, required this.subtitle, this.badge = 0, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.lg),
        side: BorderSide(color: badge > 0 ? p.accent.withValues(alpha: 0.5) : p.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Badge(isLabelVisible: badge > 0, label: Text('$badge'), child: IconTile(icon: icon, size: 38)),
                  const Spacer(),
                  Icon(Icons.arrow_forward_rounded, size: 18, color: p.muted),
                ],
              ),
              const SizedBox(height: 12),
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, height: 1.2)),
              const SizedBox(height: 3),
              Text(subtitle, style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.25)),
            ],
          ),
        ),
      ),
    );
  }
}
