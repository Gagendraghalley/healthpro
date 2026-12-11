import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../widgets/print_logo.dart';
import 'organisation_billing.dart';
import 'subscription_income.dart';

/// An invoice as a PDF on one A4 page, to download, print or send: who it's
/// from (the invoice details) and to, what it's for, the amount, when it's
/// due, how to pay, and Paid or Voided across it when it is. The Health
/// Pro logo heads it.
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

final _longDay = DateFormat('d MMMM yyyy', 'en_US');

const _green = PdfColor.fromInt(0xFF1B8A4B);
const _ink = PdfColor.fromInt(0xFF14261C);
const _muted = PdfColor.fromInt(0xFF6B7280);
const _line = PdfColor.fromInt(0xFFE5E7EB);
const _paper = PdfColor.fromInt(0xFFF6F8F6);
const _red = PdfColor.fromInt(0xFFC62828);

pw.Widget _page(SubscriptionInvoice i, BillingSettings from, Uint8List? logo) {
  final covers = i.periodEnd == null
      ? 'One time, from ${_longDay.format(i.periodStart)}'
      : '${_longDay.format(i.periodStart)} to ${_longDay.format(i.periodEnd!)}';
  final stamp = i.isVoided ? ('VOIDED', _red) : (i.isPaid ? ('PAID', _green) : null);
  pw.Widget label(String text) =>
      pw.Text(text.toUpperCase(), style: const pw.TextStyle(fontSize: 8.5, color: _muted, letterSpacing: 0.8));
  pw.Widget lines(List<String?> parts, {double size = 10.5}) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          for (final p in parts)
            if (p != null && p.trim().isNotEmpty) pw.Text(p.trim(), style: pw.TextStyle(fontSize: size, color: _ink, lineSpacing: 2)),
        ],
      );
  pw.Widget fact(String name, String value) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 4),
        child: pw.Row(children: [
          pw.SizedBox(width: 70, child: pw.Text(name, style: const pw.TextStyle(fontSize: 10, color: _muted))),
          pw.Text(value, style: pw.TextStyle(fontSize: 10, color: _ink, fontWeight: pw.FontWeight.bold)),
        ]),
      );

  return pw.Stack(children: [
    pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                if (logo != null) ...[
                  // HealthProLogo.aspectRatio.
                  pw.Image(pw.MemoryImage(logo), height: 42, width: 42 * 1169 / 375),
                  pw.SizedBox(height: 8),
                ],
                if (logo == null || from.issuerName != 'Health Pro')
                  pw.Text(from.issuerName,
                      style: pw.TextStyle(fontSize: logo == null ? 20 : 12, color: logo == null ? _green : _ink, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 6),
                lines([from.issuerAddress, from.issuerEmail, from.issuerPhone, if (from.taxNumber != null) 'TPN ${from.taxNumber}'],
                    size: 9.5),
              ]),
            ),
            pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Text('INVOICE', style: pw.TextStyle(fontSize: 22, color: _ink, fontWeight: pw.FontWeight.bold, letterSpacing: 2)),
              pw.SizedBox(height: 8),
              fact('Number', i.number),
              fact('Date', _longDay.format(i.issuedOn)),
              fact('Due', _longDay.format(i.dueOn)),
            ]),
          ],
        ),
        pw.SizedBox(height: 28),
        pw.Container(
          padding: const pw.EdgeInsets.all(14),
          decoration: pw.BoxDecoration(color: _paper, borderRadius: pw.BorderRadius.circular(8)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            label('Billed to'),
            pw.SizedBox(height: 4),
            pw.Text(i.organisationName, style: pw.TextStyle(fontSize: 13, color: _ink, fontWeight: pw.FontWeight.bold)),
            lines([if (i.billToName != i.organisationName) i.billToName, i.billToEmail, i.billToPhone]),
          ]),
        ),
        pw.SizedBox(height: 24),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 8),
          decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _line))),
          child: pw.Row(children: [pw.Expanded(child: label('Description')), label('Amount')]),
        ),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 12),
          decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _line))),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text('Health Pro subscription: ${i.description}', style: pw.TextStyle(fontSize: 11, color: _ink, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 3),
                pw.Text(covers, style: const pw.TextStyle(fontSize: 10, color: _muted)),
              ]),
            ),
            pw.Text(formatChetrum(i.amount), style: pw.TextStyle(fontSize: 11, color: _ink, fontWeight: pw.FontWeight.bold)),
          ]),
        ),
        pw.SizedBox(height: 10),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
          pw.Text('Total due  ', style: const pw.TextStyle(fontSize: 11, color: _muted)),
          pw.Text(formatChetrum(i.amount), style: pw.TextStyle(fontSize: 16, color: _green, fontWeight: pw.FontWeight.bold)),
        ]),
        if (i.isPaid && i.paidOn != null)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 4),
            child: pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Text('Paid on ${_longDay.format(i.paidOn!)}${i.receiptNumber == null ? '' : ', receipt ${i.receiptNumber}'}',
                  style: const pw.TextStyle(fontSize: 10, color: _green)),
            ),
          ),
        pw.SizedBox(height: 28),
        if (from.howToPay != null && !i.isVoided) ...[
          label('How to pay'),
          pw.SizedBox(height: 4),
          lines([from.howToPay]),
          pw.SizedBox(height: 4),
          pw.Text('Please write ${i.number} with your payment.', style: const pw.TextStyle(fontSize: 9.5, color: _muted)),
          pw.SizedBox(height: 18),
        ],
        if (i.note != null) ...[
          label('Note'),
          pw.SizedBox(height: 4),
          lines([i.note]),
          pw.SizedBox(height: 18),
        ],
        pw.Spacer(),
        if (from.invoiceNote != null)
          pw.Text(from.invoiceNote!, style: const pw.TextStyle(fontSize: 9.5, color: _muted)),
        pw.SizedBox(height: 6),
        pw.Text('${from.issuerName} · ${i.number} · Made with Health Pro', style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
      ],
    ),
    if (stamp != null)
      pw.Positioned(
        right: 0,
        top: 150,
        child: pw.Transform.rotate(
          angle: -0.35,
          child: pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: stamp.$2, width: 2.5), borderRadius: pw.BorderRadius.circular(6)),
            child: pw.Text(stamp.$1, style: pw.TextStyle(fontSize: 26, color: stamp.$2, fontWeight: pw.FontWeight.bold, letterSpacing: 3)),
          ),
        ),
      ),
  ]);
}
