part of 'shifts_screen.dart';

// What's behind the four numbers on Cash drawers: each is a summary of the
// last 90 days, a tap opens the whole of it.

/// Who opened it.
String _opener(SalesShift s) => (s.openerName ?? '').trim().isEmpty ? 'Not recorded' : s.openerName!.trim();

/// '+Nu 50', '−Nu 20' or 'Exact'.
String _diffText(int? d) => d == null ? '–' : (d == 0 ? 'Exact' : '${d > 0 ? '+' : '−'}${formatNu(d.abs())}');

/// A drawer as a row: who, when, and [value].
DetailRow _drawerRow(SalesShift s, {required String value, String? valueNote, Color? valueColor}) => DetailRow(
      leading: PersonAvatar(name: _opener(s), radius: 17),
      title: _opener(s),
      subtitle: [
        s.closedAt == null ? 'Open since ${formatMoment(s.openedAt)}' : 'Closed ${formatMoment(s.closedAt!)}',
        if ((s.note ?? '').trim().isNotEmpty) '"${s.note!.trim()}"',
      ].join(' · '),
      value: value,
      valueNote: valueNote,
      valueColor: valueColor,
    );

/// The drawers open now: who, since when and what each started with.
class _OpenNowDetails extends StatelessWidget {
  final List<SalesShift> open;

  const _OpenNowDetails({required this.open});

  @override
  Widget build(BuildContext context) {
    final oldest = open.isEmpty ? null : open.reduce((a, b) => a.openedAt.isBefore(b.openedAt) ? a : b);
    final since = [...open]..sort((a, b) => a.openedAt.compareTo(b.openedAt));
    return DetailsDialog(
      icon: Icons.lock_open_rounded,
      color: BrandColors.green,
      title: 'Open now',
      subtitle: 'Cash drawers at the counter',
      children: [
        DetailFacts([
          ('${open.length}', open.length == 1 ? 'Drawer open' : 'Drawers open'),
          (formatNu(open.fold(0, (n, s) => n + s.openingCash)), 'Started with'),
          (oldest == null ? '–' : timeAgo(oldest.openedAt), 'Open the longest'),
        ]),
        if (open.isEmpty)
          const DetailEmpty('No cash drawer is open.')
        else ...[
          if (oldest != null && BhutanTime.daysBetween(BhutanTime.toBhutan(oldest.openedAt), BhutanTime.today()) > 0)
            DetailNote(
              icon: Icons.schedule_rounded,
              text: 'A drawer has been open since before today. Close it with the cash counted.',
              color: context.brand.readable(context.brand.warning),
            ),
          const DetailHeading('Each one', trailing: 'Opened first, first'),
          DetailRows([for (final s in since) _drawerRow(s, value: formatNu(s.openingCash), valueNote: 'to start')]),
        ],
      ],
    );
  }
}

/// The drawers closed in the last 90 days: week by week, who closed them,
/// how the counts came out, and each one.
class _ClosedDetails extends StatelessWidget {
  final List<SalesShift> closed;

  const _ClosedDetails({required this.closed});

  @override
  Widget build(BuildContext context) {
    final blue = themeTone(context, BrandColors.blue);
    final today = BhutanTime.today();
    final monday = DateTime(today.year, today.month, today.day - today.weekday + 1);
    final weeks = [for (var i = 12; i >= 0; i--) DateTime(monday.year, monday.month, monday.day - 7 * i)];
    int inWeek(DateTime start) => closed.where((s) {
          final d = BhutanTime.dateOnly(BhutanTime.toBhutan(s.closedAt!));
          return !d.isBefore(start) && d.isBefore(DateTime(start.year, start.month, start.day + 7));
        }).length;
    final exact = closed.where((s) => s.difference == 0).length;
    final people = detailTotals(closed, _opener, (s) => 1);
    final latest = [...closed]..sort((a, b) => b.closedAt!.compareTo(a.closedAt!));
    return DetailsDialog(
      icon: Icons.lock_outline_rounded,
      color: BrandColors.blue,
      title: 'Closed',
      subtitle: 'The last 90 days',
      children: [
        DetailFacts([
          ('${closed.length}', closed.length == 1 ? 'Drawer closed' : 'Drawers closed'),
          ('$exact', 'Counted exactly'),
          (formatNu(closed.fold(0, (n, s) => n + (s.countedCash ?? 0))), 'Cash counted'),
        ]),
        if (closed.isEmpty)
          const DetailEmpty('No closed cash drawers yet.')
        else ...[
          const DetailHeading('Week by week', trailing: 'This week is the bold one'),
          DetailBars(
            bars: [
              for (final (i, w) in weeks.indexed)
                (
                  label: i == 12 ? 'Now' : (i % 4 == 0 ? formatShortDate(w) : ''),
                  tip: 'Week of ${formatShortDate(w)}: ${detailCount(inWeek(w), 'drawer')}',
                  value: inWeek(w),
                ),
            ],
            selected: 12,
            color: blue,
            empty: 'No drawers closed in the last 13 weeks.',
          ),
          if (people.length > 1) ...[
            const DetailHeading('Who ran them'),
            for (final (who, n, _) in people)
              DetailShare(icon: Icons.person_outline_rounded, label: who, value: '$n', share: DetailShare.of(n, closed.length), color: blue),
          ],
          const DetailHeading('Each one', trailing: 'Counted · against expected'),
          DetailRows([
            for (final s in latest)
              _drawerRow(s,
                  value: formatNu(s.countedCash ?? 0),
                  valueNote: _diffText(s.difference),
                  valueColor: (s.difference ?? 0) < 0 ? context.brand.readable(context.brand.danger) : null),
          ]),
        ],
      ],
    );
  }
}

/// The drawers whose count came out [short] (or over): by how much, whose,
/// and each one, the largest first.
class _DifferenceDetails extends StatelessWidget {
  final List<SalesShift> drawers;
  final bool short;

  const _DifferenceDetails({required this.drawers, required this.short});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final color = short ? BrandColors.red : BrandColors.green;
    final tone = themeTone(context, color);
    int amount(SalesShift s) => (s.difference ?? 0).abs();
    final total = drawers.fold(0, (n, s) => n + amount(s));
    final ranked = [...drawers]..sort((a, b) => amount(b).compareTo(amount(a)));
    final people = detailTotals(drawers, _opener, amount);
    return DetailsDialog(
      icon: short ? Icons.error_outline_rounded : Icons.add_circle_outline_rounded,
      color: color,
      title: short ? 'Short' : 'Over',
      subtitle: short ? 'Counted less than expected, the last 90 days' : 'Counted more than expected, the last 90 days',
      children: [
        DetailFacts([
          (formatNu(total), short ? 'Short in all' : 'Over in all'),
          ('${drawers.length}', drawers.length == 1 ? 'Drawer' : 'Drawers'),
          (ranked.isEmpty ? '–' : formatNu(amount(ranked.first)), 'The largest'),
        ]),
        if (drawers.isEmpty)
          DetailEmpty(short ? 'No drawer came out short.' : 'No drawer came out over.')
        else ...[
          if (people.length > 1) ...[
            const DetailHeading('Whose drawers', trailing: 'By the amount'),
            for (final (who, n, count) in people)
              DetailShare(
                icon: Icons.person_outline_rounded,
                label: who,
                note: detailCount(count, 'drawer'),
                value: formatNu(n),
                share: DetailShare.of(n, total),
                color: tone,
              ),
          ],
          const DetailHeading('Each one', trailing: 'The largest first'),
          DetailRows([
            for (final s in ranked)
              _drawerRow(s,
                  value: _diffText(s.difference),
                  valueNote: 'expected ${formatNu(s.expectedCash ?? 0)}',
                  valueColor: short ? brand.readable(brand.danger) : brand.readable(brand.success)),
          ]),
        ],
      ],
    );
  }
}
