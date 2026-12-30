part of 'reports_screen.dart';

// What's behind each card at the top of Reports: the card is the period's
// summary, a tap opens the whole of it.

const _shortDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _shortMonths = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Rows listed at most in one list; the export has the rest.
const _listed = 200;

String _count(int n, String one, String many) => '$n ${n == 1 ? one : many}';

/// The Bhutan day of [moment].
DateTime _dayOf(DateTime moment) => BhutanTime.dateOnly(BhutanTime.toBhutan(moment));

IconData _methodIcon(PaymentMethod m) => switch (m) {
      PaymentMethod.cash => Icons.payments_outlined,
      PaymentMethod.mbob => Icons.qr_code_2_rounded,
      PaymentMethod.bank => Icons.account_balance_outlined,
      PaymentMethod.other => Icons.more_horiz_rounded,
      PaymentMethod.credit => Icons.schedule_rounded,
    };

typedef _Period = ({String label, String tip, DateTime start, DateTime end});

/// The period cut as the page's New members chart cuts it: into weeks (30
/// and 90 days) or months (12 months), oldest first.
List<_Period> _periods(ReportRange range, DateTime from, DateTime today) {
  if (range == ReportRange.year) {
    return [
      for (var i = 11; i >= 0; i--)
        () {
          final m = DateTime(today.year, today.month - i);
          return (label: _shortMonths[m.month - 1], tip: formatMonth(m), start: m, end: DateTime(m.year, m.month + 1, 0));
        }(),
    ];
  }
  final weeks = (range.days / 7).ceil();
  return [
    for (var w = 0; w < weeks; w++)
      () {
        final start = DateTime(from.year, from.month, from.day + w * 7);
        final end = DateTime(start.year, start.month, start.day + 6);
        // 13 weeks: every third one named, so the names fit on a phone.
        return (
          label: weeks > 6 && w % 3 != 0 ? '' : formatShortDate(start),
          tip: 'Week of ${formatShortDate(start)}',
          start: start,
          end: end.isAfter(today) ? today : end,
        );
      }(),
  ];
}

bool _within(DateTime day, _Period p) => !day.isBefore(p.start) && !day.isAfter(p.end);

/// Someone as a row; a tap opens their page here (closing the details) when
/// they were registered at the desk.
Widget _personRow(BuildContext context,
        {required String name,
        required String? gymMemberId,
        required String venueId,
        String? subtitle,
        String? value,
        String? valueNote,
        Color? valueColor}) =>
    DetailRow(
      leading: PersonAvatar(name: name, radius: 17),
      title: name,
      subtitle: subtitle,
      value: value,
      valueNote: valueNote,
      valueColor: valueColor,
      onTap: gymMemberId == null
          ? null
          : () {
              final router = GoRouter.of(context);
              Navigator.pop(context);
              router.go(GymRoutes.memberFor(venueId, gymMemberId));
            },
    );

/// A footer button that closes the details and goes to [route].
class _GoButton extends StatelessWidget {
  final String label;
  final String route;

  const _GoButton(this.label, this.route);

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: () {
          final router = GoRouter.of(context);
          Navigator.pop(context);
          router.go(route);
        },
        child: Text(label),
      );
}

/// New members: week by week (or month by month), the packages they took
/// first, and everyone who joined, the newest first.
class _NewMembersDetails extends StatelessWidget {
  /// Everyone registered.
  final List<GymMember> members;
  final List<GymSubscription> subs;
  final ReportRange range;
  final DateTime from;
  final DateTime today;
  final String venueId;

  const _NewMembersDetails(
      {required this.members, required this.subs, required this.range, required this.from, required this.today, required this.venueId});

  @override
  Widget build(BuildContext context) {
    final blue = themeTone(context, BrandColors.blue);
    final joined = [for (final m in members) if (!m.joinedOn.isBefore(from) && !m.joinedOn.isAfter(today)) m]
      ..sort((a, b) => b.joinedOn.compareTo(a.joinedOn));
    final theirs = <String, List<GymSubscription>>{};
    for (final s in subs) {
      final paid = s.status == SubscriptionStatus.active || s.status == SubscriptionStatus.expired;
      if (s.gymMemberId != null && paid) theirs.putIfAbsent(s.gymMemberId!, () => []).add(s);
    }
    String firstPlan(GymMember m) =>
        ([...?theirs[m.id]]..sort((a, b) => a.requestedAt.compareTo(b.requestedAt))).firstOrNull?.planName ?? 'No package yet';
    bool onPackage(GymMember m) => theirs[m.id]?.any((s) => s.isCurrentOn(today)) ?? false;
    final withPackage = joined.where(onPackage).length;
    final periods = _periods(range, from, today);
    return DetailsDialog(
      icon: Icons.person_add_alt_1_rounded,
      color: BrandColors.blue,
      title: 'New members',
      subtitle: '${formatShortDate(from)} to ${formatDate(today)}',
      actions: [_GoButton('Open the register', GymRoutes.membersFor(venueId))],
      children: [
        DetailFacts([
          ('${joined.length}', 'In ${range.description}'),
          ('${members.length}', 'Registered in all'),
          ('$withPackage', 'Of them with a package now'),
        ]),
        DetailHeading(range == ReportRange.year ? 'Month by month' : 'Week by week'),
        DetailBars(
          bars: [
            for (final p in periods)
              () {
                final n = members.where((m) => _within(m.joinedOn, p)).length;
                return (label: p.label, tip: '${p.tip}: ${_count(n, 'joined', 'joined')}', value: n);
              }(),
          ],
          color: blue,
          valueLabel: periods.length <= 6 ? (v) => '$v' : null,
          empty: 'Nobody joined in ${range.description}.',
        ),
        if (joined.isNotEmpty) ...[
          const DetailHeading('The packages they took first'),
          for (final (plan, n, _) in detailTotals(joined, firstPlan, (m) => 1))
            DetailShare(
              icon: plan == 'No package yet' ? Icons.person_off_outlined : Icons.card_membership_outlined,
              label: plan,
              value: '$n',
              share: DetailShare.of(n, joined.length),
              color: blue,
            ),
          DetailHeading('Everyone who joined', trailing: joined.length > _listed ? 'The latest $_listed' : 'Newest first'),
          DetailRows([
            for (final m in joined.take(_listed))
              _personRow(context,
                  name: m.fullName,
                  gymMemberId: m.id,
                  venueId: venueId,
                  subtitle: 'Joined ${formatShortDate(m.joinedOn)} · ${m.code}',
                  valueNote: onPackage(m) ? 'On a package' : 'No package now'),
          ]),
        ],
      ],
    );
  }
}

/// Check-ins: week by week, the busiest days and hours, how often members
/// came, the most regular, and the latest.
class _CheckInsDetails extends StatelessWidget {
  final List<GymCheckIn> visits;
  final ReportRange range;
  final DateTime from;
  final DateTime today;
  final String venueId;
  final bool canCheckIn;

  const _CheckInsDetails({
    required this.visits,
    required this.range,
    required this.from,
    required this.today,
    required this.venueId,
    required this.canCheckIn,
  });

  static const _often = [(1, 1, 'Once'), (2, 4, '2 to 4 times'), (5, 9, '5 to 9 times'), (10, null, '10 times or more')];

  @override
  Widget build(BuildContext context) {
    final green = themeTone(context, BrandColors.green);
    final days = [for (final c in visits) _dayOf(c.checkedInAt)];
    final perMember = <String, int>{};
    for (final c in visits) {
      perMember[c.memberId] = (perMember[c.memberId] ?? 0) + 1;
    }
    final visitors = perMember.length;
    final periods = _periods(range, from, today);
    final byDay = [for (final (i, d) in checkInsByWeekday(visits).indexed) (weekdayNames[i], d.value.toInt())]
      ..sort((a, b) => b.$2.compareTo(a.$2));
    final byHour = [for (final h in checkInsByHour(visits)) if (h.value > 0) (hourSpan(h.label), h.value.toInt())]
      ..sort((a, b) => b.$2.compareTo(a.$2));
    final weeks = range.days / 7;
    final latest = ([...visits]..sort((a, b) => b.checkedInAt.compareTo(a.checkedInAt))).take(30).toList();
    return DetailsDialog(
      icon: Icons.login_rounded,
      color: BrandColors.green,
      title: 'Check-ins',
      subtitle: '${formatShortDate(from)} to ${formatDate(today)}',
      actions: [if (canCheckIn) _GoButton('Open Check-in', GymRoutes.checkInFor(venueId))],
      children: [
        DetailFacts([
          ('${visits.length}', 'In ${range.description}'),
          ('$visitors', visitors == 1 ? 'Member came' : 'Members came'),
          ((visits.length / range.days).toStringAsFixed(1), 'A day, on average'),
        ]),
        if (visits.isEmpty)
          DetailEmpty('Nobody checked in in ${range.description}.')
        else ...[
          DetailHeading(range == ReportRange.year ? 'Month by month' : 'Week by week'),
          DetailBars(
            bars: [
              for (final p in periods)
                () {
                  final n = days.where((d) => _within(d, p)).length;
                  return (label: p.label, tip: '${p.tip}: ${_count(n, 'check-in', 'check-ins')}', value: n);
                }(),
            ],
            color: green,
            valueLabel: periods.length <= 6 ? (v) => '$v' : null,
            empty: 'Nobody checked in in ${range.description}.',
          ),
          const DetailHeading('Busiest days'),
          for (final (day, n) in byDay)
            DetailShare(icon: Icons.calendar_today_outlined, label: day, value: '$n', share: DetailShare.of(n, visits.length), color: green),
          const DetailHeading('Busiest hours', trailing: 'The top 5'),
          for (final (hour, n) in byHour.take(5))
            DetailShare(icon: Icons.schedule_rounded, label: hour, value: '$n', share: DetailShare.of(n, visits.length), color: green),
          const DetailHeading('How often members came'),
          for (final (low, high, label) in _often)
            () {
              final n = perMember.values.where((v) => v >= low && (high == null || v <= high)).length;
              return DetailShare(
                  icon: Icons.repeat_rounded, label: label, note: _count(n, 'member', 'members'), value: '$n', share: DetailShare.of(n, visitors), color: green);
            }(),
          const DetailHeading('Most regular', trailing: 'The top 10'),
          DetailRows([
            for (final r in regulars(visits, top: 10))
              _personRow(context,
                  name: r.name,
                  gymMemberId: r.gymMemberId,
                  venueId: venueId,
                  value: _count(r.visits, 'visit', 'visits'),
                  valueNote: '${(r.visits / weeks).toStringAsFixed(1)} a week'),
          ]),
          DetailHeading('Latest check-ins', trailing: latest.length < visits.length ? 'The latest ${latest.length}' : 'Latest first'),
          DetailRows([
            for (final c in latest)
              _personRow(context,
                  name: (c.memberName ?? '').trim().isEmpty ? 'Member' : c.memberName!.trim(),
                  gymMemberId: c.gymMemberId,
                  venueId: venueId,
                  subtitle: formatMoment(c.checkedInAt)),
          ]),
        ],
      ],
    );
  }
}

/// Renewals: of the members whose package ended in the period, who renewed
/// and who didn't, package by package.
class _RenewalsDetails extends StatelessWidget {
  final List<GymSubscription> subs;
  final ReportRange range;
  final DateTime from;
  final DateTime today;
  final String venueId;

  const _RenewalsDetails({required this.subs, required this.range, required this.from, required this.today, required this.venueId});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final purple = themeTone(context, const Color(0xFF7C4DFF));
    final cases = renewalCases(subs, from, today);
    final renewed = [for (final c in cases) if (c.next != null) c];
    final lapsed = [for (final c in cases) if (c.next == null) c];
    return DetailsDialog(
      icon: Icons.autorenew_rounded,
      color: const Color(0xFF7C4DFF),
      title: 'Renewal rate',
      subtitle: 'Packages that ended, ${formatShortDate(from)} to ${formatDate(today)}',
      actions: [_GoButton('Open the register', GymRoutes.membersFor(venueId))],
      children: [
        DetailFacts([
          (cases.isEmpty ? '–' : '${(100 * renewed.length / cases.length).round()}%', 'Renewed'),
          ('${renewed.length} of ${cases.length}', 'Members renewed'),
          ('${lapsed.length}', 'Not renewed'),
        ]),
        if (cases.isEmpty)
          DetailEmpty('No package ended in ${range.description}.')
        else ...[
          const DetailHeading('Package by package', trailing: 'Renewed of ended'),
          for (final (plan, n, _) in detailTotals(cases, (c) => c.ended.planName, (c) => 1))
            () {
              final r = renewed.where((c) => c.ended.planName == plan).length;
              return DetailShare(
                icon: Icons.card_membership_outlined,
                label: plan,
                note: '$r of $n renewed',
                value: '${(100 * r / n).round()}%',
                share: DetailShare.of(r, n),
                color: purple,
                percent: false,
              );
            }(),
          if (lapsed.isNotEmpty) ...[
            DetailHeading('Not renewed', trailing: lapsed.length > _listed ? 'The latest $_listed' : 'Latest first'),
            DetailRows([
              for (final c in lapsed.take(_listed))
                () {
                  final ago = BhutanTime.daysBetween(c.ended.endDate!, today);
                  return _personRow(context,
                      name: c.ended.memberDisplayName,
                      gymMemberId: c.ended.gymMemberId,
                      venueId: venueId,
                      subtitle: [c.ended.planName, if ((c.ended.memberPhone ?? '').isNotEmpty) c.ended.memberPhone!].join(' · '),
                      value: ago <= 0 ? 'Ends today' : '${_count(ago, 'day', 'days')} ago',
                      valueNote: 'ended ${formatShortDate(c.ended.endDate!)}',
                      valueColor: brand.readable(brand.danger));
                }(),
            ]),
          ],
          if (renewed.isNotEmpty) ...[
            DetailHeading('Renewed', trailing: renewed.length > _listed ? 'The latest $_listed' : 'Latest first'),
            DetailRows([
              for (final c in renewed.take(_listed))
                _personRow(context,
                    name: c.ended.memberDisplayName,
                    gymMemberId: c.ended.gymMemberId,
                    venueId: venueId,
                    subtitle: '${c.ended.planName} → ${c.next!.planName}',
                    value: 'Renewed',
                    valueNote: 'from ${formatShortDate(c.next!.startDate!)}',
                    valueColor: brand.readable(brand.success)),
            ]),
          ],
        ],
      ],
    );
  }
}

/// Revenue: week by week, what it paid for, how it was paid, who paid most,
/// and every payment.
class _RevenueDetails extends StatelessWidget {
  final List<Payment> payments;
  final List<GymSubscription> subs;
  final ReportRange range;
  final DateTime from;
  final DateTime today;
  final String venueId;

  const _RevenueDetails(
      {required this.payments, required this.subs, required this.range, required this.from, required this.today, required this.venueId});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final orange = themeTone(context, BrandColors.orange);
    final paid = [for (final p in payments) if (p.isCompleted) p]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final total = paid.fold(0, (sum, p) => sum + p.amount);
    final owed = paid.where((p) => p.isOwed).fold(0, (sum, p) => sum + p.amount);
    // A gym payment's reference is the package it paid for.
    final plans = {for (final s in subs) s.id: s.planName};
    String forWhat(Payment p) => plans[p.referenceId] ?? 'Other';
    String payer(Payment p) => (p.payerName ?? '').trim();
    final named = [for (final p in paid) if (payer(p).isNotEmpty) p];
    final periods = _periods(range, from, today);
    return DetailsDialog(
      icon: Icons.payments_rounded,
      color: BrandColors.orange,
      title: 'Revenue',
      subtitle: 'Payments received, ${formatShortDate(from)} to ${formatDate(today)}',
      actions: [_GoButton('Open Income', GymRoutes.incomeFor(venueId))],
      children: [
        DetailFacts([
          (formatNu(total), 'In ${range.description}'),
          ('${paid.length}', paid.length == 1 ? 'Payment' : 'Payments'),
          (paid.isEmpty ? '–' : formatNu((total / paid.length).round()), 'A payment, on average'),
        ]),
        if (owed > 0) DetailNote(icon: Icons.schedule_rounded, text: '${formatNu(owed)} of it was on credit and is still owed.'),
        if (paid.isEmpty)
          DetailEmpty('No payments in ${range.description}.')
        else ...[
          DetailHeading(range == ReportRange.year ? 'Month by month' : 'Week by week'),
          DetailBars(
            bars: [
              for (final p in periods)
                () {
                  final sum = paid.where((x) => _within(_dayOf(x.createdAt), p)).fold(0, (s, x) => s + x.amount);
                  return (label: p.label, tip: '${p.tip}: ${formatNu(sum)}', value: sum);
                }(),
            ],
            color: orange,
            empty: 'No payments in ${range.description}.',
          ),
          const DetailHeading('What it paid for'),
          for (final (plan, sum, n) in detailTotals(paid, forWhat, (p) => p.amount))
            DetailShare(
              icon: plan == 'Other' ? Icons.more_horiz_rounded : Icons.card_membership_outlined,
              label: plan,
              note: _count(n, 'payment', 'payments'),
              value: formatNu(sum),
              share: DetailShare.of(sum, total),
              color: orange,
            ),
          const DetailHeading('How it was paid'),
          for (final (method, sum, n) in detailTotals(paid, (p) => p.method, (p) => p.amount))
            DetailShare(
              icon: _methodIcon(method),
              label: method.label,
              note: _count(n, 'payment', 'payments'),
              value: formatNu(sum),
              share: DetailShare.of(sum, total),
              color: orange,
            ),
          if (named.isNotEmpty) ...[
            const DetailHeading('Who paid most', trailing: 'The top 5'),
            for (final (name, sum, n) in detailTotals(named, payer, (p) => p.amount).take(5))
              DetailShare(
                icon: Icons.person_outline_rounded,
                label: name,
                note: _count(n, 'payment', 'payments'),
                value: formatNu(sum),
                share: DetailShare.of(sum, total),
                color: orange,
              ),
          ],
          DetailHeading('Every payment', trailing: paid.length > _listed ? 'The latest $_listed' : 'Latest first'),
          DetailRows([
            for (final p in paid.take(_listed))
              DetailRow(
                leading: CircleAvatar(
                  radius: 17,
                  backgroundColor: orange.withValues(alpha: 0.12),
                  child: Icon(_methodIcon(p.method), size: 17, color: brand.readable(orange)),
                ),
                title: payer(p).isEmpty ? 'Walk-in' : payer(p),
                subtitle: [
                  formatMoment(p.createdAt),
                  forWhat(p),
                  if (p.receiptNo != null) 'Receipt ${p.receiptNo}',
                  p.method.label,
                  if (p.isOwed) 'Still owed',
                  if ((p.reference ?? '').trim().isNotEmpty) 'Ref. ${p.reference!.trim()}',
                ].join(' · '),
                value: formatNu(p.amount),
                valueColor: p.isOwed ? brand.readable(brand.warning) : null,
              ),
          ]),
        ],
      ],
    );
  }
}

/// Packages ending in the next 7 days: day by day, which packages, and who to
/// remind, the soonest first.
class _EndingDetails extends StatelessWidget {
  final List<GymSubscription> subs;
  final DateTime today;
  final String venueId;

  const _EndingDetails({required this.subs, required this.today, required this.venueId});

  @override
  Widget build(BuildContext context) {
    final amber = themeTone(context, BrandColors.amber);
    final month = endingWithin(subs, today, 30);
    final week = [for (final s in month) if (s.daysLeftOn(today) <= 7) s];
    final dayCounts = List.filled(7, 0);
    for (final s in week) {
      dayCounts[(s.daysLeftOn(today) - 1).clamp(0, 6)]++;
    }
    return DetailsDialog(
      icon: Icons.event_busy_rounded,
      color: BrandColors.amber,
      title: 'Ending this week',
      subtitle: '${formatShortDate(today)} to ${formatDate(DateTime(today.year, today.month, today.day + 6))}',
      actions: [_GoButton('Open the register', GymRoutes.membersFor(venueId))],
      children: [
        DetailFacts([
          ('${week.length}', 'Ending this week'),
          ('${week.where((s) => s.daysLeftOn(today) <= 3).length}', 'In the next 3 days'),
          ('${month.length}', 'In the next 30 days'),
        ]),
        const DetailHeading('Day by day', trailing: "Each one's last day"),
        DetailBars(
          bars: [
            for (var i = 0; i < 7; i++)
              () {
                final day = DateTime(today.year, today.month, today.day + i);
                return (
                  label: i == 0 ? 'Today' : _shortDays[day.weekday - 1],
                  tip: '${formatShortDate(day)}: ${_count(dayCounts[i], 'package ends', 'packages end')}',
                  value: dayCounts[i],
                );
              }(),
          ],
          color: amber,
          valueLabel: (v) => '$v',
          empty: 'No package ends in the next 7 days.',
        ),
        if (week.isNotEmpty) ...[
          const DetailHeading('The packages ending'),
          for (final (plan, n, _) in detailTotals(week, (s) => s.planName, (s) => 1))
            DetailShare(icon: Icons.card_membership_outlined, label: plan, value: '$n', share: DetailShare.of(n, week.length), color: amber),
          const DetailHeading('Who to remind', trailing: 'Soonest first'),
          DetailRows([
            for (final s in week)
              _personRow(context,
                  name: s.memberDisplayName,
                  gymMemberId: s.gymMemberId,
                  venueId: venueId,
                  subtitle: [s.planName, if ((s.memberPhone ?? '').isNotEmpty) s.memberPhone!].join(' · '),
                  value: s.daysLeftOn(today) <= 1 ? 'Last day today' : '${s.daysLeftOn(today)} days left',
                  valueNote: 'ends ${formatShortDate(s.endDate!)}'),
          ]),
        ],
      ],
    );
  }
}
