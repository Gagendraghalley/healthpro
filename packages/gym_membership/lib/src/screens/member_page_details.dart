part of 'members_screens.dart';

// What's behind the three figures under a member's header (visits in 30
// days, the last visit, paid until): the figure is the summary, a tap opens
// the whole of it.

const _dayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _dayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// The page reads a member's latest visits, this many at most.
const _visitsRead = 120;

String _plural(int n, String one, String many) => '$n ${n == 1 ? one : many}';

/// The Bhutan day of [v].
DateTime _visitDay(GymCheckIn v) => BhutanTime.dateOnly(BhutanTime.toBhutan(v.checkedInAt));

/// 'Today', 'Yesterday', '5 days ago'.
String _ago(int days) => days <= 0 ? 'Today' : (days == 1 ? 'Yesterday' : '$days days ago');

/// 'Mon, 28 Dec 2026'.
String _dayTitle(DateTime day) => '${_dayShort[day.weekday - 1]}, ${formatDate(day)}';

/// A membership's state in words, as its chip says it.
String _statusText(GymSubscription s, DateTime today) {
  if (s.isCurrentOn(today)) {
    final left = s.daysLeftOn(today);
    return left == 1 ? 'Last day' : '$left days left';
  }
  if (s.isUpcomingOn(today)) return 'Starts ${formatShortDate(s.startDate!)}';
  return switch (s.status) {
    SubscriptionStatus.pending => 'Waiting for payment',
    SubscriptionStatus.cancelled => 'Cancelled',
    _ => 'Ended',
  };
}

/// How often they come: the last 12 weeks, the days and times they come, and
/// every visit.
class _MemberVisitsDetails extends StatelessWidget {
  final GymMember member;

  /// Their latest, newest first.
  final List<GymCheckIn> visits;
  final DateTime today;

  const _MemberVisitsDetails({required this.member, required this.visits, required this.today});

  static const _times = [(0, 8, 'Early morning, before 8 AM'), (8, 12, 'Morning, 8 AM to noon'), (12, 17, 'Afternoon, noon to 5 PM'), (17, 24, 'Evening, after 5 PM')];

  @override
  Widget build(BuildContext context) {
    final green = themeTone(context, BrandColors.green);
    final days = [for (final v in visits) _visitDay(v)];
    final recent = days.where((d) => BhutanTime.daysBetween(d, today) < 30).length;
    // Twelve 7-day spans, the last ending today.
    final spans = [for (var i = 11; i >= 0; i--) DateTime(today.year, today.month, today.day - 6 - 7 * i)];
    final byDay = [for (var d = 1; d <= 7; d++) (_dayNames[d - 1], days.where((x) => x.weekday == d).length)]
      ..sort((a, b) => b.$2.compareTo(a.$2));
    return DetailsDialog(
      icon: Icons.login_rounded,
      color: BrandColors.green,
      title: 'Visits',
      subtitle: member.fullName,
      children: [
        DetailFacts([
          ('$recent', 'In the last 30 days'),
          ((recent * 7 / 30).toStringAsFixed(1), 'A week, lately'),
          ('${visits.length}', visits.isEmpty ? 'Recorded' : 'Since ${formatShortDate(days.last)}'),
        ]),
        if (visits.length >= _visitsRead)
          DetailNote(icon: Icons.info_outline_rounded, text: 'Counting their latest $_visitsRead visits.', color: context.brand.muted),
        if (visits.isEmpty)
          DetailEmpty('${member.fullName} has no visits yet.')
        else ...[
          const DetailHeading('The last 12 weeks'),
          DetailBars(
            bars: [
              for (final (i, start) in spans.indexed)
                () {
                  final end = DateTime(start.year, start.month, start.day + 6);
                  final n = days.where((d) => !d.isBefore(start) && !d.isAfter(end)).length;
                  return (
                    label: i == 11 ? 'Now' : (i % 3 == 2 ? formatShortDate(start) : ''),
                    tip: '${formatShortDate(start)} to ${formatShortDate(end)}: ${_plural(n, 'visit', 'visits')}',
                    value: n,
                  );
                }(),
            ],
            selected: 11,
            color: green,
            empty: 'No visits in the last 12 weeks.',
          ),
          const DetailHeading('The days they come'),
          for (final (day, n) in byDay)
            if (n > 0)
              DetailShare(icon: Icons.calendar_today_outlined, label: day, value: '$n', share: DetailShare.of(n, visits.length), color: green),
          const DetailHeading('The time they come'),
          for (final (from, to, label) in _times)
            () {
              final n = visits.where((v) {
                final h = BhutanTime.toBhutan(v.checkedInAt).hour;
                return h >= from && h < to;
              }).length;
              return n == 0
                  ? const SizedBox.shrink()
                  : DetailShare(icon: Icons.schedule_rounded, label: label, value: '$n', share: DetailShare.of(n, visits.length), color: green);
            }(),
          DetailHeading('Every visit', trailing: 'Latest first'),
          DetailRows([
            for (final (i, v) in visits.indexed)
              DetailRow(
                leading: CircleAvatar(
                  radius: 17,
                  backgroundColor: green.withValues(alpha: 0.12),
                  child: Icon(Icons.login_rounded, size: 17, color: context.brand.readable(green)),
                ),
                title: _dayTitle(days[i]),
                subtitle: _ago(BhutanTime.daysBetween(days[i], today)),
                value: formatTime(v.checkedInAt),
              ),
          ]),
        ],
      ],
    );
  }
}

/// When they last came: how long ago, the gaps between visits, and the
/// latest days with the gap before each.
class _LastVisitDetails extends StatelessWidget {
  final GymMember member;

  /// Their latest, newest first.
  final List<GymCheckIn> visits;
  final DateTime today;

  /// A package runs today.
  final bool active;
  final String venueId;
  final bool canCheckIn;

  const _LastVisitDetails({
    required this.member,
    required this.visits,
    required this.today,
    required this.active,
    required this.venueId,
    required this.canCheckIn,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final blue = themeTone(context, BrandColors.blue);
    // The days they came, newest first, once each.
    final days = {for (final v in visits) _visitDay(v)}.toList()..sort((a, b) => b.compareTo(a));
    final since = days.isEmpty ? null : BhutanTime.daysBetween(days.first, today);
    final gaps = [for (var i = 0; i + 1 < days.length; i++) BhutanTime.daysBetween(days[i + 1], days[i])];
    final average = gaps.isEmpty ? null : gaps.fold(0, (s, g) => s + g) / gaps.length;
    final lately = [
      for (var i = 0; i < gaps.length; i++)
        if (BhutanTime.daysBetween(days[i], today) < 90) gaps[i],
    ];
    final longest = lately.isEmpty ? null : lately.reduce((a, b) => b > a ? b : a);
    String timesOn(DateTime day) => [
          for (final v in visits.reversed)
            if (_visitDay(v) == day) formatTime(v.checkedInAt),
        ].join(', ');
    return DetailsDialog(
      icon: Icons.schedule_rounded,
      color: BrandColors.blue,
      title: 'Last visit',
      subtitle: member.fullName,
      actions: [
        if (canCheckIn)
          FilledButton(
            onPressed: () {
              final router = GoRouter.of(context);
              Navigator.pop(context);
              router.go(GymRoutes.checkInFor(venueId));
            },
            child: const Text('Open Check-in'),
          ),
      ],
      children: [
        DetailFacts([
          (since == null ? '–' : _ago(since), 'Last came'),
          (average == null ? '–' : 'Every ${average.toStringAsFixed(average < 10 ? 1 : 0)} days', 'On average'),
          (longest == null ? '–' : _plural(longest, 'day', 'days'), 'Longest gap, 90 days'),
        ]),
        if (active && since == null)
          DetailNote(
              icon: Icons.notifications_active_outlined, text: 'Their package runs, but they haven\'t come yet. A WhatsApp message may help.')
        else if (active && since != null && since >= 14)
          DetailNote(
            icon: Icons.notifications_active_outlined,
            text: 'Their package runs, but they haven\'t come in $since days. A WhatsApp message may bring them back.',
          ),
        if (days.isEmpty)
          DetailEmpty('${member.fullName} has no visits yet.')
        else ...[
          const DetailHeading('The last visit'),
          DetailBox([
            DetailLine('Day', _dayTitle(days.first)),
            DetailLine('Time', timesOn(days.first)),
            if (gaps.isNotEmpty) DetailLine('The one before', '${_plural(gaps.first, 'day', 'days')} earlier'),
          ]),
          DetailHeading('The latest days they came', trailing: days.length > 10 ? 'The last 10' : null),
          DetailRows([
            for (var i = 0; i < days.length && i < 10; i++)
              DetailRow(
                leading: CircleAvatar(
                  radius: 17,
                  backgroundColor: blue.withValues(alpha: 0.12),
                  child: Icon(Icons.event_available_rounded, size: 17, color: brand.readable(blue)),
                ),
                title: _dayTitle(days[i]),
                subtitle: timesOn(days[i]),
                value: i < gaps.length ? '${_plural(gaps[i], 'day', 'days')} after' : 'The first here',
                valueNote: i < gaps.length ? 'the one before' : null,
              ),
          ]),
        ],
      ],
    );
  }
}

/// What they've paid for: how long it runs, what it came to, by package,
/// every package (each opens its receipt) and their pauses; Renew or Sell a
/// package.
class _PaidUntilDetails extends StatelessWidget {
  final GymMember member;
  final List<GymSubscription> subs;
  final List<GymPause> pauses;
  final GymPause? pause;
  final DateTime today;
  final DateTime? until;
  final int? daysLeft;
  final MemberStanding standing;

  /// Opens a package's receipt.
  final void Function(String paymentId) onReceipt;

  /// Renews or sells one; null without the right.
  final VoidCallback? onRenew;

  const _PaidUntilDetails({
    required this.member,
    required this.subs,
    required this.pauses,
    required this.pause,
    required this.today,
    required this.until,
    required this.daysLeft,
    required this.standing,
    required this.onReceipt,
    required this.onRenew,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final teal = themeTone(context, BrandColors.green);
    final paid = [for (final s in subs) if (s.status == SubscriptionStatus.active || s.status == SubscriptionStatus.expired) s];
    final all = [...subs]..sort((a, b) => (b.startDate ?? b.requestedAt).compareTo(a.startDate ?? a.requestedAt));
    final total = paid.fold(0, (s, x) => s + x.price);
    final discounts = paid.fold(0, (s, x) => s + x.discount);
    final ended = [for (final s in paid) if (s.endDate != null && s.endDate!.isBefore(today)) s.endDate!]..sort((a, b) => b.compareTo(a));
    final waiting = subs.where((s) => s.isPending).length;
    final renewLabel = standing == MemberStanding.none ? 'Sell a package' : 'Renew';
    void renew() {
      Navigator.pop(context);
      onRenew!();
    }

    return DetailsDialog(
      icon: Icons.event_available_rounded,
      color: BrandColors.green,
      title: 'Paid until',
      subtitle: member.fullName,
      actions: [
        if (onRenew != null)
          WithShortcut(
            keys: gymRenewKey,
            label: renewLabel,
            onPressed: renew,
            child: FilledButton(onPressed: renew, child: ShortcutLabel(renewLabel, gymRenewKey.label)),
          ),
      ],
      children: [
        DetailFacts([
          (until == null ? '–' : formatShortDate(until!), until == null ? 'Nothing paid ahead' : 'Paid until'),
          if (daysLeft != null)
            ('$daysLeft', daysLeft == 1 ? 'Day left' : 'Days left')
          else
            (ended.isEmpty ? '–' : _ago(BhutanTime.daysBetween(ended.first, today)), 'Last one ended'),
          ('${paid.length}', paid.length == 1 ? 'Package bought' : 'Packages bought'),
        ]),
        if (pause != null)
          DetailNote(
            icon: Icons.pause_circle_outline_rounded,
            text: 'Paused ${formatShortDate(pause!.startDate)} to ${formatDate(pause!.endDate)}: those days are added to the end.',
            color: brand.muted,
          ),
        if (waiting > 0) DetailNote(icon: Icons.hourglass_top_rounded, text: '${_plural(waiting, 'package is', 'packages are')} waiting for payment.'),
        if (all.isEmpty)
          DetailEmpty('${member.fullName} has no package yet.')
        else ...[
          if (paid.isNotEmpty) ...[
            const DetailHeading('What they have paid'),
            DetailBox([
              DetailLine('Packages', '${paid.length}'),
              if (discounts > 0) ...[
                DetailLine('At full price', formatNu(total + discounts)),
                DetailLine('Discounts', '- ${formatNu(discounts)}', indent: true),
              ],
              const Divider(height: 14),
              DetailLine('Paid', formatNu(total), bold: true, total: true),
            ]),
            if (detailTotals(paid, (s) => s.planName, (s) => s.price).length > 1) ...[
              const DetailHeading('By package'),
              for (final (plan, sum, n) in detailTotals(paid, (s) => s.planName, (s) => s.price))
                DetailShare(
                  icon: Icons.card_membership_outlined,
                  label: plan,
                  note: _plural(n, 'time', 'times'),
                  value: formatNu(sum),
                  share: DetailShare.of(sum, total),
                  color: teal,
                ),
            ],
          ],
          const DetailHeading('Every package', trailing: 'Latest first'),
          DetailRows([
            for (final s in all)
              DetailRow(
                leading: CircleAvatar(
                  radius: 17,
                  backgroundColor: teal.withValues(alpha: 0.12),
                  child: Icon(Icons.card_membership_outlined, size: 17, color: brand.readable(teal)),
                ),
                title: s.planName,
                subtitle: [
                  s.startDate == null ? 'Not started' : '${formatShortDate(s.startDate!)} to ${formatDate(s.endDate!)}',
                  _statusText(s, today),
                  if (s.paymentId != null) 'Receipt',
                ].join(' · '),
                value: s.price == 0 ? 'Free' : formatNu(s.price),
                valueNote: s.discount > 0 ? '${formatNu(s.discount)} off' : null,
                onTap: s.paymentId == null
                    ? null
                    : () {
                        Navigator.pop(context);
                        onReceipt(s.paymentId!);
                      },
              ),
          ]),
        ],
        if (pauses.isNotEmpty) ...[
          DetailHeading('Pauses', trailing: _plural(pauses.fold(0, (s, p) => s + p.days), 'day', 'days')),
          DetailRows([
            for (final p in pauses)
              DetailRow(
                title: '${formatShortDate(p.startDate)} to ${formatDate(p.endDate)}',
                subtitle: (p.reason ?? '').trim().isEmpty ? null : p.reason!.trim(),
                value: _plural(p.days, 'day', 'days'),
                valueNote: p.coversOn(today) ? 'Now' : null,
              ),
          ]),
        ],
      ],
    );
  }
}
