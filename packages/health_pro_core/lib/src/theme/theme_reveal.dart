import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../widgets/motion.dart';

/// Whether a [ThemeReveal] sweep is running: the app's own light/dark
/// cross-fade stands aside meanwhile (HealthProApp), so what the sweep
/// uncovers is already the new theme.
final themeRevealingProvider = NotifierProvider<ThemeRevealingController, bool>(ThemeRevealingController.new);

class ThemeRevealingController extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool running) => state = running;
}

/// Light or dark switched from the side switch sweeps across the whole app
/// rather than fading: the dark grows out of the switch as a great soft-edged
/// round, a ring of gold light riding its edge, while the light it covers
/// dims; back to light, the dark draws in again to the
/// switch. Slow (1.6 s) and easing in and out. A picture of the page as it
/// was is laid over the new one and wiped away; the switch itself stays clear.
/// Changed anywhere else (Account -> Appearance), the theme still fades; with
/// Reduce motion it changes at once.
class ThemeReveal extends ConsumerStatefulWidget {
  final Widget child;

  const ThemeReveal({super.key, required this.child});

  /// How long a sweep takes, and its easing (slow to start, slow to land).
  static const duration = Duration(milliseconds: 1600);
  static const curve = Cubic(0.5, 0.05, 0.3, 1);

  /// Calls [apply] (the theme change), sweeping it in from [from] (a point on
  /// the screen) when the app has a ThemeReveal and motion is on.
  static Future<void> change(BuildContext context, {required bool toDark, required Offset? from, required VoidCallback apply}) {
    final reveal = context.findAncestorStateOfType<_ThemeRevealState>();
    if (reveal == null || from == null || reduceMotion(context)) {
      apply();
      return Future.value();
    }
    return reveal._start(toDark: toDark, from: from, apply: apply);
  }

  @override
  ConsumerState<ThemeReveal> createState() => _ThemeRevealState();
}

class _ThemeRevealState extends ConsumerState<ThemeReveal> with SingleTickerProviderStateMixin {
  final _app = GlobalKey();
  late final AnimationController _sweep;

  /// The page as it was, laid over the new one until the sweep ends.
  ui.Image? _before;
  Offset _from = Offset.zero;
  bool _toDark = true;

  /// Which press the running sweep is for; a newer one takes over.
  int _runs = 0;

  @override
  void initState() {
    super.initState();
    _sweep = AnimationController(vsync: this, duration: ThemeReveal.duration);
  }

  @override
  void dispose() {
    _sweep.dispose();
    _before?.dispose();
    super.dispose();
  }

  Future<void> _start({required bool toDark, required Offset from, required VoidCallback apply}) async {
    final run = ++_runs;
    _sweep.stop();
    final boundary = _app.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    ui.Image? before;
    try {
      if (boundary != null && boundary.hasSize) {
        // At most 2x: a 3x phone's picture costs more to take and to draw each frame than it shows.
        before = await boundary.toImage(pixelRatio: math.min(MediaQuery.devicePixelRatioOf(context), 2));
      }
    } catch (_) {
      // No picture to wipe away (an old browser): the theme just changes.
    }
    if (!mounted) {
      // The page went while the picture was taken: the theme still changes.
      before?.dispose();
      apply();
      return;
    }
    // A newer press took over; it changes the theme.
    if (run != _runs) {
      before?.dispose();
      return;
    }
    if (before == null) {
      _end();
      apply();
      return;
    }
    // In one frame: the old page laid over, the cross-fade off, the new theme beneath.
    setState(() {
      _before?.dispose();
      _before = before;
      _toDark = toDark;
      _from = (context.findRenderObject() as RenderBox?)?.globalToLocal(from) ?? from;
    });
    ref.read(themeRevealingProvider.notifier).set(true);
    apply();
    await _sweep.forward(from: 0).orCancel.catchError((_) {});
    if (mounted && run == _runs) _end();
  }

  /// The picture gone and the cross-fade back.
  void _end() {
    if (_before != null) {
      setState(() {
        _before?.dispose();
        _before = null;
      });
    }
    ref.read(themeRevealingProvider.notifier).set(false);
  }

  @override
  Widget build(BuildContext context) {
    final before = _before;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        RepaintBoundary(key: _app, child: widget.child),
        if (before != null)
          // Repainted from the sweep each frame, in its own layer: nothing is rebuilt as it moves.
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(painter: _SweepPainter(before: before, from: _from, toDark: _toDark, sweep: _sweep)),
              ),
            ),
          ),
      ],
    );
  }
}

/// One frame of the sweep: the old page over the new one, cut by a round round
/// [from]; the dark is always inside the round, the light outside. Cheap each
/// frame (no layers, no blur): the picture is drawn through a shader into a
/// path, and the soft edge and its gold light are a band along the edge only.
class _SweepPainter extends CustomPainter {
  final ui.Image before;
  final Offset from;
  final bool toDark;
  final Animation<double> sweep;

  _SweepPainter({required this.before, required this.from, required this.toDark, required this.sweep}) : super(repaint: sweep);

  /// Where the edge sits in the round's light, as a share of its radius.
  static const _edge = 0.9;

  /// How far the light dims as the dark covers it.
  static const _dim = 0.82;

  /// The switch stays clear of the picture, so it shows its new self at once.
  static const _clear = 22.0;

  ui.ImageShader? _shader;
  Size? _shaderSize;

  /// The picture, drawn to the screen's size.
  ui.ImageShader _picture(Size size) {
    if (_shader == null || _shaderSize != size) {
      final scale = size.width / before.width;
      _shader = ui.ImageShader(
        before,
        TileMode.clamp,
        TileMode.clamp,
        Matrix4.diagonal3Values(scale, scale, 1).storage,
        filterQuality: FilterQuality.low,
      );
      _shaderSize = size;
    }
    return _shader!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = sweep.value;
    // How far the dark has spread: 0 none, 1 everywhere. Back to light it runs backwards.
    final u = ThemeReveal.curve.transform(toDark ? t : 1 - t);
    final far = [Offset.zero, Offset(size.width, 0), Offset(0, size.height), Offset(size.width, size.height)]
        .map((c) => (c - from).distance)
        .reduce(math.max);
    // The round's light reaches [reach]; its edge (dark inside, light outside) a little within.
    final reach = far / _edge * 1.12 * u;
    final edge = reach * _edge;
    final bounds = Offset.zero & size;
    Path round(double r) => Path()..addOval(Rect.fromCircle(center: from, radius: r));
    // Everything outside the round (and the switch), as one even-odd path.
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(bounds)
      ..addOval(Rect.fromCircle(center: from, radius: math.max(edge, _clear)));

    if (toDark) {
      // The old light page outside the round, dimming as it's covered.
      final b = 1 - (1 - _dim) * u;
      canvas.drawPath(
        outside,
        Paint()
          ..shader = _picture(size)
          ..colorFilter = ColorFilter.matrix([b, 0, 0, 0, 0, 0, b, 0, 0, 0, 0, 0, b, 0, 0, 0, 0, 0, 1, 0]),
      );
    } else {
      // The new light page, dimmed where the dark still was, clearing as it draws in.
      canvas.drawPath(outside, Paint()..color = Color.fromRGBO(0, 0, 0, (1 - _dim) * u));
      // The old dark page inside the round, less the switch.
      if (edge > _clear) {
        final inside = round(edge)
          ..fillType = PathFillType.evenOdd
          ..addOval(Rect.fromCircle(center: from, radius: _clear));
        canvas.drawPath(inside, Paint()..shader = _picture(size));
      }
    }
    if (reach <= _clear) return;

    // The soft edge: a shade across it, so the dark melts into the light.
    final soft = math.max(28.0, reach * 0.14);
    canvas.drawCircle(
      from,
      edge,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = soft
        ..shader = ui.Gradient.radial(
          from,
          edge + soft / 2,
          const [Color(0x00000000), Color(0x00000000), Color(0x38000000), Color(0x00000000)],
          [0, (edge - soft / 2) / (edge + soft / 2), edge / (edge + soft / 2), 1],
        ),
    );

    // The gold light along the edge: up quickly, held, gone as it lands.
    final glow = u < 0.15 ? 0.6 * u / 0.15 : (u < 0.6 ? 0.6 : 0.6 * (1 - (u - 0.6) / 0.4));
    if (glow <= 0) return;
    Color gold(int argb) => Color(argb).withValues(alpha: Color(argb).a * glow);
    const inner = 0.68;
    canvas.drawCircle(
      from,
      reach * (inner + 1) / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = reach * (1 - inner)
        ..shader = ui.Gradient.radial(
          from,
          reach,
          [const Color(0x00F8D98F), const Color(0x00F8D98F), gold(0x8CF8D98F), gold(0xFFFFECBE), gold(0x59F8D98F), const Color(0x00F8D98F)],
          const [0, inner, 0.80, 0.88, 0.94, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(_SweepPainter old) => old.before != before || old.from != from || old.toDark != toDark || old.sweep != sweep;
}
