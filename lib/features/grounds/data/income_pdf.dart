import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../core/utils/price_utils.dart';
import '../../../shared/models/ground_booking.dart';
import '../../../shared/models/income.dart';

/// An income report as a PDF to download (Income -> Download PDF): the
/// ground and its period, what was collected and what isn't paid yet, then
/// a table of each day or month (a week, a month, a year) or each booking (a
/// day), as the screen lists them. In the app's own font, so 'Nu.', '–' and
/// '·' print as they show on screen.
class IncomePdf {
  static final _ink = PdfColor.fromInt(AppColors.ink.toARGB32());
  static final _muted = PdfColor.fromInt(AppColors.muted.toARGB32());
  static final _line = PdfColor.fromInt(AppColors.line.toARGB32());
  static final _peach = PdfColor.fromInt(AppColors.peach.toARGB32());

  /// The table's heading row.
  static List<String> headers(IncomeReport report) => switch (report.period.brokenInto) {
        null => const [AppStrings.whenLabel, AppStrings.bookedByLabel, AppStrings.paymentTitle, AppStrings.priceLabel],
        final parts => [
            AppStrings.incomePeriodLabel(parts),
            AppStrings.paidBookings,
            AppStrings.collected,
            AppStrings.notPaidYetLabel,
          ],
      };

  /// The table's rows: a day's [bookings] that count, or each part of the
  /// report ([IncomeReport.breakdown]) and then the total. None when there
  /// is nothing to list.
  static List<List<String>> rows(IncomeReport report, List<GroundBooking> bookings) {
    if (report.period == IncomePeriod.daily) {
      return [
        for (final b in bookings)
          if (b.countsAsIncome)
            [
              AppStrings.hoursRange(b.weeklyTime.startHour, b.weeklyTime.endHour),
              AppStrings.bookerAndTeam(b.contactName, b.teamName),
              [AppStrings.paymentStatusLabel(b.paymentStatus), if (b.isPhone) AppStrings.byPhone].join(' · '),
              PriceUtils.nu(b.priceNu),
            ],
      ];
    }
    final parts = report.breakdown;
    if (parts.isEmpty) return const [];
    final byMonth = report.period.brokenInto == IncomePeriod.monthly;
    List<String> row(String label, Income income) =>
        [label, '${income.paidCount}', PriceUtils.nu(income.collectedNu), PriceUtils.nu(income.unpaidNu)];
    return [
      for (final part in parts)
        row(byMonth ? AppStrings.monthName(part.start) : AppStrings.dayLabel(part.start), part.income),
      row(AppStrings.total, report.total),
    ];
  }

  /// The PDF of [report] at [venueName]; a day's report lists its [bookings].
  static Future<Uint8List> build({
    required String venueName,
    required IncomeReport report,
    List<GroundBooking> bookings = const [],
    DateTime? now,
  }) async {
    final doc = pw.Document(
      title: '$venueName ${AppStrings.incomeReport}'.trim(),
      author: AppStrings.appName,
      creator: AppStrings.appName,
      theme: _fonts ?? await preloadFonts(),
    );
    final total = report.total;
    final rows = IncomePdf.rows(report, bookings);
    final small = pw.TextStyle(color: _muted, fontSize: 9);

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      footer: (context) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 12),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(AppStrings.reportMadeOn(BhutanTime.today(now: now)), style: small),
            pw.Text(AppStrings.pageOf(context.pageNumber, context.pagesCount), style: small),
          ],
        ),
      ),
      build: (context) => [
        if (venueName.isNotEmpty)
          pw.Text(venueName, style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: _ink)),
        pw.SizedBox(height: 2),
        pw.Text(
          '${AppStrings.incomeReport} · ${AppStrings.incomeDates(report.period, report.start, report.lastDay)}',
          style: pw.TextStyle(fontSize: 12, color: _muted),
        ),
        pw.SizedBox(height: 20),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            _figure(AppStrings.collected, PriceUtils.nu(total.collectedNu), size: 26),
            _figure(AppStrings.paidBookings, '${total.paidCount}'),
            _figure(AppStrings.notPaidYet(total.unpaidCount), PriceUtils.nu(total.unpaidNu)),
          ],
        ),
        pw.SizedBox(height: 24),
        if (rows.isEmpty)
          pw.Text(report.period == IncomePeriod.daily ? AppStrings.noIncomeBookings : AppStrings.noIncomeDays,
              style: pw.TextStyle(color: _muted))
        else
          report.period == IncomePeriod.daily
              ? _table(IncomePdf.headers(report), rows, wide: 1, totalLast: false) // who booked
              : _table(IncomePdf.headers(report), rows, wide: 0, totalLast: true),
        pw.SizedBox(height: 16),
        pw.Text(AppStrings.incomeHint, style: small),
      ],
    ));
    return doc.save();
  }

  static pw.ThemeData? _fonts;

  /// The app's bundled fonts (pubspec.yaml), read once for every PDF after.
  static Future<pw.ThemeData> preloadFonts() async {
    if (_fonts case final fonts?) return fonts;
    Future<pw.Font> font(String weight) async =>
        pw.Font.ttf(await rootBundle.load('assets/fonts/PlusJakartaSans-$weight.ttf'));
    return _fonts = pw.ThemeData.withFont(base: await font('Regular'), bold: await font('Bold'));
  }

  static pw.Widget _figure(String label, String value, {double size = 15}) => pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(label, style: pw.TextStyle(fontSize: 10, color: _muted)),
            pw.SizedBox(height: 2),
            pw.Text(value, style: pw.TextStyle(fontSize: size, fontWeight: pw.FontWeight.bold, color: _ink)),
          ],
        ),
      );

  /// Columns of amounts and counts line up on the right, the rest on the
  /// left; the [wide] one gets twice the room. [totalLast]: the last row is
  /// the total.
  static pw.Widget _table(List<String> headers, List<List<String>> rows,
      {required int wide, required bool totalLast}) {
    final right = [for (var i = 0; i < headers.length; i++) i > 0 && _isAmount(rows, i)];
    pw.Widget cell(String text, int column, {bool bold = false}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: pw.Text(
            text,
            textAlign: right[column] ? pw.TextAlign.right : pw.TextAlign.left,
            style: pw.TextStyle(fontSize: 10, color: _ink, fontWeight: bold ? pw.FontWeight.bold : null),
          ),
        );

    return pw.Table(
      columnWidths: {wide: const pw.FlexColumnWidth(2)},
      defaultColumnWidth: const pw.FlexColumnWidth(),
      border: pw.TableBorder(horizontalInside: pw.BorderSide(color: _line, width: 0.5)),
      children: [
        pw.TableRow(
          decoration: pw.BoxDecoration(color: _peach),
          repeat: true,
          children: [for (final (i, h) in headers.indexed) cell(h, i, bold: true)],
        ),
        for (final (r, row) in rows.indexed)
          pw.TableRow(
            children: [
              for (final (i, text) in row.indexed) cell(text, i, bold: totalLast && r == rows.length - 1),
            ],
          ),
      ],
    );
  }

  /// Every row's [column] is an amount or a count, so it lines up on the right.
  static bool _isAmount(List<List<String>> rows, int column) =>
      rows.every((row) => RegExp(r'^(Nu\. )?-?[\d,]+$').hasMatch(row[column]));
}
