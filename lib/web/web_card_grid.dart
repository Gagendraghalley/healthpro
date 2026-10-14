import 'dart:math';

import 'package:flutter/material.dart';

import 'web_layout.dart';

/// Cards side by side in a wide window, as many columns as fit cards of at
/// least [minItemWidth]; every card in a row as tall as the tallest, so
/// the rows line up ([equalHeights]; off for list tiles, whose measured
/// height can fall short of what they draw). For the lists the phone shows
/// one under another.
class WebCardGrid extends StatelessWidget {
  final List<Widget> children;
  final double minItemWidth;
  final double spacing;

  /// At most this many columns, however wide the window.
  final int maxColumns;

  final bool equalHeights;

  const WebCardGrid({
    super.key,
    required this.children,
    this.minItemWidth = 340,
    this.spacing = 16,
    this.maxColumns = 4,
    this.equalHeights = true,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final fit = ((constraints.maxWidth + spacing) / (minItemWidth + spacing)).floor();
        final columns = max(1, min(fit, maxColumns));
        Widget row(int i) => Row(
              crossAxisAlignment: equalHeights ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
              children: [
                for (var j = i; j < i + columns; j++) ...[
                  if (j > i) SizedBox(width: spacing),
                  Expanded(child: j < children.length ? children[j] : const SizedBox.shrink()),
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
