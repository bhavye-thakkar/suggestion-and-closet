// Cuts a piece out of its photo in the browser: no model, nothing uploaded. Also names its colour and
// pattern. The app runs the same rules (app/lib/cutout.dart); both are pinned by app/test/cutout_cases.json,
// so every number here is a whole number and every loop runs in the same order.
//
// ponytail: a colour flood, not a learned model. A flat lay or a plain wall comes out clean; a busy room
// needs a tap on the piece (it grows the piece's own colours from there) or the brush. Upgrade path: an
// on-device segmentation model behind the same Mask.

/** Straight (not premultiplied) RGBA pixels. */
export type Pix = { w: number; h: number; rgba: Uint8Array | Uint8ClampedArray };
/** One byte a pixel: 1 = part of the piece. */
export type Mask = Uint8Array;
/** What the on-device clothes model (MediaPipe's multiclass selfie model) says of each pixel, at the mask's own size: 0 background, 1 hair, 2 body skin, 3 face skin, 4 clothes, 5 other (accessories). */
export type Classes = Uint8Array;
export const CLOTHES = 4;

/** A person is in the photo when the model sees hair, skin or a face on at least 3% of it: then its clothes are trusted. (On a garment alone, a flat lay, it can mistake a bed for clothes, and a dark crumpled sheet saved as WebP read as 2.5% hair, skin and face; the owner's test photo of a model, 8.2%.) */
export function hasPerson(c: Classes) {
  let n = 0;
  for (const v of c) if (v >= 1 && v <= 3) n++;
  return n * 100 >= c.length * 3;
}

/** The long side the mask is worked out at; the saved cut-out is the full photo with it scaled up. */
export const MASK_SIDE = 448;

// Colours are compared as brightness and two colour axes (YCbCr), the colour counting four times: shade
// on the cloth changes the brightness, another thing changes the colour. Squared distances:
const NEAR = 1600, STEP = 400, FAR = 4000;
const idiv = (a: number, b: number) => Math.trunc(a / b);
const yOf = (r: number, g: number, b: number) => (77 * r + 150 * g + 29 * b) >> 8;
const cbOf = (r: number, g: number, b: number) => (-43 * r - 85 * g + 128 * b) >> 8;
const crOf = (r: number, g: number, b: number) => (128 * r - 107 * g - 21 * b) >> 8;

/** Brightness, blue-ness and red-ness of every pixel. */
function ycc(p: Pix): Int16Array {
  const n = p.w * p.h, px = p.rgba, out = new Int16Array(n * 3);
  for (let k = 0; k < n; k++) {
    const r = px[k * 4]!, g = px[k * 4 + 1]!, b = px[k * 4 + 2]!;
    out[k * 3] = yOf(r, g, b);
    out[k * 3 + 1] = cbOf(r, g, b);
    out[k * 3 + 2] = crOf(r, g, b);
  }
  return out;
}
const d2 = (dy: number, db: number, dr: number) => dy * dy + 4 * (db * db + dr * dr);

function nearest(c: Int16Array, i: number, seeds: number[]) {
  let best = 1 << 30;
  for (let s = 0; s < seeds.length; s += 3) {
    const d = d2(c[i]! - seeds[s]!, c[i + 1]! - seeds[s + 1]!, c[i + 2]! - seeds[s + 2]!);
    if (d < best) best = d;
  }
  return best;
}

/** The commonest colours among the pixels `at`, flat as y, cb, cr, y, cb, cr…: bins of 16 levels an RGB channel, the first always, the rest while each holds at least `share`% of them, at most `most`. */
function seedsOf(p: Pix, at: number[], share: number, most: number): number[] {
  const count = new Map<number, number>(), sum = new Map<number, [number, number, number]>();
  for (const k of at) {
    const i = k * 4, r = p.rgba[i]!, g = p.rgba[i + 1]!, b = p.rgba[i + 2]!;
    const key = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4);
    count.set(key, (count.get(key) ?? 0) + 1);
    let s = sum.get(key);
    if (!s) sum.set(key, (s = [0, 0, 0]));
    s[0] += r;
    s[1] += g;
    s[2] += b;
  }
  const keys = [...count.keys()].sort((a, b) => (count.get(a) !== count.get(b) ? count.get(b)! - count.get(a)! : a - b));
  const out: number[] = [];
  for (const key of keys.slice(0, most)) {
    const n = count.get(key)!;
    if (out.length && n * 100 < at.length * share) break;
    const s = sum.get(key)!, r = idiv(s[0], n), g = idiv(s[1], n), b = idiv(s[2], n);
    out.push(yOf(r, g, b), cbOf(r, g, b), crOf(r, g, b));
  }
  return out;
}

/** Everything joined to `start` through colours near `seeds`, or near the neighbour it was reached from: with `chain` that goes on and on (shading on the cloth is followed), without it only one pixel past the seeds' own colours (the soft edge of a background, never a walk along it into the piece). Only starts near the seeds start it: a tap's whole disc is passed, so a tap on a button or a logo grows from the cloth round it. `allowed`: where it may grow at all (the model's clothes). */
function grow(p: Pix, start: number[], seeds: number[], chain = true, allowed?: Mask): Mask {
  const w = p.w, n = p.w * p.h, c = ycc(p), out = new Uint8Array(n), dist = new Int32Array(n).fill(-1);
  const queue = new Int32Array(n);
  let head = 0, tail = 0;
  const d = (k: number) => {
    let v = dist[k]!;
    if (v < 0) dist[k] = v = nearest(c, k * 3, seeds);
    return v;
  };
  const visit = (from: number, k: number) => {
    if (out[k] === 1 || (allowed && allowed[k] === 0)) return;
    const dk = d(k);
    if (dk > NEAR) {
      if (dk > FAR || (!chain && d(from) > NEAR)) return;
      const i = from * 3, j = k * 3;
      if (d2(c[i]! - c[j]!, c[i + 1]! - c[j + 1]!, c[i + 2]! - c[j + 2]!) > STEP) return;
    }
    if (chain && !sameWay(c, k * 3, seeds)) return; // through shadow, yes; into another colour (navy into brown wood), no
    out[k] = 1;
    queue[tail++] = k;
  };
  for (const k of start) {
    if (out[k] === 1 || d(k) > NEAR) continue;
    out[k] = 1;
    queue[tail++] = k;
  }
  while (head < tail) {
    const k = queue[head++]!, x = k % w;
    if (x > 0) visit(k, k - 1);
    if (x < w - 1) visit(k, k + 1);
    if (k >= w) visit(k, k - w);
    if (k < n - w) visit(k, k + w);
  }
  return out;
}

/** Whether the pixel at `j` is one of the piece's colours. Greys and dark shadows always are. A clearly coloured pixel must point the same way round the colour wheel as at least one seed with any tint (dark navy is still a little blue, so brown wood is out; red and black checks stay whole); a piece with no tint at all (grey, black, white) doesn't grow into clear colour. */
function sameWay(c: Int16Array, j: number, seeds: number[]) {
  const cb = c[j + 1]!, cr = c[j + 2]!, chroma = cb * cb + cr * cr;
  if (chroma < 64) return true;
  let tinted = false;
  for (let i = 0; i < seeds.length; i += 3) {
    const sb = seeds[i + 1]!, sr = seeds[i + 2]!;
    if (sb * sb + sr * sr < 4) continue;
    tinted = true;
    if (cb * sb + cr * sr >= 0) return true;
  }
  return !tinted && chroma <= 300;
}

/** The region grown (`grow`) or shrunk by a square of `r` each way: rows, then columns. Past the photo's edge counts as its edge pixel, so a piece the frame cuts off still reaches the frame. */
function morph(m: Mask, w: number, h: number, r: number, grow: boolean): Mask {
  const want = grow ? 1 : 0, tmp = new Uint8Array(w * h), out = new Uint8Array(w * h);
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      let v = 1 - want;
      for (let dx = -r; dx <= r; dx++) {
        const s = m[y * w + Math.min(w - 1, Math.max(0, x + dx))]!;
        if (s === want) {
          v = want;
          break;
        }
      }
      tmp[y * w + x] = v;
    }
  }
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      let v = 1 - want;
      for (let dy = -r; dy <= r; dy++) {
        const s = tmp[Math.min(h - 1, Math.max(0, y + dy)) * w + x]!;
        if (s === want) {
          v = want;
          break;
        }
      }
      out[y * w + x] = v;
    }
  }
  return out;
}

/** A 3 x 3 majority vote, then the outline made clean like a studio cut-out: an opening takes off specks and thin strips of background, a closing fills bites out of the edge. Then the one region kept: the one holding `keep` when it survived, else the largest (on a tie, the first met). Its holes are filled when small (a button) or not the colour of the photo's edges (a print); background seen through a gap, as between an arm and the body, stays out. Without `p` every hole is filled. */
function tidy(w: number, h: number, m: Mask, keep: number | null, p?: Pix, cls?: Classes): Mask {
  const n = w * h, voted = new Uint8Array(n);
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      let c = 0;
      for (let dy = -1; dy <= 1; dy++) {
        const yy = y + dy;
        if (yy < 0 || yy >= h) continue;
        for (let dx = -1; dx <= 1; dx++) {
          const xx = x + dx;
          if (xx >= 0 && xx < w) c += m[yy * w + xx]!;
        }
      }
      voted[y * w + x] = c >= 5 ? 1 : 0;
    }
  }
  const r = Math.max(1, idiv(Math.max(w, h), 110));
  // the closing reaches twice as far: shadow bites are wider than the specks the opening takes off
  const s = morph(morph(morph(morph(voted, w, h, r, false), w, h, r, true), w, h, 2 * r, true), w, h, 2 * r, false);
  // with the model, the closing fills bites in the clothes but never reaches past them: a neck in an open collar or the room between an arm and the body is a dent it would smooth over
  if (cls) for (let k = 0; k < n; k++) if (cls[k] !== CLOTHES) s[k] = 0;
  // regions, 8-connected
  const label = new Int32Array(n), queue = new Int32Array(n);
  let regions = 0, best = 0, bestSize = 0, held = 0;
  for (let k0 = 0; k0 < n; k0++) {
    if (s[k0] === 0 || label[k0] !== 0) continue;
    const id = ++regions;
    let head = 0, tail = 0;
    label[k0] = id;
    queue[tail++] = k0;
    while (head < tail) {
      const k = queue[head++]!, x = k % w, y = idiv(k, w);
      for (let dy = -1; dy <= 1; dy++) {
        const yy = y + dy;
        if (yy < 0 || yy >= h) continue;
        for (let dx = -1; dx <= 1; dx++) {
          const xx = x + dx;
          if (xx < 0 || xx >= w) continue;
          const j = yy * w + xx;
          if (s[j] === 1 && label[j] === 0) {
            label[j] = id;
            queue[tail++] = j;
          }
        }
      }
    }
    if (tail > bestSize) {
      bestSize = tail;
      best = id;
    }
    if (keep !== null && label[keep] === id) held = id;
  }
  const want = held !== 0 ? held : best;
  const out = new Uint8Array(n);
  if (want === 0) return out;
  for (let k = 0; k < n; k++) if (label[k] === want) out[k] = 1;
  // holes: whatever the outside can't reach, 4-connected from the frame
  const outside = new Uint8Array(n);
  let head = 0, tail = 0;
  const reach = (k: number) => {
    if (out[k] === 1 || outside[k] === 1) return;
    outside[k] = 1;
    queue[tail++] = k;
  };
  for (let x = 0; x < w; x++) {
    reach(x);
    reach((h - 1) * w + x);
  }
  for (let y = 0; y < h; y++) {
    reach(y * w);
    reach(y * w + w - 1);
  }
  while (head < tail) {
    const k = queue[head++]!, x = k % w;
    if (x > 0) reach(k - 1);
    if (x < w - 1) reach(k + 1);
    if (k >= w) reach(k - w);
    if (k < n - w) reach(k + w);
  }
  const c = p ? ycc(p) : null, bg = p ? seedsOf(p, frame(w, h), 4, 6) : [];
  for (let k0 = 0; k0 < n; k0++) {
    if (out[k0] === 1 || outside[k0] === 1) continue;
    // one hole, 4-connected: how big, and its average colour
    head = 0;
    tail = 0;
    outside[k0] = 2;
    queue[tail++] = k0;
    let y = 0, cb = 0, cr = 0, worn = 0;
    while (head < tail) {
      const k = queue[head++]!, x = k % w;
      if (cls && cls[k]! >= CLOTHES) worn++;
      if (c) {
        y += c[k * 3]!;
        cb += c[k * 3 + 1]!;
        cr += c[k * 3 + 2]!;
      }
      for (const j of [x > 0 ? k - 1 : -1, x < w - 1 ? k + 1 : -1, k >= w ? k - w : -1, k < n - w ? k + w : -1]) {
        if (j >= 0 && out[j] === 0 && outside[j] === 0) {
          outside[j] = 2;
          queue[tail++] = j;
        }
      }
    }
    // with the model: only what it calls clothes (or something worn on them), however small, so a neck in an open collar or the room between an arm and the body stays out; without: small, or not a colour of the photo's edges
    let fill = cls ? worn * 2 >= tail : !c || tail * 500 <= n;
    if (!fill && !cls) {
      const my = idiv(y, tail), mb = idiv(cb, tail), mr = idiv(cr, tail);
      let near = 1 << 30;
      for (let i = 0; i < bg.length; i += 3) near = Math.min(near, d2(my - bg[i]!, mb - bg[i + 1]!, mr - bg[i + 2]!));
      fill = near > NEAR; // not a colour of the photo's edges: part of the piece (a print)
    }
    if (fill) for (let i = 0; i < tail; i++) out[queue[i]!] = 1;
  }
  return out;
}

/** Where the garment at `at` ends and another of nearly its colour begins (a navy T-shirt over navy shorts): the clothes on its own side of the hem, or all of them when no hem shows. A hem is a line across the body, a fifth to nine tenths of the way down, where nine columns in ten step to another shade or colour the same way and the cloth stays that way: a stripe, a pocket or a shadow comes back to the first colour. Steps are measured against the brightness, so dark cloth counts as much as light.
 *  ponytail: one hem a photo, the clearest; two garments of truly one colour (black on black) stay one piece. */
function ownSide(p: Pix, clothes: Mask, at: number): Mask {
  const { w, h } = p, c = ycc(p), sum = new Int32Array((h + 1) * w * 4); // down each column, over the clothes: how many, y, cb, cr
  let y0 = h, y1 = 0;
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const k = y * w + x, i = k * 4, j = i + w * 4, on = clothes[k]!;
      sum[j] = sum[i]! + on;
      for (let a = 0; a < 3; a++) sum[j + 1 + a] = sum[i + 1 + a]! + on * c[k * 3 + a]!;
      if (on === 0) continue;
      if (y < y0) y0 = y;
      y1 = y + 1;
    }
  }
  const tall = y1 - y0, gap = Math.max(1, idiv(tall, 150)), band = Math.max(3, idiv(tall, 24)), part = Math.max(3, idiv(tall, 15));
  /** The clothes' mean colour in columns xa to xb, rows ya to yb; null when under half of that is clothes. */
  const mean = (xa: number, xb: number, ya: number, yb: number): number[] | null => {
    const a = Math.max(0, ya), b = Math.min(h, yb);
    let n = 0, l = 0, u = 0, v = 0;
    for (let x = xa; x < xb && a < b; x++) {
      const i = (a * w + x) * 4, j = (b * w + x) * 4;
      n += sum[j]! - sum[i]!;
      l += sum[j + 1]! - sum[i + 1]!;
      u += sum[j + 2]! - sum[i + 2]!;
      v += sum[j + 3]! - sum[i + 3]!;
    }
    return n > 0 && n * 2 >= (xb - xa) * (yb - ya) ? [l / n, u / n, v / n] : null;
  };
  const step = (a: number[], b: number[]) => {
    const s = Math.max(a[0]!, b[0]!) + 12;
    return [(a[0]! - b[0]!) / s, (2 * (a[1]! - b[1]!)) / s, (2 * (a[2]! - b[2]!)) / s];
  };
  const dot = (a: number[], b: number[]) => a[0]! * b[0]! + a[1]! * b[1]! + a[2]! * b[2]!;
  let best = 0, row = 0, left = 0, right = 0, way = [0, 0, 0];
  for (let y = y0 + idiv(tall, 5); y < y1 - idiv(tall, 10); y++) {
    let a0 = 0, a1 = 0; // the row's longest run of clothes
    for (let x = 0, from = 0; x <= w; x++) {
      if (x < w && clothes[y * w + x] === 1) continue;
      if (x - from > a1 - a0) {
        a0 = from;
        a1 = x;
      }
      from = x + 1;
    }
    if (a1 - a0 < Math.max(8, idiv(w, 12))) continue;
    const q = idiv(a1 - a0, 6), steps: number[][] = [], u = [0, 0, 0]; // its middle two thirds: sleeves hang at the sides
    for (let x = a0 + q; x < a1 - q; x++) {
      const a = mean(x, x + 1, y - gap - band, y - gap), b = mean(x, x + 1, y + gap, y + gap + band);
      if (!a || !b) continue;
      const s = step(a, b);
      steps.push(s);
      for (let i = 0; i < 3; i++) u[i]! += s[i]!;
    }
    if (steps.length * 2 < a1 - a0 - 2 * q) continue;
    for (let i = 0; i < 3; i++) u[i]! /= steps.length;
    const size = dot(u, u);
    if (size < 0.1) continue;
    let same = 0, least = size;
    for (const s of steps) if (dot(s, u) > 0.3 * size) same++;
    if (same * 10 < steps.length * 9) continue;
    for (let i = 0; i < 5; i++) { // each of five parts above against each of five below: they all differ the same way
      const a = mean(a0 + q, a1 - q, y - gap - (i + 1) * part, y - gap - i * part);
      for (let j = 0; a && j < 5; j++) {
        const b = mean(a0 + q, a1 - q, y + gap + j * part, y + gap + (j + 1) * part);
        if (b) least = Math.min(least, dot(step(a, b), u));
      }
    }
    if (least < 0.3 * size || least <= best) continue;
    best = least;
    row = y;
    left = a0;
    right = a1;
    way = u;
  }
  if (best === 0) return clothes;
  // the hem's own row in each column (a shirt-tail curves), the nearer to that row the likelier (a crease in the trousers steps too)
  const rows = new Int32Array(w).fill(-1), half = Math.max(2, idiv(band, 2)), reach = Math.max(band, idiv(tall, 12)), least = 0.3 * dot(way, way);
  let first = -1, last = -1;
  for (let x = left; x < right; x++) {
    let top = least;
    for (let y = row - reach; y <= row + reach; y++) {
      const a = mean(x, x + 1, y - half, y), b = mean(x, x + 1, y, y + half), s = a && b ? (dot(step(a, b), way) * (2 * reach - Math.abs(y - row))) / (2 * reach) : 0;
      if (s > top) {
        top = s;
        rows[x] = y;
      }
    }
    if (rows[x]! < 0) continue;
    if (first < 0) first = x;
    last = x;
  }
  if (first < 0) return clothes;
  if ((first - left) * 6 <= right - left) first = left; // a sleeve beside the hem is wider than that
  if ((right - 1 - last) * 6 <= right - left) last = right - 1;
  const near = Math.max(2, idiv(w, 40));
  const hemAt = (x: number) => {
    const r: number[] = [];
    for (let i = Math.max(first, x - near); i <= Math.min(last, x + near); i++) if (rows[i]! >= 0) r.push(rows[i]!);
    r.sort((a, b) => a - b);
    return r.length > 0 ? r[idiv(r.length, 2)]! : row;
  };
  const ax = at % w, above = idiv(at, w) < (ax >= first && ax <= last ? hemAt(ax) : row), out = clothes.slice();
  for (let x = 0; x < w; x++) {
    if (x >= first && x <= last) {
      const y = hemAt(x);
      for (let i = above ? y : 0; i < (above ? h : y); i++) out[i * w + x] = 0;
      continue;
    }
    // beside the hem: a stretch of clothes that only begins (or ends) about there is the other garment's (hips wider than the hem), one that runs on past it is a sleeve
    for (let y = 0; y < h; y++) {
      if (clothes[y * w + x] === 0) continue;
      const from = y;
      while (y < h && clothes[y * w + x] === 1) y++;
      if (above ? from >= row - reach : y <= row + reach) for (let i = from; i < y; i++) out[i * w + x] = 0;
    }
  }
  return out;
}

/** With a person in the photo: the piece among the model's clothes at (x, y), or the clothes nearest to it (in rings out to a fifth of the photo), grown by its own colours inside the clothes only, so a shirt comes away from the trousers below it and the bed behind it; with `hem` (a person's clothes), when the colours run past one, only its own side of that (not for an object: a sleeve's shadow on one garment seen from the side looks like a hem). `whole` (nobody tapped): a piece its colours give in patches (checks, a print, a rough weave: it runs at least 80% of its side's height but covers under 90% of it, or is a scrap) is all the clothes on its side. Null when there are no clothes near. */
function worn(p: Pix, cls: Classes, x: number, y: number, hem: boolean, whole = false): Mask | null {
  const { w, h } = p, n = w * h, clothes = new Uint8Array(n);
  for (let k = 0; k < n; k++) clothes[k] = cls[k] === CLOTHES ? 1 : 0;
  let at = -1;
  for (let r = 0; r <= idiv(Math.max(w, h), 5) && at < 0; r++) {
    for (let dy = -r; dy <= r && at < 0; dy++) {
      for (let dx = -r; dx <= r; dx++) {
        if (Math.abs(dx) !== r && Math.abs(dy) !== r) continue; // the ring only
        const xx = x + dx, yy = y + dy;
        if (xx < 0 || xx >= w || yy < 0 || yy >= h || clothes[yy * w + xx] === 0) continue;
        at = yy * w + xx;
        break;
      }
    }
  }
  if (at < 0) return null;
  const ax = at % w, ay = idiv(at, w), r = Math.max(3, idiv(Math.max(w, h), 40));
  const disc: number[] = [];
  for (let dy = -r; dy <= r; dy++) for (let dx = -r; dx <= r; dx++) if (dx * dx + dy * dy <= r * r && ax + dx >= 0 && ax + dx < w && ay + dy >= 0 && ay + dy < h && clothes[(ay + dy) * w + ax + dx] === 1) disc.push((ay + dy) * w + ax + dx);
  const seeds = seedsOf(p, disc, 15, 3), side = hem ? ownSide(p, clothes, at) : clothes;
  let own = grow(p, disc, seeds, true, clothes), past = 0;
  for (let k = 0; k < n; k++) if (own[k] === 1 && side[k] === 0) past++;
  if (past * 100 >= maskArea(own) * 6) own = grow(p, disc, seeds, true, side);
  const piece = tidy(w, h, own, at, p, cls);
  if (!whole) return piece;
  const all = tidy(w, h, side, at, p, cls), area = maskArea(piece), a = maskBox(piece, w, h), b = maskBox(all, w, h);
  if (!b || area * 100 >= maskArea(all) * 90) return piece;
  return !a || area * 100 < n * 3 || (a[3] - a[1]) * 100 >= (b[3] - b[1]) * 80 ? all : piece;
}

/** How many of the photo's sides `m` reaches: a tenth of the 2% band along that side. */
function sidesOf(m: Mask, w: number, h: number) {
  const b = Math.max(2, idiv(Math.min(w, h), 50));
  let sides = 0;
  for (const [x0, y0, x1, y1] of [[0, 0, w, b], [0, h - b, w, h], [0, 0, b, h], [w - b, 0, w, h]] as const) {
    let on = 0;
    for (let y = y0; y < y1; y++) for (let x = x0; x < x1; x++) on += m[y * w + x]!;
    if (on * 10 >= (x1 - x0) * (y1 - y0)) sides++;
  }
  return sides;
}

/** The object model's mask (MagicTouch) is a thing in the photo, not the photo itself: at least 1% of it and short of all four sides (a point on the bed gives the bed). */
const isObject = (s: Mask, w: number, h: number) => maskArea(s) * 100 >= w * h && sidesOf(s, w, h) < 4;

/** Where to look in a region: its middle across, `aim` percent of the way down (a top high up, trousers low). */
function aimAt(m: Mask, w: number, h: number, aim: number): [number, number] {
  const [x0, y0, x1, y1] = maskBox(m, w, h) ?? [0, 0, w, h];
  return [idiv(x0 + x1, 2), Math.min(h - 1, y0 + idiv((y1 - y0) * aim, 100))];
}

/** The piece at (x, y) in the object model's mask `subject` (a photo with no person in it), grown by its own colours inside it as `worn` does in clothes: the whole object when that piece runs at least 80% of its height (one garment: its sleeves, print and trims sit beside or inside its own colours), else the piece alone (pieces stacked, as a shirt over trousers on a figure, gives the shirt). Null when no object is near. */
function lift(p: Pix, subject: Mask, x: number, y: number): Mask | null {
  const { w, h } = p, cls = subject.map((v) => (v ? CLOTHES : 0)), piece = worn(p, cls, x, y, false);
  if (!piece) return null;
  const whole = tidy(w, h, subject, y * w + x, p, cls), a = maskBox(piece, w, h), b = maskBox(whole, w, h);
  return b && (!a || (a[3] - a[1]) * 100 >= (b[3] - b[1]) * 80) ? whole : piece;
}

/** A photo that is already a cut-out (a piece copied out of a photo on an iPhone, a PNG with a clear background): its own see-through background is the mask, when at least 5% of it is clear and so is most of its frame. Null for an ordinary photo. */
export function alreadyCut(p: Pix): Mask | null {
  const n = p.w * p.h, m = new Uint8Array(n);
  let clear = 0;
  for (let k = 0; k < n; k++) {
    if (p.rgba[k * 4 + 3]! >= 128) m[k] = 1;
    else clear++;
  }
  if (clear * 20 < n) return null;
  const edge = frame(p.w, p.h);
  let open = 0;
  for (const k of edge) if (m[k] === 0) open++;
  return open * 2 >= edge.length ? m : null;
}

/** The pixels along the photo's edges, a 2% band. */
function frame(w: number, h: number): number[] {
  const b = Math.max(2, idiv(Math.min(w, h), 50)), out: number[] = [];
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) if (x < b || x >= w - b || y < b || y >= h - b) out.push(y * w + x);
  return out;
}

export function maskArea(m: Mask) {
  let a = 0;
  for (const v of m) a += v;
  return a;
}

/** The piece without what surrounds it. With the clothes model's `cls` and a person in the photo, the clothes in the middle of it; with no person and the object model's `subject` (the thing at the middle of the photo), the piece in that object. `aim` (percent) looks that far down the clothes or object instead of at the middle: a top high up, trousers low. Otherwise the colours along the photo's edges are taken for the background and flooded away, and when what is left runs off a side, the piece in the middle is taken instead. `found` is false when nothing sensible was left (then all is kept). */
export function autoMask(p: Pix, cls?: Classes, subject?: Mask, aim?: number): { mask: Mask; found: boolean } {
  const done = alreadyCut(p);
  if (done) return { mask: done, found: true };
  const { w, h } = p, n = w * h, border = frame(w, h);
  if (cls && hasPerson(cls)) {
    const [x, y] = aim === undefined ? [idiv(w, 2), idiv(h, 2)] : aimAt(cls.map((v) => (v === CLOTHES ? 1 : 0)), w, h, aim);
    const m = worn(p, cls, x, y, true, true);
    if (m && maskArea(m) * 100 >= n * 3) return { mask: m, found: true };
  }
  if (subject && isObject(subject, w, h)) {
    const [x, y] = aimAt(subject, w, h, aim ?? 50), m = lift(p, subject, x, y);
    if (m && maskArea(m) * 100 >= n * 3) return { mask: m, found: true };
  }
  const bg = grow(p, border, seedsOf(p, border, 4, 6), false);
  const fg = new Uint8Array(n);
  for (let k = 0; k < n; k++) fg[k] = 1 - bg[k]!;
  const m = tidy(w, h, fg, null, p), area = maskArea(m);
  if (sidesOf(m, w, h) >= 1) {
    const mid = tapMask(p, idiv(w, 2), idiv(h, 2)), a = maskArea(mid);
    if (a * 100 >= n * 6 && a * 100 <= n * 70) return { mask: mid, found: true };
  }
  if (area * 25 < n || area * 50 > n * 49) return { mask: new Uint8Array(n).fill(1), found: false };
  return { mask: m, found: true };
}

/** Only the piece at (x, y): its own colours, sampled round the tap, grown out from there; inside the model's clothes when `cls` shows a person and the tap is on clothes, unless those come to under 3% of the photo (a scrap the model saw of them, as autoMask); inside the object model's `subject` when the tap is on it. */
export function tapMask(p: Pix, x: number, y: number, cls?: Classes, subject?: Mask): Mask {
  const done = alreadyCut(p);
  if (done) return done; // a cut-out already: nothing to choose
  const { w, h } = p, r = Math.max(3, idiv(Math.max(w, h), 40));
  if (cls && cls[y * w + x] === CLOTHES && hasPerson(cls)) {
    const m = worn(p, cls, x, y, true);
    if (m && maskArea(m) * 100 >= w * h * 3) return m;
  }
  if (subject && subject[y * w + x] === 1 && isObject(subject, w, h)) {
    const m = lift(p, subject, x, y);
    if (m) return m;
  }
  const disc: number[] = [];
  for (let dy = -r; dy <= r; dy++) for (let dx = -r; dx <= r; dx++) if (dx * dx + dy * dy <= r * r && x + dx >= 0 && x + dx < w && y + dy >= 0 && y + dy < h) disc.push((y + dy) * w + x + dx);
  const at = y * w + x;
  return tidy(w, h, grow(p, disc, seedsOf(p, disc, 15, 3)), at, p);
}

/** The mask with a round brush of `radius` dabbed at (x, y): `keep` paints the piece back, else wipes it. */
export function brush(mask: Mask, w: number, h: number, x: number, y: number, radius: number, keep: boolean) {
  for (let dy = -radius; dy <= radius; dy++) {
    const yy = y + dy;
    if (yy < 0 || yy >= h) continue;
    for (let dx = -radius; dx <= radius; dx++) {
      const xx = x + dx;
      if (xx >= 0 && xx < w && dx * dx + dy * dy <= radius * radius) mask[yy * w + xx] = keep ? 1 : 0;
    }
  }
}

/** The smallest box round the piece as [left, top, right, bottom], right and bottom exclusive; null when empty. */
export function maskBox(m: Mask, w: number, h: number): [number, number, number, number] | null {
  let x0 = w, y0 = h, x1 = -1, y1 = -1;
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      if (m[y * w + x] === 0) continue;
      if (x < x0) x0 = x;
      if (x > x1) x1 = x;
      if (y < y0) y0 = y;
      if (y > y1) y1 = y;
    }
  }
  return x1 < 0 ? null : [x0, y0, x1 + 1, y1 + 1];
}

/** The piece's box with a little air round it, in fractions of the photo: [left, top, right, bottom]. (app/lib/cutout_io.dart) */
export function cropOf(m: Mask, w: number, h: number): [number, number, number, number] {
  const [x0, y0, x1, y1] = maskBox(m, w, h) ?? [0, 0, w, h], pad = Math.max(x1 - x0, y1 - y0) * 0.04;
  return [Math.max(0, (x0 - pad) / w), Math.max(0, (y0 - pad) / h), Math.min(1, (x1 + pad) / w), Math.min(1, (y1 + pad) / h)];
}

/** Whether the person in `c` looks to the right of the photo (the face right of the hair): a side photo is kept with its
 *  front to the left, as the 360° body reads it. (app/lib/cutout.dart) */
export function facesRight(c: Classes | undefined, w: number) {
  let face = 0, faces = 0, hair = 0, hairs = 0;
  c?.forEach((v, k) => {
    if (v === 3) { face += k % w; faces++; }
    if (v === 1) { hair += k % w; hairs++; }
  });
  return faces > 0 && hairs > 0 && face / faces > hair / hairs;
}

/** The mask as alpha with a soft edge just inside it (shrunk a pixel, then a 3 x 3 average): no halo of background, no stair-steps once it is stretched over the full photo. */
export function softAlpha(m: Mask, w: number, h: number): Uint8Array {
  const inner = morph(m, w, h, 1, false), a = new Uint8Array(w * h);
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      let c = 0;
      for (let dy = -1; dy <= 1; dy++) {
        const yy = y + dy;
        if (yy < 0 || yy >= h) continue;
        for (let dx = -1; dx <= 1; dx++) {
          const xx = x + dx;
          if (xx >= 0 && xx < w) c += inner[yy * w + xx]!;
        }
      }
      a[y * w + x] = idiv(c * 255, 9);
    }
  }
  return a;
}

/** How much a dim photo is brightened (in hundredths, 100 = as it is, at most 150): from the brightness 98% of the whole photo stays under, so a dark piece in good light keeps its own colour. */
export function exposureOf(p: Pix): number {
  const n = p.w * p.h, hist = new Int32Array(256);
  for (let k = 0; k < n; k++) hist[yOf(p.rgba[k * 4]!, p.rgba[k * 4 + 1]!, p.rgba[k * 4 + 2]!)]!++;
  let seen = 0, top = 255;
  for (let v = 255; v >= 0; v--) {
    seen += hist[v]!;
    if (seen * 50 >= n) {
      top = v;
      break;
    }
  }
  const gain = idiv(24000, Math.max(1, top));
  return gain <= 105 ? 100 : Math.min(150, gain);
}

/** FNV-1a over the mask, so two versions can be compared in a few characters. */
export function maskHash(m: Mask) {
  let h = 2166136261;
  for (const v of m) h = Math.imul(h ^ v, 16777619) >>> 0;
  return h.toString(16);
}

// ---- colour and pattern ------------------------------------------------------------------------

/** The names a colour can have, with a swatch for each. */
export const COLOURS: Record<string, string> = {
  Black: "#1a1a1a",
  Charcoal: "#3f3f44",
  Grey: "#8c8c8c",
  "Light grey": "#b4b4b4",
  White: "#f7f7f5",
  Cream: "#efe6d2",
  Beige: "#d8c3a0",
  Khaki: "#96875a",
  Tan: "#c08a55",
  Brown: "#6e4b2d",
  Maroon: "#6e1923",
  Red: "#c0222e",
  Pink: "#e896b4",
  Orange: "#e6781e",
  Mustard: "#c8a028",
  Yellow: "#f0d23c",
  Olive: "#6e6e32",
  Green: "#2e8b46",
  "Dark green": "#1e4b2d",
  Sage: "#9caf8c",
  Teal: "#0f7878",
  "Light blue": "#a0c3e6",
  Blue: "#2d5ab4",
  Navy: "#1c2850",
  Purple: "#6e3c8c",
  Lilac: "#beaad7",
  Plum: "#5a2346",
  Multicolour: "#9e9e9e",
};
export const PATTERNS = ["Solid", "Striped", "Checked", "Printed"];

const neutral = (c: number, v: number) => c < 18 || c * 100 < v * 14;
/** Looser for telling tones apart: a shadow on navy is still navy, not black. */
const grey = (c: number, v: number) => c < 8 || c * 100 < v * 14;
function hue(r: number, g: number, b: number, mx: number, c: number) {
  const h = mx === r ? idiv(60 * (g - b), c) : mx === g ? idiv(60 * (b - r), c) + 120 : idiv(60 * (r - g), c) + 240;
  return ((h % 360) + 360) % 360;
}

/** The everyday name of a colour. */
export function colourName(r: number, g: number, b: number): string {
  const mx = Math.max(r, g, b), mn = Math.min(r, g, b), c = mx - mn, v = mx;
  if (neutral(c, v)) {
    if (v < 50) return "Black";
    if (v < 95) return "Charcoal";
    if (v < 150) return "Grey";
    if (v < 190) return "Light grey";
    return r - b > 10 ? "Cream" : "White";
  }
  const h = hue(r, g, b, mx, c), s = idiv(c * 100, mx);
  if (h >= 20 && h < 65 && s < 50) return v >= 220 ? "Cream" : v >= 160 ? "Beige" : v >= 95 ? "Khaki" : "Brown";
  if (h < 12 || h >= 345) return v < 125 ? "Maroon" : v >= 170 && s < 45 ? "Pink" : "Red";
  if (h < 35) return v < 120 ? "Brown" : s < 60 ? "Tan" : "Orange";
  if (h < 68) return v < 120 ? "Olive" : s >= 60 && v < 225 ? "Mustard" : "Yellow";
  if (h < 165) return s < 35 ? "Sage" : h < 100 ? (v < 130 ? "Olive" : "Green") : v < 100 ? "Dark green" : "Green";
  if (h < 200) return v >= 170 && s < 50 ? "Light blue" : "Teal";
  if (h < 250) return v < 110 ? "Navy" : v >= 160 && s < 45 ? "Light blue" : "Blue";
  if (h < 290) return v >= 170 && s < 45 ? "Lilac" : "Purple";
  return v < 110 ? "Plum" : "Pink";
}

/** A coarse tone: 4 lightness steps for greys, else 15 hue steps. */
function tone(r: number, g: number, b: number) {
  const mx = Math.max(r, g, b), c = mx - Math.min(r, g, b);
  return grey(c, mx) ? 100 + idiv(mx, 64) : idiv(hue(r, g, b, mx, c), 24);
}
/** Tones that count as the same colour: the next hue step either way, or the next lightness step. */
function sameTone(a: number, b: number) {
  if (a >= 100 !== b >= 100) return false;
  if (a >= 100) return Math.abs(a - b) <= 1;
  const d = Math.abs(a - b);
  return d <= 1 || d === 14;
}

/** The piece's main colour and pattern, from the pixels the mask keeps. The colour is the commonest tone (a coloured one when at least 30% are coloured, so shadow on navy stays navy); the pattern comes from how often a pixel jumps to another colour from its neighbour: hardly ever = solid, one way = stripes, both ways in two colours = checks, else printed. */
/** Fine, faint stripes (pinstripes) the jump count misses: thin lines more than 10 brighter (or darker) than the pixels two either side, one way, on at least 6% of the piece, with under a third as many of the other kind that way (knit ribbing dips as often as it rises) and under a quarter as many the other way. */
function fineStripes(c: Int16Array, m: Mask, w: number, h: number) {
  let inside = 0, xb = 0, xd = 0, yb = 0, yd = 0; // lines across (x) and down (y), bright and dark
  for (let y = 2; y < h - 2; y++) {
    for (let x = 2; x < w - 2; x++) {
      const k = y * w + x;
      if (m[k] === 0 || m[k - 2] === 0 || m[k + 2] === 0 || m[k - 2 * w] === 0 || m[k + 2 * w] === 0) continue;
      inside++;
      const v = c[k * 3]!, l = c[(k - 2) * 3]!, r = c[(k + 2) * 3]!, u = c[(k - 2 * w) * 3]!, d = c[(k + 2 * w) * 3]!;
      if (v - l > 10 && v - r > 10) xb++;
      if (l - v > 10 && r - v > 10) xd++;
      if (v - u > 10 && v - d > 10) yb++;
      if (u - v > 10 && d - v > 10) yd++;
    }
  }
  const s = [xb, xd, yb, yd]; // i ^ 1: the other kind the same way; i ^ 2: the same kind the other way
  let i = 0;
  for (let j = 1; j < 4; j++) if (s[j]! > s[i]!) i = j;
  const n = s[i]!;
  return n > 0 && n * 100 >= inside * 6 && s[i ^ 1]! * 3 <= n && s[i ^ 2]! * 4 <= n;
}

export function readPiece(p: Pix, m: Mask): { colour: string; pattern: string } {
  const w = p.w, n = w * p.h, px = p.rgba, tones = new Int16Array(n).fill(-1), count = new Map<number, number>();
  let total = 0, coloured = 0;
  for (let k = 0; k < n; k++) {
    if (m[k] === 0) continue;
    const t = tone(px[k * 4]!, px[k * 4 + 1]!, px[k * 4 + 2]!);
    tones[k] = t;
    count.set(t, (count.get(t) ?? 0) + 1);
    total++;
    if (t < 100) coloured++;
  }
  if (total === 0) return { colour: "Multicolour", pattern: "Solid" };
  const top = (skip: (t: number) => boolean) => {
    let best = -1, most = 0;
    for (const [key, value] of count) {
      if (skip(key)) continue;
      if (value > most || (value === most && key < best)) {
        most = value;
        best = key;
      }
    }
    return best;
  };
  const share = (inside: (t: number) => boolean) => {
    let s = 0;
    for (const [key, value] of count) if (inside(key)) s += value;
    return s;
  };
  const a = coloured * 100 >= total * 30 ? top((t) => t >= 100) : top(() => false), inA = share((t) => sameTone(t, a));
  // the main colour: the average of its own pixels, so stripes don't mix into a third colour
  let r = 0, g = 0, b = 0;
  for (let k = 0; k < n; k++) {
    if (tones[k]! < 0 || !sameTone(tones[k]!, a)) continue;
    r += px[k * 4]!;
    g += px[k * 4 + 1]!;
    b += px[k * 4 + 2]!;
  }
  const colour = inA * 100 < total * 30 ? "Multicolour" : colourName(idiv(r, inA), idiv(g, inA), idiv(b, inA));
  const c = ycc(p);
  let across = 0, down = 0, pairs = 0;
  const jump = (i: number, j: number) => d2(c[i * 3]! - c[j * 3]!, c[i * 3 + 1]! - c[j * 3 + 1]!, c[i * 3 + 2]! - c[j * 3 + 2]!) > 2500;
  for (let k = 0; k < n; k++) {
    if (m[k] === 0) continue;
    if ((k + 1) % w !== 0 && m[k + 1] === 1) {
      pairs++;
      if (jump(k, k + 1)) across++;
    }
    if (k + w < n && m[k + w] === 1) {
      pairs++;
      if (jump(k, k + w)) down++;
    }
  }
  if ((across + down) * 100 < pairs * 4) return { colour, pattern: fineStripes(c, m, w, p.h) ? "Striped" : "Solid" };
  if (Math.min(across, down) * 100 < Math.max(across, down) * 35) return { colour, pattern: "Striped" };
  const bt = top((t) => sameTone(t, a)), inB = bt < 0 ? 0 : share((t) => sameTone(t, bt) && !sameTone(t, a));
  return { colour, pattern: (inA + inB) * 100 >= total * 75 ? "Checked" : "Printed" };
}
