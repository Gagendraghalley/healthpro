// The emails to an organisation's owners about its Health Pro plan
// (migration 20261211000001): an invoice the team sent them, and a reminder
// before the plan runs out, the day it does, and a week after. Same look as
// the class emails.
import { type Layout, longDate, type RenderedEmail, renderEmail, type Row } from './class_emails.ts';

export type PlanEmailKind = 'plan_invoice' | 'plan_reminder';

/** An invoice as the database sends it (private.invoice_email_data). */
export interface InvoiceDetails {
  number: string;
  organisation: string;
  bill_to?: string | null;
  plan?: string | null;
  period: string;
  period_start: string;
  period_end?: string | null;
  /** Written already: 'Nu. 1,500'. */
  amount: string;
  issued_on: string;
  due_on: string;
  note?: string | null;
  issuer?: string | null;
  issuer_email?: string | null;
  issuer_phone?: string | null;
  how_to_pay?: string | null;
}

export interface PlanDetails {
  /** Who it's to (an owner), when known. */
  name?: string | null;
  /** Their Plan & billing page in the app ('/manage/<venue>/plan'). */
  link?: string | null;
}

/** plan_invoice: the invoice itself, with who it's to. */
export type InvoiceEmail = InvoiceDetails & PlanDetails;

/** plan_reminder: the plan runs out in [days] (0 today, below 0 it has). */
export interface ReminderEmail extends PlanDetails {
  organisation: string;
  plan?: string | null;
  days: number;
  ends_on: string;
  /** 'Nu. 1,500 each month', 'price to agree'. */
  price: string;
  /** The open invoice to pay, if any. */
  invoice?: InvoiceDetails | null;
}

/** '12 December 2026', without its weekday. */
export function day(iso: string): string {
  return longDate(iso).replace(/^[A-Za-z]+, /, '');
}

/** '12 December 2026 to 12 January 2027', or 'One time, from 12 December 2026'. */
export function covers(start: string, end?: string | null): string {
  return end ? `${day(start)} to ${day(end)}` : `One time, from ${day(start)}`;
}

/** The page in the app: their Plan & billing page, else the start. */
export function planLink(site: string, link?: string | null): string {
  const base = site.replace(/\/+$/, '');
  return link && link.startsWith('/') ? `${base}/#${link}` : `${base}/#/home`;
}

function contact(d: InvoiceDetails): string {
  const ways = [
    ...(d.issuer_email?.trim() ? [`write to ${d.issuer_email.trim()}`] : []),
    ...(d.issuer_phone?.trim() ? [`call ${d.issuer_phone.trim()}`] : []),
  ];
  return ways.length ? ` Questions? ${ways.join(' or ').replace(/^./, (c) => c.toUpperCase())}.` : '';
}

function invoiceRows(d: InvoiceDetails): Row[] {
  return [
    { label: 'Invoice', value: d.number },
    { label: 'For', value: d.plan ? `${d.plan} plan` : 'Health Pro plan' },
    { label: 'Covers', value: covers(d.period_start, d.period_end) },
    { label: 'Amount', value: d.amount },
    { label: 'Pay by', value: day(d.due_on) },
    ...(d.how_to_pay?.trim() ? [{ label: 'How to pay', value: d.how_to_pay.trim() }] : []),
  ];
}

export function planEmail(kind: PlanEmailKind, data: InvoiceEmail | ReminderEmail, site: string): RenderedEmail {
  const greeting = data.name?.trim() ? `Hi ${data.name.trim().split(/\s+/)[0]},` : 'Hello,';
  const button = { href: planLink(site, data.link), text: 'See your plan and invoices' };
  let layout: Layout;
  if (kind === 'plan_invoice') {
    const d = data as InvoiceEmail;
    const issuer = d.issuer?.trim() || 'Health Pro';
    const intro = `${issuer} has sent ${d.organisation} invoice ${d.number} for ${d.amount}. Please pay it by ${day(d.due_on)}.`;
    layout = {
      subject: `Invoice ${d.number} from ${issuer}: ${d.amount}, due ${day(d.due_on)}`,
      preheader: intro,
      heading: `Invoice ${d.number}`,
      intro,
      rows: [{ label: 'Billed to', value: d.bill_to?.trim() || d.organisation }, ...invoiceRows(d)],
      button: { ...button, text: 'See and download the invoice' },
      note: `${d.note?.trim() ? `${d.note.trim()} ` : ''}Once you have paid, the team records it and you'll get a note in Health Pro.${contact(d)}`,
      footer: `You're getting this email because you own ${d.organisation} on Health Pro.`,
    };
  } else {
    const d = data as ReminderEmail;
    const plan = d.plan ? `Your ${d.plan} plan` : 'Your Health Pro plan';
    const ends = day(d.ends_on);
    const when = d.days > 1 ? `in ${d.days} days` : d.days === 1 ? 'tomorrow' : null;
    const heading = d.days > 0 ? 'Your plan renews soon' : d.days === 0 ? 'Your plan has run out' : 'Your plan ran out a week ago';
    const status = d.days > 0
      ? `${plan} for ${d.organisation} runs out on ${ends} (${when}).`
      : d.days === 0
      ? `${plan} for ${d.organisation} ran out today.`
      : `${plan} for ${d.organisation} ran out on ${ends}.`;
    const next = d.invoice
      ? `Please pay invoice ${d.invoice.number} (${d.invoice.amount}) by ${day(d.invoice.due_on)} to keep it running.`
      : d.price === 'price to agree'
      ? 'The Health Pro team will be in touch to renew it.'
      : `It renews at ${d.price}. Health Pro will send you an invoice.`;
    layout = {
      subject: d.days > 0 ? `${heading}: ${d.organisation}, ${ends}` : `${heading}: ${d.organisation}`,
      preheader: `${status} ${next}`,
      heading,
      intro: `${status} ${next}`,
      rows: d.invoice
        ? invoiceRows(d.invoice)
        : [{ label: 'Plan', value: d.plan ?? 'Health Pro plan' }, { label: 'Runs out', value: ends }, { label: 'Price', value: d.price }],
      button,
      note: `Thank you for running ${d.organisation} on Health Pro.${d.invoice ? contact(d.invoice) : ''}`,
      footer: `You're getting this email because you own ${d.organisation} on Health Pro.`,
    };
  }
  return renderEmail(greeting, layout);
}
