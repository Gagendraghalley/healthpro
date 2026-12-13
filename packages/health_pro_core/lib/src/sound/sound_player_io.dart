import 'dart:io';

import 'package:audioplayers/audioplayers.dart';

import 'ui_sounds.dart';

/// UiSounds on Android and iOS: a few ready players for each sound.
class SoundPlayer {
  /// Flutter's tests have no players: they stay quiet.
  static final bool _testing = Platform.environment.containsKey('FLUTTER_TEST');

  /// Short UI sounds: mixed with their music, never taking it over; quiet when
  /// the phone is on silent (iOS ambient; Android's sonification).
  static final _context = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.assistanceSonification,
      audioFocus: AndroidAudioFocus.none,
    ),
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
  );

  /// Assets by their whole key ('packages/health_pro_core/assets/...').
  final _cache = AudioCache(prefix: '');
  final _pools = <UiSound, Future<AudioPool>>{};
  Future<void>? _ready;

  Future<void> _setUp() => _ready ??= AudioPlayer.global.setAudioContext(_context);

  /// A sound's players; one that couldn't be readied is tried again next time.
  Future<AudioPool> _pool(UiSound sound) {
    final known = _pools[sound];
    if (known != null) return known;
    final made = () async {
      await _setUp();
      return AudioPool.create(
        source: AssetSource(sound.asset),
        audioCache: _cache,
        audioContext: _context,
        maxPlayers: sound == UiSound.tap ? 4 : 2,
      );
    }();
    made.then((_) {}, onError: (Object _) {
      _pools.remove(sound);
      _ready = null;
    });
    return _pools[sound] = made;
  }

  /// Readies every sound, so the first plays at once.
  void warmUp() {
    if (_testing) return;
    for (final sound in UiSound.values) {
      _pool(sound).ignore();
    }
  }

  /// [volume]: 0 to 1, of the sound as made.
  Future<void> play(UiSound sound, double volume) async {
    if (_testing) return;
    await (await _pool(sound)).start(volume: volume);
  }
}
