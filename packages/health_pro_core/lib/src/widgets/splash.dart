import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../sound/loading_sounds.dart';
import '../theme/brand.dart';
import '../utils/page_splash_stub.dart' if (dart.library.js_interop) '../utils/page_splash_web.dart';
import 'logo.dart';
import 'motion.dart';

/// The splash screen: the logo on white, a slim green bar running under it;
/// in the dark, the logo on the app's navy and the bar orange (the user's
/// call, 24 Dec 2026). The web's splash (index.html) opens in the same theme,
/// so the handover doesn't change look. Shown while the app gets ready (the
/// modules load at start).
///
/// Before Flutter starts, the launch screens show the same logo at the same
/// size and place, so the handover doesn't jump. Keep them in step:
/// - web/index.html (#splash) and web/splash/
/// - Android: res/drawable*/launch_background.xml, res/values*-v31/styles.xml
/// - iOS: Runner/Base.lproj/LaunchScreen.storyboard, LaunchImage
class HealthProSplash extends StatelessWidget {
  const HealthProSplash({super.key});

  /// The logo's width: 240 on a phone, 320 on anything bigger. Its middle is
  /// the screen's middle.
  static double logoWidthFor(Size screen) => screen.shortestSide >= 600 ? 320 : 240;

  /// From the logo's foot to the bar.
  static const barGap = 36.0;

  /// The splash's background (the launch screens' too), and in the dark the
  /// app's navy (web/index.html's too).
  static const lightBackground = Colors.white;
  static const darkBackground = BrandColors.navy;

  /// When the splash began: the web page's own (web/index.html), else the
  /// first one shown. Every splash's animations run from it, so the page's
  /// handing over to the app's, or one splash to the next, carries straight
  /// on rather than starting again (it looked like loading twice).
  static DateTime? _start;

  /// How far into a [cycle] the splash's animations are now, 0 to 1.
  static double phaseOf(Duration cycle) {
    final now = DateTime.now();
    final start = _start ??= now.subtract(Duration(microseconds: ((pageSplashElapsedMs() ?? 0) * 1000).round()));
    return now.difference(start).inMicroseconds % cycle.inMicroseconds / cycle.inMicroseconds;
  }

  /// Reads the logo's picture ahead of the first frame (main, before runApp), so the splash shows it
  /// at once rather than blinking in after the launch screen: the dark one's
  /// when the app opens in the dark. Never takes more than a few seconds, and
  /// never fails.
  static Future<void> precacheLogo({bool onDark = false}) {
    Future<void> read(String path) {
      final done = Completer<void>();
      final image = AssetImage(path, package: HealthProLogo.package);
      final stream = image.resolve(ImageConfiguration.empty);
      late final ImageStreamListener listener;
      void finish() {
        if (!done.isCompleted) done.complete();
        stream.removeListener(listener);
      }

      listener = ImageStreamListener((_, __) => finish(), onError: (_, __) => finish());
      stream.addListener(listener);
      return done.future;
    }

    return read(HealthProLogo.logoFor(onDark: onDark)).timeout(const Duration(seconds: 3), onTimeout: () => const []);
  }

  @override
  Widget build(BuildContext context) {
    final width = logoWidthFor(MediaQuery.sizeOf(context));
    final height = width / HealthProLogo.aspectRatio;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: dark ? darkBackground : lightBackground,
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            children: [
              Center(child: _LivelyLogo(height: height, dark: dark)),
              Positioned(
                left: 0,
                right: 0,
                top: box.maxHeight / 2 + height / 2 + barGap,
                // The app starting is a load: its breath, and the bubble as the first page shows.
                child: Center(child: LoadingSound(child: _RunningBar(width: width / 2, dark: dark))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The splash's logo, alive while it waits (the user's call, 25 Dec 2026): a
/// light runs round the heart from left to right, then a shine sweeps across
/// the name, left to right, every [cycle]. Still when the device asks for less
/// motion. web/index.html (#splash) plays the same.
class _LivelyLogo extends StatefulWidget {
  final double height;
  final bool dark;

  const _LivelyLogo({required this.height, required this.dark});

  /// One round: the light's run (the first half), the shine (0.42 to 0.92),
  /// a breath.
  static const cycle = Duration(milliseconds: 2800);

  @override
  State<_LivelyLogo> createState() => _LivelyLogoState();
}

class _LivelyLogoState extends State<_LivelyLogo> with SingleTickerProviderStateMixin {
  late final AnimationController _round = AnimationController(vsync: this, duration: _LivelyLogo.cycle);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _round.stop();
    } else if (!_round.isAnimating) {
      _round
        ..value = HealthProSplash.phaseOf(_LivelyLogo.cycle)
        ..repeat();
    }
  }

  @override
  void dispose() {
    _round.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logo = HealthProLogo(height: widget.height, onDark: widget.dark);
    if (reduceMotion(context)) return logo;
    final look = widget.dark ? _Glint.dark : _Glint.light;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _round,
        child: logo,
        builder: (context, logo) => CustomPaint(
          foregroundPainter: _HeartRunPainter(t: _round.value, look: look),
          child: ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (box) => _shine(box, _round.value, look.shine),
            child: logo,
          ),
        ),
      ),
    );
  }

  /// The shine: a slanted band of light from just off the logo's left to just
  /// off its right, drawn only on the logo (srcATop).
  static Shader _shine(Rect box, double t, Color color) {
    final s = Curves.easeInOut.transform(((t - 0.42) / 0.5).clamp(0.0, 1.0));
    final clear = color.withValues(alpha: 0);
    final on = s > 0 && s < 1;
    final half = box.width * 0.18;
    // 15° off upright, as the web's 105deg.
    const across = Offset(0.966, 0.259);
    final middle = Offset(-half + (box.width + 2 * half) * s, box.height / 2);
    return ui.Gradient.linear(middle - across * half, middle + across * half, [clear, on ? color : clear, clear], const [0, 0.5, 1]);
  }
}

/// The colours of the splash logo's light and shine: on the light splash, a
/// white light with a green glow and a white shine; on the dark, the app's
/// orange.
class _Glint {
  final Color core, glow, trail, shine;

  const _Glint({required this.core, required this.glow, required this.trail, required this.shine});

  static const light = _Glint(core: Colors.white, glow: Color(0xFF4CC46E), trail: Color(0xFFE6FFEC), shine: Color(0x8CFFFFFF));
  static const dark = _Glint(core: Color(0xFFFFF3E6), glow: Color(0xFFFF8A2A), trail: Color(0xFFFF8A2A), shine: Color(0x99FFD9B0));
}

/// The light running round the logo's heart, with its fading tail, in the
/// first half of the round.
class _HeartRunPainter extends CustomPainter {
  final double t;
  final _Glint look;

  _HeartRunPainter({required this.t, required this.look});

  /// The middle of the heart's tube in the logo picture (1169 × 375 pixels,
  /// HealthProLogo.aspectRatio), where it shows: from the left, just above
  /// the cross, over both bumps, down to the point behind the cross.
  /// web/index.html's path is the same curve.
  static const _source = 1169.0;
  static const _points = [
    Offset(68, 156), Offset(66, 118), Offset(72, 88), Offset(86, 64), Offset(106, 48), Offset(135, 40),
    Offset(164, 46), Offset(188, 60), Offset(206, 80), Offset(228, 58), Offset(255, 44), Offset(285, 40),
    Offset(313, 48), Offset(332, 70), Offset(343, 100), Offset(347, 132), Offset(344, 162), Offset(334, 186),
    Offset(318, 210), Offset(298, 232), Offset(274, 256), Offset(246, 281), Offset(218, 302), Offset(190, 318),
  ];

  /// A smooth curve through the points (Catmull-Rom).
  static final ui.PathMetric _heart = () {
    const p = _points;
    final path = Path()..moveTo(p[0].dx, p[0].dy);
    for (var i = 0; i < p.length - 1; i++) {
      final c1 = p[i] + (p[i + 1] - p[math.max(i - 1, 0)]) / 6;
      final c2 = p[i + 1] - (p[math.min(i + 2, p.length - 1)] - p[i]) / 6;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p[i + 1].dx, p[i + 1].dy);
    }
    return path.computeMetrics().first;
  }();

  /// The run's easing (the web's cubic-bezier(.37, 0, .63, 1)).
  static const _ease = Cubic(0.37, 0, 0.63, 1);

  /// The tail: dots each this much of the run behind the one before.
  static const _tail = 16;
  static const _lag = 0.008;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / _source;
    final core = size.height * 0.045;
    final glow = size.height * 0.13;

    // Where the light is at [r] (0 to 1 over the run), and how much it shows:
    // in over the first 12%, out over the last 15%.
    Offset at(double r) => _heart.getTangentForOffset(_heart.length * _ease.transform(r))!.position * scale;
    double shown(double r) => math.min(1.0, math.min(r / 0.12, (1 - r) / 0.15));

    final run = t / 0.5;
    for (var k = _tail; k >= 0; k--) {
      final r = run - k * _lag;
      if (r <= 0 || r >= 1) continue;
      final a = shown(r);
      if (k > 0) {
        canvas.drawCircle(at(r), core * (1 - k / 22), Paint()..color = look.trail.withValues(alpha: 0.8 * (1 - k / 17) * a));
        continue;
      }
      final head = at(r);
      canvas.drawCircle(
        head,
        glow,
        Paint()
          ..color = look.glow.withValues(alpha: 0.6 * a)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, glow * 0.45),
      );
      canvas.drawCircle(head, core, Paint()..color = look.core.withValues(alpha: a));
    }
  }

  @override
  bool shouldRepaint(_HeartRunPainter old) => old.t != t || old.look != look;
}

/// The splash's bar: a streak running along a faint track, in the logo's
/// cross green; the app's orange in the [dark].
class _RunningBar extends StatefulWidget {
  final double width;
  final bool dark;

  const _RunningBar({required this.width, this.dark = false});

  /// The streak's colours, faded in from the left (web/index.html's too).
  static const green = [Color(0x003FA85C), Color(0xFF3FA85C), Color(0xFF2F9150)];
  static const orange = [Color(0x00FF790F), Color(0xFFFF8A2A), BrandColors.orange];

  @override
  State<_RunningBar> createState() => _RunningBarState();
}

class _RunningBarState extends State<_RunningBar> with SingleTickerProviderStateMixin {
  static const _lap = Duration(milliseconds: 1400);
  late final AnimationController _run =
      AnimationController(vsync: this, duration: _lap, value: HealthProSplash.phaseOf(_lap))..repeat();
  late final Animation<double> _eased = CurvedAnimation(parent: _run, curve: Curves.easeInOutCubic);

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final streak = widget.width * 0.4;
    return Semantics(
      label: 'Loading',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: SizedBox(
          width: widget.width,
          height: 4,
          child: ColoredBox(
            color: widget.dark ? Colors.white.withValues(alpha: 0.1) : BrandColors.navy.withValues(alpha: 0.08),
            child: AnimatedBuilder(
              animation: _eased,
              builder: (context, child) => Stack(
                children: [
                  // From just off the left to just off the right.
                  Positioned(
                    left: -streak + (widget.width + streak) * _eased.value,
                    top: 0,
                    bottom: 0,
                    width: streak,
                    child: child!,
                  ),
                ],
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.all(Radius.circular(2)),
                  gradient: LinearGradient(
                    colors: widget.dark ? _RunningBar.orange : _RunningBar.green,
                    stops: const [0, 0.4, 1],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// [HealthProSplash] until [ready], then the page [builder] makes, faded in.
/// Once ready, the page updates in place like any other.
class SplashGate extends StatelessWidget {
  final bool ready;
  final WidgetBuilder builder;

  const SplashGate({super.key, required this.ready, required this.builder});

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, if (current != null) current]),
      child: ready
          ? KeyedSubtree(key: const ValueKey('page'), child: builder(context))
          : const HealthProSplash(key: ValueKey('splash')),
    );
  }
}
