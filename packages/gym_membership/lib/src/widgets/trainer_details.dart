import 'package:flutter/material.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/trainers.dart';

// What's behind a trainer's numbers, for the service's staff (one service) and
// for the trainer (every service they train at): the days they came, and
// their members.

/// Where a trainer works, for [TrainerDaysDetails]: the service's name
/// ([place], null when it's the only one), their arrivals and weekly times.
typedef TrainerWork = ({String? place, List<DateTime> attendance, List<TrainerSlot> slots});

/// A trainer's member, for [TrainerMembersDetails]; [onTap] opens their page.
typedef TrainerMemberRow = ({String name, String? code, String? place, DateTime since, VoidCallback? onTap});

/// The days a trainer came in the last 30: day by day, their weekly times and
/// how often they came for them, and every arrival.
class TrainerDaysDetails extends StatelessWidget {
  final String subtitle;
  final List<TrainerWork> work;

  const TrainerDaysDetails({super.key, required this.subtitle, required this.work});

  @override
  Widget build(BuildContext context) {
    final blue = themeTone(context, BrandColors.blue);
    final today = BhutanTime.today();
    final days = [for (var i = 29; i >= 0; i--) DateTime(today.year, today.month, today.day - i)];
    // Each place's days, and every arrival (one a day a place), the latest first.
    final came = [for (final w in work) uniqueTrainerAttendanceDays(w.attendance).toSet()];
    final arrivals = [
      for (final w in work)
        for (final at in uniqueTrainerAttendanceEntries(w.attendance)) (place: w.place, at: at),
    ]..sort((a, b) => b.at.compareTo(a.at));
    final inMonth = days.where((d) => came.any((c) => c.contains(d))).toList();
    final slots = [
      for (final (i, w) in work.indexed)
        for (final s in w.slots.where((s) => s.here)) (place: w.place, slot: s, came: came[i]),
    ]..sort((a, b) => (a.slot.weekday * 1440 + a.slot.starts).compareTo(b.slot.weekday * 1440 + b.slot.starts));
    String places(DateTime d) => [for (final (i, w) in work.indexed) if (came[i].contains(d)) w.place].nonNulls.join(', ');
    return DetailsDialog(
      icon: Icons.event_available_rounded,
      color: BrandColors.blue,
      title: 'Days attended',
      subtitle: subtitle,
      children: [
        DetailFacts([
          ('${inMonth.length} / 30', 'Days in the last 30'),
          ('${slots.length}', slots.length == 1 ? 'Time a week' : 'Times a week'),
          (arrivals.isEmpty ? '–' : timeAgo(arrivals.first.at), 'Last arrival'),
        ]),
        const DetailHeading('The last 30 days', trailing: 'Today is the bold one'),
        DetailBars(
          bars: [
            for (final (i, d) in days.indexed)
              (
                label: i == 29 ? 'Today' : (i % 7 == 1 ? formatShortDate(d) : ''),
                tip: '${weekdayName(d.weekday)} ${formatShortDate(d)}: '
                    '${came.any((c) => c.contains(d)) ? ['came', if (work.length > 1) 'to ${places(d)}'].join(' ') : 'not in'}',
                value: came.where((c) => c.contains(d)).length,
              ),
          ],
          selected: 29,
          color: blue,
          empty: 'No arrivals in the last 30 days.',
        ),
        if (slots.isNotEmpty) ...[
          const DetailHeading('Their weekly times', trailing: 'Came on that day, last 30 days'),
          DetailRows([
            for (final s in slots)
              () {
                final due = days.where((d) => d.weekday == s.slot.weekday).toList();
                final n = due.where(s.came.contains).length;
                return DetailRow(
                  title: '${weekdayName(s.slot.weekday)} ${s.slot.time}',
                  subtitle: s.place,
                  value: '$n of ${due.length}',
                  valueColor: n == due.length ? context.brand.readable(context.brand.success) : null,
                );
              }(),
          ]),
        ],
        const DetailHeading('Every arrival', trailing: 'Latest first'),
        if (arrivals.isEmpty)
          const DetailEmpty('No arrivals yet. Scan their QR code at Check-in when they arrive.')
        else
          DetailRows([
            for (final a in arrivals)
              DetailRow(
                title: '${weekdayName(BhutanTime.toBhutan(a.at).weekday)} ${formatDate(BhutanTime.toBhutan(a.at))}',
                subtitle: a.place,
                value: formatTime(a.at),
                valueNote: timeAgo(a.at),
              ),
          ]),
      ],
    );
  }
}

/// A trainer's members now: how long with them, by service, and each of them.
class TrainerMembersDetails extends StatelessWidget {
  final String subtitle;

  /// Null while they're read.
  final List<TrainerMemberRow>? members;

  const TrainerMembersDetails({super.key, required this.subtitle, required this.members});

  @override
  Widget build(BuildContext context) {
    final green = themeTone(context, BrandColors.green);
    final list = [...?members]..sort((a, b) => b.since.compareTo(a.since));
    final today = BhutanTime.today();
    final recent = list.where((m) => BhutanTime.daysBetween(BhutanTime.toBhutan(m.since), today) < 30).length;
    final places = detailTotals(list.where((m) => m.place != null), (m) => m.place!, (m) => 1);
    return DetailsDialog(
      icon: Icons.groups_rounded,
      color: BrandColors.green,
      title: 'Members',
      subtitle: subtitle,
      children: [
        DetailFacts([
          (members == null ? '…' : '${list.length}', list.length == 1 ? 'Member now' : 'Members now'),
          (members == null ? '…' : '$recent', 'New in 30 days'),
          (list.isEmpty ? '–' : formatShortDate(BhutanTime.toBhutan(list.last.since)), 'Longest, since'),
        ]),
        if (members == null)
          const Padding(padding: EdgeInsets.only(top: 16), child: LoadingSkeleton.rows())
        else if (list.isEmpty)
          const DetailEmpty('No members with them now. A member\'s trainer is set on the member\'s page.')
        else ...[
          if (places.length > 1) ...[
            const DetailHeading('By service'),
            for (final (place, n, _) in places)
              DetailShare(icon: Icons.storefront_outlined, label: place, value: '$n', share: DetailShare.of(n, list.length), color: green),
          ],
          const DetailHeading('Every member', trailing: 'Newest first'),
          DetailRows([
            for (final m in list)
              DetailRow(
                leading: PersonAvatar(name: m.name, radius: 17),
                title: m.name,
                subtitle: [if (m.code != null) m.code!, if (m.place != null) m.place!].join(' · '),
                value: 'since ${formatShortDate(BhutanTime.toBhutan(m.since))}',
                valueNote: _withThem(BhutanTime.daysBetween(BhutanTime.toBhutan(m.since), today)),
                onTap: m.onTap,
              ),
          ]),
        ],
      ],
    );
  }

  /// '3 days', '5 weeks', '4 months'.
  static String _withThem(int days) => days < 14
      ? detailCount(days, 'day')
      : days < 60
          ? detailCount(days ~/ 7, 'week')
          : detailCount(days ~/ 30, 'month');
}
