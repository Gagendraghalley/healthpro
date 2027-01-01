import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';

/// A button pressed by its key ([ButtonShortcut]), and a page's search gone to
/// by / ([FindShortcut], and any [PosFinder]).
void main() {
  Future<void> show(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: Scaffold(body: child)));
    await tester.pumpAndSettle();
  }

  testWidgets('its key does what the button does, and nothing while it is off', (tester) async {
    var pressed = 0;
    Widget button(VoidCallback? onPressed) =>
        ButtonShortcut('Q', label: 'QR code', child: FilledButton.icon(onPressed: onPressed, icon: const Icon(Icons.qr_code), label: const ShortcutLabel('QR code', 'Q')));
    await show(tester, button(() => pressed++));
    expect(find.byWidgetPredicate((w) => w is Keycaps && w.keys == 'Q'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ, character: 'q');
    expect(pressed, 1);
    await show(tester, button(null));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ, character: 'q');
    expect(pressed, 1);
  });

  testWidgets('Del, and a floating button', (tester) async {
    final done = <String>[];
    await show(
      tester,
      Column(children: [
        ButtonShortcut.remove(label: 'Delete', child: TextButton(onPressed: () => done.add('delete'), child: const Text('Delete'))),
        ButtonShortcut('N', label: 'New', child: FloatingActionButton.extended(onPressed: () => done.add('new'), label: const Text('New'))),
      ]),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN, character: 'n');
    expect(done, ['delete', 'new']);
  });

  testWidgets('/ goes to the search of any list, where the keys are typed', (tester) async {
    final search = TextEditingController();
    addTearDown(search.dispose);
    var added = 0;
    await show(
      tester,
      Column(children: [
        ButtonShortcut('N', label: 'New', child: TextButton(onPressed: () => added++, child: const Text('New'))),
        PosFinder(search: search, hint: 'Name', onSearch: () {}, tabs: const []),
      ]),
    );
    expect(find.byWidgetPredicate((w) => w is Keycaps && w.keys == '/'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '/');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN, character: 'n');
    expect(added, 0);
  });
}
