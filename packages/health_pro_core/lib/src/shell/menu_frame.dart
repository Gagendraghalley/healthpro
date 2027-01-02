import 'dart:math' as math;
import 'dart:ui' show lerpDouble;
import 'dart:ui' as ui show Gradient;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/brand.dart';
import '../widgets/art3d.dart';
import '../widgets/logo.dart';
import '../widgets/logo_beam.dart';
import '../widgets/motion.dart';
import 'platform_shell.dart';
import 'service_nav.dart';

/// The menu's frame, after soft paper: a rail of spaces (Home, each service,
/// Administration) floating on the ground, the open one's icon raised in a
/// knob that swells out of the rail's edge, and the sheet the pages lie on,
/// its edge curving away round the knob. The knob glides from space to
/// space, and the curve follows it.
abstract final class MenuFrame {
  /// The rail's column, left of the sheet.
  static const column = 84.0;

  /// The rail: its left edge, width and corners.
  static const railLeft = 14.0;
  static const railWidth = 56.0;
  static const railRight = railLeft + railWidth;
  static const railCenter = railLeft + railWidth / 2;
  static const railRadius = 24.0;

  /// Above the first space and below the last; each space's height.
  static const railPad = 26.0;
  static const item = 60.0;

  /// The knob: its radius, and its centre, a little inside the rail's edge.
  static const knob = 23.0;
  static const knobX = railRight - 1;

  /// The round joins where a straight edge meets a curve.
  static const fillet = 10.0;

  /// The sheet: how far its edge keeps from the knob, its margins and corners.
  static const sheetGap = 7.0;
  static const sheetMargin = 12.0;
  static const sheetRadius = 26.0;

  /// The logo above the rail, and the space kept under it (the fold button).
  static const top = 76.0;
  static const foot = 68.0;
}

/// Where the knob is, as the rail draws it, for the sheet to curve round:
/// its centre's height and its radius (0 with no space open).
class MenuKnob extends ChangeNotifier {
  double _y = 0;
  double _radius = 0;
  double? _target;

  double get y => _y;
  double get radius => _radius;

  /// The height it is gliding to (the open space's line; null with none
  /// open): the panel opens out of it as a circle ([KnobReveal]).
  double? get target => _target;

  void place(double y, double radius, {double? target}) {
    _target = target;
    if (y == _y && radius == _radius) return;
    _y = y;
    _radius = radius;
    notifyListeners();
  }
}

/// Adds to [path], at (x, ·), the straight edge x down to [bottom], swelling
/// round the circle at [c] of radius [r] where the circle crosses it, joined
/// to it by round fillets: the rail's bump, the sheet's hollow (the same
/// line, seen from either side).
void _edgeAround(Path path, double x, double bottom, Offset c, double r) {
  const f = MenuFrame.fillet;
  // Clear of the edge: straight down.
  if (r <= 0 || x - c.dx >= r) {
    path.lineTo(x, bottom);
    return;
  }
  // The fillets' centres, right of the edge, touching it and the circle.
  final d = x + f - c.dx;
  final h = math.sqrt(math.max(0, (r + f) * (r + f) - d * d));
  final f1 = Offset(x + f, c.dy - h), f2 = Offset(x + f, c.dy + h);
  final a1 = math.atan2(c.dy - f1.dy, c.dx - f1.dx);
  final a2 = math.atan2(c.dy - f2.dy, c.dx - f2.dx);
  final b1 = math.atan2(f1.dy - c.dy, f1.dx - c.dx);
  final b2 = math.atan2(f2.dy - c.dy, f2.dx - c.dx);
  path
    ..lineTo(x, f1.dy)
    ..arcTo(Rect.fromCircle(center: f1, radius: f), math.pi, a1 - math.pi, false)
    ..arcTo(Rect.fromCircle(center: c, radius: r), b1, b2 - b1, false)
    ..arcTo(Rect.fromCircle(center: f2, radius: f), a2, -math.pi - a2, false)
    ..lineTo(x, bottom);
}

/// The rail's outline: a tall rounded bar, the knob's bump on its right.
Path _railPath(Rect rail, Offset knob, double r) {
  const rr = MenuFrame.railRadius;
  final path = Path()..moveTo(rail.right, rail.top + rr);
  _edgeAround(path, rail.right, rail.bottom - rr, knob, r);
  return path
    ..arcToPoint(Offset(rail.right - rr, rail.bottom), radius: const Radius.circular(rr))
    ..lineTo(rail.left + rr, rail.bottom)
    ..arcToPoint(Offset(rail.left, rail.bottom - rr), radius: const Radius.circular(rr))
    ..lineTo(rail.left, rail.top + rr)
    ..arcToPoint(Offset(rail.left + rr, rail.top), radius: const Radius.circular(rr))
    ..lineTo(rail.right - rr, rail.top)
    ..arcToPoint(Offset(rail.right, rail.top + rr), radius: const Radius.circular(rr))
    ..close();
}

/// The sheet's outline: a rounded card, hollowed round the knob on its left.
Path _sheetPath(Rect s, Offset knob, double r, {double right = MenuFrame.sheetRadius}) {
  const left = MenuFrame.sheetRadius;
  final path = Path()..moveTo(s.left, s.top + left);
  _edgeAround(path, s.left, s.bottom - left, knob, r);
  path.arcToPoint(Offset(s.left + left, s.bottom), radius: const Radius.circular(left), clockwise: false);
  if (right > 0) {
    path
      ..lineTo(s.right - right, s.bottom)
      ..arcToPoint(Offset(s.right, s.bottom - right), radius: Radius.circular(right), clockwise: false)
      ..lineTo(s.right, s.top + right)
      ..arcToPoint(Offset(s.right - right, s.top), radius: Radius.circular(right), clockwise: false);
  } else {
    path
      ..lineTo(s.right, s.bottom)
      ..lineTo(s.right, s.top);
  }
  return path
    ..lineTo(s.left + left, s.top)
    ..arcToPoint(Offset(s.left, s.top + left), radius: const Radius.circular(left), clockwise: false)
    ..close();
}

/// How far into the entrance [t] (0 to 1) a step running from [from] to
/// [to] is, eased.
double _step(double t, double from, double to, [Curve curve = Motion.ease]) =>
    curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

/// The ground behind everything, and the sheet the pages lie on: its edge
/// hollowed round the rail's knob ([knob]), so the sheet makes way for it
/// as it glides. [entrance] brings the sheet in after the rail.
class MenuGroundPainter extends CustomPainter {
  final SideInk ink;
  final MenuKnob knob;

  /// The sheet, inside the painted box: its left edge on [MenuFrame.column].
  final EdgeInsets sheet;

  /// The sheet's right corners (none in the phone's drawer, against its edge).
  final double rightRadius;
  final Animation<double>? entrance;

  MenuGroundPainter({
    required this.ink,
    required this.knob,
    required this.sheet,
    this.rightRadius = MenuFrame.sheetRadius,
    this.entrance,
  }) : super(repaint: Listenable.merge([knob, if (entrance != null) entrance]));

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    canvas.drawRect(
      box,
      Paint()
        ..shader = LinearGradient(colors: ink.ground, begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(box),
    );
    // A soft light falling from the top left (a faint cool glow in the dark).
    final daylight = ink.daylight;
    canvas.drawRect(
      box,
      Paint()
        ..shader = RadialGradient(
          center: Alignment.topLeft,
          radius: 1.2,
          colors: [daylight, daylight.withValues(alpha: 0)],
        ).createShader(box),
    );
    final shown = entrance == null ? 1.0 : _step(entrance!.value, 0.3, 0.75);
    if (shown <= 0) return;
    final s = sheet.deflateRect(box);
    if (s.width <= 0 || s.height <= 0) return;
    // Hollowed by the knob and a gap round it.
    final r = knob.radius <= 0 ? 0.0 : knob.radius + MenuFrame.sheetGap;
    final path = _sheetPath(s, Offset(MenuFrame.knobX, knob.y), r, right: rightRadius);
    final shadow = ink.sheetShadow;
    // A wide shade first, so the sheet floats rather than sits.
    canvas
      ..drawPath(
        path.shift(const Offset(0, 22)),
        Paint()
          ..color = shadow.withValues(alpha: shadow.a * ink.mix(0.5, 0.6) * shown)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 40),
      )
      ..drawPath(
        path.shift(const Offset(0, 10)),
        Paint()
          ..color = shadow.withValues(alpha: shadow.a * shown)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
      )
      ..drawPath(
        path.shift(const Offset(0, 1)),
        Paint()
          ..color = shadow.withValues(alpha: shadow.a * 0.6 * shown)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      )
      ..drawPath(path, Paint()..color = ink.sheet.withValues(alpha: shown))
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = ink.sheetEdge.withValues(alpha: ink.sheetEdge.a * shown),
      );
  }

  @override
  bool shouldRepaint(MenuGroundPainter old) =>
      old.ink.t != ink.t || old.sheet != sheet || old.rightRadius != rightRadius || old.knob != knob;
}

/// The rail and its knob. Coming in ([grow] under 1), a soft drop that
/// swells, then stretches into the rail.
class _RailPainter extends CustomPainter {
  final SideInk ink;
  final Rect rail;
  final double grow;
  final Offset knob;
  final double knobRadius;

  /// A faint ring round the knob, in the open space's colour.
  final Color accent;

  _RailPainter({
    required this.ink,
    required this.rail,
    required this.grow,
    required this.knob,
    required this.knobRadius,
    required this.accent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Path path;
    if (grow >= 1) {
      path = _railPath(rail, knob, knobRadius);
    } else {
      // A drop that swells (overshooting a touch), then stretches long.
      final swell = _step(grow, 0, 0.45, Motion.pop);
      final stretch = _step(grow, 0.4, 1, Motion.easeInOut);
      if (swell <= 0) return;
      const w = MenuFrame.railWidth;
      final height = lerpDouble(w, rail.height, stretch)!;
      final width = w * (stretch > 0 ? 1 : swell);
      final r = Rect.fromCenter(center: rail.center, width: width, height: stretch > 0 ? height : width);
      final radius = lerpDouble(width / 2, MenuFrame.railRadius, stretch)!;
      path = Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)));
    }
    final bounds = path.getBounds();
    // A wide, faint shade under the near one: lifted, not stuck on.
    canvas
      ..drawPath(
        path.shift(const Offset(2, 18)),
        Paint()
          ..color = ink.railShadow.withValues(alpha: ink.railShadow.a * ink.mix(0.55, 0.6))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26),
      )
      ..drawPath(
        path.shift(const Offset(2, 8)),
        Paint()
          ..color = ink.railShadow
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      )
      ..drawPath(
        path.shift(const Offset(0, 1)),
        Paint()
          ..color = ink.railShadow.withValues(alpha: ink.railShadow.a * 0.7)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
      )
      ..drawPath(
        path,
        Paint()
          ..shader = LinearGradient(colors: ink.rail, begin: Alignment.topLeft, end: Alignment.bottomRight)
              .createShader(bounds),
      );
    // Its rim turns away underneath, like a rounded bar of porcelain: an
    // inner edge caught by the light along the top, shaded at the bottom.
    canvas
      ..save()
      ..clipPath(path)
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5)
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, 0.55, 1],
            colors: [ink.rimLight, ink.rimLight.withValues(alpha: 0), ink.rimShade],
          ).createShader(bounds),
      )
      ..restore()
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = ink.railEdge,
      );
    // The knob itself: a raised button in the bump, tinted and ringed in the
    // space's colour, glowing softly (more so on the dark navy).
    final k = knobRadius - 4.5;
    if (grow < 1 || k <= 2) return;
    final disc = Rect.fromCircle(center: knob, radius: k);
    final tint = Color.lerp(Color.lerp(Colors.white, ink.knob.last, ink.t), accent, ink.mix(0.13, 0.22))!;
    final face = [ink.knob.first, tint];
    canvas
      ..drawCircle(
        knob.translate(0, 3),
        k + 3,
        Paint()
          ..color = accent.withValues(alpha: ink.mix(0.3, 0.45))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, ink.mix(9, 12)),
      )
      ..drawCircle(
        knob.translate(0, 3),
        k,
        Paint()
          ..color = ink.railShadow
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      )
      ..drawCircle(
        knob,
        k,
        Paint()..shader = LinearGradient(colors: face, begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(disc),
      )
      ..drawCircle(
        knob,
        k,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          // Brighter where the light falls (the top left).
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [accent.withValues(alpha: ink.mix(0.85, 0.95)), accent.withValues(alpha: ink.mix(0.3, 0.4))],
          ).createShader(disc),
      )
      // A fine bright line just inside the ring, where the light catches it.
      ..drawCircle(
        knob,
        k - 1.6,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.white.withValues(alpha: ink.mix(0.9, 0.16)),
      );
  }

  @override
  bool shouldRepaint(_RailPainter old) =>
      old.rail != rail ||
      old.grow != grow ||
      old.knob != knob ||
      old.knobRadius != knobRadius ||
      old.accent != accent ||
      old.ink.t != ink.t;
}

/// A space's panel opening out of the knob: over [animation] it spreads from
/// [center] (the knob, in this box) as a circle with a soft rim, on a disc of
/// the sheet's colour ([backing]) that wipes over the panel it replaces, a
/// wave of the space's [color] running in the rim over the words and icons it
/// passes. Going, it stays as it is until it's covered. [center] is asked as
/// it paints, once the rail has placed the knob; null, the circle spreads
/// from the middle of the left edge.
class KnobReveal extends StatelessWidget {
  final Animation<double> animation;
  final Offset? Function() center;
  final Color color;
  final Color backing;
  final Widget child;

  const KnobReveal({
    super.key,
    required this.animation,
    required this.center,
    required this.color,
    required this.backing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: animation,
        builder: (context, child) {
          final going = animation.status == AnimationStatus.reverse || animation.status == AnimationStatus.dismissed;
          // Going, under the one coming in: not to be tapped through it.
          return IgnorePointer(
            ignoring: going,
            child: _Circle(spread: going ? 1 : animation.value, center: center, color: color, backing: backing, child: child),
          );
        },
        child: child,
      );
}

class _Circle extends SingleChildRenderObjectWidget {
  final double spread;
  final Offset? Function() center;
  final Color color;
  final Color backing;

  const _Circle({required this.spread, required this.center, required this.color, required this.backing, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderCircle(spread, center, color, backing);

  @override
  void updateRenderObject(BuildContext context, _RenderCircle renderObject) => renderObject
    ..center = center
    ..color = color
    ..backing = backing
    ..spread = spread;
}

/// Spread in full, it paints as if it weren't there.
class _RenderCircle extends RenderProxyBox {
  _RenderCircle(this._spread, this.center, this._color, this._backing);

  /// How soft the circle's rim is; the wave of colour runs in it and just behind.
  static const _rim = 28.0;

  Offset? Function() center;
  double _spread;
  Color _color;
  Color _backing;
  final _wave = LayerHandle<ShaderMaskLayer>();

  bool get _still => _spread >= 1;

  set spread(double value) {
    if (value == _spread) return;
    final was = _still;
    _spread = value;
    if (was != _still) markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  set color(Color value) {
    if (value == _color) return;
    _color = value;
    if (!_still) markNeedsPaint();
  }

  set backing(Color value) {
    if (value == _backing) return;
    _backing = value;
    if (!_still) markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => child != null && !_still;

  @override
  void dispose() {
    _wave.layer = null;
    super.dispose();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    if (_still) {
      layer = null;
      _wave.layer = null;
      context.paintChild(child, offset);
      return;
    }
    final box = Offset.zero & size;
    final c = center() ?? Offset(0, size.height / 2);
    // Far enough to pass the farthest corner, the wave behind the rim too.
    final far = [box.topLeft, box.topRight, box.bottomLeft, box.bottomRight].map((p) => (p - c).distance).reduce(math.max);
    final r = math.max(1.0, (far + 2 * _rim) * _spread);
    double at(double d) => (d / r).clamp(0.0, 1.0);
    const white = Color(0xFFFFFFFF), clear = Color(0x00FFFFFF);
    final mask = (layer is ShaderMaskLayer ? layer! as ShaderMaskLayer : ShaderMaskLayer())
      ..shader = ui.Gradient.radial(c, r, const [white, white, clear], [0, at(r - _rim), 1])
      ..maskRect = offset & size
      ..blendMode = BlendMode.dstIn;
    final tint = _color.withValues(alpha: _color.a * 0.75);
    final none = tint.withValues(alpha: 0);
    final wave = (_wave.layer ??= ShaderMaskLayer())
      ..shader = ui.Gradient.radial(c, r, [none, none, tint, tint], [0, at(r - 2 * _rim), at(r - 0.6 * _rim), 1])
      ..maskRect = offset & size
      ..blendMode = BlendMode.srcATop;
    layer = mask;
    context.pushLayer(
      mask,
      (context, offset) {
        context.canvas.drawRect(offset & size, Paint()..color = _backing);
        context.pushLayer(wave, (context, offset) => context.paintChild(child, offset), offset);
      },
      offset,
    );
  }
}

/// Picks a space from the rail; [at] is the line chosen, for a menu beside it.
typedef RailChoice = void Function(ServiceNav space, BuildContext at);

/// The rail: the logo, a line for each space (Home, the services,
/// Administration) and [foot] (the fold button). The open space's icon sits
/// in the knob, the name under every other; too many for the height, the
/// last of them wait under More.
class MenuRail extends StatefulWidget {
  final List<ServiceNav> spaces;

  /// The space open in the panel beside it.
  final String? open;
  final RailChoice onChoose;

  /// Told where the knob is, for the sheet; [knobOffset] is the rail's top
  /// in the sheet's painter (the window's safe area above it).
  final MenuKnob? knob;
  final double knobOffset;

  /// The first showing after signing in: the rail comes in as a drop.
  final Animation<double>? entrance;
  final Widget? foot;

  const MenuRail({
    super.key,
    required this.spaces,
    required this.open,
    required this.onChoose,
    this.knob,
    this.knobOffset = 0,
    this.entrance,
    this.foot,
  });

  @override
  State<MenuRail> createState() => _MenuRailState();
}

class _MenuRailState extends State<MenuRail> with SingleTickerProviderStateMixin {
  late final AnimationController _glide = AnimationController(vsync: this, duration: Motion.slide, value: 1);

  /// The space the knob is gliding from.
  String? _from;

  @override
  void didUpdateWidget(MenuRail old) {
    super.didUpdateWidget(old);
    if (old.open == widget.open) return;
    _from = old.open;
    if (reduceMotion(context) || _from == null || widget.open == null) {
      _glide.value = 1;
    } else {
      _glide.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _glide.dispose();
    super.dispose();
  }

  Future<void> _more(BuildContext at, List<ServiceNav> hidden) async {
    final box = at.findRenderObject()! as RenderBox;
    final overlay = Overlay.of(at).context.findRenderObject()! as RenderBox;
    final where = box.localToGlobal(Offset(box.size.width - 6, 0), ancestor: overlay);
    final chosen = await showMenu<ServiceNav>(
      context: at,
      position: RelativeRect.fromLTRB(where.dx, where.dy, overlay.size.width - where.dx, 0),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      items: [
        for (final s in hidden)
          PopupMenuItem(
            value: s,
            child: Row(children: [
              if (s.art case final art?)
                Art3DIcon(art, size: 22, fallback: s.icon)
              else
                Icon(s.icon, size: 19, color: themeTone(at, s.color)),
              const SizedBox(width: 12),
              Flexible(child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
          ),
      ],
    );
    if (chosen != null && at.mounted) widget.onChoose(chosen, at);
  }

  @override
  Widget build(BuildContext context) {
    final ink = SideInk.of(context);
    final entrance = widget.entrance;
    return LayoutBuilder(builder: (context, constraints) {
      final height = constraints.maxHeight;
      final foot = widget.foot == null ? 18.0 : MenuFrame.foot;
      final room = math.max(0.0, height - MenuFrame.top - foot);
      // As many as fit; the open one always among them.
      final fit = math.max(1, ((room - 2 * MenuFrame.railPad) / MenuFrame.item).floor());
      var shown = widget.spaces;
      var hidden = const <ServiceNav>[];
      if (shown.length > fit) {
        final keep = fit - 1;
        shown = shown.take(keep).toList();
        hidden = widget.spaces.skip(keep).toList();
        final open = hidden.where((s) => s.key == widget.open).firstOrNull;
        if (open != null && shown.isNotEmpty) {
          hidden = [shown.removeLast(), ...hidden.where((s) => s != open)];
          shown.add(open);
        }
      }
      final lines = shown.length + (hidden.isEmpty ? 0 : 1);
      final railHeight = 2 * MenuFrame.railPad + lines * MenuFrame.item;
      final railTop = MenuFrame.top + math.max(0.0, (room - railHeight) / 2);
      final rail = Rect.fromLTWH(MenuFrame.railLeft, railTop, MenuFrame.railWidth, railHeight);
      double lineTop(double i) => railTop + MenuFrame.railPad + i * MenuFrame.item;
      int? indexOf(String? key) {
        final i = shown.indexWhere((s) => s.key == key);
        return i < 0 ? null : i;
      }

      return AnimatedBuilder(
        animation: Listenable.merge([_glide, if (entrance != null) entrance]),
        builder: (context, _) {
          final t = entrance?.value ?? 1;
          final to = indexOf(widget.open);
          final from = indexOf(_from) ?? to;
          final glide = Motion.easeInOut.transform(_glide.value);
          final pos = to == null ? null : lerpDouble(from!.toDouble(), to.toDouble(), glide)!;
          // Gliding, the knob draws in a little, like a drop on the move.
          final squeeze = 1 - 0.16 * math.sin(math.pi * _glide.value);
          final present = pos == null ? 0.0 : _step(t, 0.55, 0.9, Motion.pop);
          final radius = MenuFrame.knob * present * squeeze;
          final knobY = pos == null ? 0.0 : lineTop(pos) + MenuFrame.item / 2;
          final target = to == null ? null : lineTop(to.toDouble()) + MenuFrame.item / 2 + widget.knobOffset;
          widget.knob?.place(knobY + widget.knobOffset, radius, target: target);
          final accent = to == null ? ink.label : themeTone(context, shown[to].color);
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _RailPainter(
                    ink: ink,
                    rail: rail,
                    grow: entrance == null ? 1 : _step(t, 0, 0.55, Curves.linear),
                    knob: Offset(MenuFrame.knobX, knobY),
                    knobRadius: radius,
                    accent: accent,
                  ),
                ),
              ),
              Positioned(
                top: 18,
                left: 0,
                right: 0,
                child: Opacity(
                  opacity: _step(t, 0.1, 0.5),
                  child: Center(child: LogoBeam(markOnly: true, onDark: ink.dark, child: HealthProLogo(height: 40, markOnly: true, onDark: ink.dark))),
                ),
              ),
              for (final (i, space) in shown.indexed)
                Positioned(
                  top: lineTop(i.toDouble()),
                  left: 0,
                  width: MenuFrame.column,
                  height: MenuFrame.item,
                  child: Opacity(
                    opacity: _step(t, 0.45 + 0.05 * i, 0.75 + 0.05 * i),
                    child: _RailLine(
                      icon: space.icon,
                      art: space.art,
                      label: space.railName,
                      tooltip: space.name,
                      color: space.color,
                      badge: space.badge,
                      // How far into the knob: the open one, and those it glides past.
                      raised: pos == null ? 0 : (1 - (pos - i).abs()).clamp(0.0, 1.0) * present,
                      selected: i == to,
                      onTap: (at) => widget.onChoose(space, at),
                    ),
                  ),
                ),
              if (hidden.isNotEmpty)
                Positioned(
                  top: lineTop(shown.length.toDouble()),
                  left: 0,
                  width: MenuFrame.column,
                  height: MenuFrame.item,
                  child: _RailLine(
                    icon: Icons.apps_rounded,
                    label: 'More',
                    tooltip: 'More services',
                    color: ink.label,
                    badge: hidden.fold(0, (sum, s) => sum + s.badge),
                    raised: 0,
                    selected: false,
                    onTap: (at) => _more(at, hidden),
                  ),
                ),
              if (widget.foot != null)
                Positioned(
                  bottom: 18,
                  left: 0,
                  right: 0,
                  child: Opacity(opacity: _step(t, 0.6, 0.95), child: Center(child: widget.foot)),
                ),
            ],
          );
        },
      );
    });
  }
}

/// A space's line in the rail: its icon, its name under it. [raised] (0 to
/// 1) lifts the icon into the knob, where it takes the space's colour and
/// its name gives way (the panel beside it says it, larger).
class _RailLine extends StatefulWidget {
  final IconData icon;

  /// Its 3D icon, in place of [icon].
  final Art3D? art;
  final String label;
  final String tooltip;
  final Color color;
  final int badge;
  final double raised;
  final bool selected;
  final void Function(BuildContext at) onTap;

  const _RailLine({
    required this.icon,
    this.art,
    required this.label,
    required this.tooltip,
    required this.color,
    required this.badge,
    required this.raised,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_RailLine> createState() => _RailLineState();
}

class _RailLineState extends State<_RailLine> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final ink = SideInk.of(context);
    final a = widget.raised;
    final accent = themeTone(context, widget.color);
    final rest = _hover ? ink.labelHover : ink.label;
    final iconColor = Color.lerp(rest, accent, a)!;
    // The 3D icon, a touch larger in the knob; the flat one where there's none.
    final art = widget.art;
    final size = art == null ? 22.0 : lerpDouble(25, 27, a)!;
    final Widget glyph = art == null
        ? Icon(widget.icon, size: size, color: iconColor)
        : Art3DIcon(art, size: size, fallback: widget.icon, fallbackColor: iconColor);
    final x = lerpDouble(MenuFrame.railCenter, MenuFrame.knobX, a)! - size / 2;
    final y = lerpDouble(MenuFrame.item / 2 - 8, MenuFrame.item / 2, a)! - size / 2;
    final still = reduceMotion(context);
    final scale = still ? 1.0 : (_down ? 0.9 : (_hover && a < 0.5 ? 1.12 : 1.0));
    final badge = widget.badge;
    return Semantics(
      button: true,
      selected: widget.selected,
      label: [widget.tooltip, if (badge > 0) '$badge'].join(', '),
      excludeSemantics: true,
      child: Tooltip(
        message: widget.tooltip,
        waitDuration: const Duration(milliseconds: 350),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => setState(() => _down = true),
            onTapCancel: () => setState(() => _down = false),
            onTapUp: (_) => setState(() => _down = false),
            onTap: () => widget.onTap(context),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Under the mouse, a soft well round the icon and its name
                // (not on the open one, raised in the knob).
                Positioned(
                  left: MenuFrame.railLeft + 5,
                  width: MenuFrame.railWidth - 10,
                  top: 3,
                  bottom: 3,
                  child: AnimatedOpacity(
                    opacity: _hover && a < 0.5 ? 1 : 0,
                    duration: Motion.of(context, Motion.hover),
                    curve: Motion.ease,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [ink.hover.withValues(alpha: ink.hover.a * 0.6), ink.hover],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: x,
                  top: y,
                  child: AnimatedScale(
                    scale: scale,
                    duration: Motion.press,
                    curve: Motion.ease,
                    child: Badge(
                      isLabelVisible: badge > 0,
                      backgroundColor: context.brand.accent,
                      label: Text(badge > 99 ? '99+' : '$badge'),
                      offset: const Offset(6, -6),
                      child: glyph,
                    ),
                  ),
                ),
                Positioned(
                  left: MenuFrame.railLeft + 2,
                  width: MenuFrame.railWidth - 4,
                  top: MenuFrame.item / 2 + 8,
                  child: Opacity(
                    opacity: (1 - a * 1.6).clamp(0.0, 1.0),
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: rest,
                        fontSize: 10.5,
                        height: 1.2,
                        fontWeight: _hover ? FontWeight.w700 : FontWeight.w600,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
