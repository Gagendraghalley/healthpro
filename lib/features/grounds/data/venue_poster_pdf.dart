import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import 'income_pdf.dart';

/// A ground's poster to print and put up at the ground (an A4 page): the
/// Kuzu Help band, the ground's name and place, 'Book this ground online',
/// and a big QR code of [link], its page on the website, where players see
/// the free times and book. In the app's own font, as the income report.
class VenuePosterPdf {
  static final _ink = PdfColor.fromInt(AppColors.ink.toARGB32());
  static final _muted = PdfColor.fromInt(AppColors.muted.toARGB32());
  static final _maroon = PdfColor.fromInt(AppColors.maroon.toARGB32());
  static final _saffron = PdfColor.fromInt(AppColors.saffron.toARGB32());
  static final _orange = PdfColor.fromInt(AppColors.primaryDeep.toARGB32());
  static final _ivory = PdfColor.fromInt(AppColors.ivory.toARGB32());

  static Future<Uint8List> build({required String venueName, required String place, required String link}) async {
    final doc = pw.Document(
      title: AppStrings.posterFileName(venueName),
      author: AppStrings.appName,
      creator: AppStrings.appName,
      theme: await IncomePdf.preloadFonts(),
    );
    final logo = pw.MemoryImage((await rootBundle.load('assets/images/logo_mark.png')).buffer.asUint8List());

    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          // The band: the logo on ivory, and the name, over the dzong's maroon.
          pw.Container(
            padding: const pw.EdgeInsets.fromLTRB(40, 28, 40, 28),
            decoration: pw.BoxDecoration(
              color: _maroon,
              border: pw.Border(bottom: pw.BorderSide(color: _saffron, width: 8)),
            ),
            child: pw.Row(
              children: [
                pw.Container(
                  width: 56,
                  height: 56,
                  padding: const pw.EdgeInsets.all(4),
                  decoration: pw.BoxDecoration(color: _ivory, borderRadius: pw.BorderRadius.circular(12)),
                  child: pw.Image(logo),
                ),
                pw.SizedBox(width: 16),
                pw.Text(AppStrings.appName,
                    style: pw.TextStyle(color: _ivory, fontSize: 30, fontWeight: pw.FontWeight.bold)),
              ],
            ),
          ),
          pw.Expanded(
            child: pw.Padding(
              padding: const pw.EdgeInsets.fromLTRB(48, 36, 48, 32),
              child: pw.Column(
                children: [
                  pw.Text(venueName,
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(color: _ink, fontSize: 34, fontWeight: pw.FontWeight.bold)),
                  if (place.isNotEmpty) ...[
                    pw.SizedBox(height: 4),
                    pw.Text(place, textAlign: pw.TextAlign.center, style: pw.TextStyle(color: _muted, fontSize: 16)),
                  ],
                  pw.SizedBox(height: 28),
                  pw.Text(AppStrings.posterHeadline,
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(color: _orange, fontSize: 30, fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(height: 24),
                  pw.BarcodeWidget(
                      barcode: pw.Barcode.qrCode(), data: link, width: 270, height: 270, color: _ink, drawText: false),
                  pw.SizedBox(height: 20),
                  pw.Text(AppStrings.posterScan,
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(color: _ink, fontSize: 18, fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(height: 6),
                  pw.Text(link, textAlign: pw.TextAlign.center, style: pw.TextStyle(color: _muted, fontSize: 10)),
                  pw.Spacer(),
                  pw.Text(AppStrings.posterInApp(venueName),
                      textAlign: pw.TextAlign.center, style: pw.TextStyle(color: _muted, fontSize: 13)),
                ],
              ),
            ),
          ),
        ],
      ),
    ));
    return doc.save();
  }
}
