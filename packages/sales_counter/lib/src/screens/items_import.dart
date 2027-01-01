import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/sales_models.dart';
import '../data/sales_repository.dart';

/// The Excel template of Items & stock.
const itemsTemplate = ImportTemplate(id: 'sales-items', version: 3, sheetName: 'Items', columns: [
  ImportColumn('name', 'Name', help: 'The product or service the counter sells.', example: 'Bottled water', required: true, unique: true, min: 2, max: 80),
  ImportColumn('category', 'Category', help: 'The tab it is under at the counter. Empty puts it under Other; one that isn\'t in Categories yet is added there.', example: 'Drinks', max: 40),
  ImportColumn('price', 'Price', help: 'In whole Ngultrum: before GST, or with it where GST settings has prices include GST.', example: '30', type: ImportType.whole, required: true, min: 1, max: 10000000),
  ImportColumn('on_sale', 'On sale', help: 'Yes or No. Empty means Yes: the counter shows it.', example: 'Yes', type: ImportType.yesNo),
  ImportColumn('no_gst', 'No GST', help: 'Yes or No. Yes leaves it out of GST, where GST is charged. Empty means No.', example: 'No', type: ImportType.yesNo),
  ImportColumn('track_stock', 'Track stock',
      help: 'Yes or No. Empty means Yes: each one sold comes out of Stock. Type No for a service (a day pass, a massage).', example: 'Yes', type: ImportType.yesNo),
  ImportColumn('quantity', 'Quantity', help: 'How many there are now. Empty means 0.', example: '24', type: ImportType.whole, max: 100000),
  ImportColumn('cost', 'Unit cost',
      help: 'What one cost to buy, in whole Ngultrum. Leave it empty when what you paid is already in Expenses, or it counts twice.',
      example: '15', type: ImportType.whole, max: 1000000),
  ImportColumn('unit', 'Unit', help: 'How it is counted: piece, bottle, kg. Empty means piece.', example: 'bottle', max: 20),
  ImportColumn('low_at', 'Reorder level', help: 'You are told when this many are left.', example: '5', type: ImportType.whole, max: 100000),
]);

/// New items from Excel into [venue]'s price list, and into its stock where
/// the person has the right to it: [stocked] are the items with stock already,
/// null without the right. An item that is there and has none starts being
/// tracked when its row has a Quantity. True once they are in.
Future<bool> showItemsImport(BuildContext context, WidgetRef ref, {required Venue venue, required List<SalesItem> items, required Set<String>? stocked}) async {
  final canStock = stocked != null;
  final there = {for (final i in items) i.name.toLowerCase(): i};

  String? taken(ImportRow r) {
    final old = there[r.text('name')?.toLowerCase()];
    if (old == null) return null;
    if (stocked == null || stocked.contains(old.id)) return '${old.name} is already in Items & stock';
    if (r.whole('quantity') == null) return '${old.name} is already in Items & stock. Write its Quantity to start tracking it';
    return r.whole('price') == old.price ? null : '${old.name} is ${formatNu(old.price)}. Write that price here, or change it on the item';
  }

  // An item that is there keeps what it has; only its stock is new.
  Map<String, dynamic> details(ImportRow r, SalesItem? old) => SalesItem.details(
        name: old?.name ?? r.text('name')!,
        category: old == null ? r.text('category') : old.category,
        price: r.whole('price')!,
        isActive: old?.isActive ?? r.yes('on_sale') ?? true,
        gstExempt: old?.gstExempt ?? r.yes('no_gst') ?? false,
        trackStock: canStock && (r.yes('track_stock') ?? true) ? true : null,
        quantity: r.whole('quantity') ?? 0,
        unitCost: r.whole('cost') ?? 0,
        unit: r.text('unit'),
        lowAt: r.whole('low_at'),
      );

  final saved = await showAppDialog<bool>(
    context: context,
    builder: (_) => ImportDialog(
      title: 'Import items',
      subtitle: 'New items for the price list of ${venue.name}.',
      template: itemsTemplate,
      fileName: 'Health Pro items template',
      check: (rows) => [
        for (final r in rows) ...[
          if (taken(r) case final message?) ImportProblem(r.number, message),
          if (!canStock && (r.yes('track_stock') == true || r.whole('quantity') != null))
            ImportProblem(r.number, 'Your role doesn\'t include stock: type No for Track stock and leave Quantity empty')
          else if (r.yes('track_stock') == false && (r.whole('quantity') ?? 0) > 0)
            ImportProblem(r.number, 'It has a Quantity, but Track stock is No'),
        ],
      ],
      describe: (r) => (
        title: r.text('name') ?? '',
        subtitle: [r.text('category') ?? 'Other', if (r.yes('on_sale') == false) 'Not on sale', if (r.yes('no_gst') == true) 'No GST',
          if (canStock) r.yes('track_stock') == false ? 'No stock kept' : '${r.whole('quantity') ?? 0} in stock'].join(' · '),
        value: formatNu(r.whole('price') ?? 0),
      ),
      save: (rows) => ref.read(salesRepositoryProvider).importItems(venue.id, [
        for (final r in rows)
          {
            'row': r.number,
            if (there[r.text('name')!.toLowerCase()] case final old?) 'item_id': old.id,
            ...details(r, there[r.text('name')!.toLowerCase()]),
          },
      ]),
    ),
  );
  return saved == true;
}
