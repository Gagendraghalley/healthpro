/// Every page of Sales & counter. Each is one organisation's (its venue id).
abstract final class SalesRoutes {
  static const base = '/sales';

  /// Takings, best sellers, payment methods and open shifts.
  static const overview = '/sales/:id';

  /// The point of sale: the price list as tiles, the cart, payment.
  static const counter = '/sales/:id/counter';

  /// Every sale, found and voided.
  static const history = '/sales/:id/history';

  /// Cash shifts: open, closed, and any cash short or over.
  static const shifts = '/sales/:id/shifts';

  /// What the items are grouped by.
  static const categories = '/sales/:id/categories';

  /// The price list and its stock; ?category=Drinks for one category's.
  static const items = '/sales/:id/items';

  /// What the branch has left to sell (the page is the office package's).
  static const stock = '/sales/:id/stock';

  /// What a GST return needs, a tax period at a time.
  static const gst = '/sales/:id/gst';

  /// GST: on or off, its rate and the TPN (Back office).
  static const settings = '/sales/:id/settings';

  static String overviewFor(String id) => '/sales/$id';
  static String counterFor(String id) => '/sales/$id/counter';
  static String historyFor(String id) => '/sales/$id/history';
  static String shiftsFor(String id) => '/sales/$id/shifts';
  static String categoriesFor(String id) => '/sales/$id/categories';
  static String itemsFor(String id, {bool add = false, String? category}) =>
      '/sales/$id/items${add ? '?new=1' : category == null ? '' : '?category=${Uri.encodeQueryComponent(category)}'}';
  static String gstFor(String id) => '/sales/$id/gst';
  static String settingsFor(String id) => '/sales/$id/settings';

  /// The venue of a Sales page's [path], if it is one.
  static String? venueIdIn(String path) => RegExp(r'^/sales/([0-9a-fA-F-]{36})(/|$|\?)').firstMatch(path)?.group(1);
}
