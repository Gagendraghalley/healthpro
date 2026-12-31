import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';

void main() {
  Future<TestGesture> show(WidgetTester tester, {bool still = false}) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: still), child: child!),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 260,
            child: PosStat(icon: Icons.history_rounded, value: 'Nu. 0', label: 'Cash in', note: '20 lines', onTap: () {}),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    return mouse;
  }

  double opacity(WidgetTester tester, String text) => tester
      .widget<FadeTransition>(find.descendant(of: find.byType(HoverReplay), matching: find.ancestor(of: find.text(text), matching: find.byType(FadeTransition))).first)
      .opacity
      .value;

  testWidgets("a figure card's lines come in one after another under the mouse, each time", (tester) async {
    final mouse = await show(tester);
    for (var visit = 0; visit < 2; visit++) {
      expect(opacity(tester, 'Nu. 0'), 1);
      await mouse.moveTo(tester.getCenter(find.byType(PosStat)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(opacity(tester, 'Nu. 0'), inExclusiveRange(0, 1));
      expect(opacity(tester, '20 lines'), lessThan(opacity(tester, 'Nu. 0')));
      await tester.pumpAndSettle();
      expect(opacity(tester, '20 lines'), 1);
      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('stands still with reduced motion', (tester) async {
    final mouse = await show(tester, still: true);
    await mouse.moveTo(tester.getCenter(find.byType(PosStat)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(opacity(tester, '20 lines'), 1);
  });
}
