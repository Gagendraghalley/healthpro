import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/brand.dart';
import 'motion.dart';

/// A page's own buttons (Add, Export, Refresh...), at the top of its content
/// under the top bar. The bar keeps only the title, search and the app's own
/// buttons, so it never gets crowded: pages don't pass `actions` to
/// [AppPage].
///
/// [text] (a line about the page) on the left and the buttons on the right,
/// or above them where they'd leave it too little room (the side menu open);
/// on a phone the text above and the buttons sharing the width, unless
/// [stretch] is false (controls that keep their own size, like a range
/// picker), when they wrap.
class PageActions extends StatelessWidget {
  final String? text;
  final List<Widget> children;
  final bool stretch;

  /// Space under the row, before the page's content.
  final double bottom;

  const PageActions({super.key, this.text, required this.children, this.stretch = true, this.bottom = 16});

  /// The size page buttons use: as tall as the bar's own (40).
  static const buttonSize = Size(0, 40);

  @override
  Widget build(BuildContext context) {
    final note = text == null ? null : Text(text!, style: TextStyle(color: context.brand.muted));
    final row = Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: LayoutBuilder(builder: (context, constraints) {
        if (constraints.maxWidth < 560) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (note != null) ...[note, const SizedBox(height: 10)],
              if (stretch)
                Row(
                  children: [
                    for (final (i, c) in children.indexed) ...[if (i > 0) const SizedBox(width: 10), Expanded(child: c)],
                  ],
                )
              else
                Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: children),
            ],
          );
        }
        // Onto a second line rather than off the edge.
        final buttons = Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: note == null ? WrapAlignment.end : WrapAlignment.start,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: children);
        if (note == null) return Align(alignment: Alignment.centerRight, heightFactor: 1, child: buttons);
        return _NoteAndButtons(note: note, buttons: buttons);
      }),
    );
    // The first step of a page building itself up.
    return StepIn(offset: 12, child: row);
  }
}

enum _Part { note, buttons }

/// The note beside the buttons, or above them when they leave it less than
/// [_RenderNoteAndButtons.minNote] to be read in.
class _NoteAndButtons extends SlottedMultiChildRenderObjectWidget<_Part, RenderBox> {
  final Widget note;
  final Widget buttons;

  const _NoteAndButtons({required this.note, required this.buttons});

  @override
  Iterable<_Part> get slots => _Part.values;

  @override
  Widget childForSlot(_Part slot) => slot == _Part.note ? note : buttons;

  @override
  _RenderNoteAndButtons createRenderObject(BuildContext context) => _RenderNoteAndButtons();
}

class _RenderNoteAndButtons extends RenderBox with SlottedContainerRenderObjectMixin<_Part, RenderBox> {
  static const minNote = 240.0;
  static const gap = 10.0;

  @override
  void performLayout() {
    final note = childForSlot(_Part.note)!;
    final buttons = childForSlot(_Part.buttons)!;
    final width = constraints.maxWidth;
    buttons.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
    final left = buttons.size.isEmpty ? width : width - buttons.size.width - gap;
    final beside = left >= minNote || left >= note.getMaxIntrinsicWidth(double.infinity);
    note.layout(BoxConstraints(maxWidth: beside ? left : width), parentUsesSize: true);
    final height = beside ? math.max(note.size.height, buttons.size.height) : note.size.height + gap + buttons.size.height;
    size = constraints.constrain(Size(width, height));
    _place(note, Offset(0, beside ? (height - note.size.height) / 2 : 0));
    _place(buttons, beside ? Offset(width - buttons.size.width, (height - buttons.size.height) / 2) : Offset(0, height - buttons.size.height));
  }

  void _place(RenderBox child, Offset at) => (child.parentData! as BoxParentData).offset = at;

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final child in children) {
      context.paintChild(child, offset + (child.parentData! as BoxParentData).offset);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final child in children) {
      final hit = result.addWithPaintOffset(
          offset: (child.parentData! as BoxParentData).offset, position: position, hitTest: (result, at) => child.hitTest(result, position: at));
      if (hit) return true;
    }
    return false;
  }
}
