import 'package:flutter/material.dart';

import '../theme/brand.dart';
import '../widgets/app_page.dart';
import '../widgets/motion.dart';
import 'service_nav.dart';

/// The menu at the bottom of a phone: the most used pages and More, which
/// opens the whole menu. A pill glides to the page open, as in the side menu.
/// Out of the way while the keyboard is up.
class PhoneMenuBar extends StatelessWidget {
  final List<NavDestination> pages;

  /// The page open. On one that isn't here, More is marked.
  final String location;

  /// The counts of the rest of the menu together.
  final int more;
  final ValueChanged<NavDestination> onOpen;
  final VoidCallback onMore;

  const PhoneMenuBar({super.key, required this.pages, required this.location, this.more = 0, required this.onOpen, required this.onMore});

  static const height = 62.0;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.viewInsetsOf(context).bottom > 0) return const SizedBox.shrink();
    final brand = context.brand;
    final found = pages.indexWhere((d) => d.isOpenAt(location));
    final at = found < 0 ? pages.length : found;
    final count = pages.length + 1;
    return GlassBar(
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SizedBox(
              height: height,
              child: Stack(children: [
                // Behind the open page's icon.
                AnimatedAlign(
                  duration: Motion.of(context, Motion.slide),
                  curve: Motion.arrive,
                  alignment: Alignment(-1 + 2 * at / (count - 1), -1),
                  child: FractionallySizedBox(
                    widthFactor: 1 / count,
                    child: Center(
                      heightFactor: 1,
                      child: Container(
                        width: 56,
                        height: 30,
                        margin: const EdgeInsets.only(top: 7),
                        decoration: BoxDecoration(
                          color: brand.accent.withValues(alpha: brand.isLight ? 0.13 : 0.22),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: brand.accent.withValues(alpha: brand.isLight ? 0.16 : 0.3)),
                        ),
                      ),
                    ),
                  ),
                ),
                Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final (i, d) in pages.indexed)
                    Expanded(child: _BarItem(icon: d.icon, label: d.label, badge: d.badge, open: i == at, onTap: () => onOpen(d))),
                  Expanded(
                      child: _BarItem(icon: Icons.menu_rounded, label: 'More', tooltip: 'Menu', badge: more, open: at == pages.length, onTap: onMore)),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _BarItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? tooltip;
  final int badge;
  final bool open;
  final VoidCallback onTap;

  const _BarItem({required this.icon, required this.label, required this.badge, required this.open, required this.onTap, this.tooltip});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final color = open ? brand.accentText : brand.muted;
    final item = Semantics(
      selected: open,
      button: true,
      child: InkResponse(
        onTap: onTap,
        radius: 36,
        child: Column(children: [
          const SizedBox(height: 7),
          SizedBox(
            height: 30,
            child: Center(
              child: Badge.count(
                count: badge,
                isLabelVisible: badge > 0,
                child: AnimatedScale(
                  scale: open ? 1.08 : 1,
                  duration: Motion.of(context, Motion.hover),
                  child: Icon(icon, size: 23, color: color),
                ),
              ),
            ),
          ),
          const SizedBox(height: 3),
          // Large text shrinks to its place.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, maxLines: 1, style: TextStyle(fontSize: 11.5, height: 1.2, fontWeight: open ? FontWeight.w700 : FontWeight.w600, color: color)),
            ),
          ),
        ]),
      ),
    );
    return tooltip == null ? item : Tooltip(message: tooltip!, child: item);
  }
}
