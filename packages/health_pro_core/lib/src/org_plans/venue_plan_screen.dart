import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/brand.dart';
import '../utils/bhutan_time.dart';
import '../utils/formatters.dart';
import '../venues/venue.dart';
import '../venues/venue_repository.dart';
import '../widgets/app_page.dart';
import '../widgets/common.dart';
import '../widgets/data_grid.dart' show showRowDetails;
import '../widgets/feedback.dart';
import '../widgets/motion.dart';
import 'billing_widgets.dart';
import 'organisation_billing.dart';
import 'organisation_plans.dart';
import 'subscription_income.dart';

/// Plan & billing (/manage/:id/plan), for a venue's owners: the plan its
/// organisation is on and where it stands, its invoices (each to download
/// as a PDF) and how to pay. While it has no plan, they choose one of the
/// plans Health Pro offers; after that the team changes it.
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
    final brand = context.brand;
    final p = my.plan;
    final today = BhutanTime.today();
    final open = [for (final i in my.invoices) if (i.isOpen) i];
    return ListView(
      padding: pagePadding(context, bottom: 40),
      children: [
        FadeSlideIn(
          child: SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.organisationName.toUpperCase(),
                    style: TextStyle(color: brand.muted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(child: Text(p.planTitle, style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w800))),
                  PlanStandingChip(standing: p.standing),
                ]),
                if (p.hasPlan) ...[
                  const SizedBox(height: 2),
                  Text(p.priceLabel, style: TextStyle(color: brand.body, fontWeight: FontWeight.w600)),
                ],
                const SizedBox(height: 10),
                Text(planStandingLine(p, today),
                    style: TextStyle(color: planStandingColor(context, p.standing), fontWeight: FontWeight.w600)),
                if (p.startedOn != null)
                  Text(
                    'Since ${formatDate(p.startedOn!)}${p.freeUntil == null ? '' : ' · free until ${formatDate(p.freeUntil!)}'}',
                    style: TextStyle(color: brand.muted, fontSize: 12.5),
                  ),
                if (p.hasPlan) ...[
                  const SizedBox(height: 10),
                  Text(
                    'You and the Health Pro team are told 14, 7, 3 and 1 days before it runs out. To change your plan, '
                    'ask the team${my.billing.issuerEmail == null ? '' : ' (${my.billing.issuerEmail})'}.',
                    style: TextStyle(color: brand.muted, fontSize: 12.5, height: 1.4),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (!p.hasPlan) ...[
          const SectionTitle('Choose your plan'),
          _ChoosePlan(venueId: venueId),
        ],
        if (open.isNotEmpty && my.billing.howToPay != null) ...[
          const SectionTitle('How to pay'),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(my.billing.howToPay!, style: TextStyle(color: brand.ink, height: 1.45)),
                const SizedBox(height: 6),
                Text('Write the invoice number with your payment. The team records it and you are told.',
                    style: TextStyle(color: brand.muted, fontSize: 12.5)),
              ],
            ),
          ),
        ],
        const SectionTitle('Invoices'),
        if (my.invoices.isEmpty)
          Text(
            p.hasPlan && p.standing != PlanStanding.free
                ? 'None yet. The Health Pro team sends each invoice here and by email.'
                : 'None.',
            style: TextStyle(color: brand.muted),
          )
        else
          for (final i in my.invoices)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SectionCard(
                padding: EdgeInsets.zero,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  leading: Icon(Icons.receipt_long_rounded, color: brand.muted),
                  title: Text('${i.number} · ${formatChetrum(i.amount)}',
                      style: TextStyle(color: brand.ink, fontWeight: FontWeight.w700)),
                  subtitle: Text(i.isOpen ? '${i.coversLabel} · pay by ${formatDate(i.dueOn)}' : i.coversLabel),
                  trailing: InvoiceStatusChip(invoice: i),
                  onTap: () => showRowDetails(
                    context,
                    title: '${i.number} · ${i.organisationName}',
                    builder: (context) => Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          InvoiceLines(invoice: i),
                          const SizedBox(height: 16),
                          Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton.icon(
                              onPressed: () => downloadInvoice(context, i, my.billing),
                              icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                              label: const Text('Download PDF'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
      ],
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
    final brand = context.brand;
    return AsyncValueView<List<OrganisationPlan>>(
      value: ref.watch(shownOrganisationPlansProvider),
      loading: const LoadingSkeleton.rows(),
      data: (plans) => plans.isEmpty
          ? Text('No plans are offered right now. The Health Pro team will be in touch.', style: TextStyle(color: brand.muted))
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
