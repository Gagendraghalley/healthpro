part of 'receivables_screen.dart';

/// At most this many rows in a card's dialog; the page has the rest.
const _listed = maxListRows;

bool _inRange(CreditEntry e, DateTimeRange? range) =>
    range == null || (!e.soldOn.isBefore(range.start) && !e.soldOn.isAfter(range.end));

String _rangeLabel(DateTimeRange? range) => range == null
    ? 'All dates'
    : range.start == range.end
        ? formatDate(range.start)
        : '${formatDate(range.start)} – ${formatDate(range.end)}';

Color _statusColor(BuildContext context, CreditEntry e, DateTime today) {
  final brand = context.brand;
  return !e.isOwed ? brand.success : (e.isOverdueOn(today) ? brand.danger : brand.warning);
}

IconData _kindIcon(String kind) => switch (kind) {
      'package' => Icons.card_membership_outlined,
      'sale' => Icons.point_of_sale_rounded,
      'asset' => Icons.fitness_center_rounded,
      'repair' => Icons.build_outlined,
      _ => Icons.receipt_long_outlined,
    };

/// Marks [e] paid, then has everything that shows it read afresh.
Future<void> _settle(BuildContext context, WidgetRef ref, CreditEntry e, CreditSide side) async {
  final paid = await showSettleCreditDialog(context,
      paymentId: e.paymentId, amount: e.amount, who: e.name, dueOn: e.dueOn, counter: e.moduleKey == counterModuleKey, payable: side == CreditSide.payable);
  if (!paid) return;
  ref
    ..invalidate(gymReceivablesProvider)
    ..invalidate(gymPayablesProvider)
    ..invalidate(gymExpensesProvider)
    ..invalidate(venuePaymentsProvider);
}

/// Whether they can mark [e] paid at its branch.
bool _canSettle(WidgetRef ref, CreditEntry e, CreditSide side) {
  final a = ref.watch(venueAccessProvider(e.venueId)).valueOrNull;
  if (a == null || !e.isOwed) return false;
  if (side == CreditSide.payable) return a.can(VenuePermission.income);
  return e.moduleKey == counterModuleKey ? a.can('sales.counter') || a.can('sales.manage') : a.can(GymPermission.payments);
}

/// Whether the organisation of [venueId] has its accounts shown each on its
/// own, and its accounts; together until that is known.
CreditReportSettings _settingsOf(WidgetRef ref, String venueId) {
  final org = ref.watch(venueAccessProvider(venueId)).valueOrNull?.venue.organisationId;
  return (org == null ? null : ref.watch(creditReportSettingsProvider(org)).valueOrNull) ?? const CreditReportSettings();
}

/// One credit in a dialog's list, which opens all of it; [who] leads with
/// whose it is.
class _CreditRow extends ConsumerWidget {
  final String venueId;
  final CreditEntry entry;
  final CreditSide side;
  final bool who;
  final bool branch;

  const _CreditRow({required this.venueId, required this.entry, required this.side, this.who = false, this.branch = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = entry;
    final today = BhutanTime.today();
    return DetailRow(
      title: who ? e.name : e.title,
      subtitle: [
        if (who) e.title,
        formatDate(e.soldOn),
        if (e.receiptNo != null) '${side.paper} ${receiptNumber(e.receiptNo!)}',
        if (branch) e.branch,
        if (e.total > e.amount) 'of ${formatNu(e.total)}',
        if ((e.note ?? '').isNotEmpty) e.note!,
      ].join(' · '),
      value: formatNu(e.amount),
      valueNote: e.statusOn(today),
      valueColor: context.brand.readable(_statusColor(context, e, today)),
      // A phone has no room for it: the credit's own dialog has it too.
      trailing: MediaQuery.sizeOf(context).width >= 560 && _canSettle(ref, e, side)
          ? IconButton(tooltip: 'Mark as paid', icon: const Icon(Icons.price_check_rounded), onPressed: () => _settle(context, ref, e, side))
          : null,
      onTap: () => showCreditEntry(context, venueId: venueId, paymentId: e.paymentId, side: side),
    );
  }
}

/// Opens one credit ([paymentId]: its payment, or its expense) with every
/// detail of it.
Future<void> showCreditEntry(BuildContext context,
        {required String venueId, required String paymentId, CreditSide side = CreditSide.receivable, bool report = false}) =>
    showAppDialog<void>(
        context: context, builder: (_) => _CreditEntryDialog(venueId: venueId, paymentId: paymentId, side: side, report: report));

/// All of one credit: who, what it was for, how the amount comes about, by
/// when, and once paid, when, how and by whom. Read live, so marking it paid
/// shows at once. [report] offers the client's whole report too.
class _CreditEntryDialog extends ConsumerWidget {
  final String venueId;
  final String paymentId;
  final CreditSide side;
  final bool report;

  const _CreditEntryDialog({required this.venueId, required this.paymentId, required this.side, required this.report});

  /// Which bank account a payable is to be paid from.
  Future<void> _changeAccount(BuildContext context, WidgetRef ref, CreditEntry e, List<CreditAccount> accounts) async {
    final picked = await showAppDialog<(String?,)>(
      context: context,
      builder: (context) => AppDialog(
        icon: Icons.account_balance_outlined,
        title: const Text('Pay it from'),
        subtitle: '${formatNu(e.amount)} to ${e.name}',
        content: SizedBox(
          width: 420,
          child: DetailRows([
            for (final a in accounts)
              DetailRow(
                title: a.label,
                trailing: a.id == e.accountId ? Icon(Icons.check_rounded, color: context.brand.success) : null,
                onTap: () => Navigator.of(context).pop((a.id,)),
              ),
            DetailRow(title: 'The account expenses use', onTap: () => Navigator.of(context).pop((null,))),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const ShortcutLabel('Cancel', WindowKeys.close))],
      ),
    );
    if (picked == null || !context.mounted) return;
    final ok = await runAction(context, () => ref.read(paymentRepositoryProvider).setExpenseAccount(e.paymentId, picked.$1), success: 'Saved');
    if (ok) {
      ref
        ..invalidate(gymPayablesProvider)
        ..invalidate(gymExpensesProvider);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    final today = BhutanTime.today();
    final payable = side == CreditSide.payable;
    final accounts = _settingsOf(ref, venueId).accounts;
    final data = ref.watch(_creditProvider(side, venueId));
    final e = data.valueOrNull?.where((e) => e.paymentId == paymentId).firstOrNull;
    final close = FilledButton(onPressed: () => Navigator.of(context).pop(), child: const ShortcutLabel('Close', WindowKeys.close));
    if (e == null) {
      return DetailsDialog(
        icon: Icons.account_balance_wallet_rounded,
        color: BrandColors.orange,
        title: side.report,
        subtitle: 'One credit',
        actions: [close],
        children: [
          if (data.isLoading)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else
            DetailEmpty(data.hasError ? friendlyError(data.error!) : 'This isn\'t on credit any more.'),
        ],
      );
    }
    if (PagePrinter.available) PrintLogo.load();
    final late = e.daysLateOn(today);
    final color = brand.readable(_statusColor(context, e, today));
    final paidAt = e.paidAt == null ? null : BhutanTime.toBhutan(e.paidAt!);
    return DetailsDialog(
      icon: _kindIcon(e.kind),
      color: BrandColors.orange,
      title: e.name,
      subtitle: [
        payable ? 'Payable' : 'Receivable',
        if (e.receiptNo != null) '${side.paper} ${receiptNumber(e.receiptNo!)}',
        e.branch,
      ].join(' · '),
      actions: [
        if (report)
          ButtonShortcut(
            'R',
            label: side.report,
            child: TextButton(
              onPressed: () => showClientReport(context, venueId: venueId, clientKey: e.clientKey, side: side),
              child: ShortcutLabel(side.report, 'R'),
            ),
          ),
        if (PagePrinter.available)
          ButtonShortcut(
            'P',
            label: 'Print voucher',
            child: TextButton.icon(
              onPressed: () => printReceipt(context, ref, creditVoucher(e.branch, e, side)),
              icon: const Icon(Icons.print_outlined, size: 18),
              label: ShortcutLabel('Print voucher', 'P'),
            ),
          ),
        if (payable && accounts.length > 1 && _canSettle(ref, e, side))
          ButtonShortcut(
            'A',
            label: 'Change account',
            child: TextButton.icon(
              onPressed: () => _changeAccount(context, ref, e, accounts),
              icon: const Icon(Icons.account_balance_outlined, size: 18),
              label: ShortcutLabel('Change account', 'A'),
            ),
          ),
        if (_canSettle(ref, e, side))
          ButtonShortcut(
            'Y',
            label: 'Mark as paid',
            child: TextButton.icon(
              onPressed: () => _settle(context, ref, e, side),
              icon: const Icon(Icons.price_check_rounded, size: 18),
              label: ShortcutLabel('Mark as paid', 'Y'),
            ),
          ),
        close,
      ],
      children: [
        DetailFacts([
          (formatNu(e.amount), 'On credit'),
          (formatNu(e.owed), 'Outstanding'),
          if (paidAt != null)
            (formatShortDate(paidAt), 'Paid on')
          else if (e.dueOn == null)
            ('–', 'No date agreed')
          else
            (formatShortDate(e.dueOn!), late > 0 ? '${detailCount(late, 'day')} late' : 'To be paid by'),
        ]),
        DetailHeading(payable ? 'Who is owed' : 'Who owes'),
        DetailBox([
          DetailLine(side.party, e.name, bold: true),
          if (e.memberCode != null) DetailLine('Member code', e.memberCode!),
          if (!payable) DetailLine('Mobile', e.phone == null ? 'Not given' : formatPhone(e.phone!)),
        ]),
        const DetailHeading('What it was for'),
        DetailBox([
          DetailLine(e.kindLabel, e.what, bold: true),
          if (e.asset != null) DetailLine('Asset', e.asset!),
          if (e.packageDays != null) DetailLine('Package days', e.packageDays!),
          DetailLine(payable ? 'Bought on' : 'Sold on', payable ? formatDate(e.soldOn) : _dayAndTime(e.soldAt)),
          DetailLine('Branch', e.branch),
          DetailLine('${side.paper} No.', e.receiptNo == null ? '–' : receiptNumber(e.receiptNo!)),
          if (e.recordedBy != null) DetailLine('Recorded by', e.recordedBy!),
          if ((e.note ?? '').isNotEmpty) DetailLine('Note', e.note!),
        ]),
        const DetailHeading('How it adds up'),
        DetailBox([
          for (final i in e.items)
            DetailLine(i.name, formatNu(i.amount), note: i.quantity == 1 ? null : '${i.quantity} × ${formatNu(i.unitPrice)}', indent: true),
          if (e.discount > 0) ...[
            DetailLine('Full price', formatNu(e.fullPrice!)),
            DetailLine('Discount', '– ${formatNu(e.discount)}', note: e.discountNote),
          ],
          DetailLine('Total', formatNu(e.wholeTotal), bold: true),
          if (e.parts.isEmpty && e.paidThen > 0) DetailLine('Paid at the time', '– ${formatNu(e.paidThen)}'),
          for (final p in e.parts)
            DetailLine('Paid at the time, ${p.method.label}', '– ${formatNu(p.amount)}',
                note: [
                  if (p.reference != null) p.reference!,
                  if (p.receiptNo != null) '${side.paper} ${receiptNumber(p.receiptNo!)}',
                ].join(' · ').ifEmptyNull),
          DetailLine('Put on credit', formatNu(e.creditTotal), bold: true),
          for (final p in e.since)
            DetailLine('Paid ${formatShortDate(BhutanTime.toBhutan(p.paidAt))}, ${p.method.label}', '– ${formatNu(p.amount)}',
                note: [
                  if (p.reference != null) p.reference!,
                  if (p.receiptNo != null) '${side.paper} ${receiptNumber(p.receiptNo!)}',
                ].join(' · ').ifEmptyNull),
          if (!e.isOwed && !e.isPart) DetailLine(e.since.isEmpty ? 'Paid since' : 'Paid last', '– ${formatNu(e.amount)}'),
          const Divider(height: 14),
          // A part has its own line; what is left of the credit has another.
          if (e.isPart)
            DetailLine('This payment', formatNu(e.amount), bold: true, total: true, color: color)
          else
            DetailLine('Outstanding', formatNu(e.owed), bold: true, total: true, color: color),
        ]),
        DetailHeading(e.isOwed ? 'When it is to be paid' : 'How it was paid'),
        DetailBox([
          DetailLine('Status', e.statusOn(today), bold: true, color: color),
          DetailLine('To be paid by', e.dueOn == null ? 'No date agreed' : formatDate(e.dueOn!)),
          if (e.account != null && e.bankAccount == null) DetailLine('Bank account', e.account!),
          if (paidAt != null) ...[
            DetailLine('Paid on', _dayAndTime(e.paidAt!)),
            DetailLine('Paid with', (e.paidMethod ?? PaymentMethod.other).label),
            if (e.paidReference != null) DetailLine('Reference', e.paidReference!),
            if (e.bankAccount != null) DetailLine(payable ? 'Paid from' : 'Paid into', e.bankAccount!),
            if (e.paidBy != null) DetailLine('Marked paid by', e.paidBy!),
          ],
        ]),
      ],
    );
  }
}

/// '12 Dec 2026, 3:05 PM', in Bhutan.
String _dayAndTime(DateTime at) => '${formatDate(BhutanTime.toBhutan(at))}, ${formatTime(at)}';

extension on String {
  String? get ifEmptyNull => isEmpty ? null : this;
}

/// Opens what is behind one figure of Receivables or Payables ([show]), of
/// what was sold in [range]; [action], in the footer, goes on from there.
Future<void> showCreditDetails(BuildContext context,
        {required String venueId, required CreditSide side, required CreditShow show, DateTimeRange? range, String? account, (String, VoidCallback)? action}) =>
    showAppDialog<void>(
        context: context, builder: (_) => _CreditDetails(venueId: venueId, side: side, show: show, range: range, account: account, action: action));

/// A figure's details: the sums, how late it is or how it was paid, who, and
/// each credit in it.
class _CreditDetails extends ConsumerWidget {
  final String venueId;
  final CreditSide side;
  final CreditShow show;
  final DateTimeRange? range;
  /// One bank account's only (creditsByAccount's id).
  final String? account;
  final (String, VoidCallback)? action;

  const _CreditDetails({required this.venueId, required this.side, required this.show, this.range, this.account, this.action});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    final today = BhutanTime.today();
    final payable = side == CreditSide.payable;
    final data = ref.watch(_creditProvider(side, venueId));
    final entries = [
      for (final e in data.valueOrNull ?? const <CreditEntry>[])
        if (_inRange(e, range) && show.has(e, today) && (account == null || (e.accountId ?? '') == account)) e
    ];
    // The soonest due first; paid ones the latest paid first.
    if (show == CreditShow.settled) {
      entries.sort((a, b) => b.paidAt!.compareTo(a.paidAt!));
    } else {
      entries.sort((a, b) => a.isOwed != b.isOwed ? (a.isOwed ? -1 : 1) : (a.dueOn ?? DateTime(9999)).compareTo(b.dueOn ?? DateTime(9999)));
    }
    final total = entries.fold(0, (n, e) => n + e.amount);
    final clients = clientCredits(entries);
    final color = switch (show) {
      CreditShow.owing => BrandColors.red,
      CreditShow.overdue => BrandColors.orange,
      CreditShow.settled => BrandColors.green,
      CreditShow.all => BrandColors.blue,
    };
    final tone = themeTone(context, color);
    final byAge = detailTotals(entries.where((e) => e.isOwed), (e) => CreditAge.of(e, today), (e) => e.amount)
      ..sort((a, b) => a.$1.index.compareTo(b.$1.index));
    final owed = entries.fold(0, (n, e) => n + e.owed);
    final oldest = entries.fold(0, (n, e) => e.daysLateOn(today) > n ? e.daysLateOn(today) : n);
    final branches = entries.map((e) => e.venueId).toSet().length > 1;
    Widget share(IconData icon, String label, int count, int amount, int of) => DetailShare(
        icon: icon, label: label, note: detailCount(count, 'credit'), value: formatNu(amount), share: DetailShare.of(amount, of), color: tone);
    return DetailsDialog(
      icon: show.icon,
      color: color,
      title: show.title(side),
      subtitle: '${side.title} · ${_rangeLabel(range)}',
      actions: [
        if (action != null)
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              action!.$2();
            },
            child: Text(action!.$1),
          ),
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: const ShortcutLabel('Close', WindowKeys.close)),
      ],
      children: [
        if (data.isLoading && !data.hasValue)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else if (data.hasError && !data.hasValue)
          DetailEmpty(friendlyError(data.error!))
        else ...[
          DetailFacts([
            (formatNu(total), show == CreditShow.all ? 'On credit in all' : show.title(side)),
            ('${clients.length}', clients.length == 1 ? side.party : side.partyMany),
            if (show == CreditShow.settled || show == CreditShow.all)
              (formatNu(owed), 'Still outstanding')
            else
              (oldest == 0 ? '–' : detailCount(oldest, 'day'), 'Longest overdue'),
          ]),
          if (entries.isEmpty)
            DetailEmpty(switch (show) {
              CreditShow.owing => payable ? 'The organisation owes nothing.' : 'Nobody owes anything.',
              CreditShow.overdue => 'Nothing is past its date.',
              CreditShow.settled => 'Nothing on credit has been paid yet.',
              CreditShow.all => 'Nothing on credit.',
            })
          else ...[
            if (byAge.isNotEmpty) ...[
              const DetailHeading('How late it is'),
              for (final (age, amount, count) in byAge)
                share(age == CreditAge.notDue || age == CreditAge.noDate ? Icons.schedule_rounded : Icons.event_busy_rounded, age.label, count, amount, owed),
            ],
            if (show == CreditShow.settled) ...[
              const DetailHeading('How it was paid'),
              for (final (method, amount, count) in detailTotals(entries, (e) => e.paidMethod ?? PaymentMethod.other, (e) => e.amount))
                share(Icons.payments_outlined, method.label, count, amount, total),
            ],
            if (account == null && _settingsOf(ref, venueId).byAccount) ...[
              const DetailHeading('By bank account'),
              for (final a in creditsByAccount(entries))
                share(Icons.account_balance_outlined, a.label, a.entries.length, a.entries.fold(0, (n, e) => n + e.amount), total),
            ],
            const DetailHeading('What it was for'),
            for (final (what, amount, count) in detailTotals(entries, (e) => (e.kind, payable && e.kind == 'expense' ? e.what : e.kindLabel), (e) => e.amount))
              share(_kindIcon(what.$1), what.$2, count, amount, total),
            DetailHeading('By ${side.party.toLowerCase()}', trailing: 'Tap one for the report'),
            DetailRows([
              for (final c in clients.take(_listed))
                DetailRow(
                  title: c.name,
                  subtitle: [
                    if (c.phone != null) formatPhone(c.phone!),
                    detailCount(c.entries.length, 'credit'),
                    if (c.nextDue != null) creditDueText(c.nextDue),
                  ].join(' · '),
                  value: formatNu(show == CreditShow.settled || c.owed == 0 ? c.total : c.owed),
                  valueNote: c.owed == 0 ? 'Paid' : (c.overdueOn(today) > 0 ? '${formatNu(c.overdueOn(today))} overdue' : 'Outstanding'),
                  valueColor: c.overdueOn(today) > 0 ? brand.readable(brand.danger) : null,
                  onTap: () => showClientReport(context, venueId: venueId, clientKey: c.key, range: range, side: side, account: account),
                ),
            ]),
            if (clients.length > _listed) DetailEmpty('And ${clients.length - _listed} more on the page.'),
            DetailHeading('Every credit', trailing: 'Tap one for its details'),
            DetailRows([
              for (final e in entries.take(_listed)) _CreditRow(venueId: venueId, entry: e, side: side, who: true, branch: branches),
            ]),
            if (entries.length > _listed) DetailEmpty('And ${entries.length - _listed} more on the page, under Every credit.'),
          ],
        ],
      ],
    );
  }
}

/// On the Dashboard, for those who see income: what is to be received and
/// what is to be paid, each opening its details. Nothing while neither is on
/// credit (or it can't be read).
class CreditCard extends ConsumerWidget {
  final String venueId;

  const CreditCard({super.key, required this.venueId});

  /// Whether there is anything to show.
  static bool shows(WidgetRef ref, String venueId) =>
      (ref.watch(gymReceivablesProvider(venueId)).valueOrNull ?? const []).any((e) => e.isOwed) ||
      (ref.watch(gymPayablesProvider(venueId)).valueOrNull ?? const []).any((e) => e.isOwed);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    final today = BhutanTime.today();
    Widget row(CreditSide side) {
      final payable = side == CreditSide.payable;
      final owing = [for (final e in ref.watch(_creditProvider(side, venueId)).valueOrNull ?? const <CreditEntry>[]) if (e.isOwed) e];
      final owed = owing.fold(0, (n, e) => n + e.amount);
      final overdue = owing.where((e) => e.isOverdueOn(today)).fold(0, (n, e) => n + e.amount);
      final clients = clientCredits(owing).length;
      return DetailRow(
        title: payable ? 'To pay' : 'To receive',
        subtitle: owing.isEmpty ? 'Nothing owed' : detailCount(clients, side.party.toLowerCase(), side.parties),
        value: formatNu(owed),
        valueNote: overdue > 0 ? '${formatNu(overdue)} overdue' : null,
        valueColor: overdue > 0 ? brand.readable(brand.danger) : null,
        onTap: () => showCreditDetails(context, venueId: venueId, side: side, show: CreditShow.owing, action: (
          'Open ${side.title}',
          () => context.push(payable ? GymRoutes.payablesFor(venueId) : GymRoutes.receivablesFor(venueId)),
        )),
      );
    }

    return PosSection(
      title: 'To receive and to pay',
      child: DetailRows([row(CreditSide.receivable), row(CreditSide.payable)]),
    );
  }
}
