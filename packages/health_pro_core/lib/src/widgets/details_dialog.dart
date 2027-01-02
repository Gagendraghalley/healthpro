import 'package:flutter/material.dart';

import '../theme/brand.dart';
import 'app_dialog.dart';
import 'dashboard_kit.dart';
import 'motion.dart';
import 'paging.dart';
import 'serial_row.dart';
import 'shortcuts.dart';
import 'side_panel.dart';

/// What's behind a summary card, in a dialog: the card shows the figure, a
/// tap opens all of it. These are its parts: the frame ([DetailsDialog]), a
/// row of figures ([DetailFacts]), headings ([DetailHeading]), shares of a
/// total ([DetailShare]), bars over time ([DetailBars]), a sum line by line
/// ([DetailBox] of [DetailLine]s) and rows ([DetailRows]).

/// [items] added up by [key]: (key, amount, how many), the largest amount
/// first.
List<(K, int, int)> detailTotals<T, K>(Iterable<T> items, K Function(T) key, int Function(T) amount) {
  final sums = <K, (int, int)>{};
  for (final item in items) {
    final (sum, count) = sums[key(item)] ?? (0, 0);
    sums[key(item)] = (sum + amount(item), count + 1);
  }
  return [for (final e in sums.entries) (e.key, e.value.$1, e.value.$2)]..sort((a, b) => b.$2.compareTo(a.$2));
}

/// '1 sale', '3 sales' ([many] when it isn't [one] with an s).
String detailCount(int n, String one, [String? many]) => '$n ${n == 1 ? one : (many ?? '${one}s')}';

/// A card's details: its icon on its colour, the title and what it covers
/// ([subtitle]), the details scrolling, [actions] in the footer.
class DetailsDialog extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final List<Widget> children;
  final List<Widget>? actions;

  const DetailsDialog({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.children,
    this.actions,
  });

  @override
  Widget build(BuildContext context) => AppDialog(
        leading: AppDialogIcon(icon, color: themeTone(context, color)),
        title: Text(title),
        subtitle: subtitle,
        width: 560,
        scrollable: true,
        actions: actions,
        content: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}

/// A few figures side by side, each on a soft tile: (the figure, what it is).
/// In a [SidePanelLayout] they are one card, three to a line, with hairlines
/// between; those after the first line are smaller.
class DetailFacts extends StatelessWidget {
  final List<(String, String)> facts;

  const DetailFacts(this.facts, {super.key});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    Widget figure((String, String) fact, {double size = 18}) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(fact.$1,
                  style: TextStyle(
                      fontFamily: displayFont,
                      fontSize: size,
                      fontWeight: FontWeight.w700,
                      color: ink.heading,
                      fontFeatures: const [FontFeature.tabularFigures()])),
            ),
            const SizedBox(height: 2),
            Text(fact.$2, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, height: 1.25, color: brand.muted)),
          ],
        );
    final inPanel = SidePanel.maybeOf(context) != null;
    final tile = BoxDecoration(
        color: inPanel ? ink.card : ink.tint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: brand.glassBorder),
        boxShadow: inPanel ? SidePanel.cardShadow(context) : null);
    if (inPanel) {
      const perLine = 3;
      final line = BorderSide(color: brand.glassBorder);
      return DecoratedBox(
        decoration: tile,
        child: Column(children: [
          for (var from = 0; from < facts.length; from += perLine)
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (i, fact) in facts.skip(from).take(perLine).indexed)
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
                      decoration: BoxDecoration(border: Border(left: i > 0 ? line : BorderSide.none, top: from > 0 ? line : BorderSide.none)),
                      child: figure(fact, size: from == 0 ? 20 : 15),
                    ),
                  ),
              ]),
            ),
        ]),
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < facts.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(child: Container(padding: const EdgeInsets.fromLTRB(12, 10, 12, 10), decoration: tile, child: figure(facts[i]))),
          ],
        ],
      ),
    );
  }
}

/// What can be done with a thing, two to a line, all of one size ([DetailAction]);
/// an odd last one is as wide as both.
class DetailActions extends StatelessWidget {
  final List<Widget> actions;

  const DetailActions(this.actions, {super.key});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < actions.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 8),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: actions[i]),
              if (i + 1 < actions.length) ...[const SizedBox(width: 8), Expanded(child: actions[i + 1])],
            ]),
          ),
        ],
      ]);
}

/// One of [DetailActions]: its icon, what it does, and its [keys] at the right.
class DetailAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final String keys;
  final VoidCallback? onPressed;

  const DetailAction({super.key, required this.icon, required this.label, required this.keys, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        backgroundColor: ink.card,
        foregroundColor: ink.heading,
        side: BorderSide(color: brand.glassBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Row(children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(color: brand.accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(9)),
          child: Icon(icon, size: 17, color: brand.readable(brand.accent)),
        ),
        const SizedBox(width: 10),
        Expanded(
            child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, height: 1.15, fontWeight: FontWeight.w600))),
        ShortcutHint(keys),
      ]),
    );
  }
}

/// A part's heading, small and spaced out like a card's own caption;
/// [trailing] at the right.
class DetailHeading extends StatelessWidget {
  final String text;
  final String? trailing;

  const DetailHeading(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 22, 2, 8),
      child: LayoutBuilder(
        builder: (context, box) => Row(
          children: [
            Expanded(
              child: Text(text.toUpperCase(),
                  semanticsLabel: text,
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: ConsoleInk.of(context).heading)),
            ),
            // At most half the row, so a long note never runs past a phone's edge.
            if (trailing != null) ...[
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: box.maxWidth / 2),
                child: Text(trailing!,
                    maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end, style: TextStyle(fontSize: 12, color: brand.muted)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One part of a total: its name, a [note] (how many), its [value], and its
/// [share] (0 to 1) as a bar that fills as it arrives, written as a
/// [percent] too unless the bar measures something else.
class DetailShare extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? note;
  final String value;
  final double share;
  final Color color;
  final bool percent;

  const DetailShare({
    super.key,
    required this.icon,
    required this.label,
    this.note,
    required this.value,
    required this.share,
    required this.color,
    this.percent = true,
  });

  /// [part] of [total] (no bar when [total] is 0).
  static double of(num part, num total) => total <= 0 ? 0 : (part / total).clamp(0.0, 1.0).toDouble();

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: brand.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: label, style: TextStyle(fontWeight: FontWeight.w600, color: ink.heading)),
                    if (note != null) TextSpan(text: '  ·  $note', style: TextStyle(fontSize: 12, color: brand.muted)),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (percent) ...[
                Text('${(share * 100).round()}%', style: TextStyle(fontSize: 12, color: brand.muted)),
                const SizedBox(width: 10),
              ],
              Text(value, style: TextStyle(fontWeight: FontWeight.w700, color: ink.heading)),
            ],
          ),
          const SizedBox(height: 6),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: reduceMotion(context) ? share : 0, end: share),
            duration: Motion.chart,
            curve: Motion.ease,
            builder: (context, v, _) => ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: v, minHeight: 6, color: color, backgroundColor: color.withValues(alpha: 0.12)),
            ),
          ),
        ],
      ),
    );
  }
}

/// One bar of [DetailBars]: its [label] under it, its [tip] on hover.
typedef DetailBar = ({String label, String tip, int value});

/// Bars side by side, up for a value above 0 and down ([downColor]) below
/// it; [selected] in full colour and the rest soft (all full when none);
/// [valueLabel] writes each value over its bar.
class DetailBars extends StatelessWidget {
  final List<DetailBar> bars;
  final int? selected;
  final Color color;
  final Color? downColor;
  final String Function(int)? valueLabel;
  final String empty;

  const DetailBars({
    super.key,
    required this.bars,
    required this.color,
    required this.empty,
    this.selected,
    this.downColor,
    this.valueLabel,
  });

  static const _height = 96.0;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final up = bars.fold(0, (most, b) => b.value > most ? b.value : most);
    final down = bars.fold(0, (most, b) => -b.value > most ? -b.value : most);
    if (up + down == 0) return DetailEmpty(empty);
    final upHeight = _height * up / (up + down);
    final downHeight = _height - upHeight;
    // Room over the bars for their values.
    final room = valueLabel == null ? 0.0 : 16.0;
    final still = reduceMotion(context);

    Widget bar(int i, double height, {required bool above}) {
      final tone = above ? color : (downColor ?? brand.danger);
      final full = selected == null || selected == i;
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: still ? 1 : 0, end: 1),
        duration: Motion.chart,
        curve: Motion.ease,
        builder: (context, t, _) => Container(
          height: height * t,
          decoration: BoxDecoration(
            color: full ? tone : tone.withValues(alpha: 0.3),
            borderRadius: above ? const BorderRadius.vertical(top: Radius.circular(4)) : const BorderRadius.vertical(bottom: Radius.circular(4)),
          ),
        ),
      );
    }

    return Column(
      children: [
        SizedBox(
          height: _height + 1,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, b) in bars.indexed)
                Expanded(
                  child: Tooltip(
                    message: b.tip,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Column(
                        children: [
                          SizedBox(
                            height: upHeight,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (valueLabel != null && b.value > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 3),
                                    child: Text(valueLabel!(b.value),
                                        maxLines: 1, style: TextStyle(fontSize: 10.5, height: 1.2, fontWeight: FontWeight.w700, color: brand.muted)),
                                  ),
                                bar(i, b.value > 0 ? ((upHeight - room) * b.value / up).clamp(0.0, _height) : 0, above: true),
                              ],
                            ),
                          ),
                          Container(height: 1, color: brand.glassBorder),
                          SizedBox(
                            height: downHeight,
                            child: Align(
                                alignment: Alignment.topCenter,
                                child: bar(i, b.value < 0 ? downHeight * -b.value / down : 0, above: false)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final (i, b) in bars.indexed)
              Expanded(
                child: Text(b.label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: selected == i ? FontWeight.w800 : FontWeight.w500,
                        color: selected == i ? ink.heading : brand.muted)),
              ),
          ],
        ),
      ],
    );
  }
}

/// A soft box for a sum worked out line by line ([DetailLine]s).
class DetailBox extends StatelessWidget {
  final List<Widget> children;

  const DetailBox(this.children, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        decoration: BoxDecoration(
            color: ConsoleInk.of(context).tint, borderRadius: BorderRadius.circular(14), border: Border.all(color: context.brand.glassBorder)),
        child: Column(children: children),
      );
}

/// One line of a sum: what, a [note], and how much; [bold] for a subtotal,
/// [indent] for a part of one, [total] for the answer, larger.
class DetailLine extends StatelessWidget {
  final String label;
  final String value;
  final String? note;
  final bool bold;
  final bool indent;
  final bool total;
  final Color? color;

  const DetailLine(this.label, this.value,
      {super.key, this.note, this.bold = false, this.indent = false, this.total = false, this.color});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final weight = bold ? FontWeight.w700 : FontWeight.w500;
    final size = total ? 17.0 : 14.0;
    final tone = color ?? (bold ? ink.heading : ink.body);
    return Padding(
      padding: EdgeInsets.fromLTRB(indent ? 26 : 0, 5, 0, 5),
      // The amount takes at most 60% of the row and wraps there, so a long one
      // (two amounts side by side) stays inside a phone.
      child: LayoutBuilder(
        builder: (context, box) => Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: label, style: TextStyle(fontSize: size, fontWeight: weight, color: tone)),
                  if (note != null) TextSpan(text: '  ·  $note', style: TextStyle(fontSize: 12, color: brand.muted)),
                ]),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 10),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * 0.6),
              child: Text(value,
                  textAlign: TextAlign.end,
                  style: TextStyle(fontSize: size, fontWeight: weight, color: tone, fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rows in one bordered box, a line between each, and each with its serial
/// number; figures that add up ([DetailLine], [DetailShare]) have none.
class DetailRows extends StatefulWidget {
  final List<Widget> rows;

  const DetailRows(this.rows, {super.key});

  @override
  State<DetailRows> createState() => _DetailRowsState();
}

/// Ten at a time, as every long list.
class _DetailRowsState extends State<DetailRows> {
  static final _size = listPageSizes.first;
  int _page = 0;

  @override
  void didUpdateWidget(DetailRows oldWidget) {
    super.didUpdateWidget(oldWidget);
    _page = pageAfterChange(_page, _size, oldWidget.rows.length, widget.rows.length);
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    final all = widget.rows;
    final rows = all.skip(_page * _size).take(_size).toList();
    final numbered = !all.any((r) => r is DetailLine || r is DetailShare);
    return Container(
      decoration: BoxDecoration(
          color: SidePanel.maybeOf(context) == null ? null : ConsoleInk.of(context).card,
          borderRadius: radius,
          border: Border.all(color: context.brand.glassBorder),
          boxShadow: SidePanel.maybeOf(context) == null ? null : SidePanel.cardShadow(context)),
      child: ClipRRect(
        borderRadius: radius,
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                if (numbered) SerialRow(serial: _page * _size + i + 1, child: rows[i]) else rows[i],
              ],
              if (all.length > _size) ...[
                const Divider(height: 1),
                ListPager(page: _page, pageSize: _size, total: all.length, onPage: (p) => setState(() => _page = p)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One row in [DetailRows]: [leading] (an avatar, a badge), what it is and a
/// line under it, and its [value] with a [valueNote] under that; [onTap]
/// opens it.
class DetailRow extends StatelessWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;
  final String? value;
  final String? valueNote;
  final Color? valueColor;
  final Widget? trailing;
  final VoidCallback? onTap;

  const DetailRow({
    super.key,
    required this.title,
    this.leading,
    this.subtitle,
    this.value,
    this.valueNote,
    this.valueColor,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      // The money takes at most 45% of the row, so on a phone the name keeps
      // its room and a long note wraps instead of running past the edge.
      child: LayoutBuilder(
        builder: (context, box) => Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: ink.heading)),
                  if (subtitle != null && subtitle!.isNotEmpty)
                    Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: brand.muted)),
                ],
              ),
            ),
            if (value != null || valueNote != null) ...[
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: box.maxWidth * 0.45),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (value != null)
                      Text(value!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontWeight: FontWeight.w700, color: valueColor ?? ink.heading, fontFeatures: const [FontFeature.tabularFigures()])),
                    if (valueNote != null)
                      Text(valueNote!,
                          maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end, style: TextStyle(fontSize: 12, color: brand.muted)),
                  ],
                ),
              ),
            ],
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            if (onTap != null) Icon(Icons.chevron_right_rounded, color: brand.muted),
          ],
        ),
      ),
    );
    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}

/// A short line under the figures: something to know about them, in the
/// warning colour unless [color].
class DetailNote extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? color;

  const DetailNote({super.key, required this.icon, required this.text, this.color});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final tone = brand.readable(color ?? brand.warning);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          Icon(icon, size: 16, color: tone),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: tone))),
        ],
      ),
    );
  }
}

/// Nothing to show, said plainly.
class DetailEmpty extends StatelessWidget {
  final String text;

  const DetailEmpty(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Text(text, style: TextStyle(color: context.brand.muted)),
      );
}
