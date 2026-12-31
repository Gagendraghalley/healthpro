import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'dashboard_kit.dart';

/// A table's column names ([header]) over its rows ([child]): while the page
/// scrolls, the names stay at the top of what is seen, under the page's bar,
/// until the table's end.
class PinnedHeader extends StatelessWidget {
  final Widget header;
  final Widget child;

  const PinnedHeader({super.key, required this.header, required this.child});

  @override
  Widget build(BuildContext context) {
    // The page's scroll, though the table may sit in one that goes sideways.
    final scroll = Scrollable.maybeOf(context, axis: Axis.vertical);
    return _Pinned(
      scroll: scroll,
      page: Scaffold.maybeOf(context),
      position: scroll?.position,
      barHeight: MediaQuery.paddingOf(context).top,
      children: [
        child,
        // Solid: the rows pass under it.
        Material(color: ConsoleInk.of(context).card, child: header),
      ],
    );
  }
}

class _Pinned extends MultiChildRenderObjectWidget {
  final ScrollableState? scroll;
  final ScaffoldState? page;
  final ScrollPosition? position;
  final double barHeight;

  const _Pinned({required this.scroll, required this.page, required this.position, required this.barHeight, required super.children});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderPinned(scroll, page, position, barHeight);

  @override
  void updateRenderObject(BuildContext context, _RenderPinned renderObject) => renderObject.update(scroll, page, position, barHeight);
}

class _PinnedData extends ContainerBoxParentData<RenderBox> {}

/// The rows (first) laid out under the header (last), which is painted, and
/// takes taps, as far down as the scroll has gone.
class _RenderPinned extends RenderBox with ContainerRenderObjectMixin<RenderBox, _PinnedData>, RenderBoxContainerDefaultsMixin<RenderBox, _PinnedData> {
  ScrollableState? _scroll;
  ScaffoldState? _page;
  ScrollPosition? _position;
  double _barHeight;

  _RenderPinned(this._scroll, this._page, this._position, this._barHeight);

  RenderBox get _rows => firstChild!;
  RenderBox get _header => lastChild!;

  void update(ScrollableState? scroll, ScaffoldState? page, ScrollPosition? position, double barHeight) {
    _scroll = scroll;
    _page = page;
    if (position != _position) {
      if (attached) _position?.removeListener(_scrolled);
      _position = position;
      if (attached) _position?.addListener(_scrolled);
    }
    _barHeight = barHeight;
    _scrolled();
  }

  void _scrolled() {
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _position?.addListener(_scrolled);
  }

  @override
  void detach() {
    _position?.removeListener(_scrolled);
    super.detach();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _PinnedData) child.parentData = _PinnedData();
  }

  @override
  double computeMinIntrinsicWidth(double height) => math.max(_header.getMinIntrinsicWidth(height), _rows.getMinIntrinsicWidth(height));

  @override
  double computeMaxIntrinsicWidth(double height) => math.max(_header.getMaxIntrinsicWidth(height), _rows.getMaxIntrinsicWidth(height));

  @override
  double computeMinIntrinsicHeight(double width) => _header.getMinIntrinsicHeight(width) + _rows.getMinIntrinsicHeight(width);

  @override
  double computeMaxIntrinsicHeight(double width) => _header.getMaxIntrinsicHeight(width) + _rows.getMaxIntrinsicHeight(width);

  /// As wide as there is room for; in a sideways scroll, as wide as they are.
  BoxConstraints _childConstraints(BoxConstraints c) => c.hasBoundedWidth ? BoxConstraints.tightFor(width: c.maxWidth) : const BoxConstraints();

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final c = _childConstraints(constraints);
    final header = _header.getDryLayout(c), rows = _rows.getDryLayout(c);
    return constraints.constrain(Size(math.max(header.width, rows.width), header.height + rows.height));
  }

  @override
  void performLayout() {
    final c = _childConstraints(constraints);
    _header.layout(c, parentUsesSize: true);
    _rows.layout(c, parentUsesSize: true);
    (_rows.parentData! as _PinnedData).offset = Offset(0, _header.size.height);
    size = constraints.constrain(Size(math.max(_header.size.width, _rows.size.width), _header.size.height + _rows.size.height));
  }

  /// How far down the header is now.
  double get _down {
    final view = _scroll?.context.findRenderObject();
    if (view is! RenderBox || !view.attached || !view.hasSize) return 0;
    final top = localToGlobal(Offset.zero, ancestor: view).dy;
    // The bar covers the top of a page's own scroll, not of one that starts under it. Its height counts from the
    // page's top, which the menu's frame keeps a little below the window's.
    final page = _page?.context.findRenderObject();
    final covered = math.max(0.0, _barHeight - view.localToGlobal(Offset.zero, ancestor: page).dy);
    return (covered - top).clamp(0.0, math.max(0.0, size.height - _header.size.height));
  }

  void _place() => (_header.parentData! as _PinnedData).offset = Offset(0, _down);

  @override
  void paint(PaintingContext context, Offset offset) {
    _place();
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    _place();
    return defaultHitTestChildren(result, position: position);
  }
}
