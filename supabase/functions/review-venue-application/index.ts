// Supabase Edge Function: review-venue-application
// Admins only: answers a ground sent from Register your ground
// (supabase/updates.sql, section 22), by someone who has no account yet.
//   approve: makes their Kuzu Help account, already confirmed, with a
//            temporary password they replace when they first log in (or
//            uses the account their email has already); copies the first
//            photo to venue-photos, as the ground's cover; registers the
//            ground with them as its manager (review_venue_application, as
//            the admin, so the database checks them too); and emails them
//            how to log in. If the ground can't be registered, a new account
//            is deleted again, so nothing is half made.
//   reject:  sends it back with the admin's note, and emails them why.
// The admin's app shows what happened, with the login to pass on if the
// email couldn't be sent.
//
// Deploy (README, 'Grounds sent by the people who run them'): Supabase >
// Edge Functions > Deploy a new function > Via Editor, name it
// review-venue-application, paste this file, Deploy. Then in its settings
// turn OFF 'Enforce JWT verification': admins answer from the website too,
// and a browser first asks whether it may call (CORS), without the login,
// which that setting refuses. The function checks the admin's login itself
// (and the database again). CLI:
// supabase functions deploy review-venue-application --no-verify-jwt
// Secrets (Edge Functions > Secrets): the SMTP ones of send-invoice (README,
// 'Invoice emails'): SMTP_USER and SMTP_PASS, and if you set them there
// SMTP_HOST, SMTP_PORT, INVOICE_FROM and INVOICE_REPLY_TO. Optional:
// APP_URL, the website where managers log in (e.g. https://kuzuhelp.com),
// named in the emails. Without SMTP, grounds are still approved and sent
// back; only the emails don't go.
// SUPABASE_URL, SUPABASE_ANON_KEY and SUPABASE_SERVICE_ROLE_KEY are provided
// by Supabase.
//
// Body:  { application_id, action: 'approve' | 'reject', note }   note: for reject
// Reply: approve { venue_id, email, created, password?, emailed, email_error? }
//        reject  { emailed, email_error? }
//        or { error, message } with a 4xx or 5xx status; message is for the admin

import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";
// @deno-types="npm:@types/nodemailer@6"
import nodemailer from "npm:nodemailer@6";

// The website calls it from the browser, which may only read the reply when
// the function says so (CORS), for the headers supabase-js sends.
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, x-client-info, content-type, x-region",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
const problem = (status: number, error: string, message: string) => json({ error, message }, status);

Deno.serve(async (req) => {
  // The browser's question first: may it call, with those headers?
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return problem(401, "unauthorized", "Log in as an admin.");
  const url = Deno.env.get("SUPABASE_URL")!;
  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

  // Only an active admin, identified from their own login token.
  const { data: { user }, error } = await admin.auth.getUser(token);
  if (error || !user) return problem(401, "unauthorized", "Log in as an admin.");
  const { data: caller, error: callerError } = await admin
    .from("profiles")
    .select("role, is_active")
    .eq("id", user.id)
    .maybeSingle();
  if (callerError) return problem(500, "failed", callerError.message);
  if (caller?.role !== "admin" || caller.is_active === false) {
    return problem(403, "admins_only", "Only admins answer ground applications.");
  }
  // The database is asked as the admin, so its own checks apply as well.
  const asAdmin = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const body = await req.json().catch(() => ({}));
  const applicationId = typeof body.application_id === "string" ? body.application_id : "";
  const action = body.action;
  const note = typeof body.note === "string" ? body.note.trim() : "";
  if (applicationId === "" || (action !== "approve" && action !== "reject")) {
    return problem(400, "bad_request", "application_id and action (approve or reject) are required.");
  }

  const { data: application, error: findError } = await admin
    .from("venue_applications")
    .select("id, status, details, manager_name, manager_email, manager_phone, photo_paths")
    .eq("id", applicationId)
    .maybeSingle();
  if (findError) return problem(500, "failed", findError.message);
  if (!application) return problem(404, "not_found", "This application is not there any more.");
  if (application.status !== "pending") return problem(409, "answered", "This application has been answered already.");
  const venue = String(application.details?.name ?? "").trim() || "your ground";
  const name = String(application.manager_name ?? "").trim();
  const email = String(application.manager_email ?? "").trim().toLowerCase();

  if (action === "reject") {
    if (note === "") return problem(400, "note_required", "Say what they should change.");
    const { error: rejectError } = await asAdmin.rpc("review_venue_application", {
      application: applicationId,
      approve: false,
      note,
    });
    if (rejectError) return problem(rejectError.code === "22023" ? 409 : 500, "failed", rejectError.message);
    const emailError = await sendEmail(email, sentBackEmail({ name, venue, note }));
    return json({ emailed: emailError === null, email_error: emailError ?? undefined });
  }

  // Their account: the one the email has already, or a new one. ilike
  // matches '_' in an email as any letter, so compare exactly after.
  const { data: matches, error: matchError } = await admin
    .from("profiles")
    .select("id, email, role, is_active")
    .ilike("email", email);
  if (matchError) return problem(500, "failed", matchError.message);
  const existing = matches?.find((p) => (p.email ?? "").toLowerCase() === email);
  let managerId: string;
  let password: string | undefined;
  if (existing) {
    if (existing.role === "admin" || existing.role === "worker" || existing.is_active === false) {
      return problem(409, "not_allowed", "This email is an admin's or a worker's account, or a deactivated one, " +
        "so it can't run a ground. Send it back, asking them for another email.");
    }
    // A sign-up whose code was never entered: confirm it, so logging in works.
    await admin.auth.admin.updateUserById(existing.id, { email_confirm: true });
    managerId = existing.id;
  } else {
    password = temporaryPassword();
    const { data: created, error: createError } = await admin.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
      // No has_password: the app asks them to choose their own when they first log in.
      user_metadata: { full_name: name },
    });
    if (createError || !created.user) {
      return problem(500, "failed", `Their account wasn't made: ${createError?.message ?? "no account"}`);
    }
    managerId = created.user.id;
  }

  const cover = await copyCover(admin, application.photo_paths?.[0], managerId);
  const { data: venueId, error: approveError } = await asAdmin.rpc("review_venue_application", {
    application: applicationId,
    approve: true,
    manager: managerId,
    cover_url: cover?.url ?? null,
  });
  if (approveError || typeof venueId !== "string") {
    if (password !== undefined) await admin.auth.admin.deleteUser(managerId);
    if (cover) await admin.storage.from("venue-photos").remove([cover.path]);
    return problem(approveError?.code === "22023" ? 409 : 500, "failed",
      approveError?.message ?? "The ground wasn't registered.");
  }

  const emailError = await sendEmail(email, approvedEmail({ name, venue, email, password }));
  return json({
    venue_id: venueId,
    email,
    created: password !== undefined,
    password,
    emailed: emailError === null,
    email_error: emailError ?? undefined,
  });
});

/** 'Ab3k-Xm9p-Qr7t': 12 letters and digits that can't be mistaken for one
 * another (no 0/O or 1/l/I), in groups to read out, with at least one
 * capital, small letter and digit. */
export function temporaryPassword(): string {
  const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789";
  for (;;) {
    const chars: string[] = [];
    while (chars.length < 12) {
      for (const b of crypto.getRandomValues(new Uint8Array(16))) {
        // Only bytes below a multiple of the alphabet's length, so each is as likely.
        if (b < 224 && chars.length < 12) chars.push(alphabet[b % alphabet.length]);
      }
    }
    const password = `${chars.slice(0, 4).join("")}-${chars.slice(4, 8).join("")}-${chars.slice(8).join("")}`;
    if (/[A-Z]/.test(password) && /[a-z]/.test(password) && /[0-9]/.test(password)) return password;
  }
}

/** The first photo sent, copied into the manager's venue-photos folder,
 * where everyone can see it, as admins' covers are (StoragePaths.venueCover).
 * Null if there is none or copying fails: the ground is approved without a
 * cover, which its manager can add. */
async function copyCover(
  db: SupabaseClient,
  photoPath: string | undefined,
  managerId: string,
): Promise<{ path: string; url: string } | null> {
  if (!photoPath) return null;
  const { data: photo, error: downloadError } = await db.storage.from("venue-applications").download(photoPath);
  if (downloadError || !photo) {
    console.error("The cover photo was not copied", downloadError);
    return null;
  }
  const path = `${managerId}/venue_${Date.now()}.jpg`;
  const bucket = db.storage.from("venue-photos");
  const { error: uploadError } = await bucket.upload(path, photo, { contentType: photo.type || "image/jpeg" });
  if (uploadError) {
    console.error("The cover photo was not copied", uploadError);
    return null;
  }
  return { path, url: bucket.getPublicUrl(path).data.publicUrl };
}

type Email = { subject: string; text: string; html: string };

/** Sends [email] to [to] over SMTP, as send-invoice does. Null once sent,
 * else why it wasn't, which the admin sees. */
async function sendEmail(to: string, email: Email): Promise<string | null> {
  const user = Deno.env.get("SMTP_USER")?.trim();
  const pass = Deno.env.get("SMTP_PASS")?.replace(/\s+/g, ""); // Google shows App Passwords in groups of 4
  if (!user || !pass) return "emails aren't set up (SMTP_USER and SMTP_PASS)";
  const smtp = nodemailer.createTransport({
    host: Deno.env.get("SMTP_HOST")?.trim() || "smtp.gmail.com",
    port: Number(Deno.env.get("SMTP_PORT") || 465),
    secure: true, // TLS from the start: Supabase blocks the plain ports 25 and 587
    auth: { user, pass },
  });
  try {
    await smtp.sendMail({
      from: Deno.env.get("INVOICE_FROM")?.trim() || { name: "Kuzu Help", address: user },
      to,
      replyTo: Deno.env.get("INVOICE_REPLY_TO")?.trim() || undefined,
      ...email,
    });
    return null;
  } catch (e) {
    // e.g. 535 for a wrong App Password: see the function's Logs.
    console.error("The email was not sent", e);
    return String(e);
  } finally {
    smtp.close();
  }
}

// ---------------------------------------------------------------------------
// The emails, in the look of send-invoice's.

const escape = (s: string) =>
  s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
const appUrl = () => Deno.env.get("APP_URL")?.trim().replace(/\/+$/, "") || "";

function page(title: string, inner: string): string {
  return `<!doctype html>
<html><body style="margin:0;background:#F7F3EE;font-family:Helvetica,Arial,sans-serif;color:#2B1D14">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#F7F3EE;padding:24px 12px">
<tr><td align="center">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:560px;background:#ffffff;border-radius:16px;padding:28px">
<tr><td>
  <div style="font-size:22px;font-weight:800;color:#B8540F">Kuzu Help</div>
  <div style="margin-top:18px;font-size:18px;font-weight:700">${escape(title)}</div>
  ${inner}
</td></tr>
</table>
</td></tr>
</table>
</body></html>`;
}

export function approvedEmail(
  { name, venue, email, password }: { name: string; venue: string; email: string; password?: string },
): Email {
  const where = appUrl() ? `the Kuzu Help app, or ${appUrl()}` : "the Kuzu Help app";
  const subject = `${venue} is approved: your Kuzu Help login`;
  const text = [
    `Kuzu Help: ${venue} is approved`,
    ``,
    `Dear ${name},`,
    `Good news: ${venue} is approved, and you run it on Kuzu Help.`,
    ``,
    `To log in:`,
    `1. Open ${where}, and tap Log in.`,
    ...(password
      ? [
        `2. Enter your email and this temporary password:`,
        `   Email: ${email}`,
        `   Password: ${password}`,
        `3. Choose your own password. Then set your ground's timings, so players can book it.`,
      ]
      : [
        `2. Log in with ${email} and the password you use already (or tap "Forgot password?").`,
        `3. Set your ground's timings, so players can book it.`,
      ]),
    ``,
    `Kuzu Help`,
  ].join("\n");
  const login = password
    ? `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin-top:16px;font-size:15px;background:#F7F3EE;border-radius:12px">
    <tr><td style="padding:12px 16px;color:#75685D">Email</td><td style="padding:12px 16px;text-align:right">${escape(email)}</td></tr>
    <tr><td style="padding:0 16px 12px;color:#75685D">Temporary password</td><td style="padding:0 16px 12px;text-align:right;font-family:Menlo,Consolas,monospace;font-size:17px;font-weight:700">${escape(password)}</td></tr>
  </table>
  <p style="margin:16px 0 0;line-height:1.5">Open ${escape(where)}, tap <b>Log in</b>, and enter these. You then choose your own password.</p>`
    : `<p style="margin:16px 0 0;line-height:1.5">Open ${escape(where)}, tap <b>Log in</b>, and use <b>${escape(email)}</b> with the password you use already (or tap <i>Forgot password?</i>).</p>`;
  const html = page(`${venue} is approved`, `
  <p style="margin:18px 0 0;line-height:1.5">Dear ${escape(name)},<br>Good news: <b>${escape(venue)}</b> is approved, and you run it on Kuzu Help.</p>
  ${login}
  <p style="margin:16px 0 0;line-height:1.5">Then set your ground's <b>timings</b>, so players can book it.</p>`);
  return { subject, text, html };
}

export function sentBackEmail({ name, venue, note }: { name: string; venue: string; note: string }): Email {
  const where = appUrl() ? `${appUrl()} or the Kuzu Help app` : "the Kuzu Help website or app";
  const subject = `${venue} needs changes`;
  const text = [
    `Kuzu Help: ${venue} needs changes`,
    ``,
    `Dear ${name},`,
    `Thank you for sending ${venue}. Before players can book it, our team asks for this:`,
    ``,
    `"${note}"`,
    ``,
    `Please send it again with this put right: "Register your ground", on ${where}.`,
    ``,
    `Kuzu Help`,
  ].join("\n");
  const html = page(`${venue} needs changes`, `
  <p style="margin:18px 0 0;line-height:1.5">Dear ${escape(name)},<br>Thank you for sending <b>${escape(venue)}</b>. Before players can book it, our team asks for this:</p>
  <p style="margin:16px 0 0;padding:12px 16px;background:#F7F3EE;border-radius:12px;line-height:1.5">${escape(note)}</p>
  <p style="margin:16px 0 0;line-height:1.5">Please send it again with this put right: <b>Register your ground</b>, on ${escape(where)}.</p>`);
  return { subject, text, html };
}
