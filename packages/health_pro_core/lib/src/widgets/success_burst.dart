import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../sound/ui_sounds.dart';
import '../theme/brand.dart';
import 'motion.dart';

/// That it worked, once, as it shows: a disc of [color] (the theme's success
/// unless given) pops in past its size and settles, its tick draws itself in,
/// a ring ripples out and bits of colour fly off and fade. [size] is the
/// disc's; the ripple and the bits spill past it without taking room. Still,
/// the tick drawn, with Reduce motion.
class SuccessBurst extends StatefulWidget {
  final double size;
  final Color? color;

  const SuccessBurst({super.key, this.size = 64, this.color});

  @override
  State<SuccessBurst> createState() => _SuccessBurstState();
}

class _SuccessBurstState extends State<SuccessBurst> with SingleTickerProviderStateMixin {
  late final AnimationController _play = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _play.value = 1;
    } else if (!_play.isAnimating && _play.value == 0) {
      _play.forward();
    }
  }

  @override
  void dispose() {
    _play.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final color = widget.color ?? brand.success;
    final bits = [color, brand.accent, brand.highlight, Color.lerp(color, Colors.white, 0.45)!];
    return Semantics(
      label: 'Done',
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _play,
          builder: (context, _) => CustomPaint(painter: _BurstPainter(t: _play.value, color: color, bits: bits)),
        ),
      ),
    );
  }
}

class _BurstPainter extends CustomPainter {
  final double t;
  final Color color;
  final List<Color> bits;

  _BurstPainter({required this.t, required this.color, required this.bits});

  /// [t]'s part from [a] to [b], 0 to 1, along [curve].
  static double _seg(double t, double a, double b, [Curve curve = Curves.linear]) => curve.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final r = size.shortestSide / 2;

    // The ripple: a ring leaving the disc, fading as it goes.
    final ripple = _seg(t, 0.3, 1, Curves.easeOutCubic);
    if (ripple > 0 && ripple < 1) {
      canvas.drawCircle(
        centre,
        r * (1 + 0.75 * ripple),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.5, r * 0.12 * (1 - ripple))
          ..color = color.withValues(alpha: 0.45 * (1 - ripple)),
      );
    }

    // The bits: round and square, out round the disc, spinning, fading.
    final fly = _seg(t, 0.32, 0.95, Curves.easeOutCubic);
    final fade = 1 - _seg(t, 0.6, 0.98);
    if (fly > 0 && fade > 0) {
      for (var i = 0; i < 12; i++) {
        final angle = i * math.pi / 6 + (i.isEven ? 0.18 : -0.12);
        final reach = r * (1.15 + 0.55 * fly * (i % 3 == 0 ? 1.15 : (i % 3 == 1 ? 0.85 : 1)));
        final at = centre + Offset(math.cos(angle) * reach, math.sin(angle) * reach);
        final paint = Paint()..color = bits[i % bits.length].withValues(alpha: 0.9 * fade);
        final bit = r * (i.isEven ? 0.13 : 0.1);
        if (i % 3 == 0) {
          canvas.save();
          canvas.translate(at.dx, at.dy);
          canvas.rotate(fly * math.pi * (i.isEven ? 1.4 : -1.4));
          canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: bit * 1.6, height: bit * 1.6), paint);
          canvas.restore();
        } else {
          canvas.drawCircle(at, bit * 0.8, paint);
        }
      }
    }

    // The disc: past its size and back, lit at the top left, glowing under it.
    final pop = _seg(t, 0, 0.42, Curves.easeOutBack);
    if (pop > 0) {
      final disc = r * pop;
      canvas.drawCircle(
        centre.translate(0, r * 0.12),
        disc,
        Paint()
          ..color = color.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
      );
      canvas.drawCircle(
        centre,
        disc,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color.lerp(color, Colors.white, 0.18)!, Color.lerp(color, Colors.black, 0.18)!],
          ).createShader(Rect.fromCircle(center: centre, radius: disc)),
      );
    }

    // The tick, drawn in.
    final tick = _seg(t, 0.28, 0.68, Curves.easeOutCubic);
    if (tick > 0) {
      final w = size.width, h = size.height;
      final path = Path()
        ..moveTo(w * 0.3, h * 0.52)
        ..lineTo(w * 0.44, h * 0.66)
        ..lineTo(w * 0.71, h * 0.38);
      final paint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(2, r * 0.14)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      for (final m in path.computeMetrics()) {
        canvas.drawPath(m.extractPath(0, m.length * tick), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.t != t || old.color != color;
}

/// Says something went through, in the middle of the screen for a moment: a
/// card with a [SuccessBurst], [title] and [message], with the success chime.
/// It lifts in, stays about two seconds and fades; it never takes a tap, so
/// work goes on under it. Still with Reduce motion.
void showSuccessMoment(BuildContext context, {required String title, String? message}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  UiSounds.play(UiSound.success);
  late final OverlayEntry entry;
  entry = OverlayEntry(builder: (_) => _SuccessMoment(title: title, message: message, onDone: () => entry.remove()));
  overlay.insert(entry);
}

class _SuccessMoment extends StatefulWidget {
  final String title;
  final String? message;
  final VoidCallback onDone;

  const _SuccessMoment({required this.title, required this.message, required this.onDone});

  @override
  State<_SuccessMoment> createState() => _SuccessMomentState();
}

class _SuccessMomentState extends State<_SuccessMoment> with SingleTickerProviderStateMixin {
  late final AnimationController _life = AnimationController(vsync: this, duration: const Duration(milliseconds: 2300))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    })
    ..forward();

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final still = reduceMotion(context);
    final card = Container(
      constraints: const BoxConstraints(maxWidth: 340),
      margin: const EdgeInsets.all(24),
      padding: const EdgeInsets.fromLTRB(28, 30, 28, 24),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: brand.glassBorder),
        boxShadow: [
          BoxShadow(color: brand.success.withValues(alpha: 0.18), blurRadius: 40, spreadRadius: -6, offset: const Offset(0, 18)),
          ...brand.cardShadow,
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SuccessBurst(size: 64),
          const SizedBox(height: 20),
          Text(
            widget.title,
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: displayFont, fontSize: 19, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -0.1, color: brand.ink),
          ),
          if (widget.message != null) ...[
            const SizedBox(height: 6),
            Text(widget.message!, textAlign: TextAlign.center, style: TextStyle(fontFamily: brandFont, fontSize: 13.5, height: 1.4, color: brand.muted)),
          ],
        ],
      ),
    );
    return IgnorePointer(
      child: Semantics(
        liveRegion: true,
        child: AnimatedBuilder(
          animation: _life,
          child: Center(child: Material(type: MaterialType.transparency, child: card)),
          builder: (context, child) {
            final t = _life.value;
            // In over the first eighth, out over the last; still: on, then off.
            final double shown = still
                ? (t < 0.92 ? 1.0 : 0.0)
                : (t < 0.12 ? Curves.easeOut.transform(t / 0.12) : 1.0 - Curves.easeIn.transform(((t - 0.84) / 0.16).clamp(0.0, 1.0)));
            final double lift = still ? 0.0 : 14.0 * (1.0 - (t < 0.12 ? Curves.easeOutBack.transform(t / 0.12) : 1.0));
            return Opacity(
              opacity: shown.clamp(0.0, 1.0),
              child: Transform.translate(offset: Offset(0, lift), child: child),
            );
          },
        ),
      ),
    );
  }
}
