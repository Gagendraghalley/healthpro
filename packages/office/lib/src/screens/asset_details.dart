part of 'asset_screens.dart';

// What's behind each card of the asset register and the asset reports: the
// card is the summary, a tap opens the whole of it. Each asset opens as on
// the page.

IconData _categoryIcon(AssetCategory c) => switch (c) {
      AssetCategory.equipment => Icons.fitness_center_rounded,
      AssetCategory.machine => Icons.precision_manufacturing_outlined,
      AssetCategory.furniture => Icons.chair_outlined,
      AssetCategory.electronics => Icons.devices_other_outlined,
      AssetCategory.vehicle => Icons.directions_car_outlined,
      AssetCategory.building => Icons.home_work_outlined,
      AssetCategory.other => Icons.inventory_2_outlined,
    };

IconData _statusIcon(AssetStatus s) => switch (s) {
      AssetStatus.inUse => Icons.check_circle_outline_rounded,
      AssetStatus.underMaintenance => Icons.build_outlined,
      AssetStatus.damaged => Icons.report_problem_outlined,
      AssetStatus.lost => Icons.help_outline_rounded,
      AssetStatus.disposed => Icons.delete_outline_rounded,
    };

/// An asset as a row: its category, name, code, branch and how many, what it
/// cost and its condition; a tap opens it ([onOpen], once the details close).
Widget _assetRow(BuildContext context, Asset a, OfficeScope scope, void Function(Asset) onOpen, {String? value, String? note, Color? valueColor}) {
  final brand = context.brand;
  return DetailRow(
    leading: CircleAvatar(
        radius: 17, backgroundColor: brand.accent.withValues(alpha: 0.1), child: Icon(_categoryIcon(a.category), size: 17, color: brand.readable(brand.accent))),
    title: a.name,
    subtitle: [
      if (a.assetCode != null) a.assetCode!,
      a.category.label,
      if (scope.manyBranches) scope.branchName(a.venueId),
      if (a.quantity > 1) '${a.quantity} × ${formatNu(a.unitCost)}',
    ].join(' · '),
    value: value ?? formatNu(a.value),
    valueNote: note ?? a.status.label,
    valueColor: valueColor,
    onTap: () {
      Navigator.pop(context);
      onOpen(a);
    },
  );
}

/// The items still held: by category, by branch and by condition, and every
/// line of the register.
class _HeldDetails extends StatelessWidget {
  final List<Asset> assets;
  final OfficeScope scope;
  final void Function(Asset) onOpen;

  const _HeldDetails({required this.assets, required this.scope, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final held = [for (final a in assets) if (a.status.held) a]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final items = held.fold(0, (s, a) => s + a.quantity);
    final categories = detailTotals(held, (a) => a.category, (a) => a.quantity);
    final conditions = detailTotals(held, (a) => a.status, (a) => a.quantity);
    return DetailsDialog(
      icon: Icons.inventory_2_outlined,
      color: brand.accent,
      title: 'Items held',
      subtitle: 'Everything still ${scope.organisationName}\'s',
      children: [
        DetailFacts([
          ('$items', items == 1 ? 'Item' : 'Items'),
          ('${held.length}', 'Lines in the register'),
          ('${categories.length}', categories.length == 1 ? 'Category' : 'Categories'),
        ]),
        if (held.isEmpty)
          const DetailEmpty('Nothing is held now.')
        else ...[
          const DetailHeading('By category'),
          for (final (category, qty, lines) in categories)
            DetailShare(
              icon: _categoryIcon(category),
              label: category.label,
              note: detailCount(lines, 'line'),
              value: detailCount(qty, 'item'),
              share: DetailShare.of(qty, items),
              color: brand.accent,
            ),
          if (scope.manyBranches) ...[
            const DetailHeading('By branch'),
            for (final (branch, qty, lines) in detailTotals(held, (a) => scope.branchName(a.venueId), (a) => a.quantity))
              DetailShare(
                icon: Icons.store_mall_directory_outlined,
                label: branch,
                note: detailCount(lines, 'line'),
                value: detailCount(qty, 'item'),
                share: DetailShare.of(qty, items),
                color: brand.accent,
              ),
          ],
          const DetailHeading('Their condition'),
          for (final (status, qty, _) in conditions)
            DetailShare(
              icon: _statusIcon(status),
              label: status.label,
              value: detailCount(qty, 'item'),
              share: DetailShare.of(qty, items),
              color: status == AssetStatus.inUse ? brand.success : brand.warning,
            ),
          DetailHeading('Every line', trailing: 'A to Z'),
          DetailRows([for (final a in held) _assetRow(context, a, scope, onOpen)]),
        ],
      ],
    );
  }
}

/// What the held items cost: by category, by branch and by the year bought,
/// what isn't in Expenses yet, and the costliest.
class _CostDetails extends StatelessWidget {
  final List<Asset> assets;
  final OfficeScope scope;
  final void Function(Asset) onOpen;

  const _CostDetails({required this.assets, required this.scope, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final held = [for (final a in assets) if (a.status.held) a]..sort((a, b) => b.value.compareTo(a.value));
    final total = held.fold(0, (s, a) => s + a.value);
    final items = held.fold(0, (s, a) => s + a.quantity);
    final notInExpenses = [for (final a in held) if (a.canAddToExpenses && a.value > 0) a];
    final years = detailTotals(held, (a) => a.boughtOn == null ? 'Not recorded' : '${a.boughtOn!.year}', (a) => a.value)
      ..sort((a, b) => b.$1.compareTo(a.$1));
    return DetailsDialog(
      icon: Icons.savings_outlined,
      color: brand.success,
      title: 'What they cost',
      subtitle: 'Everything still held',
      children: [
        DetailFacts([
          (formatNu(total), 'In all'),
          (items == 0 ? '–' : formatNu((total / items).round()), 'An item, on average'),
          (held.isEmpty ? '–' : formatNu(held.first.value), held.isEmpty ? 'Costliest' : 'Costliest: ${held.first.name}'),
        ]),
        if (notInExpenses.isNotEmpty)
          DetailNote(
            icon: Icons.receipt_long_outlined,
            text: '${detailCount(notInExpenses.length, 'line')}, ${formatNu(notInExpenses.fold(0, (s, a) => s + a.value))}, '
                '${notInExpenses.length == 1 ? 'is' : 'are'} not in Expenses yet. Open one to add it.',
          ),
        if (held.isEmpty)
          const DetailEmpty('Nothing is held now.')
        else ...[
          const DetailHeading('By category'),
          for (final (category, value, lines) in detailTotals(held, (a) => a.category, (a) => a.value))
            DetailShare(
              icon: _categoryIcon(category),
              label: category.label,
              note: detailCount(lines, 'line'),
              value: formatNu(value),
              share: DetailShare.of(value, total),
              color: brand.success,
            ),
          if (scope.manyBranches) ...[
            const DetailHeading('By branch'),
            for (final (branch, value, lines) in detailTotals(held, (a) => scope.branchName(a.venueId), (a) => a.value))
              DetailShare(
                icon: Icons.store_mall_directory_outlined,
                label: branch,
                note: detailCount(lines, 'line'),
                value: formatNu(value),
                share: DetailShare.of(value, total),
                color: brand.success,
              ),
          ],
          const DetailHeading('By the year bought'),
          for (final (year, value, lines) in years)
            DetailShare(
              icon: Icons.event_outlined,
              label: year,
              note: detailCount(lines, 'line'),
              value: formatNu(value),
              share: DetailShare.of(value, total),
              color: brand.success,
            ),
          DetailHeading('The costliest', trailing: held.length > 10 ? 'Top 10 of ${held.length}' : null),
          DetailRows([for (final a in held.take(10)) _assetRow(context, a, scope, onOpen)]),
        ],
      ],
    );
  }
}

/// Damaged or with the repairer: how many of each, what they cost, and each
/// one; [onShowList] shows them in the register instead.
class _AttentionDetails extends StatelessWidget {
  final List<Asset> assets;
  final OfficeScope scope;
  final void Function(Asset) onOpen;
  final VoidCallback onShowList;

  const _AttentionDetails({required this.assets, required this.scope, required this.onOpen, required this.onShowList});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final list = [
      for (final a in assets)
        if (a.status == AssetStatus.underMaintenance || a.status == AssetStatus.damaged) a,
    ]..sort((a, b) => a.status == b.status ? a.name.compareTo(b.name) : (a.status == AssetStatus.damaged ? -1 : 1));
    final repairing = list.where((a) => a.status == AssetStatus.underMaintenance).length;
    final damaged = list.length - repairing;
    final value = list.fold(0, (s, a) => s + a.value);
    return DetailsDialog(
      icon: Icons.build_outlined,
      color: list.isEmpty ? brand.muted : brand.warning,
      title: 'Need attention',
      subtitle: 'Damaged, or with the repairer',
      actions: [
        if (list.isNotEmpty)
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              onShowList();
            },
            child: const Text('Show them in the register'),
          ),
      ],
      children: [
        DetailFacts([
          ('${list.length}', 'Need attention'),
          ('$damaged', 'Damaged'),
          ('$repairing', 'With the repairer'),
        ]),
        if (list.isEmpty)
          const DetailEmpty('Nothing is damaged or with the repairer.')
        else ...[
          DetailNote(icon: Icons.savings_outlined, text: 'Together they cost ${formatNu(value)}.', color: brand.muted),
          const DetailHeading('By category'),
          for (final (category, n, _) in detailTotals(list, (a) => a.category, (a) => 1))
            DetailShare(icon: _categoryIcon(category), label: category.label, value: '$n', share: DetailShare.of(n, list.length), color: brand.warning),
          const DetailHeading('Each one', trailing: 'Damaged first'),
          DetailRows([
            for (final a in list)
              _assetRow(context, a, scope, onOpen,
                  valueColor: a.status == AssetStatus.damaged ? brand.readable(brand.danger) : brand.readable(brand.warning),
                  value: a.status.label,
                  note: formatNu(a.value)),
          ]),
        ],
      ],
    );
  }
}

/// Services due within two weeks or overdue, the soonest first, and how
/// many are booked later.
class _ServiceDueDetails extends StatelessWidget {
  final List<Asset> assets;
  final DateTime today;
  final OfficeScope scope;
  final void Function(Asset) onOpen;

  const _ServiceDueDetails({required this.assets, required this.today, required this.scope, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final due = [for (final a in assets) if (a.serviceDue(today)) a]..sort((a, b) => a.nextServiceOn!.compareTo(b.nextServiceOn!));
    final overdue = due.where((a) => a.nextServiceOn!.isBefore(today)).length;
    final later = assets.where((a) => a.status.held && a.nextServiceOn != null && !a.serviceDue(today)).length;
    final none = assets.where((a) => a.status.held && a.nextServiceOn == null).length;
    return DetailsDialog(
      icon: Icons.event_repeat_outlined,
      color: due.isEmpty ? brand.muted : brand.warning,
      title: 'Service due',
      subtitle: 'Overdue, or by ${formatDate(today.add(const Duration(days: 14)))}',
      actions: [
        ButtonShortcut(
          'R',
          label: 'Reports',
          child: FilledButton(
            onPressed: () {
              final router = GoRouter.of(context);
              Navigator.pop(context);
              router.go(OfficeRoutes.assetReportsFor(scope.venueId));
            },
            child: ShortcutLabel('Reports', 'R'),
          ),
        ),
      ],
      children: [
        DetailFacts([
          ('${due.length}', 'Service due'),
          ('$overdue', 'Overdue'),
          ('${due.length - overdue}', 'In the next 2 weeks'),
        ]),
        if (later > 0 || none > 0)
          DetailNote(
            icon: Icons.info_outline_rounded,
            text: [
              if (later > 0) '${detailCount(later, 'more has', 'more have')} a service booked later',
              if (none > 0) '${detailCount(none, 'line has', 'lines have')} no service date',
            ].join('; '),
            color: brand.muted,
          ),
        if (due.isEmpty)
          const DetailEmpty('No service is due in the next 2 weeks.')
        else ...[
          const DetailHeading('The soonest first'),
          DetailRows([
            for (final a in due)
              () {
                final days = BhutanTime.daysBetween(today, a.nextServiceOn!);
                return _assetRow(
                  context,
                  a,
                  scope,
                  onOpen,
                  value: formatShortDate(a.nextServiceOn!),
                  note: days < 0 ? 'Overdue by ${detailCount(-days, 'day')}' : (days == 0 ? 'Today' : 'In ${detailCount(days, 'day')}'),
                  valueColor: days < 0 ? brand.readable(brand.danger) : null,
                );
              }(),
          ]),
        ],
      ],
    );
  }
}

/// One card of the asset reports: what happened of [kind] (maintenance with
/// repairs) in the period: the figures, by asset, by who did it, by branch,
/// and every record; [onFilter] shows them in the list instead.
class _EventsDetails extends StatelessWidget {
  final AssetEventKind kind;
  final String title;
  final IconData icon;
  final Color color;
  final List<AssetEvent> events;
  final DateTime from;
  final DateTime to;
  final String period;
  final Map<String, Asset> byId;
  final OfficeScope scope;
  final void Function(String assetId) onOpen;
  final VoidCallback onFilter;

  const _EventsDetails({
    required this.kind,
    required this.title,
    required this.icon,
    required this.color,
    required this.events,
    required this.from,
    required this.to,
    required this.period,
    required this.byId,
    required this.scope,
    required this.onOpen,
    required this.onFilter,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final service = kind == AssetEventKind.maintenance;
    final kinds = service ? const {AssetEventKind.maintenance, AssetEventKind.repair} : {kind};
    final list = [
      for (final e in events)
        if (kinds.contains(e.kind) && !e.happenedOn.isBefore(from) && !e.happenedOn.isAfter(to)) e,
    ]..sort((a, b) => b.happenedOn.compareTo(a.happenedOn));
    final amount = list.fold(0, (s, e) => s + e.amount);
    final items = list.fold(0, (s, e) => s + e.quantity);
    final inExpenses = list.where((e) => e.expenseId != null).length;
    String nameOf(AssetEvent e) => byId[e.assetId]?.name ?? 'An asset';
    // Money for all but write-offs, which count items (what they fetched is the note).
    final money = kind != AssetEventKind.disposed;
    int measure(AssetEvent e) => money ? e.amount : e.quantity;
    String shown(int v) => money ? formatNu(v) : detailCount(v, 'item');
    final whole = money ? amount : items;
    return DetailsDialog(
      icon: icon,
      color: color,
      title: title,
      subtitle: period,
      actions: [
        if (list.isNotEmpty)
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              onFilter();
            },
            child: const Text('Show them in the list'),
          ),
      ],
      children: [
        DetailFacts(switch (kind) {
          AssetEventKind.maintenance || AssetEventKind.repair => [
              (formatNu(amount), 'Cost'),
              ('${list.length}', 'Done'),
              ('$inExpenses', 'In Expenses'),
            ],
          AssetEventKind.disposed => [
              ('$items', items == 1 ? 'Item written off' : 'Items written off'),
              (formatNu(amount), 'Recovered'),
              ('${list.length}', 'Times recorded'),
            ],
          _ => [
              (formatNu(amount), 'Value lost'),
              ('$items', items == 1 ? 'Item' : 'Items'),
              ('${list.length}', 'Times recorded'),
            ],
        }),
        if (list.isEmpty)
          DetailEmpty('Nothing recorded in $period.')
        else ...[
          if (service) ...[
            const DetailHeading('Maintenance and repairs'),
            for (final (k, sum, count) in detailTotals(list, (e) => e.kind, (e) => e.amount))
              DetailShare(
                icon: k == AssetEventKind.repair ? Icons.handyman_outlined : Icons.build_outlined,
                label: k.label,
                note: detailCount(count, 'time'),
                value: formatNu(sum),
                share: DetailShare.of(sum, amount),
                color: color,
              ),
          ],
          const DetailHeading('By asset'),
          for (final (name, sum, count) in detailTotals(list, nameOf, measure))
            DetailShare(
              icon: Icons.inventory_2_outlined,
              label: name,
              note: detailCount(count, 'time'),
              value: shown(sum),
              share: DetailShare.of(sum, whole),
              color: color,
            ),
          if (service) ...[
            const DetailHeading('Who did it'),
            for (final (who, sum, count) in detailTotals(list, (e) => e.doneBy ?? 'Not recorded', (e) => e.amount))
              DetailShare(
                icon: Icons.engineering_outlined,
                label: who,
                note: detailCount(count, 'time'),
                value: formatNu(sum),
                share: DetailShare.of(sum, amount),
                color: color,
              ),
          ],
          if (scope.manyBranches) ...[
            const DetailHeading('By branch'),
            for (final (branch, sum, count) in detailTotals(list, (e) => scope.branchName(e.venueId), measure))
              DetailShare(
                icon: Icons.store_mall_directory_outlined,
                label: branch,
                note: detailCount(count, 'time'),
                value: shown(sum),
                share: DetailShare.of(sum, whole),
                color: color,
              ),
          ],
          DetailHeading('Every record', trailing: 'Newest first'),
          DetailRows([
            for (final e in list)
              DetailRow(
                leading: CircleAvatar(radius: 17, backgroundColor: color.withValues(alpha: 0.12), child: Icon(icon, size: 17, color: brand.readable(color))),
                title: nameOf(e),
                subtitle: [
                  formatDate(e.happenedOn),
                  if (service) e.kind.label,
                  if (e.quantity > 1) detailCount(e.quantity, 'item'),
                  if (e.doneBy != null) e.doneBy!,
                  if (e.note != null) e.note!,
                ].join(' · '),
                value: e.amount == 0 ? null : formatNu(e.amount),
                valueNote: e.expenseId != null ? 'In Expenses' : (e.amount == 0 ? null : e.amountLabel),
                onTap: byId.containsKey(e.assetId)
                    ? () {
                        Navigator.pop(context);
                        onOpen(e.assetId);
                      }
                    : null,
              ),
          ]),
        ],
      ],
    );
  }
}
