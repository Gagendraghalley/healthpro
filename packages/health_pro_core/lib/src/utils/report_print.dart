import 'package:flutter/material.dart';

import '../widgets/feedback.dart';
import '../widgets/print_logo.dart';
import 'bhutan_time.dart';
import 'formatters.dart';
import 'friendly_error.dart';
import 'receipt_print.dart';
import 'print_stub.dart' if (dart.library.js_interop) 'print_web.dart';

String _esc(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

/// An A4 page to print: Health Pro's logo, the organisation and [title] in a
/// ruled bar, [details] (label, value), and [tables] (headings, rows; the
/// last row of a table with [footer] is its total), black on white.
String reportHtml({
  required String organisation,
  required String title,
  String? subtitle,
  List<(String, String)> details = const [],
  List<({String? heading, List<String> columns, List<List<String>> rows, bool footer, Set<int> numeric})> tables = const [],
  String? note,
  List<String> signatures = const [],
}) {
  final out = StringBuffer()
    ..write('<!DOCTYPE html><html><head><meta charset="utf-8"><title>${_esc(title)}</title><style>'
        '@page{size:A4;margin:14mm}body{font-family:Helvetica,Arial,sans-serif;color:#000;font-size:10.5pt;margin:0}'
        '.top{display:flex;justify-content:space-between;align-items:flex-end;border-bottom:2px solid #000;padding-bottom:6px}'
        '.org{font-size:15pt;font-weight:700}.sub{color:#333;margin-top:2px}'
        '.bar{margin:12px 0;padding:6px 0;border-top:1px solid #000;border-bottom:1px solid #000;display:flex;'
        'justify-content:space-between;font-weight:700;letter-spacing:.5px}'
        'dl{display:grid;grid-template-columns:auto 1fr auto 1fr;gap:3px 14px;margin:0 0 12px}dt{color:#333}dd{margin:0;font-weight:600}'
        'h3{font-size:11pt;margin:16px 0 6px}table{width:100%;border-collapse:collapse}'
        'th{text-align:left;border-bottom:1px solid #000;padding:5px 4px;font-size:9.5pt}td{padding:4px;border-bottom:1px solid #ddd;'
        'vertical-align:top}.n{text-align:right;white-space:nowrap}tr.total td{border-top:2px solid #000;border-bottom:none;font-weight:700}'
        '.note{margin-top:14px;color:#333}.foot{margin-top:22px;color:#555;font-size:8.5pt;text-align:center}'
        '.sign{display:flex;gap:28px;margin-top:64px}.sign div{flex:1;border-top:1px solid #000;padding-top:4px;color:#333}'
        '</style></head><body>')
    ..write('<div class="top"><div><div class="org">${_esc(organisation)}</div>')
    ..write(subtitle == null ? '' : '<div class="sub">${_esc(subtitle)}</div>')
    ..write('</div>${printLogoImg(heightMm: 11)}</div>')
    ..write('<div class="bar"><span>${_esc(title.toUpperCase())}</span><span>${_esc(formatDate(BhutanTime.today()))}</span></div>');
  if (details.isNotEmpty) {
    out.write('<dl>');
    for (final (k, v) in details) {
      out.write('<dt>${_esc(k)}</dt><dd>${_esc(v)}</dd>');
    }
    out.write('</dl>');
  }
  for (final t in tables) {
    if (t.heading != null) out.write('<h3>${_esc(t.heading!)}</h3>');
    out.write('<table><thead><tr>');
    for (var c = 0; c < t.columns.length; c++) {
      out.write('<th${t.numeric.contains(c) ? ' class="n"' : ''}>${_esc(t.columns[c])}</th>');
    }
    out.write('</tr></thead><tbody>');
    for (var r = 0; r < t.rows.length; r++) {
      final total = t.footer && r == t.rows.length - 1;
      out.write(total ? '<tr class="total">' : '<tr>');
      for (var c = 0; c < t.rows[r].length; c++) {
        out.write('<td${t.numeric.contains(c) ? ' class="n"' : ''}>${_esc(t.rows[r][c])}</td>');
      }
      out.write('</tr>');
    }
    out.write('</tbody></table>');
  }
  if (note != null) out.write('<p class="note">${_esc(note)}</p>');
  if (signatures.isNotEmpty) out.write('<div class="sign">${[for (final s in signatures) '<div>${_esc(s)}</div>'].join()}</div>');
  out.write('<div class="foot">Printed from Health Pro</div></body></html>');
  return out.toString();
}

/// Prints the page [html] makes (once Health Pro's logo is read) through
/// the browser's print window (the website only); says what went wrong
/// otherwise.
Future<void> printReport(BuildContext context, String Function() html) async {
  if (!PagePrinter.available) {
    showFeedback(context, 'Printing is on the website. Export to Excel here instead.', problem: true);
    return;
  }
  await PrintLogo.load();
  if (!context.mounted) return;
  try {
    PagePrinter.printHtml(html());
  } catch (e) {
    showFeedback(context, friendlyError(e), problem: true);
  }
}
