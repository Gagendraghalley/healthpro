part of 'classes_screen.dart';

// What's behind the four numbers on Registered: each is a summary to date, a
// tap opens the whole of it. A member registered here opens their page (for
// who sees members); a non-member opens Register (for who registers).

/// Leaves the details for [route].
void _leaveFor(BuildContext context, String route) {
  final router = GoRouter.of(context);
  Navigator.pop(context);
  router.go(route);
}

/// Someone who booked, as a row: a member registered at the desk opens their
/// page when [openMember]; anyone else [onTap].
Widget _registrantRow(BuildContext context, ClassRegistrant p, String venueId,
    {required bool openMember, String? subtitle, String? value, String? valueNote, Color? valueColor, VoidCallback? onTap}) {
  final memberId = p.key.startsWith('m:') ? p.key.substring(2) : null;
  return DetailRow(
    leading: PersonAvatar(name: p.name, radius: 17),
    title: p.name,
    subtitle: subtitle,
    value: value,
    valueNote: valueNote,
    valueColor: valueColor,
    onTap: memberId != null && openMember ? () => _leaveFor(context, GymRoutes.memberFor(venueId, memberId)) : onTap,
  );
}

/// 'Yoga · 7 Nov', their latest class.
String _lastOf(ClassRegistrant p) => '${p.lastClass ?? 'Class'} · ${formatShortDate(p.lastDate)}';

/// '2 to come', or nothing.
String? _toCome(int n) => n > 0 ? '$n to come' : null;

/// Most booked first, then the latest.
List<ClassRegistrant> _byBookings(Iterable<ClassRegistrant> people) =>
    [...people]..sort((a, b) => b.bookings != a.bookings ? b.bookings.compareTo(a.bookings) : b.lastDate.compareTo(a.lastDate));

/// Each class's share of [total], by [count], the largest first; those with
/// none left out.
List<Widget> _classShares(List<ClassTally> classes, int Function(ClassTally) count, int total, Color color) => [
      for (final c in [...classes.where((c) => count(c) > 0)]..sort((a, b) => count(b).compareTo(count(a))))
        DetailShare(
          icon: c.isActive ? Icons.event_available_outlined : Icons.event_busy_outlined,
          label: c.name,
          note: [c.when, if (!c.isActive) 'off the timetable'].join(' · '),
          value: '${count(c)}',
          share: DetailShare.of(count(c), total),
          color: color,
        ),
    ];

/// Every place booked: still to come, by class, by weekday, members' and
/// non-members', and who books the most.
class _PlacesBookedDetails extends StatelessWidget {
  final ClassRegistrations r;
  final String venueId;
  final bool openMember;

  const _PlacesBookedDetails({required this.r, required this.venueId, required this.openMember});

  @override
  Widget build(BuildContext context) {
    final blue = themeTone(context, BrandColors.blue);
    final perDay = List.filled(7, 0);
    for (final c in r.classes) {
      perDay[c.weekday - 1] += c.bookings;
    }
    var byMembers = 0, byOthers = 0;
    for (final p in r.registrants) {
      p.isMember ? byMembers += p.bookings : byOthers += p.bookings;
    }
    final top = _byBookings(r.registrants).take(10).toList();
    return DetailsDialog(
      icon: Icons.event_seat_outlined,
      color: BrandColors.blue,
      title: 'Places booked',
      subtitle: 'Since the first booking',
      children: [
        DetailFacts([
          ('${r.bookings}', r.bookings == 1 ? 'Place booked' : 'Places booked'),
          ('${r.upcoming}', 'Still to come'),
          ('${r.cancelled}', 'Cancelled, not counted'),
        ]),
        const DetailHeading('By class', trailing: 'Places booked'),
        ..._classShares(r.classes, (c) => c.bookings, r.bookings, blue),
        const DetailHeading('By day of the week', trailing: 'Today is the bold one'),
        DetailBars(
          bars: [
            for (var d = 0; d < 7; d++)
              (label: weekdayNames[d].substring(0, 3), tip: '${weekdayNames[d]}: ${detailCount(perDay[d], 'place')}', value: perDay[d]),
          ],
          selected: BhutanTime.today().weekday - 1,
          color: blue,
          empty: 'No places booked yet.',
        ),
        const DetailHeading('Booked by'),
        DetailShare(
          icon: Icons.verified_user_outlined,
          label: 'Members',
          value: '$byMembers',
          share: DetailShare.of(byMembers, r.bookings),
          color: themeTone(context, BrandColors.green),
        ),
        DetailShare(
          icon: Icons.public_rounded,
          label: 'Non-members',
          note: 'On Health Pro, without a package here',
          value: '$byOthers',
          share: DetailShare.of(byOthers, r.bookings),
          color: context.brand.highlight,
        ),
        DetailHeading('Book the most', trailing: top.length < r.registrants.length ? 'Top ${top.length}' : null),
        DetailRows([
          for (final p in top)
            _registrantRow(context, p, venueId,
                openMember: openMember,
                subtitle: [p.isMember ? 'Member' : 'Non-member', _lastOf(p)].join(' · '),
                value: detailCount(p.bookings, 'place'),
                valueNote: _toCome(p.upcoming)),
        ]),
      ],
    );
  }
}

/// Everyone who has booked: members or not, new ones month by month, and all
/// of them, the latest first.
class _PeopleDetails extends StatelessWidget {
  final ClassRegistrations r;
  final String venueId;
  final bool openMember;

  const _PeopleDetails({required this.r, required this.venueId, required this.openMember});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final again = r.registrants.where((p) => p.bookings > 1).length;
    final coming = r.registrants.where((p) => p.upcoming > 0).length;
    // New people by the month of their first booking, the last twelve.
    final today = BhutanTime.today();
    final months = [for (var i = 11; i >= 0; i--) DateTime(today.year, today.month - i)];
    int newIn(DateTime m) => r.registrants.where((p) => p.firstDate.year == m.year && p.firstDate.month == m.month).length;
    return DetailsDialog(
      icon: Icons.groups_rounded,
      color: brand.pick(BrandColors.navy, brand.ink),
      title: 'People',
      subtitle: 'Everyone who has booked a class',
      children: [
        DetailFacts([
          ('${r.people}', r.people == 1 ? 'Person' : 'People'),
          ('$again', 'Booked more than once'),
          ('$coming', 'With a place to come'),
        ]),
        const DetailHeading('Members and non-members'),
        DetailShare(
          icon: Icons.verified_user_outlined,
          label: 'Members',
          value: '${r.members}',
          share: DetailShare.of(r.members, r.people),
          color: themeTone(context, BrandColors.green),
        ),
        DetailShare(
          icon: Icons.public_rounded,
          label: 'Non-members',
          note: 'On Health Pro, without a package here',
          value: '${r.nonMembers}',
          share: DetailShare.of(r.nonMembers, r.people),
          color: brand.highlight,
        ),
        const DetailHeading('New people, month by month', trailing: 'By their first booking'),
        DetailBars(
          bars: [
            for (final (i, m) in months.indexed)
              (
                label: i == 11 ? 'Now' : (i % 3 == 2 ? formatMonth(m).substring(0, 3) : ''),
                tip: '${formatMonth(m)}: ${detailCount(newIn(m), 'new person', 'new people')}',
                value: newIn(m),
              ),
          ],
          selected: 11,
          color: themeTone(context, BrandColors.blue),
          empty: 'Nobody new in the last twelve months.',
        ),
        const DetailHeading('Everyone', trailing: 'Latest class first'),
        DetailRows([
          for (final p in r.registrants)
            _registrantRow(context, p, venueId,
                openMember: openMember,
                subtitle: [p.isMember ? (p.memberCode ?? 'Member') : 'Non-member', _lastOf(p)].join(' · '),
                value: detailCount(p.bookings, 'place'),
                valueNote: _toCome(p.upcoming)),
        ]),
      ],
    );
  }
}

/// The members who book: the classes they go to and each of them, the most
/// booked first.
class _ClassMembersDetails extends StatelessWidget {
  final ClassRegistrations r;
  final String venueId;
  final bool openMember;

  const _ClassMembersDetails({required this.r, required this.venueId, required this.openMember});

  @override
  Widget build(BuildContext context) {
    final green = themeTone(context, BrandColors.green);
    final members = _byBookings(r.registrants.where((p) => p.isMember));
    final places = members.fold(0, (sum, p) => sum + p.bookings);
    return DetailsDialog(
      icon: Icons.verified_user_outlined,
      color: BrandColors.green,
      title: 'Members',
      subtitle: 'Members who have booked a class',
      children: [
        DetailFacts([
          ('${r.members}', r.members == 1 ? 'Member' : 'Members'),
          ('$places', 'Places they booked'),
          ('${(DetailShare.of(r.members, r.people) * 100).round()}%', 'Of everyone'),
        ]),
        if (members.isEmpty)
          const DetailEmpty('No member has booked a class yet.')
        else ...[
          const DetailHeading('The classes they book', trailing: 'Members in each'),
          ..._classShares(r.classes, (c) => c.members, r.members, green),
          DetailHeading('Every member', trailing: openMember ? 'Most booked first · tap to open' : 'Most booked first'),
          DetailRows([
            for (final p in members)
              _registrantRow(context, p, venueId,
                  openMember: openMember,
                  subtitle: [if (p.memberCode != null) p.memberCode!, _lastOf(p)].join(' · '),
                  value: detailCount(p.bookings, 'place'),
                  valueNote: _toCome(p.upcoming)),
          ]),
        ],
      ],
    );
  }
}

/// The non-members who book (on Health Pro, without a package here): the
/// classes they go to, and each of them to register.
class _NonMembersDetails extends StatelessWidget {
  final ClassRegistrations r;
  final String venueId;
  final bool canRegister;

  const _NonMembersDetails({required this.r, required this.venueId, required this.canRegister});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final others = _byBookings(r.registrants.where((p) => p.isNonMember));
    final places = others.fold(0, (sum, p) => sum + p.bookings);
    final again = others.where((p) => p.bookings > 1).length;
    return DetailsDialog(
      icon: Icons.public_rounded,
      color: BrandColors.orange,
      title: 'Non-members',
      subtitle: 'On Health Pro, without a package here',
      children: [
        DetailFacts([
          ('${r.nonMembers}', r.nonMembers == 1 ? 'Non-member' : 'Non-members'),
          ('$places', 'Places they booked'),
          ('$again', 'Came back'),
        ]),
        if (others.isEmpty)
          const DetailEmpty('Only members have booked so far.')
        else ...[
          if (canRegister)
            DetailNote(
              icon: Icons.person_add_alt_1_outlined,
              text: 'They found your classes on Health Pro. Tap one to register them as a member.',
              color: brand.readable(brand.highlight),
            ),
          const DetailHeading('The classes they book', trailing: 'Non-members in each'),
          ..._classShares(r.classes, (c) => c.nonMembers, r.nonMembers, brand.highlight),
          const DetailHeading('Every non-member', trailing: 'Most booked first'),
          DetailRows([
            for (final p in others)
              _registrantRow(context, p, venueId,
                  openMember: false,
                  subtitle: [if (p.contact.isNotEmpty) p.contact, _lastOf(p)].join(' · '),
                  value: detailCount(p.bookings, 'place'),
                  valueNote: _toCome(p.upcoming),
                  onTap: canRegister
                      ? () => _leaveFor(context, GymRoutes.registerEnquiryFor(venueId, name: p.name, phone: p.phone ?? ''))
                      : null),
          ]),
        ],
      ],
    );
  }
}
