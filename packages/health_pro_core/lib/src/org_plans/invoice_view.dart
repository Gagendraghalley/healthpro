import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../utils/bhutan_time.dart';
import '../utils/formatters.dart';
import '../utils/launch.dart';
import '../widgets/feedback.dart';
import '../widgets/logo.dart';
import '../widgets/print_logo.dart';
import '../widgets/receipt_printer.dart';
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
    return AlertDialog(
      contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      content: SizedBox(width: 640, child: SingleChildScrollView(child: InvoicePaper(invoice: invoice, from: from))),
      actionsOverflowButtonSpacing: 8,
      actions: [
        ...invoiceShareButtons(context, invoice, from, whatsAppTo: whatsAppTo),
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
      ],
    );
  }
}

/// Print, the PDF and WhatsApp for [invoice], as buttons in a row.
List<Widget> invoiceShareButtons(BuildContext context, SubscriptionInvoice invoice, BillingSettings from, {String? whatsAppTo}) {
  final message = invoiceMessage(invoice, from);
  return [
    PrintReceiptButton(receipt: () => invoicePrinted(invoice, from), pageHtml: () => invoiceHtml(invoice, from)),
    _PdfButton(invoice: invoice, from: from),
    TextButton.icon(
      onPressed: () => whatsAppTo == null ? shareOnWhatsApp(context, message) : openWhatsApp(context, whatsAppTo, message: message),
      icon: const Icon(Icons.chat_outlined, size: 18),
      label: Text(whatsAppTo == null ? 'Share on WhatsApp' : 'Send on WhatsApp'),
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
  Widget build(BuildContext context) => TextButton.icon(
        onPressed: _busy
            ? null
            : () async {
                setState(() => _busy = true);
                await downloadInvoice(context, widget.invoice, widget.from);
                if (mounted) setState(() => _busy = false);
              },
        icon: Icon(kIsWeb ? Icons.picture_as_pdf_outlined : Icons.ios_share_rounded, size: 18),
        label: Text(kIsWeb ? 'Download PDF' : 'Share PDF'),
      );
}

/// The invoice as paper, laid out as its PDF: always white with dark ink,
/// whatever the app's theme. Health Pro's details and the invoice's number
/// and dates; who it's billed to and what's left to pay; the plan as its
/// line; the totals, with Paid or Voided stamped beside them; how to pay.
class InvoicePaper extends StatelessWidget {
  final SubscriptionInvoice invoice;
  final BillingSettings from;

  const InvoicePaper({super.key, required this.invoice, required this.from});

  static const _ink = Color(0xFF14261C);
  static const _muted = Color(0xFF6B7280);
  static const _line = Color(0xFFE5E7EB);
  static const _soft = Color(0xFFF6F8F6);
  static const _green = Color(0xFF1B8A4B);
  static const _red = Color(0xFFC62828);
  static const _amber = Color(0xFFB7791F);

  @override
  Widget build(BuildContext context) {
    final i = invoice;
    final today = BhutanTime.today();
    final status = i.statusOn(today);
    final balance = i.isOpen ? i.amount : 0;
    final statusColor = switch (status) {
      InvoiceStatus.paid => _green,
      InvoiceStatus.voided => _red,
      InvoiceStatus.overdue => _red,
      InvoiceStatus.open => _amber,
    };
    const label = TextStyle(color: _muted, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.9);
    const small = TextStyle(color: _muted, fontSize: 12, height: 1.45);
    Widget fact(String name, String value) => Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(width: 82, child: Text(name, style: small)),
            Text(value, style: const TextStyle(color: _ink, fontSize: 12.5, fontWeight: FontWeight.w700)),
          ]),
        );
    Widget total(String name, String value, {bool grand = false}) => Padding(
          padding: EdgeInsets.only(top: grand ? 10 : 4),
          child: Row(children: [
            Expanded(child: Text(name, style: grand ? const TextStyle(color: _ink, fontSize: 15, fontWeight: FontWeight.w800) : small)),
            Text(value,
                style: TextStyle(color: _ink, fontSize: grand ? 17 : 13, fontWeight: grand ? FontWeight.w900 : FontWeight.w600)),
          ]),
        );

    return LayoutBuilder(builder: (context, c) {
      final narrow = c.maxWidth < 460;
      final issuer = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const HealthProLogo(height: 46, onDark: false),
          const SizedBox(height: 8),
          if (from.issuerName != 'Health Pro')
            Text(from.issuerName, style: const TextStyle(color: _ink, fontSize: 14, fontWeight: FontWeight.w800)),
          for (final l in issuerLines(from)) Text(l, style: small),
        ],
      );
      final heading = Column(
        crossAxisAlignment: narrow ? CrossAxisAlignment.start : CrossAxisAlignment.end,
        children: [
          const Text('INVOICE', style: TextStyle(color: _ink, fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 3)),
          const SizedBox(height: 6),
          fact('Invoice No.', i.number),
          fact('Date', formatDate(i.issuedOn)),
          fact('Due date', formatDate(i.dueOn)),
        ],
      );
      final billedTo = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('BILLED TO', style: label),
          const SizedBox(height: 4),
          Text(i.organisationName, style: const TextStyle(color: _ink, fontSize: 15, fontWeight: FontWeight.w800)),
          for (final l in [if (i.billToName != i.organisationName) i.billToName, i.billToEmail, if (i.billToPhone != null) formatPhone(i.billToPhone!)])
            if (l != null) Text(l, style: small),
        ],
      );
      final due = Column(
        crossAxisAlignment: narrow ? CrossAxisAlignment.start : CrossAxisAlignment.end,
        children: [
          Text(i.isOpen ? 'AMOUNT DUE' : 'BALANCE', style: label),
          const SizedBox(height: 4),
          Text(formatChetrum(balance), style: const TextStyle(color: _green, fontSize: 21, fontWeight: FontWeight.w900)),
          Text(invoiceStatusLine(i, today),
              textAlign: narrow ? TextAlign.start : TextAlign.end, style: small.copyWith(color: statusColor, fontWeight: FontWeight.w600)),
        ],
      );
      final stamp = switch (status) {
        InvoiceStatus.paid => ('PAID', _green),
        InvoiceStatus.voided => ('VOIDED', _red),
        _ => null,
      };
      final totals = Column(
        children: [
          total('Subtotal', formatChetrum(i.amount)),
          if (!i.isOpen) total(invoiceStatusLine(i, today), '− ${formatChetrum(i.amount)}'),
          const SizedBox(height: 8),
          const Divider(height: 1, thickness: 2, color: _ink),
          total('Balance due', formatChetrum(balance), grand: true),
        ],
      );

      return Container(
        padding: EdgeInsets.all(narrow ? 18 : 28),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: _line)),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: _ink, fontSize: 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (narrow) ...[issuer, const SizedBox(height: 16), heading]
              else Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: issuer), const SizedBox(width: 24), heading]),
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: _soft, borderRadius: BorderRadius.circular(10)),
                child: narrow
                    ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [billedTo, const SizedBox(height: 14), due])
                    : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(flex: 3, child: billedTo),
                        const SizedBox(width: 16),
                        Expanded(flex: 2, child: due),
                      ]),
              ),
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.only(bottom: 8),
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _line))),
                child: const Row(children: [Expanded(child: Text('DESCRIPTION', style: label)), Text('AMOUNT', style: label)]),
              ),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _line))),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Health Pro subscription: ${i.description}', style: const TextStyle(color: _ink, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(i.coversLabel, style: small),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  Text(formatChetrum(i.amount), style: const TextStyle(color: _ink, fontWeight: FontWeight.w700)),
                ]),
              ),
              const SizedBox(height: 6),
              if (narrow) ...[
                if (stamp != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Align(alignment: Alignment.centerLeft, child: _Stamp(stamp.$1, stamp.$2)),
                  ),
                totals,
              ] else
                Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  Expanded(child: stamp == null ? const SizedBox() : Center(child: _Stamp(stamp.$1, stamp.$2))),
                  SizedBox(width: 290, child: totals),
                ]),
              if (i.isOpen && from.howToPay != null) ...[
                const SizedBox(height: 22),
                const Text('HOW TO PAY', style: label),
                const SizedBox(height: 4),
                Text(from.howToPay!, style: const TextStyle(color: _ink, height: 1.45)),
                Text('Please write ${i.number} with your payment.', style: small),
              ],
              if (i.note != null) ...[
                const SizedBox(height: 18),
                const Text('NOTE', style: label),
                const SizedBox(height: 4),
                Text(i.note!, style: const TextStyle(color: _ink, height: 1.45)),
              ],
              const SizedBox(height: 22),
              const Divider(height: 1, color: _line),
              const SizedBox(height: 10),
              if (from.invoiceNote != null) Text(from.invoiceNote!, style: small),
              Text('${from.issuerName} · ${i.number} · Made with Health Pro', style: small.copyWith(fontSize: 11)),
            ],
          ),
        ),
      );
    });
  }
}

/// PAID or VOIDED, as a rubber stamp.
class _Stamp extends StatelessWidget {
  final String text;
  final Color color;

  const _Stamp(this.text, this.color);

  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: -0.22,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          decoration: BoxDecoration(border: Border.all(color: color, width: 2.5), borderRadius: BorderRadius.circular(6)),
          child: Text(text, style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 4)),
        ),
      );
}
