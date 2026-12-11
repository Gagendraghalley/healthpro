import 'package:flutter/material.dart';

import '../theme/brand.dart';
import '../utils/bhutan_time.dart';
import '../utils/formatters.dart';
import '../utils/save_file.dart';
import '../widgets/common.dart';
import '../widgets/feedback.dart';
import 'invoice_pdf.dart';
import 'organisation_billing.dart';
import 'subscription_income.dart';

/// What the team's page and the owner's page share about plans and invoices.

Color planStandingColor(BuildContext context, PlanStanding s) {
  final brand = context.brand;
  return switch (s) {
    PlanStanding.paidUp => brand.success,
    PlanStanding.free || PlanStanding.paidOnce => BrandColors.blue,
    PlanStanding.endsSoon => brand.warning,
    PlanStanding.lapsed => brand.danger,
    PlanStanding.notPaid => BrandColors.amber,
    PlanStanding.noPlan => brand.muted,
  };
}

class PlanStandingChip extends StatelessWidget {
  final PlanStanding standing;

  const PlanStandingChip({super.key, required this.standing});

  @override
  Widget build(BuildContext context) => StatusChip(label: standing.label, color: planStandingColor(context, standing));
}

class InvoiceStatusChip extends StatelessWidget {
  final SubscriptionInvoice invoice;

  const InvoiceStatusChip({super.key, required this.invoice});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final status = invoice.statusOn(BhutanTime.today());
    return StatusChip(
      label: status.label,
      color: switch (status) {
        InvoiceStatus.open => BrandColors.blue,
        InvoiceStatus.overdue => brand.danger,
        InvoiceStatus.paid => brand.success,
        InvoiceStatus.voided => brand.muted,
      },
    );
  }
}

/// 'Paid until 25 Jan 2027 · ends in 9 days', or what its standing says.
String planStandingLine(OrganisationPlanState p, DateTime today) {
  final until = p.paidUntil;
  return switch (p.standing) {
    PlanStanding.noPlan => 'No plan chosen yet',
    PlanStanding.free => 'Free: nothing to pay',
    PlanStanding.paidOnce => 'Paid once: nothing more to pay',
    PlanStanding.notPaid => 'Not paid yet',
    PlanStanding.lapsed => 'Ran out on ${formatDate(until!)}',
    PlanStanding.endsSoon => () {
        final days = until!.difference(today).inDays;
        return 'Runs out on ${formatDate(until)} (in $days ${days == 1 ? 'day' : 'days'})';
      }(),
    PlanStanding.paidUp => 'Paid until ${formatDate(until!)}',
  };
}

/// Saves [invoice] as a PDF: a download in a browser, the share sheet on a phone.
Future<void> downloadInvoice(BuildContext context, SubscriptionInvoice invoice, BillingSettings from) async {
  try {
    final bytes = await invoicePdf(invoice, from);
    if (!context.mounted) return;
    await saveFile(context, bytes, name: '${invoiceFileName(invoice)}.pdf', mimeType: 'application/pdf');
  } catch (e) {
    if (context.mounted) showFeedback(context, "Couldn't make the PDF. Try again.", problem: true);
  }
}

/// An invoice's details, a line each.
class InvoiceLines extends StatelessWidget {
  final SubscriptionInvoice invoice;

  /// The team sees who made it and why a voided one was.
  final bool forTeam;

  const InvoiceLines({super.key, required this.invoice, this.forTeam = false});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final i = invoice;
    Widget line(String label, String value, {bool strong = false, Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 130, child: Text(label, style: TextStyle(color: brand.muted))),
              Expanded(
                child: Text(value,
                    style: TextStyle(color: color ?? brand.ink, fontWeight: strong ? FontWeight.w700 : FontWeight.w500)),
              ),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (i.isVoided)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: brand.danger.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: brand.danger.withValues(alpha: 0.3)),
            ),
            child: Text(
              forTeam
                  ? 'Voided${i.voidedByName == null ? '' : ' by ${i.voidedByName}'} on ${formatMoment(i.voidedAt!)}: ${i.voidReason ?? ''}'
                  : 'Cancelled by Health Pro: nothing to pay.',
              style: TextStyle(color: brand.danger, fontWeight: FontWeight.w600),
            ),
          ),
        Row(children: [
          Expanded(child: Text(formatChetrum(i.amount), style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w800))),
          InvoiceStatusChip(invoice: i),
        ]),
        const SizedBox(height: 8),
        line('For', i.description),
        line('Covers', i.coversLabel),
        line('Made on', formatDate(i.issuedOn)),
        line('Due by', formatDate(i.dueOn), color: i.statusOn(BhutanTime.today()) == InvoiceStatus.overdue ? brand.danger : null),
        if (i.isPaid)
          line('Paid', [if (i.paidOn != null) formatDate(i.paidOn!) else if (i.paidAt != null) formatMoment(i.paidAt!), if (i.receiptNumber != null) i.receiptNumber!].join(' · '),
              color: brand.success),
        const Divider(height: 22),
        line('Organisation', i.organisationId == null ? '${i.organisationName} (no longer on Health Pro)' : i.organisationName),
        if (i.billToName != null) line('Billed to', i.billToName!),
        if (i.billToEmail != null) line('Email', i.billToEmail!),
        if (i.billToPhone != null) line('Phone', formatPhone(i.billToPhone!)),
        if (i.note != null) line('Note', i.note!),
        if (forTeam) ...[
          const Divider(height: 22),
          line('Made', [if (i.createdAt != null) formatMoment(i.createdAt!), if (i.createdByName != null) 'by ${i.createdByName}'].join(' ')),
          line('Sent', i.sentCount == 0 ? 'Not yet' : '${formatMoment(i.sentAt!)}${i.sentCount > 1 ? ' (${i.sentCount} times)' : ''}'),
        ],
      ],
    );
  }
}
