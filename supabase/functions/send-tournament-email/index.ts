// Supabase Edge Function: send-tournament-email
// Emails a team's captain about their tournament (supabase/updates.sql,
// section 16): their entry approved, waitlisted or rejected, a payment
// recorded, the fixtures out, a match moved, an announcement, the
// tournament cancelled. From your own mailbox over SMTP, like send-invoice.
// The database calls it (request_tournament_email) with the same shared
// secret as send-push, from Vault.
//
// Deploy (README, 'Tournament emails'): Supabase > Edge Functions > Deploy a
// new function > Via Editor, name it send-tournament-email, paste this file,
// Deploy. Then in its settings turn OFF 'Enforce JWT verification' (the
// database proves who it is with the secret instead).
// CLI: supabase functions deploy send-tournament-email --no-verify-jwt
// Secrets (Edge Functions > Secrets), the same as send-invoice's:
//   PUSH_SECRET      the same random text as the kuzu_push_secret Vault secret
//   SMTP_USER        the email they come from, e.g. your Gmail address
//   SMTP_PASS        for Gmail, an App Password, not your password
//   SMTP_HOST        optional: smtp.gmail.com unless another provider's
//   SMTP_PORT        optional: 465 (Supabase blocks 25 and 587)
//   INVOICE_FROM     optional: the name and address shown; else Kuzu Help <SMTP_USER>
//   INVOICE_REPLY_TO optional: where replies go; else to SMTP_USER
// SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are provided by Supabase.

import { createClient } from "npm:@supabase/supabase-js@2";
// @deno-types="npm:@types/nodemailer@6"
import nodemailer from "npm:nodemailer@6";

type Data = Record<string, unknown>;

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  // Trimmed: a secret pasted into the dashboard often ends with a line break.
  const secret = Deno.env.get("PUSH_SECRET")?.trim();
  if (!secret || req.headers.get("x-push-secret")?.trim() !== secret) return json({ error: "unauthorized" }, 401);

  const { team_id: teamId, kind, data } = await req.json().catch(() => ({}));
  if (typeof teamId !== "string" || typeof kind !== "string") return json({ error: "team_id and kind are required" }, 400);

  const user = Deno.env.get("SMTP_USER")?.trim();
  const pass = Deno.env.get("SMTP_PASS")?.replace(/\s+/g, ""); // Google shows App Passwords in groups of 4
  if (!user || !pass) return json({ error: "SMTP_USER and SMTP_PASS are not set" }, 500);

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { data: team, error } = await db
    .from("tournament_teams")
    .select("name, captain_name, captain_email, tournament_id")
    .eq("id", teamId)
    .maybeSingle();
  if (error) return json({ error: error.message }, 500);
  if (!team?.captain_email) return json({ sent: false, reason: "the team has no email" });

  const { data: row, error: tournamentError } = await db
    .from("tournaments")
    .select("name, venue:venues(name, town, dzongkhag)")
    .eq("id", team.tournament_id)
    .maybeSingle();
  if (tournamentError) return json({ error: tournamentError.message }, 500);
  if (!row) return json({ sent: false, reason: "no tournament" });
  const venue = (Array.isArray(row.venue) ? row.venue[0] : row.venue) as
    | { name: string | null; town: string | null; dzongkhag: string | null }
    | null;
  const tournament: Tournament = {
    name: row.name,
    venue_name: venue?.name ?? null,
    venue_town: venue?.town ?? null,
    venue_dzongkhag: venue?.dzongkhag ?? null,
  };

  const email = tournamentEmail(kind, (data ?? {}) as Data, { team, tournament });
  if (!email) return json({ sent: false, reason: `nothing to email for ${kind}` });

  const smtp = nodemailer.createTransport({
    host: Deno.env.get("SMTP_HOST")?.trim() || "smtp.gmail.com",
    port: Number(Deno.env.get("SMTP_PORT") || 465),
    secure: true, // TLS from the start: Supabase blocks the plain ports 25 and 587
    auth: { user, pass },
  });
  try {
    await smtp.sendMail({
      from: Deno.env.get("INVOICE_FROM")?.trim() || { name: "Kuzu Help", address: user },
      to: team.captain_email,
      replyTo: Deno.env.get("INVOICE_REPLY_TO")?.trim() || undefined,
      subject: email.subject,
      text: email.text,
      html: email.html,
    });
  } catch (e) {
    // e.g. 535 for a wrong App Password: see the function's Logs.
    console.error("The tournament email was not sent", e);
    return json({ error: "the email was not sent", detail: String(e) }, 502);
  } finally {
    smtp.close();
  }
  return json({ sent: true });
});

// ---------------------------------------------------------------------------
// What each email says: the same news as the notification (AppStrings,
// send-push), a little longer. Times are Bhutan time; money in Ngultrum.

type Team = { name: string; captain_name: string | null };
type Tournament = { name: string; venue_name: string | null; venue_town: string | null; venue_dzongkhag: string | null };

const str = (value: unknown) => (typeof value === "string" ? value : undefined);
const num = (value: unknown) => (typeof value === "number" ? value : undefined);
const nu = (amount: number) => `Nu. ${String(amount).replace(/\B(?=(\d{3})+(?!\d))/g, ",")}`;
const escape = (s: string) =>
  s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

const WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
/** 'Sat 7 Nov, 9:30 am' in Bhutan time (UTC+6), as AppStrings.matchDayTime. */
function matchDayTime(iso: unknown): string | undefined {
  const ms = Date.parse(str(iso) ?? "");
  if (Number.isNaN(ms)) return undefined;
  const t = new Date(ms + 6 * 3600 * 1000);
  const h = t.getUTCHours(), m = t.getUTCMinutes();
  const hour = h % 12 === 0 ? 12 : h % 12;
  const clock = m === 0 ? `${hour} ${h < 12 ? "am" : "pm"}` : `${hour}:${String(m).padStart(2, "0")} ${h < 12 ? "am" : "pm"}`;
  return `${WEEKDAYS[t.getUTCDay()]} ${t.getUTCDate()} ${MONTHS[t.getUTCMonth()]}, ${clock}`;
}

export function tournamentEmail(kind: string, data: Data, { team, tournament }: { team: Team; tournament: Tournament }) {
  const note = (str(data.note) ?? "").trim();
  const place = [tournament.venue_name, tournament.venue_town, tournament.venue_dzongkhag]
    .filter((s) => s && s.trim() !== "")
    .join(", ");
  let subject: string;
  let lines: string[];
  switch (kind) {
    case "tournament_team_status":
      switch (data.status) {
        case "approved":
          subject = `${team.name} is in ${tournament.name}`;
          lines = [`Good news: the organiser approved ${team.name} for ${tournament.name}.`,
            "If there's a fee, your place is confirmed once it's paid. The app shows what's left to pay."];
          break;
        case "waitlisted":
          subject = `${team.name} is on the waiting list for ${tournament.name}`;
          lines = [`${team.name} is on the waiting list: you get a place if another team drops out.`];
          break;
        case "rejected":
          subject = `${team.name} isn't in ${tournament.name}`;
          lines = [`Sorry: the organiser couldn't take ${team.name} in ${tournament.name}.`];
          break;
        case "withdrawn":
          subject = `${team.name} was withdrawn from ${tournament.name}`;
          lines = [`The organiser marked ${team.name} as withdrawn from ${tournament.name}.`];
          break;
        default:
          subject = `${team.name}'s entry for ${tournament.name}`;
          lines = ["Your entry is waiting for the organiser's answer again."];
      }
      if (note) lines.push(`The organiser says: ${note}`);
      break;
    case "tournament_payment": {
      const amount = num(data.amount_nu), paid = num(data.paid_nu), due = num(data.due_nu);
      subject = `Payment received: ${tournament.name}`;
      lines = [
        `The organiser recorded ${amount === undefined ? "a payment" : nu(amount)} from ${team.name}.`,
        ...(paid !== undefined && due !== undefined ? [`Paid ${nu(paid)} of ${nu(due)}.`] : []),
        ...(data.confirmed === true ? ["Your place is confirmed."] : []),
      ];
      break;
    }
    case "tournament_fixtures":
      subject = `Fixtures are out: ${tournament.name}`;
      lines = [`The fixtures for ${tournament.name} are out. Open the tournament in the Kuzu Help app to see when and where ${team.name} plays.`];
      break;
    case "tournament_match_changed": {
      const when = matchDayTime(data.starts_at);
      const match = `${str(data.home_name) ?? "To be decided"} v ${str(data.away_name) ?? "To be decided"}`;
      subject = data.status === "postponed"
        ? `Match ${num(data.match_number) ?? ""} is postponed: ${tournament.name}`
        : `Match ${num(data.match_number) ?? ""} has moved: ${tournament.name}`;
      lines = [
        `${match} (match ${num(data.match_number) ?? ""})`,
        data.status === "postponed" || !when
          ? "It's postponed: the new time will follow."
          : `Now: ${when}${str(data.ground_name) ? ` at ${str(data.ground_name)}` : ""}.`,
      ];
      break;
    }
    case "tournament_announcement":
      subject = `${tournament.name}: ${str(data.title) ?? "news"}`;
      lines = [str(data.title) ?? "", str(data.body) ?? ""].filter((s) => s.trim() !== "");
      break;
    case "tournament_cancelled":
      subject = `${tournament.name} is cancelled`;
      lines = [`Sorry: the organiser cancelled ${tournament.name}. They'll be in touch about any fees paid.`];
      break;
    default:
      return null;
  }

  const name = team.captain_name?.trim() || team.name;
  const text = [`Dear ${name},`, "", ...lines, "", `${tournament.name}${place ? ` · ${place}` : ""}`, "Kuzu Help"].join("\n");
  const html = `<!doctype html>
<html><body style="margin:0;background:#F7F3EE;font-family:Helvetica,Arial,sans-serif;color:#2B1D14">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#F7F3EE;padding:24px 12px">
<tr><td align="center">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:560px;background:#ffffff;border-radius:16px;padding:28px">
<tr><td>
  <div style="font-size:22px;font-weight:800;color:#B8540F">Kuzu Help</div>
  <div style="margin-top:18px;font-size:18px;font-weight:700">${escape(subject)}</div>
  <p style="margin:18px 0 0;line-height:1.5">Dear ${escape(name)},</p>
  ${lines.map((l) => `<p style="margin:10px 0 0;line-height:1.5">${escape(l)}</p>`).join("\n  ")}
  <p style="margin:24px 0 0;font-size:13px;color:#75685D;line-height:1.5">${escape(tournament.name)}${place ? ` · ${escape(place)}` : ""}<br>
  Fixtures, tables and results are in the Kuzu Help app.</p>
</td></tr>
</table>
</td></tr>
</table>
</body></html>`;
  return { subject, text, html };
}
