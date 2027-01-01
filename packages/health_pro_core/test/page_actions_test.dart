import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';

/// A page's buttons beside its line of text: the text goes over
/// them where they'd squeeze it, and they wrap rather than run off the edge.
void main() {
  const note = "Each month's pay, worked out from the attendance register.";

  Future<void> show(WidgetTester tester, double width, {String? text = note, int buttons = 3, ValueChanged<int>? onTap}) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: PageActions(text: text, children: [
              for (var i = 0; i < buttons; i++) SizedBox(key: ValueKey(i), width: 150, height: 40, child: TextButton(onPressed: () => onTap?.call(i), child: Text('$i'))),
            ]),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '$width');
  }

  Rect button(WidgetTester tester, int i) => tester.getRect(find.byKey(ValueKey(i)));

  testWidgets('beside the text with room for it, under it without', (tester) async {
    await show(tester, 780);
    expect(button(tester, 2).right, 780);
    expect(tester.getRect(find.text(note)).center.dy, button(tester, 0).center.dy);

    var tapped = -1;
    await show(tester, 604, onTap: (i) => tapped = i);
    expect(tester.getRect(find.text(note)).bottom, lessThan(button(tester, 0).top));
    expect(tester.getRect(find.text(note)).width, greaterThan(400));
    expect(button(tester, 0).left, 0);
    await tester.tap(find.byKey(const ValueKey(1)));
    expect(tapped, 1);
  });

  testWidgets('too many for one line wrap, with the text or without', (tester) async {
    for (final text in [note, null]) {
      await show(tester, 604, text: text, buttons: 5);
      expect(button(tester, 4).top, greaterThan(button(tester, 0).bottom), reason: '$text');
      expect(button(tester, 4).right, lessThanOrEqualTo(604));
    }
  });
}
