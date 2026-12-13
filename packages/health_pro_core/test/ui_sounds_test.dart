import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final played = <UiSound>[];

  setUp(() {
    UiSounds.debugReset();
    LoadingSound.debugReset();
    played.clear();
    UiSounds.debugPlayed = played.add;
  });
  tearDown(() => UiSounds.debugPlayed = null);

  Widget app(Widget child) => MaterialApp(home: TapSounds(child: Scaffold(body: Center(child: child))));

  /// Taps [finder] with nothing heard before it.
  Future<void> tapFresh(WidgetTester tester, Finder finder) async {
    UiSounds.debugReset();
    await tester.tap(finder, warnIfMissed: false);
  }

  testWidgets('a button ticks, a row pops; text, a field and a turned-off button stay quiet', (tester) async {
    await tester.pumpWidget(app(Column(mainAxisSize: MainAxisSize.min, children: [
      FilledButton(onPressed: () {}, child: const Text('Save')),
      IconButton(onPressed: () {}, icon: const Icon(Icons.add)),
      ListTile(title: const Text('Row'), onTap: () {}),
      const FilledButton(onPressed: null, child: Text('Off')),
      const Text('Plain'),
      const SizedBox(width: 200, child: TextField()),
      SizedBox(width: 200, child: Slider(value: 0.5, onChanged: (_) {})),
    ])));
    for (final pressable in [find.text('Save'), find.byIcon(Icons.add), find.text('Row')]) {
      await tapFresh(tester, pressable);
    }
    expect(played, [UiSound.tap, UiSound.tap, UiSound.select]);
    played.clear();
    // A slider makes its own sound when let go (the volume's chime), or none.
    for (final quiet in [find.text('Off'), find.text('Plain'), find.byType(TextField), find.byType(Slider)]) {
      await tapFresh(tester, quiet);
    }
    expect(played, isEmpty);
  });

  testWidgets('a switch or tick box latches on and off; a tab, chip or radio pops', (tester) async {
    await tester.pumpWidget(app(DefaultTabController(
      length: 2,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Switch(key: const Key('off'), value: false, onChanged: (_) {}),
        Switch(key: const Key('on'), value: true, onChanged: (_) {}),
        Checkbox(value: false, onChanged: (_) {}),
        const TabBar(tabs: [Tab(text: 'One'), Tab(text: 'Two')]),
        ChoiceChip(label: const Text('Chip'), selected: false, onSelected: (_) {}),
        RadioGroup<int>(groupValue: 1, onChanged: (_) {}, child: const Radio<int>(value: 2)),
        // A setting read out with its switch: the row's words latch too.
        MergeSemantics(
          child: SizedBox(
            width: 300,
            child: InkWell(
              onTap: () {},
              child: Row(children: [const Text('Setting'), Switch(value: true, onChanged: (_) {})]),
            ),
          ),
        ),
        // A button in a list row is still a button.
        ListTile(title: const Text('Member'), onTap: () {}, trailing: IconButton(onPressed: () {}, icon: const Icon(Icons.edit))),
      ]),
    )));
    for (final target in [
      find.byKey(const Key('off')),
      find.byKey(const Key('on')),
      find.byType(Checkbox),
      find.text('Two'),
      find.text('Chip'),
      find.byType(Radio<int>),
      find.text('Setting'),
      find.byIcon(Icons.edit),
    ]) {
      await tapFresh(tester, target);
    }
    expect(played, [
      UiSound.toggleOn,
      UiSound.toggleOff,
      UiSound.toggleOn,
      UiSound.select,
      UiSound.select,
      UiSound.select,
      UiSound.toggleOff,
      UiSound.tap,
    ]);
  });

  testWidgets('a wait: a breath once loaders have shown a moment, a bubble when the last gives way', (tester) async {
    Widget page({required int loaders}) =>
        app(Column(mainAxisSize: MainAxisSize.min, children: [for (var i = 0; i < loaders; i++) const LoadingSound(child: SizedBox())]));
    await tester.pumpWidget(page(loaders: 2));
    await tester.pump(const Duration(milliseconds: 100));
    expect(played, isEmpty);
    await tester.pump(LoadingSound.moment);
    expect(played, [UiSound.loading]);
    await tester.pumpWidget(page(loaders: 1));
    expect(played, [UiSound.loading]);
    await tester.pumpWidget(page(loaders: 0));
    await tester.pump();
    expect(played, [UiSound.loading, UiSound.loaded]);
  });

  testWidgets('loading again as they asked: a swish, then the bubble; unasked, or just after a save: quiet',
      (tester) async {
    var next = Completer<int>();
    final number = FutureProvider<int>((ref) => next.future);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: app(Consumer(
          builder: (context, ref, _) => AsyncValueView<int>(value: ref.watch(number), data: (n) => Text('Got $n')))),
    ));
    next.complete(1);
    await tester.pumpAndSettle();
    expect(played, isEmpty, reason: 'a quick first load');

    Future<void> reload() async {
      next = Completer<int>();
      container.invalidate(number);
      // Riverpod tells the page a frame later.
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 300));
      next.complete(2);
      await tester.pumpAndSettle();
      expect(find.text('Got 2'), findsOneWidget);
    }

    await reload();
    expect(played, isEmpty, reason: 'nobody asked (realtime, a timer)');

    UiSounds.touched();
    await reload();
    expect(played, [UiSound.refresh, UiSound.loaded]);

    UiSounds.debugReset();
    played.clear();
    UiSounds.touched();
    UiSounds.play(UiSound.success);
    await reload();
    expect(played, [UiSound.success], reason: 'the save said it');
  });

  testWidgets('a touch anywhere or a key marks them as there', (tester) async {
    await tester.pumpWidget(app(const Text('Plain')));
    expect(UiSounds.touchedWithin(const Duration(seconds: 2)), isFalse);
    await tester.tap(find.text('Plain'));
    expect(UiSounds.touchedWithin(const Duration(seconds: 2)), isTrue);
    UiSounds.debugReset();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(UiSounds.touchedWithin(const Duration(seconds: 2)), isTrue);
  });

  testWidgets('a quick load stays silent', (tester) async {
    await tester.pumpWidget(app(const LoadingSound(child: SizedBox())));
    await tester.pump(LoadingSound.moment - const Duration(milliseconds: 20));
    await tester.pumpWidget(app(const Text('Data')));
    await tester.pump(const Duration(seconds: 1));
    expect(played, isEmpty);
  });

  testWidgets('a page that loads, then shows its data or fails', (tester) async {
    Widget view(AsyncValue<int> value) => app(AsyncValueView<int>(value: value, data: (n) => Text('Got $n')));
    await tester.pumpWidget(view(const AsyncLoading()));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpWidget(view(const AsyncData(1)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(played, [UiSound.loading, UiSound.loaded]);
    UiSounds.debugReset();
    played.clear();
    await tester.pumpWidget(view(const AsyncLoading()));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpWidget(view(AsyncError<int>('offline', StackTrace.empty)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(played, [UiSound.loading, UiSound.error]);
  });

  testWidgets('a drag, a long hold and a right click stay quiet', (tester) async {
    await tester.pumpWidget(app(FilledButton(onPressed: () {}, child: const Text('Save'))));
    final at = tester.getCenter(find.text('Save'));
    await tester.dragFrom(at, const Offset(0, 60));
    final hold = await tester.startGesture(at);
    await hold.up(timeStamp: const Duration(milliseconds: 900));
    final right = await tester.startGesture(at, kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await right.up();
    expect(played, isEmpty);
  });

  testWidgets('Sounds off: nothing plays', (tester) async {
    await tester.pumpWidget(app(FilledButton(onPressed: () {}, child: const Text('Save'))));
    UiSounds.on.value = false;
    await tester.tap(find.text('Save'));
    UiSounds.play(UiSound.success);
    expect(played, isEmpty);
  });

  testWidgets('the feedback bar chimes as it arrives: done, or a problem', (tester) async {
    await tester.pumpWidget(app(const Text('Page')));
    final messenger = ScaffoldMessenger.of(tester.element(find.text('Page')));
    messenger.showSnackBar(feedbackBar('Saved'));
    await tester.pump();
    expect(played, [UiSound.success]);
    messenger.hideCurrentSnackBar();
    await tester.pumpAndSettle();
    UiSounds.debugReset();
    messenger.showSnackBar(feedbackBar('No connection', problem: true));
    await tester.pump();
    expect(played, [UiSound.success, UiSound.error]);
  });

  test('the volume is read with the switch, kept between quiet and full', () async {
    SharedPreferences.setMockInitialValues({'ui_sounds': true, 'ui_sounds_volume': 0.4});
    await UiSounds.load();
    expect(UiSounds.volume.value, 0.4);
    SharedPreferences.setMockInitialValues({'ui_sounds_volume': 0.0});
    await UiSounds.load();
    expect(UiSounds.volume.value, UiSounds.quietest);
    await UiSounds.setVolume(3);
    expect(UiSounds.volume.value, 1);
    expect((await SharedPreferences.getInstance()).getDouble('ui_sounds_volume'), 1);
    expect(played, [UiSound.success]);
  });

  test('the same sound asked twice at once plays once', () {
    UiSounds.play(UiSound.notify);
    UiSounds.play(UiSound.notify);
    UiSounds.play(UiSound.tap);
    expect(played, [UiSound.notify, UiSound.tap]);
  });

  test('every sound is a WAV file the package lists', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('- assets/sounds/'));
    for (final sound in UiSound.values) {
      expect(sound.asset, 'packages/health_pro_core/assets/sounds/${sound.file}.wav');
      final bytes = File('assets/sounds/${sound.file}.wav').readAsBytesSync();
      expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF', reason: sound.name);
      expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE', reason: sound.name);
      expect(bytes.length, greaterThan(1000), reason: sound.name);
    }
  });
}
