import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../sound/loading_sounds.dart';
import '../sound/tap_sounds.dart';
import '../sound/ui_sounds.dart';
import '../theme/brand.dart';
import '../utils/friendly_error.dart';
import 'art3d.dart';
import 'motion.dart';

/// Loading (the shape of the page, shimmering), error (with Try again) and
/// data, for an [AsyncValue]; the data fades in. Each has its sound
/// (LoadingSound): loading, or loading again as they asked (the page stays,
/// pull to refresh, Try again), then the data's; the error's as it shows.
class AsyncValueView<T> extends StatelessWidget {
  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final VoidCallback? onRetry;

  /// While it loads: a page's shape unless given ([LoadingSkeleton.rows] for
  /// a list inside a page).
  final Widget? loading;

  const AsyncValueView({super.key, required this.value, required this.data, this.onRetry, this.loading});

  @override
  Widget build(BuildContext context) {
    final content = value.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      // Arrived: the page builds itself up again (StepIn), as when it opened.
      data: (item) => KeyedSubtree(key: const ValueKey('async-data'), child: RevealRestart(child: data(item))),
      loading: () => KeyedSubtree(key: const ValueKey('async-loading'), child: loading ?? const LoadingSkeleton()),
      error: (e, _) => KeyedSubtree(
        key: const ValueKey('async-error'),
        child: PlaySound(
          UiSound.error,
          child: EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Could not load this',
            message: friendlyError(e),
            actionLabel: onRetry == null ? null : 'Try again',
            onAction: onRetry,
          ),
        ),
      ),
    );
    return LoadingSound(
      waiting: value.isLoading,
      reload: value.hasValue || value.hasError,
      child: reduceMotion(context) ? content : _arriving(content),
    );
  }

  Widget _arriving(Widget content) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      reverseDuration: const Duration(milliseconds: 180),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 0.015), end: Offset.zero).animate(animation),
          child: child,
        ),
      ),
      child: content,
    );
  }
}

/// A friendly message where a list or page has nothing to show: its [art] (a
/// 3D picture, else [icon]) popping in inside two soft rings. [EmptyNote] is
/// the small one, inside a card.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final Art3D? art;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyState({super.key, required this.icon, required this.title, this.message, this.art, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    final accent = context.brand.accent;
    final blue = context.colors.tertiary;
    return Center(
      child: FadeSlideIn(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Two soft rings around the icon.
                Container(
                  width: 112,
                  height: 112,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(colors: [blue.withValues(alpha: 0.12), blue.withValues(alpha: 0.02)]),
                  ),
                  alignment: Alignment.center,
                  child: PopIn(
                    delay: const Duration(milliseconds: 120),
                    child: Container(
                      width: 72,
                      height: 72,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [accent.withValues(alpha: 0.18), blue.withValues(alpha: 0.18)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: art == null
                          ? Icon(icon, size: 34, color: context.colors.primary)
                          : Art3DIcon(art!, size: 42, fallback: icon, fallbackColor: context.colors.primary),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(title, style: context.text.titleMedium, textAlign: TextAlign.center),
                if (message != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    message!,
                    style: context.text.bodyMedium?.copyWith(color: context.brand.muted, height: 1.45),
                    textAlign: TextAlign.center,
                  ),
                ],
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    onPressed: onAction,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                    iconAlignment: IconAlignment.end,
                    label: Text(actionLabel!),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What a card, or a part of a page, says when it has nothing to show: a soft
/// panel of the theme's colour with its [art] (a 3D picture, else [icon])
/// popping in on a tinted disc, the [message] under an optional [title], and a
/// quiet action if given. As wide as it's let be; [EmptyState] is the page's.
class EmptyNote extends StatelessWidget {
  final IconData icon;
  final Art3D? art;
  final String? title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyNote({super.key, required this.icon, required this.message, this.art, this.title, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final accent = brand.accent;
    final tint = context.colors.tertiary;
    final ink = brand.readable(accent);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [accent.withValues(alpha: brand.isLight ? 0.055 : 0.08), tint.withValues(alpha: brand.isLight ? 0.02 : 0.03)],
        ),
        border: Border.all(color: accent.withValues(alpha: brand.isLight ? 0.13 : 0.16)),
      ),
      child: Row(
        children: [
          PopIn(
            delay: const Duration(milliseconds: 80),
            child: Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [accent.withValues(alpha: 0.16), tint.withValues(alpha: 0.12)],
                ),
              ),
              child: art == null ? Icon(icon, size: 20, color: ink) : Art3DIcon(art!, size: 26, fallback: icon, fallbackColor: ink),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (title != null) ...[
                  Text(title!, style: TextStyle(fontSize: 14, height: 1.3, fontWeight: FontWeight.w700, color: brand.ink)),
                  const SizedBox(height: 2),
                ],
                Text(message, style: TextStyle(fontSize: 13, height: 1.4, color: brand.muted)),
              ],
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(width: 8),
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

/// A small coloured label: 'Active', 'Pending', 'Verified'. A change of
/// status cross-fades: the colour glides, the words swap.
class StatusChip extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const StatusChip({super.key, required this.label, required this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final light = brand.isLight;
    final color = themeTone(context, this.color);
    final duration = Motion.of(context, Motion.dropdown);
    // In the light, a paler wash with a hairline of the colour, and the words
    // a shade deeper so amber and green read on white.
    final text = brand.readable(color);
    return AnimatedContainer(
      duration: duration,
      curve: Motion.ease,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: light ? 0.1 : 0.14),
        borderRadius: BorderRadius.circular(20),
        border: light ? Border.all(color: color.withValues(alpha: 0.22)) : null,
      ),
      child: AnimatedSwitcher(
        duration: duration,
        child: Row(
          key: ValueKey(label),
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 14, color: color), const SizedBox(width: 4)],
            // Shortened, never spilling, where a cell is narrow.
            Flexible(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: text, fontWeight: FontWeight.w700, fontSize: 12.5)),
            ),
          ],
        ),
      ),
    );
  }
}

/// A heading above a group on a page, with an optional action at the end.
class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;

  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    final title = Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Row(
        children: [
          Expanded(child: Text(text, style: context.text.titleMedium)),
          if (trailing != null) trailing!,
        ],
      ),
    );
    // Steps in as its page builds up, before the cards under it.
    return StepIn(offset: 10, child: title);
  }
}

/// A card with padding: the building block of every page.
class SectionCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  const SectionCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap});

  @override
  Widget build(BuildContext context) {
    // A soft shadow under it, as the dashboards' cards have.
    final card = DecoratedBox(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), boxShadow: context.brand.cardShadow),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      ),
    );
    // One that opens lifts under the mouse; each steps in as its page builds up.
    return StepIn(child: onTap == null ? card : HoverLift(radius: 16, child: card));
  }
}

/// A tappable row in a card: icon, title, subtitle and a chevron.
class MenuTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Color? iconColor;

  const MenuTile({super.key, required this.icon, required this.title, this.subtitle, this.onTap, this.trailing, this.iconColor});

  @override
  Widget build(BuildContext context) {
    final color = iconColor ?? context.colors.primary;
    final end = trailing ?? (onTap == null ? null : const Icon(Icons.chevron_right_rounded));
    // A Row, not a ListTile: a ListTile measures a wrapping subtitle as if it
    // had the whole width, so in an equal-height ResponsiveGrid the card came
    // out too short and the second line spilled out of it.
    final tile = Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.text.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant)),
                    ],
                  ],
                ),
              ),
              if (end != null) ...[const SizedBox(width: 12), end],
            ],
          ),
        ),
      ),
    );
    // The tiles of a page step in one after another as it builds up.
    return StepIn(offset: 12, child: tile);
  }
}

/// A setting in a card: its icon in a soft square of the theme's colour (or
/// [color]), what it is, a line about it, and what's at the end (a switch, a
/// chevron, a button). A Row, not a ListTile, for the reason in [MenuTile]:
/// in a pair of equal-height cards a ListTile came out short and spilled when
/// its subtitle wrapped.
class SettingRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? color;

  const SettingRow(
      {super.key, required this.icon, required this.title, this.subtitle, this.trailing, this.onTap, this.color});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final tone = color ?? brand.accent;
    final row = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: tone.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(11)),
              child: Icon(icon, size: 19, color: brand.readable(tone)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: TextStyle(color: brand.ink, fontSize: 15, fontWeight: FontWeight.w700)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: TextStyle(color: brand.muted, fontSize: 13, height: 1.35)),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 12), trailing!],
          ],
        ),
      ),
    );
    // A card's rows step in after it, one after another.
    return StepIn(offset: 10, child: row);
  }
}

/// A number with its label, for dashboards.
class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color? color;
  final VoidCallback? onTap;

  const StatTile({super.key, required this.label, required this.value, required this.icon, this.color, this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = color == null ? context.colors.primary : themeTone(context, color!);
    return SectionCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: c),
          const SizedBox(height: 10),
          Text(value, style: context.text.headlineSmall?.copyWith(color: c)),
          const SizedBox(height: 2),
          Text(label, style: context.text.bodySmall?.copyWith(color: context.brand.muted), maxLines: 2),
        ],
      ),
    );
  }
}

/// A row of label and value, for details.
class InfoRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const InfoRow({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: context.brand.muted),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ],
      ),
    );
    // A card's details step in after it, one after another.
    return StepIn(offset: 8, child: row);
  }
}
