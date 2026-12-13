import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../theme/brand.dart';
import '../widgets/motion.dart';

/// A sign-in code typed on a dial, as a safe's: the digits 0 to 9 round its
/// face spin (blurred while fast) to bring each digit typed under the pointer
/// at its top, that digit big in its middle (a faint 0 before any), and a
/// segment of the ring round it lights for each. Hidden, it spins a whole turn
/// back to 0 for each and a dot shows in the middle. Refused, it turns red. In
/// the theme's colours. CodeBoxes on a card shows it over its boxes.
class CodeDial extends StatefulWidget {
  /// The digits typed so far.
  final String text;

  /// How many digits the code has: a segment of the ring each.
  final int length;

  /// A dot in the middle, and the dial back to 0 for each digit.
  final bool hidden;

  /// Waiting for a digit: the next segment shows faintly.
  final bool focused;
  final bool refused;
  final double size;

  const CodeDial({
    super.key,
    required this.text,
    required this.length,
    required this.size,
    this.hidden = false,
    this.focused = false,
    this.refused = false,
  });

  @override
  State<CodeDial> createState() => _CodeDialState();
}

class _CodeDialState extends State<CodeDial> with TickerProviderStateMixin {
  static const _step = math.pi * 2 / 10;

  /// The face turning to the digit typed.
  late final AnimationController _spin = AnimationController(vsync: this, duration: Motion.slide, value: 1);

  /// The ring's segments lighting up.
  late final AnimationController _fill = AnimationController(vsync: this, duration: Motion.card, value: 1);

  /// The face's turn, clockwise in radians, from and to.
  double _from = 0, _to = 0;

  /// How many segments are lit, from and to.
  double _fillFrom = 0, _fillTo = 0;

  double get _angle => lerpDouble(_from, _to, Motion.ease.transform(_spin.value))!;
  double get _filled => lerpDouble(_fillFrom, _fillTo, Motion.ease.transform(_fill.value))!;

  /// Blurred while it whirls on to a new digit, sharp as it settles.
  double get _blur => _spin.value < 1 && _to - _from > math.pi ? 2.0 * math.pow(1 - _spin.value, 2) : 0.0;

  /// The turn that puts the last digit of [text] under the pointer (0 while hidden).
  double _restFor(String text) => text.isEmpty || widget.hidden ? 0 : -(int.tryParse(text[text.length - 1]) ?? 0) * _step;

  @override
  void initState() {
    super.initState();
    _from = _to = _restFor(widget.text);
    _fillFrom = _fillTo = widget.text.length.toDouble();
  }

  @override
  void didUpdateWidget(CodeDial old) {
    super.didUpdateWidget(old);
    final text = widget.text;
    if (text == old.text && widget.hidden == old.hidden) return;
    final now = _angle;
    var turn = (_restFor(text) - now) % (math.pi * 2);
    if (text.length > old.text.length) {
      // A whole turn and on to the new digit, as a safe's dial is spun.
      turn += math.pi * 2;
    } else if (turn > math.pi) {
      // Back the short way (a digit taken off, or the code hidden).
      turn -= math.pi * 2;
    }
    _from = now;
    _to = now + turn;
    _spin.duration = Motion.of(context, text.length > old.text.length ? Motion.slide : Motion.card);
    _spin.forward(from: 0);
    _fillFrom = _filled;
    _fillTo = text.length.toDouble();
    _fill.duration = Motion.of(context, Motion.card);
    _fill.forward(from: 0);
  }

  @override
  void dispose() {
    _spin.dispose();
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final mood = widget.refused ? brand.danger : brand.accent;
    final size = widget.size;
    final text = widget.text;
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: mood),
      duration: Motion.of(context, Motion.card),
      builder: (context, tint, _) => AnimatedBuilder(
        animation: Listenable.merge([_spin, _fill]),
        builder: (context, _) {
          final colour = tint ?? mood;
          return SizedBox.square(
            dimension: size,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                CustomPaint(
                  size: Size.square(size),
                  painter: _DialPainter(
                    angle: _angle,
                    blur: _blur,
                    filled: _filled,
                    next: widget.focused ? text.length : -1,
                    length: widget.length,
                    full: text.length >= widget.length,
                    lit: !widget.hidden || text.isEmpty,
                    tint: colour,
                    card: brand.card,
                    ink: brand.ink,
                    muted: brand.muted,
                    edge: brand.fieldBorder,
                    light: brand.isLight,
                  ),
                ),
                // The last digit big in the middle (a dot when hidden, a faint 0 before any),
                // popping in as it's typed.
                AnimatedSwitcher(
                  duration: Motion.of(context, Motion.dropdown),
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: ScaleTransition(
                      scale: Tween(begin: 0.5, end: 1.0).animate(CurvedAnimation(parent: a, curve: Motion.pop)),
                      child: child,
                    ),
                  ),
                  child: Text(
                    text.isEmpty ? '0' : (widget.hidden ? '•' : text[text.length - 1]),
                    key: ValueKey('${text.length} ${widget.hidden}'),
                    style: TextStyle(
                      fontFamily: brandFont,
                      fontSize: size * 0.21,
                      height: 1,
                      fontWeight: FontWeight.w800,
                      color: text.isEmpty
                          ? brand.muted.withValues(alpha: 0.4)
                          : widget.refused
                              ? colour
                              : brand.ink,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The dial: its shadow, face, ticks and digits (turned by [angle]), the
/// ring of [length] segments with the pointer at its top, and the hub.
class _DialPainter extends CustomPainter {
  final double angle, blur, filled;
  final int next, length;
  final bool full, light;

  /// The digit under the pointer lit (not while the code is hidden).
  final bool lit;
  final Color tint, card, ink, muted, edge;

  const _DialPainter({
    required this.angle,
    required this.blur,
    required this.filled,
    required this.next,
    required this.length,
    required this.full,
    required this.lit,
    required this.tint,
    required this.card,
    required this.ink,
    required this.muted,
    required this.edge,
    required this.light,
  });

  /// How far [a] (clockwise from the top) is from the top, 0 to pi.
  static double _offTop(double a) {
    var x = a % (math.pi * 2);
    if (x > math.pi) x -= math.pi * 2;
    return x.abs();
  }

  static Offset _dir(double a) => Offset(math.sin(a), -math.cos(a));

  Paint _stroke(Color colour, double width, [double glow = 0]) => Paint()
    ..color = colour
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..maskFilter = glow > 0 ? MaskFilter.blur(BlurStyle.normal, glow) : null;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final ringR = r - 3;
    final faceR = r - 10;
    final hub = r * 0.35;

    // The face, lifted off the card: a soft drop under it, lighter in its
    // middle with a sheen across its top, and a fine bevel inside its edge.
    canvas.drawCircle(
      c + const Offset(0, 5),
      faceR,
      Paint()
        ..color = light ? const Color(0x1F0C1C18) : const Color(0x73000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
    final faceRect = Rect.fromCircle(center: c, radius: faceR);
    canvas.drawCircle(
      c,
      faceR,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.3),
          colors: [card, Color.alphaBlend(ink.withValues(alpha: light ? 0.05 : 0.09), card)],
          stops: const [0.45, 1],
        ).createShader(faceRect),
    );
    canvas.drawCircle(
      c,
      faceR,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.center,
          colors: [Colors.white.withValues(alpha: light ? 0.7 : 0.06), Colors.white.withValues(alpha: 0)],
        ).createShader(faceRect),
    );
    canvas.drawCircle(c, faceR, _stroke(edge, 1));
    canvas.drawCircle(c, faceR - 1.5, _stroke(Colors.white.withValues(alpha: light ? 0.9 : 0.05), 1));

    // Ticks round the face, longer at each digit, turning with it.
    for (var i = 0; i < 60; i++) {
      final major = i % 6 == 0;
      final d = _dir(angle + i * math.pi * 2 / 60);
      canvas.drawLine(
        c + d * (faceR - 3),
        c + d * (faceR - (major ? 10 : 6)),
        Paint()
          ..color = ink.withValues(alpha: major ? 0.38 : 0.15)
          ..strokeWidth = major ? 1.4 : 0.9
          ..strokeCap = StrokeCap.round,
      );
    }

    // The digits, upright to the middle, the one under the pointer lit.
    final digitR = faceR - 19;
    for (var n = 0; n < 10; n++) {
      final a = angle + n * (math.pi * 2 / 10);
      final lit = this.lit ? (1 - _offTop(a) / (math.pi * 2 / 10 * 0.6)).clamp(0.0, 1.0) : 0.0;
      final colour = Color.lerp(muted.withValues(alpha: 0.85), tint, lit)!;
      final style = TextStyle(
        fontFamily: brandFont,
        fontSize: r * 0.18 * (1 + 0.12 * lit),
        height: 1,
        fontWeight: lit > 0.5 ? FontWeight.w800 : FontWeight.w600,
        color: blur > 0.05 ? null : colour,
        foreground: blur > 0.05 ? (Paint()..color = colour..maskFilter = MaskFilter.blur(BlurStyle.normal, blur)) : null,
      );
      final tp = TextPainter(text: TextSpan(text: '$n', style: style), textDirection: TextDirection.ltr)..layout();
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(a);
      canvas.translate(0, -digitR);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }

    // The ring: a segment for each digit, lit as it's typed (glowing once
    // they all are), the next one showing faintly.
    final ring = Rect.fromCircle(center: c, radius: ringR);
    final span = math.pi * 2 / length;
    const gap = 0.2;
    for (var i = 0; i < length; i++) {
      final start = -math.pi / 2 + i * span + gap / 2;
      final sweep = span - gap;
      canvas.drawArc(ring, start, sweep, false, _stroke(ink.withValues(alpha: light ? 0.07 : 0.12), 3.5));
      final part = (filled - i).clamp(0.0, 1.0);
      if (part > 0) {
        canvas.drawArc(ring, start, sweep * part, false, _stroke(tint.withValues(alpha: full ? 0.45 : 0.25), 5, 4));
        canvas.drawArc(ring, start, sweep * part, false, _stroke(tint, 3.5));
      } else if (i == next) {
        canvas.drawArc(ring, start, sweep, false, _stroke(tint.withValues(alpha: 0.25), 3.5));
      }
    }

    // The pointer over the ring's top.
    final pointer = Path()
      ..moveTo(c.dx - 5, c.dy - r - 2)
      ..lineTo(c.dx + 5, c.dy - r - 2)
      ..lineTo(c.dx, c.dy - ringR + 4)
      ..close();
    canvas.drawPath(pointer, Paint()..color = tint.withValues(alpha: 0.35)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    canvas.drawPath(pointer, Paint()..color = tint);

    // The hub, set into the face (shaded at its top, as a well), a little of
    // the ring's colour in it, its edge in the ring's colour.
    final hubRect = Rect.fromCircle(center: c, radius: hub);
    canvas.drawCircle(
      c,
      hub,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.alphaBlend(tint.withValues(alpha: 0.05), Color.alphaBlend(ink.withValues(alpha: light ? 0.06 : 0.16), card)),
            Color.alphaBlend(tint.withValues(alpha: 0.08), card),
          ],
        ).createShader(hubRect),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(hubRect));
    canvas.drawCircle(c + const Offset(0, 3), hub + 3, _stroke(ink.withValues(alpha: light ? 0.08 : 0.3), 5, 3));
    canvas.restore();
    canvas.drawCircle(c, hub, _stroke(tint.withValues(alpha: 0.5), 1.2));
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.angle != angle ||
      old.blur != blur ||
      old.filled != filled ||
      old.next != next ||
      old.length != length ||
      old.full != full ||
      old.lit != lit ||
      old.light != light ||
      old.tint != tint ||
      old.card != card ||
      old.ink != ink ||
      old.muted != muted ||
      old.edge != edge;
}
