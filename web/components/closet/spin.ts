// A real 360°: a solid body built from a piece's front, back and side pictures, turned and lit on the CPU
// (so it works without WebGL). Seen from the front, the back or a side it is exactly that picture.
// app/lib/spin.dart is the same code; scripts/check-spin.mts and app/test/spin_test.dart pin both.

/** Straight RGBA, 4 bytes a pixel. */
export type Pixels = { w: number; h: number; data: Uint8Array | Uint8ClampedArray };

export type SpinSource = {
  front: Pixels;
  back?: Pixels;
  /** Seen from the piece's right (the viewer's), its front to the left. Used for both sides when there is no `left`. */
  right?: Pixels;
  /** Seen from its left, when that differs (a shoe's heel). */
  left?: Pixels;
  /** How boxy it is seen from above: 2 an ellipse, 6 almost a box. */
  round?: number;
  /** The side picture has its front to the right instead. */
  sideFlipped?: boolean;
  /** Half its depth, in front-picture widths, when there is no side picture. */
  depth?: number;
  /** A piece on a hanger: the wire hook at its top is no deeper than it is thick. */
  hook?: boolean;
};

export type Spin = {
  w: number;
  h: number;
  /** Row y's points are rows[y] … rows[y + 1] - 1. */
  rows: Uint32Array;
  /** From the axis, in 1/16 px. */
  x: Int16Array;
  /** Towards the viewer, in 1/16 px. */
  z: Int16Array;
  /** 0xBBGGRR. */
  rgb: Uint32Array;
  /** Which way the surface faces: 256 to the turn, 0 at the viewer, 64 to the right. */
  facing: Uint8Array;
  /** The light already in the picture there, LIGHT's 0 … 255. */
  lit: Uint8Array;
};

/** How bright a surface is by the way it faces: a soft light from the upper left, dimmer towards the edges. */
const LIGHT = Uint8Array.from({ length: 256 }, (_, i) => {
  const a = (i / 256) * 2 * Math.PI;
  return Math.round(255 * (0.72 + 0.2 * Math.max(0, Math.cos(a + 0.5)) + 0.08 * Math.max(0, Math.cos(a))));
});

const SOLID = 110; // alpha from which a pixel belongs to the piece

/** The left and right end of everything solid in a row, or null. */
function extent(p: Pixels, y: number): [number, number] | null {
  let a = -1, b = -1;
  for (let x = 0, i = y * p.w * 4 + 3; x < p.w; x++, i += 4) if (p.data[i]! >= SOLID) { if (a < 0) a = x; b = x; }
  return a < 0 ? null : [a, b + 1];
}

/** One body at `height` rows. */
export function buildSpin(src: SpinSource, height = 700): Spin {
  const { front, back, right, left, round = 2.4, sideFlipped = false, depth = 0.1, hook = false } = src;
  const k = height / front.h, w = Math.round(front.w * k), h = height, cx = w / 2;

  // a picture's colour at (u, v) in body pixels, over the row below it for the in-between; -1 where it is clear
  const at = (p: Pixels, u: number, v: number): number => {
    const x = Math.min(p.w - 1, Math.max(0, Math.floor(u * (p.w / w)))), y = Math.min(p.h - 1, Math.floor((v + 0.5) * (p.h / h)));
    const i = (y * p.w + x) * 4;
    return p.data[i + 3]! < SOLID ? -1 : p.data[i]! | (p.data[i + 1]! << 8) | (p.data[i + 2]! << 16);
  };

  // half its depth and the middle of it, row by row, from the side picture (a shoe: the wider of its two ends)
  const half = new Float32Array(h).fill(-1), mid = new Float32Array(h);
  for (const side of [right, left]) {
    if (!side) continue;
    for (let y = 0; y < h; y++) {
      const e = extent(side, Math.min(side.h - 1, Math.floor((y + 0.5) * (side.h / h))));
      if (!e) continue;
      const s = w / side.w, from = e[0] * s - cx, to = e[1] * s - cx;
      if ((to - from) / 2 <= half[y]!) continue;
      half[y] = (to - from) / 2;
      mid[y] = ((from + to) / 2) * (sideFlipped || side === left ? 1 : -1);
    }
  }
  // it ends as deep as it is a little before its ends (a shirt tail seen from the side is a sliver),
  // and the rows no side picture reaches take the nearest one's
  let first = half.findIndex((v) => v >= 0), last = half.findLastIndex((v) => v >= 0);
  if (first < 0) { half.fill(depth * w); first = 0; last = h - 1; }
  const end = Math.max(first, last - Math.round(h * 0.03));
  if (left) { const widest = Math.max(...half); first = half.findIndex((v) => v >= widest * 0.45); } // not a boot's pull tab
  for (let y = 0; y < h; y++) {
    const from = y < first ? first : y > end ? end : y;
    half[y] = half[from]!;
    mid[y] = mid[from]!;
  }

  // a cut-out's edge wavers by a pixel from row to row: even it out
  const even = Math.max(1, Math.round(h / 200));
  for (const list of [half, mid]) {
    const was = Float32Array.from(list);
    for (let y = first + even; y <= end - even; y++) {
      let sum = 0;
      for (let d = -even; d <= even; d++) sum += was[y + d]!;
      list[y] = sum / (2 * even + 1);
    }
  }

  // the runs of each row
  type Run = { a: number; b: number; left: number; c: number; r: number; d: number };
  const runs: Run[][] = [], deep = new Float32Array(w * h), meets = (p: Run, q: Run) => p.a < q.b && q.a < p.b;
  for (let y = 0; y < h; y++) {
    const list: Run[] = [];
    let from = -1;
    for (let x = 0; x <= w; x++) {
      const on = x < w && at(front, x + 0.5, y) >= 0;
      if (on && from < 0) from = x;
      else if (!on && from >= 0) { if (x - from > 1) list.push({ a: from, b: x, left: 0, c: 0, r: 0, d: 0 }); from = -1; }
    }
    runs.push(list);
  }
  // how many rows each goes on for, and from that its outline seen from above: a run about to end (the corner
  // of a hem, the slant of a cuff) keeps the outline it came from, so ends stay open instead of closing to a point
  for (let y = h - 1; y >= 0; y--) for (const run of runs[y]!) run.left = 1 + Math.max(0, ...(runs[y + 1] ?? []).filter((q) => meets(run, q)).map((q) => q.left));
  const ending = h * 0.035;
  for (let y = 0; y < h; y++) {
    const widest = Math.max(0, ...runs[y]!.map((q) => q.b - q.a));
    for (const run of runs[y]!) {
      const over = run.left < ending ? runs[y - 1]?.find((q) => meets(run, q)) : undefined, r = (run.b - run.a) / 2;
      if (over && over.r >= r) Object.assign(run, { c: over.c, r: over.r, d: over.d });
      else {
        const wire = hook && (y < h * 0.06 || r < w * 0.015);
        Object.assign(run, { c: (run.a + run.b) / 2, r, d: wire ? Math.min(r, w * 0.007) : Math.min(half[y]! * Math.pow((2 * r) / widest, 0.6), r * 1.6) });
      }
      for (let x = run.a; x < run.b; x++) {
        const t = Math.min(1, Math.abs(x + 0.5 - run.c) / run.r);
        deep[y * w + x] = Math.max(0.2, run.d * Math.pow(1 - Math.pow(t, round), 1 / round));
      }
    }
  }
  // smooth downwards, inside the piece only: where a sleeve leaves the body the depth must not jump
  const reach = Math.round(h / 90), soft = new Float32Array(w * h);
  for (let pass = 0; pass < 2; pass++) {
    for (let x = 0; x < w; x++) {
      for (let y = 0; y < h; y++) {
        if (!(deep[y * w + x]! > 0)) continue;
        let sum = 0, n = 0;
        for (let d = -reach; d <= reach; d++) {
          const yy = y + d;
          if (yy < 0 || yy >= h || !(deep[yy * w + x]! > 0)) continue;
          sum += deep[yy * w + x]!;
          n++;
        }
        soft[y * w + x] = sum / n;
      }
    }
    deep.set(soft);
  }

  const X: number[] = [], Z: number[] = [], RGB: number[] = [], F: number[] = [], L: number[] = [];
  const rows = new Uint32Array(h + 1);
  for (let y = 0; y < h; y++) {
    rows[y] = X.length;
    // a picture is read inside its edges: not from the dark rim of the cut-out
    const inside = (from: number, to: number) => {
      const inset = Math.min((to - from) / 2 - 0.5, w * 0.006);
      return (u: number) => Math.max(from + inset, Math.min(to - inset, u));
    };
    const ends = (p?: Pixels) => {
      const e = p && extent(p, Math.min(p.h - 1, Math.floor((y + 0.5) * (p.h / h))));
      return e ? inside(e[0] * (w / p.w), e[1] * (w / p.w)) : null;
    };
    const onRight = ends(right), onLeft = left ? ends(left) : null;
    for (const { a, b } of runs[y]!) {
      const within = inside(a, b);
      // once round: the front from left to right, then the back from right to left
      const px: number[] = [], pz: number[] = [], m = mid[y]!;
      for (let x = a; x < b; x++) { px.push(x + 0.5 - cx); pz.push(m + deep[y * w + x]!); }
      for (let x = b - 1; x >= a; x--) { px.push(x + 0.5 - cx); pz.push(m - deep[y * w + x]!); }
      const n = px.length;
      for (let i = 0; i < n; i++) {
        const j = (i + 1) % n, dx = px[j]! - px[i]!, dz = pz[j]! - pz[i]!, len = Math.hypot(dx, dz);
        if (len === 0) continue;
        // which way it faces, over a few points so it shades smoothly
        const p = (i - 2 + n) % n, q = (j + 2) % n, tx = px[q]! - px[p]!, tz = pz[q]! - pz[p]!;
        const angle = Math.atan2(-tz, tx), nx = Math.sin(angle), nz = Math.cos(angle);
        const face = Math.round((angle / (2 * Math.PI)) * 256) & 255;
        const steps = Math.max(1, Math.ceil(len / 0.7));
        for (let s = 0; s < steps; s++) {
          const t = s / steps, x = px[i]! + dx * t, z = pz[i]! + dz * t;
          const frontish = nz >= 0;
          let c = frontish || !back ? at(front, within(x + cx), y) : at(back, w - within(x + cx), y);
          if (c < 0) c = at(front, within(x + cx), y);
          let light = LIGHT[frontish ? face : (face + 128) & 255]!;
          const pic = nx < 0 && left ? left : right;
          const v = Math.abs(nx), share = v < 0.5 ? 0 : v > 0.85 ? 1 : (v - 0.5) / 0.35;
          if (pic && share > 0) {
            const read = pic === left ? onLeft : onRight, u = pic === left || sideFlipped ? cx + z : cx - z;
            const g = read ? at(pic, read(u), y) : -1;
            if (g >= 0) {
              const mixed = (sh: number) => Math.round(((c >> sh) & 255) * (1 - share) + ((g >> sh) & 255) * share);
              c = c < 0 ? g : mixed(0) | (mixed(8) << 8) | (mixed(16) << 16);
              light = Math.round(light * (1 - share) + LIGHT[(face + (nx > 0 ? -64 : 64) + 256) & 255]! * share);
            }
          }
          if (c < 0) continue;
          X.push(Math.round(x * 16));
          Z.push(Math.round(z * 16));
          RGB.push(c);
          F.push(face);
          L.push(light);
        }
      }
    }
  }
  rows[h] = X.length;
  return { w, h, rows, x: Int16Array.from(X), z: Int16Array.from(Z), rgb: Uint32Array.from(RGB), facing: Uint8Array.from(F), lit: Uint8Array.from(L) };
}

/** The body turned `deg` to the right (90 shows its left side), into `out` (w × h, 0xAABBGGRR, cleared first). */
export function drawSpin(s: Spin, deg: number, out: Uint32Array) {
  const { w, h, rows, x: X, z: Z, rgb, facing, lit } = s;
  const r = (deg * Math.PI) / 180, cos = Math.cos(r) / 16, sin = Math.sin(r) / 16, cx = w / 2;
  const turn = Math.round((deg / 360) * 256);
  const near = new Float32Array(w);
  out.fill(0);
  for (let y = 0; y < h; y++) {
    near.fill(-1e9);
    const base = y * w;
    for (let i = rows[y]!, end = rows[y + 1]!; i < end; i++) {
      const f = (facing[i]! + turn) & 255;
      if (f > 68 && f < 188) continue; // faces away
      const x = X[i]!, z = Z[i]!, to = Math.floor(x * cos + z * sin + cx), d = z * cos - x * sin;
      if (to < 0 || to >= w || d <= near[to]!) continue;
      near[to] = d;
      const g = Math.min(294, ((LIGHT[f]! << 8) / lit[i]!) | 0), c = rgb[i]!; // the light now, over the light in the picture
      const R = ((c & 255) * g) >> 8, G = (((c >> 8) & 255) * g) >> 8, B = (((c >> 16) & 255) * g) >> 8;
      out[base + to] = (0xff000000 | ((B > 255 ? 255 : B) << 16) | ((G > 255 ? 255 : G) << 8) | (R > 255 ? 255 : R)) >>> 0;
    }
  }
  feather(out, w, h);
}

/** Soften the outline by a pixel: each edge pixel as solid as the 3 x 3 round it. */
function feather(out: Uint32Array, w: number, h: number) {
  const solid = (i: number) => (out[i]! >>> 24 === 255 ? 1 : 0);
  const edges: number[] = [];
  for (let y = 1; y < h - 1; y++) {
    for (let x = 1, i = y * w + 1; x < w - 1; x++, i++) {
      const me = solid(i);
      if (solid(i - 1) === me && solid(i + 1) === me && solid(i - w) === me && solid(i + w) === me) continue;
      const sum = 4 * me + 2 * (solid(i - 1) + solid(i + 1) + solid(i - w) + solid(i + w)) + solid(i - w - 1) + solid(i - w + 1) + solid(i + w - 1) + solid(i + w + 1);
      const from = me ? i : solid(i - 1) ? i - 1 : solid(i + 1) ? i + 1 : solid(i - w) ? i - w : i + w;
      edges.push(i, ((((sum * 255) >> 4) << 24) | (out[from]! & 0xffffff)) >>> 0);
    }
  }
  for (let k = 0; k < edges.length; k += 2) out[edges[k]!] = edges[k + 1]!;
}
