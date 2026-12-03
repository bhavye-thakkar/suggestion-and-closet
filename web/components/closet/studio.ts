// A new top or bottom in the closet's own studio look (ADR-56, ADR-58): its photo gives the colour, the pattern and, on a
// top, the print on the chest; the closet's own pictures give the shape, the light and the three sides (public/studio:
// the tops baked by scripts/studio-templates.py, the bottoms drawn by scripts/draw-art.mjs). The app runs the same rules (app/lib/studio.dart); both are pinned by
// app/test/studio_cases.json, so plain + - * / and whole numbers only. Nothing leaves the device.
import { hasPerson, maskArea, maskBox, type Classes, type Mask, type Pix } from "./cutout.ts";

/** A top's studio picture's size: the part of the rail's 645 x 1000 canvas from y 112 that a top can fill. A bottom's is its template's. */
export const STUDIO_W = 645, STUDIO_H = 764;

export type StudioView = "front" | "back" | "side";
const idiv = (a: number, b: number) => Math.trunc(a / b);

/** Where a template's sleeve meets its body, going down: [y, x] on its left; the right is the mirror of it. One line fits them all. */
const SEAM = [[0, 0], [95, 60], [105, 95], [145, 125], [180, 133], [300, 127], [500, 112], [STUDIO_H, 105]] as const;
const seam = /* @__PURE__ */ (() => {
  const out = new Int16Array(STUDIO_H);
  for (let y = 0, i = 0; y < STUDIO_H; y++) {
    while (SEAM[i + 1]![0] < y) i++;
    const [y0, x0] = SEAM[i]!, [y1, x1] = SEAM[i + 1]!;
    out[y] = x0 + idiv((x1 - x0) * (y - y0), y1 - y0);
  }
  return out;
})();

/** The bare arms beside and below the garment, in hundredths of it: 16 and more on a short sleeve, under 14 on a long one, pushed up or not. */
function bareArms(m: Mask, w: number, h: number, cls: Classes): number {
  let y0 = h, y1 = 0, skin = 0;
  for (let k = 0; k < m.length; k++) if (m[k] === 1) { y0 = Math.min(y0, idiv(k, w)); y1 = idiv(k, w); }
  for (let y = y0 + idiv((y1 - y0) * 3, 10); y < Math.min(h, y1 + idiv(y1 - y0, 4)); y++) for (let x = 0; x < w; x++) if (cls[y * w + x] === 2) skin++;
  return idiv(skin * 100, Math.max(1, maskArea(m)));
}

/** Laid flat or hanging alone: a short sleeve leaves the garment much narrower further down, a long one hangs beside it. */
function longAlone(m: Mask, w: number, h: number): boolean {
  let y0 = h, y1 = 0;
  for (let k = 0; k < m.length; k++) if (m[k] === 1) { y0 = Math.min(y0, idiv(k, w)); y1 = idiv(k, w); }
  const span = (from: number, to: number) => {
    let a = w, b = 0;
    for (let y = y0 + idiv((y1 - y0) * from, 100); y < y0 + idiv((y1 - y0) * to, 100); y++) for (let x = 0; x < w; x++) if (m[y * w + x] === 1) { a = Math.min(a, x); b = Math.max(b, x); }
    return Math.max(1, b - a);
  };
  return span(65, 75) * 100 >= span(5, 45) * 85;
}

/** Whether the sleeves look short: how a new photo of a top is first taken for a T-shirt rather than a shirt. */
export const shortSleeves = (m: Mask, w: number, h: number, cls?: Classes | null) => cls && hasPerson(cls) ? bareArms(m, w, h, cls) >= 16 : !longAlone(m, w, h);

/** The template for a top of `type`, or null when the closet has none like it (a jacket, a kurta, a vest): its photo hangs then. The name's own words about the sleeves count first, then the photo, then what the type usually has. */
export function studioCut(type: string | undefined, name: string, m: Mask, w: number, h: number, cls?: Classes | null): string | null {
  if (/sleeve-?less|\bvest\b|\btank\b|\bgilet\b/i.test(name)) return null;
  const says = /\b(half|short)[\s-]+sleeve/i.test(name) ? false : /\b(full|long)[\s-]+sleeve/i.test(name) ? true : null;
  const bare = cls && hasPerson(cls) ? bareArms(m, w, h, cls) : longAlone(m, w, h) ? 0 : 100;
  const long = (most: number) => says ?? bare < most; // a shirt's long sleeves are often rolled up
  switch (type) {
    case "T-shirt": return long(14) ? "sweatshirt" : "tee";
    case "Polo": return "polo";
    case "Shirt": return long(26) ? "shirt" : "shirt-short";
    case "Henley": return long(26) ? "henley" : "henley-short";
    case "Sweater": case "Sweatshirt": return "sweatshirt";
    case "Hoodie": return "hoodie";
    default: return null;
  }
}

/** The template for a bottom of `type`, or null when the closet has none like it (a skirt). How wide its legs are: its name's own words, else its fit. */
export function legsCut(type: string | undefined, name: string, fit?: string): string | null {
  const slim = /\b(slim|skinny|tapered)\b/i.test(name), wide = /\b(baggy|wide|loose|relaxed|over-?sized?|balloon|parachute)\b/i.test(name), said = slim || wide || /\b(straight|regular)\b/i.test(name);
  const loose = wide || (!said && (fit === "Relaxed" || fit === "Oversized"));
  switch (type) {
    case "Jeans": return loose ? "jeans-wide" : slim || (!said && fit === "Fitted") ? "jeans-slim" : "jeans";
    case "Chinos": case "Trousers": return loose ? "chinos-wide" : "chinos";
    case "Cargo pants": return loose ? "cargo-wide" : "cargo";
    case "Joggers": return "joggers";
    case "Pyjama": return "pyjama";
    case "Shorts": return /\bcargos?\b/i.test(name) ? "shorts-cargo" : "shorts";
    default: return null;
  }
}

/** What the photo says of the cloth. `on`: the mask (`w` x `h`) pulled in a little, `scale`: photo pixels to one of its; `cx`, `cy`: the middle of its top, in photo pixels, `lean`: how far that middle moves for each one down; `k`: photo pixels to one of the template's; `base`: its main colour; `light`: how much brighter it is drawn. */
type Cloth = { p: Pix; on: Mask; w: number; h: number; scale: number; cx: number; lean: number; cy: number; k: number; base: [number, number, number]; light: number };

function readCloth(p: Pix, m: Mask, w: number, h: number, cls: Classes | null | undefined, exposure: number, legs: boolean): Cloth | null {
  let y0 = h, y1 = 0;
  for (let k = 0; k < m.length; k++) if (m[k] === 1) { y0 = Math.min(y0, idiv(k, w)); y1 = idiv(k, w) + 1; }
  const tall = y1 - y0;
  if (tall < 20) return null;
  const ls: number[] = [], rs: number[] = [], spans: number[] = []; // the longest run of each row from 45% to 90% down
  for (let y = y0 + idiv(tall * 45, 100); y < y0 + idiv(tall * 90, 100); y++) {
    let a = 0, b = 0, first = -1, last = 0;
    for (let x = 0, from = 0; x <= w; x++) {
      if (x < w && m[y * w + x] === 1) { if (first < 0) first = x; last = x + 1; continue; }
      if (x - from > b - a) { a = from; b = x; }
      from = x + 1;
    }
    if (b > a) { ls.push(a); rs.push(b); spans.push(last - first); }
  }
  if (ls.length === 0) return null;
  const mid = (v: number[]) => v.sort((a, b) => a - b)[idiv(v.length, 2)]!;
  let l = mid(ls), r = mid(rs);
  const person = !!cls && hasPerson(cls), bare = person ? bareArms(m, w, h, cls!) : 100;
  // long sleeves hanging against the body: the run is both
  if ((person ? bare < 14 : longAlone(m, w, h)) && mid(spans) * 100 < (r - l) * 112) { const c = (l + r) / 2, half = (r - l) * 0.36; l = c - half; r = c + half; }
  // the neck: skin and hair just over the shoulders, else the middle
  let n = 0, sum = 0;
  if (person) for (let y = Math.max(0, y0 - idiv(tall, 12)); y < y0 + idiv(tall, 12); y++) for (let x = 0; x < w; x++) if (cls![y * w + x] === 2 || cls![y * w + x] === 3) { n++; sum += x; }
  const bottom = (l + r) / 2, top = n > 20 ? sum / n : bottom, scale = p.w / w;
  // on a body the sides of the flat garment are round the back: what shows is about nine tenths of it
  const k = ((r - l) * scale) / (person ? 350 : 395);
  // the mask pulled in by 2: no halo of what was behind
  const on = new Uint8Array(m.length);
  for (let y = 2; y < h - 2; y++) for (let x = 2; x < w - 2; x++) {
    const i = y * w + x;
    if (m[i] === 1 && m[i - 2] === 1 && m[i + 2] === 1 && m[i - 2 * w] === 1 && m[i + 2 * w] === 1) on[i] = 1;
  }
  // the main colour: the middle value of the body, then of what is near it a little to the light side; of legs all of
  // them, and more to the light side (one is mostly in the other's shadow)
  const from = legs ? 0 : Math.floor(l + (r - l) * 0.2), to = legs ? w : l + (r - l) * 0.8;
  const hist = [new Int32Array(256), new Int32Array(256), new Int32Array(256)];
  const pick = (near: number[] | null, part: number): number[] => {
    for (const v of hist) v.fill(0);
    let count = 0;
    for (let y = y0 + idiv(tall, 5); y < y0 + idiv(tall * 9, 10); y++) for (let x = from; x < to; x++) {
      if (x < 0 || x >= w || on[y * w + x] === 0) continue;
      const i = (Math.floor((y + 0.5) * scale) * p.w + Math.floor((x + 0.5) * scale)) * 4;
      if (i + 2 >= p.rgba.length) continue;
      const c = [p.rgba[i]!, p.rgba[i + 1]!, p.rgba[i + 2]!];
      if (near && (Math.abs(c[0]! - near[0]!) > 40 || Math.abs(c[1]! - near[1]!) > 40 || Math.abs(c[2]! - near[2]!) > 40)) continue;
      count++;
      for (let a = 0; a < 3; a++) hist[a]![c[a]!]!++;
    }
    return hist.map((v) => { let s = 0; for (let i = 0; i < 256; i++) { s += v[i]!; if (s * 100 > count * part) return i; } return 0; });
  };
  const first = pick(null, 50), b = pick(first, legs ? 70 : 60);
  return { p, on, w, h, scale, cx: top * scale, lean: ((bottom - top) * scale) / (tall * scale * 0.67), cy: y0 * scale, k, base: [b[0]!, b[1]!, b[2]!], light: exposure / 100 };
}

/** The photo's colour at (x, y), smoothly; over a template pixel of `k` of its own. Into `out`. */
function sample(p: Pix, x: number, y: number, k: number, out: Float64Array) {
  const n = k > 1.3 ? 2 : 1;
  out[0] = out[1] = out[2] = 0;
  for (let i = 0; i < n * n; i++) {
    const px = Math.min(p.w - 1.001, Math.max(0, x + (n === 1 ? 0 : ((i % 2) - 0.5) * k * 0.5))), py = Math.min(p.h - 1.001, Math.max(0, y + (n === 1 ? 0 : (idiv(i, 2) - 0.5) * k * 0.5)));
    const ix = Math.floor(px), iy = Math.floor(py), fx = px - ix, fy = py - iy, j = (iy * p.w + ix) * 4, d = p.w * 4;
    for (let c = 0; c < 3; c++) out[c]! += (p.rgba[j + c]! * (1 - fx) * (1 - fy) + p.rgba[j + 4 + c]! * fx * (1 - fy) + p.rgba[j + d + c]! * (1 - fx) * fy + p.rgba[j + d + 4 + c]! * fx * fy) / (n * n);
  }
}

/** The largest rectangle of clothes in `c.on` (x0, y0, x1, y1), left or right of the middle when `split` (a shirt's buttons stay out of it). */
function plainPart(c: Cloth, split: boolean): [number, number, number, number] | null {
  const { on, w, h } = c, up = new Int32Array(w), gap = Math.max(2, idiv(w, 60));
  let best = 0, box: [number, number, number, number] | null = null;
  for (let y = 0; y < h; y++) {
    const middle = Math.round((c.cx + c.lean * (y * c.scale - c.cy)) / c.scale), open: number[] = [];
    for (let x = 0; x <= w; x++) {
      if (x < w) up[x] = on[y * w + x] === 1 && !(split && Math.abs(x - middle) <= gap) ? up[x]! + 1 : 0;
      const now = x < w ? up[x]! : 0;
      while (open.length > 0 && up[open[open.length - 1]!]! >= now) {
        const tall = up[open.pop()!]!, from = open.length > 0 ? open[open.length - 1]! + 1 : 0;
        if (tall * (x - from) > best) { best = tall * (x - from); box = [from, y + 1 - tall, x, y + 1]; }
      }
      if (x < w) open.push(x);
    }
  }
  return best * 20 >= maskArea(on) ? box : null;
}

/** 1: the part's stripes run down, 2: they run across, 0: neither (the colour changes both ways). */
function stripes(c: Cloth, part: [number, number, number, number]): 0 | 1 | 2 {
  const { p, scale } = c, x0 = Math.ceil(part[0] * scale), y0 = Math.ceil(part[1] * scale), x1 = Math.floor(part[2] * scale), y1 = Math.floor(part[3] * scale), d = Math.max(1, Math.round(c.k * 2));
  let across = 0, down = 0;
  for (let y = y0; y < y1 - d; y += d) for (let x = x0; x < x1 - d; x += d) {
    const i = (y * p.w + x) * 4, r = i + d * 4, b = i + d * p.w * 4;
    for (let a = 0; a < 3; a++) { across += Math.abs(p.rgba[i + a]! - p.rgba[r + a]!); down += Math.abs(p.rgba[i + a]! - p.rgba[b + a]!); }
  }
  return across > 3 * down ? 1 : down > 3 * across ? 2 : 0;
}

/** v folded back and forth into a..b, so a pattern goes on past where the photo shows it. */
function fold(v: number, a: number, b: number): number {
  const len = b - a, t = (v - a) / (2 * len), f = (t - Math.floor(t)) * 2 * len;
  return a + (f < len ? f : 2 * len - f);
}

/** Only what is printed or sewn on in `a` (0 to 255 a pixel, how far it is from the cloth's own colour): patches with sharp edges, away from the body's sides (small ones only on the chest: a slit beside an arm is small too); a fold, a light or a shadow is neither. */
function printOnly(a: Uint8Array, w: number, h: number, edge: Uint8Array): void {
  // patches within 5 pixels are one print (letters), through a coarse grid
  const reach = 5, gw = idiv(w, reach) + 1, gh = idiv(h, reach) + 1, seen = new Uint8Array(gw * gh), todo = new Int32Array(gw * gh), cell = new Int32Array(gw * gh), side = new Uint8Array(gw * gh), steep = new Int32Array(gw * gh), rim = new Int32Array(gw * gh);
  for (let y = 1; y < h - 1; y++) for (let x = 1; x < w - 1; x++) {
    const i = y * w + x, g = idiv(y, reach) * gw + idiv(x, reach);
    if (edge[i] === 1) side[g] = 1;
    if (a[i]! < 110) continue;
    cell[g]!++;
    if (a[i - 1]! < 110 || a[i + 1]! < 110 || a[i - w]! < 110 || a[i + w]! < 110) {
      rim[g]!++;
      const low = Math.min(a[Math.max(0, i - 3)]!, a[Math.min(w * h - 1, i + 3)]!, a[Math.max(0, i - 3 * w)]!, a[Math.min(w * h - 1, i + 3 * w)]!);
      if (low < 12) steep[g]!++;
    }
  }
  const keep = new Uint8Array(gw * gh);
  for (let s = 0; s < gw * gh; s++) {
    if (cell[s] === 0 || seen[s] === 1) continue;
    let from = 0, to = 0, area = 0, touch = 0, rims = 0, sharp = 0, mid = 0;
    todo[to++] = s;
    seen[s] = 1;
    while (from < to) {
      const g = todo[from++]!, gx = g % gw, gy = idiv(g, gw);
      area += cell[g]!;
      touch += side[g]!;
      rims += rim[g]!;
      sharp += steep[g]!;
      if (gx * reach > w * 0.32 && gx * reach < w * 0.68) mid = 1;
      for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
        const nx = gx + dx, ny = gy + dy, q = ny * gw + nx;
        if (nx < 0 || ny < 0 || nx >= gw || ny >= gh || seen[q] === 1 || cell[q] === 0) continue;
        seen[q] = 1;
        todo[to++] = q;
      }
    }
    if (area >= (mid === 1 ? 40 : 600) && touch === 0 && sharp * 100 >= rims * 55) for (let i = 0; i < to; i++) keep[todo[i]!] = 1;
  }
  for (let g = 0; g < gw * gh; g++) {
    const gx = g % gw, gy = idiv(g, gw);
    let near = 0; // the soft rim of a kept patch stays too
    for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) if (gx + dx >= 0 && gy + dy >= 0 && gx + dx < gw && gy + dy < gh) near |= keep[(gy + dy) * gw + gx + dx]!;
    if (near === 1) continue;
    for (let y = gy * reach; y < Math.min(h, (gy + 1) * reach); y++) for (let x = gx * reach; x < Math.min(w, (gx + 1) * reach); x++) a[y * w + x] = 0;
  }
}

/** `t` (a template: a top's is STUDIO_W wide, a bottom's narrower) in the cloth of the photo `p`, whose piece is `m` (w x h over the whole photo). `cut`: the template's name; `own`: the photo shows this very side, so its print comes too (the front; a back with its own photo; never a bottom's: a knee or a pocket is no print). Null when the photo says too little. `exposure` as cutoutPng's. */
export function studio(t: Pix, cut: string, view: StudioView, p: Pix, m: Mask, w: number, h: number, o: { cls?: Classes | null; exposure?: number; own?: boolean } = {}): Pix | null {
  const W = t.w, H = t.h, legs = W !== STUDIO_W, c = readCloth(p, m, w, h, o.cls, o.exposure ?? 100, legs);
  if (!c) return null;
  if (legs) { // the legs stand, sit or walk in the photo: only how large they are in it counts
    const [x0, y0, x1, y1] = maskBox(m, w, h)!;
    c.cx = ((x0 + x1) * c.scale) / 2;
    c.lean = 0;
    c.cy = y0 * c.scale;
    c.k = ((y1 - y0) * c.scale) / (cut.startsWith("shorts") ? 398 : H);
  }
  const n = W * H, out = new Uint8ClampedArray(n * 4), px = new Float64Array(3), [br, bg, bb] = c.base, by = br * 0.299 + bg * 0.587 + bb * 0.114, up = Math.max(0, 34 - by); // black cloth as the built-in black jeans: its folds show, and it shows on a dark page
  const buttons = cut.startsWith("shirt") || cut.startsWith("henley") || cut === "polo", short = cut === "tee" || cut === "polo" || cut.endsWith("-short");
  const sx = (x: number, y: number) => c.cx + c.lean * (y - 18) * c.k + (x - W / 2) * c.k, sy = (y: number) => c.cy + (y - 18) * c.k;
  // how far the photo is from the plain cloth, over the body
  const a = new Uint8Array(n), edge = new Uint8Array(n), cells = new Int32Array(16), of = new Int32Array(16);
  const from = cut === "hoodie" ? 125 : 60, to = H - 60, rim = legs ? 30 : 133;
  for (let y = from; y < to; y++) for (let x = (legs ? 24 : seam[y]!) + 6, end = W - x; x < end; x++) {
    const i = y * W + x, X = sx(x, y), Y = sy(y), mx = Math.floor(X / c.scale), my = Math.floor(Y / c.scale);
    if (mx < 0 || my < 0 || mx >= w || my >= h || c.on[my * w + mx] === 0) { edge[i] = 1; continue; }
    if (mx < 3 || mx >= w - 3 || c.on[my * w + mx - 2] === 0 || c.on[my * w + mx + 2] === 0 || (!legs && (x < seam[y]! + 10 || x >= W - seam[y]! - 10))) edge[i] = 1;
    sample(p, X, Y, c.k, px);
    const r = px[0]!, g = px[1]!, b = px[2]!, l = r * 0.299 + g * 0.587 + b * 0.114, f = Math.min(1.6, Math.max(0.5, l / Math.max(1, by)));
    const tint = Math.max(Math.abs(r - l - (br - by) * f), Math.abs(g - l - (bg - by) * f), Math.abs(b - l - (bb - by) * f)), far = tint * 1.6 + Math.max(0, Math.abs(l - by) - (0.35 * by + 12));
    const v = Math.floor(Math.min(1, Math.max(0, (far - 18) / 24)) * 255), cell = Math.min(3, idiv((y - from) * 4, to - from)) * 4 + Math.min(3, idiv((x - rim) * 4, W - 2 * rim));
    a[i] = v;
    if (x >= rim && x < W - rim) { of[cell]!++; if (v > 127) cells[cell]!++; }
  }
  let full = 0, seen = 0;
  for (let i = 0; i < 16; i++) { if (of[i]! < 200) continue; seen++; if (cells[i]! * 100 >= of[i]! * 8) full++; }
  const all = seen > 0 && full * 100 >= seen * 75, part = all ? plainPart(c, buttons) : null;
  if (all && !part) return null;
  if (!all) {
    if (!legs && (o.own ?? view === "front")) {
      if (view === "front" && buttons) { // the template has its own buttons
        const half = cut.startsWith("shirt") ? 24 : 28, end = cut.startsWith("shirt") ? H : 250;
        for (let y = 0; y < end; y++) for (let x = W / 2 - 0.5 - half; x < W / 2 + half; x++) a[y * W + x] = 0;
      }
      for (let y = 0; y < (view === "front" ? 105 : 40); y++) a.fill(0, y * W, (y + 1) * W); // the collar
      printOnly(a, W, H, edge);
    } else a.fill(0);
  }
  // stripes: one clean line across them, drawn out straight (a body bends them)
  const way = part ? stripes(c, part) : 0;
  const [u0, v0, u1, v1] = part ? part.map((v) => v * c.scale) as [number, number, number, number] : [0, 0, 0, 0];
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const i = y * W + x, q = i * 4, alpha = t.rgba[q + 3]!;
    if (alpha === 0) continue;
    const shade = t.rgba[q]! / 128;
    let r = br + up, g = bg + up, b = bb + up;
    if (all) {
      let X = sx(x, y), Y = sy(y);
      const s = seam[y] ?? 0, left = !legs && view !== "side" && x < s, right = !legs && view !== "side" && x >= W - s;
      if (left || right) { // along the sleeve: 20 degrees out on a short one, 9 on a long one
        const cos = short ? 0.94 : 0.988, sin = short ? 0.342 : 0.156, dx = left ? x - 110 : W - 1 - x - 110, dy = y - 90, along = dx * cos + dy * sin, down = dy * cos - dx * sin;
        X = c.cx + (left ? along - 60 : 60 - along) * c.k;
        Y = c.cy + (down + 90) * c.k;
      }
      sample(p, way === 2 ? (u0 + u1) / 2 : fold(X, u0, u1), way === 1 ? (v0 + v1) / 2 : fold(Y, v0, v1), c.k, px);
      r = px[0]!;
      g = px[1]!;
      b = px[2]!;
    } else if (a[i]! > 0) {
      sample(p, sx(x, y), sy(y), c.k, px);
      const f = a[i]! / 255;
      r += (px[0]! - r) * f;
      g += (px[1]! - g) * f;
      b += (px[2]! - b) * f;
    }
    const lift = Math.max(0, shade - 1) * 14;
    out[q] = Math.floor(Math.min(255, r * c.light * shade + lift));
    out[q + 1] = Math.floor(Math.min(255, g * c.light * shade + lift));
    out[q + 2] = Math.floor(Math.min(255, b * c.light * shade + lift));
    out[q + 3] = alpha;
  }
  return { w: W, h: H, rgba: out };
}
