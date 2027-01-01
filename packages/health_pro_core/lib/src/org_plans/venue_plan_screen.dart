import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/brand.dart';
import '../utils/bhutan_time.dart';
import '../utils/formatters.dart';
import '../utils/launch.dart';
import '../venues/venue.dart';
import '../venues/venue_repository.dart';
import '../widgets/app_page.dart';
import '../widgets/art3d.dart';
import '../widgets/common.dart';
import '../widgets/feedback.dart';
import '../widgets/motion.dart';
import '../widgets/shortcuts.dart';
import 'billing_widgets.dart';
import 'invoice_print.dart';
import 'invoice_view.dart';
import 'organisation_billing.dart';
import 'organisation_plans.dart';
import 'subscription_income.dart';

/// Plan & billing (/manage/:id/plan), for a venue's owners: the plan its
/// organisation is on, where it stands and how much of what's paid is left;
/// what's due and how to pay; and the billing history, each invoice opening
/// as paper to print, download as a PDF or share on WhatsApp. While it has
/// no plan, they choose one of the plans Health Pro offers; after that the
/// team changes it.
class VenuePlanScreen extends ConsumerWidget {
  final String venueId;

  const VenuePlanScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncValueView<VenueAccess?>(
      value: ref.watch(venueAccessProvider(venueId)),
      data: (access) {
        if (access == null || access.role != 'owner') {
          return const AppPage(
            title: 'Plan & billing',
            body: EmptyState(icon: Icons.lock_outline_rounded, title: 'Only the owner sees the plan and invoices'),
          );
        }
        final plan = ref.watch(venuePlanProvider(venueId));
        return AppPage(
          title: 'Plan & billing',
          body: RefreshIndicator(
            onRefresh: () async => ref.invalidate(venuePlanProvider(venueId)),
            child: AsyncValueView<MyOrganisationPlan>(
              value: plan,
              onRetry: () => ref.invalidate(venuePlanProvider(venueId)),
              data: (my) => _content(context, ref, my),
            ),
          ),
        );
      },
    );
  }

  Widget _content(BuildContext context, WidgetRef ref, MyOrganisationPlan my) {
    final p = my.plan;
    final today = BhutanTime.today();
    final open = [for (final i in my.invoices) if (i.isOpen) i];
    final count = my.invoices.length;
    return ListView(
      padding: pagePadding(context, bottom: 40),
      children: [
        FadeSlideIn(child: _PlanSummary(my: my, today: today)),
        if (!p.hasPlan) ...[
          const SectionTitle('Choose your plan'),
          _ChoosePlan(venueId: venueId),
        ],
        if (open.isNotEmpty) ...[
          const SectionTitle('Amount due'),
          _AmountDue(open: open, billing: my.billing, today: today),
        ],
        SectionTitle(
          'Billing history',
          trailing: count == 0
              ? null
              : Text('$count ${count == 1 ? 'invoice' : 'invoices'}', style: TextStyle(color: context.brand.muted, fontSize: 13)),
        ),
        _BillingHistory(
          invoices: my.invoices,
          billing: my.billing,
          today: today,
          empty: p.hasPlan && p.standing != PlanStanding.free
              ? 'No invoices yet. The Health Pro team sends each invoice here and by email.'
              : 'No invoices.',
        ),
      ],
    );
  }
}

/// From when to when the plan is paid, while it runs on paid periods: the
/// paid invoice that ends where it is paid until, else one period before.
(DateTime, DateTime)? _paidSpan(MyOrganisationPlan my) {
  final p = my.plan;
  final until = p.paidUntil;
  if (until == null || !p.hasPlan || (p.standing != PlanStanding.paidUp && p.standing != PlanStanding.endsSoon)) return null;
  final months = switch (p.period!) {
    PlanPeriod.month => 1,
    PlanPeriod.quarter => 3,
    PlanPeriod.halfYear => 6,
    PlanPeriod.year => 12,
    PlanPeriod.once => 0,
  };
  if (months == 0) return null;
  final paid = my.invoices.where((i) => i.isPaid && i.periodEnd != null && DateUtils.isSameDay(i.periodEnd, until)).firstOrNull;
  final start = paid?.periodStart ?? DateTime(until.year, until.month - months, until.day);
  return until.isAfter(start) ? (start, until) : null;
}

/// The plan the organisation is on: its name, price and standing; its key
/// dates; how much of what's paid is used; and who to ask to change it.
class _PlanSummary extends StatelessWidget {
  final MyOrganisationPlan my;
  final DateTime today;

  const _PlanSummary({required this.my, required this.today});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final p = my.plan;
    final tone = planStandingColor(context, p.standing);
    final email = my.billing.issuerEmail;
    final span = _paidSpan(my);
    final facts = <(String, String)>[
      ('Billing cycle', p.hasPlan ? p.period!.label : 'No plan'),
      if (p.paidUntil != null) ('Paid until', formatDate(p.paidUntil!)),
      if (p.startedOn != null) ('Customer since', formatDate(p.startedOn!)),
      if (p.freeUntil != null) ('Free until', formatDate(p.freeUntil!)),
    ];
    final standing = Text(planStandingLine(p, today), style: TextStyle(color: brand.readable(tone), fontWeight: FontWeight.w700));
    return SectionCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: brand.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                  child: Icon(Icons.workspace_premium_rounded, color: brand.accentText, size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.organisationName.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: brand.muted, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
                      const SizedBox(height: 4),
                      Text(p.planTitle, style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                      if (p.hasPlan) ...[
                        const SizedBox(height: 2),
                        Text(p.priceLabel, style: TextStyle(color: brand.body, fontSize: 15, fontWeight: FontWeight.w600)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                PlanStandingChip(standing: p.standing),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: LayoutBuilder(builder: (context, c) {
              final perRow = c.maxWidth < 520 ? 2 : 4;
              const gap = 16.0;
              final width = (c.maxWidth - gap * (perRow - 1)) / perRow;
              return Wrap(
                spacing: gap,
                runSpacing: 14,
                children: [
                  for (final (label, value) in facts)
                    SizedBox(
                      width: width,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label, style: TextStyle(color: brand.muted, fontSize: 12.5)),
                          const SizedBox(height: 3),
                          Text(value, style: TextStyle(color: brand.ink, fontSize: 15, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                ],
              );
            }),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
            child: span == null
                ? standing
                : Builder(builder: (context) {
                    final (start, until) = span;
                    final total = until.difference(start).inDays;
                    final left = until.difference(today).inDays.clamp(0, total);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          Expanded(child: standing),
                          const SizedBox(width: 12),
                          Text('$left ${left == 1 ? 'day' : 'days'} left', style: TextStyle(color: brand.muted, fontSize: 13)),
                        ]),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: 1 - left / total,
                            minHeight: 8,
                            color: tone,
                            backgroundColor: tone.withValues(alpha: 0.14),
                          ),
                        ),
                      ],
                    );
                  }),
          ),
          if (p.hasPlan)
            Container(
              color: brand.surfaceAlt.withValues(alpha: 0.6),
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
              child: LayoutBuilder(builder: (context, c) {
                final note = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.notifications_active_outlined, size: 18, color: brand.muted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'You and the Health Pro team are told 14, 7, 3 and 1 days before it runs out. To change your plan, '
                      'ask the team${email == null ? '' : ' ($email)'}.',
                      style: TextStyle(color: brand.muted, fontSize: 12.5, height: 1.4),
                    ),
                  ),
                ]);
                if (email == null) return note;
                final contact = ButtonShortcut(
                  'C',
                  label: 'Contact the team',
                  child: TextButton.icon(
                    onPressed: () => openExternal(
                      context,
                      Uri(scheme: 'mailto', path: email, query: 'subject=${Uri.encodeComponent('Plan for ${p.organisationName}')}'),
                    ),
                    icon: const Icon(Icons.mail_outline_rounded, size: 18),
                    label: ShortcutLabel('Contact the team', 'C'),
                  ),
                );
                // On a phone the button goes under the note, so the note keeps the width.
                return c.maxWidth < 560
                    ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [note, const SizedBox(height: 4), contact])
                    : Row(children: [Expanded(child: note), const SizedBox(width: 8), contact]);
              }),
            ),
        ],
      ),
    );
  }
}

/// What's left to pay: the total, by when, and how to pay it.
class _AmountDue extends StatelessWidget {
  final List<SubscriptionInvoice> open;
  final BillingSettings billing;
  final DateTime today;

  const _AmountDue({required this.open, required this.billing, required this.today});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final total = open.fold<int>(0, (sum, i) => sum + i.amount);
    final first = open.reduce((a, b) => b.dueOn.isBefore(a.dueOn) ? b : a);
    final overdue = first.statusOn(today) == InvoiceStatus.overdue;
    final tone = overdue ? brand.danger : brand.warning;
    return SectionCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Total due', style: TextStyle(color: brand.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(formatChetrum(total), style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(
                        [
                          overdue ? 'Overdue since ${formatDate(first.dueOn)}' : 'Pay by ${formatDate(first.dueOn)}',
                          open.length == 1 ? first.number : '${open.length} invoices',
                        ].join(' · '),
                        style: TextStyle(color: brand.readable(tone), fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: () => showInvoiceDocument(context, first, billing),
                  icon: const Icon(Icons.receipt_long_outlined, size: 18),
                  label: const Text('View invoice'),
                ),
              ],
            ),
          ),
          if (billing.howToPay != null) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('HOW TO PAY', style: TextStyle(color: brand.muted, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
                  const SizedBox(height: 6),
                  Text(billing.howToPay!, style: TextStyle(color: brand.ink, height: 1.45)),
                  const SizedBox(height: 6),
                  Text('Write the invoice number with your payment. The team records it and you are told.',
                      style: TextStyle(color: brand.muted, fontSize: 12.5)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Every invoice, newest first: a table on a wide screen, rows on a phone.
/// Each opens as paper (print, PDF, WhatsApp); on a wide screen its PDF and
/// WhatsApp are on the row too.
class _BillingHistory extends StatelessWidget {
  final List<SubscriptionInvoice> invoices;
  final BillingSettings billing;
  final DateTime today;
  final String empty;

  const _BillingHistory({required this.invoices, required this.billing, required this.today, required this.empty});

  static const _status = 104.0;
  static const _actions = 132.0;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    if (invoices.isEmpty) {
      return SectionCard(
        child: Row(children: [
          Icon(Icons.receipt_long_outlined, color: brand.muted),
          const SizedBox(width: 12),
          Expanded(child: Text(empty, style: TextStyle(color: brand.muted))),
        ]),
      );
    }
    final head = TextStyle(color: brand.muted, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.6);
    return SectionCard(
      padding: EdgeInsets.zero,
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 720;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide)
              Container(
                color: brand.subtle,
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
                child: Row(children: [
                  Expanded(flex: 3, child: Text('INVOICE', style: head)),
                  Expanded(flex: 4, child: Text('BILLING PERIOD', style: head)),
                  Expanded(flex: 2, child: Text('ISSUED', style: head)),
                  Expanded(flex: 2, child: Text('DUE', style: head)),
                  Expanded(flex: 2, child: Text('AMOUNT', style: head, textAlign: TextAlign.right)),
                  const SizedBox(width: 20),
                  SizedBox(width: _status, child: Text('STATUS', style: head)),
                  const SizedBox(width: _actions),
                ]),
              ),
            for (final (n, i) in invoices.indexed) ...[
              if (n > 0 || wide) const Divider(height: 1),
              wide ? _wideRow(context, i) : _narrowRow(context, i),
            ],
          ],
        );
      }),
    );
  }

  void _open(BuildContext context, SubscriptionInvoice i) => showInvoiceDocument(context, i, billing);

  Widget _wideRow(BuildContext context, SubscriptionInvoice i) {
    final brand = context.brand;
    final overdue = i.statusOn(today) == InvoiceStatus.overdue;
    final cell = TextStyle(color: brand.body, fontSize: 13.5);
    return InkWell(
      onTap: () => _open(context, i),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
        child: Row(children: [
          Expanded(
            flex: 3,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(i.number, style: TextStyle(color: brand.ink, fontWeight: FontWeight.w800)),
              Text(i.description, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.muted, fontSize: 12.5)),
            ]),
          ),
          Expanded(flex: 4, child: Text(i.coversLabel, style: cell)),
          Expanded(flex: 2, child: Text(formatDate(i.issuedOn), style: cell)),
          Expanded(
            flex: 2,
            child: Text(formatDate(i.dueOn), style: overdue ? cell.copyWith(color: brand.danger, fontWeight: FontWeight.w700) : cell),
          ),
          Expanded(
            flex: 2,
            child: Text(formatChetrum(i.amount),
                textAlign: TextAlign.right, style: TextStyle(color: brand.ink, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 20),
          SizedBox(width: _status, child: Align(alignment: Alignment.centerLeft, child: InvoiceStatusChip(invoice: i))),
          SizedBox(
            width: _actions,
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              IconButton(
                tooltip: 'Download PDF',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 20),
                onPressed: () => downloadInvoice(context, i, billing),
              ),
              IconButton(
                tooltip: 'Share on WhatsApp',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chat_outlined, size: 20),
                onPressed: () => shareOnWhatsApp(context, invoiceMessage(i, billing)),
              ),
              IconButton(
                tooltip: 'View invoice',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: () => _open(context, i),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _narrowRow(BuildContext context, SubscriptionInvoice i) {
    final brand = context.brand;
    final open = i.isOpen;
    return InkWell(
      onTap: () => _open(context, i),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: brand.surfaceAlt, borderRadius: BorderRadius.circular(11)),
            child: Icon(Icons.receipt_long_outlined, size: 20, color: brand.muted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(i.number, style: TextStyle(color: brand.ink, fontWeight: FontWeight.w800))),
                Text(formatChetrum(i.amount), style: TextStyle(color: brand.ink, fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 2),
              Row(children: [
                Expanded(
                  child: Text(open ? 'Pay by ${formatDate(i.dueOn)}' : i.coversLabel,
                      style: TextStyle(color: brand.muted, fontSize: 12.5)),
                ),
                const SizedBox(width: 8),
                InvoiceStatusChip(invoice: i),
              ]),
            ]),
          ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right_rounded, color: brand.muted),
        ]),
      ),
    );
  }
}

/// The plans Health Pro offers, to choose one.
class _ChoosePlan extends ConsumerStatefulWidget {
  final String venueId;

  const _ChoosePlan({required this.venueId});

  @override
  ConsumerState<_ChoosePlan> createState() => _ChoosePlanState();
}

class _ChoosePlanState extends ConsumerState<_ChoosePlan> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    return AsyncValueView<List<OrganisationPlan>>(
      value: ref.watch(shownOrganisationPlansProvider),
      loading: const LoadingSkeleton.rows(),
      data: (plans) => plans.isEmpty
          ? const EmptyNote(
              icon: Icons.layers_outlined,
              art: Art3D.clipboard,
              message: 'No plans are offered right now. The Health Pro team will be in touch.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final plan in plans)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: PlanOptionCard(
                      plan: plan,
                      onTap: _busy ? null : () => _choose(plan),
                      trailing: FilledButton(onPressed: _busy ? null : () => _choose(plan), child: const Text('Choose')),
                    ),
                  ),
              ],
            ),
    );
  }

  Future<void> _choose(OrganisationPlan plan) async {
    final sure = await confirmAction(
      context,
      title: 'Choose ${plan.name}?',
      message: '${plan.priceLabel}${plan.periodLabel == null ? '' : ' ${plan.periodLabel}'}. The Health Pro team is told and '
          'sends your invoices. After this, the team changes your plan if you ask.',
      confirmLabel: 'Choose',
    );
    if (!sure || !mounted) return;
    setState(() => _busy = true);
    final ok = await runAction(context, () => ref.read(organisationBillingRepositoryProvider).choosePlan(widget.venueId, plan.id),
        success: 'You are on ${plan.name}');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) ref.invalidate(venuePlanProvider(widget.venueId));
  }
}

/// One of the plans Health Pro offers, to choose: its name, who it's for,
/// its price and what it includes. [selected] draws it chosen.
class PlanOptionCard extends StatelessWidget {
  final OrganisationPlan plan;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? trailing;

  const PlanOptionCard({super.key, required this.plan, this.selected = false, this.onTap, this.trailing});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final accent = context.colors.primary;
    return Material(
      color: selected ? accent.withValues(alpha: 0.07) : context.colors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: reduceMotion(context) ? Duration.zero : Motion.hover,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? accent : brand.glassBorder, width: selected ? 2 : 1),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(OrganisationPlanIcons.of(plan.icon, plan.sortOrder ~/ 10), color: accent, size: 28),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Text(plan.name, style: TextStyle(color: brand.ink, fontWeight: FontWeight.w800, fontSize: 16)),
                      if (plan.badge != null) StatusChip(label: plan.badge!, color: accent),
                    ]),
                    const SizedBox(height: 2),
                    Text(
                      [plan.priceLabel, if (plan.periodLabel != null) plan.periodLabel!].join(' '),
                      style: TextStyle(color: brand.ink, fontWeight: FontWeight.w700),
                    ),
                    if (plan.priceNote != null) Text(plan.priceNote!, style: TextStyle(color: brand.muted, fontSize: 12.5)),
                    if (plan.tagline != null) ...[
                      const SizedBox(height: 4),
                      Text(plan.tagline!, style: TextStyle(color: brand.body)),
                    ],
                    for (final f in plan.features.take(4))
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Icon(Icons.check_rounded, size: 16, color: brand.success),
                          const SizedBox(width: 6),
                          Expanded(child: Text(f, style: TextStyle(color: brand.body, fontSize: 13))),
                        ]),
                      ),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 12), trailing!],
              if (trailing == null)
                Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                    color: selected ? accent : brand.muted),
            ],
          ),
        ),
      ),
    );
  }
}
