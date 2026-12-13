import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';

/// How far [key]'s block has stepped in: its opacity, 0 to 1.
double shown(WidgetTester tester, Key key) =>
    tester.widget<Opacity>(find.descendant(of: find.byKey(key), matching: find.byType(Opacity)).first).opacity;

Widget page(Widget child) => MaterialApp(home: Scaffold(body: child));

const top = Key('top');
const low = Key('low');

Widget block(Key key) => StepIn(key: key, child: const SizedBox(height: 200, child: Text('block')));

void main() {
  testWidgets('outside a page (no PageReveal) a block shows at once', (tester) async {
    await tester.pumpWidget(page(block(top)));
    expect(shown(tester, top), 1);
  });

  testWidgets('as a page opens its blocks step in, the lower one later, then rest fully shown', (tester) async {
    await tester.pumpWidget(page(PageReveal(child: Column(children: [block(top), block(low)]))));
    expect(shown(tester, top), 0);
    expect(shown(tester, low), 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(shown(tester, top), greaterThan(shown(tester, low)));
    await tester.pumpAndSettle();
    expect(shown(tester, top), 1);
    expect(shown(tester, low), 1);
  });

  testWidgets('inside something arriving on its own (FadeSlideIn) a block does not step in again', (tester) async {
    await tester.pumpWidget(page(PageReveal(child: FadeSlideIn(child: block(top)))));
    expect(shown(tester, top), 1);
    await tester.pumpAndSettle();
  });

  testWidgets('once the page is up, a new block shows at once; when its data arrives it steps in again',
      (tester) async {
    final more = ValueNotifier<int>(0);
    await tester.pumpWidget(page(PageReveal(
      child: ValueListenableBuilder<int>(
        valueListenable: more,
        builder: (context, n, _) => Column(children: [
          block(top),
          if (n == 1) block(low),
          if (n == 2) RevealRestart(child: block(low)),
        ]),
      ),
    )));
    await tester.pumpAndSettle();
    await tester.pump(Motion.reveal);

    more.value = 1;
    await tester.pump();
    expect(shown(tester, low), 1);

    more.value = 0;
    await tester.pump();
    more.value = 2;
    await tester.pump();
    expect(shown(tester, low), 0);
    await tester.pumpAndSettle();
    expect(shown(tester, low), 1);
  });

  testWidgets('the whole page shows from the top down as it opens, then paints as usual', (tester) async {
    await tester.pumpWidget(page(PageReveal(child: Column(children: [block(top), const Text('custom')]))));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.layers.whereType<ShaderMaskLayer>(), isNotEmpty);
    await tester.pumpAndSettle();
    expect(tester.layers.whereType<ShaderMaskLayer>(), isEmpty);
  });

  testWidgets('picking another tab (ViewTabs) makes what it shows step in', (tester) async {
    var tab = 0;
    await tester.pumpWidget(page(PageReveal(
      child: StatefulBuilder(
        builder: (context, setState) => Column(children: [
          ViewTabs<int>(
            tabs: const [ViewTab(value: 0, label: 'One', icon: Icons.list), ViewTab(value: 1, label: 'Two', icon: Icons.grid_view)],
            selected: tab,
            onChanged: (v) => setState(() => tab = v),
          ),
          if (tab == 1) block(low),
        ]),
      ),
    )));
    await tester.pumpAndSettle();
    await tester.pump(Motion.reveal);

    await tester.tap(find.text('Two'));
    await tester.pump();
    expect(shown(tester, low), 0);
    await tester.pumpAndSettle();
    expect(shown(tester, low), 1);
  });

  testWidgets('with less motion nothing steps in', (tester) async {
    await tester.pumpWidget(page(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: PageReveal(child: block(top)),
    )));
    expect(shown(tester, top), 1);
    expect(tester.layers.whereType<ShaderMaskLayer>(), isEmpty);
  });
}
