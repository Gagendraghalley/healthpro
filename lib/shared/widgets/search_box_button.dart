import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_tokens.dart';

/// Looks like a search box; the search itself is its own screen ([route]).
class SearchBoxButton extends StatelessWidget {
  final String hint;
  final String route;

  /// A thin border, for when the box sits on the page rather than a BrandPanel.
  final bool outlined;

  const SearchBoxButton({super.key, required this.hint, required this.route, this.outlined = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.lg),
      side: outlined ? BorderSide(color: p.line) : BorderSide.none,
    );
    return Semantics(
      button: true,
      child: Material(
        color: p.surface,
        shape: shape,
        // A soft lift off the brand panel, so it reads as the place to start.
        elevation: outlined ? 0 : 2,
        shadowColor: Colors.black.withValues(alpha: 0.25),
        child: InkWell(
          customBorder: shape,
          onTap: () => context.push(route),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.md),
            child: Row(
              children: [
                Icon(Icons.search_rounded, color: p.brand),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text(hint, style: text.bodyLarge?.copyWith(color: p.muted)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
