import '../utils/bhutan_time.dart';
import '../utils/formatters.dart';
import '../utils/receipt_print.dart';
import 'organisation_billing.dart';
import 'subscription_income.dart';

/// An invoice to print or send, as the receipts are: a WhatsApp message, a
/// thermal roll, and an A4 page. The PDF is invoice_pdf.dart.

/// How [from] is reached, a line each: address, email, phone, TPN.
List<String> issuerLines(BillingSettings from) => [
      for (final l in [from.issuerAddress, from.issuerEmail, from.issuerPhone]) if (l != null) l,
      if (from.taxNumber != null) 'TPN ${from.taxNumber}',
    ];

/// An invoice's paper colours (ARGB), the receipt's: ink, muted text, rules,
/// the how-to-pay box; and green, red and blue for how an invoice stands.
const invoiceInk = 0xFF0B1530, invoiceMuted = 0xFF5B6478, invoiceRule = 0xFFD8DEE9, invoiceSoft = 0xFFF4F6FA;
const invoiceGreen = 0xFF1B8A4B, invoiceRed = 0xFFC62828, invoiceBlue = 0xFF1E5FB4;

/// Paid green, Overdue and Voided red, Open blue.
int invoiceStatusArgb(InvoiceStatus status) => switch (status) {
      InvoiceStatus.paid => invoiceGreen,
      InvoiceStatus.overdue || InvoiceStatus.voided => invoiceRed,
      InvoiceStatus.open => invoiceBlue,
    };

/// 'Amount due' while open, 'Amount paid' once paid, 'Amount' when voided.
String invoiceAmountLabel(SubscriptionInvoice i) => i.isPaid ? 'Amount paid' : (i.isOpen ? 'Amount due' : 'Amount');

/// A line on an invoice's paper: its name, its value, and its colour (ARGB) when it has one.
typedef InvoicePaperLine = (String, String, int?);

/// [invoice] on paper, as a receipt is: a line each, in two groups (what it's
/// for, when it's due and paid; who it's billed to) with a thin rule between.
/// The app's paper, the A4 page and the PDF all show these. Due by turns red
/// once overdue; Paid is green.
List<List<InvoicePaperLine>> invoicePaperLines(SubscriptionInvoice invoice) {
  final i = invoice;
  final overdue = i.statusOn(BhutanTime.today()) == InvoiceStatus.overdue;
  final paid = [if (i.paidOn != null) formatDate(i.paidOn!) else if (i.paidAt != null) formatMoment(i.paidAt!), if (i.receiptNumber != null) i.receiptNumber!];
  return [
    [
      ('For', i.description, null),
      ('Covers', i.coversLabel, null),
      ('Due by', formatDate(i.dueOn), overdue ? invoiceRed : null),
      if (i.isPaid) ('Paid', paid.isEmpty ? 'Yes' : paid.join(' · '), invoiceGreen),
    ],
    [
      ('Organisation', i.organisationId == null ? '${i.organisationName} (no longer on Health Pro)' : i.organisationName, null),
      if (i.billToName != null) ('Billed to', i.billToName!, null),
      if (i.billToEmail != null) ('Email', i.billToEmail!, null),
      if (i.billToPhone != null) ('Phone', formatPhone(i.billToPhone!), null),
      if (i.note != null) ('Note', i.note!, null),
    ],
  ];
}

/// 'Paid on 11 Dec 2026 · receipt HP-0001', 'Overdue since 18 Dec 2026',
/// 'Due by 18 Dec 2026', 'Voided: nothing to pay'.
String invoiceStatusLine(SubscriptionInvoice i, DateTime today) => switch (i.statusOn(today)) {
      InvoiceStatus.voided => 'Voided: nothing to pay',
      InvoiceStatus.paid => [
          'Paid',
          if (i.paidOn != null) 'on ${formatDate(i.paidOn!)}' else if (i.paidAt != null) 'on ${formatDate(BhutanTime.toBhutan(i.paidAt!))}',
          if (i.receiptNumber != null) '· receipt ${i.receiptNumber}',
        ].join(' '),
      InvoiceStatus.overdue => 'Overdue since ${formatDate(i.dueOn)}',
      InvoiceStatus.open => 'Due by ${formatDate(i.dueOn)}',
    };

/// [invoice] as a WhatsApp message.
String invoiceMessage(SubscriptionInvoice invoice, BillingSettings from) {
  final i = invoice;
  final pay = i.isOpen && from.howToPay != null;
  return [
    '*${from.issuerName}*',
    'Invoice ${i.number} · ${formatDate(i.issuedOn)}',
    '',
    'Billed to: ${i.organisationName}',
    'For: ${i.description}',
    'Covers: ${i.coversLabel}',
    'Amount: *${formatChetrum(i.amount)}*',
    'Status: ${invoiceStatusLine(i, BhutanTime.today())}',
    if (pay) ...['', 'How to pay: ${from.howToPay}', 'Please write ${i.number} with your payment.'],
    '',
    'Thank you for choosing Health Pro.',
  ].join('\n');
}

/// [invoice] on a thermal roll (the receipt printer): Health Pro's details,
/// the invoice's number and day, who it's billed to, the plan as its line,
/// the total, and paid (or how to pay). Invoices are whole Ngultrum, so the
/// roll prints them so.
PrintedReceipt invoicePrinted(SubscriptionInvoice invoice, BillingSettings from) {
  final i = invoice;
  final nu = (i.amount / 100).round();
  return PrintedReceipt(
    place: from.issuerName,
    contact: switch (issuerLines(from).join(' · ')) { '' => null, final c => c },
    title: 'Invoice',
    number: i.number,
    numberLabel: 'Invoice No.',
    at: i.issuedOn,
    withTime: false,
    details: [
      ('Billed to', i.organisationName),
      if (i.billToName != null && i.billToName != i.organisationName) ('Attention', i.billToName!),
      ('Due by', formatDate(i.dueOn)),
    ],
    items: [(name: '${i.description}, ${i.coversLabel}', quantity: 1, unitPrice: nu)],
    totalLabel: i.isPaid ? 'Total paid' : 'Total due',
    total: nu,
    payment: [
      if (i.isPaid && i.paidOn != null) ('Paid on', formatDate(i.paidOn!)),
      if (i.isPaid && i.receiptNumber != null) ('Receipt No.', i.receiptNumber!),
      if (i.isOpen && from.howToPay != null) ('How to pay', from.howToPay!),
    ],
    note: i.isVoided ? 'Voided: nothing to pay' : (i.isPaid ? 'Paid' : null),
    footer: 'Thank you for choosing Health Pro.',
  );
}

/// [invoice] as a page to print on a normal printer, laid out as a receipt
/// is (and as its paper in the app and its PDF): Health Pro's logo and how it
/// stands, the number and date in a ruled bar, a line each, the amount under
/// a heavy rule, and how to pay while it's open.
String invoiceHtml(SubscriptionInvoice invoice, BillingSettings from) {
  String e(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
  String hex(int argb) => '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  final i = invoice;
  final status = i.statusOn(BhutanTime.today());
  final contact = issuerLines(from).map(e).join(' · ');
  final groups = [
    for (final g in invoicePaperLines(i))
      '<table>${[
        for (final (label, value, argb) in g) '<tr><th>${e(label)}</th><td${argb == null ? '' : ' style="color: ${hex(argb)}"'}>${e(value)}</td></tr>'
      ].join()}</table>',
  ];
  final pay = i.isOpen && from.howToPay != null
      ? '<div class="pay"><b>How to pay</b><div>${e(from.howToPay!)}</div>'
          '<div class="small">Please write ${e(i.number)} with your payment.</div></div>'
      : '';
  return '''<!doctype html><html><head><meta charset="utf-8"><title>${e('Health Pro invoice ${i.number} ${i.organisationName}')}</title>
<style>
  @page { size: A4; margin: 16mm; }
  * { -webkit-print-color-adjust: exact; print-color-adjust: exact; }
  body { font-family: -apple-system, "Segoe UI", Roboto, Arial, sans-serif; color: ${hex(invoiceInk)}; margin: 0; }
  .paper { max-width: 560px; margin: 24px auto; padding: 28px; border: 1px solid ${hex(invoiceRule)}; border-radius: 12px; }
  .head { display: flex; justify-content: space-between; align-items: center; gap: 12px; margin-bottom: 12px; }
  .status { margin-left: auto; border: 1.5px solid; border-radius: 999px; padding: 3px 12px; font-size: 12.5px; font-weight: 700; }
  h1 { font-size: 20px; margin: 0 0 4px; }
  .contact { color: ${hex(invoiceMuted)}; font-size: 12px; }
  .title { display: flex; justify-content: space-between; font-weight: 700; border-top: 2px solid ${hex(invoiceInk)};
           border-bottom: 1px solid ${hex(invoiceRule)}; padding: 8px 0; margin: 14px 0 8px; }
  .title span:last-child { color: ${hex(invoiceMuted)}; font-weight: 400; font-size: 13px; }
  table { width: 100%; border-collapse: collapse; font-size: 14px; }
  th { text-align: left; color: ${hex(invoiceMuted)}; font-weight: 500; padding: 5px 12px 5px 0; vertical-align: top; width: 32%; }
  td { padding: 5px 0; font-weight: 600; }
  hr { border: 0; border-top: 1px solid ${hex(invoiceRule)}; margin: 6px 0; }
  .amount { display: flex; justify-content: space-between; align-items: baseline; border-top: 2px solid ${hex(invoiceInk)};
            margin-top: 10px; padding-top: 10px; font-size: 22px; font-weight: 800; }
  .amount span:first-child { font-size: 16px; font-weight: 700; }
  .voided { color: ${hex(invoiceRed)}; font-size: 14px; font-weight: 700; margin-top: 6px; }
  .pay { margin-top: 16px; padding: 12px 14px; background: ${hex(invoiceSoft)}; border-radius: 10px; font-size: 14px; line-height: 1.45; }
  .small { color: ${hex(invoiceMuted)}; font-size: 12px; }
  .foot { text-align: center; color: ${hex(invoiceMuted)}; font-size: 12px; margin-top: 18px; line-height: 1.5; }
  @media print { .paper { border: none; margin: 0 auto; } }
</style></head><body><div class="paper">
<div class="head">${printLogoImg(heightMm: 11)}<span class="status" style="color: ${hex(invoiceStatusArgb(status))}">${e(status.label)}</span></div>
${from.issuerName == 'Health Pro' ? '' : '<h1>${e(from.issuerName)}</h1>'}${contact.isEmpty ? '' : '<div class="contact">$contact</div>'}
<div class="title"><span>INVOICE ${e(i.number)}</span><span>${e(formatDate(i.issuedOn))}</span></div>
${groups.join('<hr>')}
<div class="amount"><span>${invoiceAmountLabel(i)}</span><span>${e(formatChetrum(i.amount))}</span></div>
${i.isVoided ? '<div class="voided">Voided: nothing to pay</div>' : ''}$pay
<div class="foot">${from.invoiceNote == null ? '' : '<div>${e(from.invoiceNote!)}</div>'}Thank you! · Health Pro</div>
</div></body></html>''';
}
