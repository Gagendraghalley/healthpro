import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/sales_models.dart';
import '../data/sales_repository.dart';

/// The price list's Excel template.
const itemsTemplate = ImportTemplate(id: 'sales-items', sheetName: 'Items', columns: [
  ImportColumn('name', 'Name', help: 'The product or service the counter sells.', example: 'Bottled water', required: true, unique: true, min: 2, max: 80),
  ImportColumn('category', 'Category', help: 'The tab it is under at the counter. Empty puts it under Other.', example: 'Drinks', max: 40),
  ImportColumn('price', 'Price', help: 'Before GST, in whole Ngultrum.', example: '30', type: ImportType.whole, required: true, min: 1, max: 10000000),
  ImportColumn('on_sale', 'On sale', help: 'Yes or No. Empty means Yes: the counter shows it.', example: 'Yes', type: ImportType.yesNo),
  ImportColumn('no_gst', 'No GST', help: 'Yes or No. Yes leaves it out of GST, where GST is charged. Empty means No.', example: 'No', type: ImportType.yesNo),
]);

/// New items from Excel into [venue]'s price list. True once they are in.
Future<bool> showItemsImport(BuildContext context, WidgetRef ref, {required Venue venue, required List<SalesItem> items}) async {
  final taken = {for (final i in items) i.name.toLowerCase()};
  final saved = await showAppDialog<bool>(
    context: context,
    builder: (_) => ImportDialog(
      title: 'Import items',
      subtitle: 'New items for the price list of ${venue.name}.',
      template: itemsTemplate,
      fileName: 'Health Pro items template',
      check: (rows) => [
        for (final r in rows)
          if (r.text('name') case final name? when taken.contains(name.toLowerCase())) ImportProblem(r.number, '$name is already in Items & prices'),
      ],
      describe: (r) => (
        title: r.text('name') ?? '',
        subtitle: [r.text('category') ?? 'Other', if (r.yes('on_sale') == false) 'Not on sale', if (r.yes('no_gst') == true) 'No GST'].join(' · '),
        value: formatNu(r.whole('price') ?? 0),
      ),
      save: (rows) => ref.read(salesRepositoryProvider).importItems(venue.id, [
        for (final r in rows)
          {
            'row': r.number,
            ...SalesItem.details(
              name: r.text('name')!,
              category: r.text('category') ?? '',
              price: r.whole('price')!,
              isActive: r.yes('on_sale') ?? true,
              gstExempt: r.yes('no_gst') ?? false,
            ),
          },
      ]),
    ),
  );
  return saved == true;
}
