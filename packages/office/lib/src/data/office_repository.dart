import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'books.dart';
import 'office_models.dart';
import 'purchases.dart';
import 'reconciliation.dart';

/// Every Supabase call of the Office module. Reads of the register and the
/// staff list go to the tables (Row Level Security shows each person their
/// organisation's, as their rights allow); the bank book and every write go
/// through the permission-checked functions of 20261224000001_office.sql.
class OfficeRepository {
  OfficeRepository(this._client);
  final SupabaseClient _client;

  Map<String, dynamic> _map(Object? json) => Map<String, dynamic>.from(json as Map);

  // ---- Bank book ----

  Future<BankBalances> bankBalances(String venueId) async =>
      BankBalances.fromJson(_map(await _client.rpc('office_bank_balances', params: {'venue_id': venueId})));

  /// [accountId]'s book from [from] to [to] (Bhutan days, both counted).
  Future<BankBook> bankBook(String accountId, {required DateTime from, required DateTime to}) async => BankBook.fromJson(_map(
      await _client.rpc('office_bank_book', params: {'account_id': accountId, 'from_on': isoDay(from), 'to_on': isoDay(to)})));

  Future<String> saveBankAccount(String venueId, Map<String, dynamic> details, {String? accountId}) async =>
      await _client.rpc('office_save_bank_account', params: {'venue_id': venueId, 'account_id': accountId, 'details': details})
          as String;

  Future<void> deleteBankAccount(String accountId) => _client.rpc('office_delete_bank_account', params: {'account_id': accountId});

  /// Bank lines in no account yet, newest first.
  Future<List<BankLine>> unfiledLines(String venueId) async {
    final rows = await _client.rpc('office_unfiled_bank_lines', params: {'venue_id': venueId}) as List? ?? const [];
    return [for (final r in rows) BankLine.fromJson(_map(r))];
  }

  Future<void> moveBankLine(String venueId, BankLine line, String accountId) => _client.rpc('office_move_bank_line',
      params: {'venue_id': venueId, 'source': line.source.value, 'line_id': line.id, 'account_id': accountId});

  /// An entry in [accountId]'s book: entry_on, kind, amount, reference,
  /// description (and to_account_id for a transfer).
  Future<String> saveBankEntry(String accountId, Map<String, dynamic> details, {String? entryId}) async =>
      await _client.rpc('office_save_bank_entry', params: {'account_id': accountId, 'entry_id': entryId, 'details': details})
          as String;

  Future<void> deleteBankEntry(String entryId) => _client.rpc('office_delete_bank_entry', params: {'entry_id': entryId});

  // ---- Bank reconciliation (20261231000019_bank_reconciliation.sql; its money is in chhetrum) ----

  Future<Reconciliation> reconciliation(String accountId, DateTime month) async => Reconciliation.fromJson(
      _map(await _client.rpc('office_bank_reconciliation', params: {'account_id': accountId, 'month': isoDay(month)})));

  Future<List<ReconMonth>> reconciliationMonths(String accountId) async => [
        for (final m in await _client.rpc('office_bank_months', params: {'account_id': accountId}) as List) ReconMonth.fromJson(_map(m)),
      ];

  Future<List<ReconAudit>> reconciliationAudit(String accountId) async => [
        for (final a in await _client.rpc('office_bank_audit_log', params: {'account_id': accountId}) as List) ReconAudit.fromJson(_map(a)),
      ];

  Future<void> startReconciling(String accountId, DateTime month) =>
      _client.rpc('office_bank_start', params: {'account_id': accountId, 'month': isoDay(month)});

  /// How many lines were added, and how many were already there.
  Future<({int added, int skipped})> importStatement(String accountId, List<Map<String, dynamic>> lines) async {
    final done = _map(await _client.rpc('office_bank_import', params: {'account_id': accountId, 'lines': lines}));
    return (added: (done['added'] as num).toInt(), skipped: (done['skipped'] as num).toInt());
  }

  Future<void> saveStatementLine(String accountId, Map<String, dynamic> details, {String? lineId}) =>
      _client.rpc('office_bank_save_line', params: {'account_id': accountId, 'line_id': lineId, 'details': details});

  Future<void> deleteStatementLine(String lineId) => _client.rpc('office_bank_delete_line', params: {'line_id': lineId});

  Future<void> setStatementBalance(String accountId, DateTime month, int balance) =>
      _client.rpc('office_bank_set_balance', params: {'account_id': accountId, 'month': isoDay(month), 'balance': balance});

  /// Each group is the same money: the statement's lines and the book's.
  Future<void> matchLines(String accountId, List<({List<BankStatementLine> bank, List<BookLine> book})> groups, {required MatchHow how}) =>
      _client.rpc('office_bank_match', params: {
        'account_id': accountId,
        'how': how.value,
        'groups': [
          for (final g in groups)
            {
              'statement': [for (final l in g.bank) l.id],
              'book': [for (final l in g.book) {'source': l.line.source.value, 'id': l.line.id}],
            },
        ],
      });

  Future<void> undoMatch(String matchId) => _client.rpc('office_bank_unmatch', params: {'match_id': matchId});

  /// Records a statement line as a bank entry and matches the two.
  Future<void> addToBook(String lineId, Map<String, dynamic> details) =>
      _client.rpc('office_bank_add_to_book', params: {'line_id': lineId, 'details': details});

  /// Why a line is on one side only; [source] for a book line.
  Future<void> noteLine(String accountId, String lineId, String note, {BankLineSource? source}) =>
      _client.rpc('office_bank_note', params: {'account_id': accountId, 'source': source?.value, 'line_id': lineId, 'note': note});

  Future<void> finishMonth(String accountId, DateTime month) =>
      _client.rpc('office_bank_finish', params: {'account_id': accountId, 'month': isoDay(month)});

  Future<void> reopenMonth(String accountId, DateTime month) =>
      _client.rpc('office_bank_reopen', params: {'account_id': accountId, 'month': isoDay(month)});

  // ---- Assets ----

  Future<List<Asset>> assets(String organisationId) async {
    final rows = await everyRow(
        (from, to) => _client.from('office_assets').select().eq('organisation_id', organisationId).order('name', ascending: true).order('id').range(from, to),
        most: maxListRows);
    return rows.map(Asset.fromJson).toList();
  }

  /// What happened to the organisation's assets, newest first.
  Future<List<AssetEvent>> assetEvents(String organisationId) async {
    final rows = await everyRow(
        (from, to) => _client
            .from('office_asset_events')
            .select()
            .eq('organisation_id', organisationId)
            .order('happened_on', ascending: false)
            .order('created_at', ascending: false)
            .order('id')
            .range(from, to),
        most: maxListRows);
    return rows.map(AssetEvent.fromJson).toList();
  }

  Future<String> saveAsset(String venueId, Map<String, dynamic> details, {String? assetId}) async =>
      await _client.rpc('office_save_asset_rated', params: {'venue_id': venueId, 'asset_id': assetId, 'details': details}) as String;

  /// New assets typed in Excel, all of them or none ([items] as [saveAsset]'s
  /// details, each with its 'row'; 20261231000020_asset_import.sql).
  Future<void> importAssets(String venueId, List<Map<String, dynamic>> items) =>
      _client.rpc('office_import_assets', params: {'venue_id': venueId, 'items': items});

  Future<void> deleteAsset(String assetId) => _client.rpc('office_delete_asset', params: {'asset_id': assetId});

  /// kind, happened_on, quantity, amount, done_by, note, working,
  /// next_service_on, record_expense, method.
  Future<String> recordAssetEvent(String assetId, Map<String, dynamic> details) async =>
      await _client.rpc('office_record_asset_event_rated', params: {'asset_id': assetId, 'details': details}) as String;

  // ---- Purchases (20261231000010_purchases.sql) ----

  Future<Purchases> purchases(String venueId) async =>
      Purchases.fromJson(_map(await _client.rpc('office_purchases', params: {'venue_id': venueId})));

  Future<String> saveSupplier(String venueId, Map<String, dynamic> details, {String? supplierId}) async =>
      await _client.rpc('office_save_supplier', params: {'venue_id': venueId, 'supplier_id': supplierId, 'details': details}) as String;

  Future<String> savePurchaseOrder(String venueId, Map<String, dynamic> details, {String? orderId}) async =>
      await _client.rpc('office_save_purchase_order', params: {'venue_id': venueId, 'order_id': orderId, 'details': details}) as String;

  Future<void> cancelPurchase(String orderId) => _client.rpc('office_cancel_purchase', params: {'order_id': orderId});

  /// One step of a purchase: the supplier's sales order or invoice, a
  /// received voucher or a return (of [id], the order), or the supplier's
  /// sales return (of [id], the return).
  Future<void> recordPurchase(PurchaseStep step, String id, Map<String, dynamic> details) =>
      _client.rpc(step.function, params: {step == PurchaseStep.salesReturn ? 'voucher_id' : 'order_id': id, 'details': details});

  Future<void> removePurchaseInvoice(String orderId) => _client.rpc('office_remove_purchase_invoice', params: {'order_id': orderId});

  Future<void> removePurchaseReceipt(String voucherId) => _client.rpc('office_remove_purchase_receipt', params: {'voucher_id': voucherId});

  /// Pays what is owed on an invoice, all of it or only [amount] ([expenseId]; needs venue.income).
  Future<void> payPurchase(String expenseId, PaymentMethod method, String? reference, {String? drawerId, int? amount, DateTime? dueOn}) => _client.rpc('office_pay_expense',
      params: {'expense_id': expenseId, 'method': method.value, 'reference': reference, 'drawer_id': drawerId, 'amount': amount, 'due_on': dueOn == null ? null : BhutanTime.formatIsoDate(dueOn)});

  // ---- Stock (20261231000011_stock.sql) ----

  Future<Stock> stock(String venueId) async => Stock.fromJson(_map(await _client.rpc('office_stock', params: {'venue_id': venueId})));

  Future<List<StockMove>> stockMoves(String itemId) async {
    final rows = await _client.rpc('office_stock_moves_of', params: {'item_id': itemId}) as List? ?? const [];
    return [for (final r in rows) StockMove.fromJson(_map(r))];
  }

  Future<String> saveStockItem(String venueId, Map<String, dynamic> details, {String? itemId}) async =>
      await _client.rpc('office_save_stock_item', params: {'venue_id': venueId, 'item_id': itemId, 'details': details}) as String;

  /// New items typed in Excel, all of them or none ([items] as [saveStockItem]'s
  /// details, each with its 'row'; 20261231000018_excel_import.sql).
  Future<void> importStock(String venueId, List<Map<String, dynamic>> items) =>
      _client.rpc('office_import_stock', params: {'venue_id': venueId, 'items': items});

  Future<void> recordStock(String itemId, Map<String, dynamic> details) =>
      _client.rpc('office_record_stock', params: {'item_id': itemId, 'details': details});

  Future<void> undoStockBought(String moveId) => _client.rpc('office_undo_stock_bought', params: {'move_id': moveId});

  // ---- Cash book and accounts (20261231000012_accounts.sql) ----

  /// The cash of [branchId], or of every branch.
  Future<CashBook> cashBook(String venueId, {String? branchId, required DateTime from, required DateTime to}) async =>
      CashBook.fromJson(_map(await _client.rpc('office_cash_book',
          params: {'venue_id': venueId, 'branch_id': branchId, 'from_on': isoDay(from), 'to_on': isoDay(to)})));

  Future<void> saveCashOpening(String venueId, String branchId, DateTime on, int cash) => _client.rpc('office_save_cash_opening',
      params: {'venue_id': venueId, 'branch_id': branchId, 'opening_on': isoDay(on), 'opening_cash': cash});

  Future<void> saveCashEntry(String venueId, Map<String, dynamic> details, {String? entryId}) =>
      _client.rpc('office_save_cash_entry', params: {'venue_id': venueId, 'entry_id': entryId, 'details': details});

  Future<void> deleteCashEntry(String entryId) => _client.rpc('office_delete_cash_entry', params: {'entry_id': entryId});

  Future<List<OpenDrawer>> openDrawers(String venueId) async {
    final rows = await _client.rpc('office_open_drawers', params: {'venue_id': venueId}) as List? ?? const [];
    return [for (final r in rows) OpenDrawer.fromJson(_map(r))];
  }

  Future<void> payFromDrawer(String expenseId, String? drawerId) =>
      _client.rpc('office_pay_from_drawer', params: {'expense_id': expenseId, 'drawer_id': drawerId});

  Future<Accounts> accounts(String venueId, {required DateTime from, required DateTime to}) async {
    final rows = await _client.rpc('office_accounts', params: {'venue_id': venueId, 'from_on': isoDay(from), 'to_on': isoDay(to)}) as List;
    return Accounts([for (final r in rows) LedgerAccount.fromJson(_map(r))]);
  }

  /// The journal, or one account's ([code]).
  Future<List<JournalLine>> ledger(String venueId, {String? code, required DateTime from, required DateTime to}) async {
    final rows = await _client.rpc('office_ledger',
        params: {'venue_id': venueId, 'code': code, 'from_on': isoDay(from), 'to_on': isoDay(to)}) as List? ?? const [];
    return [for (final r in rows) JournalLine.fromJson(_map(r))];
  }

  Future<void> saveJournalEntry(String venueId, Map<String, dynamic> details) =>
      _client.rpc('office_save_journal_entry', params: {'venue_id': venueId, 'details': details});

  Future<void> deleteJournalEntry(String entryId) => _client.rpc('office_delete_journal_entry', params: {'entry_id': entryId});

  /// The members of [venueId]'s organisation (every branch), by name; none
  /// for someone who may not see members.
  Future<List<OfficePerson>> members(String venueId) async {
    final branches = await _client.rpc('organisation_branches', params: {'venue': venueId}) as List? ?? [venueId];
    const page = 1000;
    final people = <OfficePerson>[];
    for (var from = 0;; from += page) {
      final rows = await _client
          .from('gym_members')
          .select('id, full_name, phone')
          .inFilter('venue_id', branches)
          .order('full_name', ascending: true)
          .order('id')
          .range(from, from + page - 1);
      people.addAll(rows.map(OfficePerson.member));
      if (rows.length < page) return people;
    }
  }

  // ---- Staff, attendance and payroll ----

  Future<List<Employee>> employees(String organisationId) async {
    final rows = await everyRow((from, to) =>
        _client.from('office_employees').select().eq('organisation_id', organisationId).order('full_name', ascending: true).order('id').range(from, to));
    return rows.map(Employee.fromJson).toList();
  }

  /// Everyone's pay, by employee (empty without payroll).
  Future<Map<String, EmployeePay>> employeePay(String organisationId) async {
    final rows = await everyRow(
        (from, to) => _client.from('office_employee_pay').select().eq('organisation_id', organisationId).order('employee_id', ascending: true).range(from, to));
    return {for (final r in rows) r['employee_id'] as String: EmployeePay.fromJson(r)};
  }

  Future<String> saveEmployee(String venueId, Map<String, dynamic> details, {String? employeeId}) async =>
      await _client.rpc('office_save_employee', params: {'venue_id': venueId, 'employee_id': employeeId, 'details': details})
          as String;

  Future<void> deleteEmployee(String employeeId) => _client.rpc('office_delete_employee', params: {'employee_id': employeeId});

  /// The register from [from] to [to] (both counted).
  Future<List<AttendanceMark>> attendance(String organisationId, {required DateTime from, required DateTime to}) async {
    final rows = await everyRow((first, last) => _client
        .from('office_attendance')
        .select()
        .eq('organisation_id', organisationId)
        .gte('day', isoDay(from))
        .lte('day', isoDay(to))
        .order('day', ascending: true)
        .order('employee_id', ascending: true)
        .range(first, last));
    return rows.map(AttendanceMark.fromJson).toList();
  }

  /// Marks [day] for each employee in [marks] (a null status clears it).
  Future<void> markAttendance(String venueId, DateTime day, Map<String, AttendanceStatus?> marks) =>
      _client.rpc('office_mark_attendance', params: {
        'venue_id': venueId,
        'day': isoDay(day),
        'marks': [
          for (final e in marks.entries) {'employee_id': e.key, 'status': e.value?.value},
        ],
      });

  Future<List<Payslip>> payslips(String organisationId, DateTime month) async {
    final rows = await everyRow((from, to) => _client
        .from('office_payslips')
        .select()
        .eq('organisation_id', organisationId)
        .eq('month', isoDay(monthOf(month)))
        .order('full_name', ascending: true)
        .order('id')
        .range(from, to));
    return rows.map(Payslip.fromJson).toList();
  }

  /// Every payslip of [employeeId], newest month first.
  Future<List<Payslip>> payslipsOf(String employeeId) async {
    final rows = await _client.from('office_payslips').select().eq('employee_id', employeeId).order('month', ascending: false);
    return rows.map(Payslip.fromJson).toList();
  }

  /// Drafts [month]'s payslips afresh. How many.
  Future<int> preparePayroll(String venueId, DateTime month) async =>
      (await _client.rpc('office_prepare_payroll', params: {'venue_id': venueId, 'month': isoDay(monthOf(month))}) as num).toInt();

  Future<void> savePayslip(String payslipId, List<PayLine> extras, {String? note}) => _client.rpc('office_save_payslip',
      params: {'payslip_id': payslipId, 'extras': [for (final e in extras) e.toJson()], 'note': note?.trim() ?? ''});

  /// Pays [payslipIds]: paid_on, method, reference, bank_account_id. How many.
  Future<int> payPayslips(String venueId, List<String> payslipIds,
          {required DateTime paidOn, required PaymentMethod method, String? reference, String? bankAccountId}) async =>
      (await _client.rpc('office_pay_payslips', params: {
        'venue_id': venueId,
        'payslip_ids': payslipIds,
        'details': {
          'paid_on': isoDay(paidOn),
          'method': method.value,
          'reference': reference?.trim() ?? '',
          'bank_account_id': bankAccountId,
        },
      }) as num)
          .toInt();

  Future<void> unpayPayslip(String payslipId) => _client.rpc('office_unpay_payslip', params: {'payslip_id': payslipId});

  Future<void> deletePayslip(String payslipId) => _client.rpc('office_delete_payslip', params: {'payslip_id': payslipId});
}

final officeRepositoryProvider = Provider<OfficeRepository>((ref) => OfficeRepository(ref.watch(supabaseProvider)));

final bankBalancesProvider =
    FutureProvider.autoDispose.family<BankBalances, String>((ref, venueId) => ref.watch(officeRepositoryProvider).bankBalances(venueId));

final bankBookProvider = FutureProvider.autoDispose.family<BankBook, ({String accountId, DateTime from, DateTime to})>(
    (ref, q) => ref.watch(officeRepositoryProvider).bankBook(q.accountId, from: q.from, to: q.to));

final reconciliationProvider = FutureProvider.autoDispose.family<Reconciliation, ({String accountId, DateTime month})>(
    (ref, q) => ref.watch(officeRepositoryProvider).reconciliation(q.accountId, q.month));

final unfiledLinesProvider =
    FutureProvider.autoDispose.family<List<BankLine>, String>((ref, venueId) => ref.watch(officeRepositoryProvider).unfiledLines(venueId));

final assetsProvider =
    FutureProvider.autoDispose.family<List<Asset>, String>((ref, orgId) => ref.watch(officeRepositoryProvider).assets(orgId));

final assetEventsProvider = FutureProvider.autoDispose
    .family<List<AssetEvent>, String>((ref, orgId) => ref.watch(officeRepositoryProvider).assetEvents(orgId));

final purchasesProvider =
    FutureProvider.autoDispose.family<Purchases, String>((ref, venueId) => ref.watch(officeRepositoryProvider).purchases(venueId));

final stockProvider = FutureProvider.autoDispose.family<Stock, String>((ref, venueId) => ref.watch(officeRepositoryProvider).stock(venueId));

final stockMovesProvider =
    FutureProvider.autoDispose.family<List<StockMove>, String>((ref, itemId) => ref.watch(officeRepositoryProvider).stockMoves(itemId));

final cashBookProvider = FutureProvider.autoDispose.family<CashBook, ({String venueId, String? branchId, DateTime from, DateTime to})>(
    (ref, q) => ref.watch(officeRepositoryProvider).cashBook(q.venueId, branchId: q.branchId, from: q.from, to: q.to));

final openDrawersProvider =
    FutureProvider.autoDispose.family<List<OpenDrawer>, String>((ref, venueId) => ref.watch(officeRepositoryProvider).openDrawers(venueId));

final accountsProvider = FutureProvider.autoDispose.family<Accounts, ({String venueId, DateTime from, DateTime to})>(
    (ref, q) => ref.watch(officeRepositoryProvider).accounts(q.venueId, from: q.from, to: q.to));

final ledgerProvider = FutureProvider.autoDispose.family<List<JournalLine>, ({String venueId, String? code, DateTime from, DateTime to})>(
    (ref, q) => ref.watch(officeRepositoryProvider).ledger(q.venueId, code: q.code, from: q.from, to: q.to));

/// After anything that moves money or stock: every book is read again.
void refreshBooks(WidgetRef ref) {
  ref.invalidate(bankBalancesProvider);
  ref.invalidate(bankBookProvider);
  ref.invalidate(reconciliationProvider);
  ref.invalidate(stockProvider);
  ref.invalidate(stockMovesProvider);
  ref.invalidate(cashBookProvider);
  ref.invalidate(openDrawersProvider);
  ref.invalidate(accountsProvider);
  ref.invalidate(ledgerProvider);
}

final employeesProvider =
    FutureProvider.autoDispose.family<List<Employee>, String>((ref, orgId) => ref.watch(officeRepositoryProvider).employees(orgId));

final officeMembersProvider =
    FutureProvider.autoDispose.family<List<OfficePerson>, String>((ref, venueId) => ref.watch(officeRepositoryProvider).members(venueId));

/// Who can report something: the staff working now, then the members. Each
/// only as far as the person looking may see them (Row Level Security).
final officePeopleProvider =
    FutureProvider.autoDispose.family<List<OfficePerson>, ({String orgId, String venueId})>((ref, q) async {
  final (staff, members) = await (ref.watch(employeesProvider(q.orgId).future), ref.watch(officeMembersProvider(q.venueId).future)).wait;
  final today = BhutanTime.today();
  return [
    for (final e in staff)
      if (e.leftOn == null || !e.leftOn!.isBefore(today)) OfficePerson.staff(e),
    ...members,
  ];
});

final employeePayProvider = FutureProvider.autoDispose
    .family<Map<String, EmployeePay>, String>((ref, orgId) => ref.watch(officeRepositoryProvider).employeePay(orgId));

final attendanceProvider =
    FutureProvider.autoDispose.family<List<AttendanceMark>, ({String orgId, DateTime from, DateTime to})>(
        (ref, q) => ref.watch(officeRepositoryProvider).attendance(q.orgId, from: q.from, to: q.to));

final payslipsProvider = FutureProvider.autoDispose.family<List<Payslip>, ({String orgId, DateTime month})>(
    (ref, q) => ref.watch(officeRepositoryProvider).payslips(q.orgId, q.month));

final employeePayslipsProvider = FutureProvider.autoDispose
    .family<List<Payslip>, String>((ref, employeeId) => ref.watch(officeRepositoryProvider).payslipsOf(employeeId));
