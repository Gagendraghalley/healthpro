/// The Office module's venue permissions (20261224000001_office.sql): the
/// database checks them; the app uses them to decide what to show. Only the
/// owner has them unless the organisation gives them to a role.
abstract final class OfficePermission {
  /// The organisation's bank accounts and each bank's book.
  static const bank = 'office.bank';

  /// The asset register: maintenance, damage and loss.
  static const assets = 'office.assets';

  /// The staff list and the daily attendance register.
  static const attendance = 'office.attendance';

  /// Salaries, payslips and paying them (and each employee's pay).
  static const payroll = 'office.payroll';

  /// Profit & loss, balance sheet, trial balance, ledger and journal entries.
  static const accounts = 'office.accounts';

  /// The stock of what is sold, at the branches it is given for: a Sales right
  /// (SalesPermission.stock), so not in [all]. [assets] covers it too.
  static const goodsStock = 'sales.stock';

  static const all = [bank, assets, attendance, payroll, accounts];
}
