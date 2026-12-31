part of 'check_in_screen.dart';

// What's behind the two numbers on Check-in: the number is today's summary,
// a tap opens the whole of it. Someone registered here opens their page.

/// The page reads today's latest check-ins, this many at most.
const _listed = maxListRows;

String _plural(int n, String one, String many) => '$n ${n == 1 ? one : many}';

/// '6 AM'.
String _hourName(int h) => '${h % 12 == 0 ? 12 : h % 12} ${h % 24 < 12 ? 'AM' : 'PM'}';

String _who(GymCheckIn c) => (c.memberName ?? '').trim().isEmpty ? 'Member' : c.memberName!.trim();

int _hourOf(GymCheckIn c) => BhutanTime.toBhutan(c.checkedInAt).hour;

/// Someone who came, as a row; a tap opens their page here (closing the
/// details) when they are registered at the desk.
Widget _visitorRow(BuildContext context, GymCheckIn c, String venueId, {String? subtitle, String? value, String? valueNote, Color? valueColor}) =>
    DetailRow(
      leading: PersonAvatar(name: _who(c), radius: 17),
      title: _who(c),
      subtitle: subtitle,
      value: value,
      valueNote: valueNote,
      valueColor: valueColor,
      onTap: c.gymMemberId == null
          ? null
          : () {
              final router = GoRouter.of(context);
              Navigator.pop(context);
              router.go(GymRoutes.memberFor(venueId, c.gymMemberId!));
            },
    );

/// Today's check-ins: hour by hour, anyone scanned more than once, and every
/// check-in.
class _CheckInsTodayDetails extends StatelessWidget {
  /// Today's, newest first.
  final List<GymCheckIn> checkIns;
  final DateTime today;
  final String venueId;

  const _CheckInsTodayDetails({required this.checkIns, required this.today, required this.venueId});

  @override
  Widget build(BuildContext context) {
    final green = themeTone(context, BrandColors.green);
    final now = BhutanTime.toBhutan(DateTime.now()).hour;
    final perHour = <int, int>{};
    final perMember = <String, List<GymCheckIn>>{};
    for (final c in checkIns) {
      perHour[_hourOf(c)] = (perHour[_hourOf(c)] ?? 0) + 1;
      perMember.putIfAbsent(c.memberId, () => []).add(c);
    }
    var first = 6, last = now > 21 ? now : 21;
    for (final h in perHour.keys) {
      if (h < first) first = h;
      if (h > last) last = h;
    }
    final busiest = perHour.isEmpty ? null : (perHour.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
    final twice = [for (final list in perMember.values) if (list.length > 1) list]..sort((a, b) => b.length.compareTo(a.length));
    return DetailsDialog(
      icon: Icons.login_rounded,
      color: BrandColors.green,
      title: 'Check-ins today',
      subtitle: formatDate(today),
      children: [
        DetailFacts([
          ('${checkIns.length}', checkIns.length == 1 ? 'Check-in' : 'Check-ins'),
          ('${perMember.length}', perMember.length == 1 ? 'Member' : 'Members'),
          (busiest == null ? '–' : '${_hourName(busiest)} – ${_hourName(busiest + 1)}', 'Busiest hour'),
        ]),
        if (checkIns.length >= _listed)
          DetailNote(icon: Icons.info_outline_rounded, text: "Counting today's latest $_listed check-ins.", color: context.brand.muted),
        if (checkIns.isEmpty)
          const DetailEmpty('Nobody has checked in yet today.')
        else ...[
          const DetailHeading('Hour by hour', trailing: 'Now is the bold one'),
          DetailBars(
            bars: [
              for (var h = first; h <= last; h++)
                (
                  label: h % 3 == 0 ? '${h % 12 == 0 ? 12 : h % 12}${h < 12 ? 'a' : 'p'}' : '',
                  tip: '${_hourName(h)} – ${_hourName(h + 1)}: ${_plural(perHour[h] ?? 0, 'check-in', 'check-ins')}',
                  value: perHour[h] ?? 0,
                ),
            ],
            selected: now >= first && now <= last ? now - first : null,
            color: green,
            empty: 'Nobody has checked in yet today.',
          ),
          if (twice.isNotEmpty) ...[
            const DetailHeading('Checked in more than once', trailing: 'A second scan?'),
            DetailRows([
              for (final list in twice)
                _visitorRow(context, list.first, venueId,
                    subtitle: [for (final c in list.reversed) formatTime(c.checkedInAt)].join(', '),
                    value: _plural(list.length, 'time', 'times'),
                    valueColor: context.brand.readable(context.brand.warning)),
            ]),
          ],
          const DetailHeading('Every check-in today', trailing: 'Latest first'),
          DetailRows([
            for (final c in checkIns) _visitorRow(context, c, venueId, subtitle: timeAgo(c.checkedInAt), value: formatTime(c.checkedInAt)),
          ]),
        ],
      ],
    );
  }
}

/// The members who came today: whose package ends soon (to remind while
/// they're here), the packages they're on, and everyone, the latest in first.
class _MembersTodayDetails extends ConsumerWidget {
  /// Today's check-ins, newest first.
  final List<GymCheckIn> checkIns;
  final DateTime today;
  final String venueId;

  const _MembersTodayDetails({required this.checkIns, required this.today, required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blue = themeTone(context, BrandColors.blue);
    final brand = context.brand;
    // Each one's check-ins today, newest first; the members in the order
    // they last came in.
    final visits = <String, List<GymCheckIn>>{};
    for (final c in checkIns) {
      visits.putIfAbsent(c.memberId, () => []).add(c);
    }
    final people = visits.values.toList();
    // Their packages, once they're in.
    final subs = ref.watch(gymSubscriptionsProvider(venueId)).valueOrNull;
    List<GymSubscription> theirs(String memberId) => [for (final s in subs ?? const <GymSubscription>[]) if (s.memberId == memberId) s];
    GymSubscription? running(String memberId) => runningOn(theirs(memberId), today);
    // Ends within 7 days with nothing after it: worth a word at the desk.
    bool ending(String memberId) {
      final r = running(memberId);
      return r != null && r.daysLeftOn(today) <= 7 && !theirs(memberId).any((s) => s.isUpcomingOn(today));
    }

    final soon = subs == null
        ? const <List<GymCheckIn>>[]
        : ([for (final p in people) if (ending(p.first.memberId)) p]
          ..sort((a, b) => running(a.first.memberId)!.daysLeftOn(today).compareTo(running(b.first.memberId)!.daysLeftOn(today))));
    final again = people.where((p) => p.length > 1).length;
    String left(GymSubscription s) => s.daysLeftOn(today) <= 1 ? 'Last day today' : '${s.daysLeftOn(today)} days left';
    return DetailsDialog(
      icon: Icons.groups_rounded,
      color: BrandColors.blue,
      title: 'Members today',
      subtitle: formatDate(today),
      children: [
        DetailFacts([
          ('${people.length}', people.length == 1 ? 'Member came' : 'Members came'),
          (subs == null ? '…' : '${soon.length}', 'Package ends this week'),
          ('$again', 'Came more than once'),
        ]),
        if (people.isEmpty)
          const DetailEmpty('Nobody has checked in yet today.')
        else ...[
          if (soon.isNotEmpty) ...[
            const DetailHeading('Remind while they are here', trailing: 'Ends within 7 days'),
            DetailRows([
              for (final p in soon)
                _visitorRow(context, p.first, venueId,
                    subtitle: '${running(p.first.memberId)!.planName} · came at ${formatTime(p.last.checkedInAt)}',
                    value: left(running(p.first.memberId)!),
                    valueNote: 'ends ${formatShortDate(running(p.first.memberId)!.endDate!)}',
                    valueColor: brand.readable(brand.warning)),
            ]),
          ],
          if (subs != null) ...[
            const DetailHeading('The packages they are on'),
            for (final (plan, n, _) in detailTotals(people, (p) => running(p.first.memberId)?.planName ?? 'No package running', (p) => 1))
              DetailShare(
                icon: plan == 'No package running' ? Icons.person_off_outlined : Icons.card_membership_outlined,
                label: plan,
                value: '$n',
                share: DetailShare.of(n, people.length),
                color: blue,
              ),
          ],
          const DetailHeading('Everyone here today', trailing: 'Latest in first'),
          DetailRows([
            for (final p in people)
              () {
                final r = running(p.first.memberId);
                return _visitorRow(context, p.first, venueId,
                    subtitle: [
                      'Came at ${formatTime(p.last.checkedInAt)}',
                      if (p.length > 1) _plural(p.length, 'time', 'times'),
                    ].join(' · '),
                    value: r?.planName,
                    valueNote: r == null ? null : left(r));
              }(),
          ]),
        ],
      ],
    );
  }
}
