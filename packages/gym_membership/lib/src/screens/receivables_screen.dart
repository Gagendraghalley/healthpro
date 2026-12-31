import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/gym_repository.dart' show counterModuleKey;
import '../data/money.dart' show gymExpensesProvider;
import '../data/receipts.dart' show receiptNumber;
import '../data/receivables.dart';
import '../gym_permissions.dart';
import '../gym_routes.dart';
import '../widgets/gym_widgets.dart';

part 'receivables_details.dart';

/// Which credits: all of them, those not paid yet, those past their day, or
/// those paid.
enum CreditShow {
  all(Icons.groups_rounded),
  owing(Icons.account_balance_wallet_rounded),
  overdue(Icons.event_busy_rounded),
  settled(Icons.price_check_rounded);

  const CreditShow(this.icon);
  final IconData icon;

  bool has(CreditEntry e, DateTime today) => switch (this) {
        all => true,
        owing => e.isOwed,
        overdue => e.isOverdueOn(today),
        settled => !e.isOwed,
      };

  String title(CreditSide side) => switch (this) {
        all => side.partyMany,
        owing => 'Outstanding',
        overdue => 'Overdue',
        settled => side == CreditSide.payable ? 'Paid off' : 'Paid back',
      };
}

enum _Period {
  today('Today'),
  week('7D'),
  month('Month'),
  year('Year'),
  all('All');

  const _Period(this.label);
  final String label;
}

/// Receivables: every client who took something on credit, what they have
/// paid back, owe and by when; a tap opens that client's own report. The
/// period is by the day it was sold; all of it to start with. Payables is the
/// same page of what the organisation owes ([side]).
class ReceivablesScreen extends ConsumerStatefulWidget {
  final String venueId;
  final CreditSide side;

  const ReceivablesScreen({super.key, required this.venueId, this.side = CreditSide.receivable});

  @override
  ConsumerState<ReceivablesScreen> createState() => _ReceivablesScreenState();
}

class _ReceivablesScreenState extends ConsumerState<ReceivablesScreen> {
  CreditSide get _side => widget.side;
  bool get _payable => _side == CreditSide.payable;
  AutoDisposeFutureProvider<List<CreditEntry>> get _provider => _creditProvider(_side, widget.venueId);
  CreditShow _show = CreditShow.all;

  /// Every credit on its own line, rather than by client.
  bool _every = false;

  /// One bank account's only, when they show separately (creditsByAccount's id).
  String? _account;

  /// The period picked; null once dates were chosen by hand.
  _Period? _period = _Period.all;
  DateTimeRange? _range;
  String _search = '';

  void _pick(_Period p) {
    final today = BhutanTime.today();
    setState(() {
      _period = p;
      _range = switch (p) {
        _Period.today => DateTimeRange(start: today, end: today),
        _Period.week => DateTimeRange(start: DateTime(today.year, today.month, today.day - 6), end: today),
        _Period.month => DateTimeRange(start: DateTime(today.year, today.month), end: today),
        _Period.year => DateTimeRange(start: DateTime(today.year), end: today),
        _Period.all => null,
      };
    });
  }

  Future<void> _pickDates() async {
    final today = BhutanTime.today();
    final picked = await showDateRangePicker(
        context: context, firstDate: DateTime(today.year - 10), lastDate: today, initialDateRange: _range);
    if (picked == null) return;
    setState(() {
      _period = null;
      _range = DateTimeRange(start: BhutanTime.dateOnly(picked.start), end: BhutanTime.dateOnly(picked.end));
    });
  }

  String get _rangeText => _rangeLabel(_range);

  @override
  Widget build(BuildContext context) {
    final today = BhutanTime.today();
    return GymStaffPage(
      venueId: widget.venueId,
      title: _side.title,
      permission: VenuePermission.income,
      builder: (context, access) => AppPage(
        title: _side.title,
        body: AsyncValueView<List<CreditEntry>>(
          value: ref.watch(_provider),
          onRetry: () => ref.invalidate(_provider),
          data: (all) {
            final settings = _settingsOf(ref, widget.venueId);
            final separate = settings.byAccount;
            final allAccounts = creditsByAccount(all.where((e) => _inRange(e, _range)));
            // The account picked, unless these dates have none of it.
            final account = separate && allAccounts.any((a) => a.id == _account) ? _account : null;
            final inPeriod = [
              for (final e in all) if (_inRange(e, _range) && (account == null || (e.accountId ?? '') == account)) e
            ];
            // Each account on its own, or all of it as one.
            final groups = separate ? creditsByAccount(inPeriod) : [(id: '', label: '', entries: inPeriod)];
            final clients = clientCredits(inPeriod);
            bool matches(ClientCredit c, CreditShow show) => switch (show) {
                  CreditShow.all => true,
                  CreditShow.owing => c.owed > 0,
                  CreditShow.overdue => c.overdueOn(today) > 0,
                  CreditShow.settled => c.owed == 0,
                };
            int count(CreditShow show) =>
                _every ? inPeriod.where((e) => show.has(e, today)).length : {for (final g in groups) for (final c in clientCredits(g.entries)) if (matches(c, show)) c.key}.length;
            final q = _search.toLowerCase();
            final digits = _search.replaceAll(RegExp(r'\D'), '');
            List<ClientCredit> shownOf(AccountCredits g) => [
                  for (final c in clientCredits(g.entries))
                    if (matches(c, _show) &&
                        (q.isEmpty || c.name.toLowerCase().contains(q) || (digits.isNotEmpty && (c.phone ?? '').contains(digits))))
                      c
                ];
            List<CreditEntry> linesOf(AccountCredits g) => [
                  for (final e in g.entries)
                    if (_show.has(e, today) &&
                        (q.isEmpty ||
                            [e.name, e.title, e.note ?? '', e.branch].any((t) => t.toLowerCase().contains(q)) ||
                            (digits.isNotEmpty && ((e.phone ?? '').contains(digits) || '${e.receiptNo ?? ''}' == int.tryParse(digits)?.toString()))))
                      e
                ];
            final filled = [for (final g in groups) if (_every ? linesOf(g).isNotEmpty : shownOf(g).isNotEmpty) g];
            final owed = clients.fold(0, (n, c) => n + c.owed);
            final overdue = clients.fold(0, (n, c) => n + c.overdueOn(today));
            final paid = clients.fold(0, (n, c) => n + c.paid);
            Widget kpi(IconData icon, Color color, int value, String label, String note, CreditShow show, {bool money = true}) => ConsoleKpi(
                  icon: icon,
                  color: color,
                  value: money ? formatNu(value) : '$value',
                  count: value,
                  format: money ? (v) => formatNu(v.round()) : null,
                  label: label,
                  note: note,
                  onTap: () => showCreditDetails(context,
                      venueId: widget.venueId, side: _side, show: show, range: _range, account: account, action: ('Show on the page', () => setState(() => _show = show))),
                );
            return RefreshIndicator(
              onRefresh: () async => ref
                ..invalidate(_provider)
                ..invalidate(creditReportSettingsProvider),
              child: ListView(
                padding: pagePadding(context, bottom: 40),
                children: [
                  PageActions(
                    text: _payable
                        ? 'What the organisation bought on credit, has paid and still owes. Open a supplier for their report and vouchers. '
                            'Add one in Expenses with Credit or Split payment.'
                        : 'What each client took on credit, has paid and still owes. Open a client for their own report and vouchers.',
                    children: [
                      if (settings.canEdit && access.venue.organisationId != null)
                        OutlinedButton.icon(
                          onPressed: () async {
                            final saved = await showCreditReportSettings(context, organisationId: access.venue.organisationId!, settings: settings);
                            if (saved) {
                              ref
                                ..invalidate(gymReceivablesProvider)
                                ..invalidate(gymPayablesProvider);
                            }
                          },
                          style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                          icon: const Icon(Icons.account_balance_outlined, size: 20),
                          label: const Text('Bank accounts'),
                        ),
                      ExportButton(
                        fileName: '${access.venue.name} ${_side.title.toLowerCase()} $_rangeText',
                        load: () async => _every
                            ? creditsSheet([for (final g in groups) ...linesOf(g)], today, side: _side)
                            : separate
                                ? accountsSheet([for (final g in groups) (g.label, shownOf(g))], today, side: _side)
                                : receivablesSheet(shownOf(groups.first), today, side: _side),
                      ),
                    ],
                  ),
                  if (separate && allAccounts.length > 1)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final (id, label) in [(null, 'All bank accounts'), for (final a in allAccounts) (a.id, a.label)])
                          ChoiceChip(
                              avatar: const Icon(Icons.account_balance_outlined, size: 18),
                              showCheckmark: false,
                              label: Text(label),
                              selected: account == id,
                              onSelected: (_) => setState(() => _account = id)),
                      ]),
                    ),
                  LayoutBuilder(
                    builder: (context, c) => ConsoleCells(columns: c.maxWidth >= 900 ? 4 : 2, children: [
                      kpi(Icons.account_balance_wallet_rounded, BrandColors.red, owed, 'Outstanding', _payable ? 'You still owe' : 'Still to be paid', CreditShow.owing),
                      kpi(Icons.event_busy_rounded, BrandColors.orange, overdue, 'Overdue', 'Past the date agreed', CreditShow.overdue),
                      kpi(Icons.price_check_rounded, BrandColors.green, paid, _payable ? 'Paid off' : 'Paid back', 'Of what was on credit', CreditShow.settled),
                      kpi(Icons.groups_rounded, BrandColors.blue, clients.length, _payable ? 'Suppliers' : 'Clients', 'Bought on credit', CreditShow.all, money: false),
                    ]),
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final (show, label) in [
                        (CreditShow.all, _every ? 'All credits' : 'All ${_side.parties}'), (CreditShow.owing, 'Owing'), (CreditShow.overdue, 'Overdue'), (CreditShow.settled, 'Settled'),
                      ])
                        ChoiceChip(
                            label: Text('$label (${count(show)})'), selected: _show == show, onSelected: (_) => setState(() => _show = show)),
                      SizedBox(
                        width: 280,
                        child: TextField(
                          decoration: InputDecoration(
                              isDense: true, prefixIcon: const Icon(Icons.search_rounded), hintText: _every ? 'Name, item, note or number' : _payable ? 'Name' : 'Name or mobile'),
                          onChanged: (v) => setState(() => _search = v.trim()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final p in _Period.values)
                        ChoiceChip(label: Text(p.label), selected: _period == p, onSelected: (_) => _pick(p)),
                      OutlinedButton.icon(
                          onPressed: _pickDates, icon: const Icon(Icons.date_range_rounded, size: 18), label: Text(_rangeText)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    ChoiceChip(
                        avatar: const Icon(Icons.groups_outlined, size: 18),
                        showCheckmark: false,
                        label: Text('By ${_side.party.toLowerCase()}'),
                        selected: !_every,
                        onSelected: (_) => setState(() => _every = false)),
                    ChoiceChip(
                        avatar: const Icon(Icons.list_alt_rounded, size: 18),
                        showCheckmark: false,
                        label: const Text('Every credit'),
                        selected: _every,
                        onSelected: (_) => setState(() => _every = true)),
                  ]),
                  const SizedBox(height: 14),
                  if (filled.isEmpty)
                    EmptyState(
                      icon: Icons.account_balance_wallet_outlined,
                      title: all.isEmpty ? (_payable ? 'Nothing bought on credit yet' : 'Nothing sold on credit yet') : _every ? 'No credits here' : 'No ${_side.parties} here',
                      message: all.isEmpty
                          ? (_payable
                              ? 'Choose Credit or Split payment when adding an expense, or buying or repairing an asset.'
                              : 'Choose Credit or Split payment when selling a package or at the counter.')
                          : 'Try other dates, another filter or another name.',
                    )
                  else
                    for (final g in filled) ...[
                      if (separate) _accountHeading(g, today),
                      if (_every) _everyCredit(linesOf(g), today) else _byClient(shownOf(g), today, separate ? g.id : null),
                      if (separate) const SizedBox(height: 22),
                    ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// A bank account's name over its own list, with what is owed and overdue in it.
  Widget _accountHeading(AccountCredits g, DateTime today) {
    final brand = context.brand;
    final owed = g.entries.fold(0, (n, e) => n + e.owed);
    final overdue = g.entries.where((e) => e.isOverdueOn(today)).fold(0, (n, e) => n + e.amount);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
      child: Wrap(spacing: 14, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.account_balance_rounded, size: 20, color: brand.accentText),
          const SizedBox(width: 8),
          Flexible(child: Text(g.label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: brand.ink))),
        ]),
        Text('${formatNu(owed)} outstanding', style: TextStyle(fontWeight: FontWeight.w700, color: brand.body)),
        if (overdue > 0) Text('${formatNu(overdue)} overdue', style: TextStyle(fontWeight: FontWeight.w700, color: brand.readable(brand.danger))),
      ]),
    );
  }

  /// Every client on their own line; a tap opens their report ([account]: of that bank account only).
  Widget _byClient(List<ClientCredit> shown, DateTime today, String? account) {
    final brand = context.brand;
    return DataGrid<ClientCredit>(
      rows: shown,
      noun: _side.parties,
      rowLabel: (c) => '${_side.report} of ${c.name}',
      onRowTap: (c) => showClientReport(context,
          venueId: widget.venueId, clientKey: c.key, range: _range, side: _side, account: account),
      columns: [
        GridColumn(
          key: 'client',
          label: _side.party,
          flex: 4,
          sortBy: (c) => c.name.toLowerCase(),
          cell: (context, c) => Row(children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: brand.accent.withValues(alpha: 0.12),
              child: Text(c.name.characters.first.toUpperCase(),
                  style: TextStyle(fontWeight: FontWeight.w800, color: brand.accentText)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (DataGrid.shows(context, 'due'))
                    Text(
                        [
                          detailCount(c.entries.length, 'credit'),
                          if (c.owing > 0 && c.owing < c.entries.length) '${c.owing} not paid',
                        ].join(', '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: brand.muted))
                  else if (c.nextDue != null)
                    Text(creditDueText(c.nextDue),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: c.overdueOn(today) > 0 ? brand.danger : brand.muted)),
                ],
              ),
            ),
          ]),
        ),
        if (!_payable)
          GridColumn(
          key: 'phone',
          label: 'Mobile',
          flex: 3,
          showFrom: 820,
          sortBy: (c) => c.phone ?? '',
          cell: (context, c) => Text(c.phone == null ? '—' : formatPhone(c.phone!), maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        GridColumn(
          key: 'credit',
          label: 'On credit',
          flex: 2,
          showFrom: 1080,
          alignEnd: true,
          sortBy: (c) => c.total,
          cell: (context, c) => Text(formatNu(c.total), maxLines: 1),
        ),
        GridColumn(
          key: 'paid',
          label: _payable ? 'Paid off' : 'Paid back',
          flex: 3,
          showFrom: 680,
          sortBy: (c) => c.paidShare,
          cell: (context, c) => Row(children: [
            const SizedBox(width: 12),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                    value: c.paidShare, minHeight: 6, color: brand.success, backgroundColor: brand.success.withValues(alpha: 0.14)),
              ),
            ),
            const SizedBox(width: 8),
            Text(c.paid == 0 ? 'None' : '${formatNu(c.paid)} · ${(c.paidShare * 100).floor()}%', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: brand.body)),
            const SizedBox(width: 12),
          ]),
        ),
        GridColumn(
          key: 'due',
          label: 'Next due',
          flex: 2,
          showFrom: 560,
          sortBy: (c) => c.nextDue ?? DateTime(9999),
          cell: (context, c) => Text(c.nextDue == null ? '—' : formatDate(c.nextDue!),
              maxLines: 1, style: TextStyle(color: c.overdueOn(today) > 0 ? brand.danger : null)),
        ),
        GridColumn(
          key: 'overdue',
          label: 'Overdue',
          flex: 2,
          showFrom: 960,
          alignEnd: true,
          sortBy: (c) => c.overdueOn(today),
          cell: (context, c) => Text(formatNu(c.overdueOn(today)),
              maxLines: 1, style: TextStyle(color: c.overdueOn(today) > 0 ? brand.danger : brand.muted)),
        ),
        GridColumn(
          key: 'owed',
          label: 'Outstanding',
          width: 128,
          alignEnd: true,
          sortBy: (c) => c.owed,
          cell: (context, c) => Text(formatNu(c.owed), maxLines: 1, style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
      ],
    );
  }

  /// Every credit on its own line; a tap opens all of it.
  Widget _everyCredit(List<CreditEntry> lines, DateTime today) {
    final branches = lines.map((e) => e.venueId).toSet().length > 1;
    return DataGrid<CreditEntry>(
      rows: lines,
      noun: 'credits',
      rowLabel: (e) => '${e.title}, ${e.name}, ${formatNu(e.amount)}',
      onRowTap: (e) => showCreditEntry(context, venueId: widget.venueId, paymentId: e.paymentId, side: _side, report: true),
      columns: [
        GridColumn(
          key: 'client',
          label: _side.party,
          flex: 4,
          sortBy: (e) => e.name.toLowerCase(),
          cell: (context, e) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(
                  [
                    e.title,
                    if (!DataGrid.shows(context, 'status')) e.statusOn(today),
                    if (DataGrid.shows(context, 'status') && (e.note ?? '').isNotEmpty) e.note!,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: context.brand.muted)),
            ],
          ),
        ),
        GridColumn(key: 'date', label: _payable ? 'Bought' : 'Sold', flex: 2, showFrom: 900, sortBy: (e) => e.soldAt, cell: (context, e) => Text(formatDate(e.soldOn), maxLines: 1)),
        GridColumn(
            key: 'number',
            label: '${_side.paper} No.',
            width: 112,
            showFrom: 1080,
            sortBy: (e) => e.receiptNo ?? 0,
            cell: (context, e) => Text(e.receiptNo == null ? '—' : receiptNumber(e.receiptNo!), maxLines: 1)),
        if (branches)
          GridColumn(
              key: 'branch',
              label: 'Branch',
              flex: 2,
              showFrom: 1240,
              sortBy: (e) => e.branch,
              cell: (context, e) => Text(e.branch, maxLines: 1, overflow: TextOverflow.ellipsis)),
        GridColumn(
            key: 'status',
            label: 'Status',
            flex: 4,
            showFrom: 640,
            sortBy: (e) => e.isOwed ? e.dueOn ?? DateTime(9998) : DateTime(9999),
            cell: (context, e) => Text(e.statusOn(today),
                maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.brand.readable(_statusColor(context, e, today))))),
        GridColumn(key: 'total', label: 'Total', flex: 2, showFrom: 900, alignEnd: true, sortBy: (e) => e.total, cell: (context, e) => Text(formatNu(e.total), maxLines: 1)),
        GridColumn(
            key: 'paidThen',
            label: 'Paid then',
            flex: 2,
            showFrom: 1080,
            alignEnd: true,
            sortBy: (e) => e.paidThen,
            cell: (context, e) => Text(e.paidThen == 0 ? '—' : formatNu(e.paidThen), maxLines: 1)),
        GridColumn(key: 'amount', label: 'On credit', flex: 2, showFrom: 760, alignEnd: true, sortBy: (e) => e.amount, cell: (context, e) => Text(formatNu(e.amount), maxLines: 1)),
        GridColumn(
            key: 'owed',
            label: 'Outstanding',
            width: 128,
            alignEnd: true,
            sortBy: (e) => e.owed,
            cell: (context, e) => Text(formatNu(e.owed), maxLines: 1, style: const TextStyle(fontWeight: FontWeight.w800))),
      ],
    );
  }
}

/// Where one side's credit comes from.
AutoDisposeFutureProvider<List<CreditEntry>> _creditProvider(CreditSide side, String venueId) =>
    side == CreditSide.payable ? gymPayablesProvider(venueId) : gymReceivablesProvider(venueId);

/// Opens one client's receivable report, or a supplier's payable report, ([clientKey]: a member's id, or a
/// walk-in's key), of what was sold in [range] (all of it without one), in
/// one bank account ([account]) or all of them.
Future<void> showClientReport(BuildContext context,
        {required String venueId, required String clientKey, DateTimeRange? range, CreditSide side = CreditSide.receivable, String? account}) =>
    showAppDialog<void>(
        context: context, builder: (_) => _ClientReport(venueId: venueId, clientKey: clientKey, range: range, side: side, account: account));

/// Each thing they took on credit, what is paid and what is owed; to print,
/// export or send on WhatsApp, and to mark one paid. Each opens all of its
/// details, and prints its voucher there.
class _ClientReport extends ConsumerWidget {
  final String venueId;
  final String clientKey;
  final DateTimeRange? range;
  final CreditSide side;
  final String? account;

  const _ClientReport({required this.venueId, required this.clientKey, required this.side, this.range, this.account});

  bool get _payable => side == CreditSide.payable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = BhutanTime.today();
    final data = ref.watch(_creditProvider(side, venueId));
    final place = ref.watch(venueAccessProvider(venueId)).valueOrNull?.venue.name ?? 'Health Pro';
    final entries = [
      for (final e in data.valueOrNull ?? const <CreditEntry>[])
        if (e.clientKey == clientKey && _inRange(e, range) && (account == null || (e.accountId ?? '') == account)) e
    ];
    // One account's report says which, wherever it goes.
    final accounts = creditsByAccount(entries);
    final period = [_rangeLabel(range), if (account != null && accounts.isNotEmpty) accounts.first.label].join(' · ');
    final separate = account == null && accounts.length > 1 && _settingsOf(ref, venueId).byAccount;
    final close = FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close'));
    if (entries.isEmpty) {
      return DetailsDialog(
        icon: Icons.account_balance_wallet_rounded,
        color: BrandColors.orange,
        title: side.report,
        subtitle: period,
        actions: [close],
        children: [
          if (data.isLoading)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else
            DetailEmpty(data.hasError ? friendlyError(data.error!) : 'Nothing on credit.'),
        ],
      );
    }
    final client = ClientCredit(clientKey, entries);
    final branches = entries.map((e) => e.venueId).toSet().length > 1;
    Widget row(CreditEntry e) => _CreditRow(venueId: venueId, entry: e, side: side, branch: branches);
    final owing = [for (final e in entries) if (e.isOwed) e];
    final paid = [for (final e in entries) if (!e.isOwed) e];
    if (PagePrinter.available) PrintLogo.load();
    return DetailsDialog(
      icon: Icons.account_balance_wallet_rounded,
      color: BrandColors.orange,
      title: client.name,
      subtitle: [side.report, if (client.phone != null) formatPhone(client.phone!), period].join(' · '),
      actions: [
        ExportButton(
            fileName: '${side.report} ${client.name}', label: 'Excel', load: () async => clientReportSheet(client, today, side: side)),
        if (PagePrinter.available)
          TextButton.icon(
            onPressed: () {
              try {
                PagePrinter.printHtml(clientReportHtml(place, client, today, period, side: side));
              } catch (e) {
                showFeedback(context, friendlyError(e), problem: true);
              }
            },
            icon: const Icon(Icons.print_outlined, size: 18),
            label: const Text('Print'),
          ),
        if (!_payable && client.phone != null && client.owed > 0)
          TextButton.icon(
            onPressed: () => openWhatsApp(context, client.phone!, message: clientReportMessage(place, client, today)),
            icon: const Icon(Icons.chat_outlined, size: 18),
            label: const Text('WhatsApp'),
          ),
        close,
      ],
      children: [
        DetailFacts([
          (formatNu(client.owed), 'Outstanding'),
          (formatNu(client.overdueOn(today)), 'Overdue'),
          (formatNu(client.paid), '${_payable ? 'Paid off' : 'Paid back'}, of ${formatNu(client.total)}'),
        ]),
        const DetailHeading('How it adds up'),
        DetailBox([
          DetailLine('Bought in all', formatNu(client.bought), note: detailCount(entries.length, 'time')),
          if (client.paidThen > 0) DetailLine('Paid at the time', '– ${formatNu(client.paidThen)}'),
          DetailLine('Put on credit', formatNu(client.total), bold: true),
          DetailLine(_payable ? 'Paid off since' : 'Paid back since', '– ${formatNu(client.paid)}'),
          const Divider(height: 14),
          DetailLine('Outstanding', formatNu(client.owed), bold: true, total: true),
          if (client.nextDue != null) DetailLine('Next to be paid by', formatDate(client.nextDue!)),
        ]),
        if (separate) ...[
          const DetailHeading('Outstanding by bank account'),
          DetailBox([
            for (final a in accounts)
              DetailLine(a.label, formatNu(a.entries.fold(0, (n, e) => n + e.owed)), note: detailCount(a.entries.length, 'credit')),
          ]),
        ],
        if (owing.isNotEmpty) ...[
          DetailHeading('Still owed', trailing: formatNu(client.owed)),
          DetailRows([for (final e in owing) row(e)]),
        ],
        if (paid.isNotEmpty) ...[
          DetailHeading('Paid', trailing: formatNu(client.paid)),
          DetailRows([for (final e in paid) row(e)]),
        ],
      ],
    );
  }
}
