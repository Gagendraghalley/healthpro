import 'package:flutter/material.dart';

import '../../core/theme/app_tokens.dart';

/// A group's name over it, in small grey type, as settings lists set them.
class GroupLabel extends StatelessWidget {
  final String title;

  const GroupLabel(this.title, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.xxs, 0, Space.xxs, Space.xs),
        child: Semantics(
          header: true,
          child: Text(
            title,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: context.palette.muted,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
          ),
        ),
      );
}

/// Rows of a settings list on one card under an optional [title], with a
/// hairline between rows that starts where their text does.
class SettingsGroup extends StatelessWidget {
  final String? title;
  final List<Widget> children;

  const SettingsGroup({super.key, this.title, required this.children});

  /// Where a row's text starts: the tile's padding, a 24 icon and the gap.
  static const _textStart = 54.0;

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) GroupLabel(title),
        Card(
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const Divider(indent: _textStart),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// One row of a [SettingsGroup]: a plain icon, a label and an optional
/// [subtitle], with a chevron when it opens another screen. [color] tints
/// the icon and label (red for deleting); [trailing] replaces the chevron.
class SettingsTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final Color? color;
  final Widget? trailing;
  final bool showChevron;
  final VoidCallback? onTap;

  const SettingsTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.color,
    this.trailing,
    this.showChevron = true,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final subtitle = this.subtitle;
    return ListTile(
      leading: Icon(icon, color: color ?? p.inkSoft),
      title: Text(label, style: TextStyle(fontWeight: FontWeight.w500, color: color)),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: trailing ?? (showChevron ? Icon(Icons.chevron_right_rounded, color: p.muted) : null),
      onTap: onTap,
    );
  }
}
