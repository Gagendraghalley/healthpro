part of 'payroll_screen.dart';

// What's behind each card of Payroll: the card is the month's summary, a tap
// opens the whole of it. Each payslip opens as on the page.

/// A payslip as a row; a tap opens it ([onOpen], once the details close).
Widget _slipRow(BuildContext context, Payslip p, OfficeScope scope, void Function(Payslip) onOpen,
        {List<String> more = const [], required String value, String? valueNote, Color? valueColor}) =>
    DetailRow(
      leading: PersonAvatar(name: p.fullName, radius: 17),
      title: p.fullName,
      subtitle: [p.position ?? 'Staff', if (scope.manyBranches) scope.branchName(p.venueId), ...more].join(' · '),
      value: value,
      valueNote: valueNote,
      valueColor: valueColor,
      onTap: () {
        Navigator.pop(context);
        onOpen(p);
      },
    );

/// [lines] added up by name.
List<(String, int, int)> _byName(Iterable<PayLine> lines, String fallback) =>
    detailTotals(lines, (l) => l.name.trim().isEmpty ? fallback : l.name.trim(), (l) => l.amount);

/// The month's gross pay: how it adds up (the basic for the days worked, the
/// allowances, the extras), by branch, and each person.
class _GrossDetails extends StatelessWidget {
  final List<Payslip> slips;
  final DateTime month;
  final OfficeScope scope;
  final void Function(Payslip) onOpen;

  const _GrossDetails({required this.slips, required this.month, required this.scope, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final gross = slips.fold(0, (s, p) => s + p.gross);
    final full = slips.fold(0, (s, p) => s + p.basicPay);
    final earned = slips.fold(0, (s, p) => s + p.earnedBasic);
    final allowances = _byName([for (final p in slips) ...p.allowances], 'Allowance');
    final extras = _byName([for (final p in slips) ...p.extras.where((e) => e.kind == PayLineKind.earning)], 'Extra');
    final short = slips.where((p) => p.paidDays < p.daysInMonth).length;
    final sorted = [...slips]..sort((a, b) => b.gross.compareTo(a.gross));
    return DetailsDialog(
      icon: Icons.account_balance_wallet_outlined,
      color: brand.accent,
      title: 'Gross pay',
      subtitle: formatMonth(month),
      children: [
        DetailFacts([
          (formatNu(gross), 'Gross pay'),
          ('${slips.length}', slips.length == 1 ? 'Person' : 'People'),
          (slips.isEmpty ? '–' : formatNu((gross / slips.length).round()), 'A person, on average'),
        ]),
        if (short > 0)
          DetailNote(
            icon: Icons.event_busy_outlined,
            text: '${detailCount(short, 'person was', 'people were')} paid for fewer days than the month: absent, half days, '
                'or joining or leaving.',
            color: brand.muted,
          ),
        const DetailHeading('How it adds up'),
        DetailBox([
          DetailLine('Basic pay', formatNu(earned), note: earned == full ? 'the full month' : 'of ${formatNu(full)} for a full month', bold: true),
          for (final (name, sum, count) in allowances)
            DetailLine(name, '+ ${formatNu(sum)}', note: detailCount(count, 'person', 'people'), indent: true),
          for (final (name, sum, count) in extras)
            DetailLine(name, '+ ${formatNu(sum)}', note: 'extra · ${detailCount(count, 'person', 'people')}', indent: true),
          const Divider(height: 14),
          DetailLine('Gross pay', formatNu(gross), bold: true, total: true),
        ]),
        if (scope.manyBranches) ...[
          const DetailHeading('By branch'),
          for (final (branch, sum, count) in detailTotals(slips, (p) => scope.branchName(p.venueId), (p) => p.gross))
            DetailShare(
              icon: Icons.store_mall_directory_outlined,
              label: branch,
              note: detailCount(count, 'person', 'people'),
              value: formatNu(sum),
              share: DetailShare.of(sum, gross),
              color: brand.accent,
            ),
        ],
        const DetailHeading('Each person', trailing: 'Highest first'),
        DetailRows([
          for (final p in sorted)
            _slipRow(context, p, scope, onOpen,
                more: ['${p.paidDaysText} of ${p.daysInMonth} days'], value: formatNu(p.gross), valueNote: p.status.label),
        ]),
      ],
    );
  }
}

/// The month's deductions: what they are (provident fund, TDS...), and each
/// person's, against their gross.
class _DeductionsDetails extends StatelessWidget {
  final List<Payslip> slips;
  final DateTime month;
  final OfficeScope scope;
  final void Function(Payslip) onOpen;

  const _DeductionsDetails({required this.slips, required this.month, required this.scope, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final total = slips.fold(0, (s, p) => s + p.totalDeductions);
    final gross = slips.fold(0, (s, p) => s + p.gross);
    final kinds = _byName([for (final p in slips) ...p.takenOff], 'Deduction');
    // Anything the lines don't name (worked out by the database).
    final unnamed = total - kinds.fold(0, (s, k) => s + k.$2);
    final withAny = [for (final p in slips) if (p.totalDeductions > 0) p]..sort((a, b) => b.totalDeductions.compareTo(a.totalDeductions));
    final amber = themeTone(context, BrandColors.amber);
    return DetailsDialog(
      icon: Icons.remove_circle_outline_rounded,
      color: brand.warning,
      title: 'Deductions',
      subtitle: formatMonth(month),
      children: [
        DetailFacts([
          (formatNu(total), 'Taken off'),
          (gross == 0 ? '–' : '${(total * 100 / gross).round()}%', 'Of gross pay'),
          ('${withAny.length} of ${slips.length}', 'People with deductions'),
        ]),
        if (total == 0)
          const DetailEmpty('Nothing is taken off this month.')
        else ...[
          const DetailHeading('What they are'),
          for (final (name, sum, count) in kinds)
            DetailShare(
              icon: Icons.remove_circle_outline_rounded,
              label: name,
              note: detailCount(count, 'person', 'people'),
              value: formatNu(sum),
              share: DetailShare.of(sum, total),
              color: amber,
            ),
          if (unnamed > 0)
            DetailShare(icon: Icons.more_horiz_rounded, label: 'Other', value: formatNu(unnamed), share: DetailShare.of(unnamed, total), color: amber),
          const DetailHeading('Each person', trailing: 'Most first'),
          DetailRows([
            for (final p in withAny)
              _slipRow(context, p, scope, onOpen,
                  value: formatNu(p.totalDeductions),
                  valueNote: p.gross == 0 ? null : '${(p.totalDeductions * 100 / p.gross).round()}% of ${formatNu(p.gross)}'),
          ]),
        ],
      ],
    );
  }
}

/// The month's take-home: gross less deductions, what's paid and how, and
/// each person's.
class _NetDetails extends StatelessWidget {
  final List<Payslip> slips;
  final DateTime month;
  final OfficeScope scope;
  final void Function(Payslip) onOpen;

  const _NetDetails({required this.slips, required this.month, required this.scope, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final t = payrollTotals(slips);
    final paid = [for (final p in slips) if (p.paid) p];
    final sorted = [...slips]..sort((a, b) => b.net.compareTo(a.net));
    return DetailsDialog(
      icon: Icons.payments_outlined,
      color: brand.success,
      title: 'Net pay',
      subtitle: formatMonth(month),
      children: [
        DetailFacts([
          (formatNu(t.net), 'To take home'),
          (formatNu(t.netPaid), 'Paid'),
          (formatNu(t.net - t.netPaid), 'Still to pay'),
        ]),
        const DetailHeading('How it adds up'),
        DetailBox([
          DetailLine('Gross pay', formatNu(t.gross), bold: true),
          DetailLine('Deductions', '- ${formatNu(t.deductions)}', indent: true),
          const Divider(height: 14),
          DetailLine('Net pay', formatNu(t.net), bold: true, total: true, color: brand.readable(brand.success)),
        ]),
        if (paid.isNotEmpty) ...[
          const DetailHeading('How it was paid'),
          for (final (method, sum, count) in detailTotals(paid, (p) => p.method?.label ?? 'Not recorded', (p) => p.net))
            DetailShare(
              icon: Icons.account_balance_wallet_outlined,
              label: method,
              note: detailCount(count, 'payslip'),
              value: formatNu(sum),
              share: DetailShare.of(sum, t.netPaid),
              color: brand.success,
            ),
        ],
        const DetailHeading('Each person', trailing: 'Highest first'),
        DetailRows([
          for (final p in sorted)
            _slipRow(context, p, scope, onOpen,
                value: formatNu(p.net),
                valueNote: p.paid ? 'Paid ${p.paidOn == null ? '' : formatShortDate(p.paidOn!)}'.trim() : 'To pay',
                valueColor: p.paid ? brand.readable(brand.success) : null),
        ]),
      ],
    );
  }
}

/// Who is paid and who isn't yet: the paid with when and how, the rest, and
/// the way to pay them ([onPay]).
class _PaidDetails extends StatelessWidget {
  final List<Payslip> slips;
  final DateTime month;
  final OfficeScope scope;
  final void Function(Payslip) onOpen;
  final void Function(List<Payslip>) onPay;

  const _PaidDetails({required this.slips, required this.month, required this.scope, required this.onOpen, required this.onPay});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final t = payrollTotals(slips);
    final paid = [for (final p in slips) if (p.paid) p]
      ..sort((a, b) => (b.paidOn ?? DateTime(2000)).compareTo(a.paidOn ?? DateTime(2000)));
    final unpaid = [for (final p in slips) if (!p.paid) p]..sort((a, b) => b.net.compareTo(a.net));
    final drafts = [for (final p in unpaid) if (p.net > 0) p];
    final unmarked = unpaid.fold(0, (s, p) => s + p.unmarked);
    return DetailsDialog(
      icon: t.paid == t.count ? Icons.check_circle_rounded : Icons.pending_outlined,
      color: t.paid == t.count ? brand.success : brand.muted,
      title: 'Paid',
      subtitle: formatMonth(month),
      actions: [
        if (drafts.isNotEmpty)
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              onPay(drafts);
            },
            child: Text(drafts.length == 1 ? 'Pay 1 payslip' : 'Pay ${drafts.length} payslips'),
          ),
      ],
      children: [
        DetailFacts([
          ('${t.paid} of ${t.count}', 'Paid'),
          (formatNu(t.netPaid), 'Paid out'),
          (formatNu(t.net - t.netPaid), 'Still to pay'),
        ]),
        if (unmarked > 0)
          DetailNote(
            icon: Icons.event_note_outlined,
            text: '${detailCount(unmarked, 'day is', 'days are')} not marked in the register for those still to pay, and counted as '
                'worked.',
          ),
        if (unpaid.isNotEmpty) ...[
          DetailHeading('Still to pay', trailing: detailCount(unpaid.length, 'payslip')),
          DetailRows([for (final p in unpaid) _slipRow(context, p, scope, onOpen, value: formatNu(p.net), valueNote: p.status.label)]),
        ],
        if (paid.isNotEmpty) ...[
          DetailHeading('Paid', trailing: detailCount(paid.length, 'payslip')),
          DetailRows([
            for (final p in paid)
              _slipRow(context, p, scope, onOpen,
                  more: [
                    if (p.paidOn != null) formatShortDate(p.paidOn!),
                    if (p.method != null) p.method!.label,
                    if (p.reference != null) p.reference!,
                  ],
                  value: formatNu(p.net),
                  valueColor: brand.readable(brand.success)),
          ]),
        ],
      ],
    );
  }
}
