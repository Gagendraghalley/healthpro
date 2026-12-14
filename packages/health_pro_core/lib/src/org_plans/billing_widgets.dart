import 'package:flutter/material.dart';

import '../theme/brand.dart';
import '../utils/bhutan_time.dart';
import '../utils/formatters.dart';
import '../utils/save_file.dart';
import '../widgets/common.dart';
import '../widgets/feedback.dart';
import 'invoice_pdf.dart';
import 'organisation_billing.dart';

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
