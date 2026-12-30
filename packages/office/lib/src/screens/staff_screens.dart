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

class _Staff extends ConsumerStatefulWidget {
  final OfficeScope scope;
  final bool add;

  const _Staff({required this.scope, required this.add});

  @override
  ConsumerState<_Staff> createState() => _StaffState();
}

class _StaffState extends ConsumerState<_Staff> {
  bool _current = true;

  String get _org => widget.scope.organisationId;
  bool get _payroll => widget.scope.can(OfficePermission.payroll);

  @override
  void initState() {
    super.initState();
    if (widget.add) WidgetsBinding.instance.addPostFrameCallback((_) => _edit());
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
          final brand = context.brand;
          final today = BhutanTime.today();
          final current = all.where((e) => e.current(today)).toList();
          final rows = _current ? current : all.where((e) => !e.current(today)).toList();
          final monthly = pay == null ? null : current.fold(0, (s, e) => s + (pay[e.id]?.monthly ?? 0));
          // Each card is the summary; a tap shows all that's behind it.
          void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);
          return RefreshIndicator(
            onRefresh: () async => _refreshStaff(ref, _org),
            child: ListView(
              padding: pagePadding(context, top: 16, bottom: 40),
              children: [
                PageActions(
                  text: 'Everyone who works for ${scope.organisationName}. Your team (Team & settings → Staff) is here by itself; '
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
                    FilledButton.icon(
                      onPressed: _edit,
                      style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                      icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                      label: const Text('Add employee'),
                    ),
                  ],
                ),
                if (all.isEmpty)
                  EmptyState(
                    icon: Icons.badge_outlined,
                    art: Art3D.idCard,
                    title: 'No one on the staff list yet',
                    message: 'Your team (Team & settings → Staff) shows here by itself. Add anyone else who works here without '
                        'the app (cleaners, guards) to mark their attendance and pay them through payroll.',
                    actionLabel: 'Add employee',
                    onAction: _edit,
                  )
                else ...[
                  KpiCells(children: [
                    ConsoleKpi(
                        icon: Icons.badge_outlined,
                        color: brand.accent,
                        value: '${current.length}',
                        label: 'Working here',
                        note: scope.manyBranches ? 'At ${scope.branches.length} branches' : scope.organisationName,
                        onTap: () => details(_WorkingDetails(all: all, today: today, scope: scope, onOpen: _edit))),
                    if (monthly != null)
                      ConsoleKpi(
                          icon: Icons.payments_outlined,
                          color: brand.success,
                          value: formatNu(monthly),
                          label: 'Pay a month',
                          note: 'Basic and allowances, before deductions',
                          onTap: () => details(_MonthlyPayDetails(all: all, pay: pay!, today: today, scope: scope, onOpen: _edit))),
                    ConsoleKpi(
                        icon: Icons.logout_rounded,
                        color: brand.muted,
                        value: '${all.length - current.length}',
                        label: 'Have left',
                        note: 'Kept for their payslips',
                        onTap: () => details(_LeftDetails(all: all, today: today, scope: scope, onOpen: _edit))),
                  ]),
                  const SizedBox(height: 20),
                  ViewTabs<bool>(
                    selected: _current,
                    onChanged: (v) => setState(() => _current = v),
                    tabs: [
                      ViewTab(value: true, label: 'Working here', icon: Icons.badge_outlined, count: current.length),
                      ViewTab(value: false, label: 'Have left', icon: Icons.logout_rounded, count: all.length - current.length),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (rows.isEmpty)
                    EmptyNote(icon: Icons.badge_outlined, message: _current ? 'No one is working here now.' : 'No one has left.')
                  else
                    DataGrid<Employee>(
                      noun: 'people',
                      pageSizes: const [25, 50, 100],
                      rows: rows,
                      onRowTap: _edit,
                      rowLabel: (e) => e.fullName,
                      columns: [
                        GridColumn(
                          key: 'name',
                          label: 'Name',
                          flex: 4,
                          sortBy: (e) => e.fullName.toLowerCase(),
                          cell: (_, e) => Row(children: [
                            PersonAvatar(name: e.fullName, radius: 17),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(e.fullName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                                Text(
                                    [
                                      e.position ?? 'Staff',
                                      if (scope.manyBranches) scope.branchName(e.venueId),
                                      if (e.onTeam) 'On the app',
                                    ].join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 12, color: brand.muted)),
                              ]),
                            ),
                          ]),
                        ),
                        GridColumn(
                            key: 'phone',
                            label: 'Phone',
                            flex: 2,
                            showFrom: 620,
                            cell: (_, e) => Text(e.phone == null ? '' : formatPhone(e.phone!))),
                        GridColumn(
                            key: 'joined',
                            label: _current ? 'Joined' : 'Left',
                            flex: 2,
                            showFrom: 480,
                            sortBy: (e) => (_current ? e.joinedOn : e.leftOn) ?? e.joinedOn,
                            cell: (_, e) => Text(formatShortDate(_current ? e.joinedOn : (e.leftOn ?? e.joinedOn)))),
                        if (pay != null)
                          GridColumn(
                            key: 'pay',
                            label: 'A month',
                            flex: 2,
                            alignEnd: true,
                            sortBy: (e) => pay[e.id]?.monthly ?? 0,
                            cell: (_, e) => Text(pay[e.id] == null ? 'Not set' : formatNu(pay[e.id]!.monthly),
                                style: TextStyle(color: pay[e.id] == null ? brand.muted : null)),
                          ),
                        GridColumn.actions(cell: (_, e) => GridOpenButton(onPressed: () => _edit(e))),
                      ],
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
      // Someone on the team leaves it on the Staff page, not here.
      footerStart: _editing && !(_old!.onTeam && _old.leftOn == null)
          ? TextButton.icon(
              onPressed: _saving ? null : _delete,
              style: TextButton.styleFrom(foregroundColor: brand.danger),
              icon: const Icon(Icons.delete_outline_rounded, size: 19),
              label: const Text('Remove'),
            )
          : null,
      content: Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_old?.onTeam ?? false) ...[
            const FormHint('Their sign-in and role are on Team & settings → Staff. Taken off there, the day they left is set '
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
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_editing ? 'Save' : 'Add')),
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
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: false, label: Text('Day'), icon: Icon(Icons.today_outlined, size: 18)),
                    ButtonSegment(value: true, label: Text('Month'), icon: Icon(Icons.calendar_view_month_outlined, size: 18)),
                  ],
                  selected: {_grid},
                  onSelectionChanged: (s) => setState(() => _grid = s.first),
                ),
              ],
            ),
            if (employees.isEmpty)
              const EmptyState(
                icon: Icons.badge_outlined,
                title: 'No one on the staff list yet',
                message: 'Your team (Team & settings → Staff) shows here by itself. Add anyone without the app under '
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
            SectionCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                for (var i = 0; i < working.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _RegisterRow(
                    employee: working[i],
                    branch: widget.scope.manyBranches ? widget.scope.branchName(working[i].venueId) : null,
                    mark: markOf(working[i].id),
                    changed: _changes.containsKey(working[i].id),
                    onChanged: (s) => setState(() {
                      if (s == saved[working[i].id]) {
                        _changes.remove(working[i].id);
                      } else {
                        _changes[working[i].id] = s;
                      }
                    }),
                  ),
                ],
              ]),
            ),
          const SizedBox(height: 14),
          Wrap(alignment: WrapAlignment.end, spacing: 10, runSpacing: 8, children: [
            if (unmarked > 0)
              OutlinedButton.icon(
                onPressed: _saving
                    ? null
                    : () => setState(() {
                          for (final e in working) {
                            if (markOf(e.id) == null) _changes[e.id] = AttendanceStatus.present;
                          }
                        }),
                icon: const Icon(Icons.done_all_rounded, size: 18),
                label: Text('Mark the other $unmarked present'),
              ),
            if (_changes.isNotEmpty)
              TextButton(onPressed: _saving ? null : () => setState(_changes.clear), child: const Text('Undo changes')),
            FilledButton.icon(
              onPressed: _saving || _changes.isEmpty ? null : _save,
              icon: const Icon(Icons.save_outlined, size: 18),
              label: Text(_changes.isEmpty ? 'Saved' : 'Save ${_changes.length} ${_changes.length == 1 ? 'mark' : 'marks'}'),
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
            SectionCard(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    head('Name', width: nameWidth),
                    for (final d in days) head('${d.day}', color: d.weekday == DateTime.sunday ? brand.danger : null),
                    for (final s in AttendanceStatus.values) head(s.letter, width: 34, color: brand.readable(attendanceColor(context, s))),
                  ]),
                  const SizedBox(height: 4),
                  for (final e in working)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(children: [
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
    final who = Row(children: [
      PersonAvatar(name: employee.fullName, radius: 17),
      const SizedBox(width: 10),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(employee.fullName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
          Text([employee.position ?? 'Staff', if (branch != null) branch!, if (changed) 'not saved'].join(' · '),
              maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: changed ? brand.readable(brand.warning) : brand.muted)),
        ]),
      ),
    ]);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth >= 720) return Row(children: [Expanded(child: who), const SizedBox(width: 12), marks]);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [who, const SizedBox(height: 8), marks]);
      }),
    );
  }
}
