part of 'billing_screen.dart';

// What's behind the four numbers on Plans & invoices: each is a summary, a
// tap opens the whole of it. An organisation's row opens it, an invoice's
// opens the invoice; the cards' old filter is the footer's button.

/// The details' footer button that closes them and does [then].
Widget _closeThen(BuildContext context, String label, VoidCallback then) => TextButton(
      onPressed: () {
        Navigator.pop(context);
        then();
      },
      child: Text(label),
    );

/// When its plan runs to: paid until, or free until.
DateTime? _until(OrganisationBilling o) => o.paidUntil ?? o.freeUntil;

/// An organisation as a row: its plan and standing, [value] on the right; a
/// tap opens it (closing the details).
Widget _orgRow(BuildContext context, OrganisationBilling o, void Function(OrganisationBilling) onOpen,
        {String? value, String? valueNote, Color? valueColor}) =>
    DetailRow(
      title: o.organisationName,
      subtitle: [o.planName ?? 'No plan', o.standing.label, if (o.owners != null) o.owners!].join(' · '),
      value: value,
      valueNote: valueNote,
      valueColor: valueColor,
      onTap: () {
        Navigator.pop(context);
        onOpen(o);
      },
    );

/// The organisations on a plan: by plan, how each stands, and each one.
class _OnPlanDetails extends StatelessWidget {
  final List<OrganisationBilling> orgs;
  final void Function(OrganisationBilling) onOpen;
  final VoidCallback onShow;

  const _OnPlanDetails({required this.orgs, required this.onOpen, required this.onShow});

  @override
  Widget build(BuildContext context) {
    final green = themeTone(context, BrandColors.green);
    final on = [...orgs.where((o) => o.hasPlan)]..sort((a, b) => a.organisationName.toLowerCase().compareTo(b.organisationName.toLowerCase()));
    final plans = detailTotals(on, (o) => o.planName ?? 'Plan', (o) => 1);
    final standings = detailTotals(on, (o) => o.standing, (o) => 1);
    return DetailsDialog(
      icon: Icons.workspace_premium_rounded,
      color: BrandColors.green,
      title: 'On a plan',
      subtitle: 'Every organisation with a plan chosen',
      actions: [_closeThen(context, 'Show them in the list', onShow)],
      children: [
        DetailFacts([
          ('${on.length}', on.length == 1 ? 'Organisation' : 'Organisations'),
          ('${orgs.length - on.length}', 'Without one'),
          ('${on.where((o) => o.standing == PlanStanding.paidUp).length}', 'Paid up'),
        ]),
        if (on.isEmpty)
          const DetailEmpty('No organisation is on a plan yet.')
        else ...[
          const DetailHeading('By plan'),
          for (final (plan, n, _) in plans)
            DetailShare(icon: Icons.workspace_premium_outlined, label: plan, value: '$n', share: DetailShare.of(n, on.length), color: green),
          const DetailHeading('How they stand'),
          for (final (standing, n, _) in standings)
            DetailShare(
              icon: standing.needsAttention ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
              label: standing.label,
              value: '$n',
              share: DetailShare.of(n, on.length),
              color: standing.needsAttention ? context.brand.danger : green,
            ),
          const DetailHeading('Each one', trailing: 'Tap one to open it'),
          DetailRows([
            for (final o in on)
              _orgRow(context, o, onOpen, value: _until(o) == null ? '–' : formatShortDate(_until(o)!), valueNote: _until(o) == null ? null : 'until'),
          ]),
        ],
      ],
    );
  }
}

/// The plans running out within 14 days, the soonest first.
class _EndingSoonDetails extends StatelessWidget {
  final List<OrganisationBilling> orgs;
  final void Function(OrganisationBilling) onOpen;
  final VoidCallback onShow;

  const _EndingSoonDetails({required this.orgs, required this.onOpen, required this.onShow});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final today = BhutanTime.today();
    final soon = [...orgs.where((o) => o.standing == PlanStanding.endsSoon)]
      ..sort((a, b) => (_until(a) ?? today).compareTo(_until(b) ?? today));
    int left(OrganisationBilling o) => _until(o) == null ? 0 : BhutanTime.daysBetween(today, _until(o)!) + 1;
    final owed = soon.fold(0, (n, o) => n + o.openAmount);
    return DetailsDialog(
      icon: Icons.hourglass_bottom_rounded,
      color: BrandColors.amber,
      title: 'Ending soon',
      subtitle: 'Plans that run out within 14 days',
      actions: [_closeThen(context, 'Show what needs attention', onShow)],
      children: [
        DetailFacts([
          ('${soon.length}', soon.length == 1 ? 'Organisation' : 'Organisations'),
          (soon.isEmpty ? '–' : formatShortDate(_until(soon.first)!), 'The first to end'),
          (formatChetrum(owed), 'On open invoices'),
        ]),
        if (soon.isEmpty)
          const DetailEmpty('No plan runs out in the next 14 days.')
        else ...[
          DetailNote(icon: Icons.notifications_outlined, text: 'Owners and the team are told before a plan runs out.', color: brand.muted),
          const DetailHeading('Each one', trailing: 'The soonest first'),
          DetailRows([
            for (final o in soon)
              _orgRow(context, o, onOpen,
                  value: left(o) <= 1 ? 'Last day' : '${left(o)} days left',
                  valueNote: 'ends ${formatShortDate(_until(o)!)}',
                  valueColor: brand.readable(brand.warning)),
          ]),
        ],
      ],
    );
  }
}

/// The plans lapsed or not paid yet: each one, with what's still owed.
class _LapsedDetails extends StatelessWidget {
  final List<OrganisationBilling> orgs;
  final void Function(OrganisationBilling) onOpen;
  final VoidCallback onShow;

  const _LapsedDetails({required this.orgs, required this.onOpen, required this.onShow});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final lapsed = orgs.where((o) => o.standing == PlanStanding.lapsed).toList();
    final notPaid = orgs.where((o) => o.standing == PlanStanding.notPaid).toList();
    final owed = [...lapsed, ...notPaid].fold(0, (n, o) => n + o.openAmount);
    Widget row(OrganisationBilling o) => _orgRow(context, o, onOpen,
        value: o.openAmount == 0 ? 'No invoice open' : formatChetrum(o.openAmount),
        valueNote: o.openInvoices == 0 ? null : detailCount(o.openInvoices, 'invoice'),
        valueColor: o.openAmount == 0 ? brand.muted : brand.readable(brand.danger));
    return DetailsDialog(
      icon: Icons.error_outline_rounded,
      color: brand.danger,
      title: 'Lapsed or not paid',
      subtitle: 'Plans that need a payment',
      actions: [_closeThen(context, 'Show what needs attention', onShow)],
      children: [
        DetailFacts([
          ('${lapsed.length}', 'Lapsed'),
          ('${notPaid.length}', 'Not paid yet'),
          (formatChetrum(owed), 'On open invoices'),
        ]),
        if (lapsed.isEmpty && notPaid.isEmpty)
          const DetailEmpty('Every plan is paid up, free or not chosen yet.')
        else ...[
          if (lapsed.isNotEmpty) ...[
            const DetailHeading('Lapsed', trailing: 'Paid once, then ran out'),
            DetailRows([for (final o in lapsed) row(o)]),
          ],
          if (notPaid.isNotEmpty) ...[
            const DetailHeading('Not paid yet', trailing: 'Chose a plan, no payment'),
            DetailRows([for (final o in notPaid) row(o)]),
          ],
        ],
      ],
    );
  }
}

/// The invoices still open: what's owed, overdue first, by organisation.
class _OpenInvoicesDetails extends StatelessWidget {
  final List<SubscriptionInvoice> invoices;
  final void Function(SubscriptionInvoice) onOpen;

  const _OpenInvoicesDetails({required this.invoices, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final blue = themeTone(context, BrandColors.blue);
    final today = BhutanTime.today();
    final open = [...invoices.where((i) => i.isOpen)]..sort((a, b) => a.dueOn.compareTo(b.dueOn));
    final overdue = open.where((i) => i.statusOn(today) == InvoiceStatus.overdue).toList();
    final owed = open.fold(0, (n, i) => n + i.amount);
    final byOrg = detailTotals(open, (i) => i.organisationName, (i) => i.amount);
    Widget row(SubscriptionInvoice i) => DetailRow(
          title: '${i.number} · ${i.organisationName}',
          subtitle: [if (i.planName != null) i.planName!, 'issued ${formatShortDate(i.issuedOn)}'].join(' · '),
          value: formatChetrum(i.amount),
          valueNote: i.statusOn(today) == InvoiceStatus.overdue ? 'overdue since ${formatShortDate(i.dueOn)}' : 'due ${formatShortDate(i.dueOn)}',
          valueColor: i.statusOn(today) == InvoiceStatus.overdue ? brand.readable(brand.danger) : null,
          onTap: () {
            Navigator.pop(context);
            onOpen(i);
          },
        );
    return DetailsDialog(
      icon: Icons.receipt_long_rounded,
      color: BrandColors.blue,
      title: 'Open invoices',
      subtitle: 'Sent and not paid yet',
      children: [
        DetailFacts([
          (formatChetrum(owed), 'Owed'),
          ('${open.length}', open.length == 1 ? 'Invoice open' : 'Invoices open'),
          ('${overdue.length}', 'Overdue'),
        ]),
        if (open.isEmpty)
          const DetailEmpty('No invoice is open: everything sent has been paid or voided.')
        else ...[
          if (byOrg.length > 1) ...[
            const DetailHeading('Who owes it'),
            for (final (org, amount, n) in byOrg)
              DetailShare(
                icon: Icons.apartment_rounded,
                label: org,
                note: detailCount(n, 'invoice'),
                value: formatChetrum(amount),
                share: DetailShare.of(amount, owed),
                color: blue,
              ),
          ],
          if (overdue.isNotEmpty) ...[
            const DetailHeading('Overdue', trailing: 'Past the due date'),
            DetailRows([for (final i in overdue) row(i)]),
          ],
          if (open.length > overdue.length) ...[
            const DetailHeading('Open', trailing: 'Due first, first'),
            DetailRows([for (final i in open.where((i) => !overdue.contains(i))) row(i)]),
          ],
        ],
      ],
    );
  }
}
