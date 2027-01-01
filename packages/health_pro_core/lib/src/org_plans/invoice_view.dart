import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/brand.dart';
import '../utils/bhutan_time.dart';
import '../utils/formatters.dart';
import '../utils/launch.dart';
import '../widgets/app_dialog.dart';
import '../widgets/feedback.dart';
import '../widgets/logo.dart';
import '../widgets/print_logo.dart';
import '../widgets/receipt_printer.dart';
import '../widgets/shortcuts.dart';
import 'billing_widgets.dart';
import 'invoice_print.dart';
import 'organisation_billing.dart';
import 'subscription_income.dart';

/// Opens [invoice] as paper, as a receipt opens: printing it (on the
/// website, on this device's receipt printer, or as an A4 page on a normal
/// one), its PDF (a download, or the share sheet on a phone), and WhatsApp:
/// to [whatsAppTo] when given (the team, to the owner), else to whichever
/// chat they pick.
Future<void> showInvoiceDocument(BuildContext context, SubscriptionInvoice invoice, BillingSettings from, {String? whatsAppTo}) =>
    showAppDialog<void>(context: context, builder: (_) => InvoiceDialog(invoice: invoice, from: from, whatsAppTo: whatsAppTo));

class InvoiceDialog extends StatelessWidget {
  final SubscriptionInvoice invoice;
  final BillingSettings from;
  final String? whatsAppTo;

  const InvoiceDialog({super.key, required this.invoice, required this.from, this.whatsAppTo});

  @override
  Widget build(BuildContext context) {
    PrintLogo.load();
    return AppDialog(
      icon: Icons.receipt_long_rounded,
      title: Text('Invoice ${invoice.number}'),
      contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      content: SizedBox(width: 460, child: SingleChildScrollView(child: InvoicePaper(invoice: invoice, from: from))),
      actions: [
        ...invoiceShareButtons(context, invoice, from, whatsAppTo: whatsAppTo),
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: const ShortcutLabel('Close', WindowKeys.close)),
      ],
    );
  }
}

/// Print, the PDF and WhatsApp for [invoice], as buttons in a row.
List<Widget> invoiceShareButtons(BuildContext context, SubscriptionInvoice invoice, BillingSettings from, {String? whatsAppTo}) {
  final message = invoiceMessage(invoice, from);
  void send() => whatsAppTo == null ? shareOnWhatsApp(context, message) : openWhatsApp(context, whatsAppTo, message: message);
  return [
    PrintReceiptButton(receipt: () => invoicePrinted(invoice, from), pageHtml: () => invoiceHtml(invoice, from)),
    _PdfButton(invoice: invoice, from: from),
    WithShortcut(
      keys: WindowKeys.whatsApp,
      label: 'WhatsApp',
      onPressed: send,
      child: TextButton.icon(
        onPressed: send,
        icon: const Icon(Icons.chat_outlined, size: 18),
        label: ShortcutLabel(whatsAppTo == null ? 'Share on WhatsApp' : 'Send on WhatsApp', WindowKeys.whatsApp.label),
      ),
    ),
  ];
}

/// 'Download PDF' on the website; 'Share PDF' on a phone (the share sheet).
class _PdfButton extends StatefulWidget {
  final SubscriptionInvoice invoice;
  final BillingSettings from;

  const _PdfButton({required this.invoice, required this.from});

  @override
  State<_PdfButton> createState() => _PdfButtonState();
}

class _PdfButtonState extends State<_PdfButton> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) => ButtonShortcut(
    'D',
    label: kIsWeb ? 'Download PDF' : 'Share PDF',
    child: TextButton.icon(
          onPressed: _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  await downloadInvoice(context, widget.invoice, widget.from);
                  if (mounted) setState(() => _busy = false);
                },
          icon: Icon(kIsWeb ? Icons.picture_as_pdf_outlined : Icons.ios_share_rounded, size: 18),
          label: ShortcutLabel(kIsWeb ? 'Download PDF' : 'Share PDF', 'D'),
        ),
  );
}

/// The invoice as paper, laid out as a receipt is (and as its print page and
/// PDF): always white with dark ink, whatever the app's theme. Health Pro's
/// logo heads it with how it stands beside it; the number and date in a ruled
/// bar; a line each; the amount under a heavy rule; how to pay while it's open.
class InvoicePaper extends StatelessWidget {
  final SubscriptionInvoice invoice;
  final BillingSettings from;

  const InvoicePaper({super.key, required this.invoice, required this.from});

  static const _ink = Color(invoiceInk);
  static const _muted = Color(invoiceMuted);
  static const _line = Color(invoiceRule);
  static const _soft = Color(invoiceSoft);
  static const _red = Color(invoiceRed);

  @override
  Widget build(BuildContext context) {
    final i = invoice;
    final status = i.statusOn(BhutanTime.today());
    final statusColor = Color(invoiceStatusArgb(status));
    final contact = issuerLines(from).join(' · ');
    const label = TextStyle(color: _muted, fontSize: 13.5, height: 1.35);
    const value = TextStyle(color: _ink, fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.35);
    const small = TextStyle(color: _muted, fontSize: 12, height: 1.35);
    Widget line(String name, String text, int? argb) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 118, child: Text(name, style: label)),
              Expanded(child: Text(text, style: argb == null ? value : value.copyWith(color: Color(argb)))),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: _line)),
      child: DefaultTextStyle(
        style: const TextStyle(color: _ink, fontSize: 13.5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Health Pro's logo heads every bill, as on a receipt; the paper is white in both themes.
            Row(
              children: [
                const Expanded(child: Align(alignment: Alignment.centerLeft, child: HealthProLogo(height: 36, onDark: false))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: statusColor.withValues(alpha: 0.35)),
                  ),
                  child: Text(status.label, style: TextStyle(color: statusColor, fontSize: 12.5, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            if (from.issuerName != 'Health Pro') ...[
              const SizedBox(height: 12),
              Text(from.issuerName, style: const TextStyle(color: _ink, fontFamily: displayFont, fontSize: 19, fontWeight: FontWeight.w800)),
            ],
            if (contact.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(contact, style: small),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: _ink, width: 2), bottom: BorderSide(color: _line))),
              // Number and date side by side; on a phone's narrow paper the date goes under it.
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 2,
                children: [
                  Text('INVOICE ${i.number}', style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.4)),
                  Text(formatDate(i.issuedOn), style: const TextStyle(color: _muted, fontSize: 12.5)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            for (final (n, group) in invoicePaperLines(i).indexed) ...[
              if (n > 0) const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Divider(height: 1, color: _line)),
              for (final (name, text, argb) in group) line(name, text, argb),
            ],
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.only(top: 10),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: _ink, width: 2))),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(child: Text(invoiceAmountLabel(i), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                  Text(formatChetrum(i.amount), style: const TextStyle(fontFamily: displayFont, fontSize: 22, fontWeight: FontWeight.w900)),
                ],
              ),
            ),
            if (i.isVoided)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('Voided: nothing to pay', style: TextStyle(color: _red, fontWeight: FontWeight.w800)),
              ),
            if (i.isOpen && from.howToPay != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(10)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('How to pay', style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(from.howToPay!, style: const TextStyle(color: _ink, height: 1.45)),
                    Text('Please write ${i.number} with your payment.', style: small),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (from.invoiceNote != null) Text(from.invoiceNote!, textAlign: TextAlign.center, style: small),
            const Text('Thank you!  ·  Health Pro', textAlign: TextAlign.center, style: small),
          ],
        ),
      ),
    );
  }
}

/// The team's view of an invoice: its paper, and under it (in the app's
/// colours, as they aren't part of the invoice) who made it, when it was
/// sent and, for a voided one, who voided it and why.
class InvoiceLines extends StatelessWidget {
  final SubscriptionInvoice invoice;

  /// Who Health Pro is, for the paper's head.
  final BillingSettings from;

  /// The team sees who made it, when it went out and why a voided one was.
  final bool forTeam;

  const InvoiceLines({super.key, required this.invoice, this.from = const BillingSettings(), this.forTeam = false});

  @override
  Widget build(BuildContext context) {
    final i = invoice;
    final paper = InvoicePaper(invoice: i, from: from);
    if (!forTeam) return paper;
    final brand = context.brand;
    Widget line(String name, String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 118, child: Text(name, style: TextStyle(color: brand.muted))),
              Expanded(child: Text(text, style: TextStyle(color: brand.ink, fontWeight: FontWeight.w500))),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        paper,
        const SizedBox(height: 10),
        if (i.isVoided)
          line('Voided',
              '${i.voidedByName == null ? '' : 'by ${i.voidedByName} '}on ${formatMoment(i.voidedAt!)}${i.voidReason == null ? '' : ': ${i.voidReason}'}'),
        line('Made', [if (i.createdAt != null) formatMoment(i.createdAt!), if (i.createdByName != null) 'by ${i.createdByName}'].join(' ')),
        line('Sent', i.sentCount == 0 ? 'Not yet' : '${formatMoment(i.sentAt!)}${i.sentCount > 1 ? ' (${i.sentCount} times)' : ''}'),
      ],
    );
  }
}
