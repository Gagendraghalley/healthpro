/// Sales & counter's venue permissions (20261210000001_sales_counter.sql):
/// the database checks them; the app uses them to decide what to show.
abstract final class SalesPermission {
  /// Sell at the counter, and open and close their own cash shift. Front
  /// desk, managers and owners by default.
  static const counter = 'sales.counter';

  /// The price list, every sale and cash shift, voiding sales, and the
  /// sales overview. Managers and owners by default.
  static const manage = 'sales.manage';
}
