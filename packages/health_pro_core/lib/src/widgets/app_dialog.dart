import 'package:flutter/material.dart';

import '../theme/brand.dart';
import 'dashboard_kit.dart';
import 'shortcuts.dart';
import 'side_panel.dart';

/// Every dialog's frame, the till's look shared by the whole app: a header
/// with its [icon] on a tile of the theme's colour (red when it can't be
/// undone, [danger]) or [leading] in its place, the title, a line under it
/// and a close key; the content; and a footer bar with the actions, the main
/// one last, [footerStart] at the left. In the light a faint wash of the
/// tile's colour lights the header.
///
/// Built like [AlertDialog] (title, content, actions), so one becomes the
/// other by its name: as wide as its content, or [width] wide. The content
/// scrolls itself unless [scrollable]. [busy] holds the close key. In a
/// [SidePanelLayout] it fills the panel instead, its footer at the foot, with a
/// deep green header ([SidePanel.header]); its Close is the one at the top, with its key.
class AppDialog extends StatelessWidget {
  final IconData? icon;
  final Widget? leading;
  final Widget? title;
  final String? subtitle;
  final Widget? content;
  final List<Widget>? actions;
  final Widget? footerStart;
  final double? width;
  final bool danger;
  final bool busy;
  final bool scrollable;
  final bool showClose;
  final EdgeInsetsGeometry? contentPadding;

  const AppDialog({
    super.key,
    this.icon,
    this.leading,
    this.title,
    this.subtitle,
    this.content,
    this.actions,
    this.footerStart,
    this.width,
    this.danger = false,
    this.busy = false,
    this.scrollable = false,
    this.showClose = true,
    this.contentPadding,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final theme = Theme.of(context);
    final panel = SidePanel.maybeOf(context);
    final tone = danger ? brand.danger : brand.accent;
    final badge = leading ?? (icon == null ? null : AppDialogIcon(icon!, color: tone));
    final hasHeader = title != null || badge != null || showClose;
    final hasFooter = (actions?.isNotEmpty ?? false) || footerStart != null;

    final header = Container(
      decoration: panel != null
          ? BoxDecoration(gradient: SidePanel.header(context))
          : brand.isLight
              ? BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [tone.withValues(alpha: 0.07), tone.withValues(alpha: 0)],
                  ),
                )
              : null,
      padding: panel != null ? const EdgeInsets.fromLTRB(20, 16, 10, 16) : EdgeInsets.fromLTRB(24, 22, showClose ? 14 : 24, 4),
      child: Row(children: [
        if (badge != null) ...[badge, const SizedBox(width: 14)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            if (title != null)
              DefaultTextStyle(
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontFamily: displayFont, fontSize: 19, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -0.1, color: panel != null ? Colors.white : ink.heading),
                child: title!,
              ),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(subtitle!, style: TextStyle(fontSize: 13, height: 1.3, color: panel != null ? Colors.white.withValues(alpha: 0.78) : brand.muted)),
            ],
          ]),
        ),
        if (showClose) ...[
          const SizedBox(width: 8),
          if (panel != null) const ShortcutHint(WindowKeys.close),
          IconButton(
            tooltip: 'Close',
            color: panel != null ? Colors.white : null,
            icon: const Icon(Icons.close_rounded),
            onPressed: busy ? null : () => SidePanel.close(context),
          ),
        ],
      ]),
    );

    Widget? body;
    if (content != null) {
      final padding = contentPadding ?? (panel != null ? const EdgeInsets.all(20) : EdgeInsets.fromLTRB(24, hasHeader ? 16 : 24, 24, 22));
      // Messages in the dialog's softer ink, as AlertDialog has them.
      final styled = DefaultTextStyle(
        style: theme.dialogTheme.contentTextStyle ?? theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant),
        child: content!,
      );
      body = Flexible(
        fit: panel == null ? FlexFit.loose : FlexFit.tight,
        child: scrollable ? SingleChildScrollView(padding: padding, child: styled) : Padding(padding: padding, child: styled),
      );
    }

    Widget frame = Column(
      mainAxisSize: panel == null ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasHeader) header,
        if (body != null) body,
        if (body == null && hasHeader) const SizedBox(height: 18),
        if (hasFooter)
          Container(
            decoration: panel != null
                ? BoxDecoration(color: ink.card, border: Border(top: BorderSide(color: brand.glassBorder)))
                : BoxDecoration(color: ink.tint, border: Border(top: BorderSide(color: brand.glassBorder))),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            // The actions wrap onto a second line rather than overflow a narrow phone.
            child: Row(children: [
              if (footerStart != null) footerStart!,
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: actions ?? const [],
                ),
              ),
            ]),
          ),
      ],
    );
    if (panel != null) {
      final radius = BorderRadius.circular(18);
      return DecoratedBox(
        decoration: BoxDecoration(borderRadius: radius, boxShadow: SidePanel.shadow(context)),
        child: Material(
          color: SidePanel.ground(context),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: radius, side: SidePanel.outline(context)),
          child: frame,
        ),
      );
    }
    frame = width == null ? IntrinsicWidth(child: frame) : ConstrainedBox(constraints: BoxConstraints(maxWidth: width!), child: frame);
    return Dialog(insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24), clipBehavior: Clip.antiAlias, child: frame);
  }
}

/// A dialog's icon on a tile of [color], a little lighter at the top left and
/// deeper at the bottom right, with a soft glow under it. In a
/// [SidePanelLayout], which stays on the page, clear glass on its header.
class AppDialogIcon extends StatelessWidget {
  final IconData icon;
  final Color color;

  const AppDialogIcon(this.icon, {super.key, required this.color});

  @override
  Widget build(BuildContext context) {
    if (SidePanel.maybeOf(context) != null) {
      return Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withValues(alpha: 0.22))),
        child: Icon(icon, size: 20, color: Colors.white),
      );
    }
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(color, Colors.white, 0.08)!, Color.lerp(color, Colors.black, 0.3)!],
        ),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.3), blurRadius: 14, spreadRadius: -6, offset: const Offset(0, 6))],
      ),
      child: Icon(icon, size: 22, color: Colors.white),
    );
  }
}
