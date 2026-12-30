part of 'staff_screens.dart';

// What's behind each card of the Staff list: the card is the summary, a tap
// opens the whole of it. Each person opens as on the page.

/// How long someone stayed or has been here: '20 days', '7 months', '2.5 years'.
String _stay(int days) => days < 60
    ? detailCount(days, 'day')
    : (days < 730 ? detailCount((days / 30.4).round(), 'month') : '${(days / 365).toStringAsFixed(1)} years');

/// A person as a row; a tap opens them ([onOpen], once the details close).
Widget _personRow(BuildContext context, Employee e, OfficeScope scope, void Function(Employee) onOpen,
        {List<String> more = const [], String? value, String? valueNote}) =>
    DetailRow(
      leading: PersonAvatar(name: e.fullName, radius: 17),
      title: e.fullName,
      subtitle: [e.position ?? 'Staff', if (scope.manyBranches) scope.branchName(e.venueId), ...more].join(' · '),
      value: value,
      valueNote: valueNote,
      onTap: () {
        Navigator.pop(context);
        onOpen(e);
      },
    );

/// Who works here now: by branch, by position, how long they've been here,
/// and everyone, the newest first.
class _WorkingDetails extends StatelessWidget {
  final List<Employee> all;
  final DateTime today;
  final OfficeScope scope;
  final void Function(Employee) onOpen;

  const _WorkingDetails({required this.all, required this.today, required this.scope, required this.onOpen});

  static const _spans = [(0, 91, 'Under 3 months'), (91, 365, '3 months to a year'), (365, 1095, '1 to 3 years'), (1095, null, 'Over 3 years')];

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final current = [for (final e in all) if (e.current(today)) e]..sort((a, b) => b.joinedOn.compareTo(a.joinedOn));
    final n = current.length;
    final onApp = current.where((e) => e.onTeam).length;
    final thisYear = current.where((e) => e.joinedOn.year == today.year).length;
    return DetailsDialog(
      icon: Icons.badge_outlined,
      color: brand.accent,
      title: 'Working here',
      subtitle: '${scope.organisationName} · ${formatDate(today)}',
      children: [
        DetailFacts([
          ('$n', n == 1 ? 'Person' : 'People'),
          ('$onApp', 'Use the Health Pro app'),
          ('$thisYear', 'Joined in ${today.year}'),
        ]),
        if (current.isEmpty)
          const DetailEmpty('No one is working here now.')
        else ...[
          if (scope.manyBranches) ...[
            const DetailHeading('By branch'),
            for (final (branch, count, _) in detailTotals(current, (e) => scope.branchName(e.venueId), (e) => 1))
              DetailShare(
                  icon: Icons.store_mall_directory_outlined, label: branch, value: '$count', share: DetailShare.of(count, n), color: brand.accent),
          ],
          const DetailHeading('By position'),
          for (final (position, count, _) in detailTotals(current, (e) => e.position ?? 'No position given', (e) => 1))
            DetailShare(icon: Icons.work_outline_rounded, label: position, value: '$count', share: DetailShare.of(count, n), color: brand.accent),
          const DetailHeading('How long they have been here'),
          for (final (low, high, label) in _spans)
            () {
              final count = current.where((e) {
                final days = BhutanTime.daysBetween(e.joinedOn, today);
                return days >= low && (high == null || days < high);
              }).length;
              return DetailShare(icon: Icons.hourglass_bottom_rounded, label: label, value: '$count', share: DetailShare.of(count, n), color: brand.accent);
            }(),
          const DetailHeading('Everyone', trailing: 'Newest first'),
          DetailRows([
            for (final e in current)
              _personRow(context, e, scope, onOpen,
                  more: ['Joined ${formatShortDate(e.joinedOn)}'], valueNote: e.onTeam ? 'On the app' : null),
          ]),
        ],
      ],
    );
  }
}

/// A month's pay of everyone working here: how it adds up to take-home, by
/// branch, and each person, the highest first.
class _MonthlyPayDetails extends StatelessWidget {
  final List<Employee> all;
  final Map<String, EmployeePay> pay;
  final DateTime today;
  final OfficeScope scope;
  final void Function(Employee) onOpen;

  const _MonthlyPayDetails({required this.all, required this.pay, required this.today, required this.scope, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final current = [for (final e in all) if (e.current(today)) e];
    final paid = [for (final e in current) if ((pay[e.id]?.monthly ?? 0) > 0) e]
      ..sort((a, b) => pay[b.id]!.monthly.compareTo(pay[a.id]!.monthly));
    final unset = current.length - paid.length;
    final pays = [for (final e in paid) pay[e.id]!];
    final basic = pays.fold(0, (s, p) => s + p.basicPay);
    final monthly = pays.fold(0, (s, p) => s + p.monthly);
    final pf = pays.fold(0, (s, p) => s + (p.basicPay * p.pfPercent / 100).round());
    final takeHome = pays.fold(0, (s, p) => s + p.takeHome);
    final allowances = detailTotals([for (final p in pays) ...p.allowances], (l) => l.name.trim().isEmpty ? 'Allowance' : l.name.trim(), (l) => l.amount);
    final deductions = detailTotals([for (final p in pays) ...p.deductions], (l) => l.name.trim().isEmpty ? 'Deduction' : l.name.trim(), (l) => l.amount);
    return DetailsDialog(
      icon: Icons.payments_outlined,
      color: brand.success,
      title: 'Pay a month',
      subtitle: 'A full month, for everyone working here',
      children: [
        DetailFacts([
          (formatNu(monthly), 'Before deductions'),
          (formatNu(takeHome), 'To take home'),
          (paid.isEmpty ? '–' : formatNu((monthly / paid.length).round()), 'A person, on average'),
        ]),
        if (unset > 0)
          DetailNote(icon: Icons.info_outline_rounded, text: '${detailCount(unset, 'person has', 'people have')} no pay set yet. Open them to set it.'),
        if (paid.isEmpty)
          const DetailEmpty('No one has their pay set yet.')
        else ...[
          const DetailHeading('How it adds up'),
          DetailBox([
            DetailLine('Basic pay', formatNu(basic), bold: true),
            DetailLine('Allowances', '+ ${formatNu(monthly - basic)}', bold: true),
            for (final (name, sum, count) in allowances) DetailLine(name, '+ ${formatNu(sum)}', note: detailCount(count, 'person', 'people'), indent: true),
            DetailLine('Pay a month', formatNu(monthly), bold: true),
            DetailLine('Provident fund', '- ${formatNu(pf)}', indent: true),
            for (final (name, sum, count) in deductions) DetailLine(name, '- ${formatNu(sum)}', note: detailCount(count, 'person', 'people'), indent: true),
            const Divider(height: 14),
            DetailLine('To take home', formatNu(takeHome), bold: true, total: true, color: brand.readable(brand.success)),
          ]),
          if (scope.manyBranches) ...[
            const DetailHeading('By branch'),
            for (final (branch, sum, count) in detailTotals(paid, (e) => scope.branchName(e.venueId), (e) => pay[e.id]!.monthly))
              DetailShare(
                icon: Icons.store_mall_directory_outlined,
                label: branch,
                note: detailCount(count, 'person', 'people'),
                value: formatNu(sum),
                share: DetailShare.of(sum, monthly),
                color: brand.success,
              ),
          ],
          const DetailHeading('Each person', trailing: 'Highest first'),
          DetailRows([
            for (final e in paid)
              _personRow(context, e, scope, onOpen,
                  value: formatNu(pay[e.id]!.monthly), valueNote: 'takes home ${formatNu(pay[e.id]!.takeHome)}'),
          ]),
        ],
      ],
    );
  }
}

/// Who has left: by position, how long they stayed, and each one, the latest
/// first.
class _LeftDetails extends StatelessWidget {
  final List<Employee> all;
  final DateTime today;
  final OfficeScope scope;
  final void Function(Employee) onOpen;

  const _LeftDetails({required this.all, required this.today, required this.scope, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final left = [for (final e in all) if (!e.current(today)) e]..sort((a, b) => b.leftOn!.compareTo(a.leftOn!));
    final thisYear = left.where((e) => e.leftOn!.year == today.year).length;
    final stays = [for (final e in left) BhutanTime.daysBetween(e.joinedOn, e.leftOn!)];
    final average = stays.isEmpty ? null : (stays.fold(0, (s, d) => s + d) / stays.length).round();
    return DetailsDialog(
      icon: Icons.logout_rounded,
      color: brand.muted,
      title: 'Have left',
      subtitle: 'Kept for their payslips',
      children: [
        DetailFacts([
          ('${left.length}', left.length == 1 ? 'Person' : 'People'),
          ('$thisYear', 'Left in ${today.year}'),
          (average == null ? '–' : _stay(average), 'Stayed, on average'),
        ]),
        if (left.isEmpty)
          const DetailEmpty('No one has left.')
        else ...[
          const DetailHeading('By position'),
          for (final (position, count, _) in detailTotals(left, (e) => e.position ?? 'No position given', (e) => 1))
            DetailShare(icon: Icons.work_outline_rounded, label: position, value: '$count', share: DetailShare.of(count, left.length), color: brand.muted),
          const DetailHeading('Each one', trailing: 'Latest first'),
          DetailRows([
            for (final (i, e) in left.indexed)
              _personRow(context, e, scope, onOpen,
                  more: ['${formatShortDate(e.joinedOn)} to ${formatDate(e.leftOn!)}'], value: _stay(stays[i]), valueNote: 'stayed'),
          ]),
        ],
      ],
    );
  }
}

/// For the Overview's Staff: the same details as the staff list's Working here.
Widget officeStaffDetails(
        {required List<Employee> all, required DateTime today, required OfficeScope scope, required void Function(Employee) onOpen}) =>
    _WorkingDetails(all: all, today: today, scope: scope, onOpen: onOpen);
