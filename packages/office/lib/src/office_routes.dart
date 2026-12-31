/// Every page of the Office module. Each is one organisation's, opened from
/// one of its branches (the venue id); the books are the organisation's.
abstract final class OfficeRoutes {
  static const base = '/office';

  /// The first page the person may open.
  static const home = '/office/:id';

  /// Every bank account and its balance.
  static const bank = '/office/:id/bank';

  /// One account's book.
  static const bankBook = '/office/:id/bank/:accountId';

  /// The bank's statement beside an account's book (?account=).
  static const reconcile = '/office/:id/reconciliation';

  /// Every branch's cash.
  static const cash = '/office/:id/cash';

  /// Profit & loss, balance sheet, trial balance and the journal.
  static const accounts = '/office/:id/accounts';

  /// The asset register.
  static const assets = '/office/:id/assets';

  /// Maintenance, damage and loss over a period.
  static const assetReports = '/office/:id/assets/reports';

  /// Buying from suppliers: orders, invoices, received vouchers and returns.
  static const purchases = '/office/:id/assets/purchases';

  /// Each branch's stock of what it uses up.
  static const stock = '/office/:id/assets/stock';

  /// A branch's stock of what it sells: a page of Sales & counter's menu
  /// (SalesRoutes.stock), kept here with the rest of the stock.
  static const goodsStock = '/sales/:id/stock';

  /// Everyone who works here.
  static const staff = '/office/:id/staff';

  /// The daily register and the month's grid.
  static const attendance = '/office/:id/attendance';

  /// A month's payslips.
  static const payroll = '/office/:id/payroll';

  static String homeFor(String id) => '/office/$id';
  static String bankFor(String id) => '/office/$id/bank';
  static String bankBookFor(String id, String accountId) => '/office/$id/bank/$accountId';
  static String reconcileFor(String id, {String? accountId}) => '/office/$id/reconciliation${accountId == null ? '' : '?account=$accountId'}';
  static String cashFor(String id) => '/office/$id/cash';
  static String accountsFor(String id) => '/office/$id/accounts';
  static String stockFor(String id, {bool add = false}) => add ? '/office/$id/assets/stock?new=1' : '/office/$id/assets/stock';
  static String goodsStockFor(String id) => '/sales/$id/stock';
  static String assetsFor(String id, {bool add = false}) => add ? '/office/$id/assets?new=1' : '/office/$id/assets';
  static String assetReportsFor(String id) => '/office/$id/assets/reports';
  static String purchasesFor(String id, {bool add = false}) => add ? '/office/$id/assets/purchases?new=1' : '/office/$id/assets/purchases';
  static String staffFor(String id, {bool add = false}) => add ? '/office/$id/staff?new=1' : '/office/$id/staff';
  static String attendanceFor(String id) => '/office/$id/attendance';
  static String payrollFor(String id) => '/office/$id/payroll';

  /// The venue of an Office page's [path], if it is one.
  static String? venueIdIn(String path) => RegExp(r'^/office/([0-9a-fA-F-]{36})(/|$|\?)').firstMatch(path)?.group(1);
}
