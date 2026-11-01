#!/usr/bin/env node
// Pages Google can read. The website is a Flutter app: it draws on a canvas
// from JavaScript, and its pages come after a '#' (/#/grounds/venue/<id>),
// which search engines don't index, so they find next to nothing on it.
// This writes plain HTML pages into the web build for the grounds players
// can book (venue_directory; those shown before they have a manager get
// WhatsApp in place of booking): /grounds/, one for each dzongkhag
// (/grounds/thimphu/) and one for each ground (/grounds/thimphu/<name>/),
// each with a button into the app to book; /tournaments/ and one for each
// tournament coming up or being played (/tournaments/<name>/), with its
// teams; plus sitemap.xml and robots.txt (README, 'Showing up on Google').
// People who open one from Google read it as Google does, and its button
// takes them on to the app. It also fills in the home page (web/index.html,
// at the app's address): the grounds and tournaments, and who runs the
// website. scripts/build_web.sh runs it after the
// Flutter build, so a new ground gets its page on the next deploy. Nothing
// to install (Node 18+).
//
//   SUPABASE_URL=... SUPABASE_ANON_KEY=... SITE_URL=https://kuzuhelp.com \
//     node scripts/build_seo_pages.mjs [build/web]
//
// SITE_URL is the website's address, which Google lists the pages under.
// Without it, or if the grounds can't be read, it writes nothing and says
// why: the website still deploys.

import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";

const out = process.argv[2] ?? "build/web";
const supabaseUrl = process.env.SUPABASE_URL?.trim().replace(/\/+$/, "");
const anonKey = process.env.SUPABASE_ANON_KEY?.trim();
const site = process.env.SITE_URL?.trim().replace(/\/+$/, "");

function skip(message) {
  console.warn(`⚠ Pages for Google not written: ${message}`);
  process.exit(0);
}
if (!site) skip("set SITE_URL, the website's address (e.g. https://kuzuhelp.com)");
if (!supabaseUrl || !anonKey) skip("SUPABASE_URL and SUPABASE_ANON_KEY are needed");

/** Rows anyone can read, as a visitor who hasn't logged in. */
async function read(path) {
  const res = await fetch(`${supabaseUrl}/rest/v1/${path}`, {
    headers: { apikey: anonKey, Authorization: `Bearer ${anonKey}` },
  });
  if (!res.ok) throw new Error(`${path.split("?")[0]}: ${res.status} ${await res.text()}`);
  return res.json();
}

let venues, grounds;
try {
  [venues, grounds] = await Promise.all([
    read("venue_directory?select=id,manager_id,name,description,dzongkhag,town,address,phone,whatsapp_number," +
      "cover_url,from_price_nu,sports,avg_rating,review_count,latitude,longitude" +
      "&venue_type=eq.sports_ground&order=dzongkhag,name,id"),
    read("grounds?select=venue_id,name,sport,format,surface,is_indoor,has_floodlights,price_per_hour_nu," +
      "evening_price_nu,evening_from_hour&is_active=is.true&order=name"),
  ]);
} catch (e) {
  skip(`the grounds couldn't be read (${e.message})`);
}

const BHUTAN = 6 * 3600e3; // Bhutan is UTC+6, all year
const today = new Date(Date.now() + BHUTAN).toISOString().slice(0, 10);

// Tournaments: the public ones, published and not over (the database's
// tournament_is_public): once one has finished, been cancelled or had its
// last day, it's hidden, and its page goes on the next build. With the
// teams everyone sees in the app; never players' names or the organiser's
// phone. If they can't be read, the grounds' pages are written all the same.
let tournaments = null, teams = [];
try {
  [tournaments, teams] = await Promise.all([
    read("tournament_list?select=id,venue_id,venue_name,venue_town,venue_dzongkhag,name,season,sport,description," +
      "banner_url,status,format,starts_on,ends_on,day_start_minute,day_end_minute,max_teams,team_count,entry_fee_nu," +
      `registration_opens_at,registration_closes_at&status=eq.published&ends_on=gte.${today}&order=starts_on,name`),
    read("tournament_team_directory?select=id,tournament_id,name&order=name"),
  ]);
} catch (e) {
  tournaments = null;
  console.warn(`⚠ Pages for tournaments not written: they couldn't be read (${e.message})`);
}

// ---------------------------------------------------------------------------
// Words and links.

const esc = (s) =>
  String(s ?? "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
const slug = (s) =>
  String(s).normalize("NFKD").replace(/[\u0300-\u036f]/g, "").toLowerCase()
    .replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "ground";
const SPORTS = { futsal: "Futsal", football: "Football", basketball: "Basketball", badminton: "Badminton" };
const sportLabel = (s) => SPORTS[s] ?? "Other sports";
const nu = (n) => `Nu ${Number(n).toLocaleString("en-IN")}`;
const and = (words) => words.length <= 1 ? words.join("") : `${words.slice(0, -1).join(", ")} and ${words.at(-1)}`;
/** 'futsal and badminton', or 'sports' if it's only others. */
const sportsWords = (sports) => and(sports.filter((s) => SPORTS[s]).map((s) => SPORTS[s].toLowerCase())) || "sports";
/** 'Futsal and other sports', as a sentence starts. */
const sportsSentence = (sports) => {
  const words = and([...new Set(sports.map((s) => sportLabel(s).toLowerCase()))]);
  return words[0].toUpperCase() + words.slice(1);
};
const cap = (s) => s[0].toUpperCase() + s.slice(1);
/** Which of the four sports the grounds in [list] have, in SPORTS' order. */
const sportsOf = (list) => Object.keys(SPORTS).filter((s) => list.some((v) => v.sports.includes(s)));
/** 'Futsal and football grounds in Thimphu', or 'Sports grounds in Thimphu' if none of the four. */
function groundsHeading(dz, list) {
  const named = sportsOf(list).map((s) => SPORTS[s].toLowerCase());
  return cap(named.length ? `${and(named)} grounds in ${dz}` : `sports grounds in ${dz}`);
}
const hour =(h) => h % 24 === 0 ? "midnight" : h === 12 ? "noon" : h < 12 ? `${h} am` : `${h - 12} pm`;
const stars = (v) => v.review_count > 0
  ? `★ ${Number(v.avg_rating).toFixed(1)} (${v.review_count} review${v.review_count === 1 ? "" : "s"})`
  : "";
/** Places joined with commas, each named once: a town typed as 'Babesa, Thimphu' in Thimphu reads 'Babesa, Thimphu'. */
const places = (...parts) => parts.flatMap((p) => String(p ?? "").split(","))
  .map((p) => p.trim()).filter(Boolean)
  .filter((p, i, a) => a.findIndex((o) => o.toLowerCase() === p.toLowerCase()) === i)
  .join(", ");
const place = (v) => places(v.town, v.dzongkhag);
const GOOGLE_PLAY = "https://play.google.com/store/apps/details?id=bt.kuzuhelp.app";
const APP_STORE = "https://apps.apple.com/app/id6818068893";
// Kuzu Help's Facebook Page: every page links to it, and the home page tells
// Google it's the website's own.
const FACEBOOK = "https://www.facebook.com/p/Kuzu-Help-61595839058609/";
// The app's page for a ground, where players see its free times and book.
const appLink = (v) => `/#/grounds/venue/${v.id}`;
// Shown before it has a manager: players message it on WhatsApp, and can't book it yet.
const beforeManager = (v) => v.manager_id == null;
/** WhatsApp to it, saying they found it on Kuzu Help (AppStrings.venueGreeting). */
const whatsappLink = (v) =>
  `https://wa.me/${String(v.whatsapp_number || v.phone).replace(/\D/g, "")}?text=${encodeURIComponent(
    `Kuzuzangpo! I found ${v.name} on Kuzu Help and would like to ask about booking a time.`,
  )}`;

// Each ground's address on the site: its dzongkhag, then its name, made
// different if two in a dzongkhag share one.
const byDzongkhag = new Map();
for (const v of venues) {
  const list = byDzongkhag.get(v.dzongkhag) ?? [];
  const base = slug(v.name);
  v.path = `/grounds/${slug(v.dzongkhag)}/${list.some((o) => o.slugName === base) ? `${base}-${v.id.slice(0, 6)}` : base}/`;
  v.slugName = base;
  v.grounds = grounds.filter((g) => g.venue_id === v.id);
  list.push(v);
  byDzongkhag.set(v.dzongkhag, list);
}
const dzongkhagPath = (dz) => `/grounds/${slug(dz)}/`;

// ---------------------------------------------------------------------------
// Tournaments' words. Their state is as of the build, which runs every night.

const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
/** '25 Oct 2026' (or '25 Oct') from '2026-10-25'. */
const dayWords = (date, year = true) => {
  const [y, m, d] = date.split("-").map(Number);
  return `${d} ${MONTHS[m - 1]}${year ? ` ${y}` : ""}`;
};
/** '25–26 Oct 2026', '30 Oct – 2 Nov 2026', or the one day. */
function dateRange(from, to) {
  if (from === to) return dayWords(from);
  if (from.slice(0, 4) !== to.slice(0, 4)) return `${dayWords(from)} – ${dayWords(to)}`;
  if (from.slice(0, 7) !== to.slice(0, 7)) return `${dayWords(from, false)} – ${dayWords(to)}`;
  return `${Number(from.slice(8))}–${dayWords(to)}`;
}
const clock = (h, m) => m === 0 ? hour(h) : `${h % 12 || 12}:${String(m).padStart(2, "0")} ${h < 12 ? "am" : "pm"}`;
/** A Bhutan day and a minute of it, as schema.org wants: '2026-10-25T09:00:00+06:00'. */
const at = (date, minute) => {
  const m = Math.min(Math.max(minute, 0), 24 * 60 - 1);
  return `${date}T${String(Math.floor(m / 60)).padStart(2, "0")}:${String(m % 60).padStart(2, "0")}:00+06:00`;
};
/** An instant, as Bhutan reads it: '24 Oct, 6 pm'; midnight is the end of the day before ('24 Oct'). */
function momentWords(instant) {
  const local = new Date(Date.parse(instant) + BHUTAN);
  const [h, m] = [local.getUTCHours(), local.getUTCMinutes()];
  if (h === 0 && m === 0) return dayWords(new Date(local.getTime() - 864e5).toISOString().slice(0, 10), false);
  return `${dayWords(local.toISOString().slice(0, 10), false)}, ${clock(h, m)}`;
}
const FORMATS = { groups_knockout: "groups, then knockouts", league: "a league", knockout: "knockouts" };

/** Where a tournament is: being played, or coming up (and whether teams can register). */
function stateOf(t) {
  if (today >= t.starts_on) return { label: "Being played now", sentence: "It's being played now." };
  const now = Date.now();
  const opens = t.registration_opens_at;
  const closes = t.registration_closes_at ?? at(t.starts_on, t.day_start_minute ?? 9 * 60);
  if (opens && now < Date.parse(opens)) {
    return { label: "Coming up", sentence: `Teams can register from ${momentWords(opens)}.` };
  }
  if (now < Date.parse(closes)) {
    return { label: "Teams can register", open: true, sentence: `Teams can register until ${momentWords(closes)}.` };
  }
  return { label: "Coming up", sentence: "Registration has closed." };
}

// Each tournament's address on the site: its name and season, made
// different if two share one; with its venue's page, if it has one.
const venueById = new Map(venues.map((v) => [v.id, v]));
const tournamentSlugs = new Set();
for (const t of tournaments ?? []) {
  t.title = t.season && !t.name.includes(t.season) ? `${t.name} ${t.season}` : t.name;
  const base = slug(t.title);
  t.path = `/tournaments/${tournamentSlugs.has(base) ? `${base}-${t.id.slice(0, 6)}` : base}/`;
  tournamentSlugs.add(base);
  t.where = places(t.venue_town, t.venue_dzongkhag);
  t.venue = venueById.get(t.venue_id);
  t.teams = teams.filter((x) => x.tournament_id === t.id);
  t.state = stateOf(t);
}
const hasTournaments = (tournaments ?? []).length > 0;
/** Up to 6 of the tournaments that pass [test], soonest first, for a ground's or dzongkhag's page. */
const shownTournaments = (test) => (tournaments ?? []).filter(test).slice(0, 6);

// ---------------------------------------------------------------------------
// The pages.

function page({ path, title, description, image, jsonLd, body }) {
  const url = site + path;
  // Opened from Google or another website: keep where they came from, so a
  // visit that goes on to the app counts as from there (WebReferrer in the
  // app). Not a redirect: Google's rules count sending visitors somewhere
  // other than the page it read as spam, and the app is slow to load.
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<script>
if (document.referrer && new URL(document.referrer).host !== location.host) {
  try { sessionStorage.setItem("kuzu-referrer", document.referrer); } catch (e) {}
}
</script>
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(title)}</title>
<meta name="description" content="${esc(description)}">
<link rel="canonical" href="${esc(url)}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="Kuzu Help">
<meta property="og:title" content="${esc(title)}">
<meta property="og:description" content="${esc(description)}">
<meta property="og:url" content="${esc(url)}">
<meta property="og:image" content="${esc(image || `${site}/icons/Icon-512.png?v=3`)}">
<meta name="theme-color" content="#5E1A0F">
<link rel="icon" type="image/png" href="/favicon.png">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="https://fonts.googleapis.com/css2?family=Bricolage+Grotesque:opsz,wght@12..96,800&family=Figtree:wght@400;600&display=swap" rel="stylesheet">
<link rel="stylesheet" href="/grounds/style.css">
<script type="application/ld+json">${JSON.stringify(jsonLd).replace(/</g, "\\u003c")}</script>
</head>
<body>
<header><div class="bar">
  <a class="brand" href="/grounds/"><img src="/favicon.png" alt="" width="36" height="36">Kuzu Help</a>
  <a class="open" href="/#/">Open the app</a>
</div></header>
<main>
${body}
</main>
<footer>
  <p><a href="/grounds/">Sports grounds</a>${hasTournaments ? ` · <a href="/tournaments/">Tournaments</a>` : ""}</p>
  <p><b>Run a sports ground?</b> Players in Bhutan book on Kuzu Help. <a href="/#/register-ground">Register your ground</a></p>
  <p>Get the app: <a href="${GOOGLE_PLAY}">Google Play</a> · <a href="${APP_STORE}">App Store</a></p>
  <p>© Kuzu Help · Bhutan · <a href="${FACEBOOK}">Facebook</a> · <a href="/privacy.html">Privacy</a></p>
</footer>
</body>
</html>
`;
}

const crumbs = (items) => ({
  "@type": "BreadcrumbList",
  itemListElement: items.map(([name, path], i) => ({ "@type": "ListItem", position: i + 1, name, item: site + path })),
});

function card(v) {
  const facts = [
    place(v), sportsSentence(v.sports), v.from_price_nu ? `from ${nu(v.from_price_nu)} an hour` : "",
    beforeManager(v) ? "WhatsApp to book" : stars(v),
  ].filter(Boolean);
  return `<li class="card"><a href="${esc(v.path)}"><b>${esc(v.name)}</b><span>${esc(facts.join(" · "))}</span></a></li>`;
}

function groundLine(g) {
  const about = [
    sportLabel(g.sport).toLowerCase(), g.format, g.surface, g.is_indoor ? "indoor" : "outdoor",
    g.has_floodlights ? "floodlights" : "",
  ].filter(Boolean).join(", ");
  const evening = g.evening_price_nu && g.evening_price_nu !== g.price_per_hour_nu
    ? ` (${nu(g.evening_price_nu)} from ${hour(g.evening_from_hour)})`
    : "";
  // No price yet: a ground shown before it has a manager.
  const price = g.price_per_hour_nu ? `${nu(g.price_per_hour_nu)} an hour${evening}` : "Ask them for the price";
  return `<li><b>${esc(g.name)}</b>: ${esc(about)}. ${esc(price)}.</li>`;
}

function tournamentCard(t) {
  const facts = [`${sportLabel(t.sport)} tournament`, t.where, dateRange(t.starts_on, t.ends_on), t.state.label].filter(Boolean);
  return `<li class="card"><a href="${esc(t.path)}"><b>${esc(t.title)}</b><span>${esc(facts.join(" · "))}</span></a></li>`;
}

/** A section of tournaments on a ground's or dzongkhag's page, or nothing. */
function tournamentSection(heading, test) {
  const shown = shownTournaments(test);
  return shown.length ? `<h2>${esc(heading)}</h2>\n<ul class="cards">${shown.map(tournamentCard).join("\n")}</ul>` : "";
}

function venuePage(v) {
  const others = (byDzongkhag.get(v.dzongkhag) ?? []).filter((o) => o !== v).slice(0, 8);
  const prices = v.grounds.flatMap((g) => [g.price_per_hour_nu, g.evening_price_nu]).filter(Boolean);
  const where = place(v);
  const early = beforeManager(v);
  const title = `${v.name}: ${sportsWords(v.sports)} in ${where} · ${early ? "Kuzu Help" : "Book on Kuzu Help"}`;
  const description = early
    ? `${v.name} in ${where}: ${sportsWords(v.sports)}` +
      (v.from_price_nu ? ` from ${nu(v.from_price_nu)} an hour` : "") +
      ". Message them on WhatsApp for free times and prices: booking on Kuzu Help opens soon."
    : `Book ${v.name} in ${where}: ${sportsWords(v.sports)}` +
      (v.from_price_nu ? ` from ${nu(v.from_price_nu)} an hour` : "") +
      `. See its free times${v.review_count ? " and reviews" : ""}, and book in a minute on Kuzu Help.`;
  const directions = v.latitude != null
    ? ` <a href="https://www.google.com/maps/search/?api=1&amp;query=${v.latitude},${v.longitude}">Directions</a>`
    : "";
  return page({
    path: v.path,
    title,
    description,
    image: v.cover_url,
    jsonLd: {
      "@context": "https://schema.org",
      "@graph": [
        {
          "@type": "SportsActivityLocation",
          name: v.name,
          description: v.description || undefined,
          url: site + v.path,
          image: v.cover_url || undefined,
          address: {
            "@type": "PostalAddress",
            streetAddress: v.address || undefined,
            addressLocality: v.town || v.dzongkhag,
            addressRegion: v.dzongkhag,
            addressCountry: "BT",
          },
          geo: v.latitude != null ? { "@type": "GeoCoordinates", latitude: v.latitude, longitude: v.longitude } : undefined,
          priceRange: prices.length
            ? `${nu(Math.min(...prices))}${Math.max(...prices) > Math.min(...prices) ? `–${Math.max(...prices).toLocaleString("en-IN")}` : ""}`
            : undefined,
          aggregateRating: v.review_count > 0
            ? { "@type": "AggregateRating", ratingValue: Number(Number(v.avg_rating).toFixed(1)), reviewCount: v.review_count, bestRating: 5 }
            : undefined,
        },
        crumbs([["Grounds", "/grounds/"], [v.dzongkhag, dzongkhagPath(v.dzongkhag)], [v.name, v.path]]),
      ],
    },
    body: `<nav class="crumbs"><a href="/grounds/">Grounds</a> › <a href="${esc(dzongkhagPath(v.dzongkhag))}">${esc(v.dzongkhag)}</a></nav>
<h1>${esc(v.name)}</h1>
<p class="lead">${esc(sportsSentence(v.sports))} in ${esc(where)}.${v.from_price_nu ? ` From ${esc(nu(v.from_price_nu))} an hour.` : ""} ${esc(early ? "" : stars(v))}</p>
${early
  ? `<p>Booking on Kuzu Help opens soon. Until then, message them on WhatsApp for free times and prices: ${esc(String(v.whatsapp_number || v.phone).replace(/^\+975(?=\d)/, "+975 "))}.</p>
<p><a class="button" href="${esc(whatsappLink(v))}">Message on WhatsApp</a> <a href="${esc(appLink(v))}">See it in the app</a></p>`
  : `<p><a class="button" href="${esc(appLink(v))}">See free times and book</a></p>`}
${v.cover_url ? `<img class="cover" src="${esc(v.cover_url)}" alt="${esc(v.name)}" loading="lazy">` : ""}
${v.description ? `<p>${esc(v.description)}</p>` : ""}
${v.grounds.length ? `<h2>Grounds and prices</h2>\n<ul class="grounds">${v.grounds.map(groundLine).join("\n")}</ul>` : ""}
<h2>Where it is</h2>
<p>${esc(places(v.address, where))}.${directions}</p>
${tournamentSection("Tournaments here", (t) => t.venue_id === v.id)}
${others.length ? `<h2>More grounds in ${esc(v.dzongkhag)}</h2>\n<ul class="cards">${others.map(card).join("\n")}</ul>` : ""}`,
  });
}

function dzongkhagPage(dz, list) {
  const sports = sportsOf(list);
  const hasOthers = list.some((v) => v.sports.some((s) => !SPORTS[s]));
  const heading = groundsHeading(dz, list);
  const sections = [...sports, ...(hasOthers ? ["other"] : [])].map((s) => {
    const here = list.filter((v) => (s === "other" ? v.sports.some((x) => !SPORTS[x]) : v.sports.includes(s)));
    const name = s === "other" ? `Other sports in ${dz}` : `${SPORTS[s]} in ${dz}`;
    return `<h2>${esc(name)}</h2>\n<ul class="cards">${here.map(card).join("\n")}</ul>`;
  });
  return page({
    path: dzongkhagPath(dz),
    title: `${heading} · Book online · Kuzu Help`,
    description: `${list.length} sports ground${list.length === 1 ? "" : "s"} in ${dz} to book on Kuzu Help: ` +
      `${sportsWords([...sports, ...(hasOthers ? ["other"] : [])])}. See free times, prices and reviews, and book in a minute.`,
    jsonLd: {
      "@context": "https://schema.org",
      "@graph": [
        {
          "@type": "ItemList",
          name: heading,
          itemListElement: list.map((v, i) => ({ "@type": "ListItem", position: i + 1, url: site + v.path, name: v.name })),
        },
        crumbs([["Grounds", "/grounds/"], [dz, dzongkhagPath(dz)]]),
      ],
    },
    body: `<nav class="crumbs"><a href="/grounds/">Grounds</a></nav>
<h1>${esc(heading)}</h1>
<p class="lead">${list.length} ground${list.length === 1 ? "" : "s"} on Kuzu Help. See their free times, prices and reviews, and book in a minute: no calls to find a free slot.</p>
<p><a class="button" href="/#/grounds">Find a free time</a></p>
${sections.join("\n")}
${tournamentSection(`Tournaments in ${dz}`, (t) => t.venue_dzongkhag === dz)}`,
  });
}

function indexPage() {
  const dzongkhags = [...byDzongkhag.keys()];
  // The sports there are grounds for, which Google matches searches such as
  // 'book futsal ground in bhutan' to; all four until the first ground joins.
  const named = (venues.length ? sportsOf(venues) : Object.keys(SPORTS)).map((s) => SPORTS[s].toLowerCase());
  const kinds = named.length ? and(named) : "sports";
  return page({
    path: "/grounds/",
    title: `Book ${kinds} grounds in Bhutan · Kuzu Help`,
    // Google shows it under the link: no count until there's a ground to count.
    description: venues.length
      ? `Book sports grounds across Bhutan on Kuzu Help: ${venues.length} ground${venues.length === 1 ? "" : "s"}` +
        `${dzongkhags.length ? ` in ${and(dzongkhags)}` : ""}. See free times, prices and reviews, and book in a minute.`
      : "Book futsal, football, basketball and badminton grounds across Bhutan on Kuzu Help. " +
        "See free times, prices and reviews, and book in a minute.",
    jsonLd: {
      "@context": "https://schema.org",
      "@graph": [crumbs([["Grounds", "/grounds/"]])],
    },
    body: `<h1>${esc(cap(kinds))} grounds in Bhutan</h1>
<p class="lead">${esc(cap(kinds))} grounds you can book on Kuzu Help. See their free times, prices and reviews, and book in a minute.</p>
<p><a class="button" href="/#/grounds">Find a free time</a></p>
${dzongkhags.length
  ? dzongkhags.map((dz) => `<h2><a href="${esc(dzongkhagPath(dz))}">${esc(dz)}</a></h2>\n<ul class="cards">${byDzongkhag.get(dz).map(card).join("\n")}</ul>`).join("\n")
  : "<p>The first grounds are joining now: check back soon.</p>"}`,
  });
}

function tournamentPage(t) {
  const sport = sportLabel(t.sport);
  const when = dateRange(t.starts_on, t.ends_on);
  const venue = places(t.venue_name, t.where);
  const venueHtml = t.venue
    ? `<a href="${esc(t.venue.path)}">${esc(t.venue_name)}</a>${t.where ? `, ${esc(t.where)}` : ""}`
    : esc(venue);
  const app = `/#/tournaments/${t.id}`;
  const buttons = t.state.open
    ? `<a class="button" href="${esc(`${app}/register`)}">Register a team</a> <a href="${esc(app)}">See it in the app</a>`
    : `<a class="button" href="${esc(app)}">See the tournament</a>`;
  const facts = [
    `<li><b>Format</b>: played as ${esc(FORMATS[t.format] ?? "matches")}.</li>`,
    `<li><b>Teams</b>: ${t.team_count} of ${t.max_teams} confirmed.</li>`,
    t.entry_fee_nu > 0 ? `<li><b>Entry fee</b>: ${esc(nu(t.entry_fee_nu))} a team.</li>` : "",
    `<li><b>When</b>: ${esc(when)}.</li>`,
  ].filter(Boolean);
  return page({
    path: t.path,
    title: `${t.title}: ${sport.toLowerCase()} tournament in ${t.where || "Bhutan"} · Kuzu Help`,
    description: `${sport} tournament at ${venue}, ${when}. ${t.state.sentence} See the teams and fixtures on Kuzu Help.`,
    image: t.banner_url,
    jsonLd: {
      "@context": "https://schema.org",
      "@graph": [
        {
          "@type": "SportsEvent",
          name: t.title,
          sport,
          description: t.description || undefined,
          url: site + t.path,
          image: t.banner_url || undefined,
          startDate: at(t.starts_on, t.day_start_minute ?? 9 * 60),
          endDate: at(t.ends_on, t.day_end_minute ?? 18 * 60),
          eventStatus: "https://schema.org/EventScheduled",
          eventAttendanceMode: "https://schema.org/OfflineEventAttendanceMode",
          location: {
            "@type": "Place",
            name: t.venue_name,
            url: t.venue ? site + t.venue.path : undefined,
            address: {
              "@type": "PostalAddress",
              addressLocality: t.venue_town || t.venue_dzongkhag,
              addressRegion: t.venue_dzongkhag,
              addressCountry: "BT",
            },
          },
          competitor: t.teams.length ? t.teams.map((x) => ({ "@type": "SportsTeam", name: x.name })) : undefined,
        },
        crumbs([["Tournaments", "/tournaments/"], [t.title, t.path]]),
      ],
    },
    body: `<nav class="crumbs"><a href="/tournaments/">Tournaments</a></nav>
<h1>${esc(t.title)}</h1>
<p class="lead">${esc(sport)} tournament at ${venueHtml}, ${esc(when)}. ${esc(t.state.sentence)}</p>
<p>${buttons}</p>
${t.banner_url ? `<img class="cover" src="${esc(t.banner_url)}" alt="${esc(t.title)}" loading="lazy">` : ""}
${t.description ? `<p>${esc(t.description)}</p>` : ""}
<h2>About it</h2>
<ul class="grounds">${facts.join("\n")}</ul>
${t.teams.length ? `<h2>Teams</h2>\n<ul class="grounds">${t.teams.map((x) => `<li>${esc(x.name)}</li>`).join("\n")}</ul>` : ""}
<h2>Where it's played</h2>
${t.venue ? `<ul class="cards">${card(t.venue)}</ul>` : `<p>${esc(venue)}.</p>`}`,
  });
}

function tournamentsIndexPage() {
  const all = tournaments;
  const playing = all.filter((t) => today >= t.starts_on);
  const sports = [...new Set(all.map((t) => sportLabel(t.sport).toLowerCase()))];
  const heading = `${and(sports)} tournaments in Bhutan`;
  const section = (name, list) => list.length ? `<h2>${esc(name)}</h2>\n<ul class="cards">${list.map(tournamentCard).join("\n")}</ul>` : "";
  return page({
    path: "/tournaments/",
    title: `${heading[0].toUpperCase()}${heading.slice(1)} · Kuzu Help`,
    description: `${all.length} tournament${all.length === 1 ? "" : "s"} coming up or being played on Kuzu Help. ` +
      "See the fixtures and teams, and register your team.",
    jsonLd: {
      "@context": "https://schema.org",
      "@graph": [
        {
          "@type": "ItemList",
          name: heading,
          itemListElement: all.map((t, i) => ({ "@type": "ListItem", position: i + 1, url: site + t.path, name: t.title })),
        },
        crumbs([["Tournaments", "/tournaments/"]]),
      ],
    },
    body: `<h1>Tournaments in Bhutan</h1>
<p class="lead">${esc(`${and(sports)[0].toUpperCase()}${and(sports).slice(1)}`)} tournaments run on Kuzu Help. See the fixtures and teams, and register your team.</p>
<p><a class="button" href="/#/tournaments">See them in the app</a></p>
${section("Being played now", playing)}
${section("Coming up", all.filter((t) => !playing.includes(t)))}`,
  });
}

// The home page's parts (web/index.html), in place of its kh: comments.
const HOME_GROUNDS = 12; // a dzongkhag's grounds shown there; its page has the rest

function homeGrounds() {
  return [...byDzongkhag].map(([dz, list]) => {
    const more = list.length > HOME_GROUNDS
      ? `\n<p><a href="${esc(dzongkhagPath(dz))}">All ${list.length} grounds in ${esc(dz)}</a></p>`
      : "";
    return `<h3><a href="${esc(dzongkhagPath(dz))}">${esc(groundsHeading(dz, list))}</a></h3>\n` +
      `<ul class="cards">${list.slice(0, HOME_GROUNDS).map(card).join("\n")}</ul>${more}`;
  }).join("\n");
}

function homeTournaments() {
  if (!hasTournaments) return "";
  const more = tournaments.length > 6 ? `\n<p><a href="/tournaments/">All ${tournaments.length} tournaments</a></p>` : "";
  return `<ul class="cards">${shownTournaments(() => true).map(tournamentCard).join("\n")}</ul>${more}`;
}

// Who runs the website, with their Facebook Page and apps, which Google then
// ties to it under the one name.
const homeData = {
  "@context": "https://schema.org",
  "@graph": [
    { "@type": "WebSite", name: "Kuzu Help", url: `${site}/` },
    {
      "@type": "Organization",
      name: "Kuzu Help",
      url: `${site}/`,
      logo: `${site}/icons/Icon-512.png`,
      sameAs: [FACEBOOK, GOOGLE_PLAY, APP_STORE],
    },
  ],
};

const STYLE = `:root{--ink:#2B1D14;--muted:#5E4A3A;--saffron:#C95F12;--kemar:#A8391B;--roof:#6E1F12;--paper:#FFFDF8;--line:#EADFCB;--band:#F5B82E;--card:#FFF7E8}
*{box-sizing:border-box}
body{margin:0;background:var(--paper);color:var(--ink);font:17px/1.6 Figtree,"Segoe UI",Helvetica,sans-serif}
header{background:var(--roof);border-bottom:5px solid var(--band)}
.bar{max-width:760px;margin:0 auto;padding:12px 16px;display:flex;align-items:center;justify-content:space-between;gap:12px}
.brand{display:flex;align-items:center;gap:10px;color:#FBF6EC;text-decoration:none;font:800 22px/1 "Bricolage Grotesque",Figtree,sans-serif}
.brand img{display:block}
.open{color:#FBF6EC;font-weight:600}
main{max-width:760px;margin:0 auto;padding:24px 16px 48px}
h1{font:800 36px/1.15 "Bricolage Grotesque",Figtree,sans-serif;margin:8px 0 10px;letter-spacing:-.5px}
h2{font:800 22px/1.3 "Bricolage Grotesque",Figtree,sans-serif;margin:36px 0 10px;color:var(--roof)}
h2 a{color:inherit}
.lead{color:var(--muted);font-size:18px;margin:0 0 16px}
a{color:var(--kemar)} a:hover{color:var(--roof)}
a:focus-visible{outline:3px solid var(--band);outline-offset:2px}
.crumbs{font-size:15px;color:var(--muted)}
.button{display:inline-block;background:var(--saffron);color:#fff;text-decoration:none;font-weight:600;padding:12px 20px;border-radius:12px}
.button:hover{background:var(--kemar);color:#fff}
.button+a{margin-left:12px;white-space:nowrap}
.cover{display:block;width:100%;max-height:360px;object-fit:cover;border-radius:16px;margin:16px 0}
.cards{list-style:none;padding:0;margin:0;display:grid;gap:10px}
.card a{display:block;border:2px solid var(--line);border-radius:14px;padding:14px 16px;background:var(--card);text-decoration:none;color:var(--ink)}
.card a:hover{border-color:var(--saffron)}
.card b{display:block;font-size:18px}
.card span{color:var(--muted);font-size:15px}
.grounds{padding-left:20px} .grounds li{margin:6px 0}
footer{border-top:1px solid var(--line);color:var(--muted);font-size:15px;text-align:center;padding:16px}
footer p{margin:6px auto;max-width:60ch}
@media (max-width:560px){h1{font-size:30px} body{font-size:16px}}
`;

// ---------------------------------------------------------------------------

function write(path, content) {
  const file = join(out, path.endsWith("/") ? `${path}index.html` : path);
  mkdirSync(join(file, ".."), { recursive: true });
  writeFileSync(file, content);
}

write("/grounds/style.css", STYLE);
write("/grounds/", indexPage());
for (const [dz, list] of byDzongkhag) write(dzongkhagPath(dz), dzongkhagPage(dz, list));
for (const v of venues) write(v.path, venuePage(v));
const tournamentPages = tournaments ?? [];
if (hasTournaments) write("/tournaments/", tournamentsIndexPage());
for (const t of tournamentPages) write(t.path, tournamentPage(t));

const home = join(out, "index.html");
if (existsSync(home)) {
  // Functions, so a '$' in a ground's name stays as it is.
  writeFileSync(home, readFileSync(home, "utf8")
    .replace("<!--kh:data-->", () =>
      `<script type="application/ld+json">${JSON.stringify(homeData).replace(/</g, "\\u003c")}</script>`)
    .replace("<!--kh:grounds-->", homeGrounds)
    .replace("<!--kh:tournaments-->", homeTournaments));
}

const urls = [
  "/", "/grounds/", ...[...byDzongkhag.keys()].map(dzongkhagPath), ...venues.map((v) => v.path),
  ...(hasTournaments ? ["/tournaments/", ...tournamentPages.map((t) => t.path)] : []),
];
write("/sitemap.xml", `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${urls.map((p) => `  <url><loc>${esc(site + p)}</loc></url>`).join("\n")}
</urlset>
`);
write("/robots.txt", `User-agent: *\nAllow: /\n\nSitemap: ${site}/sitemap.xml\n`);

console.log(`✓ Pages for Google: ${venues.length} grounds in ${byDzongkhag.size} dzongkhag${byDzongkhag.size === 1 ? "" : "s"}, ` +
  `${tournamentPages.length} tournament${tournamentPages.length === 1 ? "" : "s"}, and sitemap.xml (${urls.length} pages)`);
