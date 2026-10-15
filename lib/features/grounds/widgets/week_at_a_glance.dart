import 'package:flutter/material.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/models/ground.dart';
import 'time_slots_editor.dart';

/// The week at a glance, as the timings stand before they're saved: each
/// day, Monday first, a bar across its 24 hours with its times on it (hours
/// two times share, deeper), then what the week can take with every time
/// booked ([priceOf] each). Gaps, late nights and overlaps show at once.
class WeekAtAGlance extends StatelessWidget {
  final Map<int, List<TimeSlot>> slots;
  final int Function(TimeSlot slot) priceOf;

  const WeekAtAGlance({super.key, required this.slots, required this.priceOf});

  static const _labelWidth = 40.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final overlap = p.status(StatusTone.pending).foreground;
    final upTo = slots.values.expand((day) => day).fold(0, (sum, slot) => sum + priceOf(slot));

    Widget legend(Color color, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
            ),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(color: p.muted, fontSize: 12.5)),
          ],
        );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(AppStrings.weekAtAGlance, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: Space.md),
            ExcludeSemantics(
              child: Column(
                children: [
                  for (final day in TimeSlotsEditor.week)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          SizedBox(
                            width: _labelWidth,
                            child: Text(
                              AppStrings.weekdayName(day),
                              style: TextStyle(
                                color: (slots[day] ?? const []).isEmpty ? p.muted : p.inkSoft,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Expanded(
                            child: SizedBox(
                              height: 14,
                              child: CustomPaint(
                                painter: _DayBarPainter(
                                  slots: slots[day] ?? const [],
                                  track: p.surfaceSunken,
                                  tick: p.line,
                                  fill: p.brand,
                                  overlap: overlap,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  // The hours under the bars: midnight, 6 am, noon, 6 pm, midnight.
                  Row(
                    children: [
                      const SizedBox(width: _labelWidth),
                      Expanded(
                        child: SizedBox(
                          height: 16,
                          child: Stack(
                            children: [
                              for (final h in const [0, 6, 12, 18, 24])
                                Align(
                                  alignment: Alignment(h / 12 - 1, 0),
                                  child: Text(AppStrings.hourLabel(h), style: TextStyle(color: p.muted, fontSize: 11.5)),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.md),
            Wrap(
              spacing: Space.md,
              runSpacing: Space.xs,
              children: [legend(p.brand, AppStrings.glanceBookable), legend(overlap, AppStrings.glanceOverlap)],
            ),
            const Divider(height: Space.xxl),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.payments_outlined, size: 20, color: p.brand),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    AppStrings.weekUpTo(upTo),
                    style: TextStyle(color: p.inkSoft, fontWeight: FontWeight.w600, height: 1.35),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A day's 24 hours as a rounded track, faint lines at 6 am, noon and 6 pm,
/// each time a bar of [fill] across its hours, and the hours two times
/// share in [overlap] over them.
class _DayBarPainter extends CustomPainter {
  final List<TimeSlot> slots;
  final Color track;
  final Color tick;
  final Color fill;
  final Color overlap;

  const _DayBarPainter({
    required this.slots,
    required this.track,
    required this.tick,
    required this.fill,
    required this.overlap,
  });

  @override
  void paint(Canvas canvas, Size size) {
    double x(int hour) => size.width * hour / 24;
    final full = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2));
    canvas.drawRRect(full, Paint()..color = track);
    canvas.save();
    canvas.clipRRect(full);
    final line = Paint()
      ..color = tick
      ..strokeWidth = 1;
    for (final h in const [6, 12, 18]) {
      canvas.drawLine(Offset(x(h), 0), Offset(x(h), size.height), line);
    }
    void bar(int from, int to, Color color) => canvas.drawRRect(
          RRect.fromLTRBR(x(from) + 1, 0, x(to) - 1, size.height, const Radius.circular(4)),
          Paint()..color = color,
        );
    for (final slot in slots) {
      bar(slot.startHour, slot.endHour, fill);
    }
    // Hours more than one time covers, in runs.
    final cover = List.filled(24, 0);
    for (final slot in slots) {
      for (var h = slot.startHour; h < slot.endHour; h++) {
        cover[h]++;
      }
    }
    for (var h = 0; h < 24;) {
      if (cover[h] < 2) {
        h++;
        continue;
      }
      var end = h;
      while (end < 24 && cover[end] > 1) {
        end++;
      }
      bar(h, end, overlap);
      h = end;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DayBarPainter oldDelegate) =>
      oldDelegate.slots != slots ||
      oldDelegate.track != track ||
      oldDelegate.tick != tick ||
      oldDelegate.fill != fill ||
      oldDelegate.overlap != overlap;
}
