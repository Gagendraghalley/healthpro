import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme/app_tokens.dart';
import 'web_layout.dart';
import 'web_widgets.dart';

/// Cards side by side in a wide window, as many columns as fit cards of at
/// least [minItemWidth]; every card in a row as tall as the tallest, so
/// the rows line up ([equalHeights]; off for list tiles, whose measured
/// height can fall short of what they draw). For the lists the phone shows
/// one under another.
/// When the grid first shows, its cards fade and rise into place one after
/// another; under the pointer a card lifts a little on a deeper shadow
/// ([hoverLift]; off for cards that open nothing).
class WebCardGrid extends StatefulWidget {
  final List<Widget> children;
  final double minItemWidth;
  final double spacing;

  /// At most this many columns, however wide the window.
  final int maxColumns;

  final bool equalHeights;
  final bool hoverLift;

  const WebCardGrid({
    super.key,
    required this.children,
    this.minItemWidth = 340,
    this.spacing = 16,
    this.maxColumns = 4,
    this.equalHeights = true,
    this.hoverLift = true,
  });

  @override
  State<WebCardGrid> createState() => _WebCardGridState();
}

class _WebCardGridState extends State<WebCardGrid> {
  /// Cards arrive one after another only as the grid first shows: not
  /// again when the window is resized into more or fewer columns, nor for
  /// cards a filter brings in later.
  static const _arrival = Duration(milliseconds: 900);
  final _age = Stopwatch()..start();

  @override
  Widget build(BuildContext context) {
    final children = widget.children;
    final spacing = widget.spacing;
    final equalHeights = widget.equalHeights;
    final arriving = _age.elapsed < _arrival;
    return LayoutBuilder(
      builder: (context, constraints) {
        final fit = ((constraints.maxWidth + spacing) / (widget.minItemWidth + spacing)).floor();
        final columns = max(1, min(fit, widget.maxColumns));
        Widget row(int i) => Row(
              crossAxisAlignment: equalHeights ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
              children: [
                for (var j = i; j < i + columns; j++) ...[
                  if (j > i) SizedBox(width: spacing),
                  Expanded(
                    child: j < children.length
                        ? _Cell(
                            // Row by row, then across: at most a short wait for the last.
                            delay: arriving ? Duration(milliseconds: 50 * min(j, 8)) : null,
                            hoverLift: widget.hoverLift,
                            child: children[j],
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i += columns)
              Padding(
                padding: EdgeInsets.only(bottom: i + columns < children.length ? spacing : 0),
                child: equalHeights ? IntrinsicHeight(child: row(i)) : row(i),
              ),
          ],
        );
      },
    );
  }
}

/// One card of a grid, on the web's soft shadow: arriving after [delay]
/// (null: there already), and lifting under the pointer when [hoverLift].
class _Cell extends StatefulWidget {
  final Duration? delay;
  final bool hoverLift;
  final Widget child;

  const _Cell({required this.delay, required this.hoverLift, required this.child});

  @override
  State<_Cell> createState() => _CellState();
}

class _CellState extends State<_Cell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final lifted = _hovered && widget.hoverLift;
    final delay = widget.delay;
    // The lift says it can be clicked; the card itself only warms a touch,
    // rather than greying under the theme's hover wash.
    final card = widget.hoverLift
        ? Theme(
            data: theme.copyWith(hoverColor: p.brand.withValues(alpha: p.isDark ? 0.04 : 0.018)),
            child: widget.child,
          )
        : widget.child;
    return WebReveal(
      delay: delay ?? Duration.zero,
      animate: delay != null,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(0, lifted ? -3 : 0, 0),
          decoration: BoxDecoration(
            // The web's cards' corners (WebTheme's cardTheme).
            borderRadius: BorderRadius.circular(Radii.xl + 6),
            boxShadow: webShadow(p, lifted: lifted),
          ),
          child: card,
        ),
      ),
    );
  }
}

/// A page's [cards], for a ListView's children: one under another, [gap]
/// apart, on a phone; side by side in a wide window (WebCardGrid), filling
/// the page as the grounds do.
List<Widget> webCards(BuildContext context, List<Widget> cards, {double gap = 10, double minItemWidth = 340}) =>
    WebLayout.isWide(context)
        ? [WebCardGrid(minItemWidth: minItemWidth, equalHeights: false, children: cards), SizedBox(height: gap)]
        : [for (final card in cards) ...[card, SizedBox(height: gap)]];

/// ListView.separated for a page that is a list of cards: built as they
/// scroll into view on a phone; side by side in a wide window (WebCardGrid),
/// filling the page as the grounds do.
class WebCardListView extends StatelessWidget {
  final EdgeInsetsGeometry? padding;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double gap;
  final double minItemWidth;

  const WebCardListView({
    super.key,
    this.padding,
    required this.itemCount,
    required this.itemBuilder,
    this.gap = 8,
    this.minItemWidth = 340,
  });

  @override
  Widget build(BuildContext context) {
    if (WebLayout.isWide(context)) {
      return ListView(
        padding: padding,
        children: [
          WebCardGrid(
            minItemWidth: minItemWidth,
            equalHeights: false,
            children: [for (var i = 0; i < itemCount; i++) itemBuilder(context, i)],
          ),
        ],
      );
    }
    return ListView.separated(
      padding: padding,
      itemCount: itemCount,
      separatorBuilder: (_, __) => SizedBox(height: gap),
      itemBuilder: itemBuilder,
    );
  }
}
