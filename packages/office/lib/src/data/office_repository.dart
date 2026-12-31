import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'office_models.dart';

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

  // ---- Assets ----

  Future<List<Asset>> assets(String organisationId) async {
    final rows = await _client.from('office_assets').select().eq('organisation_id', organisationId).order('name').limit(5000);
    return rows.map(Asset.fromJson).toList();
  }

  /// What happened to the organisation's assets, newest first.
  Future<List<AssetEvent>> assetEvents(String organisationId) async {
    final rows = await _client
        .from('office_asset_events')
        .select()
        .eq('organisation_id', organisationId)
        .order('happened_on', ascending: false)
        .order('created_at', ascending: false)
        .limit(5000);
    return rows.map(AssetEvent.fromJson).toList();
  }

  Future<String> saveAsset(String venueId, Map<String, dynamic> details, {String? assetId}) async =>
      await _client.rpc('office_save_asset_rated', params: {'venue_id': venueId, 'asset_id': assetId, 'details': details}) as String;

  Future<void> deleteAsset(String assetId) => _client.rpc('office_delete_asset', params: {'asset_id': assetId});

  /// kind, happened_on, quantity, amount, done_by, note, working,
  /// next_service_on, record_expense, method.
  Future<String> recordAssetEvent(String assetId, Map<String, dynamic> details) async =>
      await _client.rpc('office_record_asset_event_rated', params: {'asset_id': assetId, 'details': details}) as String;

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
          .order('full_name')
          .order('id')
          .range(from, from + page - 1);
      people.addAll(rows.map(OfficePerson.member));
      if (rows.length < page) return people;
    }
  }

  // ---- Staff, attendance and payroll ----

  Future<List<Employee>> employees(String organisationId) async {
    final rows = await _client.from('office_employees').select().eq('organisation_id', organisationId).order('full_name');
    return rows.map(Employee.fromJson).toList();
  }

  /// Everyone's pay, by employee (empty without payroll).
  Future<Map<String, EmployeePay>> employeePay(String organisationId) async {
    final rows = await _client.from('office_employee_pay').select().eq('organisation_id', organisationId);
    return {for (final r in rows) r['employee_id'] as String: EmployeePay.fromJson(r)};
  }

  Future<String> saveEmployee(String venueId, Map<String, dynamic> details, {String? employeeId}) async =>
      await _client.rpc('office_save_employee', params: {'venue_id': venueId, 'employee_id': employeeId, 'details': details})
          as String;

  Future<void> deleteEmployee(String employeeId) => _client.rpc('office_delete_employee', params: {'employee_id': employeeId});

  /// The register from [from] to [to] (both counted).
  Future<List<AttendanceMark>> attendance(String organisationId, {required DateTime from, required DateTime to}) async {
    final rows = await _client
        .from('office_attendance')
        .select()
        .eq('organisation_id', organisationId)
        .gte('day', isoDay(from))
        .lte('day', isoDay(to))
        .limit(20000);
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
    final rows = await _client
        .from('office_payslips')
        .select()
        .eq('organisation_id', organisationId)
        .eq('month', isoDay(monthOf(month)))
        .order('full_name');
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

final unfiledLinesProvider =
    FutureProvider.autoDispose.family<List<BankLine>, String>((ref, venueId) => ref.watch(officeRepositoryProvider).unfiledLines(venueId));

final assetsProvider =
    FutureProvider.autoDispose.family<List<Asset>, String>((ref, orgId) => ref.watch(officeRepositoryProvider).assets(orgId));

final assetEventsProvider = FutureProvider.autoDispose
    .family<List<AssetEvent>, String>((ref, orgId) => ref.watch(officeRepositoryProvider).assetEvents(orgId));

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
