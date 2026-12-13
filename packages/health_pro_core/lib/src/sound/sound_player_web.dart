import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/services.dart';

import 'ui_sounds.dart';

extension type _AudioContext._(JSObject _) implements JSObject {
  external String get state;
  external JSObject get destination;
  external JSPromise<JSAny?> resume();
  external JSPromise<JSObject> decodeAudioData(JSArrayBuffer data);
  external JSObject createBuffer(int channels, int length, num sampleRate);
  external _BufferSource createBufferSource();
  external _Gain createGain();
}

extension type _Gain._(JSObject _) implements JSObject {
  external _AudioParam get gain;
  external JSObject connect(JSObject destination);
}

extension type _AudioParam._(JSObject _) implements JSObject {
  external set value(double value);
}

extension type _BufferSource._(JSObject _) implements JSObject {
  external set buffer(JSObject value);
  external JSObject connect(JSObject destination);
  external void start();
}

@JS('addEventListener')
external void _listen(String type, JSFunction listener, JSBoolean capture);

/// UiSounds on the website: Web Audio, which plays at once and lets sounds
/// overlap. Browsers let a page make sound only after the person has touched
/// it, so the sounds start on their first tap or key (and wake again after
/// the phone has paused them).
class SoundPlayer {
  SoundPlayer() {
    final wake = _wake.toJS;
    for (final type in const ['pointerdown', 'pointerup', 'touchend', 'keydown']) {
      _listen(type, wake, true.toJS);
    }
  }

  _AudioContext? _context;

  /// Every sound goes through this, at their volume.
  _Gain? _volume;
  final _bytes = <UiSound, Future<ByteData?>>{};
  final _buffers = <UiSound, Future<JSObject?>>{};

  /// Fetches the files a moment after the app opens, out of its way.
  void warmUp() {
    if (_bytes.isEmpty) Timer(const Duration(seconds: 2), _fetch);
  }

  void _fetch() {
    for (final sound in UiSound.values) {
      _bytes[sound] ??= rootBundle.load(sound.asset).then<ByteData?>((b) => b, onError: (Object _) => null);
    }
  }

  /// Every touch and key: the first makes the audio (inside their gesture, as
  /// browsers ask); later ones wake it if the browser paused it.
  void _wake(JSAny? _) {
    var context = _context;
    if (context == null) {
      final make = globalContext.getProperty<JSFunction?>('AudioContext'.toJS) ??
          globalContext.getProperty<JSFunction?>('webkitAudioContext'.toJS);
      if (make == null) return;
      // An iPhone: like a phone's own UI sounds, quiet on silent and mixed with their music.
      final navigator = globalContext.getProperty<JSObject?>('navigator'.toJS);
      navigator?.getProperty<JSObject?>('audioSession'.toJS)?.setProperty('type'.toJS, 'ambient'.toJS);
      context = _context = make.callAsConstructor<_AudioContext>();
      _volume = context.createGain()..connect(context.destination);
      _fetch();
      for (final sound in UiSound.values) {
        _buffers[sound] = _decode(context, sound);
      }
    }
    if (context.state != 'running') {
      context.resume().toDart.ignore();
      // Older iPhones also want something played inside the gesture: a silent sample.
      final silence = context.createBufferSource()..buffer = context.createBuffer(1, 1, 22050);
      silence.connect(context.destination);
      silence.start();
    }
  }

  Future<JSObject?> _decode(_AudioContext context, UiSound sound) async {
    try {
      final data = await _bytes[sound];
      if (data == null) return null;
      // A copy: decoding takes the bytes it's given.
      final bytes = Uint8List.fromList(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      return await context.decodeAudioData(bytes.buffer.toJS).toDart;
    } catch (_) {
      return null;
    }
  }

  /// [volume]: 0 to 1, of the sound as made.
  Future<void> play(UiSound sound, double volume) async {
    final context = _context;
    final out = _volume;
    if (context == null || out == null) return;
    final asked = DateTime.now();
    final buffer = await _buffers[sound];
    if (buffer == null) return;
    if (context.state != 'running') await context.resume().toDart;
    // Late (still loading, or the browser held it back): a sound after the
    // moment is worse than none.
    if (DateTime.now().difference(asked) > const Duration(milliseconds: 400)) return;
    out.gain.value = volume;
    final source = context.createBufferSource()..buffer = buffer;
    source.connect(out);
    source.start();
  }
}
