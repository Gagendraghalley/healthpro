import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/office_models.dart';
import '../data/office_repository.dart';
import '../shell/office_navigation.dart';

/// What the organisation already owns (Office → Assets → Register).
const assetsTemplate = ImportTemplate(id: 'assets', sheetName: 'Assets', noun: 'asset', columns: [
  ImportColumn('name', 'Name', help: 'One thing, or a set of the same (20 dumbbells).', example: 'Treadmill', required: true, min: 2),
  ImportColumn('category', 'Kind', help: 'Equipment, Machines, Furniture, Electronics, Vehicles, Building & fittings, or Other.', example: 'Equipment', required: true),
  ImportColumn('branch', 'Branch', help: 'The branch it is at, by its name in Health Pro. Empty means the branch you import from.', max: 200),
  ImportColumn('quantity', 'Quantity', help: 'How many. Empty means 1.', example: '2', type: ImportType.whole, min: 1, max: 100000),
  ImportColumn('unit_cost', 'Unit cost',
      help: 'What one cost, in whole Ngultrum. It is kept in the register only; it is not added to Expenses.', example: '85000', type: ImportType.whole, max: 100000000),
  ImportColumn('bought_on', 'Bought on', help: 'Today or before. Needed when it has a depreciation.', example: '5 Dec 2025', type: ImportType.date),
  ImportColumn('rate', 'Depreciation % a year',
      help: 'What it loses in value each year, of what it cost. Write 10 for 10%, without the % sign. Empty means not counted.', example: '10', type: ImportType.amount, max: 100),
  ImportColumn('asset_code', 'Tag', help: 'The number or code on it.', example: 'TM-01', max: 40),
  ImportColumn('serial_no', 'Serial number', help: 'The maker\'s number.', example: 'SN48213', max: 60),
  ImportColumn('supplier', 'Supplier', help: 'Who it was bought from.', example: 'Druk Sports'),
  ImportColumn('warranty_until', 'Warranty until', help: 'The last day of its warranty.', example: '5 Dec 2027', type: ImportType.date),
  ImportColumn('next_service_on', 'Next service', help: 'The day it is to be serviced.', example: '15 Mar 2027', type: ImportType.date),
  ImportColumn('note', 'Note', help: 'Anything else to remember.', max: 500),
]);

AssetCategory? _categoryOf(String text) =>
    AssetCategory.values.where((c) => c.label.toLowerCase() == text.toLowerCase() || c.value == text.toLowerCase()).firstOrNull;

/// New assets from Excel into the register, next to the ones there ([assets]).
/// True once they are in.
Future<bool> showAssetImport(BuildContext context, WidgetRef ref, {required OfficeScope scope, required List<Asset> assets}) async {
  Venue? branchOf(ImportRow r) {
    final name = r.text('branch')?.toLowerCase();
    if (name == null) return scope.access.venue;
    return scope.branches.where((b) => b.name.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase() == name).firstOrNull;
  }

  // The same thing twice: a file imported again, or a row copied.
  String same(String branchId, String name, String? code, String? serial) => [branchId, name, code ?? '', serial ?? ''].join('\n').toLowerCase();

  List<ImportProblem> check(List<ImportRow> rows) {
    final today = BhutanTime.today();
    final there = {for (final a in assets) if (a.status.held) same(a.venueId, a.name, a.assetCode, a.serialNo)};
    final first = <String, int>{};
    final problems = <ImportProblem>[];
    for (final r in rows) {
      void wrong(String message) => problems.add(ImportProblem(r.number, message));
      final kind = r.text('category'), bought = r.date('bought_on'), rate = r.amount('rate'), name = r.text('name');
      if (kind != null && _categoryOf(kind) == null) wrong('Kind is one of ${AssetCategory.values.map((c) => c.label).join(', ')}, not "$kind"');
      if (bought != null && bought.isAfter(today)) wrong('Bought on is today or before');
      // 10% typed as a percentage in Excel is 0.1.
      if (rate != null && rate < 100) wrong('Depreciation is 1 to 100: write 10 for 10%, without the % sign');
      if (rate != null && bought == null) wrong('Give the day it was bought: depreciation starts then');
      final branch = branchOf(r);
      if (branch == null) {
        wrong('"${r.text('branch')}" isn\'t one of your branches: ${scope.branches.map((b) => b.name).join(', ')}');
      } else if (name != null) {
        final key = same(branch.id, name, r.text('asset_code'), r.text('serial_no'));
        final row = first.putIfAbsent(key, () => r.number);
        if (row != r.number) {
          wrong('$name is already in row $row. Write how many in Quantity, or give each its own tag');
        } else if (there.contains(key)) {
          wrong('$name is already in the register at ${branch.name}, with the same tag and serial number');
        }
      }
    }
    return problems;
  }

  final saved = await showAppDialog<bool>(
    context: context,
    builder: (_) => ImportDialog(
      title: 'Import assets',
      subtitle: 'What ${scope.organisationName} already owns. The cost isn\'t added to Expenses.',
      template: assetsTemplate,
      fileName: 'Health Pro assets template',
      check: check,
      describe: (r) {
        final cost = r.whole('unit_cost') ?? 0, quantity = r.whole('quantity') ?? 1, rate = r.amount('rate');
        return (
          title: quantity > 1 ? '${r.text('name')} × $quantity' : r.text('name') ?? '',
          subtitle: [
            _categoryOf(r.text('category') ?? '')?.label ?? '',
            if (r.text('asset_code') case final code?) code,
            if (scope.manyBranches) branchOf(r)?.name ?? '',
            if (rate != null) '${percentText(rate / 100)} a year',
          ].join(' · '),
          value: cost == 0 ? 'No cost' : formatNu(cost * quantity),
        );
      },
      save: (rows) => ref.read(officeRepositoryProvider).importAssets(scope.venueId, [
        for (final r in rows)
          {
            'row': r.number,
            ...Asset.details(
              branchId: branchOf(r)!.id,
              name: r.text('name')!,
              category: _categoryOf(r.text('category')!)!,
              assetCode: r.text('asset_code'),
              serialNo: r.text('serial_no'),
              quantity: r.whole('quantity') ?? 1,
              unitCost: r.whole('unit_cost') ?? 0,
              boughtOn: r.date('bought_on'),
              supplier: r.text('supplier'),
              warrantyUntil: r.date('warranty_until'),
              nextServiceOn: r.date('next_service_on'),
              note: r.text('note'),
              depreciationRate: switch (r.amount('rate')) { final rate? => rate / 100, null => null },
            ),
          },
      ]),
    ),
  );
  return saved == true;
}
