import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:office/office.dart';
import 'package:office/src/screens/asset_screens.dart';
import 'package:office/src/screens/bank_screens.dart';
import 'package:office/src/screens/payroll_screen.dart';
import 'package:office/src/screens/staff_screens.dart';
import 'package:office/src/shell/office_navigation.dart';

const _venueId = '11111111-2222-3333-4444-555555555555';
const _orgId = 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';

/// Remembers what the screens asked it to do.
class _FakeRepo extends Fake implements OfficeRepository {
  Map<String, AttendanceStatus?>? marked;
  DateTime? preparedMonth;
  List<String>? paid;
  PaymentMethod? paidWith;
  Map<String, dynamic>? assetEvent;
  List<OfficePerson> people = [
    OfficePerson.member(const {'id': 'm1', 'full_name': 'Pema Lhamo', 'phone': '+97517000001'}),
  ];

  @override
  Future<List<OfficePerson>> members(String venueId) async => people;

  @override
  Future<String> recordAssetEvent(String assetId, Map<String, dynamic> details) async {
    assetEvent = details;
    return 'ev1';
  }

  @override
  Future<void> markAttendance(String venueId, DateTime day, Map<String, AttendanceStatus?> marks) async => marked = Map.of(marks);

  @override
  Future<int> preparePayroll(String venueId, DateTime month) async {
    preparedMonth = month;
    return 2;
  }

  @override
  Future<int> payPayslips(String venueId, List<String> payslipIds,
      {required DateTime paidOn, required PaymentMethod method, String? reference, String? bankAccountId}) async {
    paid = payslipIds;
    paidWith = method;
    return payslipIds.length;
  }
}

final _bob = BankAccount(
  id: 'bob',
  bank: BhutanBank.bob,
  accountName: 'Peak Fitness',
  accountNumber: '200123456789',
  openingBalance: 10000,
  openingOn: DateTime(2026, 11, 1),
  receivesTransfers: true,
);
final _bnb = BankAccount(
  id: 'bnb',
  bank: BhutanBank.bnb,
  accountName: 'Peak Fitness',
  accountNumber: '110022003300',
  openingBalance: 0,
  openingOn: DateTime(2026, 11, 1),
  receivesTransfers: true,
);

BankLine _line(String id, BankLineSource source, String details, {int moneyIn = 0, int moneyOut = 0, int day = 3, String? ref}) =>
    BankLine(id: id, source: source, kind: 'x', onDay: DateTime(2026, 12, day), details: details, moneyIn: moneyIn, moneyOut: moneyOut, ref: ref);

final _book = BankBook(opening: 10000, lines: [
  _line('p1', BankLineSource.payment, 'Membership payment · Tashi', moneyIn: 1500, ref: '123456'),
  _line('e1', BankLineSource.entry, 'Cash deposited', moneyIn: 5000, day: 4),
  _line('x1', BankLineSource.expense, 'Electricity, water and internet · Bhutan Power', moneyOut: 1200, day: 5),
]);

Payslip _slip(String id, String name, {bool paid = false}) => Payslip.fromJson({
      'id': id,
      'venue_id': _venueId,
      'employee_id': 'emp-$id',
      'month': '2026-10-01',
      'full_name': name,
      'position': 'Trainer',
      'days_in_month': 31,
      'employed_days': 31,
      'present': 1,
      'absent': 1,
      'half_days': 1,
      'unmarked': 28,
      'paid_days': 29.5,
      'basic_pay': 31000,
      'earned_basic': 29500,
      'allowances': [
        {'name': 'House rent', 'amount': 2950}
      ],
      'deductions': [
        {'name': 'Provident fund (10%)', 'amount': 2950},
        {'name': 'TDS', 'amount': 500}
      ],
      'extras': [
        {'name': 'Bonus', 'amount': 1000, 'kind': 'earning'}
      ],
      'gross': 33450,
      'total_deductions': 3450,
      'net': 30000,
      'status': paid ? 'paid' : 'draft',
      if (paid) 'paid_on': '2026-11-02',
      if (paid) 'method': 'bank',
    });

final _tashi =
    Employee(id: 'emp-1', venueId: _venueId, fullName: 'Tashi Dema', position: 'Trainer', joinedOn: DateTime(2026, 1, 1), userId: 'u-tashi');
final _kinley = Employee(id: 'emp-2', venueId: _venueId, fullName: 'Kinley Wangmo', position: 'Cleaner', joinedOn: DateTime(2026, 1, 1));

void main() {
  group('bank book', () {
    test('every line carries the balance after it, from what was brought forward', () {
      expect([for (final r in _book.balanced) r.balance], [11500, 16500, 15300]);
      expect((_book.moneyIn, _book.moneyOut, _book.closing), (6500, 1200, 15300));
    });

    test('an account reads as its bank and the last 4 of its number', () {
      expect(_bob.title, 'BoB ··6789');
      expect(_bob.takes, 'Takes bank transfers');
      expect(_bnb.takes, 'Takes bank transfers');
      final other = BankAccount(
          id: 'o', bank: BhutanBank.other, bankName: 'Druk PNB', accountName: 'X', accountNumber: '99', openingBalance: 0, openingOn: DateTime(2026));
      expect((other.bankLabel, other.masked), ('Druk PNB', '··99'));
    });

    test('a payment shows its receipt and journal number; an entry its cheque number', () {
      final paid = BankLine.fromJson({
        'id': 'p',
        'source': 'payment',
        'kind': 'sale',
        'on_day': '2026-12-03',
        'details': 'Counter sale',
        'ref': '777',
        'receipt_no': 12,
        'money_in': 500,
        'money_out': 0,
      });
      expect(paid.reference, 'Receipt 000012 · JRN 777');
      expect(paid.canMove, isTrue);
      expect(_line('e', BankLineSource.entry, 'Deposit', ref: 'CHQ 5').reference, 'CHQ 5');
      expect(_line('e', BankLineSource.entry, 'Deposit').canMove, isFalse);
    });

    test('an entry in Expenses says what it was spent on', () {
      BankLine entry(String kind, String? spentOn) => BankLine.fromJson({
            'id': 'x', 'source': 'entry', 'kind': kind, 'on_day': '2026-12-20', 'details': 'X', 'money_in': 0, 'money_out': 100,
            'expense_category': spentOn,
          });
      expect(entry('charges', 'bank_charges').expenseKind, ExpenseKind.bankCharges);
      expect(entry('money_out', 'rent').expenseKind, ExpenseKind.rent);
      expect(entry('money_out', null).expenseKind, isNull, reason: 'a loan repaid isn\'t spending');
      expect([for (final k in ExpenseKind.values) k.value], [
        'rent', 'salaries', 'equipment', 'maintenance', 'utilities', 'supplies', 'marketing', 'bank_charges', 'fees', 'other',
      ], reason: 'the kinds gym_expenses takes');
    });

    test('the balances add up the open accounts only', () {
      final b = BankBalances.fromJson({
        'accounts': [
          {'account': _json(_bob), 'balance': 12400, 'month_in': 600, 'month_out': 1200},
          {'account': {..._json(_bnb), 'is_active': false}, 'balance': 2000},
        ],
        'unfiled': 3,
      });
      expect((b.total, b.open.length, b.unfiled), (12400, 1, 3));
    });
  });

  group('assets', () {
    test('worth less every month, never below nothing (as office_depreciated)', () {
      final mill = Asset.fromJson(const {'id': 'a1', 'venue_id': _venueId, 'name': 'Mill', 'category': 'machine', 'quantity': 1,
        'unit_cost': 120000, 'bought_on': '2025-01-20', 'depreciation_rate': 12.5});
      expect(mill.worthOn(DateTime(2025, 1, 31)), 120000);
      expect(mill.worthOn(DateTime(2025, 2)), 118750);
      expect(mill.worthOn(DateTime(2026, 1), rate: 10), 108000);
      expect(mill.worthOn(DateTime(2040)), 0);
      expect(Asset.depreciatedAfter(1000, 100, 1), 83);
      expect(percentText(12.5), '12.5%');
      expect(percentText(10), '10%');
    });

    final dumbbells = Asset(
        id: 'a1', venueId: _venueId, name: 'Dumbbells', category: AssetCategory.equipment, quantity: 20, unitCost: 1500,
        nextServiceOn: DateTime(2026, 12, 30));

    test('what can happen next follows its condition', () {
      expect(dumbbells.nextEvents.first, AssetEventKind.maintenance);
      expect(const Asset(id: 'a', venueId: _venueId, name: 'X', category: AssetCategory.other, status: AssetStatus.lost).nextEvents,
          [AssetEventKind.backInUse, AssetEventKind.disposed]);
      expect(const Asset(id: 'a', venueId: _venueId, name: 'X', category: AssetCategory.other, status: AssetStatus.disposed).nextEvents,
          isEmpty);
    });

    test('a service is due within two weeks; its value is each times how many', () {
      expect(dumbbells.serviceDue(DateTime(2026, 12, 20)), isTrue);
      expect(dumbbells.serviceDue(DateTime(2026, 12, 1)), isFalse);
      expect(dumbbells.value, 30000);
    });

    test('what it cost goes into Expenses once, and not for part of a set split off', () {
      const assetJson = {'id': 'a2', 'venue_id': _venueId, 'name': 'Bench', 'category': 'equipment', 'quantity': 2, 'unit_cost': 9000};
      expect(dumbbells.canAddToExpenses, isTrue);
      expect(Asset.fromJson({...assetJson, 'expense_id': 'x1'}).canAddToExpenses, isFalse);
      expect(Asset.fromJson({...assetJson, 'split_from': 'a0'}).canAddToExpenses, isFalse);
    });

    test('a period adds up maintenance, damage, loss and write-offs', () {
      AssetEvent e(AssetEventKind kind, int amount, {int quantity = 1, int day = 10}) =>
          AssetEvent(id: '$kind$day', assetId: 'a1', venueId: _venueId, happenedOn: DateTime(2026, 12, day), kind: kind, quantity: quantity, amount: amount);
      final t = AssetTotals.of([
        e(AssetEventKind.maintenance, 800),
        e(AssetEventKind.repair, 1200),
        e(AssetEventKind.lost, 3000, quantity: 2),
        e(AssetEventKind.disposed, 20000),
        e(AssetEventKind.damaged, 500, day: 2),
      ], DateTime(2026, 12, 5), DateTime(2026, 12, 31));
      expect((t.serviced, t.serviceCost, t.lost, t.lostValue, t.writtenOff, t.recovered, t.damaged), (2, 2000, 2, 3000, 1, 20000, 0));
    });
  });

  group('staff and payroll', () {
    test('a payslip lists the basic for the days paid, the allowances and the extras', () {
      final p = _slip('1', 'Tashi Dema');
      expect(p.paidDaysText, '29.5');
      expect([for (final l in p.earnings) '${l.name} ${l.amount}'],
          ['Basic pay (29.5 of 31 days) 29500', 'House rent 2950', 'Bonus 1000']);
      expect([for (final l in p.takenOff) l.name], ['Provident fund (10%)', 'TDS']);
      expect(payrollTotals([p, _slip('2', 'Kinley', paid: true)]),
          (count: 2, paid: 1, gross: 66900, deductions: 6900, net: 60000, netPaid: 30000));
    });

    test("someone's pay a month: before deductions and to take home", () {
      const pay = EmployeePay(
          employeeId: 'e', basicPay: 31000, pfPercent: 10, allowances: [PayLine('House rent', 3100)], deductions: [PayLine('TDS', 500)]);
      expect((pay.monthly, pay.takeHome), (34100, 30500));
      expect(pay.toJson()['allowances'], [
        {'name': 'House rent', 'amount': 3100}
      ]);
    });

    test("a month's register counts each person's marks", () {
      final m = AttendanceMonth([
        AttendanceMark(employeeId: 'e', day: DateTime(2026, 10, 5), status: AttendanceStatus.absent),
        AttendanceMark(employeeId: 'e', day: DateTime(2026, 10, 6), status: AttendanceStatus.halfDay),
        AttendanceMark(employeeId: 'e', day: DateTime(2026, 10, 7), status: AttendanceStatus.present),
      ]);
      expect(m.of('e', DateTime(2026, 10, 6))?.status, AttendanceStatus.halfDay);
      expect(m.countsOf('e')[AttendanceStatus.absent], 1);
      expect(m.countsOf('nobody')[AttendanceStatus.present], 0);
    });

    test('someone from the team is on the app; someone added in Office is not', () {
      Map<String, dynamic> row(String? user) =>
          {'id': 'e', 'venue_id': _venueId, 'full_name': 'X Y', 'joined_on': '2026-01-01', 'user_id': user};
      expect(Employee.fromJson(row('u1')).onTeam, isTrue);
      expect(Employee.fromJson(row(null)).onTeam, isFalse);
    });

    test('someone works from the day they join to the day they leave', () {
      final e = Employee(id: 'e', venueId: _venueId, fullName: 'X', joinedOn: DateTime(2026, 10, 16), leftOn: DateTime(2026, 11, 30));
      expect(e.worksOn(DateTime(2026, 10, 15)), isFalse);
      expect(e.worksOn(DateTime(2026, 10, 16)), isTrue);
      expect(e.current(DateTime(2026, 12, 1)), isFalse);
    });
  });

  final venue = Venue.fromJson({
    'id': _venueId,
    'type': 'gym',
    'name': 'Peak Fitness',
    'dzongkhag': 'Thimphu',
    'verification_status': 'verified',
    'created_at': '2026-11-01T00:00:00Z',
    'organisation_id': _orgId,
  });

  group('menu', () {
    test('Office opens on the bank book, else the register, payroll or the assets', () {
      expect(officeHomeFor(VenueAccess(venue, VenueRole.owner)), OfficeRoutes.bankFor(_venueId));
      expect(officeHomeFor(VenueAccess(venue, VenueRole.manager, permissions: const {OfficePermission.attendance})),
          OfficeRoutes.attendanceFor(_venueId));
      expect(officeHomeFor(VenueAccess(venue, VenueRole.manager, permissions: const {OfficePermission.assets})),
          OfficeRoutes.assetsFor(_venueId));
      expect(OfficeRoutes.venueIdIn(OfficeRoutes.payrollFor(_venueId)), _venueId);
      expect(OfficeRoutes.venueIdIn('/sales/$_venueId'), isNull);
    });

    Future<ServiceNav?> navFor(WidgetTester tester, String role, Set<String> rights) async {
      ServiceNav? nav;
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: [
          currentUserIdProvider.overrideWithValue('u1'),
          myVenuesProvider.overrideWith((ref) async => [MyVenue(venue, role, permissions: rights, organisationName: 'Peak Fitness Pvt Ltd')]),
        ],
        child: Consumer(builder: (context, ref, _) {
          nav = officeNavigation(ref, OfficeRoutes.bankFor(_venueId), name: 'Office', icon: Icons.business_center_rounded, color: Colors.blue);
          return const SizedBox();
        }),
      ));
      await tester.pumpAndSettle();
      return nav;
    }

    List<String> labels(ServiceNav nav) => [for (final s in nav.sections) for (final d in s.items) d.label];

    testWidgets('the owner sees it all; a manager only what they were given; the desk none of it', (tester) async {
      final owner = await navFor(tester, VenueRole.owner, const {});
      expect(labels(owner!), ['Finance', 'Purchasing', 'Assets', 'Staff & payroll']);
      expect([for (final d in owner.pages) d.label],
          ['Bank book', 'Bank reconciliation', 'Cash book', 'Accounts', 'Purchases', 'Supplies stock', 'Asset register', 'Asset reports', 'Attendance', 'Payroll', 'Staff list']);
      expect(owner.scope?.label, 'Peak Fitness Pvt Ltd');
      final manager = await navFor(tester, VenueRole.manager, const {OfficePermission.attendance});
      expect(labels(manager!), ['Staff & payroll']);
      expect([for (final d in manager.pages) d.label], ['Attendance', 'Staff list']);
      expect(await navFor(tester, VenueRole.staff, const {'sales.counter'}), isNull);
    });
  });

  group('pages', () {
    List<Override> overrides({required String role, Set<String> rights = const {}, _FakeRepo? repo, List<Payslip>? payslips}) => [
          currentUserIdProvider.overrideWithValue('u1'),
          unreadCountProvider.overrideWithValue(0),
          myVenuesProvider.overrideWith((ref) async => [MyVenue(venue, role, permissions: rights, organisationName: 'Peak Fitness')]),
          bankBalancesProvider.overrideWith((ref, id) async => BankBalances(accounts: [
                BankAccountSummary(account: _bob, balance: 15300, monthIn: 6500, monthOut: 1200, lastOn: DateTime(2026, 12, 5)),
                BankAccountSummary(account: _bnb, balance: 2000),
              ], unfiled: 2)),
          bankBookProvider.overrideWith((ref, q) async => _book),
          employeesProvider.overrideWith((ref, id) async => [_kinley, _tashi]),
          employeePayProvider.overrideWith((ref, id) async => {
                'emp-1': const EmployeePay(employeeId: 'emp-1', basicPay: 31000, pfPercent: 10, allowances: [PayLine('House rent', 3100)]),
              }),
          attendanceProvider.overrideWith((ref, q) async => [AttendanceMark(employeeId: 'emp-1', day: q.from, status: AttendanceStatus.present)]),
          payslipsProvider.overrideWith((ref, q) async => payslips ?? [_slip('1', 'Tashi Dema'), _slip('2', 'Kinley Wangmo', paid: true)]),
          assetsProvider.overrideWith((ref, id) async => [
                const Asset(id: 'a1', venueId: _venueId, name: 'Treadmill', category: AssetCategory.machine, unitCost: 120000),
                const Asset(
                    id: 'a2', venueId: _venueId, name: 'Dumbbells 10 kg', category: AssetCategory.equipment, quantity: 2, unitCost: 1500,
                    status: AssetStatus.lost),
              ]),
          assetEventsProvider.overrideWith((ref, id) async => [
                AssetEvent(
                    id: 'e1', assetId: 'a2', venueId: _venueId, happenedOn: BhutanTime.today(), kind: AssetEventKind.lost, quantity: 2, amount: 3000),
              ]),
          unfiledLinesProvider.overrideWith((ref, id) async => const []),
          if (repo != null) officeRepositoryProvider.overrideWithValue(repo),
        ];

    Future<void> show(WidgetTester tester, Widget page, Size size,
        {String role = VenueRole.owner, Set<String> rights = const {}, bool dark = false, _FakeRepo? repo, List<Payslip>? payslips, List<AssetEvent>? events}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: [
          ...overrides(role: role, rights: rights, repo: repo, payslips: payslips),
          if (events != null) assetEventsProvider.overrideWith((ref, id) async => events),
        ],
        child: MaterialApp(theme: dark ? AppTheme.dark : AppTheme.light, home: page),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('asset reports: repairs show with maintenance, by tab, from the card and by search', (tester) async {
      AssetEvent event(String id, AssetEventKind kind, int amount, String by) =>
          AssetEvent(id: id, assetId: 'a1', venueId: _venueId, happenedOn: BhutanTime.today(), kind: kind, amount: amount, doneBy: by);
      await show(tester, const AssetReportsScreen(venueId: _venueId), const Size(1440, 1400), events: [
        event('1', AssetEventKind.maintenance, 500, 'Karma'),
        event('2', AssetEventKind.repair, 900, 'Sonam'),
        event('3', AssetEventKind.damaged, 4000, 'Pema'),
      ]);
      expect(find.text('3 records'), findsNothing, reason: 'a band for each kind');
      expect(find.text('1 record'), findsNWidgets(3));
      await tester.tap(find.descendant(of: find.byType(PosStat), matching: find.text('Serviced')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show them in the list'));
      await tester.pumpAndSettle();
      expect((find.text('Karma').evaluate().length, find.text('Sonam').evaluate().length, find.text('Pema').evaluate().length), (1, 1, 0));
      await tester.tap(find.widgetWithText(PosCategoryTab, 'All'));
      await tester.enterText(find.byType(TextField), 'pema');
      await tester.pumpAndSettle();
      expect((find.text('Karma').evaluate().length, find.text('Pema').evaluate().length), (0, 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets("an account's book by money in or out, and found", (tester) async {
      await show(tester, const BankBookScreen(venueId: _venueId, accountId: 'bob'), const Size(1440, 1000));
      await tester.tap(find.widgetWithText(PosCategoryTab, 'Money in'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bhutan Power'), findsNothing);
      expect(find.text('Cash deposited'), findsOneWidget);
      expect(find.text('Ends at Nu. 15,300'), findsOneWidget, reason: "the month's end, not the last line shown");
      await tester.tap(find.widgetWithText(PosCategoryTab, 'All'));
      await tester.enterText(find.byType(TextField), '123456');
      await tester.pumpAndSettle();
      expect(find.text('Membership payment · Tashi'), findsOneWidget);
      expect(find.text('Cash deposited'), findsNothing);
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear the search'));
      await tester.pumpAndSettle();
      expect(find.text('Cash deposited'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the asset register by category, sorted, by tab and found', (tester) async {
      await show(tester, const AssetsScreen(venueId: _venueId), const Size(1440, 1000));
      expect(find.text('Machines'), findsNWidgets(2), reason: 'the band, and under its name');
      expect(find.text('1 asset'), findsOneWidget);
      expect(find.text('Dumbbells 10 kg'), findsNothing, reason: 'lost, so not held');
      await tester.tap(find.text('COST'));
      await tester.pumpAndSettle();
      expect(find.text('Machines'), findsOneWidget, reason: 'one list while sorted: only under its name');
      expect(find.text('1 asset'), findsNothing);
      await tester.tap(find.widgetWithText(PosCategoryTab, 'Lost'));
      await tester.pumpAndSettle();
      expect(find.text('Dumbbells 10 kg'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear the search'));
      await tester.pumpAndSettle();
      expect(find.text('Dumbbells 10 kg'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets("the asset register's shortcuts: find, add, change details, save", (tester) async {
      Future<void> press(LogicalKeyboardKey key, {String? character, LogicalKeyboardKey? held}) async {
        if (held != null) await tester.sendKeyDownEvent(held);
        await tester.sendKeyEvent(key, character: character);
        if (held != null) await tester.sendKeyUpEvent(held);
        await tester.pumpAndSettle();
      }

      for (final size in [const Size(1440, 1000), const Size(1000, 800)]) {
        await show(tester, const AssetsScreen(venueId: _venueId), size);
        expect(find.byType(ShortcutsButton), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$size');
      }
      await press(LogicalKeyboardKey.slash, character: '?');
      expect(find.text('Keyboard shortcuts'), findsOneWidget);
      await press(LogicalKeyboardKey.keyN, character: 'n');
      expect(find.byType(AssetFormDialog), findsNothing, reason: 'the list is open over the page');
      await press(LogicalKeyboardKey.escape);

      await press(LogicalKeyboardKey.slash, character: '/');
      await press(LogicalKeyboardKey.keyN, character: 'n');
      expect(find.byType(AssetFormDialog), findsNothing, reason: 'typing in the search');
      await press(LogicalKeyboardKey.escape);
      await press(LogicalKeyboardKey.keyN, character: 'n');
      expect(find.byType(AssetFormDialog), findsOneWidget);
      await press(LogicalKeyboardKey.enter, held: LogicalKeyboardKey.controlLeft);
      expect(find.text('Give it a name (2 characters or more)'), findsOneWidget, reason: 'Save, which checks the form');
      await press(LogicalKeyboardKey.escape);
      expect(find.byType(AssetFormDialog), findsNothing);

      await tester.tap(find.textContaining('Treadmill').first);
      await tester.pumpAndSettle();
      expect(find.byType(AssetDialog), findsOneWidget);
      await press(LogicalKeyboardKey.keyE, character: 'e');
      expect(find.byType(AssetFormDialog), findsOneWidget);
      await press(LogicalKeyboardKey.escape);
      expect(find.byType(AssetFormDialog), findsNothing);
      expect(find.byType(AssetDialog), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Every button of the window says its key: Remove asks first, Esc closes one window at a time.
      for (final keys in ['Del', 'Esc', 'E', 'R']) {
        expect(find.descendant(of: find.byType(AssetDialog), matching: find.byWidgetPredicate((w) => w is Keycaps && w.keys == keys)), findsOneWidget, reason: keys);
      }
      await press(LogicalKeyboardKey.keyR, character: 'r');
      expect(find.byType(PopupMenuItem<AssetEventKind>), findsWidgets);
      await press(LogicalKeyboardKey.escape);
      expect(find.byType(PopupMenuItem<AssetEventKind>), findsNothing);
      await press(LogicalKeyboardKey.delete);
      expect(find.textContaining('leaves the register'), findsOneWidget);
      await press(LogicalKeyboardKey.escape);
      expect(find.textContaining('leaves the register'), findsNothing);
      expect(find.byType(AssetDialog), findsOneWidget);
      await press(LogicalKeyboardKey.escape);
      expect(find.byType(AssetDialog), findsNothing);
    });

    testWidgets('P prints the payroll and the asset report, not while typing or with a window open', (tester) async {
      final said = find.textContaining('Printing is on the website');
      Future<void> press() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.keyP, character: 'p');
        await tester.pump();
      }

      for (final screen in const [PayrollScreen(venueId: _venueId), AssetReportsScreen(venueId: _venueId)]) {
        for (final size in [const Size(1000, 800), const Size(1440, 1000)]) {
          await show(tester, screen, size);
          expect(find.byWidgetPredicate((w) => w is Keycaps && w.keys == 'P'), findsOneWidget);
          expect(tester.takeException(), isNull, reason: '$screen $size');
        }
        await tester.tap(find.byType(TextField).first);
        await tester.pump();
        await press();
        expect(said, findsNothing, reason: 'typing');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
        await tester.pumpAndSettle();
        expect(find.text('Keyboard shortcuts'), findsOneWidget);
        await press();
        expect(said, findsNothing, reason: 'the list is open');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        await press();
        expect(said, findsOneWidget, reason: 'the print, which only a browser does');
      }
    });

    testWidgets('payroll: W works the month out again at every computer width', (tester) async {
      for (final width in [1000.0, 1100.0, 1200.0, 1280.0]) {
        await show(tester, const PayrollScreen(venueId: _venueId), Size(width, 1000), repo: _FakeRepo());
        for (final keys in ['P', 'X', 'W', 'Y']) {
          expect(find.byWidgetPredicate((w) => w is Keycaps && w.keys == keys), findsOneWidget, reason: '$keys $width');
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.keyW, character: 'w');
        await tester.pumpAndSettle();
        expect(find.byType(Dialog).evaluate().isNotEmpty || find.byType(SnackBar).evaluate().isNotEmpty, isTrue, reason: '$width');
      }
    });

    testWidgets("the bank book's shortcuts: accounts, entries, change, save", (tester) async {
      Future<void> press(LogicalKeyboardKey key, {String? character, LogicalKeyboardKey? held}) async {
        if (held != null) await tester.sendKeyDownEvent(held);
        await tester.sendKeyEvent(key, character: character);
        if (held != null) await tester.sendKeyUpEvent(held);
        await tester.pumpAndSettle();
      }

      await show(tester, const BankScreen(venueId: _venueId), const Size(1000, 800));
      expect(find.byType(ShortcutsButton), findsOneWidget);
      await press(LogicalKeyboardKey.keyN, character: 'n');
      expect(find.text('New bank account'), findsOneWidget);
      await press(LogicalKeyboardKey.escape);
      expect(find.text('New bank account'), findsNothing);
      expect(tester.takeException(), isNull);

      for (final size in [const Size(1000, 800), const Size(1440, 1000)]) {
        await show(tester, const BankBookScreen(venueId: _venueId, accountId: 'bob'), size);
        expect(tester.takeException(), isNull, reason: '$size');
      }
      await press(LogicalKeyboardKey.slash, character: '/');
      await press(LogicalKeyboardKey.keyN, character: 'n');
      expect(find.text('New entry'), findsNothing, reason: 'typing in the search');
      await press(LogicalKeyboardKey.escape);
      await press(LogicalKeyboardKey.keyN, character: 'n');
      expect(find.text('New entry'), findsOneWidget);
      await press(LogicalKeyboardKey.enter, held: LogicalKeyboardKey.controlLeft);
      expect(find.text('New entry'), findsOneWidget, reason: 'an empty form is not saved');
      await press(LogicalKeyboardKey.escape);
      await press(LogicalKeyboardKey.keyE, character: 'e');
      expect(find.byType(BankAccountDialog), findsOneWidget);
      await press(LogicalKeyboardKey.escape);
      await press(LogicalKeyboardKey.slash, character: '?');
      expect(find.text('Keyboard shortcuts'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets("the Overview's Office card: each number opens the page's details", (tester) async {
      await show(
          tester,
          const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: OfficeOverviewCard(name: 'Office', description: 'The office', icon: Icons.business_center_outlined, color: BrandColors.blue),
            ),
          ),
          const Size(1440, 1000));
      expect(tester.takeException(), isNull, reason: 'the card');
      for (final (number, title, shows) in [
        ('In the bank', 'In the bank', ['Bank of Bhutan']),
        ('Staff', 'Working here', ['Kinley Wangmo']),
      ]) {
        await tester.tap(find.widgetWithText(ServiceStat, number));
        await tester.pumpAndSettle();
        expect(find.byType(DetailsDialog), findsOneWidget, reason: number);
        for (final text in [title, ...shows]) {
          expect(find.descendant(of: find.byType(DetailsDialog), matching: find.textContaining(text)), findsWidgets, reason: '$number: $text');
        }
        expect(tester.takeException(), isNull, reason: number);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
      }
    });

    for (final (name, size) in [('computer', const Size(1440, 1000)), ('phone', const Size(390, 2000))]) {
      // A tall phone: every row is built, so its rows can be read and tapped.
      for (final dark in [false, true]) {
        final how = '$name, ${dark ? 'dark' : 'light'}';

        testWidgets('the bank book lists each account and what it holds ($how)', (tester) async {
          await show(tester, const BankScreen(venueId: _venueId), size, dark: dark);
          expect(tester.takeException(), isNull);
          expect(find.text('Bank of Bhutan'), findsOneWidget);
          expect(find.text('Bhutan National Bank'), findsOneWidget);
          expect(find.text('Nu. 17,300'), findsOneWidget); // in the bank, both open
          expect(find.textContaining('2 bank payments'), findsOneWidget);
        });

        testWidgets('a new bank account shows each bank with its logo ($how)', (tester) async {
          await show(tester, const BankScreen(venueId: _venueId), size, dark: dark);
          await tester.tap(find.text('Add bank account').first);
          await tester.pumpAndSettle();
          for (final bank in BhutanBank.values) {
            final chip = find.widgetWithText(ChoiceChip, bank.label);
            expect(chip, findsOneWidget);
            final logo = find.descendant(of: chip, matching: find.byType(Image));
            expect(logo, bank == BhutanBank.other ? findsNothing : findsOneWidget);
            if (bank == BhutanBank.other) continue;
            await tester.runAsync(() => precacheImage(tester.widget<Image>(logo).image, tester.element(logo)));
          }
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });

        testWidgets("an account's book runs its balance ($how)", (tester) async {
          await show(tester, const BankBookScreen(venueId: _venueId, accountId: 'bob'), size, dark: dark);
          expect(tester.takeException(), isNull);
          expect(find.descendant(of: find.byType(PosStat), matching: find.text('Opening')), findsOneWidget);
          expect(find.text('Ends at Nu. 15,300'), findsOneWidget); // December's band
          expect(find.text('Nu. 15,300'), findsWidgets); // the balance at the end
          expect(find.text('Membership payment · Tashi'), findsOneWidget);
        });

        testWidgets('payroll adds up the month and opens a payslip ($how)', (tester) async {
          await show(tester, const PayrollScreen(venueId: _venueId), size, dark: dark);
          expect(tester.takeException(), isNull);
          expect(find.text('Nu. 60,000'), findsOneWidget); // net pay
          expect(find.text('1 of 2'), findsOneWidget);
          await tester.tap(find.text('Tashi Dema'));
          await tester.pumpAndSettle();
          expect(find.text('Basic pay (29.5 of 31 days)'), findsOneWidget);
          expect(find.text('Net pay'), findsWidgets);
          expect(tester.takeException(), isNull);
        });

        testWidgets('the asset register and its reports ($how)', (tester) async {
          await show(tester, const AssetsScreen(venueId: _venueId), size, dark: dark);
          expect(tester.takeException(), isNull);
          expect(find.text('Treadmill'), findsOneWidget);
          await show(tester, const AssetReportsScreen(venueId: _venueId), size, dark: dark);
          expect(tester.takeException(), isNull);
          expect(find.text('Nu. 3,000'), findsWidgets); // lost this month
        });

        testWidgets('the staff list and the register ($how)', (tester) async {
          await show(tester, const StaffScreen(venueId: _venueId), size, dark: dark);
          expect(tester.takeException(), isNull);
          expect(find.text('Tashi Dema'), findsOneWidget);
          expect(find.text('Nu. 34,100'), findsWidgets); // Tashi's month
          expect(find.text('Trainer · On the app'), findsOneWidget); // from the team
          expect(find.text('Cleaner'), findsOneWidget); // added in Office
          await show(tester, const AttendanceScreen(venueId: _venueId), size, dark: dark);
          expect(tester.takeException(), isNull);
          expect(find.text('Kinley Wangmo'), findsOneWidget);
        });
      }
    }

    for (final (name, size) in [('computer', const Size(1440, 1000)), ('phone', const Size(390, 2000))]) {
      testWidgets("each card opens all that's behind it ($name)", (tester) async {
        for (final (page, cards) in <(Widget, List<String>)>[
          (const BankScreen(venueId: _venueId), ['In the bank', 'Money in', 'Money out']),
          (const BankBookScreen(venueId: _venueId, accountId: 'bob'), ['Opening', 'Money in', 'Money out', 'Balance']),
          (const AssetsScreen(venueId: _venueId), ['Items held', 'Cost', 'Attention', 'Service due']),
          (const AssetReportsScreen(venueId: _venueId), ['Serviced', 'Damaged', 'Lost', 'Written off']),
          (const StaffScreen(venueId: _venueId), ['Working here', 'Pay a month', 'Have left']),
          (const PayrollScreen(venueId: _venueId), ['Gross pay', 'Deductions', 'Net pay', 'Paid']),
        ]) {
          await show(tester, page, size);
          for (final card in cards) {
            await tester.tap(find.descendant(of: find.byType(PosStat), matching: find.text(card)));
            await tester.pumpAndSettle();
            expect(find.byType(DetailsDialog), findsOneWidget, reason: card);
            expect(tester.takeException(), isNull, reason: card);
            await tester.tap(find.byTooltip('Close'));
            await tester.pumpAndSettle();
            expect(find.byType(DetailsDialog), findsNothing, reason: card);
          }
        }
      });
    }

    testWidgets('the details of the month show each payslip, and a tap opens it', (tester) async {
      await show(tester, const PayrollScreen(venueId: _venueId), const Size(1440, 1000));
      await tester.tap(find.descendant(of: find.byType(PosStat), matching: find.text('Gross pay')));
      await tester.pumpAndSettle();
      expect(find.text('HOW IT ADDS UP'), findsOneWidget);
      await tester.tap(find.descendant(of: find.byType(DetailsDialog), matching: find.text('Tashi Dema')));
      await tester.pumpAndSettle();
      expect(find.byType(DetailsDialog), findsNothing);
      expect(find.text('Basic pay (29.5 of 31 days)'), findsOneWidget); // the payslip
    });

    testWidgets('a repair paid part now, the rest owed to who did it', (tester) async {
      final repo = _FakeRepo();
      const mill = Asset(id: 'a1', venueId: _venueId, name: 'Treadmill', category: AssetCategory.equipment);
      final scope = OfficeScope(
          access: VenueAccess(venue, VenueRole.owner), organisationId: _orgId, organisationName: 'Peak Fitness Pvt Ltd', branches: [venue]);
      await show(tester, Scaffold(body: AssetEventDialog(asset: mill, kind: AssetEventKind.repair, scope: scope)), const Size(1440, 1400), repo: repo);
      await tester.enterText(find.widgetWithText(TextFormField, 'What it cost'), '700');
      await tester.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Split payment'));
      await tester.enterText(find.byKey(const ValueKey('part-cash')), '200');
      await tester.pumpAndSettle();
      await tap(find.text('In a week'));
      await tap(find.text('Record'));
      expect(find.text('Say who is to be paid'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextFormField, 'Done by *'), 'Karma Repairs');
      await tap(find.text('Record'));
      expect(repo.assetEvent?['method'], 'split');
      expect((repo.assetEvent?['credit'] as Map)['paid'], [{'method': 'cash', 'amount': 200, 'reference': ''}]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('damage is reported by one of the staff or a member, chosen from a list', (tester) async {
      final repo = _FakeRepo();
      const mill = Asset(id: 'a1', venueId: _venueId, name: 'Treadmill', category: AssetCategory.equipment);
      final scope = OfficeScope(
          access: VenueAccess(venue, VenueRole.owner), organisationId: _orgId, organisationName: 'Peak Fitness Pvt Ltd', branches: [venue]);
      await show(tester, Scaffold(body: AssetEventDialog(asset: mill, kind: AssetEventKind.damaged, scope: scope)), const Size(1440, 1000), repo: repo);
      await tester.tap(find.byType(SearchableDropdown<String?>));
      await tester.pumpAndSettle();
      expect(find.text('Staff · Trainer'), findsOneWidget);
      expect(find.text('Member · +97517000001'), findsOneWidget);
      await tester.tap(find.text('Pema Lhamo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Record'));
      await tester.pumpAndSettle();
      expect(repo.assetEvent?['done_by'], 'Pema Lhamo');
      expect(tester.takeException(), isNull);
    });

    testWidgets('lost, with a depreciation %: the value lost is worked out, unless typed', (tester) async {
      final repo = _FakeRepo();
      final today = BhutanTime.today();
      final bells = Asset(id: 'a1', venueId: _venueId, name: 'Bells', category: AssetCategory.equipment, quantity: 10, unitCost: 1200,
          boughtOn: DateTime(today.year - 1, today.month));
      final scope = OfficeScope(
          access: VenueAccess(venue, VenueRole.owner), organisationId: _orgId, organisationName: 'Peak Fitness Pvt Ltd', branches: [venue]);
      await show(tester, Scaffold(body: AssetEventDialog(asset: bells, kind: AssetEventKind.lost, scope: scope)), const Size(1440, 1200), repo: repo);
      Future<void> type(String field, String text) async {
        await tester.enterText(find.widgetWithText(TextFormField, field), text);
        await tester.pumpAndSettle();
      }

      String value() => tester.widget<TextFormField>(find.widgetWithText(TextFormField, 'Value lost')).controller!.text;
      expect(value(), '', reason: 'no rate: as before');
      await type('Depreciation a year', '10');
      expect(value(), '10,800', reason: 'a year at 10% of 12,000');
      await type('How many *', '2');
      expect(value(), '2,160');
      await type('Value lost', '500');
      await type('Depreciation a year', '20');
      expect(value(), '500', reason: 'typed by hand, it stays');
      await type('Value lost', '');
      await type('Depreciation a year', '10');
      expect(value(), '2,160', reason: 'emptied, it is worked out again');
      await tester.tap(find.text('Record'));
      await tester.pumpAndSettle();
      expect((repo.assetEvent?['amount'], repo.assetEvent?['depreciation_rate'], repo.assetEvent?['quantity']), (2160, '10', 2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('with nobody to list, who reported it is typed', (tester) async {
      final repo = _FakeRepo();
      const mill = Asset(id: 'a1', venueId: _venueId, name: 'Treadmill', category: AssetCategory.equipment);
      final scope = OfficeScope(
          access: VenueAccess(venue, VenueRole.owner), organisationId: _orgId, organisationName: 'Peak Fitness Pvt Ltd', branches: [venue]);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          officeRepositoryProvider.overrideWithValue(repo),
          officePeopleProvider.overrideWith((ref, q) async => const []),
        ],
        child: MaterialApp(theme: AppTheme.light, home: Scaffold(body: AssetEventDialog(asset: mill, kind: AssetEventKind.lost, scope: scope))),
      ));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Reported by'), 'Karma');
      await tester.tap(find.text('Record'));
      await tester.pumpAndSettle();
      expect(repo.assetEvent?['done_by'], 'Karma');
    });

    testWidgets('marking the register saves only what changed', (tester) async {
      final repo = _FakeRepo();
      await show(tester, const AttendanceScreen(venueId: _venueId), const Size(1440, 1000), repo: repo);
      await tester.tap(find.text('Mark the other 1 present'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save 1 mark'));
      await tester.pumpAndSettle();
      expect(repo.marked, {'emp-2': AttendanceStatus.present});
    });

    testWidgets('payslips and staff by tab, and found', (tester) async {
      await show(tester, const PayrollScreen(venueId: _venueId), const Size(1440, 1000));
      expect(find.byType(PosCategoryTab), findsNWidgets(3));
      await tester.tap(find.widgetWithText(PosCategoryTab, 'Paid'));
      await tester.pumpAndSettle();
      expect(find.text('Tashi Dema').evaluate().length + find.text('Kinley Wangmo').evaluate().length, 1, reason: 'one of the two is paid');
      await tester.tap(find.widgetWithText(PosCategoryTab, 'All'));
      await tester.enterText(find.byType(TextField), 'tashi');
      await tester.pumpAndSettle();
      expect(find.text('Tashi Dema'), findsOneWidget);
      expect(find.text('Kinley Wangmo'), findsNothing);

      await show(tester, const StaffScreen(venueId: _venueId), const Size(1440, 1000));
      await tester.enterText(find.byType(TextField), 'cleaner');
      await tester.pumpAndSettle();
      expect(find.text('Tashi Dema'), findsNothing);
      expect(find.text('Cleaner'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '');
      await tester.tap(find.widgetWithText(PosCategoryTab, 'Have left'));
      await tester.pumpAndSettle();
      expect(find.text('Tashi Dema'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a month without payslips is worked out from the register; drafts are paid together', (tester) async {
      final repo = _FakeRepo();
      await show(tester, const PayrollScreen(venueId: _venueId), const Size(1440, 1000), repo: repo, payslips: const []);
      await tester.tap(find.textContaining(RegExp(r'^Work out \w+ \d{4}$')));
      await tester.pumpAndSettle();
      expect(repo.preparedMonth, isNotNull);

      await show(tester, const PayrollScreen(venueId: _venueId), const Size(1440, 1000), repo: repo);
      await tester.tap(find.text('Pay 1 payslip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pay Nu. 30,000'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Salary paid'), findsOneWidget);
      expect(find.textContaining('Nu. 30,000 to '), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Salary paid'), findsNothing, reason: 'it goes by itself');
      expect(repo.paid, ['1']);
      expect(repo.paidWith, PaymentMethod.bank);
    });

    testWidgets('someone from the team leaves it on the App access page, not in Office', (tester) async {
      await show(tester, const StaffScreen(venueId: _venueId), const Size(1440, 1000));
      await tester.tap(find.text('Tashi Dema'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Their sign-in and role are on Team & settings'), findsOneWidget);
      expect(find.text('Remove'), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kinley Wangmo'));
      await tester.pumpAndSettle();
      expect(find.text('Remove'), findsOneWidget);
    });

    testWidgets("the desk can't open the office", (tester) async {
      await show(tester, const PayrollScreen(venueId: _venueId), const Size(1440, 1000), role: VenueRole.staff, rights: const {'sales.counter'});
      expect(find.text("You don't keep this organisation's office"), findsOneWidget);
      await show(tester, const PayrollScreen(venueId: _venueId), const Size(1440, 1000),
          role: VenueRole.manager, rights: const {OfficePermission.attendance});
      expect(find.text("Your role here doesn't include this"), findsOneWidget);
    });
  });
}

Map<String, dynamic> _json(BankAccount a) => {
      'id': a.id,
      'bank': a.bank.value,
      'account_name': a.accountName,
      'account_number': a.accountNumber,
      'opening_balance': a.openingBalance,
      'opening_on': isoDay(a.openingOn),
      'receives_mbob': a.receivesTransfers,
      'receives_transfers': a.receivesTransfers,
      'is_active': a.isActive,
    };
