import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:health_pro_core/health_pro_core.dart';

/// The Welcome page's way back to the top.

/// A round button low in the corner once the page has scrolled past
/// [showAfter], back to the top; the gold ring round it fills as the page goes
/// down. It fills navy under the mouse.
class BackToTopButton extends StatefulWidget {
  final ScrollController scroll;
  final double showAfter;
  final VoidCallback onPressed;

  const BackToTopButton({super.key, required this.scroll, required this.showAfter, required this.onPressed});

  @override
  State<BackToTopButton> createState() => _BackToTopButtonState();
}

class _BackToTopButtonState extends State<BackToTopButton> {
  bool _hover = false;

  static const _size = 52.0;

  @override
  Widget build(BuildContext context) {
    // On the page's paper in the light; a step above its night in the dark,
    // where the green is the app's orange.
    final brand = context.brand;
    final navy = brand.pick(LightColors.logoNavy, BrandColors.orange), gold = brand.pick(LightColors.logoGold, BrandColors.orange);
    final face = brand.pick(const Color(0xFFFAFCF8), BrandColors.slateNavy);
    final arrow = brand.pick(LightColors.logoNavy, BrandColors.orange);
    final track = brand.pick(const Color(0xFFD5E0CE), const Color(0xFF26314F));
    final quick = Motion.of(context, Motion.card);
    return AnimatedBuilder(
      animation: widget.scroll,
      builder: (context, _) {
        // Nothing known until the page has been laid out once.
        final position = widget.scroll.hasClients && widget.scroll.position.hasContentDimensions ? widget.scroll.position : null;
        final offset = position?.pixels ?? 0;
        final end = position?.maxScrollExtent ?? 0;
        final gone = end <= 0 ? 0.0 : (offset / end).clamp(0.0, 1.0);
        final shown = offset > widget.showAfter;
        return IgnorePointer(
          ignoring: !shown,
          child: AnimatedOpacity(
            opacity: shown ? 1 : 0,
            duration: quick,
            curve: Motion.ease,
            child: AnimatedScale(
              scale: shown ? 1 : 0.6,
              duration: quick,
              curve: Motion.pop,
              child: Tooltip(
                message: 'Back to top',
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  onEnter: (_) => setState(() => _hover = true),
                  onExit: (_) => setState(() => _hover = false),
                  child: GestureDetector(
                    onTap: widget.onPressed,
                    child: AnimatedContainer(
                      duration: Motion.of(context, Motion.hover),
                      curve: Motion.ease,
                      width: _size,
                      height: _size,
                      transform: Matrix4.translationValues(0, _hover && !reduceMotion(context) ? -3 : 0, 0),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _hover ? navy : face,
                        boxShadow: [
                          BoxShadow(color: brand.pick(LightColors.logoNavy.withValues(alpha: _hover ? 0.24 : 0.14), Colors.black.withValues(alpha: 0.45)), blurRadius: 22, offset: const Offset(0, 10)),
                        ],
                      ),
                      child: CustomPaint(
                        painter: _RingPainter(gone, track: track, fill: gold),
                        child: Center(
                          child: Icon(Icons.arrow_upward_rounded, size: 22, color: _hover ? brand.pick(Colors.white, BrandColors.navy) : arrow),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// How far down the page is, as a ring just inside the button's edge.
class _RingPainter extends CustomPainter {
  final double gone;
  final Color track;
  final Color fill;

  const _RingPainter(this.gone, {required this.track, required this.fill});

  @override
  void paint(Canvas canvas, Size size) {
    final ring = (Offset.zero & size).deflate(4);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(ring, 0, 2 * math.pi, false, paint..color = track.withValues(alpha: 0.6));
    if (gone > 0) canvas.drawArc(ring, -math.pi / 2, 2 * math.pi * gone, false, paint..color = fill);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.gone != gone || old.track != track || old.fill != fill;
}
