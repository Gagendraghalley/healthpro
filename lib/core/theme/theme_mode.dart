import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light or dark, as chosen in Settings (D1); light until someone turns dark
/// mode on. Kept on the phone. main() reads it before the first frame
/// ([ThemeModeNotifier.saved]), so the app opens in the chosen mode rather
/// than flashing light first.
final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const _key = 'dark_mode';

  final ThemeMode _initial;

  ThemeModeNotifier([this._initial = ThemeMode.light]);

  /// The mode saved on this phone; light if none was, or it can't be read.
  static Future<ThemeMode> saved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_key) == true ? ThemeMode.dark : ThemeMode.light;
    } catch (_) {
      return ThemeMode.light;
    }
  }

  @override
  ThemeMode build() => _initial;

  bool get isDark => state == ThemeMode.dark;

  /// Switches at once; saving it for next time happens behind.
  Future<void> setDark(bool dark) async {
    state = dark ? ThemeMode.dark : ThemeMode.light;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, dark);
    } catch (_) {
      // Not saved: the app opens light next time, nothing worse.
    }
  }
}
