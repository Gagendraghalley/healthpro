part of 'gym_dashboard_page.dart';

// What's behind each card at the top of the Dashboard: the card is the
// summary, a tap opens the whole of it.

const _shortDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _shortMonths = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String _count(int n, String one, String many) => '$n ${n == 1 ? one : many}';

/// [items] counted by [key]: (key, how many), the most first.
List<(String, int)> _countBy<T>(Iterable<T> items, String Function(T) key) {
  final counts = <String, int>{};
  for (final item in items) {
    counts[key(item)] = (counts[key(item)] ?? 0) + 1;
  }
  return [for (final e in counts.entries) (e.key, e.value)]..sort((a, b) => b.$2.compareTo(a.$2));
}

/// The package a member is on, or last had.
String _planOf(DeskMember m) => m.latest?.planName ?? 'No package yet';

/// '6 AM'.
String _hour(int h) => '${h % 12 == 0 ? 12 : h % 12} ${h < 12 ? 'AM' : 'PM'}';

/// Members as rows that open their page (closing the details).
Widget _memberRows(List<DeskMember> members, DeskList list, DateTime today, String venueId, String gymName, {bool remind = false}) =>
    DetailRows([
      for (final m in members)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: _DeskRow(member: m, list: list, today: today, venueId: venueId, gymName: gymName, remind: remind, inDialog: true),
        ),
    ]);

/// A footer button that closes the details and opens [route].
class _OpenButton extends StatelessWidget {
  final String label;
  final String route;

  const _OpenButton(this.label, this.route);

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: () {
          final router = GoRouter.of(context);
          Navigator.pop(context);
          router.push(route);
        },
        child: Text(label),
      );
}

/// Active members: where everyone stands, the packages the active are on,
/// and every active member, the soonest to end first.
class _ActiveDetails extends StatelessWidget {
  final MemberHealth health;

  /// Everyone registered.
  final List<DeskMember> members;
  final DateTime today;
  final String venueId;
  final String gymName;

  /// Opened from the register itself, so no button to it.
  final bool onRegister;

  const _ActiveDetails(
      {required this.health, required this.members, required this.today, required this.venueId, required this.gymName, this.onRegister = false});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final active = [for (final m in members) if (m.isActive) m]..sort((a, b) => a.paidUntil!.compareTo(b.paidUntil!));
    final total = health.total;
    final standing = [
      (Icons.check_circle_outline_rounded, 'Paid up', health.healthy, brand.success),
      (Icons.alarm_rounded, 'Ending this week', health.endingThisWeek, brand.warning),
      (Icons.history_rounded, 'Ended', health.expired, brand.danger),
      (Icons.person_off_outlined, 'No package', health.noPackage, brand.muted),
    ];
    return DetailsDialog(
      icon: Icons.groups_rounded,
      color: BrandColors.green,
      title: 'Active members',
      subtitle: 'With a package running on ${formatDate(today)}',
      actions: onRegister ? null : [_OpenButton('Open the register', GymRoutes.membersFor(venueId))],
      children: [
        DetailFacts([
          ('${health.active}', 'Active now'),
          ('$total', 'Registered'),
          (total == 0 ? '–' : '${(health.active * 100 / total).round()}%', 'Of members active'),
        ]),
        const DetailHeading('Where the members stand'),
        for (final (icon, label, n, color) in standing)
          DetailShare(icon: icon, label: label, value: '$n', share: DetailShare.of(n, total), color: color),
        if (active.isEmpty)
          const DetailEmpty('No member has a package running now.')
        else ...[
          const DetailHeading('The packages they are on'),
          for (final (plan, n) in _countBy(active, _planOf))
            DetailShare(
                icon: Icons.card_membership_outlined, label: plan, value: '$n', share: DetailShare.of(n, active.length), color: brand.success),
          DetailHeading('Every active member', trailing: _count(active.length, 'member', 'members')),
          _memberRows(active, DeskList.all, today, venueId, gymName),
        ],
      ],
    );
  }
}

/// Check-ins: the last 7 days as bars, today hour by hour, who came most this
/// week, and every check-in today.
class _CheckInsDetails extends StatelessWidget {
  /// The last 7 days', newest first ([gymRecentCheckInsProvider]).
  final List<GymCheckIn> checkIns;

  /// The same, by day ([visitSeries]).
  final List<RevenuePoint> days;

  /// Today's, counted by the database (the list stops at 200).
  final int todayCount;
  final DateTime today;
  final String venueId;
  final bool canCheckIn;

  const _CheckInsDetails({
    required this.checkIns,
    required this.days,
    required this.todayCount,
    required this.today,
    required this.venueId,
    required this.canCheckIn,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final blue = themeTone(context, BrandColors.blue);
    final todays = [for (final c in checkIns) if (BhutanTime.dateOnly(BhutanTime.toBhutan(c.checkedInAt)) == today) c];
    final week = days.fold(0, (sum, p) => sum + p.amount);
    final average = week / (days.isEmpty ? 1 : days.length);
    final byHour = _countBy(todays, (c) => '${BhutanTime.toBhutan(c.checkedInAt).hour}')
      ..sort((a, b) => int.parse(a.$1).compareTo(int.parse(b.$1)));
    final visits = <String, int>{};
    for (final c in checkIns) {
      visits[c.memberId] = (visits[c.memberId] ?? 0) + 1;
    }
    final names = {for (final c in checkIns) c.memberId: (c.memberName ?? '').trim()};
    final regulars = (visits.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(5).toList();
    final most = regulars.isEmpty ? 1 : regulars.first.value;
    return DetailsDialog(
      icon: Icons.qr_code_scanner_rounded,
      color: BrandColors.blue,
      title: 'Check-ins',
      subtitle: 'Today, ${formatDate(today)}, and the 6 days before',
      actions: [if (canCheckIn) _OpenButton('Open Check-in', GymRoutes.checkInFor(venueId))],
      children: [
        DetailFacts([
          ('$todayCount', 'Today'),
          ('$week', 'Last 7 days'),
          (average == average.roundToDouble() ? '${average.round()}' : average.toStringAsFixed(1), 'A day, on average'),
        ]),
        if (todays.length < todayCount)
          DetailNote(
              icon: Icons.info_outline_rounded, text: 'Showing the latest ${todays.length} of today\'s $todayCount.', color: brand.muted),
        const DetailHeading('The last 7 days'),
        DetailBars(
          bars: [
            for (final (i, p) in days.indexed)
              (
                label: i == days.length - 1 ? 'Today' : _shortDays[p.start.weekday - 1],
                tip: '${formatShortDate(p.start)}: ${_count(p.amount, 'check-in', 'check-ins')}',
                value: p.amount,
              ),
          ],
          selected: days.length - 1,
          color: blue,
          valueLabel: (v) => '$v',
          empty: 'Nobody checked in in the last 7 days.',
        ),
        if (todays.isEmpty)
          const DetailEmpty('Nobody has checked in yet today.')
        else ...[
          const DetailHeading('When they came today'),
          for (final (hour, n) in byHour)
            DetailShare(
              icon: Icons.schedule_rounded,
              label: '${_hour(int.parse(hour))} – ${_hour((int.parse(hour) + 1) % 24)}',
              value: '$n',
              share: DetailShare.of(n, todays.length),
              color: blue,
            ),
        ],
        if (regulars.isNotEmpty) ...[
          const DetailHeading('Most visits this week'),
          for (final r in regulars)
            DetailShare(
              icon: Icons.person_outline_rounded,
              label: names[r.key]!.isEmpty ? 'Member' : names[r.key]!,
              value: _count(r.value, 'visit', 'visits'),
              share: DetailShare.of(r.value, most),
              color: blue,
              percent: false,
            ),
        ],
        if (todays.isNotEmpty) ...[
          const DetailHeading('Every check-in today', trailing: 'Latest first'),
          DetailRows([for (final c in todays) _CheckInLine(checkIn: c, visits: visits[c.memberId] ?? 1, venueId: venueId)]),
        ],
      ],
    );
  }
}

/// One check-in: who, when, and how often they came this week; opens their
/// page when they are registered here.
class _CheckInLine extends StatelessWidget {
  final GymCheckIn checkIn;
  final int visits;
  final String venueId;

  const _CheckInLine({required this.checkIn, required this.visits, required this.venueId});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final c = checkIn;
    final name = (c.memberName ?? '').trim();
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          PersonAvatar(name: name.isEmpty ? 'Member' : name, radius: 18),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name.isEmpty ? 'Member' : name,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: ink.heading)),
                Text('${formatTime(c.checkedInAt)} · ${visits == 1 ? 'first visit this week' : '$visits visits this week'}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: brand.muted)),
              ],
            ),
          ),
          if (c.gymMemberId != null) Icon(Icons.chevron_right_rounded, color: brand.muted),
        ],
      ),
    );
    final member = c.gymMemberId;
    if (member == null) return row;
    return InkWell(
      onTap: () {
        final router = GoRouter.of(context);
        Navigator.pop(context);
        router.push(GymRoutes.memberFor(venueId, member));
      },
      child: row,
    );
  }
}

/// New members: this month against the last six, the packages they took, and
/// everyone who joined, newest first.
class _JoinedDetails extends StatelessWidget {
  /// Everyone registered.
  final List<DeskMember> members;

  /// Those who joined this month, newest first.
  final List<DeskMember> joined;
  final DateTime today;
  final String venueId;
  final String gymName;

  /// Opened from the register itself, so no button to it.
  final bool onRegister;

  const _JoinedDetails(
      {required this.members, required this.joined, required this.today, required this.venueId, required this.gymName, this.onRegister = false});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final orange = themeTone(context, BrandColors.orange);
    int joinedIn(DateTime month) =>
        members.where((m) => m.joinedOn != null && m.joinedOn!.year == month.year && m.joinedOn!.month == month.month).length;
    final months = [for (var i = 5; i >= 0; i--) DateTime(today.year, today.month - i)];
    final lastMonth = months[months.length - 2];
    final withPackage = joined.where((m) => m.isActive).length;
    return DetailsDialog(
      icon: Icons.person_add_alt_1_rounded,
      color: BrandColors.orange,
      title: 'Joined this month',
      subtitle: formatMonth(today),
      actions: onRegister ? null : [_OpenButton('Open the register', GymRoutes.membersFor(venueId))],
      children: [
        DetailFacts([
          ('${joined.length}', 'Since ${formatShortDate(DateTime(today.year, today.month))}'),
          ('${joinedIn(lastMonth)}', 'In ${formatMonth(lastMonth)}'),
          ('$withPackage', 'Of them with a package now'),
        ]),
        const DetailHeading('The last 6 months'),
        DetailBars(
          bars: [
            for (final m in months)
              (label: _shortMonths[m.month - 1], tip: '${formatMonth(m)}: ${_count(joinedIn(m), 'joined', 'joined')}', value: joinedIn(m)),
          ],
          selected: months.length - 1,
          color: orange,
          valueLabel: (v) => '$v',
          empty: 'Nobody joined in the last 6 months.',
        ),
        if (joined.isEmpty)
          const DetailEmpty('Nobody has joined this month yet.')
        else ...[
          const DetailHeading('The packages they took'),
          for (final (plan, n) in _countBy(joined, _planOf))
            DetailShare(
              icon: plan == 'No package yet' ? Icons.person_off_outlined : Icons.card_membership_outlined,
              label: plan,
              value: '$n',
              share: DetailShare.of(n, joined.length),
              color: orange,
            ),
          DetailHeading('Everyone who joined', trailing: _count(joined.length, 'member', 'members')),
          _memberRows(joined, DeskList.joined, today, venueId, gymName),
        ],
        if (joined.isNotEmpty && withPackage < joined.length)
          DetailNote(
            icon: Icons.person_off_outlined,
            text: '${_count(joined.length - withPackage, 'new member has', 'new members have')} no package running yet.',
            color: brand.muted,
          ),
      ],
    );
  }
}

/// Packages ending in the next 7 days: day by day, which packages, and who to
/// remind, the soonest first.
class _EndingDetails extends StatelessWidget {
  /// Ending within 30 days, the soonest first ([deskLists]).
  final List<DeskMember> expiring;

  /// Ended, the latest first.
  final List<DeskMember> expired;
  final DateTime today;
  final String venueId;
  final String gymName;
  final bool remind;

  /// Opened from the register itself, so no button to it.
  final bool onRegister;

  const _EndingDetails({
    required this.expiring,
    required this.expired,
    required this.today,
    required this.venueId,
    required this.gymName,
    required this.remind,
    this.onRegister = false,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final amber = themeTone(context, BrandColors.amber);
    final week = [for (final m in expiring) if (m.daysLeftOn(today)! <= 7) m];
    final soon = week.where((m) => m.daysLeftOn(today)! <= 3).length;
    final lapsed = expired.where((m) => (m.daysSinceEndOn(today) ?? 999) <= 30).length;
    final dayCounts = List.filled(7, 0);
    for (final m in week) {
      dayCounts[m.daysLeftOn(today)! - 1]++;
    }
    return DetailsDialog(
      icon: Icons.alarm_rounded,
      color: BrandColors.amber,
      title: 'Ending this week',
      subtitle: '${formatShortDate(today)} to ${formatDate(DateTime(today.year, today.month, today.day + 6))}',
      actions: onRegister ? null : [_OpenButton('Open the register', GymRoutes.membersFor(venueId))],
      children: [
        DetailFacts([
          ('${week.length}', 'Ending this week'),
          ('$soon', 'In the next 3 days'),
          ('${expiring.length}', 'In the next 30 days'),
        ]),
        if (lapsed > 0)
          DetailNote(
            icon: Icons.history_rounded,
            text: '${_count(lapsed, 'package', 'packages')} ended in the last 30 days and ${lapsed == 1 ? 'was' : 'were'} not renewed.',
            color: brand.danger,
          ),
        const DetailHeading('Day by day', trailing: 'Each one\'s last day'),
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
          for (final (plan, n) in _countBy(week, _planOf))
            DetailShare(icon: Icons.card_membership_outlined, label: plan, value: '$n', share: DetailShare.of(n, week.length), color: amber),
          DetailHeading('Who to remind', trailing: 'Soonest first'),
          _memberRows(week, DeskList.expiring, today, venueId, gymName, remind: remind),
        ],
      ],
    );
  }
}

/// Packages that ended without a renewal: how long ago, which packages, and
/// who to win back, the latest to end first.
class _EndedDetails extends StatelessWidget {
  /// Ended, the latest first ([deskLists]).
  final List<DeskMember> expired;
  final int registered;
  final DateTime today;
  final String venueId;
  final String gymName;
  final bool remind;

  const _EndedDetails(
      {required this.expired, required this.registered, required this.today, required this.venueId, required this.gymName, required this.remind});

  @override
  Widget build(BuildContext context) {
    final red = context.brand.danger;
    int since(DeskMember m) => m.daysSinceEndOn(today) ?? 0;
    final week = expired.where((m) => since(m) <= 7).length;
    final month = expired.where((m) => since(m) <= 30).length;
    final quarter = expired.where((m) => since(m) <= 90).length;
    return DetailsDialog(
      icon: Icons.history_rounded,
      color: red,
      title: 'Packages ended',
      subtitle: 'Not renewed by ${formatDate(today)}',
      children: [
        DetailFacts([
          ('${expired.length}', 'Ended'),
          ('$month', 'In the last 30 days'),
          (registered == 0 ? '–' : '${(expired.length * 100 / registered).round()}%', 'Of everyone registered'),
        ]),
        if (expired.isEmpty)
          const DetailEmpty('Nobody has a package that ended.')
        else ...[
          const DetailHeading('How long ago'),
          for (final (label, n) in [
            ('Within 7 days', week),
            ('8 to 30 days', month - week),
            ('31 to 90 days', quarter - month),
            ('Over 90 days', expired.length - quarter),
          ])
            DetailShare(icon: Icons.event_busy_outlined, label: label, value: '$n', share: DetailShare.of(n, expired.length), color: red),
          const DetailHeading('The packages they were on'),
          for (final (plan, n) in _countBy(expired, _planOf))
            DetailShare(icon: Icons.card_membership_outlined, label: plan, value: '$n', share: DetailShare.of(n, expired.length), color: red),
          const DetailHeading('Who to win back', trailing: 'Latest to end first'),
          _memberRows(expired, DeskList.expired, today, venueId, gymName, remind: remind),
        ],
      ],
    );
  }
}

// ─── The sales band ─────────────────────────────────────────────────────────

/// A span on the sales band: today, the last 7 days, this month.
enum _SalesSpan { today, week, month }

/// What came in over a [span] of the sales band, memberships and the counter
/// together: the total against before, the days as bars, by source and by how
/// people paid, and every payment, latest first (a membership one opens its
/// receipt). Completed payments count, as on the band; others are listed with
/// what became of them.
class _SalesDetails extends StatelessWidget {
  final _SalesSpan span;
  final SalesPulse pulse;

  /// Memberships and the counter, from the 1st of last month to today.
  final List<Payment> payments;
  final bool counterOn;
  final DateTime today;
  final String venueId;

  const _SalesDetails({
    required this.span,
    required this.pulse,
    required this.payments,
    required this.counterOn,
    required this.today,
    required this.venueId,
  });

  static DateTime _dayOf(Payment p) => BhutanTime.dateOnly(BhutanTime.toBhutan(p.createdAt));

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final green = themeTone(context, BrandColors.green);
    final from = switch (span) {
      _SalesSpan.today => today,
      _SalesSpan.week => DateTime(today.year, today.month, today.day - 6),
      _SalesSpan.month => DateTime(today.year, today.month),
    };
    final shown = [
      for (final p in payments)
        if (!_dayOf(p).isBefore(from) && !_dayOf(p).isAfter(today)) p,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final paid = [for (final p in shown) if (p.isCompleted) p];
    final total = paid.fold(0, (sum, p) => sum + p.amount);
    final counter = paid.where((p) => p.moduleKey == _counterModuleKey).fold(0, (sum, p) => sum + p.amount);
    final left = shown.length - paid.length;
    final days = span == _SalesSpan.month
        ? [
            for (var d = from; !d.isAfter(today); d = DateTime(d.year, d.month, d.day + 1))
              (date: d, amount: paid.where((p) => _dayOf(p) == d).fold(0, (sum, p) => sum + p.amount)),
          ]
        : [for (final p in pulse.days) (date: p.start, amount: p.amount)];
    final (title, change, before, beforeLabel, against) = switch (span) {
      _SalesSpan.today => ('Sales today', pulse.dayChange, pulse.yesterday, 'Yesterday', 'yesterday'),
      _SalesSpan.week => ('The last 7 days', null, null, null, null),
      _SalesSpan.month => ('This month', pulse.monthChange, pulse.lastMonthToDate, 'Same days last month', 'the same days last month'),
    };
    final pct = change == null ? null : (change * 100).round();
    final where = counterOn || counter > 0 ? 'memberships and the counter' : 'memberships';
    return DetailsDialog(
      icon: Icons.payments_rounded,
      color: BrandColors.green,
      title: title,
      subtitle: span == _SalesSpan.today
          ? '${formatDate(today)} · $where'
          : '${formatShortDate(from)} to ${formatShortDate(today)} · $where',
      actions: [_OpenButton('Open Payments & income', GymRoutes.incomeFor(venueId))],
      children: [
        DetailFacts([
          (formatNu(total), 'Taken'),
          ('${paid.length}', paid.length == 1 ? 'Payment' : 'Payments'),
          if (before != null)
            (formatNu(before), beforeLabel!)
          else
            (formatNu((total / days.length).round()), 'A day, on average'),
        ]),
        if (pct != null)
          DetailNote(
            icon: pct == 0 ? Icons.trending_flat_rounded : (pct > 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded),
            text: pct == 0 ? 'Level with $against.' : '${pct > 0 ? 'Up' : 'Down'} ${pct.abs()}% on $against.',
            color: pct == 0 ? brand.muted : (pct > 0 ? brand.success : brand.danger),
          ),
        if (left > 0)
          DetailNote(
            icon: Icons.info_outline_rounded,
            text: '${detailCount(left, 'payment')} refunded or not completed: listed below, not counted.',
            color: brand.muted,
          ),
        DetailHeading(span == _SalesSpan.month ? 'Day by day' : 'The last 7 days'),
        DetailBars(
          bars: [
            for (final (i, d) in days.indexed)
              (
                label: span == _SalesSpan.month
                    ? ((d.date.day - 1) % 7 == 0 || i == days.length - 1 ? '${d.date.day}' : '')
                    : (i == days.length - 1 ? 'Today' : _shortDays[d.date.weekday - 1]),
                tip: '${formatShortDate(d.date)}: ${formatNu(d.amount)}',
                value: d.amount,
              ),
          ],
          selected: days.length - 1,
          color: green,
          valueLabel: span == _SalesSpan.month ? null : compactNu,
          empty: 'Nothing was paid in these days.',
        ),
        if (total > 0) ...[
          if (counterOn || counter > 0) ...[
            const DetailHeading('By source'),
            DetailShare(
              icon: Icons.card_membership_outlined,
              label: 'Memberships',
              value: formatNu(total - counter),
              share: DetailShare.of(total - counter, total),
              color: green,
            ),
            DetailShare(
              icon: Icons.point_of_sale_rounded,
              label: 'Counter sales',
              value: formatNu(counter),
              share: DetailShare.of(counter, total),
              color: green,
            ),
          ],
          const DetailHeading('How people paid'),
          for (final (method, amount, n) in detailTotals(paid, (p) => p.method.label, (p) => p.amount))
            DetailShare(
              icon: Icons.account_balance_wallet_outlined,
              label: method,
              note: detailCount(n, 'payment'),
              value: formatNu(amount),
              share: DetailShare.of(amount, total),
              color: green,
            ),
        ],
        if (shown.isEmpty)
          DetailEmpty(span == _SalesSpan.today ? 'Nothing paid yet today.' : 'Nothing was paid in these days.')
        else ...[
          const DetailHeading('Every payment', trailing: 'Latest first'),
          DetailRows([for (final p in shown) _saleRow(context, p)]),
        ],
      ],
    );
  }

  /// Who paid, when, for what and how; a membership payment opens its receipt
  /// (the counter's are on its own pages).
  Widget _saleRow(BuildContext context, Payment p) {
    final brand = context.brand;
    final counterSale = p.moduleKey == _counterModuleKey;
    final day = _dayOf(p);
    final name = (p.payerName ?? '').trim();
    return DetailRow(
      leading: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(color: brand.surfaceAlt, borderRadius: BorderRadius.circular(10)),
        child: Icon(counterSale ? Icons.point_of_sale_rounded : Icons.card_membership_outlined, size: 18, color: brand.muted),
      ),
      title: name.isEmpty ? 'Walk-in' : name,
      subtitle: [
        day == today ? formatTime(p.createdAt) : '${formatShortDate(day)}, ${formatTime(p.createdAt)}',
        counterSale ? 'Counter' : 'Membership',
        if (p.receiptNo != null) 'Receipt ${p.receiptNo}',
        p.methodText,
      ].join(' · '),
      value: formatNu(p.amount),
      valueNote: p.isCompleted
          ? (p.isOwed ? 'Owed' : null)
          : '${p.status.substring(0, 1).toUpperCase()}${p.status.substring(1)}, not counted',
      valueColor: p.isCompleted ? null : brand.muted,
      onTap: counterSale ? null : () => showReceipt(context, p.id),
    );
  }
}

/// A number on the Overview's service card or the Members page that opens the Dashboard's details.
enum GymOverviewFigure { active, checkIns, ending, joined, ended }

/// The Overview's and the Members page's figures open the same details as the
/// Dashboard's cards, read as they open.
class GymOverviewDetails extends ConsumerWidget {
  final String venueId;
  final String gymName;
  final GymOverviewFigure figure;

  /// Today's check-ins, as the card counts them.
  final int checkInsToday;
  final bool canCheckIn;

  /// They may remind members (Members).
  final bool remind;

  /// Opened from the register itself, so no button to it.
  final bool onRegister;

  const GymOverviewDetails({
    super.key,
    required this.venueId,
    required this.gymName,
    required this.figure,
    required this.checkInsToday,
    required this.canCheckIn,
    required this.remind,
    this.onRegister = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = BhutanTime.today();
    final subs = ref.watch(gymSubscriptionsProvider(venueId)).valueOrNull;
    final registered = ref.watch(gymMembersProvider(venueId)).valueOrNull;
    final checkIns = ref.watch(gymRecentCheckInsProvider(venueId)).valueOrNull;
    final ready = figure == GymOverviewFigure.checkIns ? checkIns != null : subs != null && registered != null;
    if (!ready) {
      final (icon, color, title) = switch (figure) {
        GymOverviewFigure.active => (Icons.groups_rounded, BrandColors.green, 'Active members'),
        GymOverviewFigure.checkIns => (Icons.qr_code_scanner_rounded, BrandColors.blue, 'Check-ins'),
        GymOverviewFigure.ending => (Icons.alarm_rounded, BrandColors.amber, 'Ending soon'),
        GymOverviewFigure.joined => (Icons.person_add_alt_1_rounded, BrandColors.orange, 'Joined this month'),
        GymOverviewFigure.ended => (Icons.history_rounded, context.brand.danger, 'Packages ended'),
      };
      return DetailsDialog(
        icon: icon,
        color: color,
        title: title,
        subtitle: gymName,
        children: const [Padding(padding: EdgeInsets.only(top: 8), child: LoadingSkeleton.rows())],
      );
    }
    final members = deskMembers(registered ?? const [], subs ?? const [], today);
    final lists = deskLists(members, today);
    return switch (figure) {
      GymOverviewFigure.active => _ActiveDetails(
          health: memberHealth(members, today), members: lists[DeskList.all]!, today: today, venueId: venueId, gymName: gymName, onRegister: onRegister),
      GymOverviewFigure.checkIns => _CheckInsDetails(
          checkIns: checkIns!,
          days: visitSeries(checkIns, today, RevenueRange.week),
          todayCount: checkInsToday,
          today: today,
          venueId: venueId,
          canCheckIn: canCheckIn,
        ),
      GymOverviewFigure.ending => _EndingDetails(
          expiring: lists[DeskList.expiring]!,
          expired: lists[DeskList.expired]!,
          today: today,
          venueId: venueId,
          gymName: gymName,
          remind: remind,
          onRegister: onRegister,
        ),
      GymOverviewFigure.joined => _JoinedDetails(
          members: lists[DeskList.all]!, joined: lists[DeskList.joined]!, today: today, venueId: venueId, gymName: gymName, onRegister: onRegister),
      GymOverviewFigure.ended => _EndedDetails(
          expired: lists[DeskList.expired]!, registered: members.length, today: today, venueId: venueId, gymName: gymName, remind: remind),
    };
  }
}
