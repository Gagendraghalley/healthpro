import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/auth_repository.dart';
import '../profiles/profile_repository.dart';
import '../widgets/motion.dart';
import 'brand.dart';
import 'theme_reveal.dart';

/// Light or dark (the switch at the side, ThemeSideSwitch, or Account ->
/// Appearance): each person's own, kept on their account (profiles.theme_mode)
/// so every device they sign in on opens in it, and on the device under their
/// account so it opens without waiting; whoever signs in next doesn't get it.
/// Light (white) until they choose dark, whatever the phone is set to.
/// Signed out (Welcome, signing in, Find services) a visitor picks too: kept on
/// the device only, apart from every account's.
final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);

class ThemeModeController extends Notifier<ThemeMode> {
  /// What the app last opened in: the signed-in person's own, light once
  /// they sign out. Read by the web splash (web/index.html, as
  /// "flutter.app_theme_mode") and by main.dart for the splash's logo. Was
  /// 'theme_mode' until white became everyone's default (29 November 2026).
  static const _shownKey = 'app_theme_mode';

  /// Each account's own choice on this device; a visitor's (signed out) apart.
  static String _key(String? user) => 'app_theme_mode.${user ?? 'visitor'}';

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

  /// [user]'s own on this device; a visitor's when null. Read before the
  /// first frame (main.dart), so the app doesn't flash.
  static Future<ThemeMode> saved(String? user) async {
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

  /// [initial] is [user]'s (a visitor's when null), read before the first frame.
  ThemeModeController([ThemeMode initial = ThemeModeController.initial, String? user]) {
    _known[user] = initial;
  }

  /// Each account's choice, and a visitor's (null), as last read or picked here.
  final _known = <String?, ThemeMode>{};
  String? _user;

  /// Counts their picks, so an answer asked for before one can't undo it.
  int _picks = 0;

  /// Picks reach the account one after another, so the last one stays.
  Future<void> _saving = Future.value();

  @override
  ThemeMode build() {
    final user = _user = ref.watch(currentUserIdProvider);
    var live = true;
    ref.onDispose(() => live = false);
    final picks = _picks;
    bool current() => live && picks == _picks;
    var answered = false;
    // What this device last knew for them (or a visitor), until their account answers.
    if (!_known.containsKey(user)) {
      saved(user).then((mode) {
        if (answered || !current()) return;
        state = _known[user] = mode;
        _keep(_shownKey, mode);
      });
    }
    // Their account decides, so every device they sign in on agrees.
    if (user != null) {
      _fromAccount(user).then((mode) {
        if (mode == null || !current()) return;
        answered = true;
        _known[user] = mode;
        if (mode != state) state = mode;
        _keep(_key(user), mode);
        _keep(_shownKey, mode);
      });
    }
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

  /// On this device at once, then on their account. A visitor's stays on the device.
  Future<void> set(ThemeMode mode) async {
    final user = _user;
    _picks++;
    state = _known[user] = mode;
    await _keep(_key(user), mode);
    await _keep(_shownKey, mode);
    if (user == null) return;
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

/// Light or dark at the side of the page: one frosted-glass button standing on
/// the right edge half way down, showing the mode a press brings (a silver moon
/// by day, a gold sun at night) on a polished round. Pressed, it switches: the icon
/// showing sinks out of the round as the other drops in spinning (the sun half a
/// turn, the moon swinging in with two sparkles), the round turns between indigo
/// (moon) and charcoal (sun) with a little pop, and a ring of its light spreads
/// round it. It slides in from the edge as the page opens and lifts under the
/// mouse, with what a press does beside it. Everything stands still with Reduce
/// motion. In the app's frame (PlatformShell), on the visitors' pages (AppPage)
/// and on the Welcome page; the top bars don't have it.
class ThemeSideSwitch extends ConsumerStatefulWidget {
  const ThemeSideSwitch({super.key});

  /// The button's width (and height); the round fills it less its edge.
  static const width = 40.0;

  /// Space between the button and the window's right edge.
  static double edgeGap(BuildContext context) => MediaQuery.sizeOf(context).width >= 700 ? 16 : 6;

  @override
  ConsumerState<ThemeSideSwitch> createState() => _ThemeSideSwitchState();
}

class _ThemeSideSwitchState extends ConsumerState<ThemeSideSwitch> with TickerProviderStateMixin {
  static const _pad = 4.0;
  static const _round = ThemeSideSwitch.width - _pad * 2;
  static const _icon = 17.0;

  /// The lit icons: a warm gold sun, a silver moon.
  static const _sun = [Color(0xFFFFE89A), Color(0xFFFFB21E)];
  static const _moon = [Color(0xFFFFFFFF), Color(0xFFB9C3FF)];

  /// The round, polished: indigo under the moon, charcoal under the sun.
  static const _nightRound = [Color(0xFF3B4A7A), Color(0xFF141B33)];
  static const _dayRound = [Color(0xFF34413C), Color(0xFF0C1311)];

  /// The light round the round: periwinkle at night, amber by day.
  static const _nightGlow = Color(0xFF7D8DFF);
  static const _dayGlow = Color(0xFFFFB21E);

  late final _flip = AnimationController(vsync: this, duration: const Duration(milliseconds: 640), value: 1);
  late final _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 750));

  /// The mode on (dark or light); the icon shows the other. Null until first built.
  bool? _dark;

  bool _hover = false;
  bool _focus = false;
  bool _pressed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (_dark == null) {
      _dark = dark;
      if (reduceMotion(context)) {
        _intro.value = 1;
      } else {
        _intro.forward();
      }
    } else if (dark != _dark) {
      // Changed elsewhere (Account -> Appearance, another tab): it follows.
      _go(dark);
    }
  }

  @override
  void dispose() {
    _flip.dispose();
    _intro.dispose();
    super.dispose();
  }

  void _go(bool dark) {
    _dark = dark;
    if (reduceMotion(context)) {
      _flip.value = 1;
    } else {
      _flip.forward(from: 0);
    }
    setState(() {});
  }

  /// The icon switches at once; the theme follows, sweeping out from here
  /// across the app (ThemeReveal).
  void _toggle() {
    final dark = !_dark!;
    _go(dark);
    final box = context.findRenderObject() as RenderBox?;
    final from = box != null && box.hasSize ? box.localToGlobal(box.size.center(Offset.zero)) : null;
    final mode = ref.read(themeModeProvider.notifier);
    ThemeReveal.change(context, toDark: dark, from: from, apply: () => mode.set(dark ? ThemeMode.dark : ThemeMode.light));
  }

  /// The moon or the sun, lit in its own colours; the moon with its sparkles
  /// grown to [sparkle] (0 to 1).
  Widget _glyph(bool moon, {double sparkle = 1}) {
    final lit = ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: moon ? _moon : _sun,
      ).createShader(bounds),
      child: Icon(moon ? Icons.dark_mode_rounded : Icons.light_mode_rounded, size: _icon, color: Colors.white),
    );
    if (!moon || sparkle <= 0) return lit;
    Widget spark(double size, double dx, double dy) => Positioned(
          left: _icon / 2 + dx,
          top: _icon / 2 + dy,
          child: Opacity(
            opacity: sparkle.clamp(0.0, 1.0),
            child: Transform.scale(scale: sparkle, child: Icon(Icons.auto_awesome, size: size, color: const Color(0xFFDCE2FF))),
          ),
        );
    return Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [lit, spark(6, 4, -11), spark(4, 9.5, -4)]);
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final still = reduceMotion(context);
    final hover = _hover && !still;
    final quick = Motion.of(context, Motion.hover);

    // The glass: near white by day, smoked charcoal at night, lit along its top edge.
    final glass = DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            brand.pick(const Color(0xF2FFFFFF), const Color(0xE6262C38)),
            brand.pick(const Color(0xDDF3F7F4), const Color(0xE0121620)),
          ],
        ),
      ),
    );
    final edge = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        brand.pick(Colors.white, const Color(0x47FFFFFF)),
        brand.pick(const Color(0xFFD9E3DC), const Color(0x0DFFFFFF)),
      ],
    );

    final round = AnimatedBuilder(
      animation: _flip,
      builder: (context, _) {
        final t = _flip.value;
        final moving = !still && t < 1;
        // The icon shown is the mode a press brings: the moon by day, the sun at night.
        final moon = !_dark!;
        // How much of the day the round shows: 1 the sun's charcoal, 0 the moon's indigo.
        final e = Curves.easeOutCubic.transform(t);
        final day = (moon ? 1 - e : e).clamp(0.0, 1.0);
        final glow = Color.lerp(_nightGlow, _dayGlow, day)!;
        // The one coming drops in from the top, spinning; the one going sinks away below.
        final come = moving ? Curves.easeOutBack.transform(const Interval(0.18, 1).transform(t)) : 1.0;
        final go = moving ? Curves.easeInCubic.transform(const Interval(0, 0.5).transform(t)) : 1.0;
        final sparkle = moving ? Curves.easeOutBack.transform(const Interval(0.6, 1).transform(t)) : 1.0;
        final turns = moon ? -0.16 : -0.5;
        final coming = Opacity(
          opacity: come.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, -_round * 0.75 * (1 - come)),
            child: Transform.rotate(angle: turns * (1 - come) * 2 * math.pi, child: _glyph(moon, sparkle: sparkle)),
          ),
        );
        final going = Opacity(
          opacity: (1 - go).clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, _round * 0.75 * go),
            child: Transform.rotate(angle: 0.25 * go * 2 * math.pi, child: _glyph(!moon, sparkle: 0)),
          ),
        );
        // A little pop as it switches.
        final pop = moving ? math.sin(math.pi * t) * 0.07 : 0.0;
        return Transform.scale(
          scale: 1 + pop,
          child: Container(
            width: _round,
            height: _round,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [for (var i = 0; i < 2; i++) Color.lerp(_nightRound[i], _dayRound[i], day)!],
              ),
              border: Border.all(color: const Color(0x24FFFFFF)),
              boxShadow: [
                BoxShadow(color: glow.withValues(alpha: hover ? 0.6 : 0.42), blurRadius: hover ? 18 : 13, spreadRadius: -3),
                const BoxShadow(color: Color(0x40000000), blurRadius: 8, offset: Offset(0, 3)),
              ],
            ),
            child: Stack(fit: StackFit.expand, children: [
              // Its sheen: light across the top half, as on glass.
              const DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.center,
                    colors: [Color(0x2EFFFFFF), Color(0x00FFFFFF)],
                  ),
                ),
              ),
              // The icons pass in and out through the round, as through a window.
              ClipOval(child: Stack(alignment: Alignment.center, children: [if (moving) going, coming])),
            ]),
          ),
        );
      },
    );

    final body = AnimatedScale(
      scale: _pressed && !still ? 0.9 : 1,
      duration: Motion.of(context, Motion.press),
      curve: Motion.ease,
      child: AnimatedContainer(
        duration: quick,
        curve: Motion.ease,
        transform: Matrix4.translationValues(hover ? -2 : 0, 0, 0),
        width: ThemeSideSwitch.width,
        height: ThemeSideSwitch.width,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: edge,
          boxShadow: [
            BoxShadow(color: brand.pick(const Color(0x12000000), const Color(0x33000000)), blurRadius: 3, offset: const Offset(0, 1)),
            BoxShadow(
              color: brand.pick(Color(hover ? 0x2B0B3A29 : 0x1F0B3A29), Color(hover ? 0x99000000 : 0x80000000)),
              blurRadius: hover ? 32 : 24,
              spreadRadius: -6,
              offset: Offset(0, hover ? 14 : 10),
            ),
          ],
        ),
        // The edge's one pixel of light, then the frosted glass.
        padding: const EdgeInsets.all(1),
        child: ClipOval(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: Stack(children: [
              Positioned.fill(child: glass),
              Center(child: round),
            ]),
          ),
        ),
      ),
    );

    // As it switches, a ring of the new light spreads round it and fades.
    final ripple = AnimatedBuilder(
      animation: _flip,
      builder: (context, _) {
        final t = _flip.value;
        if (still || t >= 1) return const SizedBox.shrink();
        final r = Curves.easeOut.transform(t);
        final size = ThemeSideSwitch.width + 28 * r;
        return IgnorePointer(
          child: OverflowBox(
            maxWidth: size,
            maxHeight: size,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: (_dark! ? _dayGlow : _nightGlow).withValues(alpha: 0.55 * (1 - r)), width: 1.6),
              ),
            ),
          ),
        );
      },
    );

    final button = Semantics(
      button: true,
      toggled: _dark,
      label: 'Dark mode',
      excludeSemantics: true,
      onTap: _toggle,
      child: InkResponse(
        onTap: _toggle,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onHover: (on) => setState(() => _hover = on),
        onFocusChange: (on) => setState(() => _focus = on),
        mouseCursor: SystemMouseCursors.click,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        focusColor: brand.body.withValues(alpha: 0.12),
        customBorder: const CircleBorder(),
        radius: ThemeSideSwitch.width / 2,
        child: Listener(onPointerUp: (_) => setState(() => _pressed = false), child: body),
      ),
    );

    // What a press does, beside it on the left, under the mouse or with the keyboard on it.
    final withLabel = Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(child: ripple),
        button,
        Positioned(right: ThemeSideSwitch.width + 10, top: 0, bottom: 0, child: Center(child: _label(context))),
      ],
    );

    // In from the right edge as the page opens. Its own layer: as its icon
    // turns over, only the button repaints, not the page under it.
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _intro,
        child: Material(type: MaterialType.transparency, child: withLabel),
        builder: (context, child) {
          final t = Curves.easeOutCubic.transform(_intro.value);
          return Opacity(opacity: t, child: Transform.translate(offset: Offset(28 * (1 - t), 0), child: child));
        },
      ),
    );
  }

  Widget _label(BuildContext context) {
    final shown = _hover || _focus;
    final quick = Motion.of(context, Motion.hover);
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: shown ? 1 : 0,
        duration: quick,
        curve: Motion.ease,
        child: AnimatedSlide(
          offset: Offset(shown ? 0 : 0.12, 0),
          duration: quick,
          curve: Motion.ease,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xF0151A22),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0x1AFFFFFF)),
              boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 4))],
            ),
            child: Text(
              _dark! ? 'Switch to light mode' : 'Switch to dark mode',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.1, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

/// [child] with the ThemeSideSwitch standing at its right edge, half way down.
class WithThemeSwitch extends StatelessWidget {
  final Widget child;

  const WithThemeSwitch({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        Positioned(
          right: ThemeSideSwitch.edgeGap(context),
          top: 0,
          bottom: 0,
          child: const Center(child: ThemeSideSwitch()),
        ),
      ],
    );
  }
}
