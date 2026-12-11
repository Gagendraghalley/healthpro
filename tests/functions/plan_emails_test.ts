// The emails to an organisation's owners about its plan
// (supabase/functions/send-email/plan_emails.ts): an invoice, and the plan
// running out.
//
//   deno test tests/functions/
import { covers, day, type InvoiceDetails, planEmail, planLink } from '../../supabase/functions/send-email/plan_emails.ts';

function same(actual: unknown, expected: unknown) {
  const a = JSON.stringify(actual);
  const e = JSON.stringify(expected);
  if (a !== e) throw new Error(`got ${a}\nexpected ${e}`);
}

function has(text: string, ...parts: string[]) {
  for (const p of parts) if (!text.includes(p)) throw new Error(`no "${p}" in:\n${text}`);
}

function lacks(text: string, ...parts: string[]) {
  for (const p of parts) if (text.includes(p)) throw new Error(`"${p}" should not be in:\n${text}`);
}

const site = 'https://myhealthpro.pages.dev/';
const invoice: InvoiceDetails = {
  number: 'INV-0007',
  organisation: 'Peak Fitness',
  bill_to: 'Pema Wangmo',
  plan: 'Growth',
  period: 'month',
  period_start: '2026-12-25',
  period_end: '2027-01-25',
  amount: 'Nu. 1,500',
  issued_on: '2026-12-11',
  due_on: '2026-12-21',
  note: 'Thank you for choosing Health Pro.',
  issuer: 'Health Pro',
  issuer_email: 'healthprobhutan@gmail.com',
  issuer_phone: null,
  how_to_pay: 'mBoB account 200000000 <Innovates>',
};

Deno.test('days and links', () => {
  same(day('2026-12-21'), '21 December 2026');
  same(covers('2026-12-25', '2027-01-25'), '25 December 2026 to 25 January 2027');
  same(covers('2026-12-25', null), 'One time, from 25 December 2026');
  same(planLink(site, '/manage/v1/plan'), 'https://myhealthpro.pages.dev/#/manage/v1/plan');
  same(planLink(site, null), 'https://myhealthpro.pages.dev/#/home');
  same(planLink(site, 'https://evil.example'), 'https://myhealthpro.pages.dev/#/home');
});

Deno.test('an invoice: what to pay, by when, and how', () => {
  const m = planEmail('plan_invoice', { ...invoice, name: 'Pema Wangmo', link: '/manage/v1/plan' }, site);
  same(m.subject, 'Invoice INV-0007 from Health Pro: Nu. 1,500, due 21 December 2026');
  has(m.text, 'Hi Pema,', 'Growth plan', '25 December 2026 to 25 January 2027', 'Nu. 1,500', '21 December 2026',
    'mBoB account 200000000 <Innovates>', 'https://myhealthpro.pages.dev/#/manage/v1/plan', 'healthprobhutan@gmail.com',
    'Thank you for choosing Health Pro.');
  has(m.html, 'Invoice INV-0007', 'mBoB account 200000000 &lt;Innovates&gt;', 'See and download the invoice');
  lacks(m.html, '<Innovates>');
});

Deno.test('a reminder with an open invoice says to pay it', () => {
  const m = planEmail('plan_reminder', {
    organisation: 'Peak Fitness', plan: 'Growth', days: 7, ends_on: '2026-12-25', price: 'Nu. 1,500 each month', invoice,
  }, site);
  same(m.subject, 'Your plan renews soon: Peak Fitness, 25 December 2026');
  has(m.text, 'Hello,', 'Your Growth plan for Peak Fitness runs out on 25 December 2026 (in 7 days).',
    'Please pay invoice INV-0007 (Nu. 1,500) by 21 December 2026', 'https://myhealthpro.pages.dev/#/home');
});

Deno.test('a reminder without an invoice, the day it runs out and a week after', () => {
  const tomorrow = planEmail('plan_reminder', {
    organisation: 'Peak Fitness', plan: null, days: 1, ends_on: '2026-12-12', price: 'Nu. 1,500 each month',
  }, site);
  has(tomorrow.text, 'Your Health Pro plan for Peak Fitness runs out on 12 December 2026 (tomorrow).',
    'It renews at Nu. 1,500 each month. Health Pro will send you an invoice.');
  const today = planEmail('plan_reminder', {
    organisation: 'Peak Fitness', plan: 'Multi-branch', days: 0, ends_on: '2026-12-11', price: 'price to agree',
  }, site);
  same(today.subject, 'Your plan has run out: Peak Fitness');
  has(today.text, 'ran out today.', 'The Health Pro team will be in touch to renew it.');
  const week = planEmail('plan_reminder', {
    organisation: 'Peak Fitness', plan: 'Growth', days: -7, ends_on: '2026-12-04', price: 'Nu. 1,500 each month',
  }, site);
  same(week.subject, 'Your plan ran out a week ago: Peak Fitness');
  has(week.text, 'ran out on 4 December 2026.');
});
