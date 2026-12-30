part of 'subscription_income_screen.dart';

// What's behind the numbers on Subscription income: each is a summary of the
// range chosen, a tap opens the whole of it. A payment's row opens it; an
// organisation's shows its income on the page.

/// [payments] (not voided) month by month, the last twelve, [value] of each.
DetailBars _incomeBars(Iterable<SubscriptionPayment> payments, DateTime today, Color color, int Function(SubscriptionPayment) value) {
  final months = [for (var i = 11; i >= 0; i--) DateTime(today.year, today.month - i)];
  int sum(DateTime m) =>
      payments.where((p) => !p.isVoided && p.paidOn.year == m.year && p.paidOn.month == m.month).fold(0, (n, p) => n + value(p));
  return DetailBars(
    bars: [
      for (final (i, m) in months.indexed)
        (label: i == 11 ? 'Now' : (i % 3 == 2 ? _shortMonth.format(m) : ''), tip: '${formatMonth(m)}: ${formatChetrum(sum(m))}', value: sum(m)),
    ],
    selected: 11,
    color: color,
    empty: 'Nothing received in the last twelve months.',
  );
}

/// A payment as a row: who paid, for what, [value] on the right (its amount
/// unless given); a tap opens it (closing the details).
Widget _paymentRow(BuildContext context, SubscriptionPayment p, void Function(SubscriptionPayment) onOpen, {String? value, String? valueNote}) =>
    DetailRow(
      title: p.organisationName,
      subtitle: [p.number, if (p.planName != null) p.planName!, p.method.label, if (p.isVoided) 'voided'].join(' · '),
      value: value ?? formatChetrum(p.amount),
      valueNote: valueNote ?? formatShortDate(p.paidOn),
      valueColor: p.isVoided ? context.brand.muted : null,
      onTap: () {
        Navigator.pop(context);
        onOpen(p);
      },
    );

/// Everything received in the range: month by month, how it was paid, for
/// which plans, and every payment.
class _ReceivedDetails extends StatelessWidget {
  final List<SubscriptionPayment> inRange;

  /// Every payment of the organisation shown (or all), for the months.
  final List<SubscriptionPayment> scoped;
  final String range;
  final DateTime today;
  final void Function(SubscriptionPayment) onOpen;

  const _ReceivedDetails({required this.inRange, required this.scoped, required this.range, required this.today, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final green = themeTone(context, BrandColors.green);
    final totals = IncomeTotals.of(inRange);
    final counted = inRange.where((p) => !p.isVoided).toList();
    final methods = detailTotals(counted, (p) => p.method.label, (p) => p.amount);
    final plans = detailTotals(counted, (p) => p.planName ?? 'No plan', (p) => p.amount);
    final latest = [...inRange]..sort((a, b) => b.paidOn.compareTo(a.paidOn));
    return DetailsDialog(
      icon: Icons.payments_rounded,
      color: BrandColors.green,
      title: 'Received',
      subtitle: range,
      children: [
        DetailFacts([
          (formatChetrum(totals.amount), 'Received'),
          ('${totals.count}', totals.count == 1 ? 'Payment' : 'Payments'),
          ('${totals.voided}', 'Voided, not counted'),
        ]),
        const DetailHeading('Month by month', trailing: 'The last twelve'),
        _incomeBars(scoped, today, green, (p) => p.amount),
        if (counted.isNotEmpty) ...[
          const DetailHeading('How it was paid'),
          for (final (method, amount, n) in methods)
            DetailShare(
              icon: Icons.account_balance_wallet_outlined,
              label: method,
              note: detailCount(n, 'payment'),
              value: formatChetrum(amount),
              share: DetailShare.of(amount, totals.amount),
              color: green,
            ),
          const DetailHeading('For which plan'),
          for (final (plan, amount, n) in plans)
            DetailShare(
              icon: Icons.workspace_premium_outlined,
              label: plan,
              note: detailCount(n, 'payment'),
              value: formatChetrum(amount),
              share: DetailShare.of(amount, totals.amount),
              color: green,
            ),
        ],
        const DetailHeading('Every payment', trailing: 'Latest first'),
        if (latest.isEmpty)
          const DetailEmpty('No payments in this range.')
        else
          DetailRows([for (final p in latest) _paymentRow(context, p, onOpen)]),
      ],
    );
  }
}

/// One side's share of the range ([innovates] or the developer's): month by
/// month, by organisation, and each payment's.
class _ShareDetails extends StatelessWidget {
  final bool innovates;
  final List<SubscriptionPayment> inRange;
  final List<SubscriptionPayment> scoped;
  final String range;
  final DateTime today;
  final void Function(SubscriptionPayment) onOpen;

  const _ShareDetails(
      {required this.innovates, required this.inRange, required this.scoped, required this.range, required this.today, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final color = innovates ? _innovatesColor : _developerColor;
    final tone = themeTone(context, color);
    int share(SubscriptionPayment p) => innovates ? p.innovatesShare : p.developerShare;
    final totals = IncomeTotals.of(inRange);
    final mine = innovates ? totals.innovates : totals.developer;
    final counted = [...inRange.where((p) => !p.isVoided)]..sort((a, b) => b.paidOn.compareTo(a.paidOn));
    final byOrg = detailTotals(counted, (p) => p.organisationName, share);
    final who = innovates ? SubscriptionSplit.innovates : SubscriptionSplit.developer;
    final percent = innovates ? SubscriptionSplit.innovatesPercent : SubscriptionSplit.developerPercent;
    return DetailsDialog(
      icon: innovates ? Icons.business_rounded : Icons.code_rounded,
      color: color,
      title: "$who's share",
      subtitle: '$percent% of each payment · $range',
      children: [
        DetailFacts([
          (formatChetrum(mine), "$who's share"),
          (formatChetrum(totals.amount), 'Of everything received'),
          ('${counted.length}', counted.length == 1 ? 'Payment' : 'Payments'),
        ]),
        const DetailHeading('Month by month', trailing: 'The last twelve'),
        _incomeBars(scoped, today, tone, share),
        if (byOrg.isNotEmpty) ...[
          const DetailHeading('From which organisation'),
          for (final (org, amount, n) in byOrg)
            DetailShare(
              icon: Icons.apartment_rounded,
              label: org,
              note: detailCount(n, 'payment'),
              value: formatChetrum(amount),
              share: DetailShare.of(amount, mine),
              color: tone,
            ),
        ],
        const DetailHeading('Each payment', trailing: 'The share · of the payment'),
        if (counted.isEmpty)
          const DetailEmpty('No payments in this range.')
        else
          DetailRows([
            for (final p in counted) _paymentRow(context, p, onOpen, value: formatChetrum(share(p)), valueNote: 'of ${formatChetrum(p.amount)}'),
          ]),
      ],
    );
  }
}

/// The organisations: how each stands today and what each paid in the range;
/// a tap shows one's income on the page.
class _OrganisationsPaidDetails extends StatelessWidget {
  final List<OrganisationIncome> organisations;
  final String range;
  final void Function(OrganisationIncome) onShow;

  const _OrganisationsPaidDetails({required this.organisations, required this.range, required this.onShow});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final amber = themeTone(context, BrandColors.amber);
    final paid = organisations.where((o) => o.totals.count > 0).length;
    final standings = detailTotals(organisations, (o) => o.standing, (o) => 1);
    bool good(SubscriptionStanding s) => s == SubscriptionStanding.paidUp || s == SubscriptionStanding.endsSoon;
    return DetailsDialog(
      icon: Icons.apartment_rounded,
      color: BrandColors.amber,
      title: 'Organisations paid',
      subtitle: range,
      children: [
        DetailFacts([
          ('$paid', 'Paid in this range'),
          ('${organisations.where((o) => good(o.standing)).length}', 'Paid up today'),
          ('${organisations.where((o) => o.standing == SubscriptionStanding.lapsed).length}', 'Lapsed'),
        ]),
        if (organisations.isEmpty)
          const DetailEmpty('No organisations yet.')
        else ...[
          const DetailHeading('How they stand today'),
          for (final (standing, n, _) in standings)
            DetailShare(
              icon: good(standing) ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded,
              label: standing.label,
              value: '$n',
              share: DetailShare.of(n, organisations.length),
              color: good(standing) ? amber : brand.muted,
            ),
          const DetailHeading('Each one', trailing: 'Tap one to show its income'),
          DetailRows([
            for (final o in organisations)
              DetailRow(
                title: o.name,
                subtitle: [o.standing.label, if (o.paidUntil != null) 'paid until ${formatShortDate(o.paidUntil!)}', if (o.gone) 'removed']
                    .join(' · '),
                value: formatChetrum(o.totals.amount),
                valueNote: detailCount(o.totals.count, 'payment'),
                valueColor: o.totals.count == 0 ? brand.muted : null,
                onTap: () {
                  Navigator.pop(context);
                  onShow(o);
                },
              ),
          ]),
        ],
      ],
    );
  }
}

/// One organisation's plan: paid until when, how it stands, and each
/// payment with the period it covers.
class _PaidUntilDetails extends StatelessWidget {
  final OrganisationIncome organisation;
  final List<SubscriptionPayment> payments;
  final void Function(SubscriptionPayment) onOpen;

  const _PaidUntilDetails({required this.organisation, required this.payments, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final o = organisation;
    final latest = [...payments]..sort((a, b) => b.paidOn.compareTo(a.paidOn));
    return DetailsDialog(
      icon: Icons.event_available_rounded,
      color: BrandColors.amber,
      title: 'Paid until',
      subtitle: o.name,
      children: [
        DetailFacts([
          (o.paidUntil == null ? '–' : formatShortDate(o.paidUntil!), 'Paid until'),
          (o.standing.label, 'Today'),
          (o.lastPaid == null ? '–' : formatShortDate(o.lastPaid!), 'Last paid'),
        ]),
        const DetailHeading('Every payment', trailing: 'The period it covers'),
        if (latest.isEmpty)
          const DetailEmpty('No payments yet.')
        else
          DetailRows([
            for (final p in latest)
              _paymentRow(context, p, onOpen,
                  valueNote: p.periodEnd == null
                      ? 'from ${formatShortDate(p.periodStart)}'
                      : '${formatShortDate(p.periodStart)} – ${formatShortDate(p.periodEnd!)}'),
          ]),
      ],
    );
  }
}
