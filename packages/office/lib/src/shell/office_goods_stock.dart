import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/books.dart';
import '../data/office_repository.dart';
import '../screens/stock_import.dart';
import '../screens/stock_screens.dart';
import 'office_navigation.dart';

/// The stock of what is sold, for Sales & counter → Items & stock.
class OfficeGoodsStock extends GoodsStockBook {
  const OfficeGoodsStock();

  static OfficeScope? _scopeIn(List<MyVenue>? all, String venueId) {
    final mine = all?.where((v) => v.venue.id == venueId).firstOrNull;
    return mine == null ? null : officeScopeFor(mine, all!);
  }

  @override
  AsyncValue<GoodsStockView> watch(WidgetRef ref, String venueId) => ref.watch(stockProvider(venueId)).whenData((stock) => (
        items: [
          for (final i in stock.items)
            if (i.venueId == venueId && i.isGoods)
              GoodsStock(
                id: i.id,
                itemId: i.salesItemId!,
                name: i.name,
                price: i.price ?? 0,
                unit: i.unit,
                amount: i.amount,
                quantity: i.quantity,
                lowAt: i.lowAt,
                cost: i.cost,
                value: i.value,
                sold: i.sold,
                takings: i.takings,
                costSold: i.costSold,
                isActive: i.isActive,
              ),
        ],
        untracked: [for (final p in stock.priceList) if (p.venueId == venueId) (id: p.id, name: p.name, price: p.price)],
      ));

  @override
  void refresh(WidgetRef ref) => refreshBooks(ref);

  @override
  Future<void> open(BuildContext context,
          {required String venueId, required String stockId, List<(String, String)> Function(WidgetRef ref)? facts, Future<bool> Function()? onChange}) =>
      showAppDialog<void>(
        context: context,
        builder: (_) => Consumer(builder: (context, ref, _) {
          final scope = _scopeIn(ref.watch(myVenuesProvider).valueOrNull, venueId);
          return scope == null ? const SizedBox.shrink() : StockDialog(scope: scope, itemId: stockId, facts: facts, onChange: onChange);
        }),
      );

  @override
  Future<void> stockIn(BuildContext context, WidgetRef ref, {required String venueId, required String stockId}) async {
    final scope = _scopeIn(await ref.read(myVenuesProvider.future), venueId);
    final item = (await ref.read(stockProvider(venueId).future)).items.where((i) => i.id == stockId).firstOrNull;
    if (scope == null || item == null || !context.mounted) return;
    final saved = await showAppDialog<bool>(context: context, builder: (_) => StockRecordDialog(scope: scope, item: item, kind: StockMoveKind.bought));
    if (saved == true && context.mounted) refreshBooks(ref);
  }

  @override
  Future<void> track(BuildContext context, WidgetRef ref, {required String venueId, required String itemId, required String name}) async {
    final scope = _scopeIn(await ref.read(myVenuesProvider.future), venueId);
    if (scope == null || !context.mounted) return;
    final saved = await showAppDialog<bool>(
        context: context, builder: (_) => StockItemDialog(scope: scope, branchId: venueId, goods: true, track: (id: itemId, name: name)));
    if (saved == true && context.mounted) refreshBooks(ref);
  }

  @override
  Future<void> import(BuildContext context, WidgetRef ref, String venueId) async {
    final scope = _scopeIn(await ref.read(myVenuesProvider.future), venueId);
    final stock = await ref.read(stockProvider(venueId).future);
    if (scope == null || !context.mounted) return;
    final saved = await showStockImport(context, ref, scope: scope, branchId: venueId, stock: stock, goods: true);
    if (saved && context.mounted) refreshBooks(ref);
  }
}
