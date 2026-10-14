import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';

/// A court's lines, seen from above and lying across: a football or futsal
/// pitch, a basketball court or a badminton court, by [sport] (any other: a
/// pitch). Fills its box; decoration only.
class CourtLines extends StatelessWidget {
  final String? sport;
  final Color color;
  final double strokeWidth;

  const CourtLines({super.key, this.sport, this.color = const Color(0x2EFFFFFF), this.strokeWidth = 2});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(painter: _CourtPainter(sport: sport, color: color, strokeWidth: strokeWidth)),
    );
  }
}

class _CourtPainter extends CustomPainter {
  final String? sport;
  final Color color;
  final double strokeWidth;

  const _CourtPainter({required this.sport, required this.color, required this.strokeWidth});

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    final dot = Paint()..color = color;
    final r = Offset.zero & size;
    final w = r.width;
    final h = r.height;
    final c = r.center;

    canvas.drawRect(r.deflate(strokeWidth / 2), line);
    switch (sport) {
      case Sport.basketball:
        canvas.drawLine(Offset(c.dx, 0), Offset(c.dx, h), line);
        canvas.drawCircle(c, h * 0.14, line);
        for (final left in [true, false]) {
          final keyWidth = w * 0.19;
          final keyHeight = h * 0.34;
          final x = left ? 0.0 : w - keyWidth;
          canvas.drawRect(Rect.fromLTWH(x, c.dy - keyHeight / 2, keyWidth, keyHeight), line);
          final keyEnd = Offset(left ? keyWidth : w - keyWidth, c.dy);
          canvas.drawArc(Rect.fromCircle(center: keyEnd, radius: keyHeight / 2), left ? -math.pi / 2 : math.pi / 2,
              math.pi, false, line);
          // The three-point line: straight from the baseline, then the arc.
          final basket = Offset(left ? w * 0.055 : w - w * 0.055, c.dy);
          final radius = h * 0.43;
          const sweep = 1.22; // radians either side of straight out
          final start = left ? -sweep : math.pi - sweep;
          canvas.drawArc(Rect.fromCircle(center: basket, radius: radius), start, sweep * 2, false, line);
          final y1 = basket.dy - radius * math.sin(sweep);
          final y2 = basket.dy + radius * math.sin(sweep);
          final x1 = basket.dx + (left ? 1 : -1) * radius * math.cos(sweep);
          final edge = left ? 0.0 : w;
          canvas.drawLine(Offset(edge, y1), Offset(x1, y1), line);
          canvas.drawLine(Offset(edge, y2), Offset(x1, y2), line);
          canvas.drawCircle(basket, strokeWidth * 2, dot);
        }
      case Sport.badminton:
        final inset = h * 0.075;
        canvas.drawLine(Offset(0, inset), Offset(w, inset), line);
        canvas.drawLine(Offset(0, h - inset), Offset(w, h - inset), line);
        canvas.drawLine(Offset(c.dx, -strokeWidth), Offset(c.dx, h + strokeWidth), line..strokeWidth = strokeWidth * 2);
        line.strokeWidth = strokeWidth;
        final short = w * 0.15;
        final long = w * 0.055;
        for (final x in [c.dx - short, c.dx + short, long, w - long]) {
          canvas.drawLine(Offset(x, 0), Offset(x, h), line);
        }
        canvas.drawLine(Offset(0, c.dy), Offset(c.dx - short, c.dy), line);
        canvas.drawLine(Offset(c.dx + short, c.dy), Offset(w, c.dy), line);
      default: // football, futsal and the rest: a pitch
        canvas.drawLine(Offset(c.dx, 0), Offset(c.dx, h), line);
        canvas.drawCircle(c, h * 0.17, line);
        canvas.drawCircle(c, strokeWidth * 1.6, dot);
        for (final left in [true, false]) {
          final boxWidth = w * 0.15;
          final boxHeight = h * 0.56;
          final goalWidth = w * 0.055;
          final goalHeight = h * 0.27;
          canvas.drawRect(Rect.fromLTWH(left ? 0 : w - boxWidth, c.dy - boxHeight / 2, boxWidth, boxHeight), line);
          canvas.drawRect(Rect.fromLTWH(left ? 0 : w - goalWidth, c.dy - goalHeight / 2, goalWidth, goalHeight), line);
          final spot = Offset(left ? w * 0.105 : w - w * 0.105, c.dy);
          canvas.drawCircle(spot, strokeWidth * 1.4, dot);
          // The arc outside the box.
          canvas.save();
          canvas.clipRect(left ? Rect.fromLTRB(boxWidth, 0, w, h) : Rect.fromLTRB(0, 0, w - boxWidth, h));
          canvas.drawCircle(spot, h * 0.17, line);
          canvas.restore();
        }
    }
  }

  @override
  bool shouldRepaint(_CourtPainter oldDelegate) =>
      oldDelegate.sport != sport || oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
}
