import 'bhutan_time.dart';
import 'formatters.dart';

/// The Health Pro logo as a `data:` URI, for every printed bill: a print
/// window is a blank page that can't load the app's pictures, so the logo
/// goes inside it. Read once by PrintLogo.load (widgets/print_logo.dart);
/// until then pages print without it.
String? printLogoUri;

/// The logo as an `<img>` [heightMm] tall (its width set too, so the page is
/// laid out before the picture loads: a roll's length is measured then); ''
/// until it's read. [thermal]: in greys, as a thermal printer prints it.
String printLogoImg({double heightMm = 12, bool thermal = false}) {
  final uri = printLogoUri;
  if (uri == null) return '';
  // HealthProLogo.aspectRatio.
  final width = (heightMm * 1169 / 375).toStringAsFixed(1);
  final grey = thermal ? 'filter: grayscale(1) contrast(1.4);' : '';
  return '<img class="logo" alt="Health Pro" src="$uri" style="height: ${heightMm}mm; width: ${width}mm; $grey">';
}

/// The printer this device prints receipts on: a normal printer (a page),
/// or a thermal receipt printer and the width of its roll. Each device keeps
/// its own (receiptPrinterProvider).
enum ReceiptPrinter {
  page('Normal printer', 'A4 or Letter paper: the receipt on a page', null),
  thermal58('Thermal printer, 58 mm', 'A small receipt roll: most Bluetooth printers', 58),
  thermal80('Thermal printer, 80 mm', 'A till roll: most USB counter printers', 80);

  const ReceiptPrinter(this.label, this.description, this.rollMm);

  final String label;
  final String description;

  /// The roll's width; null for a page.
  final int? rollMm;

  bool get isThermal => rollMm != null;

  /// What it is saved as on the device.
  String get value => name;

  /// The one saved as [value]; a normal printer for anything else.
  static ReceiptPrinter from(String? value) => values.firstWhere((p) => p.name == value, orElse: () => page);

  /// How wide it prints, in millimetres: a 58 mm roll prints 48, an 80 mm 72.
  int? get printMm => switch (rollMm) { 58 => 48, 80 => 72, _ => null };
}

/// One line sold, on a receipt.
typedef PrintedItem = ({String name, int quantity, int unitPrice});

/// A receipt as it prints, whatever printed it: the place and how to reach
/// it, its [title] and number and when, who and what for, the items sold,
/// the sums before the total, the total, how it was paid, a [note]
/// (refunded, voided) and the [footer].
class PrintedReceipt {
  final String place;
  final String? contact;
  final String title;

  /// The receipt's number alone: '000012'.
  final String number;

  /// What the number is: 'Receipt No.', 'Invoice No.'.
  final String numberLabel;
  final DateTime at;

  /// [at] prints with its time; a day alone (an invoice's date) without.
  final bool withTime;
  final String footer;
  final List<(String, String)> details;
  final List<PrintedItem> items;
  final List<(String, String)> sums;
  final String totalLabel;
  final int total;
  final List<(String, String)> payment;
  final String? note;

  const PrintedReceipt({
    required this.place,
    required this.number,
    required this.at,
    required this.total,
    this.contact,
    this.title = 'Receipt',
    this.numberLabel = 'Receipt No.',
    this.withTime = true,
    this.footer = 'Thank you! Please come again.',
    this.details = const [],
    this.items = const [],
    this.sums = const [],
    this.totalLabel = 'Total',
    this.payment = const [],
    this.note,
  });

  /// A receipt to see how the printer prints (the receipt printer's Print a
  /// test).
  factory PrintedReceipt.test(String place, DateTime at) => PrintedReceipt(
        place: place,
        title: 'Test print',
        number: 'TEST',
        at: at,
        details: const [('Printer', 'Working')],
        items: const [(name: 'Test line', quantity: 2, unitPrice: 50)],
        total: 100,
        note: 'Test print: no sale',
      );
}

/// [receipt] as a page of HTML for [printer], laid out as a till receipt:
/// the place, the receipt's number and date, an item table (Qty, Rate and
/// Amount; on a 58 mm roll the rate goes under the name), the sums, the
/// total between double rules, the payment and a thank-you. On a thermal
/// roll: black only, fixed type sizes, and a page exactly the roll's width
/// and the receipt's length, so the printer feeds no blank paper. On a page:
/// a card in the middle.
String receiptHtml(PrintedReceipt receipt, ReceiptPrinter printer) {
  String e(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
  String n(int amount) => formatNu(amount).replaceFirst('Nu. ', '');
  String rows(List<(String, String)> pairs) => [for (final (l, v) in pairs) '<tr><td>${e(l)}</td><td class="r">${e(v)}</td></tr>'].join();
  final r = receipt;
  final roll58 = printer.rollMm == 58;
  final items = [
    for (final i in r.items)
      roll58
          ? '<tr><td>${e(i.name)}<div class="rate">@ ${e(n(i.unitPrice))}</div></td><td class="q">${i.quantity}</td>'
              '<td class="r">${e(n(i.unitPrice * i.quantity))}</td></tr>'
          : '<tr><td>${e(i.name)}</td><td class="q">${i.quantity}</td><td class="r">${e(n(i.unitPrice))}</td>'
              '<td class="r">${e(n(i.unitPrice * i.quantity))}</td></tr>',
  ].join();
  final head = roll58
      ? '<tr><th>Item</th><th class="q">Qty</th><th class="r">Amount</th></tr>'
      : '<tr><th>Item</th><th class="q">Qty</th><th class="r">Rate</th><th class="r">Amount</th></tr>';
  final details = [
    (r.numberLabel, r.number),
    ('Date', r.withTime ? '${formatDate(BhutanTime.toBhutan(r.at))}, ${formatTime(r.at)}' : formatDate(r.at)),
    ...r.details,
  ];
  final logo = printLogoImg(heightMm: roll58 ? 9 : 11, thermal: printer.isThermal);
  final body = '''<div class="paper">
${logo.isEmpty ? '' : '<div class="c">$logo</div>'}
<div class="c"><div class="place">${e(r.place)}</div>${r.contact == null ? '' : '<div class="small">${e(r.contact!)}</div>'}</div>
<div class="title">${e(r.title.toUpperCase())}</div>
<table class="kv">${rows(details)}</table>
<div class="rule"></div>
${items.isEmpty ? '' : '<table class="items"><thead>$head</thead><tbody>$items</tbody></table><div class="rule"></div>'}
${r.sums.isEmpty ? '' : '<table class="kv">${rows(r.sums)}</table>'}
<div class="double"></div>
<table class="kv total"><tr><td>${e(r.totalLabel.toUpperCase())}</td><td class="r">${e(formatNu(r.total))}</td></tr></table>
<div class="double"></div>
${r.payment.isEmpty ? '' : '<table class="kv">${rows(r.payment)}</table><div class="rule"></div>'}
${r.note == null ? '' : '<div class="note">${e(r.note!.toUpperCase())}</div>'}
<div class="c foot">${e(r.footer)}<div class="small">Powered by Health Pro</div></div>
</div>''';
  final style = printer.isThermal
      ? '''
  @page { margin: 0; }
  html, body { margin: 0; padding: 0; background: #fff; }
  body { color: #000; font: 600 ${roll58 ? '8.5pt' : '10pt'}/1.3 Consolas, Menlo, "Lucida Console", "Courier New", monospace; }
  .paper { width: ${printer.printMm}mm; margin: 0 auto; padding: 3mm 0 8mm; }
  .place { font-size: 1.3em; font-weight: 800; }
  .title { border-top: 1px dashed #000; border-bottom: 1px dashed #000; }
  .rule { border-top: 1px dashed #000; margin: 1.5mm 0; }
  .double { border-top: 3px double #000; margin: 1.5mm 0; }
  .note { border: 1px solid #000; }'''
      : '''
  body { color: #0B1530; font: 14px/1.45 -apple-system, "Segoe UI", Roboto, Arial, sans-serif; margin: 0; }
  .paper { max-width: 420px; margin: 24px auto; padding: 24px 28px; border: 1px solid #D8DEE9; border-radius: 12px; }
  .place { font-size: 20px; font-weight: 800; }
  .small, .rate, th { color: #5B6478; font-weight: 400; }
  .title { border-top: 1px solid #D8DEE9; border-bottom: 1px solid #D8DEE9; color: #0B1530; }
  .rule { border-top: 1px dashed #B8C0CF; margin: 10px 0; }
  .double { border-top: 3px double #0B1530; margin: 8px 0; }
  .note { color: #C62828; border: 1px solid #C62828; border-radius: 6px; }
  @media print { .paper { border: none; margin: 0 auto; } }''';
  // A roll's page is as long as the receipt: measured once it is laid out, before the print window opens.
  final fit = printer.isThermal
      ? '''
<script>(function () {
  var mm = Math.ceil(document.querySelector('.paper').getBoundingClientRect().height * 25.4 / 96) + 2;
  var s = document.createElement('style');
  s.textContent = '@page { size: ${printer.rollMm}mm ' + mm + 'mm; margin: 0; }';
  document.head.appendChild(s);
})();</script>'''
      : '';
  return '''<!doctype html><html><head><meta charset="utf-8"><title>${e('${r.place} ${r.title.toLowerCase()} ${r.number}')}</title>
<style>$style
  * { -webkit-print-color-adjust: exact; print-color-adjust: exact; box-sizing: border-box; }
  .c { text-align: center; }
  .logo { display: inline-block; margin-bottom: 1.5mm; }
  .small { font-size: 0.85em; }
  .title { text-align: center; font-weight: 800; letter-spacing: 0.15em; margin: 2mm 0 1.5mm; padding: 1mm 0; }
  table { width: 100%; border-collapse: collapse; }
  td, th { padding: 0.4mm 0; vertical-align: top; text-align: left; }
  th { font-size: 0.85em; text-transform: uppercase; border-bottom: 1px dashed currentColor; padding-bottom: 0.8mm; }
  .kv td:first-child { white-space: nowrap; }
  .r { text-align: right; padding-left: 2mm; }
  .total .r, .items .r { white-space: nowrap; }
  .q { text-align: center; white-space: nowrap; width: 1%; padding: 0.4mm 1.5mm; }
  .items tbody tr:first-child td { padding-top: 1mm; }
  .rate { font-size: 0.85em; }
  .total td { font-size: 1.3em; font-weight: 800; }
  .note { text-align: center; font-weight: 800; padding: 1mm; margin: 2mm 0; }
  .foot { margin-top: 3mm; font-weight: 700; }
</style></head><body>
$body$fit
</body></html>''';
}
