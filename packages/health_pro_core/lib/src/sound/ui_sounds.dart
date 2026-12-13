import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sound_player_io.dart' if (dart.library.js_interop) 'sound_player_web.dart';

/// Health Pro's own sounds (assets/sounds/, made by tool/ui_sounds.dart).
enum UiSound {
  /// A button (or anything else pressable) pressed: a soft wooden tick.
  /// TapSounds plays it and the next four.
  tap('tap', Duration(milliseconds: 35)),

  /// A switch or tick box turned on: a latch stepping up.
  toggleOn('toggle_on', Duration(milliseconds: 35)),

  /// ...turned off: the latch stepping down.
  toggleOff('toggle_off', Duration(milliseconds: 35)),

  /// A tab, menu row, list row, chip or radio picked: a soft round pop.
  select('select', Duration(milliseconds: 35)),

  /// A page's data loading, a moment in (opening it, or the app starting): a
  /// soft rising breath (LoadingSound).
  loading('loading', Duration(milliseconds: 1200)),

  /// Data already on the page loading again, as they asked (pull to refresh,
  /// Try again): a soft swish (LoadingSound).
  refresh('refresh', Duration(milliseconds: 1200)),

  /// The data in the loader's place: a soft bubble and a small bell (LoadingSound).
  loaded('loaded', Duration(milliseconds: 1200)),

  /// Saved, done: two marimba notes rising (feedbackBar).
  success('success'),

  /// Something went wrong: two soft notes falling (feedbackBar).
  error('error'),

  /// A member or trainer let in at Check-in: a bright bell climbing.
  checkIn('check_in'),

  /// Not let in at Check-in: a low "uh-uh".
  refused('refused'),

  /// A sale recorded at the counter: coins.
  sale('sale'),

  /// A new notification: a glass "ding-dong". One for a push and the bell
  /// that rings with it.
  notify('notify', Duration(seconds: 2));

  const UiSound(this.file, [this.gap = const Duration(milliseconds: 250)]);

  final String file;

  /// The same sound asked again within this plays once (a bar shown on two
  /// pages while they swap, say).
  final Duration gap;

  String get asset => 'packages/health_pro_core/assets/sounds/$file.wav';
}

/// Plays [UiSound]s. On until they turn Sounds off (Account -> Preferences),
/// at the volume they set there; both kept on the device. On the phones they
/// mix with the person's music and keep quiet when the phone is on silent.
abstract final class UiSounds {
  static const _key = 'ui_sounds';
  static const _volumeKey = 'ui_sounds_volume';

  /// The quietest the volume goes (below it, they'd turn Sounds off).
  static const quietest = 0.1;

  /// Whether sounds play; the Preferences switch listens.
  static final on = ValueNotifier<bool>(true);

  /// How loud, [quietest] to 1 (the sounds as made); the Preferences slider listens.
  static final volume = ValueNotifier<double>(1);

  static final _player = SoundPlayer();
  static final _last = <UiSound, DateTime>{};
  static DateTime? _touched;

  /// The sounds that say how something they did went. Just after one, the
  /// page reloading what changed stays quiet.
  static const outcomes = {UiSound.success, UiSound.error, UiSound.checkIn, UiSound.refused, UiSound.sale, UiSound.notify};

  /// Each sound that passes (on, not just played), for tests.
  @visibleForTesting
  static void Function(UiSound sound)? debugPlayed;

  /// Read before the first frame (main.dart); the sounds load while the app
  /// starts. The player starts listening either way (the website's needs
  /// their first touch).
  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      on.value = prefs.getBool(_key) ?? true;
      volume.value = (prefs.getDouble(_volumeKey) ?? 1).clamp(quietest, 1);
    } catch (_) {
      // Not readable: on, full volume.
    }
    final player = _player;
    if (on.value) player.warmUp();
  }

  /// Turned on, a chime says so.
  static Future<void> set(bool value) async {
    on.value = value;
    if (value) {
      _player.warmUp();
      play(UiSound.success);
    }
    try {
      await (await SharedPreferences.getInstance()).setBool(_key, value);
    } catch (_) {
      // Not kept on this device; it still applies until the app closes.
    }
  }

  /// A new volume, kept on the device; a chime plays at it, to hear how loud.
  static Future<void> setVolume(double value) async {
    volume.value = value.clamp(quietest, 1);
    _last.remove(UiSound.success);
    play(UiSound.success);
    try {
      await (await SharedPreferences.getInstance()).setDouble(_volumeKey, volume.value);
    } catch (_) {
      // Not kept on this device; it still applies until the app closes.
    }
  }

  /// They touched the screen or pressed a key (TapSounds tells).
  static void touched() => _touched = DateTime.now();

  /// Whether they touched the screen or pressed a key less than [time] ago.
  static bool touchedWithin(Duration time) => _touched != null && DateTime.now().difference(_touched!) < time;

  /// Whether one of the [outcomes] played less than [time] ago.
  static bool outcomeWithin(Duration time) => outcomes.any((s) => playedWithin(s, time));

  /// Whether [sound] played less than [time] ago.
  static bool playedWithin(UiSound sound, Duration time) {
    final last = _last[sound];
    return last != null && DateTime.now().difference(last) < time;
  }

  static void play(UiSound sound) {
    if (!on.value) return;
    final now = DateTime.now();
    final last = _last[sound];
    if (last != null && now.difference(last) < sound.gap) return;
    _last[sound] = now;
    debugPlayed?.call(sound);
    unawaited(_player.play(sound, volume.value).catchError((Object _) {}));
  }

  /// Forgets when each sound last played (between tests).
  @visibleForTesting
  static void debugReset() {
    _last.clear();
    _touched = null;
    on.value = true;
    volume.value = 1;
  }
}
