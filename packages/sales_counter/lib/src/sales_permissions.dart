import 'package:health_pro_core/health_pro_core.dart';

/// Sales & counter's venue permissions (20261210000001_sales_counter.sql):
/// the database checks them; the app uses them to decide what to show.
abstract final class SalesPermission {
  /// Sell at the counter, and open and close their own cash shift. Front
  /// desk, managers and owners by default.
  static const counter = 'sales.counter';

  /// The price list, every sale and cash shift, voiding sales, and the
  /// sales overview. Managers and owners by default.
  static const manage = 'sales.manage';

  /// The stock of what is sold, what it cost and earned
  /// (20261231000014_goods_stock_right.sql). Managers and owners by default.
  static const stock = 'sales.stock';

  /// The Office's right to all stock, assets and purchases covers it too.
  static bool canStock(VenueAccess access) => access.can(stock) || access.can('office.assets');
}
