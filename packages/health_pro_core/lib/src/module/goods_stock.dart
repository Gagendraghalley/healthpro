import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'module_providers.dart';

/// What is in stock of one thing a branch sells, and what it cost and earned.
class GoodsStock {
  final String id;

  /// The price-list item each sale of which takes one out.
  final String itemId;
  final String name;
  final int price;
  final String unit;

  /// '48 bottles'.
  final String amount;
  final int quantity;
  final int? lowAt;

  /// What one cost on average, and all of them.
  final int cost;
  final int value;

  /// This month at the counter: how many, for how much, and what they cost.
  final int sold;
  final int takings;
  final int costSold;

  /// False once it is no longer tracked; its movements are kept.
  final bool isActive;

  const GoodsStock({
    required this.id,
    required this.itemId,
    required this.name,
    this.price = 0,
    this.unit = 'piece',
    required this.amount,
    required this.quantity,
    this.lowAt,
    this.cost = 0,
    this.value = 0,
    this.sold = 0,
    this.takings = 0,
    this.costSold = 0,
    this.isActive = true,
  });

  int get profit => takings - costSold;
  bool get isOut => isActive && quantity <= 0;
  bool get isLow => isActive && lowAt != null && quantity <= lowAt!;
}

/// A branch's stock of what it sells, and what has a price but no stock.
typedef GoodsStockView = ({List<GoodsStock> items, List<({String id, String name, int price})> untracked});

/// The stock of what is sold, for the page that sells it: the module that
/// keeps the stock (Office) gives it ([HealthProModule.goodsStock]), Sales &
/// counter's Items & stock shows it, and neither imports the other.
abstract class GoodsStockBook {
  const GoodsStockBook();

  /// [venueId]'s. Call it in build.
  AsyncValue<GoodsStockView> watch(WidgetRef ref, String venueId);

  /// Reads it again, after something changed it.
  void refresh(WidgetRef ref);

  /// An item's details, an [AppDialog] for a window or a [SidePanelLayout]:
  /// its stock, its movements and what to record. [facts]
  /// are its seller's (price, category), kept up to date. [onChange] changes
  /// the item, and says whether it was removed; null for the stock's own form.
  Widget details(
      {Key? key, required String venueId, required String stockId, List<(String, String)> Function(WidgetRef ref)? facts, Future<bool> Function()? onChange});

  /// More of one came in: how many, what they cost and how they were paid.
  Future<void> stockIn(BuildContext context, WidgetRef ref, {required String venueId, required String stockId});

  /// Starts tracking [itemId], for someone who can't change the price list.
  Future<void> track(BuildContext context, WidgetRef ref, {required String venueId, required String itemId, required String name});

  /// Opening stock from Excel, for the same person.
  Future<void> import(BuildContext context, WidgetRef ref, String venueId);
}

/// The one in this build; null without a module that keeps stock.
final goodsStockBookProvider =
    Provider<GoodsStockBook?>((ref) => ref.watch(registeredModulesProvider).map((m) => m.goodsStock).nonNulls.firstOrNull);
