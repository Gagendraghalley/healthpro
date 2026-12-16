import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/auth_repository.dart';
import '../profiles/profile_repository.dart';
import '../widgets/motion.dart';
import 'brand.dart';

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

/// Light or dark at the side of the page, as a frosted-glass pill standing
/// on the right edge half way down: the moon over the sun, the one showing
/// lit (a silver moon, a gold sun) on a polished round. Pressed, the round
/// slides to the other with a little spring, stretching as it travels and
/// turning from indigo (night) to charcoal (day), and rings out where it
/// lands; the sun spins in, the moon swings in with two sparkles. The pill
/// slides in from the edge as the page opens and lifts under the mouse.
/// Everything stands still with Reduce motion. In the app's frame
/// (PlatformShell), on the visitors' pages (AppPage) and on the Welcome page;
/// the top bars don't have it.
class ThemeSideSwitch extends ConsumerStatefulWidget {
  const ThemeSideSwitch({super.key});

  /// The pill's width; each round fills it less its edge.
  static const width = 40.0;

  /// Space between the pill and the window's right edge.
  static double edgeGap(BuildContext context) => MediaQuery.sizeOf(context).width >= 700 ? 16 : 6;

  @override
  ConsumerState<ThemeSideSwitch> createState() => _ThemeSideSwitchState();
}

class _ThemeSideSwitchState extends ConsumerState<ThemeSideSwitch> with TickerProviderStateMixin {
  static const _pad = 4.0;
  static const _round = ThemeSideSwitch.width - _pad * 2;
  static const _gap = 4.0;
  static const _icon = 16.0;

  /// From the moon's place to the sun's.
  static const _travel = _round + _gap;

  /// The lit icons: a warm gold sun, a silver moon.
  static const _sun = [Color(0xFFFFE89A), Color(0xFFFFB21E)];
  static const _moon = [Color(0xFFFFFFFF), Color(0xFFB9C3FF)];

  /// The round, polished: indigo under the moon, charcoal under the sun.
  static const _nightRound = [Color(0xFF3B4A7A), Color(0xFF141B33)];
  static const _dayRound = [Color(0xFF34413C), Color(0xFF0C1311)];

  /// The light round the round: periwinkle at night, amber by day.
  static const _nightGlow = Color(0xFF7D8DFF);
  static const _dayGlow = Color(0xFFFFB21E);

  late final _slide = AnimationController(vsync: this, duration: const Duration(milliseconds: 560), value: 1);
  late final _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 750));

  /// Where the round is going: the moon (dark) or the sun. Null until first built.
  bool? _dark;

  /// Where it set off from: 0 the moon's place, 1 the sun's.
  double _from = 0;

  /// The sun's half turns, one more each time it lights.
  int _spins = 0;

  bool _hover = false;
  bool? _hoverSlot;
  bool? _pressed;

  /// The last round under the mouse, so its label fades out with its words.
  bool? _lastHover;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (_dark == null) {
      _dark = dark;
      _from = dark ? 0 : 1;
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
    _slide.dispose();
    _intro.dispose();
    super.dispose();
  }

  /// The round's place now: 0 the moon's, 1 the sun's, a little past while it springs.
  double get _at {
    final to = _dark! ? 0.0 : 1.0;
    return _from + (to - _from) * Curves.easeOutBack.transform(_slide.value);
  }

  void _go(bool dark) {
    _from = _at.clamp(0.0, 1.0);
    _dark = dark;
    if (!dark) _spins++;
    if (reduceMotion(context)) {
      _slide.value = 1;
    } else {
      _slide.forward(from: 0);
    }
    setState(() {});
  }

  /// The round moves at once; the theme follows.
  void _pick(bool dark) {
    if (dark == _dark) return;
    _go(dark);
    ref.read(themeModeProvider.notifier).set(dark ? ThemeMode.dark : ThemeMode.light);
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
        borderRadius: BorderRadius.circular(ThemeSideSwitch.width / 2),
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

    final pill = AnimatedBuilder(
      animation: _slide,
      builder: (context, _) {
        final at = _at;
        final t = _slide.value;
        // Mid-way the round stretches along its path, a little narrower, as a drop does.
        final stretch = still ? 0.0 : math.sin(math.pi * t.clamp(0.0, 1.0)) * 10;
        final centre = _round / 2 + at * _travel;
        final h = _round + stretch;
        final w = _round - stretch * 0.22;
        final glow = Color.lerp(_nightGlow, _dayGlow, at.clamp(0.0, 1.0))!;
        final landing = _dark! ? _round / 2 : _round / 2 + _travel;
        final ring = still || t >= 1 ? null : Curves.easeOut.transform(t);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            // Where it lands, a ring of its light spreads and fades.
            if (ring != null)
              Positioned(
                left: _round / 2 - (_round / 2 + 12 * ring),
                top: landing - (_round / 2 + 12 * ring),
                child: IgnorePointer(
                  child: Container(
                    width: _round + 24 * ring,
                    height: _round + 24 * ring,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: glow.withValues(alpha: 0.55 * (1 - ring)), width: 1.6),
                    ),
                  ),
                ),
              ),
            Positioned(
              left: (_round - w) / 2,
              top: centre - h / 2,
              child: Container(
                width: w,
                height: h,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(_round / 2),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      for (var i = 0; i < 2; i++) Color.lerp(_nightRound[i], _dayRound[i], at.clamp(0.0, 1.0))!,
                    ],
                  ),
                  border: Border.all(color: const Color(0x24FFFFFF)),
                  boxShadow: [
                    BoxShadow(color: glow.withValues(alpha: hover ? 0.6 : 0.42), blurRadius: hover ? 18 : 13, spreadRadius: -3),
                    const BoxShadow(color: Color(0x40000000), blurRadius: 8, offset: Offset(0, 3)),
                  ],
                ),
                // Its sheen: light across the top half, as on glass.
                foregroundDecoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(_round / 2),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.center,
                    colors: [Color(0x2EFFFFFF), Color(0x00FFFFFF)],
                  ),
                ),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [_slot(context, true), const SizedBox(height: _gap), _slot(context, false)],
            ),
          ],
        );
      },
    );

    final body = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: quick,
        curve: Motion.ease,
        transform: Matrix4.translationValues(hover ? -2 : 0, 0, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(ThemeSideSwitch.width / 2),
          gradient: edge,
          boxShadow: [
            BoxShadow(color: brand.pick(const Color(0x12000000), const Color(0x33000000)), blurRadius: 3, offset: const Offset(0, 1)),
            BoxShadow(
              color: brand.pick(Color(hover ? 0x2B0B3A29 : 0x1F0B3A29), Color(hover ? 0x99000000 : 0x80000000)),
              blurRadius: hover ? 40 : 30,
              spreadRadius: -6,
              offset: Offset(0, hover ? 18 : 14),
            ),
          ],
        ),
        // The edge's one pixel of light, then the frosted glass.
        padding: const EdgeInsets.all(1),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(ThemeSideSwitch.width / 2),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: Stack(
              children: [
                Positioned.fill(child: glass),
                Padding(padding: const EdgeInsets.all(_pad - 1), child: pill),
              ],
            ),
          ),
        ),
      ),
    );

    // Its label beside it, level with the round under the mouse.
    final slotTop = 1 + _pad + (_lastHover == false ? _travel : 0);
    final withLabel = Stack(
      clipBehavior: Clip.none,
      children: [
        body,
        Positioned(right: ThemeSideSwitch.width + 10, top: slotTop, height: _round, child: Center(child: _label(context))),
      ],
    );

    // In from the right edge as the page opens.
    return AnimatedBuilder(
      animation: _intro,
      child: Material(type: MaterialType.transparency, child: withLabel),
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(_intro.value);
        return Opacity(opacity: t, child: Transform.translate(offset: Offset(28 * (1 - t), 0), child: child));
      },
    );
  }

  /// The moon's place ([forDark]) or the sun's.
  Widget _slot(BuildContext context, bool forDark) {
    final brand = context.brand;
    final still = reduceMotion(context);
    final lit = forDark == _dark;
    final hovered = _hoverSlot == forDark && !lit;
    final pressed = _pressed == forDark;
    final slow = Motion.of(context, const Duration(milliseconds: 520));
    final quick = Motion.of(context, Motion.hover);
    final label = forDark ? 'Dark mode' : 'Light mode';

    Widget glyph = Icon(forDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded, size: _icon, color: Colors.white);
    glyph = lit
        ? ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: forDark ? _moon : _sun,
            ).createShader(bounds),
            child: glyph,
          )
        : IconTheme.merge(
            data: IconThemeData(color: brand.body.withValues(alpha: hovered ? 0.95 : 0.55)),
            child: Icon(forDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded, size: _icon),
          );
    // The sun spins half a turn as it lights; the moon swings up into place.
    glyph = forDark
        ? TweenAnimationBuilder<double>(
            key: ValueKey(lit),
            tween: Tween(begin: lit && !still ? -0.14 : 0, end: 0),
            duration: slow,
            curve: Curves.easeOutBack,
            child: glyph,
            builder: (context, turns, moon) => Transform.rotate(angle: turns * 2 * math.pi, child: moon),
          )
        : AnimatedRotation(turns: _spins * 0.5, duration: slow, curve: Curves.easeOutCubic, child: glyph);
    glyph = AnimatedScale(
      scale: pressed ? 0.82 : (lit ? 1 : (hovered ? 1.12 : 0.9)),
      duration: pressed ? Motion.of(context, Motion.press) : slow,
      curve: pressed ? Motion.ease : Curves.easeOutBack,
      child: AnimatedSwitcher(duration: quick, child: KeyedSubtree(key: ValueKey(lit), child: glyph)),
    );
    // By the lit moon, two small sparkles.
    if (forDark) {
      Widget spark(double size, double dx, double dy, int delay) => Positioned(
            left: _icon / 2 + dx,
            top: _icon / 2 + dy,
            child: IgnorePointer(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: lit ? 1 : 0),
                duration: still ? Duration.zero : Duration(milliseconds: 380 + delay),
                curve: Curves.easeOutBack,
                builder: (context, t, star) => Opacity(
                  opacity: t.clamp(0.0, 1.0),
                  child: Transform.scale(scale: t, child: star),
                ),
                child: Icon(Icons.auto_awesome, size: size, color: const Color(0xFFDCE2FF)),
              ),
            ),
          );
      glyph = Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [glyph, spark(6, 4, -11, 0), spark(4, 9.5, -4, 140)],
      );
    }

    return Semantics(
      button: true,
      toggled: lit,
      label: label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: () => _pick(forDark),
        onTapDown: (_) => setState(() => _pressed = forDark),
        onTapCancel: () => setState(() => _pressed = null),
        onHover: (on) => setState(() => _hoverSlot = on ? (_lastHover = forDark) : null),
        onFocusChange: (on) => setState(() => _hoverSlot = on ? (_lastHover = forDark) : null),
        mouseCursor: lit ? SystemMouseCursors.basic : SystemMouseCursors.click,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        focusColor: brand.body.withValues(alpha: 0.12),
        radius: _round / 2,
        child: Listener(
          onPointerUp: (_) => setState(() => _pressed = null),
          child: SizedBox.square(dimension: _round, child: Center(child: glyph)),
        ),
      ),
    );
  }

  /// What the round under the mouse does, sliding out to the pill's left
  /// (a tooltip above or below would cover the other round).
  Widget _label(BuildContext context) {
    final slot = _hoverSlot ?? _lastHover;
    final shown = _hoverSlot != null;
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
              slot == true ? 'Dark mode' : 'Light mode',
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
