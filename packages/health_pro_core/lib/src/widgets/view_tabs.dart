import 'package:flutter/material.dart';

import '../theme/brand.dart';
import 'motion.dart';
import 'shortcuts.dart';

/// One of [ViewTabs]: its [label], an [icon], and a [count] beside it
/// (null for none).
class ViewTab<T> {
  final T value;
  final String label;
  final IconData icon;
  final int? count;

  const ViewTab({required this.value, required this.label, required this.icon, this.count});
}

/// Under the open tab: raised on a card in the light; a lighter pill in the
/// dark, where a shadow doesn't show.
BoxDecoration _raised(Brand brand) => BoxDecoration(
      color: brand.isLight ? brand.card : Colors.white.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(999),
      boxShadow: brand.isLight ? brand.cardShadow : const [],
    );

/// A page's views, side by side on a soft pill track: the open one raised on
/// a pill that glides to the one picked, its icon in the highlight colour,
/// each with its count. On a phone ([compactBelow]) the tabs share the width
/// and drop their icons (and their counts, where even that is too narrow).
/// The view picked builds itself up from its side ([PageReveal.restart]).
/// Instant with Reduce motion. 1 to 9 open them, each but the open one
/// showing its key at a computer ([TabKeys]).
class ViewTabs<T> extends StatefulWidget {
  final List<ViewTab<T>> tabs;
  final T selected;
  final ValueChanged<T> onChanged;
  final double compactBelow;

  const ViewTabs({super.key, required this.tabs, required this.selected, required this.onChanged, this.compactBelow = 520});

  @override
  State<ViewTabs<T>> createState() => _ViewTabsState<T>();
}

class _ViewTabsState<T> extends State<ViewTabs<T>> {
  final _row = GlobalKey();
  var _keys = <GlobalKey>[];

  /// Where the open tab sits in the row, once laid out: the pill goes there.
  /// Until then (or if it can't be found) the open tab is raised on its own.
  Rect? _pill;

  // After each layout, the pill goes to where the open tab is: it glides there.
  void _place() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final i = widget.tabs.indexWhere((t) => t.value == widget.selected);
      final row = _row.currentContext?.findRenderObject();
      final tab = i < 0 || i >= _keys.length ? null : _keys[i].currentContext?.findRenderObject();
      final pill = row is RenderBox && tab is RenderBox && row.hasSize && tab.hasSize
          ? tab.localToGlobal(Offset.zero, ancestor: row) & tab.size
          : null;
      if (pill != _pill) setState(() => _pill = pill);
    });
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final tabs = widget.tabs;
    if (_keys.length != tabs.length) _keys = [for (final _ in tabs) GlobalKey()];
    final pill = _pill;
    return LayoutBuilder(
      builder: (context, constraints) {
        _place();
        final compact = constraints.maxWidth < widget.compactBelow;
        // A tab's share of a phone's width, after the track's padding and the gaps.
        final share = (constraints.maxWidth - 10 - 4 * (tabs.length - 1)) / tabs.length;
        final counts = !compact || share >= 104;
        // The view that opens builds itself up, as a page does (PageReveal),
        // coming in from the side of the tab picked.
        void pick(T value) {
          if (value != widget.selected) {
            final from = tabs.indexWhere((t) => t.value == widget.selected);
            PageReveal.restart(context, side: tabs.indexWhere((t) => t.value == value) > from ? 1 : -1);
          }
          widget.onChanged(value);
        }

        Widget tab(int i, ViewTab<T> t, {required bool compact, required bool counts}) => _Tab(
            key: _keys[i],
            tab: t,
            keys: t.value == widget.selected ? null : TabKeys.keysAt(i)?.label,
            selected: t.value == widget.selected,
            raised: pill == null,
            compact: compact,
            counts: counts,
            onTap: () => pick(t.value));
        final row = Row(
          key: _row,
          mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
          children: [
            for (final (i, t) in tabs.indexed) ...[
              if (i > 0) const SizedBox(width: 4),
              if (compact)
                Expanded(child: tab(i, t, compact: true, counts: counts))
              else
                tab(i, t, compact: false, counts: true),
            ],
          ],
        );
        final track = Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: brand.surfaceAlt,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: brand.fieldBorder.withValues(alpha: brand.isLight ? 0.6 : 0.3)),
          ),
          child: Stack(
            children: [
              if (pill != null)
                AnimatedPositioned.fromRect(
                  rect: pill,
                  duration: Motion.of(context, Motion.card),
                  curve: Motion.arrive,
                  child: DecoratedBox(decoration: _raised(brand)),
                ),
              row,
            ],
          ),
        );
        return PageShortcuts(
          group: 'Tabs on the page',
          shortcuts: [
            for (final (i, t) in tabs.indexed)
              if (TabKeys.keysAt(i) case final keys?) PageShortcut(keys, t.label, t.value == widget.selected ? null : () => pick(t.value)),
          ],
          child: Semantics(container: true, explicitChildNodes: true, child: compact
                ? track
                // A little smaller where the names and their keys don't quite fit.
                : Align(alignment: Alignment.centerLeft, child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: track))),
        );
      },
    );
  }
}

class _Tab<T> extends StatelessWidget {
  final ViewTab<T> tab;
  final String? keys;
  final bool selected;

  /// The open tab raised on its own (before the gliding pill is placed).
  final bool raised;
  final bool compact;
  final bool counts;
  final VoidCallback onTap;

  const _Tab(
      {super.key,
      required this.tab,
      required this.keys,
      required this.selected,
      required this.raised,
      required this.compact,
      required this.counts,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final duration = Motion.of(context, Motion.hover);
    final ink = selected ? brand.ink : brand.muted;
    final count = counts ? tab.count : null;
    return Semantics(
      button: true,
      selected: selected,
      label: count == null ? tab.label : '${tab.label}, $count',
      excludeSemantics: true,
      child: Container(
        decoration: selected && raised ? _raised(brand) : null,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: selected ? null : onTap,
            borderRadius: BorderRadius.circular(999),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 14, vertical: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (!compact) ...[
                    AnimatedSwitcher(
                      duration: duration,
                      child: Icon(tab.icon, key: ValueKey(selected), size: 18, color: selected ? brand.highlight : brand.muted),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: AnimatedDefaultTextStyle(
                      duration: duration,
                      curve: Motion.ease,
                      style: TextStyle(
                        fontFamily: brandFont,
                        fontSize: compact ? 13 : 14,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                        color: ink,
                      ),
                      child: Text(tab.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  if (count != null) ...[
                    SizedBox(width: compact ? 4 : 6),
                    AnimatedContainer(
                      duration: duration,
                      curve: Motion.ease,
                      constraints: const BoxConstraints(minWidth: 22),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: (selected ? brand.highlight : brand.muted).withValues(alpha: selected ? 0.14 : 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$count',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: selected ? brand.readable(brand.highlight) : brand.muted,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                  if (keys != null && !compact) ShortcutHint(keys!),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
