import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/office_models.dart';
import '../data/office_repository.dart';
import '../office_permissions.dart';
import '../shell/office_navigation.dart';
import '../widgets/office_widgets.dart';

part 'staff_details.dart';

const _allowanceNames = ['House rent', 'Transport', 'Phone', 'Overtime'];
const _deductionNames = ['TDS', 'Health contribution', 'GIS', 'Salary advance', 'Loan'];

/// Each mark's colour in the register.
Color attendanceColor(BuildContext context, AttendanceStatus s) {
  final brand = context.brand;
  return switch (s) {
    AttendanceStatus.present => brand.success,
    AttendanceStatus.absent => brand.danger,
    AttendanceStatus.halfDay => brand.warning,
    AttendanceStatus.leave => brand.accent,
    AttendanceStatus.off => brand.muted,
  };
}

void _refreshStaff(WidgetRef ref, String orgId) {
  ref.invalidate(employeesProvider(orgId));
  ref.invalidate(employeePayProvider(orgId));
}

/// Everyone who works for the organisation, with an app account or not:
/// their branch, position, contact and (for payroll) their pay.
class StaffScreen extends StatelessWidget {
  final String venueId;
  final bool add;

  const StaffScreen({super.key, required this.venueId, this.add = false});

  @override
  Widget build(BuildContext context) => OfficePage(
        venueId: venueId,
        title: 'Staff list',
        permissions: const [OfficePermission.attendance, OfficePermission.payroll],
        builder: (context, scope) => _Staff(scope: scope, add: add),
      );
}

/// The widths of the columns at a computer.
const _phoneWidth = 170.0;
const _dayWidth = 110.0;
const _payWidth = 130.0;

class _Staff extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final bool add;

  const _Staff({required this.scope, required this.add});

  @override
  ConsumerState<_Staff> createState() => _StaffState();
}

class _StaffState extends ConsumerState<_Staff> {
  bool _current = true;
  final _search = TextEditingController();

  String get _org => widget.scope.organisationId;
  bool get _payroll => widget.scope.can(OfficePermission.payroll);

  @override
  void initState() {
    super.initState();
    if (widget.add) WidgetsBinding.instance.addPostFrameCallback((_) => _edit());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _edit([Employee? employee]) async {
    if (!mounted) return;
    final pays = _payroll ? ref.read(employeePayProvider(_org)).valueOrNull : null;
    final pay = employee == null ? null : pays?[employee.id];
    final saved = await showAppDialog<bool>(
        context: context, builder: (_) => EmployeeDialog(scope: widget.scope, employee: employee, pay: pay));
    if (saved == true) _refreshStaff(ref, _org);
  }

  @override
  Widget build(BuildContext context) {
    final scope = widget.scope;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final pay = _payroll ? (ref.watch(employeePayProvider(_org)).valueOrNull ?? const <String, EmployeePay>{}) : null;
    return AppPage(
      title: 'Staff list',
      body: AsyncValueView<List<Employee>>(
        value: ref.watch(employeesProvider(_org)),
        onRetry: () => ref.invalidate(employeesProvider(_org)),
        data: (all) {
          final today = BhutanTime.today();
          final current = all.where((e) => e.current(today)).toList();
          final q = _search.text.trim().toLowerCase();
          final digits = q.replaceAll(RegExp(r'\D'), '');
          // Branch by branch.
          final rows = [
            for (final b in {for (final e in all) e.venueId})
              for (final e in all)
                if (e.venueId == b &&
                    e.current(today) == _current &&
                    (q.isEmpty ||
                        '${e.fullName} ${e.position ?? ''} ${scope.branchName(e.venueId)}'.toLowerCase().contains(q) ||
                        (digits.length >= 3 && (e.phone ?? '').replaceAll(RegExp(r'\D'), '').contains(digits))))
                  e,
          ];
          final monthly = pay == null ? null : current.fold(0, (s, e) => s + (pay[e.id]?.monthly ?? 0));
          // Each card is the summary; a tap shows all that's behind it.
          void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);
          return RefreshIndicator(
            onRefresh: () async => _refreshStaff(ref, _org),
            child: ListView(
              padding: pagePadding(context, top: 16, bottom: 40),
              children: [
                PageActions(
                  text: 'Everyone who works for ${scope.organisationName}. Your team (Team & settings → App access) is here by itself; '
                      'add anyone without the app here.',
                  children: [
                    ExportButton(
                      compact: !wide,
                      fileName: '${scope.organisationName} staff ${isoDay(today)}',
                      load: () async => Spreadsheet(
                        sheetName: 'Staff',
                        headings: [
                          'Name', 'Position', 'Branch', 'Phone', 'CID', 'Email', 'Joined', 'Left',
                          if (pay != null) ...['Basic pay', 'Allowances', 'Deductions', 'PF %', 'Bank', 'Account'],
                        ],
                        rows: [
                          for (final e in all)
                            [
                              e.fullName, e.position, scope.branchName(e.venueId), e.phone, e.cid, e.email, e.joinedOn, e.leftOn,
                              if (pay != null) ...[
                                pay[e.id]?.basicPay,
                                sumOf(pay[e.id]?.allowances ?? const []),
                                sumOf(pay[e.id]?.deductions ?? const []),
                                pay[e.id]?.pfPercent,
                                pay[e.id]?.bank,
                                pay[e.id]?.bankAccount,
                              ],
                            ],
                        ],
                      ),
                    ),
                    if (wide)
                      ButtonShortcut(
                        'N',
                        label: 'Add employee',
                        child: FilledButton.icon(
                          onPressed: _edit,
                          style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                          icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                          label: ShortcutLabel('Add employee', 'N'),
                        ),
                      )
                    else
                      IconButton.filled(tooltip: 'Add employee', onPressed: _edit, icon: const Icon(Icons.person_add_alt_1_outlined)),
                  ],
                ),
                if (all.isEmpty)
                  EmptyState(
                    icon: Icons.badge_outlined,
                    art: Art3D.idCard,
                    title: 'No one on the staff list yet',
                    message: 'Your team (Team & settings → App access) shows here by itself. Add anyone else who works here without '
                        'the app (cleaners, guards) to mark their attendance and pay them through payroll.',
                    actionLabel: 'Add employee',
                    onAction: _edit,
                  )
                else ...[
                  LayoutBuilder(builder: (context, c) {
                    final figures = [
                    PosStat(
                        icon: Icons.badge_outlined,
                        value: '${current.length}',
                        label: 'Working here',
                        note: scope.manyBranches ? 'At ${scope.branches.length} branches' : scope.organisationName,
                        onTap: () => details(_WorkingDetails(all: all, today: today, scope: scope, onOpen: _edit))),
                    if (monthly != null)
                      PosStat(
                          icon: Icons.payments_outlined,
                          value: formatNu(monthly),
                          label: 'Pay a month',
                          note: 'Before deductions',
                          onTap: () => details(_MonthlyPayDetails(all: all, pay: pay!, today: today, scope: scope, onOpen: _edit))),
                    PosStat(
                        icon: Icons.logout_rounded,
                        value: '${all.length - current.length}',
                        label: 'Have left',
                        note: 'Kept for their payslips',
                        onTap: () => details(_LeftDetails(all: all, today: today, scope: scope, onOpen: _edit))),
                    ];
                    if (c.maxWidth >= 760 || figures.length == 2) return ConsoleCells(columns: figures.length, spacing: 12, children: figures);
                    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      figures.first,
                      const SizedBox(height: 12),
                      ConsoleCells(columns: 2, spacing: 12, children: figures.sublist(1)),
                    ]);
                  }),
                  const SizedBox(height: 20),
                  PosFinder(
                    search: _search,
                    hint: 'Name, position or phone',
                    onSearch: () => setState(() {}),
                    tabs: [
                      for (final (here, label, count) in [(true, 'Working here', current.length), (false, 'Have left', all.length - current.length)])
                        PosCategoryTab(label: label, count: count, selected: _current == here, onTap: () => setState(() => _current = here)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (rows.isEmpty && q.isNotEmpty)
                    EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'No one found',
                      message: 'No one here matches "${_search.text.trim()}".',
                      actionLabel: 'Clear the search',
                      onAction: () => setState(_search.clear),
                    )
                  else if (rows.isEmpty)
                    EmptyNote(icon: Icons.badge_outlined, message: _current ? 'No one is working here now.' : 'No one has left.')
                  else
                    PosTable<Employee>(
                      // A fresh list, from its first lines, for another tab or search.
                      key: ValueKey('$_current-$q'),
                      noun: 'employee',
                      rows: rows,
                      band: (e) => scope.branchName(e.venueId),
                      bandTotal: (list) => pay == null ? '' : '${formatNu(list.fold(0, (n, e) => n + (pay[e.id]?.monthly ?? 0)))} a month',
                      columns: [
                        PosColumn('Name', sortBy: (e) => e.fullName.toLowerCase()),
                        const PosColumn('Phone', width: _phoneWidth),
                        PosColumn(_current ? 'Joined' : 'Left', width: _dayWidth, sortBy: (e) => (_current ? e.joinedOn : e.leftOn) ?? e.joinedOn),
                        if (pay != null) PosColumn('A month', width: _payWidth, right: true, sortBy: (e) => pay[e.id]?.monthly ?? 0),
                      ],
                      row: (e, wide, full) => _EmployeeRow(
                        employee: e,
                        day: _current ? e.joinedOn : (e.leftOn ?? e.joinedOn),
                        monthly: pay == null ? null : (pay[e.id] == null ? 'Not set' : formatNu(pay[e.id]!.monthly)),
                        paySet: pay?[e.id] != null,
                        wide: wide,
                        onTap: () => _edit(e),
                      ),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Someone on the staff list: who, their phone, the [day] they joined (or
/// left), and what a full month comes to ([monthly], for payroll).
class _EmployeeRow extends StatelessWidget {
  final Employee employee;
  final DateTime day;
  final String? monthly;
  final bool paySet;
  final bool wide;
  final VoidCallback onTap;

  const _EmployeeRow({required this.employee, required this.day, this.monthly, required this.paySet, required this.wide, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final e = employee;
    final (:strong, :plain, :small) = listType(context);
    final phone = e.phone == null ? null : formatPhone(e.phone!);
    final month = monthly == null ? null : Text(monthly!, textAlign: TextAlign.right, style: paySet ? strong : plain.copyWith(color: brand.muted));
    return InkWell(
      onTap: onTap,
      hoverColor: brand.accent.withValues(alpha: brand.isLight ? 0.04 : 0.08),
      child: Padding(
        padding: wide ? PosTable.rowPadding : const EdgeInsets.fromLTRB(14, 11, 10, 11),
        child: Row(children: [
          PersonAvatar(name: e.fullName, radius: 18),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(e.fullName, maxLines: wide ? 1 : 2, overflow: TextOverflow.ellipsis, style: strong),
                const SizedBox(height: 2),
                Text([e.position ?? 'Staff', if (e.onTeam) 'On the app'].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
                if (!wide) Text([if (phone != null) phone, formatShortDate(day)].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
              ]),
            ),
          ),
          if (wide) ...[
            SizedBox(width: _phoneWidth, child: Text(phone ?? '–', style: plain)),
            SizedBox(width: _dayWidth, child: Text(formatShortDate(day), style: plain)),
            if (month != null) SizedBox(width: _payWidth, child: month),
          ] else if (month != null)
            month,
          listArrow(context, wide: wide),
        ]),
      ),
    );
  }
}

/// A new employee ([employee] null) or changes to one: their branch,
/// details, the days they joined and left, and (for payroll) their pay.
/// True once saved or removed.
class EmployeeDialog extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final Employee? employee;
  final EmployeePay? pay;

  const EmployeeDialog({super.key, required this.scope, this.employee, this.pay});

  @override
  ConsumerState<EmployeeDialog> createState() => _EmployeeDialogState();
}

class _EmployeeDialogState extends ConsumerState<EmployeeDialog> {
  final _form = GlobalKey<FormState>();
  late final Employee? _old = widget.employee;
  late String _branch = _old?.venueId ?? widget.scope.venueId;
  late final _name = TextEditingController(text: _old?.fullName ?? '');
  late final _position = TextEditingController(text: _old?.position ?? '');
  late final _phone = TextEditingController(text: _old?.phone ?? '');
  late final _cid = TextEditingController(text: _old?.cid ?? '');
  late final _email = TextEditingController(text: _old?.email ?? '');
  late final _note = TextEditingController(text: _old?.note ?? '');
  late DateTime? _joined = _old?.joinedOn ?? BhutanTime.today();
  late DateTime? _left = _old?.leftOn;
  late final _basic = TextEditingController(text: widget.pay == null || widget.pay!.basicPay == 0 ? '' : '${widget.pay!.basicPay}');
  late final _pf = TextEditingController(text: widget.pay == null || widget.pay!.pfPercent == 0 ? '' : _pfText(widget.pay!.pfPercent));
  late final _bank = TextEditingController(text: widget.pay?.bank ?? '');
  late final _account = TextEditingController(text: widget.pay?.bankAccount ?? '');
  late List<PayLine> _allowances = widget.pay?.allowances ?? const [];
  late List<PayLine> _deductions = widget.pay?.deductions ?? const [];
  bool _saving = false;

  bool get _editing => _old != null;
  bool get _payroll => widget.scope.can(OfficePermission.payroll);

  static String _pfText(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

  @override
  void dispose() {
    for (final c in [_name, _position, _phone, _cid, _email, _note, _basic, _pf, _bank, _account]) {
      c.dispose();
    }
    super.dispose();
  }

  EmployeePay get _pay => EmployeePay(
        employeeId: _old?.id ?? '',
        basicPay: amountOf(_basic),
        pfPercent: double.tryParse(_pf.text.trim()) ?? 0,
        allowances: _allowances,
        deductions: _deductions,
        bank: _bank.text,
        bankAccount: _account.text,
      );

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => ref.read(officeRepositoryProvider).saveEmployee(
            widget.scope.venueId,
            Employee.details(
              branchId: _branch,
              fullName: _name.text,
              position: _position.text,
              phone: _phone.text,
              cid: _cid.text,
              email: _email.text,
              joinedOn: _joined!,
              leftOn: _left,
              note: _note.text,
              pay: _payroll ? _pay : null,
            ),
            employeeId: _old?.id,
          ),
      success: _editing ? 'Saved' : 'Added to the staff list',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final sure = await confirmAction(
      context,
      title: 'Remove ${_old!.fullName}?',
      message: 'Their attendance goes too. Someone already paid through payroll stays: set the day they left instead.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!sure || !mounted) return;
    final ok = await runAction(context, () => ref.read(officeRepositoryProvider).deleteEmployee(_old.id), success: 'Removed');
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final today = BhutanTime.today();
    final branches = widget.scope.branches;
    final pay = _pay;
    return AppDialog(
      scrollable: true,
      leading: PersonAvatar(name: _name.text.trim().isEmpty ? '?' : _name.text, radius: 22),
      title: Text(_editing ? _old!.fullName : 'New employee'),
      subtitle: _old?.onTeam ?? false ? 'From your team: on the app.' : 'Someone who works here without the app.',
      width: 620,
      busy: _saving,
      // Someone on the team leaves it on the App access page, not here.
      footerStart: _editing && !(_old!.onTeam && _old.leftOn == null)
          ? RemoveButton(onPressed: _saving ? null : _delete)
          : null,
      content: Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_old?.onTeam ?? false) ...[
            const FormHint('Their sign-in and role are on Team & settings → App access. Taken off there, the day they left is set '
                'here by itself. Add their position, CID and pay here.'),
            const SizedBox(height: 12),
          ],
          TextFormField(
            controller: _name,
            autofocus: !_editing,
            maxLength: 100,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Full name *'),
            validator: (v) => (v ?? '').trim().length < 2 ? 'Give their full name' : null,
          ),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: TextFormField(
                  controller: _position, maxLength: 60, decoration: const InputDecoration(labelText: 'Position', hintText: 'Trainer, cleaner...')),
            ),
            if (branches.length > 1) ...[
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _branch,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Branch'),
                  items: [for (final b in branches) DropdownMenuItem(value: b.id, child: Text(b.name, overflow: TextOverflow.ellipsis))],
                  onChanged: (v) => setState(() => _branch = v ?? _branch),
                ),
              ),
            ],
          ]),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: TextFormField(
                controller: _phone,
                maxLength: 20,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Phone'),
                validator: (v) => Validators.phone(v),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _cid,
                maxLength: 11,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'CID number'),
                validator: (v) => (v ?? '').trim().isEmpty || RegExp(r'^[0-9]{11}$').hasMatch(v!.trim()) ? null : 'A CID number has 11 digits',
              ),
            ),
          ]),
          TextFormField(
            controller: _email,
            maxLength: 120,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Email'),
            validator: (v) => (v ?? '').trim().isEmpty ? null : Validators.email(v),
          ),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: OfficeDateField(
                label: 'Joined',
                value: _joined,
                required: true,
                firstDate: DateTime(1990),
                lastDate: DateTime(today.year + 1, 12, 31),
                onChanged: (d) => setState(() => _joined = d),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OfficeDateField(
                label: 'Left',
                value: _left,
                clearable: true,
                firstDate: _joined ?? DateTime(1990),
                lastDate: DateTime(today.year + 1, 12, 31),
                onChanged: (d) => setState(() => _left = d),
              ),
            ),
          ]),
          if (_payroll) ...[
            const SizedBox(height: 18),
            Text('Pay', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: ink.heading)),
            const SizedBox(height: 8),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                flex: 3,
                child: AmountField(controller: _basic, label: 'Basic pay a month', required: false, onChanged: (_) => setState(() {})),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: TextFormField(
                  controller: _pf,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'Provident fund', suffixText: '%', helperText: 'Of the basic'),
                  validator: (v) {
                    if ((v ?? '').trim().isEmpty) return null;
                    final n = double.tryParse(v!.trim());
                    return n == null || n < 0 || n > 50 ? '0 to 50' : null;
                  },
                ),
              ),
            ]),
            const FieldLabel('Allowances every month'),
            PayLinesEditor(
              lines: _allowances,
              suggestions: _allowanceNames,
              addLabel: 'Another allowance',
              onChanged: (l) => setState(() => _allowances = l),
            ),
            const FieldLabel('Deductions every month'),
            PayLinesEditor(
              lines: _deductions,
              suggestions: _deductionNames,
              addLabel: 'Another deduction',
              onChanged: (l) => setState(() => _deductions = l),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: ink.tint, borderRadius: BorderRadius.circular(12), border: Border.all(color: brand.glassBorder)),
              child: Text(
                'A full month: ${formatNu(pay.monthly)} before deductions, ${formatBalance(pay.takeHome)} to take home. '
                'Absent days and half of each half day are taken off when the month is worked out.',
                style: TextStyle(color: brand.ink, height: 1.35),
              ),
            ),
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: TextFormField(
                    controller: _bank, maxLength: 60, decoration: const InputDecoration(labelText: 'Salary bank', hintText: 'BoB, BNB...')),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                    controller: _account,
                    maxLength: 30,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Account number')),
              ),
            ]),
          ],
          TextFormField(controller: _note, maxLength: 300, decoration: const InputDecoration(labelText: 'Note')),
        ]),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton(_editing ? 'Save' : 'Add', onPressed: _saving ? null : _save),
      ],
    );
  }
}

/// The attendance register: a day's marks for everyone working that day
/// (Present, Absent, Half day, Leave, Off), and the month as a grid. A day
/// not marked counts as worked.
class AttendanceScreen extends StatelessWidget {
  final String venueId;

  const AttendanceScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context) => OfficePage(
        venueId: venueId,
        title: 'Attendance',
        permissions: const [OfficePermission.attendance],
        builder: (context, scope) => _Attendance(scope: scope),
      );
}

class _Attendance extends ConsumerStatefulWidget {
  final OfficeScope scope;

  const _Attendance({required this.scope});

  @override
  ConsumerState<_Attendance> createState() => _AttendanceState();
}

class _AttendanceState extends ConsumerState<_Attendance> {
  bool _grid = false;
  DateTime _day = BhutanTime.today();
  late DateTime _month = monthOf(BhutanTime.today());

  /// Marks changed and not yet saved (a null clears one).
  final _changes = <String, AttendanceStatus?>{};
  bool _saving = false;

  String get _org => widget.scope.organisationId;

  void _goDay(DateTime day) {
    if (_changes.isNotEmpty) {
      showFeedback(context, 'Save or undo the changes first.', problem: true);
      return;
    }
    setState(() => _day = day);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final ok = await runAction(context, () => ref.read(officeRepositoryProvider).markAttendance(widget.scope.venueId, _day, _changes),
        success: 'Register saved');
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) return;
    _changes.clear();
    ref.invalidate(attendanceProvider);
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: 'Attendance',
      body: AsyncValueView<List<Employee>>(
        value: ref.watch(employeesProvider(_org)),
        onRetry: () => ref.invalidate(employeesProvider(_org)),
        data: (employees) => ListView(
          padding: pagePadding(context, top: 16, bottom: 40),
          children: [
            PageActions(
              text: "Who worked each day. A day you don't mark counts as worked.",
              children: [
                ConsoleRangePicker<bool>(
                  values: const [false, true],
                  value: _grid,
                  label: (grid) => grid ? 'Month' : 'Day',
                  onChanged: (grid) => setState(() => _grid = grid),
                ),
              ],
            ),
            if (employees.isEmpty)
              const EmptyState(
                icon: Icons.badge_outlined,
                title: 'No one on the staff list yet',
                message: 'Your team (Team & settings → App access) shows here by itself. Add anyone without the app under '
                    'Staff list.',
              )
            else if (_grid)
              _monthGrid(context, employees)
            else
              _dayRegister(context, employees),
          ],
        ),
      ),
    );
  }

  Widget _dayRegister(BuildContext context, List<Employee> employees) {
    final brand = context.brand;
    final today = BhutanTime.today();
    final working = [for (final e in employees) if (e.worksOn(_day)) e];
    final query = (orgId: _org, from: _day, to: _day);
    return AsyncValueView<List<AttendanceMark>>(
      value: ref.watch(attendanceProvider(query)),
      onRetry: () => ref.invalidate(attendanceProvider(query)),
      data: (marks) {
        final saved = {for (final m in marks) m.employeeId: m.status};
        AttendanceStatus? markOf(String id) => _changes.containsKey(id) ? _changes[id] : saved[id];
        final counts = {for (final s in AttendanceStatus.values) s: working.where((e) => markOf(e.id) == s).length};
        final unmarked = working.where((e) => markOf(e.id) == null).length;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            IconButton(
                tooltip: 'Day before',
                onPressed: () => _goDay(_day.subtract(const Duration(days: 1))),
                icon: const Icon(Icons.chevron_left_rounded)),
            TextButton.icon(
              onPressed: () async {
                final d = await showDatePicker(context: context, initialDate: _day, firstDate: DateTime(today.year - 2), lastDate: today);
                if (d != null) _goDay(BhutanTime.dateOnly(d));
              },
              icon: const Icon(Icons.calendar_month_outlined, size: 18),
              label: Text(_day == today ? 'Today, ${formatDate(_day)}' : formatDate(_day), style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            IconButton(
                tooltip: 'Day after',
                onPressed: _day.isBefore(today) ? () => _goDay(_day.add(const Duration(days: 1))) : null,
                icon: const Icon(Icons.chevron_right_rounded)),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in AttendanceStatus.values)
              if (counts[s]! > 0) StatusChip(label: '${s.label} ${counts[s]}', color: attendanceColor(context, s)),
            if (unmarked > 0) StatusChip(label: 'Not marked $unmarked', color: brand.muted),
          ]),
          const SizedBox(height: 12),
          if (working.isEmpty)
            EmptyNote(icon: Icons.event_busy_outlined, message: 'No one on the staff list worked here on ${formatDate(_day)}.')
          else
            PosSection(
              title: 'Register',
              note: '${working.length - unmarked} of ${working.length} marked',
              flush: true,
              // Marks on another page are kept until they are saved.
              child: PagedList(
                items: working.indexed.toList(),
                builder: (context, page) => Column(children: [
                  for (final (i, (n, e)) in page.indexed) ...[
                    if (i > 0) Divider(height: 1, thickness: 1, color: brand.glassBorder),
                    SerialRow(key: ValueKey(e.id), serial: n + 1, child: _RegisterRow(
                      employee: e,
                      branch: widget.scope.manyBranches ? widget.scope.branchName(e.venueId) : null,
                      mark: markOf(e.id),
                      changed: _changes.containsKey(e.id),
                      onChanged: (s) => setState(() {
                        if (s == saved[e.id]) {
                          _changes.remove(e.id);
                        } else {
                          _changes[e.id] = s;
                        }
                      }),
                    )),
                  ],
                ]),
              ),
            ),
          const SizedBox(height: 14),
          Wrap(alignment: WrapAlignment.end, spacing: 10, runSpacing: 8, children: [
            if (unmarked > 0)
              ButtonShortcut(
                'A',
                label: 'Mark the other $unmarked present',
                child: OutlinedButton.icon(
                  onPressed: _saving
                      ? null
                      : () => setState(() {
                            for (final e in working) {
                              if (markOf(e.id) == null) _changes[e.id] = AttendanceStatus.present;
                            }
                          }),
                  icon: const Icon(Icons.done_all_rounded, size: 18),
                  label: ShortcutLabel('Mark the other $unmarked present', 'A'),
                ),
              ),
            if (_changes.isNotEmpty)
              ButtonShortcut(
                'U',
                label: 'Undo changes',
                child: TextButton(onPressed: _saving ? null : () => setState(_changes.clear), child: ShortcutLabel('Undo changes', 'U')),
              ),
            // Nothing to save: no key to show.
            if (_changes.isEmpty)
              FilledButton.icon(onPressed: null, icon: const Icon(Icons.save_outlined, size: 18), label: const Text('Saved'))
            else
              SubmitButton(
                'Save ${_changes.length} ${_changes.length == 1 ? 'mark' : 'marks'}',
                icon: const Icon(Icons.save_outlined, size: 18),
                onPressed: _saving ? null : _save,
              ),
          ]),
        ]);
      },
    );
  }

  Widget _monthGrid(BuildContext context, List<Employee> employees) {
    final brand = context.brand;
    final today = BhutanTime.today();
    final end = monthEnd(_month);
    final last = end.isAfter(today) ? today : end;
    final days = [for (var d = 1; d <= end.day; d++) DateTime(_month.year, _month.month, d)];
    final working = [for (final e in employees) if (e.worksOn(_month) || e.worksOn(end) || (e.joinedOn.isAfter(_month) && !e.joinedOn.isAfter(end))) e];
    final query = (orgId: _org, from: _month, to: end);
    return AsyncValueView<List<AttendanceMark>>(
      value: ref.watch(attendanceProvider(query)),
      onRetry: () => ref.invalidate(attendanceProvider(query)),
      data: (marks) {
        final month = AttendanceMonth(marks);
        const cell = 30.0;
        const nameWidth = 190.0;
        const serialWidth = 66.0;
        Widget head(String text, {double width = cell, Color? color}) => SizedBox(
              width: width,
              child: Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color ?? brand.muted)),
            );
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            MonthStepper(month: _month, onChanged: (m) => setState(() => _month = m)),
            const Spacer(),
            ExportButton(
              compact: MediaQuery.sizeOf(context).width < 700,
              fileName: '${widget.scope.organisationName} attendance ${formatMonth(_month)}',
              load: () async => Spreadsheet(
                sheetName: 'Attendance',
                headings: ['Name', 'Position', for (final d in days) '${d.day}', for (final s in AttendanceStatus.values) s.label],
                rows: [
                  for (final e in working)
                    [
                      e.fullName,
                      e.position,
                      for (final d in days) e.worksOn(d) ? month.of(e.id, d)?.status.letter : '-',
                      for (final s in AttendanceStatus.values) month.countsOf(e.id)[s],
                    ],
                ],
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Wrap(spacing: 12, runSpacing: 6, children: [
            for (final s in AttendanceStatus.values)
              Text('${s.letter} ${s.label}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: brand.readable(attendanceColor(context, s)))),
            Text('· not marked (worked)', style: TextStyle(fontSize: 12, color: brand.muted)),
          ]),
          const SizedBox(height: 10),
          if (working.isEmpty)
            EmptyNote(icon: Icons.event_busy_outlined, message: 'No one on the staff list worked here in ${formatMonth(_month)}.')
          else
            PosSection(
              title: 'Register',
              note: working.length == 1 ? '1 employee' : '${working.length} employees',
              flush: true,
              child: PagedList(
                items: working.indexed.toList(),
                builder: (context, page) => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                  child: PinnedHeader(
                    header: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(children: [
                      const SizedBox(width: serialWidth, child: SerialHeading()),
                      head('Name', width: nameWidth),
                      for (final d in days) head('${d.day}', color: d.weekday == DateTime.sunday ? brand.danger : null),
                      for (final s in AttendanceStatus.values) head(s.letter, width: 34, color: brand.readable(attendanceColor(context, s))),
                    ])),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      for (final (n, e) in page)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(children: [
                            SizedBox(width: serialWidth, child: SerialBadge(serial: n + 1)),
                            SizedBox(
                              width: nameWidth,
                              child: Text(e.fullName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                            ),
                            for (final d in days) _gridCell(context, e, d, month.of(e.id, d), cell, d.isAfter(last)),
                            for (final s in AttendanceStatus.values)
                              SizedBox(
                                width: 34,
                                child: Text('${month.countsOf(e.id)[s]}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
                              ),
                          ]),
                        ),
                    ]),
                  ),
                ),
              ),
            ),
        ]);
      },
    );
  }

  Widget _gridCell(BuildContext context, Employee e, DateTime d, AttendanceMark? mark, double size, bool future) {
    final brand = context.brand;
    final works = e.worksOn(d);
    final color = mark == null ? null : attendanceColor(context, mark.status);
    return Tooltip(
      message: !works ? 'Not working here' : (mark == null ? 'Not marked' : '${mark.status.label}${mark.note == null ? '' : ': ${mark.note}'}'),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: !works || future
            ? null
            : () => setState(() {
                  _day = d;
                  _grid = false;
                }),
        child: Container(
          width: size - 4,
          height: size - 4,
          margin: const EdgeInsets.all(2),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color?.withValues(alpha: 0.16) ?? (works && !future ? brand.glassBorder.withValues(alpha: 0.25) : null),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(!works ? '–' : (mark?.status.letter ?? '·'),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color == null ? brand.muted : brand.readable(color))),
        ),
      ),
    );
  }
}

/// One person in a day's register and their mark.
class _RegisterRow extends StatelessWidget {
  final Employee employee;
  final String? branch;
  final AttendanceStatus? mark;
  final bool changed;
  final ValueChanged<AttendanceStatus?> onChanged;

  const _RegisterRow({required this.employee, required this.mark, required this.changed, required this.onChanged, this.branch});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final marks = Wrap(spacing: 6, runSpacing: 6, children: [
      for (final s in AttendanceStatus.values)
        ChoiceChip(
          label: Text(s.label),
          selected: mark == s,
          showCheckmark: false,
          selectedColor: attendanceColor(context, s).withValues(alpha: 0.2),
          labelStyle: TextStyle(fontWeight: FontWeight.w600, color: mark == s ? brand.readable(attendanceColor(context, s)) : null),
          onSelected: (on) => onChanged(on ? s : null),
        ),
    ]);
    final (:strong, plain: _, :small) = listType(context);
    final who = Row(children: [
      PersonAvatar(name: employee.fullName, radius: 18),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(employee.fullName, maxLines: 1, overflow: TextOverflow.ellipsis, style: strong),
          const SizedBox(height: 2),
          Text([employee.position ?? 'Staff', if (branch != null) branch!, if (changed) 'not saved'].join(' · '),
              maxLines: 1, overflow: TextOverflow.ellipsis, style: changed ? small.copyWith(color: brand.readable(brand.warning)) : small),
        ]),
      ),
    ]);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth >= 720) return Row(children: [Expanded(child: who), const SizedBox(width: 12), marks]);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [who, const SizedBox(height: 8), marks]);
      }),
    );
  }
}
