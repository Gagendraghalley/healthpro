#!/usr/bin/env node
// Kuzu Help's logo, for the website and the phone apps, which run sports
// grounds, tournaments and everything around them (the dzong logo of
// assets/images/logo/Kuzu Help Logo Pack 3D/ was for home services, which
// come back in a later phase). Drawn here, and every file that shows it
// written from it: the mark (a ground seen from above, a gold ball on its
// centre spot), the wordmark and the lockups in
// assets/images/logo/Kuzu Help Website Logo Pack/, the images the app
// shows (assets/images/web_logo_*.png and logo_stacked.png, AppImages), the
// website's icons (web/, and those inlined in privacy.html), and the phone
// apps' icons and launch screens (ios/, android/). Change the drawing below
// and run it again.
// It needs Google Chrome, which draws the SVGs at each size; nothing to
// install (Node 22+).
//
//   node scripts/build_logo.mjs [--preview sheet.png]
//
// The lettering is Plus Jakarta Sans ExtraBold (assets/fonts), the app's
// own font, turned into outlines so the SVGs don't need it.

import { execFileSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { crc32, deflateSync, inflateSync } from "node:zlib";

const root = fileURLToPath(new URL("..", import.meta.url));
const chrome = process.env.CHROME ?? "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";

const C = {
  maroonTop: "#8E2D17",
  maroon: "#6E1F12", // the dzong roof's, as the app bars
  maroonDeep: "#3F0D06",
  orange: "#E8761C",
  goldLight: "#FFE6A6",
  gold: "#F5B82E",
  bronze: "#B9791C",
  ivoryLight: "#FFF9EE",
  ivoryDeep: "#EBD8BC",
  brown: "#2B1D14",
  ivory: "#FBF6EC",
  shade: "#1A0402",
};

// ---------------------------------------------------------------------
// The mark
// ---------------------------------------------------------------------
// A ground seen from above, for every sport played on one: ivory lines (the
// touchlines, the halfway line, a box at each end) on deep maroon, and a gold
// ball on the centre spot, the halfway line stopping short of it. 120 units
// square; the pitch is 72 by 54, centred.

/** The tile: [radius] 30 (a quarter, the app's tiles' 28/112) for the mark,
 *  0 for icons the phone rounds itself. [rim]: a fine gold edge, which also
 *  keeps the maroon apart from the maroon app bars and dark pages. [scale]:
 *  the pitch's. */
function tile(id, { radius = 30, rim = true, scale = 1 } = {}) {
  return `<defs>
<linearGradient id="${id}-bg" x1="0" y1="0" x2=".9" y2="1">
  <stop offset="0" stop-color="${C.maroonTop}"/><stop offset=".5" stop-color="${C.maroon}"/><stop offset="1" stop-color="${C.maroonDeep}"/>
</linearGradient>
<radialGradient id="${id}-glow" cx=".3" cy=".08" r=".85">
  <stop offset="0" stop-color="#FFD9A0" stop-opacity=".2"/><stop offset="1" stop-color="#FFD9A0" stop-opacity="0"/>
</radialGradient>
<linearGradient id="${id}-rim" x1="0" y1="0" x2="1" y2="1">
  <stop offset="0" stop-color="${C.goldLight}"/><stop offset=".45" stop-color="${C.gold}"/><stop offset="1" stop-color="${C.bronze}"/>
</linearGradient>
<linearGradient id="${id}-line" gradientUnits="userSpaceOnUse" x1="0" y1="33" x2="0" y2="87">
  <stop offset="0" stop-color="${C.ivoryLight}"/><stop offset="1" stop-color="${C.ivoryDeep}"/>
</linearGradient>
<radialGradient id="${id}-ball" cx=".36" cy=".3" r=".78">
  <stop offset="0" stop-color="#FFEDB5"/><stop offset=".5" stop-color="${C.gold}"/><stop offset="1" stop-color="#C27E12"/>
</radialGradient>
<mask id="${id}-cut" maskUnits="userSpaceOnUse" x="0" y="0" width="120" height="120">
  <rect width="120" height="120" fill="#FFFFFF"/><circle cx="60" cy="60" r="13" fill="#000000"/>
</mask>
<filter id="${id}-shadow" x="-10%" y="-10%" width="120%" height="125%" color-interpolation-filters="sRGB">
  <feDropShadow dx="0" dy="1.4" stdDeviation="1.4" flood-color="${C.shade}" flood-opacity=".45"/>
</filter>
</defs>
<rect width="120" height="120" rx="${radius}" fill="url(#${id}-bg)"/>
<rect width="120" height="120" rx="${radius}" fill="url(#${id}-glow)"/>
${rim ? `<rect x="1.6" y="1.6" width="116.8" height="116.8" rx="${radius - 1.6}" fill="none" stroke="url(#${id}-rim)" stroke-width="3.2"/>` : ""}
<g transform="translate(60 60) scale(${scale}) translate(-60 -60)">
  <g filter="url(#${id}-shadow)">
    <g mask="url(#${id}-cut)" fill="none" stroke="url(#${id}-line)" stroke-width="4.6" stroke-linejoin="round" stroke-linecap="round">
      <rect x="24" y="33" width="72" height="54" rx="8"/>
      <path d="M60 33V87M24 48H33.5V72H24M96 48H86.5V72H96"/>
    </g>
    <circle cx="60" cy="60" r="9.2" fill="url(#${id}-ball)"/>
  </g>
  <ellipse cx="56.8" cy="56.4" rx="3.4" ry="2.1" transform="rotate(-35 56.8 56.4)" fill="#FFFFFF" fill-opacity=".45"/>
</g>`;
}

const svg = (viewBox, body) =>
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${viewBox}">\n${body}\n</svg>\n`;

const markSvg = () => svg("0 0 120 120", tile("m"));
// Full-bleed, for icons the phone rounds (added to a home screen) and link previews.
const appIconSvg = () => svg("0 0 120 120", tile("a", { radius: 0, rim: false }));
// Full-bleed with the pitch inside the middle 80% circle, which any mask keeps.
const maskableSvg = () => svg("0 0 120 120", tile("p", { radius: 0, rim: false, scale: 0.88 }));

// ---------------------------------------------------------------------
// The wordmark: Plus Jakarta Sans ExtraBold, as outlines
// ---------------------------------------------------------------------
function readFont(path) {
  const b = readFileSync(path);
  const u16 = (o) => b.readUInt16BE(o);
  const i16 = (o) => b.readInt16BE(o);
  const u32 = (o) => b.readUInt32BE(o);
  const t = {};
  for (let i = 0; i < u16(4); i++) t[b.toString("latin1", 12 + i * 16, 16 + i * 16)] = u32(20 + i * 16);
  if (t.fvar !== undefined) throw new Error(`${path} is a variable font: use a static one`);
  const unitsPerEm = u16(t.head + 18);
  const longLoca = i16(t.head + 50) === 1;
  const hMetrics = u16(t.hhea + 34);

  let cmap = null;
  for (let i = 0; i < u16(t.cmap + 2); i++) {
    const o = t.cmap + 4 + i * 8;
    if (u16(o) === 3 && u16(o + 2) === 1) cmap = t.cmap + u32(o + 4);
  }
  if (cmap === null || u16(cmap) !== 4) throw new Error("no Unicode cmap (format 4)");

  const glyphOf = (code) => {
    const segs = u16(cmap + 6) / 2;
    const ends = cmap + 14;
    const starts = ends + segs * 2 + 2;
    const deltas = starts + segs * 2;
    const ranges = deltas + segs * 2;
    for (let i = 0; i < segs; i++) {
      if (code > u16(ends + i * 2)) continue;
      const start = u16(starts + i * 2);
      if (code < start) return 0;
      const delta = i16(deltas + i * 2);
      const ro = u16(ranges + i * 2);
      if (ro === 0) return (code + delta) & 0xffff;
      const g = u16(ranges + i * 2 + ro + (code - start) * 2);
      return g === 0 ? 0 : (g + delta) & 0xffff;
    }
    return 0;
  };
  const advance = (g) => u16(t.hmtx + 4 * Math.min(g, hMetrics - 1));
  const loca = (g) => (longLoca ? u32(t.loca + g * 4) : u16(t.loca + g * 2) * 2);

  // The glyph's contours, as lists of {x, y, on} in font units (y up).
  const contours = (g, dx = 0, dy = 0) => {
    const start = t.glyf + loca(g);
    if (start === t.glyf + loca(g + 1)) return [];
    const count = i16(start);
    if (count < 0) {
      const out = [];
      let o = start + 10;
      let flags;
      do {
        flags = u16(o);
        const part = u16(o + 2);
        o += 4;
        let x;
        let y;
        if (flags & 1) [x, y, o] = [i16(o), i16(o + 2), o + 4];
        else [x, y, o] = [b.readInt8(o), b.readInt8(o + 1), o + 2];
        if (!(flags & 2) || flags & 0xc8) throw new Error(`glyph ${g}: a composite this script can't place`);
        out.push(...contours(part, dx + x, dy + y));
      } while (flags & 0x20);
      return out;
    }
    const ends = Array.from({ length: count }, (_, i) => u16(start + 10 + i * 2));
    const points = ends[count - 1] + 1;
    let o = start + 10 + count * 2;
    o += 2 + u16(o);
    const flags = [];
    while (flags.length < points) {
      const f = b[o++];
      flags.push(f);
      if (f & 8) for (let n = b[o++]; n > 0; n--) flags.push(f);
    }
    const coords = (short, same) => {
      const out = [];
      let v = 0;
      for (const f of flags) {
        if (f & short) v += f & same ? b[o++] : -b[o++];
        else if (!(f & same)) [v, o] = [v + i16(o), o + 2];
        out.push(v);
      }
      return out;
    };
    const xs = coords(2, 16);
    const ys = coords(4, 32);
    const out = [];
    let first = 0;
    for (const last of ends) {
      const c = [];
      for (let i = first; i <= last; i++) c.push({ x: xs[i] + dx, y: ys[i] + dy, on: (flags[i] & 1) === 1 });
      out.push(c);
      first = last + 1;
    }
    return out;
  };
  return { unitsPerEm, glyphOf, advance, contours };
}

const font = readFont(join(root, "assets/fonts/PlusJakartaSans-ExtraBold.ttf"));
const r = (v) => Math.round(v * 100) / 100;

/** [runs] ({text, fill}) set at font size 100 on a baseline at y 0, a
 *  little tighter than the font (TRACKING, in ems). Returns the paths and
 *  their ink box. */
const TRACKING = -0.012;
function setText(runs) {
  const s = 100 / font.unitsPerEm;
  let pen = 0;
  const box = { x0: Infinity, y0: Infinity, x1: -Infinity, y1: -Infinity };
  const paths = [];
  const chars = runs.flatMap((run) => [...run.text].map((ch) => ({ ch, run })));
  let current = null;
  let d = "";
  chars.forEach(({ ch, run }, i) => {
    if (run !== current) {
      if (current) paths.push(`<path fill="${current.fill}" d="${d}"/>`);
      [current, d] = [run, ""];
    }
    const g = font.glyphOf(ch.codePointAt(0));
    for (const c of font.contours(g)) {
      const pts = c.map((p) => ({ x: pen + p.x * s, y: -p.y * s, on: p.on }));
      for (const p of pts) {
        box.x0 = Math.min(box.x0, p.x);
        box.x1 = Math.max(box.x1, p.x);
        box.y0 = Math.min(box.y0, p.y);
        box.y1 = Math.max(box.y1, p.y);
      }
      d += contourPath(pts);
    }
    pen += font.advance(g) * s + (i < chars.length - 1 ? TRACKING * 100 : 0);
  });
  paths.push(`<path fill="${current.fill}" d="${d}"/>`);
  return { paths: paths.join(""), ...box, w: box.x1 - box.x0, h: box.y1 - box.y0 };
}

// TrueType outlines are quadratic, with an on-curve point implied between
// two off-curve ones.
function contourPath(c) {
  const at = c.findIndex((p) => p.on);
  if (at < 0) throw new Error("a contour with no on-curve point");
  const seq = [...c.slice(at), ...c.slice(0, at)];
  const P = (p) => `${r(p.x)} ${r(p.y)}`;
  let d = `M${P(seq[0])}`;
  let ctrl = null;
  for (let i = 1; i <= seq.length; i++) {
    const p = seq[i % seq.length];
    if (p.on) {
      d += ctrl ? `Q${P(ctrl)} ${P(p)}` : `L${P(p)}`;
      ctrl = null;
    } else if (ctrl) {
      d += `Q${P(ctrl)} ${P({ x: (ctrl.x + p.x) / 2, y: (ctrl.y + p.y) / 2 })}`;
      ctrl = p;
    } else {
      ctrl = p;
    }
  }
  return `${d}Z`;
}

// 'Kuzu' in dark brown and 'Help' in the brand's orange; on dark grounds,
// ivory and gold, as the app bars have it.
const word = (onDark) =>
  setText([
    { text: "Kuzu ", fill: onDark ? C.ivory : C.brown },
    { text: "Help", fill: onDark ? C.gold : C.orange },
  ]);
const CAP = -setText([{ text: "H", fill: "#000" }]).y0; // cap height at size 100

const pad = (box, p) => `${r(box.x0 - p)} ${r(box.y0 - p)} ${r(box.w + 2 * p)} ${r(box.h + 2 * p)}`;
const wordmarkSvg = (onDark) => {
  const w = word(onDark);
  return svg(pad(w, 2), w.paths);
};

// Lockups: the mark (120 units) and the wordmark. Side by side, the
// lettering's cap height is 40% of the mark, centred on it; stacked, the
// lettering is 1.75 marks wide, under it.
function lockup(stacked, onDark) {
  const w = word(onDark);
  const M = 120;
  let s;
  let tx;
  let ty;
  let markX = 0;
  if (stacked) {
    s = (1.75 * M) / w.w;
    markX = (1.75 * M - M) / 2;
    tx = -w.x0 * s;
    ty = M + 0.2 * M + CAP * s;
  } else {
    s = (0.4 * M) / CAP;
    tx = M + 0.22 * M - w.x0 * s;
    ty = M / 2 + (CAP * s) / 2;
  }
  const box = {
    x0: 0,
    y0: Math.min(0, ty + w.y0 * s),
    x1: Math.max(markX + M, tx + w.x1 * s),
    y1: Math.max(M, ty + w.y1 * s),
  };
  box.w = box.x1 - box.x0;
  box.h = box.y1 - box.y0;
  const body = `<g transform="translate(${r(markX)} 0)">${tile(stacked ? "s" : "h")}</g>
<g transform="translate(${r(tx)} ${r(ty)}) scale(${r(s * 1000) / 1000})">${w.paths}</g>`;
  return { body, box };
}
const lockupSvg = (stacked, onDark, padding = 6) => {
  const { body, box } = lockup(stacked, onDark);
  return svg(pad(box, padding), body);
};

/** The wordmark filling a [w]×[h] box, centred (web_logo_wordmark.png). */
function wordmarkBoxSvg(w, h, padding = 4) {
  const t = word(false);
  const s = Math.min((w - 2 * padding) / t.w, (h - 2 * padding) / t.h);
  const vw = w / s;
  const vh = h / s;
  return svg(`${r(t.x0 - (vw - t.w) / 2)} ${r(t.y0 - (vh - t.h) / 2)} ${r(vw)} ${r(vh)}`, t.paths);
}

// ---------------------------------------------------------------------
// Drawing PNGs with Chrome
// ---------------------------------------------------------------------
const work = mkdtempSync(join(tmpdir(), "kuzu-logo-"));

/** [svgText] drawn at w×h. [opaque]: no transparency (Apple's home-screen
 *  icons can't have any), on that colour. */
function png(svgText, w, h, { opaque = null } = {}) {
  const page = join(work, "page.html");
  const shot = join(work, "shot.png");
  const sized = svgText.replace("<svg ", `<svg width="${w}" height="${h}" style="display:block" `);
  writeFileSync(page, `<!doctype html><html><body style="margin:0;background:transparent">${sized}</body></html>`);
  execFileSync(chrome, [
    "--headless",
    "--disable-gpu",
    "--hide-scrollbars",
    "--force-device-scale-factor=1",
    "--default-background-color=00000000",
    `--window-size=${Math.max(w, 600)},${Math.max(h, 600)}`,
    `--screenshot=${shot}`,
    `file://${page}`,
  ], { stdio: "ignore" });
  const img = crop(decodePng(readFileSync(shot)), w, h);
  if (opaque) flatten(img, opaque);
  return encodePng(img, !opaque);
}

function decodePng(buf) {
  let o = 8;
  let w;
  let h;
  let type;
  const idat = [];
  while (o < buf.length) {
    const len = buf.readUInt32BE(o);
    const kind = buf.toString("latin1", o + 4, o + 8);
    const data = buf.subarray(o + 8, o + 8 + len);
    if (kind === "IHDR") {
      [w, h, type] = [data.readUInt32BE(0), data.readUInt32BE(4), data[9]];
      if (data[8] !== 8 || (type !== 2 && type !== 6) || data[12] !== 0) throw new Error("unexpected screenshot PNG");
    } else if (kind === "IDAT") idat.push(data);
    o += 12 + len;
  }
  const bpp = type === 6 ? 4 : 3;
  const stride = w * bpp;
  const raw = inflateSync(Buffer.concat(idat));
  const px = Buffer.alloc(w * h * 4);
  let prev = Buffer.alloc(stride);
  let cur = Buffer.alloc(stride);
  for (let y = 0; y < h; y++) {
    const f = raw[y * (stride + 1)];
    const line = raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1));
    for (let i = 0; i < stride; i++) {
      const a = i >= bpp ? cur[i - bpp] : 0;
      const b = prev[i];
      const c = i >= bpp ? prev[i - bpp] : 0;
      cur[i] = (line[i] + unfilter(f, a, b, c)) & 255;
    }
    for (let x = 0; x < w; x++) {
      for (let ch = 0; ch < 3; ch++) px[(y * w + x) * 4 + ch] = cur[x * bpp + ch];
      px[(y * w + x) * 4 + 3] = bpp === 4 ? cur[x * 4 + 3] : 255;
    }
    [prev, cur] = [cur, prev];
  }
  return { w, h, px };
}

function unfilter(f, a, b, c) {
  switch (f) {
    case 1: return a;
    case 2: return b;
    case 3: return (a + b) >> 1;
    case 4: return paeth(a, b, c);
    default: return 0;
  }
}

function paeth(a, b, c) {
  const p = a + b - c;
  const pa = Math.abs(p - a);
  const pb = Math.abs(p - b);
  const pc = Math.abs(p - c);
  return pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
}

function crop(img, w, h) {
  if (img.w < w || img.h < h) throw new Error(`Chrome drew ${img.w}×${img.h}, not ${w}×${h}`);
  const px = Buffer.alloc(w * h * 4);
  for (let y = 0; y < h; y++) img.px.copy(px, y * w * 4, y * img.w * 4, (y * img.w + w) * 4);
  return { w, h, px };
}

function flatten(img, hex) {
  const bg = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));
  for (let i = 0; i < img.px.length; i += 4) {
    const a = img.px[i + 3] / 255;
    for (let ch = 0; ch < 3; ch++) img.px[i + ch] = Math.round(img.px[i + ch] * a + bg[ch] * (1 - a));
    img.px[i + 3] = 255;
  }
}

function encodePng({ w, h, px }, alpha) {
  const bpp = alpha ? 4 : 3;
  const stride = w * bpp;
  const raw = Buffer.alloc(h * (stride + 1));
  let prev = Buffer.alloc(stride);
  let line = Buffer.alloc(stride);
  const tries = Array.from({ length: 5 }, () => Buffer.alloc(stride));
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) for (let ch = 0; ch < bpp; ch++) line[x * bpp + ch] = px[(y * w + x) * 4 + ch];
    let best = 0;
    let bestScore = Infinity;
    for (let f = 0; f < 5; f++) {
      let score = 0;
      for (let i = 0; i < stride; i++) {
        const a = i >= bpp ? line[i - bpp] : 0;
        const c = i >= bpp ? prev[i - bpp] : 0;
        const v = (line[i] - unfilter(f, a, prev[i], c)) & 255;
        tries[f][i] = v;
        score += v < 128 ? v : 256 - v;
      }
      if (score < bestScore) [best, bestScore] = [f, score];
    }
    raw[y * (stride + 1)] = best;
    tries[best].copy(raw, y * (stride + 1) + 1);
    [prev, line] = [line, prev];
  }
  const chunk = (kind, data) => {
    const body = Buffer.concat([Buffer.from(kind, "latin1"), data]);
    const out = Buffer.alloc(body.length + 8);
    out.writeUInt32BE(data.length, 0);
    body.copy(out, 4);
    out.writeUInt32BE(crc32(body), body.length + 4);
    return out;
  };
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr.set([8, alpha ? 6 : 2, 0, 0, 0], 8);
  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    chunk("IHDR", ihdr),
    chunk("IDAT", deflateSync(raw, { level: 9 })),
    chunk("IEND", Buffer.alloc(0)),
  ]);
}

// `--preview <file.png>`: only a sheet showing the logo, to check a change
// before writing anything.
if (process.argv[2] === "--preview") {
  const nest = (s, x, y, w, h) => s.replace("<svg ", `<svg x="${x}" y="${y}" width="${w}" height="${h}" `);
  const dark = "#2E1A10";
  const sheet = svg("0 0 1400 1040", `<rect width="1400" height="1040" fill="#F6EFE4"/>
<rect x="20" y="20" width="1360" height="300" rx="24" fill="#FFFFFF"/>
${nest(markSvg(), 60, 60, 220, 220)}
${nest(appIconSvg(), 320, 60, 220, 220)}
${nest(maskableSvg(), 580, 60, 220, 220)}
${nest(markSvg(), 860, 138, 64, 64)}${nest(markSvg(), 950, 154, 32, 32)}${nest(markSvg(), 1000, 162, 16, 16)}
<rect x="20" y="340" width="1360" height="300" rx="24" fill="#FFFFFF"/>
${nest(lockupSvg(false, false), 60, 400, 760, 180)}
${nest(lockupSvg(true, false), 960, 360, 300, 260)}
<rect x="20" y="660" width="860" height="360" rx="24" fill="${C.maroon}"/>
<rect x="20" y="836" width="860" height="4" fill="${C.gold}"/>
${nest(lockupSvg(false, true), 60, 700, 520, 124)}
${nest(markSvg(), 640, 736, 36, 36)}${nest(markSvg(), 700, 740, 28, 28)}
<rect x="20" y="840" width="860" height="180" fill="${dark}"/>
${nest(lockupSvg(false, true), 60, 880, 520, 124)}
<rect x="900" y="660" width="480" height="360" rx="24" fill="#1C0A06"/>
${nest(lockupSvg(true, true), 990, 690, 300, 300)}`);
  writeFileSync(process.argv[3] ?? join(root, "logo-preview.png"), png(sheet, 1400, 1040));
  rmSync(work, { recursive: true, force: true });
  process.exit(0);
}

// ---------------------------------------------------------------------
// The files
// ---------------------------------------------------------------------
const files = [];
const put = (path, data) => {
  writeFileSync(join(root, path), data);
  files.push(path);
};
const WHITE = "#FFFFFF";

// The brand pack (not in the app: pubspec.yaml lists only assets/images/'s own files).
const pack = "assets/images/logo/Kuzu Help Website Logo Pack";
mkdirSync(join(root, pack), { recursive: true });
put(`${pack}/kuzu-help-mark.svg`, markSvg());
put(`${pack}/kuzu-help-mark-1024.png`, png(markSvg(), 1024, 1024));
put(`${pack}/kuzu-help-icon.svg`, appIconSvg());
put(`${pack}/kuzu-help-icon-1024.png`, png(appIconSvg(), 1024, 1024, { opaque: WHITE }));
for (const dark of [false, true]) {
  const tag = dark ? "-on-dark" : "";
  const wm = wordmarkSvg(dark);
  put(`${pack}/kuzu-help-wordmark${tag}.svg`, wm);
  for (const [name, stacked, width] of [["horizontal", false, 2400], ["stacked", true, 1600]]) {
    const s = lockupSvg(stacked, dark, 6);
    put(`${pack}/kuzu-help-logo-${name}${tag}.svg`, s);
    const [, , vw, vh] = s.match(/viewBox="([^"]+)"/)[1].split(" ").map(Number);
    put(`${pack}/kuzu-help-logo-${name}${tag}-${width}.png`, png(s, width, Math.round((width * vh) / vw)));
  }
}

// What the app and the website show (AppImages, and web/index.html's
// loader): the mark, and the wordmark in a 780×160 box.
put("assets/images/web_logo_mark.png", png(markSvg(), 512, 512));
put("assets/images/web_logo_wordmark.png", png(wordmarkBoxSvg(780, 160), 780, 160));

// The website's icons. The favicon, with its gold rim, is also the logo in
// the header of the pages for Google and the 404 page (36px, crisp at 2x and up).
put("web/favicon.png", png(markSvg(), 128, 128));
put("web/icons/Icon-192.png", png(appIconSvg(), 192, 192, { opaque: WHITE }));
put("web/icons/Icon-512.png", png(appIconSvg(), 512, 512, { opaque: WHITE }));
put("web/icons/Icon-maskable-192.png", png(maskableSvg(), 192, 192, { opaque: WHITE }));
put("web/icons/Icon-maskable-512.png", png(maskableSvg(), 512, 512, { opaque: WHITE }));
put("web/icons/apple-touch-icon.png", png(appIconSvg(), 180, 180, { opaque: WHITE }));

// The phone apps: the same logo now that they're sports only too (home
// services, with the dzong logo, come back in a later phase). The icons are
// the full-bleed tile, which the phone rounds itself; Apple's can't be
// transparent. Android's adaptive icon is the tile again, its pitch smaller
// (scale .78) so that every launcher's mask, as small as a 66dp circle of
// the 108dp layer, keeps all of it; ic_launcher_background.xml is the maroon
// behind it. The launch screens (and the splash after them, logo_stacked.png)
// are the stacked lockup on white, in a square 240dp/pt wide.
const contents = JSON.parse(readFileSync(join(root, "ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json"), "utf8"));
for (const { filename, size, scale } of contents.images) {
  const px = Math.round(parseFloat(size) * parseInt(scale, 10));
  put(`ios/Runner/Assets.xcassets/AppIcon.appiconset/${filename}`, png(appIconSvg(), px, px, { opaque: C.maroon }));
}
const adaptiveSvg = () => svg("0 0 120 120", tile("f", { radius: 0, rim: false, scale: 0.78 }));
const stackedSquareSvg = () => {
  const { body, box } = lockup(true, false);
  const side = Math.max(box.w, box.h) + 12;
  return svg(`${r(box.x0 - (side - box.w) / 2)} ${r(box.y0 - (side - box.h) / 2)} ${r(side)} ${r(side)}`, body);
};
const densities = { mdpi: 1, hdpi: 1.5, xhdpi: 2, xxhdpi: 3, xxxhdpi: 4 };
for (const [name, k] of Object.entries(densities)) {
  const res = "android/app/src/main/res";
  put(`${res}/mipmap-${name}/ic_launcher.png`, png(markSvg(), 48 * k, 48 * k));
  put(`${res}/drawable-${name}/ic_launcher_foreground.png`, png(adaptiveSvg(), 108 * k, 108 * k));
  put(`${res}/drawable-${name}/launch_logo.png`, png(stackedSquareSvg(), 240 * k, 240 * k));
}
for (const [file, k] of [["LaunchImage.png", 1], ["LaunchImage@2x.png", 2], ["LaunchImage@3x.png", 3]]) {
  put(`ios/Runner/Assets.xcassets/LaunchImage.imageset/${file}`, png(stackedSquareSvg(), 240 * k, 240 * k));
}
put("assets/images/logo_stacked.png", png(stackedSquareSvg(), 1000, 1000));

// The privacy policy, published with the website (scripts/build_web.sh),
// and the plain page about the app (index.html, linking to it) have their
// icons and the mark in their header inlined.
const favicon64 = png(markSvg(), 64, 64).toString("base64");
const touch180 = png(appIconSvg(), 180, 180, { opaque: WHITE }).toString("base64");
const headerMark = markSvg().trim().replace("<svg ", '<svg aria-hidden="true" ');
for (const page of ["privacy.html", "index.html"]) {
  put(
    page,
    readFileSync(join(root, page), "utf8")
      .replace(/(<link rel="icon" type="image\/png" sizes="64x64" href="data:image\/png;base64,)[^"]+/, `$1${favicon64}`)
      .replace(/(<link rel="apple-touch-icon" sizes="180x180" href="data:image\/png;base64,)[^"]+/, `$1${touch180}`)
      .replace(/(<div class="top">)<svg[\s\S]*?<\/svg>/, (_, top) => `${top}${headerMark}`),
  );
}

rmSync(work, { recursive: true, force: true });
console.log(`Wrote ${files.length} files:\n  ${files.join("\n  ")}`);
