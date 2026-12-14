import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../utils/bhutan_time.dart';
import '../utils/formatters.dart';
import '../widgets/print_logo.dart';
import 'invoice_print.dart';
import 'organisation_billing.dart';
import 'subscription_income.dart';

/// An invoice as a PDF on one A4 page, to download, print or send, laid out
/// as a receipt is (and as its paper in the app and its print page): Health
/// Pro's logo and how it stands, the number and date in a ruled bar, a line
/// each, the amount under a heavy rule, and how to pay while it's open.
Future<Uint8List> invoicePdf(SubscriptionInvoice invoice, BillingSettings from) async {
  final fonts = await _fonts();
  final logo = await PrintLogo.png();
  final doc = pw.Document(
    title: 'Invoice ${invoice.number}',
    author: from.issuerName,
    theme: fonts == null ? null : pw.ThemeData.withFont(base: fonts.$1, bold: fonts.$2),
  );
  doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(48), build: (_) => _page(invoice, from, logo)));
  return doc.save();
}

/// The file's name: 'Health Pro invoice INV-0007 Peak Fitness.pdf'.
String invoiceFileName(SubscriptionInvoice invoice) =>
    'Health Pro invoice ${invoice.number} ${invoice.organisationName}'.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ').trim();

/// The app's typeface, when it can be read (not in plain tests); else the PDF's own.
Future<(pw.Font, pw.Font)?> _fonts() async {
  try {
    final regular = await rootBundle.load('packages/health_pro_core/assets/fonts/PlusJakartaSans-Regular.ttf');
    final bold = await rootBundle.load('packages/health_pro_core/assets/fonts/PlusJakartaSans-Bold.ttf');
    return (pw.Font.ttf(regular), pw.Font.ttf(bold));
  } catch (_) {
    return null;
  }
}

const _ink = PdfColor.fromInt(invoiceInk);
const _muted = PdfColor.fromInt(invoiceMuted);
const _line = PdfColor.fromInt(invoiceRule);
const _soft = PdfColor.fromInt(invoiceSoft);
const _red = PdfColor.fromInt(invoiceRed);

pw.Widget _page(SubscriptionInvoice i, BillingSettings from, Uint8List? logo) {
  final status = i.statusOn(BhutanTime.today());
  final statusColor = PdfColor.fromInt(invoiceStatusArgb(status));
  final contact = issuerLines(from).join(' · ');
  const label = pw.TextStyle(fontSize: 11, color: _muted, lineSpacing: 2);
  pw.Widget line(String name, String value, int? argb) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 4),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(width: 130, child: pw.Text(name, style: label)),
            pw.Expanded(
              child: pw.Text(value,
                  style: pw.TextStyle(fontSize: 11, color: argb == null ? _ink : PdfColor.fromInt(argb), fontWeight: pw.FontWeight.bold, lineSpacing: 2)),
            ),
          ],
        ),
      );
  final groups = invoicePaperLines(i);

  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      // Health Pro's logo heads it, as on a receipt; how it stands beside it.
      pw.Row(
        children: [
          pw.Expanded(
            child: logo != null
                // HealthProLogo.aspectRatio.
                ? pw.Align(alignment: pw.Alignment.centerLeft, child: pw.Image(pw.MemoryImage(logo), height: 34, width: 34 * 1169 / 375))
                : pw.Text('Health Pro', style: pw.TextStyle(fontSize: 20, color: _ink, fontWeight: pw.FontWeight.bold)),
          ),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: statusColor, width: 1.2), borderRadius: pw.BorderRadius.circular(12)),
            child: pw.Text(status.label, style: pw.TextStyle(fontSize: 10.5, color: statusColor, fontWeight: pw.FontWeight.bold)),
          ),
        ],
      ),
      if (from.issuerName != 'Health Pro') ...[
        pw.SizedBox(height: 12),
        pw.Text(from.issuerName, style: pw.TextStyle(fontSize: 17, color: _ink, fontWeight: pw.FontWeight.bold)),
      ],
      if (contact.isNotEmpty) ...[
        pw.SizedBox(height: 6),
        pw.Text(contact, style: const pw.TextStyle(fontSize: 9.5, color: _muted, lineSpacing: 2)),
      ],
      pw.SizedBox(height: 16),
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 8),
        decoration: const pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: _ink, width: 2), bottom: pw.BorderSide(color: _line)),
        ),
        child: pw.Row(children: [
          pw.Expanded(
            child: pw.Text('INVOICE ${i.number}', style: pw.TextStyle(fontSize: 12, color: _ink, fontWeight: pw.FontWeight.bold, letterSpacing: 0.4)),
          ),
          pw.Text(formatDate(i.issuedOn), style: const pw.TextStyle(fontSize: 10.5, color: _muted)),
        ]),
      ),
      pw.SizedBox(height: 8),
      for (final (n, g) in groups.indexed) ...[
        if (n > 0) pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 6), child: pw.Divider(height: 1, thickness: 0.8, color: _line)),
        for (final (name, value, argb) in g) line(name, value, argb),
      ],
      pw.SizedBox(height: 8),
      pw.Container(
        padding: const pw.EdgeInsets.only(top: 10),
        decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _ink, width: 2))),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Expanded(child: pw.Text(invoiceAmountLabel(i), style: pw.TextStyle(fontSize: 14, color: _ink, fontWeight: pw.FontWeight.bold))),
            pw.Text(formatChetrum(i.amount), style: pw.TextStyle(fontSize: 20, color: _ink, fontWeight: pw.FontWeight.bold)),
          ],
        ),
      ),
      if (i.isVoided)
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 6),
          child: pw.Text('Voided: nothing to pay', style: pw.TextStyle(fontSize: 11, color: _red, fontWeight: pw.FontWeight.bold)),
        ),
      if (i.isOpen && from.howToPay != null) ...[
        pw.SizedBox(height: 16),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: pw.BoxDecoration(color: _soft, borderRadius: pw.BorderRadius.circular(8)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('How to pay', style: pw.TextStyle(fontSize: 11, color: _ink, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 3),
            pw.Text(from.howToPay!, style: const pw.TextStyle(fontSize: 11, color: _ink, lineSpacing: 2)),
            pw.SizedBox(height: 3),
            pw.Text('Please write ${i.number} with your payment.', style: const pw.TextStyle(fontSize: 9.5, color: _muted)),
          ]),
        ),
      ],
      pw.SizedBox(height: 20),
      if (from.invoiceNote != null)
        pw.Text(from.invoiceNote!, textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 9.5, color: _muted, lineSpacing: 2)),
      pw.Text('Thank you! · Health Pro', textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 9.5, color: _muted)),
    ],
  );
}
