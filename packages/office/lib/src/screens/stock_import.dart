import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/books.dart';
import '../data/office_repository.dart';
import '../shell/office_navigation.dart';

const _unit = ImportColumn('unit', 'Unit', help: 'How it is counted: piece, bottle, kg. Empty means piece.', example: 'bottle', max: 20);
const _low = ImportColumn('low_at', 'Reorder level', help: 'You are told when this many are left.', example: '5', type: ImportType.whole, max: 100000);
const _count = ImportColumn('quantity', 'Quantity', help: 'How many there are now. Empty means 0.', example: '24', type: ImportType.whole, max: 100000);
const _cost = ImportColumn('cost', 'Unit cost',
    help: 'What one cost to buy, in whole Ngultrum. Leave it empty when what you paid is already in Expenses, or it counts twice.',
    example: '15', type: ImportType.whole, max: 1000000);

/// What the branch sells (Sales & counter → Items & stock).
const goodsTemplate = ImportTemplate(id: 'stock-goods', sheetName: 'Stock', columns: [
  // The price list keeps names to 80.
  ImportColumn('name', 'Name', help: 'The item\'s name, as in Items & stock when it is there already.', example: 'Bottled water', required: true, unique: true, min: 2, max: 80),
  _unit, _low, _count, _cost,
  ImportColumn('price', 'Selling price',
      help: 'What the counter sells one for, in whole Ngultrum: before GST, or with it where GST settings has prices include GST. Needed for an item that isn\'t in Items & stock yet: it is added there. Leave it empty for one that is.',
      example: '30', type: ImportType.whole, min: 1, max: 1000000),
]);

/// What the branch uses up (Office → Supplies stock).
const suppliesTemplate = ImportTemplate(id: 'stock-supplies', sheetName: 'Supplies', columns: [
  ImportColumn('name', 'Name', help: 'The item\'s name.', example: 'Hand towels', required: true, unique: true, min: 2),
  _unit, _low, _count, _cost,
]);

/// New items from Excel into [branchId]'s stock. True once they are in.
Future<bool> showStockImport(BuildContext context, WidgetRef ref,
    {required OfficeScope scope, required String branchId, required Stock stock, required bool goods}) async {
  final branch = scope.branchName(branchId);
  final taken = {for (final i in stock.items) if (i.venueId == branchId) i.name.toLowerCase(): i};
  final listed = {for (final p in stock.priceList) if (p.venueId == branchId) p.name.toLowerCase(): p};
  // Adding to the price list is Sales management's.
  final canPrice = scope.can('sales.manage');

  String? wrong(ImportRow r) {
    final name = r.text('name');
    if (name == null) return null;
    final old = taken[name.toLowerCase()];
    if (old != null) {
      if (!old.isActive) return '$name is already in this branch\'s stock (Inactive). Turn it on there instead.';
      return '$name is already in this branch\'s ${old.isGoods == goods ? 'stock' : goods ? 'supplies stock' : 'stock of goods to sell'}';
    }
    if (!goods) return null;
    final sold = listed[name.toLowerCase()];
    final price = r.whole('price');
    if (sold != null) {
      return price == null || price == sold.price ? null : '$name is ${formatNu(sold.price)} in Items & stock. Leave its selling price empty, or change it there.';
    }
    if (!canPrice) return '$name isn\'t in Items & stock. Someone with Sales management adds it there first.';
    return price == null ? '$name isn\'t in Items & stock yet: write its selling price' : null;
  }

  final saved = await showAppDialog<bool>(
    context: context,
    builder: (_) => ImportDialog(
      title: goods ? 'Import stock' : 'Import supplies',
      subtitle: 'New items for the stock of $branch.',
      template: goods ? goodsTemplate : suppliesTemplate,
      fileName: goods ? 'Health Pro stock template' : 'Health Pro supplies template',
      check: (rows) => [for (final r in rows) if (wrong(r) case final message?) ImportProblem(r.number, message)],
      describe: (r) {
        final price = r.whole('price') ?? listed[r.text('name')?.toLowerCase()]?.price;
        final cost = r.whole('cost');
        final low = r.whole('low_at');
        return (
          title: r.text('name') ?? '',
          subtitle: [
            if (goods && price != null) 'Sells at ${formatNu(price)}',
            cost == null ? 'No cost' : 'Cost ${formatNu(cost)} each',
            if (low != null) 'Reorder level $low',
          ].join(' · '),
          value: '${r.whole('quantity') ?? 0} ${unitFor(r.whole('quantity') ?? 0, r.text('unit') ?? 'piece')}',
        );
      },
      save: (rows) => ref.read(officeRepositoryProvider).importStock(scope.venueId, [
        for (final r in rows)
          {
            'row': r.number,
            'branch_id': branchId,
            'name': r.text('name'),
            'unit': r.text('unit') ?? 'piece',
            'low_at': '${r.whole('low_at') ?? ''}',
            'opening_quantity': '${r.whole('quantity') ?? 0}',
            'opening_cost': '${r.whole('cost') ?? 0}',
            if (goods)
              if (listed[r.text('name')!.toLowerCase()] case final sold?) 'sales_item_id': sold.id else 'selling_price': '${r.whole('price')}',
          },
      ]),
    ),
  );
  return saved == true;
}
