import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/auth_repository.dart';
import '../profiles/profile_repository.dart';

/// Light or dark (the bar's switch, or Account -> Appearance): each person's
/// own, kept on their account (profiles.theme_mode) so every device they sign
/// in on opens in it, and on the device under their account so it opens
/// without waiting; whoever signs in next doesn't get it. Light (white) until
/// they choose dark, whatever the phone is set to. Signed out (Welcome,
/// signing in) it is always light; so are the pages outside the app for
/// everyone (CoreRoutes.alwaysLight, HealthProApp).
final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);

class ThemeModeController extends Notifier<ThemeMode> {
  /// What the app last opened in: the signed-in person's own, light once
  /// they sign out. Read by the web splash (web/index.html, as
  /// "flutter.app_theme_mode") and by main.dart for the splash's logo. Was
  /// 'theme_mode' until white became everyone's default (29 November 2026).
  static const _shownKey = 'app_theme_mode';

  /// Each account's own choice on this device.
  static String _key(String user) => 'app_theme_mode.$user';

  /// Before they've chosen: the light theme.
  static const initial = ThemeMode.light;

  /// Only a dark they picked is dark; anything else is light.
  static ThemeMode _read(String? name) => name == ThemeMode.dark.name ? ThemeMode.dark : initial;

  /// What the app last opened in, for the splash: read before Supabase starts.
  static Future<ThemeMode> shown() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return _read(prefs.getString(_shownKey));
    } catch (_) {
      return initial;
    }
  }

  /// [user]'s own on this device; light for nobody. Read before the first
  /// frame (main.dart), so the app doesn't flash.
  static Future<ThemeMode> saved(String? user) async {
    if (user == null) return initial;
    try {
      final prefs = await SharedPreferences.getInstance();
      return _read(prefs.getString(_key(user)));
    } catch (_) {
      return initial;
    }
  }

  static Future<void> _keep(String key, ThemeMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, mode.name);
    } catch (_) {
      // Not kept on this device; it still applies until the app closes.
    }
  }

  /// [initial] is [user]'s, read before the first frame.
  ThemeModeController([ThemeMode initial = ThemeModeController.initial, String? user]) {
    if (user != null) _known[user] = initial;
  }

  /// Each account's choice, as last read or picked here.
  final _known = <String, ThemeMode>{};
  String? _user;

  /// Counts their picks, so an answer asked for before one can't undo it.
  int _picks = 0;

  /// Picks reach the account one after another, so the last one stays.
  Future<void> _saving = Future.value();

  @override
  ThemeMode build() {
    final user = _user = ref.watch(currentUserIdProvider);
    if (user == null) {
      _keep(_shownKey, initial);
      return initial;
    }
    var live = true;
    ref.onDispose(() => live = false);
    final picks = _picks;
    bool current() => live && picks == _picks;
    var answered = false;
    // What this device last knew for them, until their account answers.
    if (!_known.containsKey(user)) {
      saved(user).then((mode) {
        if (answered || !current()) return;
        state = _known[user] = mode;
        _keep(_shownKey, mode);
      });
    }
    // Their account decides, so every device they sign in on agrees.
    _fromAccount(user).then((mode) {
      if (mode == null || !current()) return;
      answered = true;
      _known[user] = mode;
      if (mode != state) state = mode;
      _keep(_key(user), mode);
      _keep(_shownKey, mode);
    });
    final mode = _known[user] ?? initial;
    _keep(_shownKey, mode);
    return mode;
  }

  /// Null when it can't be asked (offline, or the account has no profile):
  /// the device's stays.
  Future<ThemeMode?> _fromAccount(String user) async {
    try {
      return _read(await ref.read(profileRepositoryProvider).themeMode(user));
    } catch (_) {
      return null;
    }
  }

  /// On this device at once, then on their account. Signed out, it stays light.
  Future<void> set(ThemeMode mode) async {
    final user = _user;
    if (user == null) return;
    _picks++;
    state = _known[user] = mode;
    await _keep(_key(user), mode);
    await _keep(_shownKey, mode);
    Future<void> save() async {
      try {
        await ref.read(profileRepositoryProvider).setThemeMode(user, mode == ThemeMode.dark ? 'dark' : 'light');
      } catch (_) {
        // Offline: this device keeps it; the account has the last pick that reached it.
      }
    }

    await (_saving = _saving.then((_) => save()));
  }
}

/// Less motion (Account -> Appearance): the decorative animations stand
/// still. Off until they turn it on, whatever the phone's own setting. Kept
/// on the device.
final reduceMotionProvider = NotifierProvider<ReduceMotionController, bool>(ReduceMotionController.new);

class ReduceMotionController extends Notifier<bool> {
  static const _key = 'reduce_motion';

  /// Read before the first frame (main.dart), with the theme.
  static Future<bool> saved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_key) ?? false;
    } catch (_) {
      return false;
    }
  }

  ReduceMotionController([this._initial = false]);
  final bool _initial;

  @override
  bool build() => _initial;

  Future<void> set(bool reduce) async {
    state = reduce;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, reduce);
    } catch (_) {
      // Not kept on this device; it still applies until the app closes.
    }
  }
}

/// Light or dark at a tap, for the top bars. It flips what shows now: light
/// until they've chosen.
class ThemeModeButton extends ConsumerWidget {
  /// The icon's colour; the bar's own when null.
  final Color? color;

  const ThemeModeButton({super.key, this.color});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      tooltip: dark ? 'Switch to light mode' : 'Switch to dark mode',
      color: color,
      onPressed: () => ref.read(themeModeProvider.notifier).set(dark ? ThemeMode.light : ThemeMode.dark),
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        transitionBuilder: (child, animation) => RotationTransition(
          turns: Tween(begin: 0.75, end: 1.0).animate(animation),
          child: FadeTransition(opacity: animation, child: child),
        ),
        child: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, key: ValueKey(dark)),
      ),
    );
  }
}
