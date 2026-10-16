import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light or dark, as chosen in Settings (D1); dark until someone turns dark
/// mode off. Kept on the phone (and in the browser, on the website). main()
/// reads it before the first frame ([ThemeModeNotifier.saved]), so the app
/// opens in the chosen mode rather than flashing the other first.
final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const _key = 'dark_mode';

  final ThemeMode _initial;

  ThemeModeNotifier([this._initial = ThemeMode.dark]);

  /// The mode saved here; dark if none was, or it can't be read.
  static Future<ThemeMode> saved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_key) == false ? ThemeMode.light : ThemeMode.dark;
    } catch (_) {
      return ThemeMode.dark;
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
      // Not saved: the app opens dark next time, nothing worse.
    }
  }
}
