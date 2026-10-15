import 'package:flutter/material.dart';

import '../../core/theme/app_tokens.dart';
import '../../web/web_layout.dart';
import '../../web/web_widgets.dart';

/// Friendly message when a list is empty, with an optional button.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final actionLabel = this.actionLabel;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // A wide browser window: the icon on a soft disc of the brand's tint.
              WebLayout.isWide(context) ? _WebIconDisc(icon) : IconHalo(icon: icon, color: context.palette.muted),
              const SizedBox(height: 20),
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: context.palette.inkSoft,
                      fontWeight: FontWeight.w500,
                      height: 1.45,
                    ),
              ),
              if (actionLabel != null) ...[
                const SizedBox(height: 24),
                FilledButton.tonal(
                  onPressed: onAction,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 50),
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                  ),
                  child: Text(actionLabel),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// An empty state's icon in a wide browser window: in the brand's orange on
/// a disc fading from its tint, with the web's soft shadow.
class _WebIconDisc extends StatelessWidget {
  final IconData icon;

  const _WebIconDisc(this.icon);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: 88,
      height: 88,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.brandTint, Color.alphaBlend(p.brandTint.withValues(alpha: 0.35), p.surface)],
        ),
        border: Border.all(color: p.brand.withValues(alpha: 0.14)),
        boxShadow: webShadow(p),
      ),
      child: Icon(icon, size: 38, color: p.brand),
    );
  }
}

/// A large icon at the top of empty and error states: drawn plainly in
/// [color], over a short rule, without rings or glows.
class IconHalo extends StatelessWidget {
  final IconData icon;
  final Color? color;

  const IconHalo({super.key, required this.icon, this.color});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = this.color ?? p.brand;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 52, color: color),
        const SizedBox(height: 12),
        Container(width: 28, height: 3, color: color.withValues(alpha: 0.5)),
      ],
    );
  }
}
