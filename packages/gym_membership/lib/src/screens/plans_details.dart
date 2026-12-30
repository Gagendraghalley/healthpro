part of 'staff_screens.dart';

// What's behind the four numbers on Memberships & packages: each is a
// summary, a tap opens the whole of it. A package's row opens it to edit; a
// member's opens their page (for who sees members).

/// Sold: paid and not voided, as PlanStats counts them.
bool _sold(GymSubscription s) => s.status == SubscriptionStatus.active || s.status == SubscriptionStatus.expired;

/// When it was sold.
DateTime _soldOn(GymSubscription s) => BhutanTime.toBhutan(s.activatedAt ?? s.requestedAt);

/// 'Nu 1,500 / 1 month', or 'Free / 1 month'.
String _priceOf(GymPlan p) => '${p.price == 0 ? 'Free' : formatNu(p.price)} / ${formatDuration(p.durationDays)}';

/// The last twelve months, this one last.
List<DateTime> _lastMonths(DateTime today) => [for (var i = 11; i >= 0; i--) DateTime(today.year, today.month - i)];

/// Bars of [subs] month by month, [value] of each (1 counts them).
DetailBars _byMonth(List<GymSubscription> subs, DateTime today, Color color, int Function(GymSubscription) value,
    {required String Function(int) tip, String Function(int)? valueLabel}) {
  final months = _lastMonths(today);
  int sum(DateTime m) => subs.where((s) => _soldOn(s).year == m.year && _soldOn(s).month == m.month).fold(0, (n, s) => n + value(s));
  return DetailBars(
    bars: [
      for (final (i, m) in months.indexed)
        (label: i == 11 ? 'Now' : (i % 3 == 2 ? formatMonth(m).substring(0, 3) : ''), tip: '${formatMonth(m)}: ${tip(sum(m))}', value: sum(m)),
    ],
    selected: 11,
    color: color,
    valueLabel: valueLabel,
    empty: 'Nothing sold in the last twelve months.',
  );
}

/// The details' rows that leave them: [onTap] after closing them.
VoidCallback _closingThen(BuildContext context, VoidCallback onTap) => () {
      Navigator.pop(context);
      onTap();
    };

/// A package as a row: its price and length, [value] on the right; a tap
/// opens it to edit.
Widget _planRow(BuildContext context, GymPlan p, ValueChanged<GymPlan> onEdit, {String? value, String? valueNote}) => DetailRow(
      title: p.name,
      subtitle: [_priceOf(p), if (!p.isActive) 'hidden'].join(' · '),
      value: value,
      valueNote: valueNote,
      onTap: _closingThen(context, () => onEdit(p)),
    );

/// A package sold, as a row: who, what and when; their page for [venueId]
/// when [openMember].
Widget _saleRow(BuildContext context, GymSubscription s, String venueId, bool openMember, {String? value, String? valueNote, Color? valueColor}) {
  final name = (s.memberName ?? '').trim().isEmpty ? 'Member' : s.memberName!.trim();
  return DetailRow(
    leading: PersonAvatar(name: name, radius: 17),
    title: name,
    subtitle: [s.planName, if (s.memberCode != null) s.memberCode!].join(' · '),
    value: value,
    valueNote: valueNote,
    valueColor: valueColor,
    onTap: s.gymMemberId == null || !openMember
        ? null
        : () {
            final router = GoRouter.of(context);
            Navigator.pop(context);
            router.go(GymRoutes.memberFor(venueId, s.gymMemberId!));
          },
  );
}

/// The packages on sale and hidden: each one's price, members on it and
/// times sold.
class _OnSaleDetails extends StatelessWidget {
  final List<GymPlan> plans;
  final Map<String, PlanStats> stats;
  final ValueChanged<GymPlan> onEdit;

  const _OnSaleDetails({required this.plans, required this.stats, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final onSale = plans.where((p) => p.isActive).toList()..sort((a, b) => a.price.compareTo(b.price));
    final hidden = plans.where((p) => !p.isActive).toList();
    final prices = [for (final p in onSale) p.price];
    String row(GymPlan p) => detailCount(stats[p.id]!.activeMembers, 'member');
    return DetailsDialog(
      icon: Icons.sell_rounded,
      color: BrandColors.orange,
      title: 'On sale',
      subtitle: 'What the front desk sells',
      children: [
        DetailFacts([
          ('${onSale.length}', onSale.length == 1 ? 'Package on sale' : 'Packages on sale'),
          ('${hidden.length}', 'Hidden'),
          (
            prices.isEmpty ? '–' : (prices.first == prices.last ? formatNu(prices.first) : '${formatNu(prices.first)} – ${formatNu(prices.last)}'),
            'Prices'
          ),
        ]),
        const DetailHeading('On sale', trailing: 'Cheapest first · tap to edit'),
        if (onSale.isEmpty)
          const DetailEmpty('Nothing is on sale: the desk can\'t sell a package.')
        else
          DetailRows([for (final p in onSale) _planRow(context, p, onEdit, value: row(p), valueNote: '${stats[p.id]!.sold} sold')]),
        if (hidden.isNotEmpty) ...[
          const DetailHeading('Hidden', trailing: 'Not sold at the desk'),
          DetailRows([for (final p in hidden) _planRow(context, p, onEdit, value: row(p), valueNote: '${stats[p.id]!.sold} sold')]),
        ],
      ],
    );
  }
}

/// The members a package covers today: by package, whose ends this week, and
/// everyone, the soonest to end first.
class _OnPackageDetails extends StatelessWidget {
  final List<GymPlan> plans;
  final Map<String, PlanStats> stats;
  final List<GymSubscription> subs;
  final DateTime today;
  final String venueId;
  final bool openMember;

  const _OnPackageDetails(
      {required this.plans, required this.stats, required this.subs, required this.today, required this.venueId, required this.openMember});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final blue = themeTone(context, BrandColors.blue);
    // Each member once, on the package that ends last.
    final current = <String, GymSubscription>{};
    for (final s in subs.where((s) => s.isCurrentOn(today))) {
      final had = current[s.memberId];
      if (had == null || s.daysLeftOn(today) > had.daysLeftOn(today)) current[s.memberId] = s;
    }
    final people = current.values.toList()..sort((a, b) => a.daysLeftOn(today).compareTo(b.daysLeftOn(today)));
    bool renewed(GymSubscription s) => subs.any((o) => o.memberId == s.memberId && o.isUpcomingOn(today));
    final ending = people.where((s) => s.daysLeftOn(today) <= 7 && !renewed(s)).toList();
    final total = stats.values.fold(0, (sum, s) => sum + s.activeMembers);
    String left(GymSubscription s) => s.daysLeftOn(today) <= 1 ? 'Last day today' : '${s.daysLeftOn(today)} days left';
    return DetailsDialog(
      icon: Icons.groups_rounded,
      color: BrandColors.blue,
      title: 'Members on a package',
      subtitle: 'Covered today, ${formatDate(today)}',
      children: [
        DetailFacts([
          ('${people.length}', people.length == 1 ? 'Member covered' : 'Members covered'),
          ('${ending.length}', 'Ends this week'),
          ('${subs.where((s) => s.isUpcomingOn(today)).length}', 'Starts later'),
        ]),
        if (people.isEmpty)
          const DetailEmpty('No member is on a package today.')
        else ...[
          const DetailHeading('By package', trailing: 'Members on it today'),
          for (final p in [...plans.where((p) => stats[p.id]!.activeMembers > 0)]
            ..sort((a, b) => stats[b.id]!.activeMembers.compareTo(stats[a.id]!.activeMembers)))
            DetailShare(
              icon: Icons.card_membership_outlined,
              label: p.name,
              note: _priceOf(p),
              value: '${stats[p.id]!.activeMembers}',
              share: DetailShare.of(stats[p.id]!.activeMembers, total),
              color: blue,
            ),
          if (ending.isNotEmpty) ...[
            const DetailHeading('Ends this week', trailing: 'Nothing after it'),
            DetailRows([
              for (final s in ending)
                _saleRow(context, s, venueId, openMember,
                    value: left(s), valueNote: 'ends ${formatShortDate(s.endDate!)}', valueColor: brand.readable(brand.warning)),
            ]),
          ],
          const DetailHeading('Everyone covered today', trailing: 'Soonest to end first'),
          DetailRows([
            for (final s in people) _saleRow(context, s, venueId, openMember, value: left(s), valueNote: 'ends ${formatShortDate(s.endDate!)}'),
          ]),
        ],
      ],
    );
  }
}

/// The packages by times sold, the best seller's year month by month, and
/// its latest sales.
class _BestSellerDetails extends StatelessWidget {
  final List<GymPlan> plans;
  final Map<String, PlanStats> stats;
  final List<GymSubscription> subs;
  final GymPlan? best;
  final DateTime today;
  final String venueId;
  final bool openMember;
  final ValueChanged<GymPlan> onEdit;

  const _BestSellerDetails({
    required this.plans,
    required this.stats,
    required this.subs,
    required this.best,
    required this.today,
    required this.venueId,
    required this.openMember,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final amber = themeTone(context, BrandColors.amber);
    final sold = stats.values.fold(0, (sum, s) => sum + s.sold);
    final ranked = [...plans.where((p) => stats[p.id]!.sold > 0)]..sort((a, b) => stats[b.id]!.sold.compareTo(stats[a.id]!.sold));
    final b = best;
    final its = b == null ? const <GymSubscription>[] : ([...subs.where((s) => _sold(s) && s.planId == b.id)]
      ..sort((x, y) => _soldOn(y).compareTo(_soldOn(x))));
    return DetailsDialog(
      icon: Icons.workspace_premium_rounded,
      color: BrandColors.amber,
      title: 'Best seller',
      subtitle: b == null ? 'Nothing sold yet' : b.name,
      actions: [if (b != null) TextButton(onPressed: _closingThen(context, () => onEdit(b)), child: Text('Edit ${b.name}'))],
      children: [
        DetailFacts([
          (b == null ? '–' : '${stats[b.id]!.sold}', 'Times sold'),
          (b == null ? '–' : '${(DetailShare.of(stats[b.id]!.sold, sold) * 100).round()}%', 'Of all sales'),
          (b == null ? '–' : formatNu(stats[b.id]!.revenue), 'Brought in'),
        ]),
        if (b == null)
          const DetailEmpty('No package has been sold yet.')
        else ...[
          const DetailHeading('Every package, by times sold'),
          for (final p in ranked)
            DetailShare(
              icon: p.id == b.id ? Icons.workspace_premium_rounded : Icons.card_membership_outlined,
              label: p.name,
              note: '${_priceOf(p)} · ${formatNu(stats[p.id]!.revenue)}',
              value: '${stats[p.id]!.sold}',
              share: DetailShare.of(stats[p.id]!.sold, sold),
              color: amber,
            ),
          DetailHeading('${b.name}, month by month', trailing: 'Times sold'),
          _byMonth(its, today, amber, (s) => 1, tip: (n) => detailCount(n, 'sale')),
          const DetailHeading('Its latest sales'),
          DetailRows([
            for (final s in its.take(10))
              _saleRow(context, s, venueId, openMember, value: formatNu(s.price), valueNote: formatShortDate(_soldOn(s))),
          ]),
        ],
      ],
    );
  }
}

/// What the packages brought in: month by month, by package, the discounts
/// given, and the latest sales.
class _PackageSalesDetails extends StatelessWidget {
  final List<GymPlan> plans;
  final Map<String, PlanStats> stats;
  final List<GymSubscription> subs;
  final DateTime today;
  final String venueId;
  final bool openMember;

  const _PackageSalesDetails(
      {required this.plans, required this.stats, required this.subs, required this.today, required this.venueId, required this.openMember});

  @override
  Widget build(BuildContext context) {
    final green = themeTone(context, BrandColors.green);
    final planIds = {for (final p in plans) p.id};
    final sales = [...subs.where((s) => _sold(s) && planIds.contains(s.planId))]..sort((a, b) => _soldOn(b).compareTo(_soldOn(a)));
    final revenue = stats.values.fold(0, (sum, s) => sum + s.revenue);
    final discounts = sales.fold(0, (sum, s) => sum + ((s.listPrice ?? s.price) - s.price).clamp(0, 1 << 31));
    final ranked = [...plans.where((p) => stats[p.id]!.revenue > 0)]..sort((a, b) => stats[b.id]!.revenue.compareTo(stats[a.id]!.revenue));
    return DetailsDialog(
      icon: Icons.payments_rounded,
      color: BrandColors.green,
      title: 'Package sales',
      subtitle: 'Everything sold, at the price paid',
      children: [
        DetailFacts([
          (formatNu(revenue), 'Brought in'),
          ('${sales.length}', sales.length == 1 ? 'Package sold' : 'Packages sold'),
          (sales.isEmpty ? '–' : formatNu((revenue / sales.length).round()), 'On average'),
        ]),
        if (sales.isEmpty)
          const DetailEmpty('No package has been sold yet.')
        else ...[
          const DetailHeading('Month by month', trailing: 'The last twelve'),
          _byMonth(sales, today, green, (s) => s.price, tip: formatNu),
          const DetailHeading('By package'),
          for (final p in ranked)
            DetailShare(
              icon: Icons.card_membership_outlined,
              label: p.name,
              note: detailCount(stats[p.id]!.sold, 'sale'),
              value: formatNu(stats[p.id]!.revenue),
              share: DetailShare.of(stats[p.id]!.revenue, revenue),
              color: green,
            ),
          if (discounts > 0)
            DetailNote(
              icon: Icons.local_offer_outlined,
              text: '${formatNu(discounts)} given in discounts and offers, below the list price.',
              color: context.brand.muted,
            ),
          DetailHeading('The latest sales', trailing: sales.length > 20 ? 'The last 20 of ${sales.length}' : null),
          DetailRows([
            for (final s in sales.take(20))
              _saleRow(context, s, venueId, openMember, value: formatNu(s.price), valueNote: formatShortDate(_soldOn(s))),
          ]),
        ],
      ],
    );
  }
}
