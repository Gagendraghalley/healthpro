import 'dart:math';

import 'package:flutter/material.dart';

/// Cards side by side in a wide window, as many columns as fit cards of at
/// least [minItemWidth]; every card in a row as tall as the tallest, so
/// the rows line up. For the lists the phone shows one under another.
class WebCardGrid extends StatelessWidget {
  final List<Widget> children;
  final double minItemWidth;
  final double spacing;

  /// At most this many columns, however wide the window.
  final int maxColumns;

  const WebCardGrid({
    super.key,
    required this.children,
    this.minItemWidth = 340,
    this.spacing = 16,
    this.maxColumns = 4,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final fit = ((constraints.maxWidth + spacing) / (minItemWidth + spacing)).floor();
        final columns = max(1, min(fit, maxColumns));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i += columns)
              Padding(
                padding: EdgeInsets.only(bottom: i + columns < children.length ? spacing : 0),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var j = i; j < i + columns; j++) ...[
                        if (j > i) SizedBox(width: spacing),
                        Expanded(child: j < children.length ? children[j] : const SizedBox.shrink()),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
