// Grounds to invite (supabase/updates.sql, section 23): finds the sports
// grounds of a dzongkhag on the web with Claude Sonnet, for you to check, then
// adds them to ground_leads, where admins call them and invite them to
// Register your ground (README, 'Finding grounds to invite'). Needs Deno
// (brew install deno), nothing else.
//
// 1. Research: one web search for each sport, then the notes become JSON.
//    About 10 minutes, and a few dollars of API use (Sonnet's tokens, and $10
//    for 1,000 web searches).
//      ANTHROPIC_API_KEY=... deno run -A scripts/ground_leads.ts research \
//        --dzongkhag Thimphu --out grounds-thimphu.json
// 2. Check the file: take out what's wrong, put right what you know better.
//    It all comes from public web pages, which can be old or wrong.
// 3. Import. Grounds there already are left as they are, so importing again
//    only adds new ones; grounds already on Kuzu Help come in as 'joined'.
//      SUPABASE_URL=... SUPABASE_SERVICE_ROLE_KEY=... deno run -A \
//        scripts/ground_leads.ts import grounds-thimphu.json

import { parseArgs } from "node:util";
import Anthropic from "npm:@anthropic-ai/sdk@0.135.0";
import { createClient } from "npm:@supabase/supabase-js@2";

const MODEL = "claude-sonnet-5-5";
const SPORTS = ["futsal", "football", "basketball", "badminton", "other"] as const;
const KINDS = ["business", "public", "institution"] as const;
const CONFIDENCES = ["high", "medium", "low"] as const;

// What each search looks for: one search a sport, so none crowds out another.
const SEARCHES: Record<(typeof SPORTS)[number], string> = {
  futsal: "futsal ground (indoor or outdoor, artificial turf or court)",
  football: "football ground and turf pitch",
  basketball: "basketball court",
  badminton: "badminton court and hall",
  other: "other ground or court players can book, such as cricket, volleyball, tennis or archery",
};

// Areas to search one by one, where we know them: a search for the whole
// dzongkhag misses grounds that pages only name by their area.
const AREAS: Record<string, string> = {
  Thimphu: "Babesa, Olakha, Changzamtog, Changangkha, Motithang, Kawajangsa, Hejo, Taba, " +
    "Dechencholing, Langjophakha, Kabesa, Debsi and Simtokha",
  Paro: "Paro town, Bondey, Khangkhu, Lango, Shaba, Drukgyel, Tsento, Dopshari, Doteng, Hungrel, " +
    "Lamgong, Lungnyi, Naja, Wangchang and Dogar",
};

type Sport = (typeof SPORTS)[number];
type Ground = {
  name: string;
  kind: (typeof KINDS)[number];
  sports: Sport[];
  town: string | null;
  address: string | null;
  phone: string | null;
  links: string[];
  is_indoor: boolean | null;
  price_per_hour_nu: number | null;
  notes: string | null;
  sources: string[];
  confidence: (typeof CONFIDENCES)[number];
};

function fail(message: string): never {
  console.error(`✗ ${message}`);
  Deno.exit(1);
}

// ---------------------------------------------------------------------------
// Checking a ground, from Claude or from the file you edited, against
// ground_leads' checks, so one bad ground can't stop the whole import.

/** Its name as ground_leads.name_key has it: small letters, no spaces or punctuation. */
function nameKey(name: string): string {
  return name.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, "");
}

/** +975 and its digits, as the app keeps phone numbers: the first, if a page
 * gives two ('17123456 / 77123456'). Null if there isn't one. */
function phoneOf(raw: unknown): string | null {
  if (typeof raw !== "string") return null;
  for (const part of raw.split(/[\/,;]|\bor\b/i)) {
    let n = part.replace(/[^\d+]/g, "").replace(/^00/, "+");
    if (/^0\d{7}$/.test(n)) n = `+975${n.slice(1)}`; // a landline, 02-322345
    else if (/^[17]\d{7}$/.test(n)) n = `+975${n}`; // a mobile, 17123456 or 77123456
    else if (/^975\d{7,8}$/.test(n)) n = `+${n}`;
    if (/^\+[0-9]{8,15}$/.test(n)) return n;
  }
  return null;
}

function textOf(raw: unknown, max: number): string | null {
  if (typeof raw !== "string") return null;
  const s = raw.trim().replace(/\s+/g, " ");
  return s === "" || s.toLowerCase() === "unknown" ? null : s.slice(0, max);
}

function urlsOf(raw: unknown): string[] {
  if (!Array.isArray(raw)) return [];
  const urls = raw.filter((u): u is string => typeof u === "string" && /^https?:\/\/\S+$/.test(u.trim()));
  return [...new Set(urls.map((u) => u.trim()))].slice(0, 10);
}

/** The ground as ground_leads takes it, or why it can't be. */
function cleanGround(raw: Record<string, unknown>): Ground | string {
  const name = textOf(raw.name, 80);
  if (!name || name.length < 2) return `a ground without a name (${JSON.stringify(raw).slice(0, 80)})`;
  const kind = raw.kind ?? "business";
  if (!KINDS.includes(kind as Ground["kind"])) return `${name}: its kind is business, public or institution, not ${kind}`;
  const price = Number(raw.price_per_hour_nu);
  return {
    name,
    kind: kind as Ground["kind"],
    // Any other sport (cricket, tennis) is 'other', as on the app.
    sports: Array.isArray(raw.sports)
      ? [...new Set(raw.sports.filter((s) => typeof s === "string" && s.trim() !== "")
        .map((s: string) => SPORTS.includes(s.trim().toLowerCase() as Sport) ? s.trim().toLowerCase() as Sport : "other"))]
      : [],
    town: textOf(raw.town, 80),
    address: textOf(raw.address, 200),
    phone: phoneOf(raw.phone),
    links: urlsOf(raw.links),
    is_indoor: typeof raw.is_indoor === "boolean" ? raw.is_indoor : null,
    price_per_hour_nu: Number.isInteger(price) && price >= 1 && price <= 100000 ? price : null,
    notes: textOf(raw.notes, 1000),
    sources: urlsOf(raw.sources),
    confidence: CONFIDENCES.includes(raw.confidence as Ground["confidence"])
      ? raw.confidence as Ground["confidence"]
      : "low",
  };
}

/** One ground for each name: the same one found twice keeps all its sports, links and sources. */
function mergeSameNames(grounds: Ground[]): Ground[] {
  const byKey = new Map<string, Ground>();
  for (const g of grounds) {
    const seen = byKey.get(nameKey(g.name));
    if (!seen) {
      byKey.set(nameKey(g.name), g);
      continue;
    }
    seen.sports = [...new Set([...seen.sports, ...g.sports])];
    seen.links = [...new Set([...seen.links, ...g.links])].slice(0, 10);
    seen.sources = [...new Set([...seen.sources, ...g.sources])].slice(0, 10);
    seen.town ??= g.town;
    seen.address ??= g.address;
    seen.phone ??= g.phone;
    seen.is_indoor ??= g.is_indoor;
    seen.price_per_hour_nu ??= g.price_per_hour_nu;
    seen.notes ??= g.notes;
  }
  return [...byKey.values()];
}

// ---------------------------------------------------------------------------
// Research, with Claude Sonnet and its web search.

function researchSystem(dzongkhag: string): string {
  const areas = AREAS[dzongkhag] ? ` (${AREAS[dzongkhag]})` : "";
  return `You research sports grounds in Bhutan for Kuzu Help, an app where players book sports grounds by the hour. Our team will call the grounds you find and invite them to list on Kuzu Help, so we need every ground that exists today, and how to reach the people who run it.

Search thoroughly: Google Maps and directory listings, Facebook pages and posts (most grounds in Bhutan advertise there), Instagram, and news (Kuensel, BBS, The Bhutanese, Business Bhutan). Search each area of ${dzongkhag}${areas} as well as the dzongkhag as a whole. Open a page when its search result doesn't say enough.

For each ground, note what the pages say:
- its name, and other names it goes by
- its kind: business (a private ground that takes bookings), public (the city's or government's) or institution (a school's, college's or company's)
- the sports played there
- its area, and its address or a landmark
- the phone number it gives for bookings or enquiries (not personal numbers of people named in news stories)
- links: its Facebook page, website or Google Maps
- indoor or outdoor, and its price per hour in Ngultrum
- anything else that matters: when it opened, if it closed or was renamed, how many courts
- the URLs you found it on

Write only what a page says, and "unknown" for the rest: never guess a phone number or a price. Say when the only page about a ground is older than 2023, or a page says it has closed.`;
}

type Totals = { input: number; output: number; searches: number };

/** Claude's notes on the [sport]'s grounds in [dzongkhag], with the pages it cites. */
async function researchSport(client: Anthropic, dzongkhag: string, sport: Sport, totals: Totals): Promise<string> {
  const messages: Anthropic.Beta.BetaMessageParam[] = [
    { role: "user", content: `Find every ${SEARCHES[sport]} in ${dzongkhag} dzongkhag, Bhutan.` },
  ];
  // The web search runs on Anthropic's side, and pauses a long one
  // (pause_turn): send its turn back as it is, and it carries on.
  for (let turn = 0; turn < 6; turn++) {
    const message = await client.beta.messages.stream({
      model: MODEL,
      max_tokens: 64000,
      // If Sonnet's safety checks ever decline, another model answers instead.
      betas: ["server-side-fallback-2026-07-01"],
      fallbacks: "default",
      output_config: { effort: "medium" },
      system: researchSystem(dzongkhag),
      // No user_location: web search doesn't take Bhutan (country BT) as one;
      // the question names the dzongkhag and Bhutan instead.
      tools: [
        { type: "web_search_20260209", name: "web_search", max_uses: 15 },
        { type: "web_fetch_20260209", name: "web_fetch", max_uses: 10 },
      ],
      messages,
    }).finalMessage();
    totals.input += message.usage.input_tokens + (message.usage.cache_read_input_tokens ?? 0);
    totals.output += message.usage.output_tokens;
    totals.searches += message.usage.server_tool_use?.web_search_requests ?? 0;

    if (message.stop_reason === "refusal") {
      throw new Error(`declined (${message.stop_details?.category ?? "no reason given"})`);
    }
    if (message.stop_reason === "pause_turn") {
      messages.push({ role: "assistant", content: message.content });
      continue;
    }
    if (message.stop_reason === "max_tokens") console.error(`  ⚠ ${sport}: the notes were cut short`);
    return message.content
      .map((block) => {
        if (block.type !== "text") return "";
        const urls = [...new Set((block.citations ?? []).flatMap((c) => "url" in c ? [c.url] : []))];
        return urls.length ? `${block.text} [${urls.join(" ")}]` : block.text;
      })
      .join("");
  }
  throw new Error("the search didn't finish");
}

const nullable = (schema: Record<string, unknown>) => ({ anyOf: [schema, { type: "null" }] });

// Claude's answer has exactly this shape (structured outputs).
const GROUNDS_SCHEMA = {
  type: "object",
  additionalProperties: false,
  required: ["grounds"],
  properties: {
    grounds: {
      type: "array",
      items: {
        type: "object",
        additionalProperties: false,
        required: [
          "name", "kind", "sports", "town", "address", "phone", "links", "is_indoor",
          "price_per_hour_nu", "notes", "sources", "confidence",
        ],
        properties: {
          name: { type: "string" },
          kind: { type: "string", enum: KINDS },
          sports: { type: "array", items: { type: "string", enum: SPORTS } },
          town: nullable({ type: "string" }),
          address: nullable({ type: "string" }),
          phone: nullable({ type: "string" }),
          links: { type: "array", items: { type: "string" } },
          is_indoor: nullable({ type: "boolean" }),
          price_per_hour_nu: nullable({ type: "integer" }),
          notes: nullable({ type: "string" }),
          sources: { type: "array", items: { type: "string" } },
          confidence: { type: "string", enum: CONFIDENCES },
        },
      },
    },
  },
};

/** The notes of every search, as one list of grounds. */
async function toGrounds(client: Anthropic, dzongkhag: string, notes: string, totals: Totals): Promise<Ground[]> {
  const message = await client.beta.messages.stream({
    model: MODEL,
    max_tokens: 64000,
    betas: ["server-side-fallback-2026-07-01"],
    fallbacks: "default",
    output_config: { effort: "low", format: { type: "json_schema", schema: GROUNDS_SCHEMA } },
    messages: [{
      role: "user",
      content: `Here are research notes on sports grounds in ${dzongkhag}, Bhutan, from several searches. Make one record for each ground. The same ground found by more than one search, often under a slightly different name, is one record, with all its sports, links and sources. Leave out places that aren't grounds or courts (sports shops, gyms, clubs without a ground of their own) and ones outside ${dzongkhag}.

- sports: "other" for any sport besides futsal, football, basketball and badminton.
- town: its area, e.g. Babesa.
- phone: +975 and its digits, e.g. +97517123456.
- price_per_hour_nu: whole Ngultrum for an hour; null if prices vary too much to give one.
- notes: a sentence or two our team should know before calling: other names, how many courts, when it opened, doubts.
- confidence: high if a page from 2023 or later clearly shows it's open, with a way to reach it; medium if it exists but what's known is thin or old; low if only an old page or a passing mention says it exists, or a page suggests it closed.
- Use only what the notes say: null, or an empty list, for anything they don't.

<notes>
${notes}
</notes>`,
    }],
  }).finalMessage();
  totals.input += message.usage.input_tokens;
  totals.output += message.usage.output_tokens;
  if (message.stop_reason === "refusal") throw new Error("declined to list the grounds");
  if (message.stop_reason === "max_tokens") throw new Error("the list was too long to finish");
  const text = message.content.map((b) => b.type === "text" ? b.text : "").join("");
  const answer = JSON.parse(text) as { grounds: Record<string, unknown>[] };
  return answer.grounds.flatMap((raw) => {
    const g = cleanGround(raw);
    return typeof g === "string" ? [] : [g];
  });
}

async function research(dzongkhag: string, out: string) {
  // The key comes from ANTHROPIC_API_KEY, or a login from `ant auth login`.
  const client = new Anthropic();
  const totals: Totals = { input: 0, output: 0, searches: 0 };
  console.error(`Searching the web for ${dzongkhag}'s grounds, one sport at a time, together (about 10 minutes)…`);
  const results = await Promise.allSettled(SPORTS.map(async (sport) => {
    const notes = await researchSport(client, dzongkhag, sport, totals);
    console.error(`  ✓ ${sport}`);
    return `## ${sport}\n\n${notes}`;
  }));
  if (results.every((r) => r.status === "rejected" && r.reason instanceof Anthropic.AuthenticationError)) {
    fail("the API key was refused: set ANTHROPIC_API_KEY to your key from platform.claude.com > API keys " +
      "(it starts with sk-ant-)");
  }
  const notes: string[] = [];
  results.forEach((r, i) => {
    if (r.status === "fulfilled") notes.push(r.value);
    else console.error(`  ✗ ${SPORTS[i]}: ${r.reason instanceof Error ? r.reason.message : r.reason}`);
  });
  if (notes.length === 0) fail("no search finished: see the errors above");

  console.error("Listing the grounds found…");
  const grounds = mergeSameNames(await toGrounds(client, dzongkhag, notes.join("\n\n"), totals))
    .sort((a, b) => a.kind.localeCompare(b.kind) || a.name.localeCompare(b.name));
  await Deno.writeTextFile(out, JSON.stringify({
    dzongkhag,
    researched_at: new Date().toISOString(),
    model: MODEL,
    grounds,
  }, null, 2) + "\n");

  const count = (k: string) => grounds.filter((g) => g.kind === k).length;
  // Sonnet 5.5: $2 for a million tokens in, $10 out; searches $10 for 1,000.
  const cost = totals.input * 2e-6 + totals.output * 1e-5 + totals.searches * 0.01;
  console.error(`✓ ${grounds.length} grounds (${count("business")} businesses, ${count("public")} public, ` +
    `${count("institution")} schools and others), in ${out}`);
  console.error(`  ${totals.searches} web searches; about $${cost.toFixed(2)} of API use.`);
  console.error(`  Check them, then: deno run -A scripts/ground_leads.ts import ${out}`);
}

// ---------------------------------------------------------------------------
// Import into ground_leads.

const WRONG_KEY = "SUPABASE_SERVICE_ROLE_KEY isn't the service_role key: copy the Secret key (sb_secret_...) " +
  "or, under Legacy, service_role (eyJ...) from Supabase > Project Settings > API Keys";

/** Why [key] plainly isn't the service_role key (the anon or publishable
 * one, which look alike), or null. */
function notServiceRole(key: string): string | null {
  if (key.startsWith("sb_publishable_")) return "it's the publishable key";
  if (key.startsWith("eyJ")) {
    try {
      const role = JSON.parse(atob(key.split(".")[1].replace(/-/g, "+").replace(/_/g, "/"))).role;
      if (role !== "service_role") return `it's the ${role} key`;
    } catch {
      // Not a JWT after all: Supabase will say.
    }
  }
  return null;
}

async function importFile(path: string) {
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")?.trim();
  if (!url || !key) fail("SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are needed (Supabase > Project Settings > API)");
  const wrongKey = notServiceRole(key);
  if (wrongKey) fail(`${WRONG_KEY} (${wrongKey})`);
  let file: { dzongkhag?: unknown; grounds?: unknown };
  try {
    file = JSON.parse(await Deno.readTextFile(path));
  } catch (e) {
    fail(`can't read ${path}: ${e instanceof Error ? e.message : e}`);
  }
  const dzongkhag = typeof file.dzongkhag === "string" ? file.dzongkhag.trim() : "";
  if (!dzongkhag || !Array.isArray(file.grounds)) fail(`${path} isn't a file from 'research' (no dzongkhag or grounds)`);

  const grounds: Ground[] = [];
  for (const raw of file.grounds) {
    const g = cleanGround(raw ?? {});
    if (typeof g === "string") console.error(`  skipped ${g}`);
    else grounds.push(g);
  }

  const db = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });
  // Grounds already on Kuzu Help come in as joined, so no one calls them.
  const { data: venues, error: venuesError } = await db.from("venues").select("id, name").eq("dzongkhag", dzongkhag);
  if (venuesError) fail(venuesError.code === "42501" ? WRONG_KEY : venuesError.message);
  const venueByKey = new Map((venues ?? []).map((v) => [nameKey(v.name), v.id as string]));

  const rows = mergeSameNames(grounds).map((g) => {
    const venueId = venueByKey.get(nameKey(g.name)) ?? null;
    return { ...g, dzongkhag, status: venueId ? "joined" : "new", venue_id: venueId };
  });
  const { data: added, error } = await db
    .from("ground_leads")
    .upsert(rows, { onConflict: "dzongkhag,name_key", ignoreDuplicates: true })
    .select("status");
  if (error) {
    fail(error.code === "42P01" || error.code === "PGRST205"
      ? "there's no ground_leads table yet: run supabase/updates.sql first"
      : error.message);
  }
  const joined = (added ?? []).filter((r) => r.status === "joined").length;
  console.log(`✓ ${added?.length ?? 0} grounds added to ${dzongkhag}'s grounds to invite` +
    (joined ? ` (${joined} of them ${joined === 1 ? "is" : "are"} on Kuzu Help already)` : "") +
    `; ${rows.length - (added?.length ?? 0)} were there already.`);
}

// ---------------------------------------------------------------------------

const { values: args, positionals } = parseArgs({
  args: Deno.args,
  allowPositionals: true,
  options: { dzongkhag: { type: "string", default: "Thimphu" }, out: { type: "string" } },
});
const [command, file] = positionals;
if (command === "research") {
  const dzongkhag = args.dzongkhag.trim();
  await research(dzongkhag, args.out ?? `grounds-${dzongkhag.toLowerCase().replace(/\s+/g, "-")}.json`);
} else if (command === "import" && file) {
  await importFile(file);
} else {
  fail("deno run -A scripts/ground_leads.ts research [--dzongkhag Thimphu] [--out file.json]\n" +
    "  or: deno run -A scripts/ground_leads.ts import file.json");
}
