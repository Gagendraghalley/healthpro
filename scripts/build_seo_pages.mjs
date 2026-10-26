#!/usr/bin/env node
// Pages Google can read. The website is a Flutter app: it draws on a canvas
// from JavaScript, and its pages come after a '#' (/#/grounds/venue/<id>),
// which search engines don't index, so they find next to nothing on it.
// This writes plain HTML pages into the web build for the grounds players
// can book (venue_directory): /grounds/, one for each dzongkhag
// (/grounds/thimphu/) and one for each ground (/grounds/thimphu/<name>/),
// each with a button into the app to book, plus sitemap.xml and robots.txt
// (README, 'Showing up on Google'). scripts/build_web.sh runs it after the
// Flutter build, so a new ground gets its page on the next deploy. Nothing
// to install (Node 18+).
//
//   SUPABASE_URL=... SUPABASE_ANON_KEY=... SITE_URL=https://kuzuhelp.com \
//     node scripts/build_seo_pages.mjs [build/web]
//
// SITE_URL is the website's address, which Google lists the pages under.
// Without it, or if the grounds can't be read, it writes nothing and says
// why: the website still deploys.

import { mkdirSync, writeFileSync } from "node:fs";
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
    read("venue_directory?select=id,name,description,dzongkhag,town,address,cover_url,from_price_nu,sports," +
      "avg_rating,review_count,latitude,longitude&venue_type=eq.sports_ground&order=dzongkhag,name,id"),
    read("grounds?select=venue_id,name,sport,format,surface,is_indoor,has_floodlights,price_per_hour_nu," +
      "evening_price_nu,evening_from_hour&is_active=is.true&order=name"),
  ]);
} catch (e) {
  skip(`the grounds couldn't be read (${e.message})`);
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
const hour = (h) => h % 24 === 0 ? "midnight" : h === 12 ? "noon" : h < 12 ? `${h} am` : `${h - 12} pm`;
const stars = (v) => v.review_count > 0
  ? `★ ${Number(v.avg_rating).toFixed(1)} (${v.review_count} review${v.review_count === 1 ? "" : "s"})`
  : "";
const place = (v) => [v.town, v.dzongkhag].filter(Boolean).filter((p, i, a) => a.indexOf(p) === i).join(", ");
// The app's page for a ground, where players see its free times and book.
const appLink = (v) => `/#/grounds/venue/${v.id}`;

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
// The pages.

function page({ path, title, description, image, jsonLd, body }) {
  const url = site + path;
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(title)}</title>
<meta name="description" content="${esc(description)}">
<link rel="canonical" href="${esc(url)}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="Kuzu Help">
<meta property="og:title" content="${esc(title)}">
<meta property="og:description" content="${esc(description)}">
<meta property="og:url" content="${esc(url)}">
<meta property="og:image" content="${esc(image || `${site}/icons/Icon-512.png?v=2`)}">
<meta name="theme-color" content="#5E1A0F">
<link rel="icon" type="image/png" href="/favicon.png">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="https://fonts.googleapis.com/css2?family=Bricolage+Grotesque:opsz,wght@12..96,800&family=Figtree:wght@400;600&display=swap" rel="stylesheet">
<link rel="stylesheet" href="/grounds/style.css">
<script type="application/ld+json">${JSON.stringify(jsonLd).replace(/</g, "\\u003c")}</script>
</head>
<body>
<header><div class="bar">
  <a class="brand" href="/grounds/"><img src="/icons/Icon-192.png" alt="" width="36" height="36">Kuzu Help</a>
  <a class="open" href="/">Open the app</a>
</div></header>
<main>
${body}
</main>
<footer>
  <p><b>Run a sports ground?</b> Players in Bhutan book on Kuzu Help. <a href="/#/register-ground">Register your ground</a></p>
  <p>Get the app: <a href="https://play.google.com/store/apps/details?id=bt.kuzuhelp.app">Google Play</a> · <a href="https://apps.apple.com/app/id6818068893">App Store</a></p>
  <p>© Kuzu Help · Bhutan · <a href="/privacy.html">Privacy</a></p>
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
  const facts = [place(v), sportsSentence(v.sports), v.from_price_nu ? `from ${nu(v.from_price_nu)} an hour` : "", stars(v)]
    .filter(Boolean);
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
  return `<li><b>${esc(g.name)}</b>: ${esc(about)}. ${esc(nu(g.price_per_hour_nu))} an hour${esc(evening)}.</li>`;
}

function venuePage(v) {
  const others = (byDzongkhag.get(v.dzongkhag) ?? []).filter((o) => o !== v).slice(0, 8);
  const prices = v.grounds.flatMap((g) => [g.price_per_hour_nu, g.evening_price_nu]).filter(Boolean);
  const where = place(v);
  const title = `${v.name}: ${sportsWords(v.sports)} in ${where} · Book on Kuzu Help`;
  const description = `Book ${v.name} in ${where}: ${sportsWords(v.sports)}` +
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
<p class="lead">${esc(sportsSentence(v.sports))} in ${esc(where)}.${v.from_price_nu ? ` From ${esc(nu(v.from_price_nu))} an hour.` : ""} ${esc(stars(v))}</p>
<p><a class="button" href="${esc(appLink(v))}">See free times and book</a></p>
${v.cover_url ? `<img class="cover" src="${esc(v.cover_url)}" alt="${esc(v.name)}" loading="lazy">` : ""}
${v.description ? `<p>${esc(v.description)}</p>` : ""}
${v.grounds.length ? `<h2>Grounds and prices</h2>\n<ul class="grounds">${v.grounds.map(groundLine).join("\n")}</ul>` : ""}
<h2>Where it is</h2>
<p>${esc([v.address, where].filter(Boolean).join(", "))}.${directions}</p>
${others.length ? `<h2>More grounds in ${esc(v.dzongkhag)}</h2>\n<ul class="cards">${others.map(card).join("\n")}</ul>` : ""}`,
  });
}

function dzongkhagPage(dz, list) {
  const sports = Object.keys(SPORTS).filter((s) => list.some((v) => v.sports.includes(s)));
  const hasOthers = list.some((v) => v.sports.some((s) => !SPORTS[s]));
  const named = sports.map((s) => SPORTS[s].toLowerCase());
  const heading = named.length ? `${and(named)} grounds in ${dz}` : `Sports grounds in ${dz}`;
  const sections = [...sports, ...(hasOthers ? ["other"] : [])].map((s) => {
    const here = list.filter((v) => (s === "other" ? v.sports.some((x) => !SPORTS[x]) : v.sports.includes(s)));
    const name = s === "other" ? `Other sports in ${dz}` : `${SPORTS[s]} in ${dz}`;
    return `<h2>${esc(name)}</h2>\n<ul class="cards">${here.map(card).join("\n")}</ul>`;
  });
  return page({
    path: dzongkhagPath(dz),
    title: `${heading[0].toUpperCase()}${heading.slice(1)} · Book online · Kuzu Help`,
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
<h1>Sports grounds in ${esc(dz)}</h1>
<p class="lead">${list.length} ground${list.length === 1 ? "" : "s"} you can book on Kuzu Help. See their free times, prices and reviews, and book in a minute: no calls to find a free slot.</p>
<p><a class="button" href="/#/grounds">Find a free time</a></p>
${sections.join("\n")}`,
  });
}

function indexPage() {
  const dzongkhags = [...byDzongkhag.keys()];
  return page({
    path: "/grounds/",
    title: "Book futsal, football, basketball and badminton grounds in Bhutan · Kuzu Help",
    description: `Book sports grounds across Bhutan on Kuzu Help: ${venues.length} ground${venues.length === 1 ? "" : "s"}` +
      `${dzongkhags.length ? ` in ${and(dzongkhags)}` : ""}. See free times, prices and reviews, and book in a minute.`,
    jsonLd: {
      "@context": "https://schema.org",
      "@graph": [
        { "@type": "WebSite", name: "Kuzu Help", url: `${site}/` },
        crumbs([["Grounds", "/grounds/"]]),
      ],
    },
    body: `<h1>Sports grounds in Bhutan</h1>
<p class="lead">Futsal, football, basketball and badminton grounds you can book on Kuzu Help. See their free times, prices and reviews, and book in a minute.</p>
<p><a class="button" href="/#/grounds">Find a free time</a></p>
${dzongkhags.length
  ? dzongkhags.map((dz) => `<h2><a href="${esc(dzongkhagPath(dz))}">${esc(dz)}</a></h2>\n<ul class="cards">${byDzongkhag.get(dz).map(card).join("\n")}</ul>`).join("\n")
  : "<p>The first grounds are joining now: check back soon.</p>"}`,
  });
}

const STYLE = `:root{--ink:#2B1D14;--muted:#5E4A3A;--saffron:#C95F12;--kemar:#A8391B;--roof:#6E1F12;--paper:#FFFDF8;--line:#EADFCB;--band:#F5B82E;--card:#FFF7E8}
*{box-sizing:border-box}
body{margin:0;background:var(--paper);color:var(--ink);font:17px/1.6 Figtree,"Segoe UI",Helvetica,sans-serif}
header{background:var(--roof);border-bottom:5px solid var(--band)}
.bar{max-width:760px;margin:0 auto;padding:12px 16px;display:flex;align-items:center;justify-content:space-between;gap:12px}
.brand{display:flex;align-items:center;gap:10px;color:#FBF6EC;text-decoration:none;font:800 22px/1 "Bricolage Grotesque",Figtree,sans-serif}
.brand img{border-radius:9px;background:#FBF6EC}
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

const urls = ["/", "/grounds/", ...[...byDzongkhag.keys()].map(dzongkhagPath), ...venues.map((v) => v.path)];
write("/sitemap.xml", `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${urls.map((p) => `  <url><loc>${esc(site + p)}</loc></url>`).join("\n")}
</urlset>
`);
write("/robots.txt", `User-agent: *\nAllow: /\n\nSitemap: ${site}/sitemap.xml\n`);

console.log(`✓ Pages for Google: ${venues.length} grounds in ${byDzongkhag.size} dzongkhag${byDzongkhag.size === 1 ? "" : "s"}, ` +
  `and sitemap.xml (${urls.length} pages)`);
