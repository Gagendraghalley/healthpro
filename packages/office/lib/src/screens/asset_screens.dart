import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/office_models.dart';
import '../data/office_repository.dart';
import '../office_permissions.dart';
import '../office_routes.dart';
import '../shell/office_navigation.dart';
import '../widgets/office_widgets.dart';
import 'asset_import.dart';

part 'asset_details.dart';

IconData _iconOf(AssetCategory c) => switch (c) {
      AssetCategory.equipment => Icons.fitness_center_rounded,
      AssetCategory.machine => Icons.precision_manufacturing_outlined,
      AssetCategory.furniture => Icons.chair_outlined,
      AssetCategory.electronics => Icons.devices_other_outlined,
      AssetCategory.vehicle => Icons.directions_car_outlined,
      AssetCategory.building => Icons.home_work_outlined,
      AssetCategory.other => Icons.category_outlined,
    };

IconData _eventIcon(AssetEventKind k) => switch (k) {
      AssetEventKind.maintenance => Icons.build_outlined,
      AssetEventKind.repair => Icons.handyman_outlined,
      AssetEventKind.damaged => Icons.report_problem_outlined,
      AssetEventKind.lost => Icons.help_outline_rounded,
      AssetEventKind.disposed => Icons.delete_outline_rounded,
      AssetEventKind.backInUse => Icons.check_circle_outline_rounded,
    };

void _refreshAssets(WidgetRef ref, String orgId) {
  ref.invalidate(assetsProvider(orgId));
  ref.invalidate(assetEventsProvider(orgId));
}

/// Which assets the register shows.
enum _Show { held, inUse, attention, lost, disposed }

/// The asset register: everything the organisation owns at its branches
/// (equipment, machines, furniture...), its condition and value, and what
/// has happened to it.
class AssetsScreen extends StatelessWidget {
  final String venueId;
  final bool add;

  const AssetsScreen({super.key, required this.venueId, this.add = false});

  @override
  Widget build(BuildContext context) => OfficePage(
        venueId: venueId,
        title: 'Asset register',
        permissions: const [OfficePermission.assets],
        builder: (context, scope) => _Assets(scope: scope, add: add),
      );
}

class _Assets extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final bool add;

  const _Assets({required this.scope, required this.add});

  @override
  ConsumerState<_Assets> createState() => _AssetsState();
}

class _AssetsState extends ConsumerState<_Assets> {
  _Show _show = _Show.held;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  String get _org => widget.scope.organisationId;

  @override
  void initState() {
    super.initState();
    if (widget.add) WidgetsBinding.instance.addPostFrameCallback((_) => _edit());
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _edit([Asset? asset]) async {
    if (!mounted) return;
    final saved = await showAppDialog<bool>(context: context, builder: (_) => AssetFormDialog(scope: widget.scope, asset: asset));
    if (saved == true) _refreshAssets(ref, _org);
  }

  Future<void> _import(List<Asset> assets) async {
    final saved = await showAssetImport(context, ref, scope: widget.scope, assets: assets);
    if (saved && mounted) _refreshAssets(ref, _org);
  }

  Future<void> _open(Asset asset) async {
    await showAppDialog<void>(context: context, builder: (_) => AssetDialog(scope: widget.scope, assetId: asset.id));
  }

  bool _shows(Asset a) => switch (_show) {
        _Show.held => a.status.held,
        _Show.inUse => a.status == AssetStatus.inUse,
        _Show.attention => a.status == AssetStatus.underMaintenance || a.status == AssetStatus.damaged,
        _Show.lost => a.status == AssetStatus.lost,
        _Show.disposed => a.status == AssetStatus.disposed,
      };

  @override
  Widget build(BuildContext context) {
    final scope = widget.scope;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    return AppPage(
      title: 'Asset register',
      body: AsyncValueView<List<Asset>>(
        value: ref.watch(assetsProvider(_org)),
        onRetry: () => ref.invalidate(assetsProvider(_org)),
        data: (assets) {
          final today = BhutanTime.today();
          final held = assets.where((a) => a.status.held).toList();
          final attention = assets.where((a) => a.status == AssetStatus.underMaintenance || a.status == AssetStatus.damaged).toList();
          final due = held.where((a) => a.serviceDue(today)).length;
          final q = _search.text.trim().toLowerCase();
          final rows = [
            for (final a in assets)
              if (_shows(a) &&
                  (q.isEmpty ||
                      '${a.name} ${a.assetCode ?? ''} ${a.serialNo ?? ''} ${a.supplier ?? ''} ${a.category.label}'.toLowerCase().contains(q)))
                a,
          ];
          int count(bool Function(Asset) test) => assets.where(test).length;
          // Each card is the summary; a tap shows all that's behind it.
          void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);
          void reports() => context.go(OfficeRoutes.assetReportsFor(scope.venueId));
          final page = RefreshIndicator(
            onRefresh: () async => _refreshAssets(ref, _org),
            child: ListView(
              padding: pagePadding(context, top: 16, bottom: 40),
              children: [
                PageActions(
                  text: 'What ${scope.organisationName} owns, where it is, and its condition.',
                  children: [
                    if (wide)
                      OutlinedButton.icon(
                        onPressed: reports,
                        style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                        icon: const Icon(Icons.build_circle_outlined, size: 18),
                        label: ShortcutLabel('Reports', OfficeKeys.reports.label),
                      )
                    else
                      IconButton(tooltip: 'Reports', onPressed: reports, icon: const Icon(Icons.build_circle_outlined)),
                    ExportButton(
                      compact: MediaQuery.sizeOf(context).width < officeExportNamed,
                      fileName: '${scope.organisationName} assets ${isoDay(today)}',
                      load: () async => _sheet(assets),
                    ),
                    ImportButton(compact: MediaQuery.sizeOf(context).width < 1000, onPressed: () => _import(assets)),
                    FilledButton.icon(
                      onPressed: _edit,
                      style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: ShortcutLabel(wide ? 'Add asset' : 'Add', OfficeKeys.add.label),
                    ),
                  ],
                ),
                if (assets.isEmpty)
                  EmptyState(
                    icon: Icons.inventory_2_outlined,
                    art: Art3D.cardFileBox,
                    title: 'No assets yet',
                    message: 'Add your equipment, machines, furniture and the rest, with what each cost, to keep track of '
                        'maintenance, damage and loss.',
                    actionLabel: 'Add asset',
                    onAction: _edit,
                  )
                else ...[
                  ConsoleCells(columns: MediaQuery.sizeOf(context).width >= 1000 ? 4 : 2, spacing: 12, children: [
                    PosStat(
                      icon: Icons.inventory_2_outlined,
                      value: '${held.fold(0, (s, a) => s + a.quantity)}',
                      label: 'Items held',
                      note: detailCount(held.length, 'line'),
                      onTap: () => details(_HeldDetails(assets: assets, scope: scope, onOpen: _open)),
                    ),
                    PosStat(
                      icon: Icons.savings_outlined,
                      value: formatNu(held.fold(0, (s, a) => s + a.value)),
                      label: 'Cost',
                      note: 'Everything still held',
                      onTap: () => details(_CostDetails(assets: assets, scope: scope, onOpen: _open)),
                    ),
                    PosStat(
                      icon: Icons.build_outlined,
                      value: '${attention.length}',
                      label: 'Attention',
                      note: 'Damaged or at repair',
                      onTap: () => details(_AttentionDetails(
                          assets: assets, scope: scope, onOpen: _open, onShowList: () => setState(() => _show = _Show.attention))),
                    ),
                    PosStat(
                      icon: Icons.event_repeat_outlined,
                      value: '$due',
                      label: 'Service due',
                      note: 'Overdue or in 2 weeks',
                      onTap: () => details(_ServiceDueDetails(assets: assets, today: today, scope: scope, onOpen: _open)),
                    ),
                  ]),
                  const SizedBox(height: 20),
                  PosFinder(
                    search: _search,
                    hint: 'Name, tag, serial or supplier',
                    focus: _searchFocus,
                    shortcut: OfficeKeys.find.label,
                    trailing: [if (ShortcutHint.shows(context)) const ShortcutsButton()],
                    onSearch: () => setState(() {}),
                    tabs: [
                      for (final (show, label, n) in [
                        (_Show.held, 'All held', held.length),
                        (_Show.inUse, 'In use', count((a) => a.status == AssetStatus.inUse)),
                        (_Show.attention, 'Need attention', attention.length),
                        (_Show.lost, 'Lost', count((a) => a.status == AssetStatus.lost)),
                        (_Show.disposed, 'Written off', count((a) => a.status == AssetStatus.disposed)),
                      ])
                        PosCategoryTab(label: label, count: n, selected: _show == show, onTap: () => setState(() => _show = show)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (rows.isEmpty && q.isNotEmpty)
                    EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'No asset found',
                      message: 'Nothing here matches "${_search.text.trim()}".',
                      actionLabel: 'Clear the search',
                      onAction: () => setState(_search.clear),
                    )
                  else if (rows.isEmpty)
                    EmptyNote(
                        icon: Icons.inventory_2_outlined, message: _show == _Show.attention ? 'Nothing needs attention.' : 'Nothing here.')
                  else
                    PosTable<Asset>(
                      // A fresh list, from its first assets, for another tab or search.
                      key: ValueKey('$_show-$q'),
                      noun: 'asset',
                      rows: [for (final c in AssetCategory.values) for (final a in rows) if (a.category == c) a],
                      band: (a) => a.category.label,
                      bandTotal: (list) => formatNu(list.fold(0, (n, a) => n + a.value)),
                      columns: [
                        PosColumn('Asset', sortBy: (a) => a.name.toLowerCase()),
                        PosColumn('Condition', width: _conditionWidth, sortBy: (a) => a.status.index),
                        PosColumn('Next service', width: _serviceWidth, fullOnly: true, sortBy: (a) => a.nextServiceOn ?? DateTime(9999)),
                        PosColumn('Qty', width: _quantityWidth, right: true, sortBy: (a) => a.quantity),
                        PosColumn('Cost', width: _costWidth, right: true, sortBy: (a) => a.value),
                      ],
                      row: (a, wide, full) => _AssetRow(
                        asset: a,
                        branch: scope.manyBranches ? scope.branchName(a.venueId) : null,
                        today: today,
                        wide: wide,
                        full: full,
                        onTap: () => _open(a),
                      ),
                    ),
                ],
              ],
            ),
          );
          return PageShortcuts(
            title: 'Asset register',
            shortcuts: [
              PageShortcut(OfficeKeys.find, 'Find an asset', assets.isEmpty ? null : _searchFocus.requestFocus),
              PageShortcut(OfficeKeys.add, 'Add asset', _edit),
              PageShortcut(OfficeKeys.reports, 'Asset reports', reports),
            ],
            guides: [officeWindowGuide('With an asset or a form open', change: 'Change details', remove: 'Remove the asset')],
            child: page,
          );
        },
      ),
    );
  }

  Spreadsheet _sheet(List<Asset> assets) => Spreadsheet(
        sheetName: 'Assets',
        headings: const ['Asset', 'Category', 'Branch', 'Tag', 'Serial number', 'Quantity', 'Cost of one', 'Cost', 'Depreciation % a year', 'Worth now', 'Bought on', 'Supplier',
          'Warranty until', 'Condition', 'Next service', 'Note'],
        rows: [
          for (final a in assets)
            [a.name, a.category.label, widget.scope.branchName(a.venueId), a.assetCode, a.serialNo, a.quantity, a.unitCost, a.value, a.depreciationRate,
              a.status.held ? a.worthOn(BhutanTime.today()) : 0, a.boughtOn,
              a.supplier, a.warrantyUntil, a.status.label, a.nextServiceOn, a.note],
        ],
      );
}

/// The widths of the register's columns at a computer.
const _conditionWidth = 190.0;
const _serviceWidth = 130.0;
const _quantityWidth = 70.0;
const _costWidth = 130.0;

/// A line of the register: what it is and its tag, its condition, when it is
/// to be serviced, how many, and what they cost.
class _AssetRow extends StatelessWidget {
  final Asset asset;
  final String? branch;
  final DateTime today;
  final bool wide;

  /// Room for the next service in a column of its own.
  final bool full;
  final VoidCallback onTap;

  const _AssetRow({required this.asset, this.branch, required this.today, required this.wide, required this.full, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final a = asset;
    final on = a.status.held;
    final due = a.serviceDue(today);
    const figures = [FontFeature.tabularFigures()];
    final small = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: brand.muted, fontFeatures: figures);
    final strong = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: on ? ink.heading : brand.muted, fontFeatures: figures);
    final plain = strong.copyWith(fontWeight: FontWeight.w500, color: on ? ink.body : brand.muted);
    final about = [if (!wide && a.quantity > 1) '× ${a.quantity}', a.category.label, if (a.assetCode != null) a.assetCode!, if (branch != null) branch!].join(' · ');
    final mark = Opacity(opacity: on ? 1 : 0.55, child: PosIconMark(_iconOf(a.category)));
    final status = switch (a.status) {
      AssetStatus.inUse => PosQuietStatus(a.status.label),
      AssetStatus.disposed => PosQuietStatus(a.status.label, on: false),
      _ => AssetStatusChip(a.status),
    };
    // Said under the name where it has no column, once it is due.
    final service = Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.event_repeat_outlined, size: 14, color: brand.readable(brand.warning)),
      const SizedBox(width: 5),
      Text(a.nextServiceOn == null ? '' : 'Service ${formatShortDate(a.nextServiceOn!)}',
          style: small.copyWith(fontWeight: FontWeight.w700, color: brand.readable(brand.warning))),
    ]);
    final cost = formatNu(a.value);
    final open = Icon(Icons.chevron_right_rounded, size: 20, color: brand.muted);
    final name = Text(a.name, maxLines: wide ? 1 : 2, overflow: TextOverflow.ellipsis, style: strong);
    return InkWell(
      onTap: onTap,
      hoverColor: brand.accent.withValues(alpha: brand.isLight ? 0.04 : 0.08),
      child: wide
          ? Padding(
              padding: PosTable.rowPadding,
              child: Row(children: [
                mark,
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      name,
                      const SizedBox(height: 2),
                      Text(about, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
                      if (!full && due) Padding(padding: const EdgeInsets.only(top: 3), child: service),
                    ]),
                  ),
                ),
                SizedBox(width: _conditionWidth, child: Align(alignment: Alignment.centerLeft, child: status)),
                if (full)
                  SizedBox(
                    width: _serviceWidth,
                    child: Text(a.nextServiceOn == null ? '–' : formatShortDate(a.nextServiceOn!),
                        style: due ? plain.copyWith(fontWeight: FontWeight.w700, color: brand.readable(brand.warning)) : plain),
                  ),
                SizedBox(width: _quantityWidth, child: Text('${a.quantity}', textAlign: TextAlign.right, style: plain)),
                SizedBox(width: _costWidth, child: Text(cost, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: strong)),
                SizedBox(width: PosTable.openWidth, child: Align(alignment: Alignment.centerRight, child: open)),
              ]),
            )
          : Padding(
              padding: const EdgeInsets.fromLTRB(14, 11, 8, 11),
              child: Row(children: [
                mark,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: name),
                      const SizedBox(width: 12),
                      Text(cost, style: strong),
                    ]),
                    const SizedBox(height: 3),
                    Text(about, maxLines: 2, overflow: TextOverflow.ellipsis, style: small),
                    const SizedBox(height: 6),
                    Wrap(spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [status, if (due) service]),
                  ]),
                ),
                const SizedBox(width: 2),
                open,
              ]),
            ),
    );
  }
}

/// An asset: its details and condition, what has happened to it, and the
/// way to record more.
class AssetDialog extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final String assetId;

  const AssetDialog({super.key, required this.scope, required this.assetId});

  @override
  ConsumerState<AssetDialog> createState() => _AssetDialogState();
}

class _AssetDialogState extends ConsumerState<AssetDialog> {
  final _events = GlobalKey<PopupMenuButtonState<AssetEventKind>>();

  @override
  Widget build(BuildContext context) {
    final AssetDialog(:scope, :assetId) = widget;
    final org = scope.organisationId;
    final asset = ref.watch(assetsProvider(org)).valueOrNull?.where((a) => a.id == assetId).firstOrNull;
    final events = [
      for (final e in ref.watch(assetEventsProvider(org)).valueOrNull ?? const <AssetEvent>[])
        if (e.assetId == assetId) e,
    ];
    if (asset == null) {
      return AppDialog(
        scrollable: true,
        icon: Icons.inventory_2_outlined,
        title: const Text('Asset'),
        content: const Text('This asset isn\'t there any more.'),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const ShortcutLabel('Close', WindowKeys.close))],
      );
    }
    final brand = context.brand;
    final ink = ConsoleInk.of(context);

    Future<void> record(AssetEventKind kind) async {
      final saved =
          await showAppDialog<bool>(context: context, builder: (_) => AssetEventDialog(asset: asset, kind: kind, scope: scope));
      if (saved == true) _refreshAssets(ref, org);
    }

    Future<void> edit() async {
      final saved = await showAppDialog<bool>(context: context, builder: (_) => AssetFormDialog(scope: scope, asset: asset));
      if (saved == true) _refreshAssets(ref, org);
    }

    Future<void> delete() async {
      final sure = await confirmAction(
        context,
        title: 'Remove ${asset.name}?',
        message: 'It leaves the register with its history. To keep the record, mark it written off instead.',
        confirmLabel: 'Remove',
        destructive: true,
      );
      if (!sure || !context.mounted) return;
      final ok = await runAction(context, () => ref.read(officeRepositoryProvider).deleteAsset(asset.id), success: 'Removed');
      if (!ok || !context.mounted) return;
      _refreshAssets(ref, org);
      Navigator.pop(context);
    }

    Widget fact(String label, String? value) => value == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 130, child: Text(label, style: TextStyle(color: brand.muted))),
              Expanded(child: Text(value, style: TextStyle(fontWeight: FontWeight.w600, color: brand.ink))),
            ]),
          );

    final window = AppDialog(
      scrollable: true,
      leading: AppDialogIcon(_iconOf(asset.category), color: brand.accent),
      title: Text(asset.name),
      subtitle: [asset.category.label, if (scope.manyBranches) scope.branchName(asset.venueId)].join(' · '),
      width: 620,
      footerStart: RemoveButton(onPressed: delete),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          AssetStatusChip(asset.status),
          const Spacer(),
          if (asset.nextEvents.isNotEmpty)
            PopupMenuButton<AssetEventKind>(
              key: _events,
              tooltip: 'Record what happened',
              onSelected: record,
              itemBuilder: (_) => [
                for (final k in asset.nextEvents)
                  PopupMenuItem(value: k, child: ListTile(leading: Icon(_eventIcon(k)), title: Text(k.label), dense: true)),
              ],
              child: IgnorePointer(
                child: FilledButton.icon(
                  onPressed: () {},
                  icon: const Icon(Icons.add_task_rounded, size: 18),
                  label: ShortcutLabel('Record what happened', OfficeKeys.reports.label),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 14),
        fact('How many', '${asset.quantity}'),
        fact('Cost', asset.quantity == 1 ? formatNu(asset.unitCost) : '${formatNu(asset.unitCost)} each, ${formatNu(asset.value)} in all'),
        fact(
            'Depreciation',
            asset.depreciationRate == null
                ? null
                : '${percentText(asset.depreciationRate!)} a year, ${formatNu(Asset.depreciatedAfter(asset.value, asset.depreciationRate!, 1))} a month'),
        if (asset.depreciationRate != null && asset.boughtOn != null && asset.status.held)
          fact('Worth now', formatNu(asset.worthOn(BhutanTime.today()))),
        fact('Tag', asset.assetCode),
        fact('Serial number', asset.serialNo),
        fact('Bought', asset.boughtOn == null ? null : formatDate(asset.boughtOn!)),
        fact('Supplier', asset.supplier),
        fact('Warranty until', asset.warrantyUntil == null ? null : formatDate(asset.warrantyUntil!)),
        fact('Next service', asset.nextServiceOn == null ? null : formatDate(asset.nextServiceOn!)),
        fact('Note', asset.note),
        const SizedBox(height: 16),
        Text('History', style: TextStyle(fontWeight: FontWeight.w800, color: ink.heading)),
        const SizedBox(height: 6),
        if (events.isEmpty)
          Text('Nothing recorded yet.', style: TextStyle(color: brand.muted))
        else
          PagedList(items: events.indexed.toList(), builder: (context, page) => Column(children: [
          for (final (i, e) in page)
            SerialRow(serial: i + 1, child: ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(_eventIcon(e.kind), color: brand.muted),
              title: Text(
                  '${e.kind.past}${e.kind.partial && e.quantity > 1 ? ' · ${e.quantity}' : ''}${e.amount > 0 ? ' · ${e.amountLabel} ${formatNu(e.amount)}' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text([
                formatDate(e.happenedOn),
                if (e.doneBy != null) e.doneBy!,
                if (e.note != null) e.note!,
                if (e.expenseId != null) 'in Expenses',
              ].join(' · ')),
            )),
          ])),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const ShortcutLabel('Close', WindowKeys.close)),
        OutlinedButton.icon(onPressed: edit, icon: const Icon(Icons.edit_outlined, size: 18), label: ShortcutLabel('Change details', OfficeKeys.change.label)),
      ],
    );
    return PageShortcuts(shortcuts: [
      PageShortcut(OfficeKeys.change, 'Change details', edit),
      PageShortcut(OfficeKeys.reports, 'Record what happened', asset.nextEvents.isEmpty ? null : () => _events.currentState?.showButtonMenu()),
    ], child: window);
  }
}

/// A new asset ([asset] null) or changes to its details. Its condition
/// changes only by what happens to it. True once saved.
class AssetFormDialog extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final Asset? asset;

  const AssetFormDialog({super.key, required this.scope, this.asset});

  @override
  ConsumerState<AssetFormDialog> createState() => _AssetFormDialogState();
}

class _AssetFormDialogState extends ConsumerState<AssetFormDialog> {
  final _form = GlobalKey<FormState>();
  late final Asset? _old = widget.asset;
  late String _branch = _old?.venueId ?? widget.scope.venueId;
  late AssetCategory? _category = _old?.category;
  late final _name = TextEditingController(text: _old?.name ?? '');
  late final _code = TextEditingController(text: _old?.assetCode ?? '');
  late final _serial = TextEditingController(text: _old?.serialNo ?? '');
  late final _quantity = TextEditingController(text: '${_old?.quantity ?? 1}');
  late final _cost = TextEditingController(text: _old == null || _old.unitCost == 0 ? '' : '${_old.unitCost}');
  late final _rate = TextEditingController(text: _old?.depreciationRate == null ? '' : percentNumber(_old!.depreciationRate!));
  late final _supplier = TextEditingController(text: _old?.supplier ?? '');
  late final _note = TextEditingController(text: _old?.note ?? '');
  late DateTime? _bought = _old?.boughtOn;
  late DateTime? _warranty = _old?.warrantyUntil;
  late DateTime? _service = _old?.nextServiceOn;

  /// What it cost goes into Expenses: on for a new one; for one already in
  /// the register, only when asked (it may have been typed into Expenses).
  late bool _expense = _old == null;
  PaymentMethod _method = PaymentMethod.cash;
  CreditTerms? _terms;
  bool _saving = false;
  bool _pickCategory = false;

  bool get _editing => _old != null;
  bool get _canAddToExpenses => _old?.canAddToExpenses ?? true;
  int get _total => amountOf(_quantity) * amountOf(_cost);

  /// Some of it goes on credit: who is owed must be named.
  bool get _owed => _canAddToExpenses && _expense && _total > 0 && _method == PaymentMethod.credit;

  @override
  void dispose() {
    for (final c in [_name, _code, _serial, _quantity, _cost, _rate, _supplier, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final valid = _form.currentState!.validate();
    if (_category == null) setState(() => _pickCategory = true);
    if (!valid || _category == null) return;
    setState(() => _saving = true);
    final intoExpenses = _canAddToExpenses && _expense && _total > 0;
    final ok = await runAction(
      context,
      () => ref.read(officeRepositoryProvider).saveAsset(
            widget.scope.venueId,
            {
              ...Asset.details(
                branchId: _branch,
                name: _name.text,
                category: _category!,
                assetCode: _code.text,
                serialNo: _serial.text,
                quantity: amountOf(_quantity),
                unitCost: amountOf(_cost),
                boughtOn: _bought,
                supplier: _supplier.text,
                warrantyUntil: _warranty,
                nextServiceOn: _service,
                note: _note.text,
                depreciationRate: rateOf(_rate),
              ),
              if (intoExpenses) 'record_expense': true,
              if (intoExpenses) 'method': CreditTerms.wireMethod(_method, _terms),
              if (intoExpenses && _terms != null) 'credit': _terms!.toJson(),
            },
            assetId: _old?.id,
          ),
      success: intoExpenses ? (_editing ? 'Saved, and in Expenses' : 'Added to the register and Expenses') : (_editing ? 'Saved' : 'Added to the register'),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  /// What the rate typed comes to.
  String _rateHelp() {
    final rate = rateOf(_rate);
    if (rate == null) return 'Of what it cost. Left empty, its whole cost counts when bought.';
    return '${formatNu(Asset.depreciatedAfter(_total, rate, 1))} a month in Expenses, under Indirect, from the month it was bought.';
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final today = BhutanTime.today();
    final branches = widget.scope.branches;
    final window = AppDialog(
      scrollable: true,
      icon: Icons.inventory_2_outlined,
      title: Text(_editing ? _old!.name : 'New asset'),
      subtitle: 'One thing, or a set of the same (20 dumbbells).',
      width: 580,
      busy: _saving,
      content: Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextFormField(
            controller: _name,
            autofocus: !_editing,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Name *', hintText: 'Treadmill, dumbbells 10 kg, front desk computer...'),
            validator: (v) => (v ?? '').trim().length < 2 ? 'Give it a name (2 characters or more)' : null,
          ),
          const FieldLabel('Kind *'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in AssetCategory.values)
              ChoiceChip(
                avatar: Icon(_iconOf(c), size: 16),
                label: Text(c.label),
                selected: _category == c,
                onSelected: (_) => setState(() {
                  _category = c;
                  _pickCategory = false;
                }),
              ),
          ]),
          if (_pickCategory)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Choose what kind it is', style: TextStyle(color: brand.danger, fontSize: 12)),
            ),
          if (branches.length > 1) ...[
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _branch,
              decoration: const InputDecoration(labelText: 'At the branch'),
              items: [for (final b in branches) DropdownMenuItem(value: b.id, child: Text(b.name))],
              onChanged: (v) => setState(() => _branch = v ?? _branch),
            ),
          ],
          const SizedBox(height: 14),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              flex: 2,
              child: TextFormField(
                controller: _quantity,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'How many *'),
                validator: (v) => Validators.wholeNumber(v, min: 1, max: 100000, what: 'How many'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 3,
              child: AmountField(controller: _cost, label: 'Cost of one', required: false, onChanged: (_) => setState(() {})),
            ),
          ]),
          if (_old?.expenseId != null)
            const FormHint('What it cost is in Expenses (Equipment). Change it there.')
          else if (_old?.purchased ?? false)
            const FormHint('It came with a purchase: its cost goes into Expenses with the supplier\'s invoice (Purchases).'),
          if (_total > 0) ...[
            const SizedBox(height: 14),
            RateField(controller: _rate, onChanged: (_) => setState(() {}), helper: _rateHelp()),
          ],
          if (_canAddToExpenses && _total > 0) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _expense,
              onChanged: (v) => setState(() => _expense = v),
              title: Text('Add ${formatNu(_total)} to Expenses', style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(_expense
                  ? 'As equipment at its branch, on the day it was bought (today if not given)'
                  : 'Off when it was bought long ago, or is in Expenses already'),
            ),
            if (_expense) ...[
              const FieldLabel('Paid with'),
              PaidWithFields(
                total: _total,
                method: _method,
                onChanged: (method, terms) => setState(() {
                  _method = method;
                  _terms = terms;
                }),
              ),
              const SizedBox(height: 10),
            ],
          ],
          const SizedBox(height: 4),
          Row(children: [
            Expanded(child: TextFormField(controller: _code, maxLength: 40, decoration: const InputDecoration(labelText: 'Tag'))),
            const SizedBox(width: 12),
            Expanded(child: TextFormField(controller: _serial, maxLength: 60, decoration: const InputDecoration(labelText: 'Serial number'))),
          ]),
          TextFormField(controller: _supplier, maxLength: 100, decoration: InputDecoration(labelText: _owed ? 'Bought from *' : 'Bought from'),
              validator: (v) => _owed && (v ?? '').trim().isEmpty ? 'Say who is to be paid' : null),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: OfficeDateField(
                label: 'Bought on',
                value: _bought,
                clearable: true,
                firstDate: DateTime(1990),
                lastDate: today,
                onChanged: (d) => setState(() => _bought = d),
                required: rateOf(_rate) != null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OfficeDateField(
                label: 'Warranty until',
                value: _warranty,
                clearable: true,
                firstDate: DateTime(1990),
                lastDate: DateTime(today.year + 15),
                onChanged: (d) => setState(() => _warranty = d),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          OfficeDateField(
            label: 'Next service',
            value: _service,
            clearable: true,
            firstDate: DateTime(today.year - 2),
            lastDate: DateTime(today.year + 5),
            onChanged: (d) => setState(() => _service = d),
          ),
          const SizedBox(height: 4),
          TextFormField(controller: _note, maxLength: 500, minLines: 1, maxLines: 3, decoration: const InputDecoration(labelText: 'Note')),
        ]),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        FilledButton(onPressed: _saving ? null : _save, child: ShortcutLabel(_editing ? 'Save' : 'Add', OfficeKeys.save.label)),
      ],
    );
    return PageShortcuts(shortcuts: [PageShortcut(OfficeKeys.save, 'Save', _saving ? null : _save)], child: window);
  }
}

/// Records [kind] for [asset]: when, how many (part of a set), the cost or
/// the value lost, by whom; after maintenance or a repair whether it works
/// again, and whether its cost goes into Expenses.
class AssetEventDialog extends ConsumerStatefulWidget {
  final Asset asset;
  final AssetEventKind kind;
  final OfficeScope scope;

  const AssetEventDialog({super.key, required this.asset, required this.kind, required this.scope});

  @override
  ConsumerState<AssetEventDialog> createState() => _AssetEventDialogState();
}

class _AssetEventDialogState extends ConsumerState<AssetEventDialog> {
  final _form = GlobalKey<FormState>();
  late DateTime _on = BhutanTime.today();
  late final _quantity = TextEditingController(text: '${widget.asset.quantity}');
  final _amount = TextEditingController();
  late final _rate = TextEditingController(text: widget.asset.depreciationRate == null ? '' : percentNumber(widget.asset.depreciationRate!));

  /// The value lost was typed by hand: the rate no longer fills it in.
  bool _typed = false;
  final _doneBy = TextEditingController();
  final _note = TextEditingController();
  bool _working = true;
  bool _expense = true;
  PaymentMethod _method = PaymentMethod.cash;
  CreditTerms? _terms;
  DateTime? _nextService;
  bool _saving = false;

  /// Who reported it, once chosen from the list.
  String? _reporter;

  AssetEventKind get _kind => widget.kind;

  /// Damage and loss are reported by one of the staff or a member; the rest
  /// is done by, or given to, anyone (a repair shop, a buyer).
  bool get _reported => _kind == AssetEventKind.damaged || _kind == AssetEventKind.lost;

  int get _count => _kind.partial ? (int.tryParse(_quantity.text.trim()) ?? widget.asset.quantity) : widget.asset.quantity;

  @override
  void initState() {
    super.initState();
    _fillValue();
  }

  /// Damaged or lost, with a rate: the value lost is what they were still worth.
  void _fillValue() {
    if (!_reported || _typed) return;
    final rate = rateOf(_rate);
    _amount.text = rate == null || widget.asset.boughtOn == null ? '' : '${widget.asset.worthOn(_on, count: _count, rate: rate)}';
  }

  /// Some of it goes on credit: who is owed must be named.
  bool get _owed => _kind.costs && _expense && amountOf(_amount) > 0 && _method == PaymentMethod.credit;

  @override
  void dispose() {
    for (final c in [_quantity, _amount, _rate, _doneBy, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final amount = _amount.text.trim().isEmpty ? null : amountOf(_amount);
    final ok = await runAction(
      context,
      () => ref.read(officeRepositoryProvider).recordAssetEvent(widget.asset.id, {
        'kind': _kind.value,
        'happened_on': isoDay(_on),
        if (_kind.partial) 'quantity': amountOf(_quantity),
        'amount': amount,
        if (_reported && rateOf(_rate) != null) 'depreciation_rate': percentNumber(rateOf(_rate)!),
        'done_by': _doneBy.text.trim(),
        'note': _note.text.trim(),
        if (_kind.costs) 'working': _working,
        if (_kind == AssetEventKind.maintenance) 'next_service_on': _nextService == null ? null : isoDay(_nextService!),
        if (_kind.costs) 'record_expense': _expense && (amount ?? 0) > 0,
        if (_kind.costs) 'method': CreditTerms.wireMethod(_method, _terms),
        if (_kind.costs && _terms != null) 'credit': _terms!.toJson(),
      }),
      success: 'Recorded',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  /// The staff and members to choose from. The name is typed instead when
  /// there is nobody to list, or this person may see neither.
  Widget _reportedBy(String label) {
    final people = ref.watch(officePeopleProvider((orgId: widget.scope.organisationId, venueId: widget.asset.venueId)));
    final list = people.value ?? const <OfficePerson>[];
    if (list.isEmpty && (people.hasError || !people.isLoading)) {
      return TextFormField(controller: _doneBy, maxLength: 100, decoration: InputDecoration(labelText: label));
    }
    return SearchableDropdown<String?>(
      value: _reporter,
      decoration: InputDecoration(labelText: label),
      hint: list.isEmpty ? 'Loading staff and members…' : null,
      searchHint: 'Search staff and members',
      options: [
        if (_reporter != null) const DropdownOption(null, 'Nobody named'),
        for (final p in list) DropdownOption(p.id, p.name, detail: p.detail),
      ],
      onChanged: list.isEmpty
          ? null
          : (id) => setState(() {
                _reporter = id;
                _doneBy.text = id == null ? '' : list.firstWhere((p) => p.id == id).name;
              }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final today = BhutanTime.today();
    final a = widget.asset;
    final amountLabel = switch (_kind) {
      AssetEventKind.maintenance || AssetEventKind.repair => 'What it cost',
      AssetEventKind.damaged || AssetEventKind.lost => 'Value lost',
      AssetEventKind.disposed => 'Sold for (if anything)',
      AssetEventKind.backInUse => null,
    };
    final byLabel = switch (_kind) {
      AssetEventKind.maintenance || AssetEventKind.repair => 'Done by',
      AssetEventKind.disposed => 'Sold or given to',
      AssetEventKind.backInUse => 'Found or fixed by',
      _ => 'Reported by',
    };
    final count = _count;
    final window = AppDialog(
      scrollable: true,
      leading: AppDialogIcon(_eventIcon(_kind), color: _kind == AssetEventKind.damaged || _kind == AssetEventKind.lost ? brand.danger : brand.accent),
      title: Text(_kind.label),
      subtitle: a.name,
      width: 540,
      busy: _saving,
      content: Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          OfficeDateField(
            label: 'When',
            value: _on,
            required: true,
            firstDate: DateTime(today.year - 3),
            lastDate: today,
            onChanged: (d) => setState(() {
              _on = d ?? _on;
              _fillValue();
            }),
          ),
          if (_kind.partial && a.quantity > 1) ...[
            const SizedBox(height: 14),
            TextFormField(
              controller: _quantity,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(_fillValue),
              decoration: InputDecoration(labelText: 'How many *', helperText: 'Of ${a.quantity}. Fewer than all split off into their own line.'),
              validator: (v) => Validators.wholeNumber(v, min: 1, max: a.quantity, what: 'How many'),
            ),
          ],
          if (_reported && a.unitCost > 0) ...[
            const SizedBox(height: 14),
            RateField(
              controller: _rate,
              enabled: a.boughtOn != null,
              onChanged: (_) => setState(_fillValue),
              helper: a.boughtOn == null
                  ? 'Give the day it was bought first (Change details) to work out what it is worth.'
                  : rateOf(_rate) == null
                      ? 'Works out the value lost from what it cost and when it was bought.'
                      : 'Bought ${formatDate(a.boughtOn!)} for ${formatNu(a.unitCost * count)}: ${formatNu(a.worthOn(_on, count: count, rate: rateOf(_rate)))} was left.',
            ),
          ],
          if (amountLabel != null) ...[
            const SizedBox(height: 14),
            AmountField(
              controller: _amount,
              label: amountLabel,
              required: false,
              onChanged: (v) => setState(() => _typed = v.trim().isNotEmpty),
              hint: _kind == AssetEventKind.damaged || _kind == AssetEventKind.lost ? '${a.unitCost * count} (what they cost)' : null,
            ),
          ],
          const SizedBox(height: 14),
          if (_reported)
            _reportedBy(byLabel)
          else
            TextFormField(controller: _doneBy, maxLength: 100, decoration: InputDecoration(labelText: _owed ? '$byLabel *' : byLabel),
                validator: (v) => _owed && (v ?? '').trim().isEmpty ? 'Say who is to be paid' : null),
          if (_reported) const SizedBox(height: 4),
          if (_kind.costs) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _working,
              onChanged: (v) => setState(() => _working = v),
              title: const Text('Working again', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(_working ? 'Back in use' : 'Still with the repairer: under maintenance'),
            ),
            if (_kind == AssetEventKind.maintenance)
              OfficeDateField(
                label: 'Next service',
                value: _nextService,
                clearable: true,
                firstDate: today,
                lastDate: DateTime(today.year + 5),
                onChanged: (d) => setState(() => _nextService = d),
              ),
            if (amountOf(_amount) > 0) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _expense,
                onChanged: (v) => setState(() => _expense = v),
                title: const Text('Add the cost to Expenses', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('As maintenance, at this branch'),
              ),
              if (_expense) ...[
                const FieldLabel('Paid with'),
                PaidWithFields(
                  total: amountOf(_amount),
                  method: _method,
                  onChanged: (method, terms) => setState(() {
                    _method = method;
                    _terms = terms;
                  }),
                ),
              ],
            ],
          ],
          const SizedBox(height: 10),
          TextFormField(controller: _note, maxLength: 500, minLines: 1, maxLines: 3, decoration: const InputDecoration(labelText: 'Note')),
        ]),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        FilledButton(onPressed: _saving ? null : _save, child: ShortcutLabel('Record', OfficeKeys.save.label)),
      ],
    );
    return PageShortcuts(shortcuts: [PageShortcut(OfficeKeys.save, 'Record', _saving ? null : _save)], child: window);
  }
}

/// The period an asset report covers.
enum _Span { month, year }

/// Asset reports: over a month or a year, the maintenance and repairs done
/// and their cost, what was damaged, lost and written off and its value;
/// what needs a service soon and what needs attention; every event.
class AssetReportsScreen extends StatelessWidget {
  final String venueId;

  const AssetReportsScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context) => OfficePage(
        venueId: venueId,
        title: 'Asset reports',
        permissions: const [OfficePermission.assets],
        builder: (context, scope) => _Reports(scope: scope),
      );
}

class _Reports extends ConsumerStatefulWidget {
  final OfficeScope scope;

  const _Reports({required this.scope});

  @override
  ConsumerState<_Reports> createState() => _ReportsState();
}

class _ReportsState extends ConsumerState<_Reports> {
  _Span _span = _Span.month;
  late DateTime _at = monthOf(BhutanTime.today());
  final _search = TextEditingController();

  /// The figure whose records the list shows; null for everything.
  AssetEventKind? _kind;

  /// Maintenance and repairs go together, as in their figure.
  bool _shows(AssetEvent e) => _kind == null || e.kind == _kind || (_kind == AssetEventKind.maintenance && e.kind == AssetEventKind.repair);

  static String _kindName(AssetEventKind? k) => k == null ? 'All' : (k == AssetEventKind.maintenance ? 'Maintenance & repairs' : k.past);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  DateTime get _from => _span == _Span.month ? monthOf(_at) : DateTime(_at.year);
  DateTime get _to {
    final end = _span == _Span.month ? monthEnd(_at) : DateTime(_at.year, 12, 31);
    final today = BhutanTime.today();
    return end.isAfter(today) ? today : end;
  }

  String get _period => _span == _Span.month ? formatMonth(_at) : '${_at.year}';

  @override
  Widget build(BuildContext context) {
    final scope = widget.scope;
    final org = scope.organisationId;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    return AppPage(
      title: 'Asset reports',
      body: AsyncValueView<List<Asset>>(
        value: ref.watch(assetsProvider(org)),
        onRetry: () => ref.invalidate(assetsProvider(org)),
        data: (assets) => AsyncValueView<List<AssetEvent>>(
          value: ref.watch(assetEventsProvider(org)),
          onRetry: () => ref.invalidate(assetEventsProvider(org)),
          data: (events) {
            final brand = context.brand;
            final today = BhutanTime.today();
            final byId = {for (final a in assets) a.id: a};
            final totals = AssetTotals.of(events, _from, _to);
            final recorded = [for (final e in events) if (!e.happenedOn.isBefore(_from) && !e.happenedOn.isAfter(_to)) e];
            final inPeriod = [for (final e in recorded) if (_shows(e)) e];
            final due = [for (final a in assets) if (a.serviceDue(today)) a]..sort((a, b) => a.nextServiceOn!.compareTo(b.nextServiceOn!));
            final attention = [
              for (final a in assets)
                if (a.status == AssetStatus.underMaintenance || a.status == AssetStatus.damaged) a,
            ];
            String nameOf(AssetEvent e) => byId[e.assetId]?.name ?? 'An asset';
            final q = _search.text.trim().toLowerCase();
            final rows = [
              for (final e in inPeriod)
                if (q.isEmpty || '${nameOf(e)} ${e.doneBy ?? ''} ${e.note ?? ''} ${e.kind.label}'.toLowerCase().contains(q)) e,
            ]..sort((a, b) => a.kind != b.kind ? a.kind.index.compareTo(b.kind.index) : b.happenedOn.compareTo(a.happenedOn));
            void open(String id) => showAppDialog<void>(context: context, builder: (_) => AssetDialog(scope: scope, assetId: id));
            void print() => printOfficePage(context, () => _printHtml(totals, inPeriod, nameOf));
            // Each card is the summary; a tap shows all that's behind it, and
            // can show its records in the list as the card used to.
            void details(AssetEventKind kind, String title, IconData icon, Color color) => showAppDialog<void>(
                  context: context,
                  builder: (_) => _EventsDetails(
                    kind: kind,
                    title: title,
                    icon: icon,
                    color: color,
                    events: events,
                    from: _from,
                    to: _to,
                    period: _period,
                    byId: byId,
                    scope: scope,
                    onOpen: open,
                    onFilter: () => setState(() => _kind = kind),
                  ),
                );
            final page = RefreshIndicator(
              onRefresh: () async => _refreshAssets(ref, org),
              child: ListView(
                padding: pagePadding(context, top: 16, bottom: 40),
                children: [
                  PageActions(
                    text: 'Maintenance, damage and loss at ${scope.organisationName}.',
                    children: [
                      OutlinedButton.icon(
                        onPressed: print,
                        style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                        icon: const Icon(Icons.print_outlined, size: 18),
                        label: ShortcutLabel('Print', OfficeKeys.print.label),
                      ),
                      ExportButton(
                        compact: !wide,
                        fileName: '${scope.organisationName} asset report $_period',
                        load: () async => Spreadsheet(
                          sheetName: 'Asset report',
                          headings: const ['Date', 'Asset', 'Branch', 'What happened', 'How many', 'Amount', 'What the amount is', 'By', 'Note',
                            'In Expenses'],
                          rows: [
                            for (final e in inPeriod)
                              [e.happenedOn, nameOf(e), scope.branchName(e.venueId), e.kind.label, e.quantity, e.amount, e.amountLabel,
                                e.doneBy, e.note, e.expenseId == null ? 'No' : 'Yes'],
                          ],
                        ),
                      ),
                    ],
                  ),
                  Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    ConsoleRangePicker<_Span>(
                      values: _Span.values,
                      value: _span,
                      label: (s) => s == _Span.month ? 'Month' : 'Year',
                      onChanged: (s) => setState(() => _span = s),
                    ),
                    if (_span == _Span.month)
                      MonthStepper(month: _at, onChanged: (m) => setState(() => _at = m))
                    else
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                            tooltip: 'Year before',
                            onPressed: () => setState(() => _at = DateTime(_at.year - 1, _at.month)),
                            icon: const Icon(Icons.chevron_left_rounded)),
                        Text('${_at.year}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        IconButton(
                            tooltip: 'Year after',
                            // Not past this month, when this year is reached.
                            onPressed: _at.year < today.year
                                ? () => setState(() {
                                      final next = DateTime(_at.year + 1, _at.month);
                                      _at = next.isAfter(today) ? monthOf(today) : next;
                                    })
                                : null,
                            icon: const Icon(Icons.chevron_right_rounded)),
                      ]),
                  ]),
                  const SizedBox(height: 12),
                  ConsoleCells(columns: MediaQuery.sizeOf(context).width >= 1000 ? 4 : 2, spacing: 12, children: [
                    PosStat(
                      icon: Icons.build_outlined,
                      value: formatNu(totals.serviceCost),
                      label: 'Serviced',
                      note: totals.serviced == 1 ? '1 service or repair' : '${totals.serviced} services or repairs',
                      onTap: () => details(AssetEventKind.maintenance, 'Maintenance & repairs', Icons.build_outlined, brand.accent),
                    ),
                    PosStat(
                      icon: Icons.report_problem_outlined,
                      value: formatNu(totals.damageValue),
                      label: 'Damaged',
                      note: '${totals.damaged} ${totals.damaged == 1 ? 'item' : 'items'}',
                      onTap: () => details(AssetEventKind.damaged, 'Damaged', Icons.report_problem_outlined, brand.warning),
                    ),
                    PosStat(
                      icon: Icons.help_outline_rounded,
                      value: formatNu(totals.lostValue),
                      label: 'Lost',
                      note: '${totals.lost} ${totals.lost == 1 ? 'item' : 'items'}',
                      onTap: () => details(AssetEventKind.lost, 'Lost', Icons.help_outline_rounded, brand.danger),
                    ),
                    PosStat(
                      icon: Icons.delete_outline_rounded,
                      value: '${totals.writtenOff}',
                      label: 'Written off',
                      note: totals.recovered == 0 ? 'Nothing recovered' : '${formatNu(totals.recovered)} recovered',
                      onTap: () => details(AssetEventKind.disposed, 'Written off', Icons.delete_outline_rounded, brand.muted),
                    ),
                  ]),
                  const SizedBox(height: 20),
                  PosFinder(
                    search: _search,
                    hint: 'Asset, person or note',
                    onSearch: () => setState(() {}),
                    tabs: [
                      for (final k in const [null, AssetEventKind.maintenance, AssetEventKind.damaged, AssetEventKind.lost, AssetEventKind.disposed])
                        PosCategoryTab(
                          label: _kindName(k),
                          count: k == null
                              ? recorded.length
                              : recorded.where((e) => e.kind == k || (k == AssetEventKind.maintenance && e.kind == AssetEventKind.repair)).length,
                          selected: _kind == k,
                          onTap: () => setState(() => _kind = k),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (rows.isEmpty && q.isNotEmpty)
                    EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'Nothing found',
                      message: 'Nothing here in $_period matches "${_search.text.trim()}".',
                      actionLabel: 'Clear the search',
                      onAction: () => setState(_search.clear),
                    )
                  else if (rows.isEmpty)
                    EmptyNote(icon: Icons.event_note_outlined, message: 'Nothing recorded in $_period.')
                  else
                    PosTable<AssetEvent>(
                      // A fresh list, from its first records, for another period, tab or search.
                      key: ValueKey('$_period-$_kind-$q'),
                      noun: 'record',
                      rows: rows,
                      band: (e) => e.kind.label,
                      // What each kind's amounts are: a cost, a value lost, or money got back.
                      bandTotal: (list) {
                        final sum = list.fold(0, (n, e) => n + e.amount);
                        return sum == 0 ? '' : '${formatNu(sum)}${list.first.kind == AssetEventKind.disposed ? ' recovered' : ''}';
                      },
                      columns: [
                        PosColumn('Asset', sortBy: (e) => nameOf(e).toLowerCase()),
                        PosColumn('Date', width: _dateWidth, sortBy: (e) => e.happenedOn),
                        PosColumn('By', width: _byWidth, fullOnly: true, sortBy: (e) => (e.doneBy ?? '').toLowerCase()),
                        PosColumn('Qty', width: _quantityWidth, right: true, sortBy: (e) => e.quantity),
                        PosColumn('Amount', width: _costWidth, right: true, sortBy: (e) => e.amount),
                      ],
                      row: (e, wide, full) => _EventRow(event: e, name: nameOf(e), wide: wide, full: full, onTap: () => open(e.assetId)),
                    ),
                  const SizedBox(height: 20),
                  LayoutBuilder(builder: (context, c) {
                    final cards = [
                      PosSection(
                        title: 'Service due',
                        note: due.isEmpty ? null : 'Overdue or in 2 weeks',
                        flush: true,
                        child: _AssetLines(
                          assets: due,
                          empty: 'Nothing due in the next 2 weeks.',
                          about: (a) => scope.manyBranches ? scope.branchName(a.venueId) : a.category.label,
                          trailing: (a) {
                            final late = a.nextServiceOn!.isBefore(today);
                            return Text('${late ? 'Overdue · ' : ''}${formatShortDate(a.nextServiceOn!)}',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: brand.readable(late ? brand.danger : brand.warning)));
                          },
                          onOpen: open,
                        ),
                      ),
                      PosSection(
                        title: 'Needs attention',
                        note: attention.isEmpty ? null : 'Now',
                        flush: true,
                        child: _AssetLines(
                          assets: attention,
                          empty: 'Nothing damaged or with the repairer.',
                          about: (a) => '${a.quantity} · ${formatNu(a.value)}',
                          trailing: (a) => AssetStatusChip(a.status),
                          onOpen: open,
                        ),
                      ),
                    ];
                    return c.maxWidth >= 900
                        ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Expanded(child: cards.first),
                            const SizedBox(width: 16),
                            Expanded(child: cards.last),
                          ])
                        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [cards.first, const SizedBox(height: 16), cards.last]);
                  }),
                ],
              ),
            );
            return PageShortcuts(
              title: 'Asset reports',
              shortcuts: [PageShortcut(OfficeKeys.print, 'Print', print)],
              guides: [officeWindowGuide('With a window open')],
              child: page,
            );
          },
        ),
      ),
    );
  }

  String _printHtml(AssetTotals t, List<AssetEvent> events, String Function(AssetEvent) nameOf) => officePrintHtml(
        organisation: widget.scope.organisationName,
        title: 'Asset report',
        subtitle: _period,
        details: [
          ('Maintenance & repairs', '${t.serviced} · ${formatNu(t.serviceCost)}'),
          ('Damaged', '${t.damaged} · ${formatNu(t.damageValue)}'),
          ('Lost', '${t.lost} · ${formatNu(t.lostValue)}'),
          ('Written off', '${t.writtenOff} · ${formatNu(t.recovered)} recovered'),
        ],
        tables: [
          (
            heading: _kind == null ? 'Everything recorded' : _kindName(_kind),
            columns: const ['Date', 'Asset', 'What happened', 'How many', 'Amount', 'By'],
            numeric: const {3, 4},
            footer: false,
            rows: [
              for (final e in events)
                [formatShortDate(e.happenedOn), nameOf(e), e.kind.label, '${e.quantity}', e.amount == 0 ? '' : formatNu(e.amount), e.doneBy ?? ''],
            ],
          ),
        ],
      );
}

/// The widths of the report's date and person columns at a computer.
const _dateWidth = 110.0;
const _byWidth = 170.0;

/// A line of the report: the asset, what happened to it, when, by whom, how
/// many and for how much.
class _EventRow extends StatelessWidget {
  final AssetEvent event;
  final String name;
  final bool wide;

  /// Room for the person in a column of their own.
  final bool full;
  final VoidCallback onTap;

  const _EventRow({required this.event, required this.name, required this.wide, required this.full, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final e = event;
    const figures = [FontFeature.tabularFigures()];
    final small = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: brand.muted, fontFeatures: figures);
    final strong = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: ink.heading, fontFeatures: figures);
    final plain = strong.copyWith(fontWeight: FontWeight.w500, color: ink.body);
    final about = [
      if (!wide) formatShortDate(e.happenedOn),
      e.kind.label,
      if (!wide && e.quantity > 1) '× ${e.quantity}',
      if (!full && e.doneBy != null) e.doneBy!,
    ].join(' · ');
    final amount = e.amount == 0 ? '–' : formatNu(e.amount);
    final open = Icon(Icons.chevron_right_rounded, size: 20, color: brand.muted);
    final words = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(name, maxLines: wide ? 1 : 2, overflow: TextOverflow.ellipsis, style: strong),
      const SizedBox(height: 2),
      Text(about, maxLines: wide ? 1 : 2, overflow: TextOverflow.ellipsis, style: small),
    ]);
    return InkWell(
      onTap: onTap,
      hoverColor: brand.accent.withValues(alpha: brand.isLight ? 0.04 : 0.08),
      child: Padding(
        padding: wide ? PosTable.rowPadding : const EdgeInsets.fromLTRB(14, 11, 8, 11),
        child: Row(children: [
          PosIconMark(_eventIcon(e.kind)),
          const SizedBox(width: 12),
          Expanded(child: Padding(padding: const EdgeInsets.only(right: 12), child: words)),
          if (wide) ...[
            SizedBox(width: _dateWidth, child: Text(formatShortDate(e.happenedOn), style: plain)),
            if (full)
              SizedBox(
                width: _byWidth,
                child: Text(e.doneBy ?? '–', maxLines: 1, overflow: TextOverflow.ellipsis, style: plain),
              ),
            SizedBox(width: _quantityWidth, child: Text('${e.quantity}', textAlign: TextAlign.right, style: plain)),
            SizedBox(width: _costWidth, child: Text(amount, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: strong)),
            SizedBox(width: PosTable.openWidth, child: Align(alignment: Alignment.centerRight, child: open)),
          ] else ...[
            Text(amount, style: strong),
            const SizedBox(width: 2),
            open,
          ],
        ]),
      ),
    );
  }
}

/// Assets in a card, a line each: what it is, a word on it, and why it's here.
class _AssetLines extends StatelessWidget {
  final List<Asset> assets;
  final String empty;
  final String Function(Asset) about;
  final Widget Function(Asset) trailing;
  final void Function(String assetId) onOpen;

  const _AssetLines({required this.assets, required this.empty, required this.about, required this.trailing, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    if (assets.isEmpty) return Padding(padding: const EdgeInsets.all(18), child: Text(empty, style: TextStyle(fontSize: 13, color: brand.muted)));
    return Material(
      type: MaterialType.transparency,
      child: PagedList(items: assets.indexed.toList(), builder: (context, page) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (n, (i, a)) in page.indexed) ...[
          if (n > 0) Divider(height: 1, thickness: 1, color: brand.glassBorder),
          SerialRow(serial: i + 1, child: InkWell(
            onTap: () => onOpen(a.id),
            hoverColor: brand.accent.withValues(alpha: brand.isLight ? 0.04 : 0.08),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
              child: Row(children: [
                PosIconMark(_iconOf(a.category)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(a.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: ConsoleInk.of(context).heading)),
                    const SizedBox(height: 2),
                    Text(about(a), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: brand.muted)),
                  ]),
                ),
                const SizedBox(width: 12),
                trailing(a),
              ]),
            ),
          )),
        ],
      ])),
    );
  }
}
