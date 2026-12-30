part of 'my_gyms_screen.dart';

// What's behind the four numbers on My gym: each is a summary, a tap opens the
// whole of it. A service's row opens it here.

/// Leaves the details for [route].
VoidCallback _goTo(BuildContext context, String route) => () {
      final router = GoRouter.of(context);
      Navigator.pop(context);
      router.go(route);
    };

/// Where their membership stands at [g] today.
String _standing(MyGym g, DateTime today) => g.isPausedOn(today)
    ? 'Paused'
    : g.isActiveOn(today)
        ? 'Active'
        : g.endDate == null
            ? 'No package'
            : g.endDate!.isBefore(today)
                ? 'Ended'
                : 'Starts ${formatShortDate(g.startDate!)}';

/// A service they joined, as a row: its package and where it stands; a tap
/// opens it.
Widget _myGymRow(BuildContext context, MyGym g, DateTime today, {String? value, String? valueNote, Color? valueColor}) {
  final brand = context.brand;
  final standing = _standing(g, today);
  return DetailRow(
    leading: Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(color: brand.surfaceAlt, borderRadius: BorderRadius.circular(10)),
      child: Icon(Icons.storefront_outlined, size: 18, color: brand.muted),
    ),
    title: g.venueName,
    subtitle: [if (g.place.trim().isNotEmpty) g.place.trim(), g.planName ?? 'No package yet'].join(' · '),
    value: value ?? standing,
    valueNote: valueNote ?? (g.endDate == null ? null : 'ends ${formatShortDate(g.endDate!)}'),
    valueColor: valueColor ??
        switch (standing) {
          'Active' => brand.readable(brand.success),
          'Paused' => brand.readable(brand.warning),
          _ => brand.muted,
        },
    onTap: _goTo(context, GymRoutes.myGymFor(g.venueId)),
  );
}

/// Every service they joined and where each stands, and their requests to
/// join.
class _MyServicesDetails extends StatelessWidget {
  final MyMemberships mine;
  final DateTime today;

  const _MyServicesDetails({required this.mine, required this.today});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final waiting = mine.requests.where((r) => r.status == JoinRequestStatus.pending).toList();
    final declined = mine.requests.where((r) => r.status == JoinRequestStatus.declined).toList();
    final active = mine.gyms.where((g) => g.isActiveOn(today)).length;
    return DetailsDialog(
      icon: Icons.fitness_center_rounded,
      color: BrandColors.blue,
      title: 'My services',
      subtitle: "The services you've joined",
      children: [
        DetailFacts([
          ('${mine.gyms.length}', mine.gyms.length == 1 ? 'Service joined' : 'Services joined'),
          ('$active', 'With a package now'),
          ('${waiting.length}', waiting.length == 1 ? 'Request waiting' : 'Requests waiting'),
        ]),
        if (mine.gyms.isEmpty)
          const DetailEmpty("You haven't joined a service yet.")
        else ...[
          const DetailHeading('Joined', trailing: 'Tap one to open it'),
          DetailRows([for (final g in mine.gyms) _myGymRow(context, g, today)]),
        ],
        if (waiting.isNotEmpty) ...[
          const DetailHeading('Asked to join', trailing: 'The service adds you'),
          DetailRows([
            for (final r in waiting)
              DetailRow(
                title: r.venueName,
                subtitle: [if (r.planName != null) r.planName!, 'asked ${formatShortDate(BhutanTime.toBhutan(r.createdAt))}'].join(' · '),
                value: r.status.label,
                valueColor: brand.readable(brand.warning),
              ),
          ]),
        ],
        if (declined.isNotEmpty) ...[
          const DetailHeading('Declined'),
          DetailRows([
            for (final r in declined)
              DetailRow(
                title: r.venueName,
                subtitle: r.decisionNote == null ? 'No note' : '"${r.decisionNote}"',
                value: r.status.label,
                valueColor: brand.muted,
              ),
          ]),
        ],
      ],
    );
  }
}

/// The packages running today: what's left of each, the soonest to end first.
class _ActivePackagesDetails extends StatelessWidget {
  final List<MyGym> active;
  final List<MyGym> all;
  final DateTime today;

  const _ActivePackagesDetails({required this.active, required this.all, required this.today});

  @override
  Widget build(BuildContext context) {
    final green = themeTone(context, BrandColors.green);
    final without = all.where((g) => !g.isActiveOn(today)).toList();
    final longest = active.isEmpty ? null : active.reduce((a, b) => a.endDate!.isAfter(b.endDate!) ? a : b);
    return DetailsDialog(
      icon: Icons.verified_rounded,
      color: BrandColors.green,
      title: 'Active packages',
      subtitle: 'Running today, ${formatDate(today)}',
      children: [
        DetailFacts([
          ('${active.length}', active.length == 1 ? 'Package running' : 'Packages running'),
          (active.isEmpty ? '–' : formatShortDate(active.first.endDate!), 'Next to end'),
          (longest == null ? '–' : formatShortDate(longest.endDate!), 'Covered until'),
        ]),
        if (active.isEmpty)
          const DetailEmpty('No package is running today. Renew one to check in again.')
        else ...[
          const DetailHeading("What's left of each", trailing: 'Soonest to end first'),
          for (final g in active)
            DetailShare(
              icon: Icons.card_membership_outlined,
              label: g.venueName,
              note: '${g.planName ?? 'Package'} · ends ${formatDate(g.endDate!)}',
              value: '${detailCount(_daysLeft(g.endDate!, today), 'day')} left',
              share: DetailShare.of(_daysLeft(g.endDate!, today), _daysLeft(g.endDate!, g.startDate!)),
              color: green,
              percent: false,
            ),
          const DetailHeading('Each one', trailing: 'Tap one to open it'),
          DetailRows([for (final g in active) _myGymRow(context, g, today)]),
        ],
        if (without.isNotEmpty) ...[
          const DetailHeading('No package running'),
          DetailRows([for (final g in without) _myGymRow(context, g, today)]),
        ],
      ],
    );
  }
}

/// The package that ends first: its days, what they paid for it, and the way
/// to renew.
class _DaysLeftDetails extends StatelessWidget {
  final MyGym? next;
  final List<MyGym> active;
  final DateTime today;

  const _DaysLeftDetails({required this.next, required this.active, required this.today});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final g = next;
    final left = g == null ? 0 : _daysLeft(g.endDate!, today);
    final length = g == null ? 0 : _daysLeft(g.endDate!, g.startDate!);
    final paid = g == null ? const <ReceiptLine>[] : [...g.receipts.where((r) => !r.isRefunded)];
    return DetailsDialog(
      icon: Icons.hourglass_bottom_rounded,
      color: brand.warning,
      title: 'Days left',
      subtitle: g == null ? 'No active package' : '${g.venueName} · ${g.planName ?? 'Package'}',
      actions: [
        if (g != null)
          TextButton(
            onPressed: _goTo(context, g.canPayOnline ? GymRoutes.payFor(g.venueId) : GymRoutes.myGymFor(g.venueId)),
            child: Text(g.canPayOnline ? 'Renew: pay online' : 'Open ${g.venueName}'),
          ),
      ],
      children: [
        DetailFacts([
          (g == null ? '–' : '$left', left == 1 ? 'Day left' : 'Days left'),
          (g == null ? '–' : formatShortDate(g.endDate!), 'Ends'),
          (g == null ? '–' : '${length - left}', 'Days used'),
        ]),
        if (g == null)
          const DetailEmpty('No package is running today.')
        else ...[
          if (left <= 7)
            DetailNote(
              icon: Icons.schedule_rounded,
              text: left <= 1 ? 'Today is the last day. Renew it to keep coming.' : 'It ends within a week. Renew it to keep coming.',
              color: brand.readable(brand.warning),
            ),
          const DetailHeading('This package'),
          DetailBox([
            DetailLine('Package', g.planName ?? 'Package'),
            DetailLine('Started', formatDate(g.startDate!)),
            DetailLine('Ends', formatDate(g.endDate!), note: detailCount(length, 'day')),
            if (g.isPausedOn(today)) DetailLine('Paused until', formatDate(g.pause!.endDate)),
            DetailLine('Left', detailCount(left, 'day'), bold: true),
          ]),
          if (paid.isNotEmpty) ...[
            const DetailHeading('What you paid here', trailing: 'Latest first'),
            DetailRows([
              for (final r in paid)
                DetailRow(
                  title: r.planName ?? 'Payment',
                  subtitle: 'Receipt ${r.receiptNo} · ${formatDate(BhutanTime.toBhutan(r.paidAt))}',
                  value: formatNu(r.amount),
                  valueNote: r.method.label,
                ),
            ]),
          ],
          if (active.length > 1) ...[
            const DetailHeading('Your other packages'),
            DetailRows([
              for (final o in active.where((o) => o != g))
                _myGymRow(context, o, today, value: '${detailCount(_daysLeft(o.endDate!, today), 'day')} left'),
            ]),
          ],
        ],
      ],
    );
  }
}

/// Their visits: the last 7 days day by day, by service, and each one.
class _MyVisitsDetails extends StatelessWidget {
  final MyMemberships mine;
  final DateTime today;

  const _MyVisitsDetails({required this.mine, required this.today});

  @override
  Widget build(BuildContext context) {
    final accent = context.brand.accent;
    DateTime dayOf(DateTime at) => BhutanTime.dateOnly(BhutanTime.toBhutan(at));
    final days = [for (var i = 6; i >= 0; i--) DateTime(today.year, today.month, today.day - i)];
    final week = mine.visits.where((v) => !dayOf(v.at).isBefore(days.first)).toList();
    final month = mine.visits.where((v) => BhutanTime.daysBetween(dayOf(v.at), today) < 30).length;
    final places = detailTotals(week, (v) => v.gym, (v) => 1);
    return DetailsDialog(
      icon: Icons.login_rounded,
      color: accent,
      title: 'Visits in 7 days',
      subtitle: '${formatShortDate(days.first)} to today',
      children: [
        DetailFacts([
          ('${week.length}', week.length == 1 ? 'Visit this week' : 'Visits this week'),
          ('$month', 'In the last 30 days'),
          (mine.visits.isEmpty ? '–' : timeAgo(mine.visits.first.at), 'Last visit'),
        ]),
        const DetailHeading('Day by day', trailing: 'Today is the bold one'),
        DetailBars(
          bars: [
            for (final d in days)
              () {
                final n = week.where((v) => dayOf(v.at) == d).length;
                return (
                  label: d == today ? 'Today' : weekdayName(d.weekday),
                  tip: '${weekdayName(d.weekday)} ${formatShortDate(d)}: ${detailCount(n, 'visit')}',
                  value: n,
                );
              }(),
          ],
          selected: 6,
          color: accent,
          empty: 'No visits in the last 7 days.',
        ),
        if (places.length > 1) ...[
          const DetailHeading('By service'),
          for (final (gym, n, _) in places)
            DetailShare(icon: Icons.storefront_outlined, label: gym, value: '$n', share: DetailShare.of(n, week.length), color: accent),
        ],
        const DetailHeading('Every visit', trailing: 'Latest first'),
        if (mine.visits.isEmpty)
          const DetailEmpty('No visits yet. Show your QR card at the front desk to check in.')
        else
          DetailRows([
            for (final v in mine.visits)
              DetailRow(
                title: '${weekdayName(BhutanTime.toBhutan(v.at).weekday)} ${formatDate(BhutanTime.toBhutan(v.at))}',
                subtitle: v.gym,
                value: formatTime(v.at),
                valueNote: timeAgo(v.at),
              ),
          ]),
      ],
    );
  }
}
