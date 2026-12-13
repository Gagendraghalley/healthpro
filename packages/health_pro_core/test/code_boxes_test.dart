import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:health_pro_core/src/auth/auth_layout.dart';
import 'package:health_pro_core/src/auth/code_check.dart';
import 'package:health_pro_core/src/auth/code_dial.dart';

void main() {
  Future<TextEditingController> pump(WidgetTester tester,
      {bool hidden = false, bool showPaste = false, ValueChanged<String>? onCompleted}) async {
    final controller = TextEditingController();
    final form = GlobalKey<FormState>();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Form(
          key: form,
          child: Column(
            children: [
              CodeBoxes(
                controller: controller,
                hidden: hidden,
                showPaste: showPaste,
                validator: Validators.signInCode,
                onCompleted: onCompleted,
              ),
              TextButton(onPressed: () => form.currentState!.validate(), child: const Text('Go')),
            ],
          ),
        ),
      ),
    ));
    return controller;
  }

  testWidgets('six boxes take a digit each, and no more than six', (tester) async {
    String? done;
    final controller = await pump(tester, onCompleted: (v) => done = v);
    expect(find.byType(AnimatedContainer), findsNWidgets(6));

    await tester.tap(find.byType(CodeBoxes));
    await tester.enterText(find.byType(TextField), '04');
    await tester.pump();
    expect(find.text('0'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(done, isNull);

    await tester.enterText(find.byType(TextField), '0412967');
    await tester.pump();
    expect(controller.text, '041296');
    expect(done, '041296');
  });

  testWidgets('hidden shows dots, and a short code is refused', (tester) async {
    await pump(tester, hidden: true);
    await tester.enterText(find.byType(TextField), '12');
    await tester.pump();
    expect(find.text('•'), findsNWidgets(2));
    expect(find.text('1'), findsNothing);

    await tester.tap(find.text('Go'));
    await tester.pump();
    expect(find.text('Enter your 6-digit code'), findsOneWidget);
  });

  test('finds the code in what was copied', () {
    expect(CodeBoxes.codeIn('895955', 6), '895955');
    expect(CodeBoxes.codeIn('8 9 5 9 5 5', 6), '895955');
    expect(CodeBoxes.codeIn('895-955', 6), '895955');
    expect(CodeBoxes.codeIn('895955 is your Health Pro code. It works for 1 hour.', 6), '895955');
    expect(CodeBoxes.codeIn('no digits', 6), '');
  });

  testWidgets('a pasted code takes the place of what was typed', (tester) async {
    String? done;
    final controller = await pump(tester, onCompleted: (v) => done = v);
    await tester.tap(find.byType(CodeBoxes));
    await tester.enterText(find.byType(TextField), '12');
    await tester.pump();

    // Pasted after the typed digits, with a space in it.
    const pasted = '12895 955';
    tester.testTextInput.updateEditingValue(
        const TextEditingValue(text: pasted, selection: TextSelection.collapsed(offset: pasted.length)));
    await tester.pump();
    expect(controller.text, '895955');
    expect(done, '895955');

    // All six filled, then another code pasted: the new one wins.
    const again = '895955Your code is 401273';
    tester.testTextInput.updateEditingValue(
        const TextEditingValue(text: again, selection: TextSelection.collapsed(offset: again.length)));
    await tester.pump();
    expect(controller.text, '401273');
    expect(done, '401273');
  });

  testWidgets('Paste code fills the boxes from the clipboard', (tester) async {
    var copied = '8 9 5 9 5 5';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      return call.method == 'Clipboard.getData' ? <String, dynamic>{'text': copied} : null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    String? done;
    final controller = await pump(tester, showPaste: true, onCompleted: (v) => done = v);

    await tester.tap(find.text('Paste code'));
    await tester.pump();
    expect(controller.text, '895955');
    expect(done, '895955');

    copied = 'nothing here';
    await tester.tap(find.text('Paste code'));
    await tester.pump();
    expect(controller.text, '895955');
    expect(find.textContaining('No code copied yet'), findsOneWidget);
  });

  group('on a card, the code checked over the page', () {
    Future<GlobalKey<CodeBoxesState>> pumpCard(WidgetTester tester) async {
      final key = GlobalKey<CodeBoxesState>();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 420,
              child: CodeBoxes(
                key: key,
                card: true,
                controller: TextEditingController(text: '412967'),
                label: 'Enter your code',
                hint: 'A 6-digit code has been sent to your email.',
                footer: const Text('Send a new code'),
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      return key;
    }

    testWidgets('a dial over the boxes: the last digit in its middle', (tester) async {
      await pumpCard(tester);
      expect(find.byType(CodeDial), findsOneWidget);
      expect(find.text('9'), findsOneWidget, reason: 'in its box');
      expect(find.text('7'), findsNWidgets(2), reason: 'in its box and in the middle of the dial');
    });

    testWidgets('nothing typed: a faint 0 in the middle of the dial', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: CodeBoxes(card: true, controller: TextEditingController())),
      ));
      await tester.pumpAndSettle();
      expect(find.text('0'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline_rounded), findsNothing);
    });

    testWidgets('let in: Verifying, then Login successful with its badge, then gone', (tester) async {
      UiSounds.debugReset();
      final played = <UiSound>[];
      UiSounds.debugPlayed = played.add;
      addTearDown(() => UiSounds.debugPlayed = null);
      final key = await pumpCard(tester);
      expect(find.text('Enter your code'), findsOneWidget);
      expect(find.text('Send a new code'), findsOneWidget);

      final answer = Completer<void>();
      var done = false;
      key.currentState!
          .check(() => answer.future, title: 'Login successful', message: 'Welcome back. Taking you in…')
          .then((_) => done = true);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Verifying…'), findsOneWidget);
      // The digits lifted out of the boxes, over them.
      expect(find.text('9'), findsNWidgets(2));

      answer.complete();
      await tester.pump();
      expect(done, isTrue);
      // The ring counting to 100, then the tick and its badge.
      for (var i = 0; i < 22; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Login successful'), findsOneWidget);
      expect(find.text('VERIFIED'), findsOneWidget);
      expect(played, contains(UiSound.success));

      await tester.pumpAndSettle();
      expect(find.text('Login successful'), findsNothing);
      expect(find.text('Verifying…'), findsNothing);
    });

    testWidgets('refused: the digits fly back, the page clears and the error goes on', (tester) async {
      final key = await pumpCard(tester);
      Object? error;
      final checked = key.currentState!
          .check(() async {
            await Future<void>.delayed(const Duration(milliseconds: 300));
            throw Exception('Wrong code');
          }, title: 'Login successful', message: '')
          .catchError((Object e) => error = e);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Verifying…'), findsOneWidget);

      await tester.pumpAndSettle();
      await checked;
      expect(error, isA<Exception>());
      expect(find.text('Verifying…'), findsNothing);
      expect(find.text('Login successful'), findsNothing);
      expect(find.text('9'), findsOneWidget);
    });

    testWidgets('with no card (back from Google): Signing you in…, then Login successful, then gone', (tester) async {
      await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const Scaffold(body: Text('Home'))));
      final overlay = tester.state<NavigatorState>(find.byType(Navigator)).overlay!;
      CodeCheck.showAlone(overlay, title: 'Signing you in…', message: 'Checking your Google account securely.')
          .letIn(title: 'Login successful', message: 'Welcome back. Taking you in…');
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Signing you in…'), findsOneWidget);
      expect(find.text('SECURE SIGN-IN'), findsOneWidget);
      for (var i = 0; i < 22; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Login successful'), findsOneWidget);
      expect(find.text('VERIFIED'), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.text('Login successful'), findsNothing);
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('with less motion, just the check', (tester) async {
      final key = GlobalKey<CodeBoxesState>();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(body: CodeBoxes(key: key, card: true, controller: TextEditingController(text: '412967'))),
        ),
      ));
      var ran = false;
      await key.currentState!.check(() async => ran = true, title: 'Login successful', message: '');
      await tester.pump();
      expect(ran, isTrue);
      expect(find.text('Verifying…'), findsNothing);
    });
  });
}
