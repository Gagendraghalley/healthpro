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

/// [invoice] as an A4 page to print on a normal printer, laid out as its
/// PDF: who it's from and to, the plan as its line, the totals and balance,
/// how to pay, and Paid or Voided across it.
String invoiceHtml(SubscriptionInvoice invoice, BillingSettings from) {
  String e(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
  String lines(Iterable<String?> parts) => [for (final p in parts) if (p != null && p.trim().isNotEmpty) '<div>${e(p.trim())}</div>'].join();
  final i = invoice;
  final today = BhutanTime.today();
  final status = i.statusOn(today);
  final stamp = switch (status) {
    InvoiceStatus.paid => '<div class="stamp paid">PAID</div>',
    InvoiceStatus.voided => '<div class="stamp void">VOIDED</div>',
    _ => '',
  };
  final balance = i.isOpen ? i.amount : 0;
  // Paid, or voided: what took the total off the balance.
  final paidRow = i.isOpen ? '' : '<tr><td>${e(invoiceStatusLine(i, today))}</td><td class="r">− ${e(formatChetrum(i.amount))}</td></tr>';
  final pay = i.isOpen && from.howToPay != null
      ? '<div class="section"><div class="label">How to pay</div>${lines([from.howToPay])}'
          '<div class="muted small">Please write ${e(i.number)} with your payment.</div></div>'
      : '';
  final note = i.note == null ? '' : '<div class="section"><div class="label">Note</div>${lines([i.note])}</div>';
  return '''<!doctype html><html><head><meta charset="utf-8"><title>${e('Health Pro invoice ${i.number} ${i.organisationName}')}</title>
<style>
  @page { size: A4; margin: 16mm; }
  * { box-sizing: border-box; -webkit-print-color-adjust: exact; print-color-adjust: exact; }
  body { margin: 0; color: #14261C; font: 13px/1.5 -apple-system, "Segoe UI", Roboto, Arial, sans-serif; }
  .sheet { position: relative; max-width: 780px; margin: 24px auto; padding: 44px 48px; border: 1px solid #E5E7EB; border-radius: 12px; }
  .top { display: flex; justify-content: space-between; gap: 32px; align-items: flex-start; }
  .logo { display: block; margin-bottom: 8px; }
  .issuer { font-size: 15px; font-weight: 800; margin-bottom: 2px; }
  .muted { color: #6B7280; }
  .small { font-size: 11.5px; }
  h1 { margin: 0 0 10px; font-size: 26px; letter-spacing: 4px; text-align: right; }
  table { border-collapse: collapse; }
  .facts td { padding: 2px 0 2px 18px; text-align: right; white-space: nowrap; }
  .facts td:first-child { color: #6B7280; }
  .facts td:last-child { font-weight: 700; }
  .label { font-size: 10.5px; letter-spacing: 0.08em; text-transform: uppercase; color: #6B7280; font-weight: 700; margin-bottom: 4px; }
  .bill { display: flex; justify-content: space-between; gap: 24px; margin-top: 30px; padding: 16px 18px; background: #F6F8F6; border-radius: 10px; }
  .bill .org { font-size: 15px; font-weight: 800; }
  .bill .due { text-align: right; }
  .bill .big { font-size: 20px; font-weight: 800; color: #1B8A4B; }
  .items { width: 100%; margin-top: 26px; }
  .items th { text-align: left; padding: 8px 0; border-bottom: 1px solid #E5E7EB; font-size: 10.5px; letter-spacing: 0.08em; text-transform: uppercase; color: #6B7280; }
  .items td { padding: 14px 0; border-bottom: 1px solid #E5E7EB; vertical-align: top; }
  .items td.desc { font-weight: 700; }
  .r { text-align: right; padding-left: 16px; white-space: nowrap; }
  .totals { margin: 14px 0 0 auto; min-width: 300px; }
  .totals td { padding: 4px 0; }
  .totals td:first-child { color: #6B7280; }
  .totals .grand td { border-top: 2px solid #14261C; padding-top: 10px; font-size: 17px; font-weight: 800; color: #14261C; }
  .section { margin-top: 26px; }
  .foot { margin-top: 44px; padding-top: 12px; border-top: 1px solid #E5E7EB; }
  .stamp { position: absolute; right: 52px; top: 168px; transform: rotate(-18deg); border: 3px solid; border-radius: 8px; padding: 4px 16px; font-size: 28px; font-weight: 800; letter-spacing: 4px; opacity: 0.85; }
  .stamp.paid { color: #1B8A4B; } .stamp.void { color: #C62828; }
  @media print { .sheet { border: none; margin: 0; padding: 0; max-width: none; } }
</style></head><body><div class="sheet">
$stamp
<div class="top">
  <div>${printLogoImg(heightMm: 14)}${from.issuerName == 'Health Pro' ? '' : '<div class="issuer">${e(from.issuerName)}</div>'}
    <div class="muted small">${lines(issuerLines(from))}</div></div>
  <div><h1>INVOICE</h1><table class="facts">
    <tr><td>Invoice No.</td><td>${e(i.number)}</td></tr>
    <tr><td>Date</td><td>${e(formatDate(i.issuedOn))}</td></tr>
    <tr><td>Due date</td><td>${e(formatDate(i.dueOn))}</td></tr>
  </table></div>
</div>
<div class="bill">
  <div><div class="label">Billed to</div><div class="org">${e(i.organisationName)}</div>
    <div class="muted">${lines([if (i.billToName != i.organisationName) i.billToName, i.billToEmail, if (i.billToPhone != null) formatPhone(i.billToPhone!)])}</div></div>
  <div class="due"><div class="label">${i.isOpen ? 'Amount due' : 'Balance'}</div><div class="big">${e(formatChetrum(balance))}</div>
    <div class="muted small">${e(invoiceStatusLine(i, today))}</div></div>
</div>
<table class="items">
  <thead><tr><th>Description</th><th>Period</th><th class="r">Qty</th><th class="r">Amount</th></tr></thead>
  <tbody><tr><td class="desc">Health Pro subscription: ${e(i.description)}</td><td>${e(i.coversLabel)}</td><td class="r">1</td>
    <td class="r">${e(formatChetrum(i.amount))}</td></tr></tbody>
</table>
<table class="totals">
  <tr><td>Subtotal</td><td class="r">${e(formatChetrum(i.amount))}</td></tr>
  <tr><td>Total</td><td class="r">${e(formatChetrum(i.amount))}</td></tr>
  $paidRow
  <tr class="grand"><td>Balance due</td><td class="r">${e(formatChetrum(balance))}</td></tr>
</table>
$pay$note
<div class="foot muted small">${from.invoiceNote == null ? '' : '<div>${e(from.invoiceNote!)}</div>'}<div>${e('${from.issuerName} · ${i.number} · Made with Health Pro')}</div></div>
</div></body></html>''';
}
