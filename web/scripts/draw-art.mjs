// Draws the closet product artwork (trousers, socks, shoes, watches) as SVG and rasterises to transparent WebP.
// Run from web/:  node scripts/draw-art.mjs [nameFilter]   ("worn" = only the hanger-free pictures; "studio" [folder] = only
// the studio's templates of bottoms)
import sharp from 'sharp';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const OUT = [path.join(ROOT, 'app', 'assets', 'art'), path.join(ROOT, 'web', 'public', 'art')];
const FILTER = process.argv[2] || '';

// ---------------------------------------------------------------- helpers
const hx = (h) => { h = h.replace('#', ''); return [0, 2, 4].map((i) => parseInt(h.substr(i, 2), 16)); };
const mix = (a, b, t) => { const A = hx(a), B = hx(b); return '#' + A.map((v, i) => Math.round(v + (B[i] - v) * t).toString(16).padStart(2, '0')).join(''); };
const lt = (c, t) => mix(c, '#ffffff', t);
const dk = (c, t) => mix(c, '#000000', t);
const r1 = (n) => Math.round(n * 10) / 10;
const rng = (s) => () => ((s = (s * 1664525 + 1013904223) >>> 0) / 4294967296);
const attrs = (o) => Object.entries(o).map(([k, v]) => `${k.replace(/_/g, '-')}="${v}"`).join(' ');
const P = (d, o = {}) => `<path d="${d}" ${attrs(o)}/>`;
const R = (x, y, w, h, rx, o = {}) => `<rect x="${r1(x)}" y="${r1(y)}" width="${r1(w)}" height="${r1(h)}" rx="${rx}" ${attrs(o)}/>`;
const E = (cx, cy, rx, ry, o = {}) => `<ellipse cx="${r1(cx)}" cy="${r1(cy)}" rx="${r1(rx)}" ry="${r1(ry)}" ${attrs(o)}/>`;
const C = (cx, cy, r, o = {}) => E(cx, cy, r, r, o);
const L = (x1, y1, x2, y2, o = {}) => `<line x1="${r1(x1)}" y1="${r1(y1)}" x2="${r1(x2)}" y2="${r1(y2)}" ${attrs(o)}/>`;
const G = (inner, o = {}) => `<g ${attrs(o)}>${inner}</g>`;
const mirrorPts = (a, cx) => a.map(([x, y]) => [2 * cx - x, y]);

// Catmull-Rom spline -> cubic bezier path
function sm(p, closed = false, mv = true) {
  const n = p.length; let d = mv ? `M${r1(p[0][0])} ${r1(p[0][1])}` : '';
  const cnt = closed ? n : n - 1;
  for (let i = 0; i < cnt; i++) {
    const p0 = closed ? p[(i - 1 + n) % n] : p[Math.max(i - 1, 0)], p1 = p[i], p2 = p[(i + 1) % n];
    const p3 = closed ? p[(i + 2) % n] : p[Math.min(i + 2, n - 1)];
    d += ` C${r1(p1[0] + (p2[0] - p0[0]) / 6)} ${r1(p1[1] + (p2[1] - p0[1]) / 6)} ${r1(p2[0] - (p3[0] - p1[0]) / 6)} ${r1(p2[1] - (p3[1] - p1[1]) / 6)} ${r1(p2[0])} ${r1(p2[1])}`;
  }
  return d + (closed ? 'Z' : '');
}
// x on a polyline at a given y (points ordered by y)
function xAt(pts, y) {
  for (let i = 0; i < pts.length - 1; i++) {
    const [x1, y1] = pts[i], [x2, y2] = pts[i + 1];
    if (y >= y1 && y <= y2) return x1 + (x2 - x1) * ((y - y1) / (y2 - y1 || 1));
  }
  return y < pts[0][1] ? pts[0][0] : pts[pts.length - 1][0];
}
const offs = (pts, dx) => pts.map(([x, y]) => [x + dx, y]);

// context holding gradient defs; `flip` mirrors the drawing (gradients keep the light top-left)
class Ctx {
  constructor(W, H, flip = false) { this.W = W; this.H = H; this.flip = flip; this.defs = []; this.n = 0; }
  X(x) { return this.flip ? this.W - x : x; }
  stops(s) { return s.map(([o, c, a]) => `<stop offset="${o}" stop-color="${c}"${a != null ? ` stop-opacity="${a}"` : ''}/>`).join(''); }
  lg(s, x1, y1, x2, y2) {
    const id = 'g' + this.n++;
    if (this.flip) [x1, x2] = [x2, x1]; // mirror direction, keep position (shape coords are design coords)
    this.defs.push(`<linearGradient id="${id}" gradientUnits="userSpaceOnUse" x1="${r1(x1)}" y1="${r1(y1)}" x2="${r1(x2)}" y2="${r1(y2)}">${this.stops(s)}</linearGradient>`);
    return `url(#${id})`;
  }
  rg(s, cx, cy, r, fx = cx, fy = cy) {
    const id = 'g' + this.n++;
    this.defs.push(`<radialGradient id="${id}" gradientUnits="userSpaceOnUse" cx="${r1(cx)}" cy="${r1(cy)}" r="${r1(r)}" fx="${r1(this.flip ? 2 * cx - fx : fx)}" fy="${r1(fy)}">${this.stops(s)}</radialGradient>`);
    return `url(#${id})`;
  }
  clip(d) { const id = 'c' + this.n++; this.defs.push(`<clipPath id="${id}"><path d="${d}"/></clipPath>`); return `url(#${id})`; }
  pat(w, h, inner, extra = '') { const id = 'p' + this.n++; this.defs.push(`<pattern id="${id}" width="${w}" height="${h}" patternUnits="userSpaceOnUse" ${extra}>${inner}</pattern>`); return `url(#${id})`; }
  svg(body) {
    const f = [1, 2, 4, 8, 14].map((b) => `<filter id="b${b}" filterUnits="userSpaceOnUse" x="-50" y="-50" width="${this.W + 100}" height="${this.H + 100}"><feGaussianBlur stdDeviation="${b}"/></filter>`).join('');
    const g = this.flip ? `<g transform="translate(${this.W},0) scale(-1,1)">${body}</g>` : body;
    return `<svg xmlns="http://www.w3.org/2000/svg" width="${this.W}" height="${this.H}" viewBox="0 0 ${this.W} ${this.H}"><defs>${f}${this.defs.join('')}</defs>${g}</svg>`;
  }
}
const fold = (d, w = 3, op = 0.25, b = 2, col = '#000') => P(d, { fill: 'none', stroke: col, stroke_width: w, opacity: op, filter: `url(#b${b})`, stroke_linecap: 'round' });
const stitch = (d, col, w = 1.5, op = 0.9, dash = '5 3.5') =>
  G(P(d, { fill: 'none', stroke: '#000', stroke_width: w, stroke_dasharray: dash, stroke_linecap: 'round', opacity: 0.22 }), { transform: 'translate(0.5,0.9)' }) +
  P(d, { fill: 'none', stroke: col, stroke_width: w, stroke_dasharray: dash, stroke_linecap: 'round', opacity: op });

const results = [];
async function emit(name, svg) {
  if (FILTER && !name.includes(FILTER)) return;
  const buf = await sharp(Buffer.from(svg), { density: 72 }).webp({ quality: 90, alphaQuality: 100, effort: 5 }).toBuffer();
  for (const d of OUT) { fs.mkdirSync(d, { recursive: true }); fs.writeFileSync(path.join(d, name + '.webp'), buf); }
  results.push([name, buf.length]);
}

// ---------------------------------------------------------------- hanger parts (trousers and socks)
function hook(c, tipY = 0) {
  const chrome = c.lg([[0, '#5c626a'], [0.3, '#f6f8fa'], [0.55, '#a3a9b1'], [1, '#575d65']], 288, 0, 350, 0);
  const d = `M322 106 L322 80 C322 64 344 58 344 38 C344 14 330 ${3 + tipY} 314 ${3 + tipY} C300 ${3 + tipY} 291 13 291 25`;
  return P(d, { fill: 'none', stroke: '#000', stroke_width: 6, opacity: 0.15, filter: 'url(#b1)', transform: 'translate(1.5,2)' }) +
    P(d, { fill: 'none', stroke: chrome, stroke_width: 5.2, stroke_linecap: 'round' }) +
    P(d, { fill: 'none', stroke: '#fff', stroke_width: 1.3, stroke_linecap: 'round', opacity: 0.85, transform: 'translate(-1,-1)' });
}
function woodGrad(c, y1, y2) { return c.lg([[0, '#ecc08a'], [0.4, '#cc9659'], [1, '#93622f']], 0, y1, 0, y2); }
function bar(c, x1, x2, y1 = 100, y2 = 135) {
  const body = `M${x1} ${(y1 + y2) / 2} Q${x1} ${y1} ${x1 + 22} ${y1} L${x2 - 22} ${y1} Q${x2} ${y1} ${x2} ${(y1 + y2) / 2} Q${x2} ${y2} ${x2 - 22} ${y2} L${x1 + 22} ${y2} Q${x1} ${y2} ${x1} ${(y1 + y2) / 2}Z`;
  const cl = c.clip(body); const rr = rng(7); let grain = '';
  for (let i = 0; i < 14; i++) { const y = y1 + 3 + rr() * (y2 - y1 - 6); grain += P(`M${x1} ${r1(y)} Q${(x1 + x2) / 2} ${r1(y + (rr() - 0.5) * 5)} ${x2} ${r1(y + (rr() - 0.5) * 4)}`, { fill: 'none', stroke: '#6b4217', stroke_width: 0.7 + rr() * 0.6, opacity: 0.18 + rr() * 0.15 }); }
  const sheen = c.lg([[0, '#fff', 0.0], [0.5, '#fff', 0.0], [1, '#fff', 0]], 0, 0, 1, 0);
  return P(body, { fill: '#000', opacity: 0.18, filter: 'url(#b4)', transform: 'translate(0,5)' }) +
    P(body, { fill: woodGrad(c, y1, y2) }) +
    G(grain + R(x1, y1 + 2, x2 - x1, 5, 2, { fill: '#fff', opacity: 0.35, filter: 'url(#b1)' }) + R(x1, y2 - 7, x2 - x1, 7, 2, { fill: '#3b1f08', opacity: 0.22, filter: 'url(#b2)' }) +
      R(x1, y1, 26, y2 - y1, 0, { fill: c.lg([[0, '#fff', 0.18], [1, '#fff', 0]], x1, 0, x1 + 26, 0) }), { clip_path: cl });
}
function neck(c) { // chrome collar where the hook enters the bar
  const g = c.lg([[0, '#6c727a'], [0.4, '#f4f6f8'], [1, '#6a7078']], 314, 0, 331, 0);
  return R(314, 88, 17, 18, 3, { fill: g }) + R(314, 88, 17, 3, 1.5, { fill: '#fff', opacity: 0.6 });
}
function clipPair(c, xs, y = 150) {
  let s = '';
  for (const x of xs) {
    const g = c.lg([[0, '#6b7178'], [0.35, '#f1f3f5'], [0.65, '#aab0b7'], [1, '#5a6068']], x - 18, 0, x + 18, 0);
    const d = c.lg([[0, '#c9ced4'], [1, '#6a7077']], 0, y, 0, y + 38);
    s += E(x, y + 40, 22, 6, { fill: '#000', opacity: 0.3, filter: 'url(#b4)' });
    s += R(x - 6, 134, 12, 18, 3, { fill: d });
    s += R(x - 18, y, 36, 38, 7, { fill: g });
    s += R(x - 18, y + 25, 36, 2.2, 1, { fill: '#2b3036', opacity: 0.7 });
    s += R(x - 15, y + 3, 5, 18, 2.5, { fill: '#fff', opacity: 0.6 });
    s += R(x - 18, y + 30, 36, 8, 4, { fill: '#000', opacity: 0.1 });
  }
  return s;
}
function sideBlock(c) { // wood block seen end-on
  const g = c.lg([[0, '#f0c791'], [0.5, '#d4a068'], [1, '#a06f3b']], 300, 0, 344, 0);
  return R(301, 98, 42, 38, 12, { fill: '#000', opacity: 0.18, filter: 'url(#b4)', transform: 'translate(0,4)' }) + R(301, 98, 42, 38, 12, { fill: g }) +
    E(322, 117, 14, 15, { fill: 'none', stroke: '#8a5a2a', stroke_width: 0.8, opacity: 0.45 }) + E(322, 117, 8, 9, { fill: 'none', stroke: '#8a5a2a', stroke_width: 0.8, opacity: 0.4 }) +
    R(306, 101, 14, 5, 2.5, { fill: '#fff', opacity: 0.4, filter: 'url(#b1)' });
}

// ---------------------------------------------------------------- trousers
const twill = (c, col) => c.pat(3, 3, `<path d="M-1 4 L4 -1" stroke="${col}" stroke-width="0.7" opacity="0.5"/>`);
const flatGrain = (c, col) => c.pat(2, 2, `<path d="M0 1 H2" stroke="${col}" stroke-width="0.5" opacity="0.5"/>`);
function rivet(c, x, y, kind, r = 4.8) {
  const g = kind === 'copper' ? c.rg([[0, '#fbd2a0'], [0.5, '#c8793a'], [1, '#6e3a14']], x - 1.5, y - 1.5, r + 1)
    : c.rg([[0, '#ffffff'], [0.5, '#a9aeb5'], [1, '#4a4f55']], x - 1.5, y - 1.5, r + 1);
  return C(x + 0.8, y + 1.6, r + 0.6, { fill: '#000', opacity: 0.35, filter: 'url(#b1)' }) + C(x, y, r, { fill: g }) + C(x, y, r * 0.55, { fill: 'none', stroke: '#fff', stroke_width: 0.6, opacity: 0.35 });
}
function button(c, x, y, kind, base) {
  const r = 9;
  const g = kind === 'copper' ? c.rg([[0, '#fbd2a0'], [0.5, '#c8793a'], [1, '#6e3a14']], x - 3, y - 3, r + 2)
    : kind === 'steel' ? c.rg([[0, '#ffffff'], [0.5, '#a9aeb5'], [1, '#4a4f55']], x - 3, y - 3, r + 2)
      : c.rg([[0, lt(base, 0.3)], [0.6, dk(base, 0.25)], [1, dk(base, 0.5)]], x - 3, y - 3, r + 2);
  return C(x + 1, y + 2, r + 1, { fill: '#000', opacity: 0.3, filter: 'url(#b2)' }) + C(x, y, r, { fill: g }) + C(x, y, r * 0.62, { fill: 'none', stroke: '#000', stroke_width: 0.8, opacity: 0.3 }) + C(x - 2, y - 2.5, 2, { fill: '#fff', opacity: 0.45, filter: 'url(#b1)' });
}

const TR = {
  'jeans-indigo': { color: '#1f3354', thread: '#d9992e', rivet: 'copper', kind: 'jeans', fit: 'slim', whisk: true, patch: '#8b6a45', fly: 1,
    cut: { waist: 118, hip: 128, thigh: 130, knee: 106, hem: 98, gap: 14, crotch: 400, hemY: 940 } },
  'jeans-light': { color: '#8aa6c8', thread: '#e2b24e', rivet: 'copper', kind: 'jeans', fit: 'straight', fade: true, whisk: true, patch: '#a47d50', fly: 1,
    cut: { waist: 120, hip: 132, thigh: 138, knee: 124, hem: 118, gap: 20, crotch: 400, hemY: 940 } },
  'jeans-black': { color: '#2a2a2e', thread: '#8e9097', rivet: 'steel', kind: 'jeans', fit: 'relaxed', whisk: true, patch: '#4a4a50', fly: 1, wash: true,
    cut: { waist: 122, hip: 138, thigh: 152, knee: 144, hem: 140, gap: 26, crotch: 405, hemY: 940 } },
  'chinos-khaki': { color: '#c4ad86', thread: '#a98f66', rivet: null, kind: 'chino', fit: 'regular', fly: 1,
    cut: { waist: 118, hip: 130, thigh: 134, knee: 114, hem: 102, gap: 16, crotch: 400, hemY: 940 } },
  'shorts-olive': { color: '#6b6b3a', thread: '#8a8a52', rivet: null, kind: 'shorts', fit: 'cargo', fly: 1,
    cut: { waist: 120, hip: 136, thigh: 146, knee: 150, hem: 152, gap: 24, crotch: 395, hemY: 566 } },
};
/** The studio's templates of bottoms (components/closet/studio.ts): the same drawings in plain grey, with no hanger and no
 *  metal, and the shapes the five above don't have. `pocketY`: cargo pockets there (0: none); `soft`: a drawstring waist. */
const LEGS = {
  'jeans-slim': { kind: 'jeans', fit: 'slim', whisk: true, cut: TR['jeans-indigo'].cut },
  'jeans': { kind: 'jeans', fit: 'straight', whisk: true, cut: { ...TR['jeans-light'].cut, knee: 120, hem: 110, gap: 18 } },
  'jeans-wide': { kind: 'jeans', fit: 'relaxed', whisk: true, cut: TR['jeans-black'].cut },
  'chinos': { kind: 'chino', fit: 'regular', cut: TR['chinos-khaki'].cut },
  'chinos-wide': { kind: 'chino', fit: 'relaxed', cut: TR['jeans-black'].cut },
  'cargo': { kind: 'shorts', fit: 'straight', pocketY: 512, cut: { waist: 120, hip: 134, thigh: 142, knee: 128, hem: 116, gap: 20, crotch: 400, hemY: 940 } },
  'cargo-wide': { kind: 'shorts', fit: 'relaxed', pocketY: 512, cut: { waist: 122, hip: 140, thigh: 154, knee: 150, hem: 146, gap: 26, crotch: 405, hemY: 940 } },
  'joggers': { kind: 'shorts', fit: 'regular', pocketY: 0, soft: true, cuff: true, cut: { waist: 116, hip: 134, thigh: 140, knee: 116, hem: 82, gap: 24, crotch: 408, hemY: 930 } },
  'pyjama': { kind: 'shorts', fit: 'relaxed', pocketY: 0, soft: true, cut: { waist: 116, hip: 136, thigh: 146, knee: 136, hem: 130, gap: 24, crotch: 408, hemY: 940 } },
  'shorts': { kind: 'shorts', fit: 'regular', pocketY: 0, cut: { waist: 120, hip: 134, thigh: 142, knee: 144, hem: 146, gap: 24, crotch: 395, hemY: 566 } },
  'shorts-cargo': { kind: 'shorts', fit: 'cargo', cut: TR['shorts-olive'].cut },
};

function trouser(name, s, view) {
  const W = 645, H = 1000, cx = 322, c = new Ctx(W, H);
  const { waist, hip, thigh, knee, hem, gap, crotch, hemY } = s.cut;
  const y0 = 168, yHip = 252, yK = Math.round(crotch + (hemY - crotch) * 0.5 + 10), span = hemY - crotch;
  const jean = s.kind === 'jeans', chino = s.kind === 'chino', short = s.kind === 'shorts';
  const col = s.color, th = s.thread;
  const back = view === 'back';

  if (view === 'side') return trouserSide(name, s);

  const oL = [[cx - waist, y0], [cx - hip, yHip], [cx - thigh, crotch], [cx - knee, yK], [cx - hem, hemY]];
  const iL = [[cx, crotch], [cx - gap * 0.4, crotch + span * 0.2], [cx - gap * 0.85, crotch + span * 0.55], [cx - gap, hemY]];
  const oR = mirrorPts(oL, cx), iR = mirrorPts(iL, cx);
  const body = sm(oL) + ` L${cx - gap} ${hemY}` + sm(iL.slice().reverse(), false, false) + sm(iR, false, false) + ` L${cx + hem} ${hemY}` + sm(oR.slice().reverse(), false, false) + 'Z';
  const cl = c.clip(body);
  const lx = (y) => xAt(oL, y), rx = (y) => 2 * cx - xAt(oL, y);       // outer edges
  const ilx = (y) => xAt([[cx, crotch], ...iL.slice(1)], y);            // left inner edge
  const irx = (y) => 2 * cx - ilx(y);
  const legC = (side, y) => side < 0 ? (lx(y) + ilx(y)) / 2 : (rx(y) + irx(y)) / 2;

  const worn = view === 'worn' || s.bare; // no hanger: the piece as it is worn (Today and Stylist), or a template
  let o = worn ? '' : hook(c) + neck(c) + bar(c, 150, 495);
  o += P(body, { fill: c.lg([[0, lt(col, 0.07)], [1, dk(col, 0.1)]], cx - 150, 168, cx + 150, 940) });

  // lighting overlay
  let in_ = '';
  const baseAlpha = jean ? 0.55 : 0.4;
  in_ += R(cx - 190, 150, 380, 800, 0, { fill: c.lg([[0, '#000', 0.34], [0.1, '#000', 0.1], [0.2, '#fff', 0.13], [0.3, '#fff', 0.04], [0.42, '#000', 0.16], [0.485, '#000', 0.38], [0.515, '#000', 0.38], [0.58, '#000', 0.1], [0.72, '#fff', 0.03], [0.88, '#000', 0.1], [1, '#000', 0.32]], cx - 190, 0, cx + 190, 0) });
  in_ += R(cx - 190, 150, 380, 800, 0, { fill: c.lg([[0, '#fff', 0.1], [0.12, '#000', 0], [0.7, '#000', 0.04], [1, '#000', 0.16]], 0, 168, 0, hemY) });
  if (jean) in_ += R(cx - 190, 150, 380, 800, 0, { fill: twill(c, '#000'), opacity: 0.1 }) + R(cx - 190, 150, 380, 800, 0, { fill: twill(c, '#fff'), opacity: 0.05, transform: 'translate(1,1)' });
  else if (chino) in_ += R(cx - 190, 150, 380, 800, 0, { fill: flatGrain(c, '#000'), opacity: 0.1 });
  else in_ += R(cx - 190, 150, 380, 800, 0, { fill: twill(c, '#000'), opacity: 0.1 });

  // washes
  if (s.fade) {
    for (const sd of [-1, 1]) {
      in_ += E(cx + sd * 74, 470, 42, 110, { fill: '#fff', opacity: 0.2, filter: 'url(#b14)' });
      in_ += E(cx + sd * 66, 650, 38, 46, { fill: '#fff', opacity: 0.2, filter: 'url(#b14)' });
      in_ += E(cx + sd * 70, 330, 36, 40, { fill: '#fff', opacity: 0.18, filter: 'url(#b14)' });
      in_ += E(cx + sd * 60, 880, 54, 40, { fill: '#2b4568', opacity: 0.2, filter: 'url(#b14)' });
    }
  }
  if (s.wash) {
    for (const sd of [-1, 1]) { in_ += E(cx + sd * 74, 470, 40, 100, { fill: '#8d8f96', opacity: 0.14, filter: 'url(#b14)' }); in_ += E(cx + sd * 66, 650, 36, 46, { fill: '#8d8f96', opacity: 0.12, filter: 'url(#b14)' }); in_ += E(cx + sd * 68, 330, 34, 36, { fill: '#8d8f96', opacity: 0.12, filter: 'url(#b14)' }); }
  }
  if (jean && !s.fade && !s.wash) for (const sd of [-1, 1]) { in_ += E(cx + sd * 70, 480, 36, 110, { fill: '#5d7fb0', opacity: 0.12, filter: 'url(#b14)' }); }

  // crotch / thigh creases and relief
  for (const sd of [-1, 1]) {
    const f = (dx, dy) => cx + sd * dx + ',' + dy;
    in_ += fold(`M${cx + sd * 6} ${crotch + 6} Q${cx + sd * 50} ${crotch - 20} ${cx + sd * 108} ${crotch - 66}`, 6, 0.22, 4);
    in_ += fold(`M${cx + sd * 10} ${crotch + 22} Q${cx + sd * 56} ${crotch + 2} ${cx + sd * 116} ${crotch - 28}`, 5, 0.18, 4);
    in_ += fold(`M${cx + sd * 12} ${crotch + 44} Q${cx + sd * 60} ${crotch + 30} ${cx + sd * 120} ${crotch + 12}`, 4, 0.14, 4);
    in_ += fold(`M${cx + sd * 8} ${crotch + 6} Q${cx + sd * 52} ${crotch - 16} ${cx + sd * 110} ${crotch - 62}`, 2, 0.12, 2, '#fff');
    // knee
    const ky = yK - 10, kc = legC(sd, ky), kw = (Math.abs(lx(ky) - ilx(ky)) / 2) - 8;
    in_ += fold(`M${kc - kw} ${ky} Q${kc} ${ky + 10} ${kc + kw} ${ky - 2}`, 5, 0.2, 4);
    in_ += fold(`M${kc - kw + 6} ${ky + 26} Q${kc} ${ky + 32} ${kc + kw - 6} ${ky + 22}`, 4, 0.16, 4);
    in_ += fold(`M${kc - kw + 4} ${ky - 2} Q${kc} ${ky + 8} ${kc + kw - 4} ${ky - 4}`, 2, 0.12, 2, '#fff');
    // hem stacking
    const hc = legC(sd, hemY - 40), hw = Math.abs(lx(hemY - 40) - ilx(hemY - 40)) / 2 - 8;
    for (let i = 0; i < 3; i++) in_ += fold(`M${hc - hw + i * 6} ${hemY - 52 - i * 26} Q${hc + (sd) * 6} ${hemY - 44 - i * 26 + 8} ${hc + hw - i * 4} ${hemY - 54 - i * 26}`, 4 - i * 0.6, 0.16 - i * 0.03, 4);
    // long vertical drape folds
    const dc = legC(sd, 600);
    in_ += fold(`M${dc - sd * 12} ${crotch + 80} Q${dc - sd * 4} ${(crotch + hemY) / 2} ${dc - sd * 8} ${hemY - 40}`, 12, 0.07, 8);
    in_ += fold(`M${dc + sd * 14} ${crotch + 100} Q${dc + sd * 8} ${(crotch + hemY) / 2} ${dc + sd * 10} ${hemY - 40}`, 10, 0.06, 8, '#fff');
  }
  // inner leg shadow between legs
  in_ += P(sm([[cx, crotch], ...iL.slice(1)]) + sm(iR, false, false), { fill: 'none', stroke: '#000', stroke_width: 10, opacity: 0.3, filter: 'url(#b4)' });

  // waistband
  const wbY = y0 + 38;
  const wbG = c.lg([[0, lt(col, 0.05)], [0.5, col], [1, dk(col, 0.12)]], cx - waist, 0, cx + waist, 0);
  in_ += R(cx - waist - 6, y0, waist * 2 + 12, 38, 0, { fill: wbG, opacity: 0.0 });
  in_ += R(cx - waist - 6, y0, waist * 2 + 12, 38, 0, { fill: dk(col, 0.04), opacity: 0.5 });
  in_ += R(cx - waist - 6, y0, waist * 2 + 12, 3, 0, { fill: '#fff', opacity: 0.25 });
  in_ += R(cx - waist - 6, wbY, waist * 2 + 12, 5, 0, { fill: '#000', opacity: 0.22, filter: 'url(#b2)' });
  in_ += L(cx - waist - 6, wbY, cx + waist + 6, wbY, { stroke: dk(col, 0.35), stroke_width: 1.4, opacity: 0.7 });
  in_ += stitch(`M${cx - waist} ${wbY - 5} L${cx + waist} ${wbY - 5}`, th, 1.3, 0.85);
  in_ += stitch(`M${cx - waist} ${y0 + 6} L${cx + waist} ${y0 + 6}`, th, 1.3, 0.7);
  // belt loops
  const loopX = s.soft ? [] : back ? [-100, -52, 0, 52, 100] : [-100, -58, 58, 100];
  if (s.soft) in_ += gathers(waist, cx, y0, back ? 0 : 1);
  for (const dx of loopX) {
    const lxp = cx + dx - 6;
    in_ += R(lxp + 1, y0 - 2, 12, 46, 2, { fill: '#000', opacity: 0.25, filter: 'url(#b2)' });
    in_ += R(lxp, y0 - 3, 12, 46, 2, { fill: c.lg([[0, lt(col, 0.06)], [0.5, col], [1, dk(col, 0.2)]], lxp, 0, lxp + 12, 0), stroke: dk(col, 0.35), stroke_width: 0.8 });
    in_ += L(lxp + 3.5, y0, lxp + 3.5, y0 + 40, { stroke: th, stroke_width: 1, stroke_dasharray: '3 2.5', opacity: 0.7 });
    in_ += L(lxp + 8.5, y0, lxp + 8.5, y0 + 40, { stroke: th, stroke_width: 1, stroke_dasharray: '3 2.5', opacity: 0.7 });
  }

  const sideSeam = (sd) => { const pts = offs(oL.slice(1), 9).map(([x, y]) => [sd < 0 ? x : 2 * cx - x, y]); return sm(pts); };
  const inSeam = (sd) => { const pts = [[cx - 7, crotch + 10], ...iL.slice(1).map(([x, y]) => [x + 7 - gap * 0.1, y])]; return sm(pts.map(([x, y]) => [sd < 0 ? x : 2 * cx - x, y])); };
  if (!short) {
    in_ += stitch(sideSeam(-1), th, 1.3, 0.75) + stitch(sideSeam(1), th, 1.3, 0.75);
    in_ += stitch(inSeam(-1), th, 1.2, 0.55) + stitch(inSeam(1), th, 1.2, 0.55);
  }
  // hem
  const hy = short ? hemY - 24 : hemY - 24;
  for (const sd of [-1, 1]) {
    const a = sd < 0 ? lx(hy) : irx(hy), b = sd < 0 ? ilx(hy) : rx(hy);
    in_ += L(a, hy, b, hy, { stroke: dk(col, 0.3), stroke_width: 1.2, opacity: 0.6 });
    in_ += L(a, hy + 1.6, b, hy + 1.6, { stroke: '#fff', stroke_width: 1, opacity: 0.1 });
    in_ += stitch(`M${a} ${hy + 6} L${b} ${hy + 6}`, th, 1.3, 0.85);
    in_ += R(Math.min(a, b), hemY - 10, Math.abs(b - a), 10, 0, { fill: '#000', opacity: 0.1, filter: 'url(#b4)' });
    if (s.cuff) in_ += R(Math.min(a, b) - 14, hemY - 52, Math.abs(b - a) + 28, 52, 0, { fill: ribPat(c) }) + L(Math.min(a, b) - 14, hemY - 52, Math.max(a, b) + 14, hemY - 52, { stroke: '#000', stroke_width: 3, opacity: 0.35, filter: 'url(#b1)' });
  }

  // ---- front / back specific
  if (!back) {
    const flyY = chino ? 296 : short ? 292 : 300;
    // fly
    if (!s.soft) in_ += fold(`M${cx - 3} ${wbY} L${cx - 3} ${flyY + 6}`, 3, 0.2, 2);
    if (!s.soft) in_ += stitch(`M${cx + 7} ${wbY + 2} L${cx + 7} ${flyY - 18} Q${cx + 7} ${flyY + 4} ${cx - 10} ${flyY + 6}`, th, 1.4, 0.9);
    in_ += L(cx - 3, wbY + 2, cx - 3, flyY, { stroke: dk(col, 0.4), stroke_width: 1, opacity: 0.6 });
    in_ += L(cx - 2, wbY + 2, cx - 2, flyY - 6, { stroke: '#fff', stroke_width: 0.8, opacity: 0.12 });
    // pockets
    for (const sd of [-1, 1]) {
      const px = (dx) => cx + sd * dx;
      if (jean) {
        const d = `M${px(66)} ${wbY} C${px(68)} ${wbY + 36} ${px(96)} ${wbY + 58} ${px(hip - 8)} ${wbY + 74}`;
        in_ += P(d, { fill: 'none', stroke: '#000', stroke_width: 5, opacity: 0.32, filter: 'url(#b2)', transform: 'translate(0,2)' });
        in_ += P(d, { fill: 'none', stroke: dk(col, 0.4), stroke_width: 1.4, opacity: 0.8 });
        in_ += stitch(`M${px(72)} ${wbY + 2} C${px(74)} ${wbY + 34} ${px(100)} ${wbY + 54} ${px(hip - 14)} ${wbY + 68}`, th, 1.3, 0.9);
        in_ += rivet(c, px(66), wbY + 7, s.rivet, 4.3) + rivet(c, px(hip - 10), wbY + 75, s.rivet, 4.3);
      } else if (chino) {
        const d = `M${px(80)} ${wbY} L${px(hip - 6)} ${wbY + 78}`;
        in_ += P(d, { fill: 'none', stroke: '#000', stroke_width: 5, opacity: 0.3, filter: 'url(#b2)', transform: 'translate(0,2)' });
        in_ += P(d, { fill: 'none', stroke: dk(col, 0.38), stroke_width: 1.6, opacity: 0.85 });
        in_ += P(d, { fill: 'none', stroke: '#fff', stroke_width: 1, opacity: 0.2, transform: `translate(${-sd * 2},1)` });
        in_ += stitch(`M${px(84)} ${wbY + 3} L${px(hip - 10)} ${wbY + 76}`, th, 1.1, 0.5, '4 3');
      } else { // shorts: slanted pocket
        const d = `M${px(78)} ${wbY} L${px(hip - 6)} ${wbY + 72}`;
        in_ += P(d, { fill: 'none', stroke: '#000', stroke_width: 5, opacity: 0.3, filter: 'url(#b2)', transform: 'translate(0,2)' });
        in_ += P(d, { fill: 'none', stroke: dk(col, 0.4), stroke_width: 1.6, opacity: 0.85 });
        in_ += stitch(`M${px(82)} ${wbY + 3} L${px(hip - 10)} ${wbY + 70}`, th, 1.2, 0.8, '4 3');
      }
    }
    if (jean) { // small coin pocket
      const x1 = cx + 38, x2 = cx + 84, y1 = wbY + 10, y2 = wbY + 42;
      in_ += P(`M${x1} ${y1} L${x2} ${y1} L${x2} ${y2 - 10} Q${x2} ${y2} ${x2 - 10} ${y2} L${x1 + 10} ${y2} Q${x1} ${y2} ${x1} ${y2 - 10}Z`, { fill: 'none', stroke: dk(col, 0.4), stroke_width: 1, opacity: 0.7 });
      in_ += stitch(`M${x1 + 4} ${y1 + 2} L${x2 - 4} ${y1 + 2} L${x2 - 4} ${y2 - 12} Q${x2 - 4} ${y2 - 4} ${x2 - 12} ${y2 - 4} L${x1 + 12} ${y2 - 4} Q${x1 + 4} ${y2 - 4} ${x1 + 4} ${y2 - 12}Z`, th, 1.1, 0.8, '4 3');
    }
    if (short && s.pocketY !== 0) { // cargo pockets
      for (const sd of [-1, 1]) {
        const yA = s.pocketY ?? 392, yB = yA + 108, edge = (y) => sd < 0 ? lx(y) : rx(y);
        const x1 = edge(yA) + sd * -6, x2 = x1 + sd * -66; // inward
        const xa = Math.min(x1, x2), wd = Math.abs(x1 - x2);
        in_ += R(xa + 2, yA + 8, wd, yB - yA, 3, { fill: '#000', opacity: 0.3, filter: 'url(#b4)' });
        in_ += R(xa, yA, wd, yB - yA, 3, { fill: c.lg([[0, lt(col, 0.1)], [1, dk(col, 0.12)]], xa, yA, xa + wd, yB), stroke: dk(col, 0.4), stroke_width: 1 });
        in_ += stitch(`M${xa + 5} ${yA + 4} L${xa + 5} ${yB - 5} L${xa + wd - 5} ${yB - 5} L${xa + wd - 5} ${yA + 4}`, th, 1.2, 0.8);
        in_ += R(xa - 1, yA - 3, wd + 2, 46, 4, { fill: '#000', opacity: 0.35, filter: 'url(#b2)', transform: 'translate(0,5)' });
        in_ += P(`M${xa} ${yA - 2} L${xa + wd} ${yA - 2} L${xa + wd} ${yA + 34} L${xa + wd / 2} ${yA + 46} L${xa} ${yA + 34}Z`, { fill: c.lg([[0, lt(col, 0.14)], [1, dk(col, 0.08)]], xa, yA, xa + wd, yA + 46), stroke: dk(col, 0.4), stroke_width: 1 });
        in_ += stitch(`M${xa + 5} ${yA + 2} L${xa + wd - 5} ${yA + 2} L${xa + wd - 5} ${yA + 30} L${xa + wd / 2} ${yA + 40} L${xa + 5} ${yA + 30}Z`, th, 1.1, 0.75, '4 3');
        in_ += button(c, xa + wd / 2, yA + 28, 'self', col);
        in_ += fold(`M${xa + 4} ${yB - 40} Q${xa + wd / 2} ${yB - 32} ${xa + wd - 4} ${yB - 42}`, 4, 0.12, 2);
      }
    }
    if (chino) { // pressed creases
      for (const sd of [-1, 1]) {
        const pts = []; for (let y = 330; y <= hemY - 30; y += 60) pts.push([legC(sd, y), y]);
        in_ += P(sm(pts), { fill: 'none', stroke: '#fff', stroke_width: 1.6, opacity: 0.28 }) + P(sm(offs(pts, 2.4)), { fill: 'none', stroke: '#000', stroke_width: 2.2, opacity: 0.12, filter: 'url(#b1)' });
      }
    }
    if (jean && s.whisk) {
      for (const sd of [-1, 1]) for (let i = 0; i < 7; i++) {
        const y = flyY + 14 + i * 6, x1 = cx + sd * (118 - i * 3);
        in_ += P(`M${x1} ${y} Q${cx + sd * (64 - i * 4)} ${y + 18 + i * 3} ${cx + sd * 10} ${y + 40 + i * 5}`, { fill: 'none', stroke: s.wash ? '#a9acb4' : '#9db8dd', stroke_width: 1.4, opacity: 0.2, filter: 'url(#b1)', stroke_linecap: 'round' });
      }
    }
    if (!s.soft && (s.rivet || !jean)) { in_ += button(c, cx + 7, y0 + 21, jean ? s.rivet : chino ? 'self' : 'self', col); }
  } else {
    // ---- back
    const yokeY = s.soft ? 206 : 262;
    const yoke = `M${cx - hip + 2} ${wbY + 4} Q${cx - 60} ${yokeY - 6} ${cx} ${yokeY + 14} Q${cx + 60} ${yokeY - 6} ${cx + hip - 2} ${wbY + 4}`;
    if (!chino && !short) {
      in_ += P(yoke, { fill: 'none', stroke: '#000', stroke_width: 6, opacity: 0.28, filter: 'url(#b2)', transform: 'translate(0,2.5)' });
      in_ += P(yoke, { fill: 'none', stroke: dk(col, 0.35), stroke_width: 1.2, opacity: 0.8 });
      in_ += stitch(offsY(yoke, -4), th, 1.2, 0.85) + stitch(offsY(yoke, 4), th, 1.2, 0.85);
    }
    // centre back seam
    in_ += fold(`M${cx} ${yokeY + 12} L${cx} ${crotch + 4}`, 4, 0.22, 2);
    in_ += stitch(`M${cx - 4} ${yokeY + 16} L${cx - 4} ${crotch - 6}`, th, 1.1, 0.55) + stitch(`M${cx + 4} ${yokeY + 16} L${cx + 4} ${crotch - 6}`, th, 1.1, 0.55);
    for (const sd of [-1, 1]) {
      const px = (dx) => cx + sd * dx, ptop = yokeY + 14, pb = ptop + 88;
      if (jean) {
        const d = `M${px(20)} ${ptop} L${px(94)} ${ptop - 2} L${px(94)} ${pb - 28} L${px(57)} ${pb} L${px(20)} ${pb - 28}Z`;
        in_ += P(d, { fill: '#000', opacity: 0.3, filter: 'url(#b4)', transform: 'translate(2,5)' });
        in_ += P(d, { fill: c.lg([[0, lt(col, 0.05)], [1, dk(col, 0.1)]], cx, ptop, cx + 100, pb), stroke: dk(col, 0.4), stroke_width: 1 });
        in_ += P(`M${px(20)} ${ptop + 8} L${px(94)} ${ptop + 6}`, { fill: 'none', stroke: dk(col, 0.4), stroke_width: 1, opacity: 0.8 });
        in_ += stitch(`M${px(23)} ${ptop + 13} L${px(91)} ${ptop + 11}`, th, 1.2, 0.9);
        in_ += stitch(`M${px(25)} ${ptop + 4} L${px(25)} ${pb - 31} L${px(57)} ${pb - 7} L${px(89)} ${pb - 31} L${px(89)} ${ptop + 3}`, th, 1.25, 0.9);
        in_ += stitch(`M${px(33)} ${ptop + 28} Q${px(57)} ${ptop + 46} ${px(81)} ${ptop + 28}`, th, 1.2, 0.8);
        in_ += rivet(c, px(21), ptop + 3, s.rivet, 3.8) + rivet(c, px(93), ptop + 1, s.rivet, 3.8);
      } else if (!s.soft) { // welt pocket with button
        const wy = yokeY + 36;
        in_ += R(px(66) - 30, wy + 1, 60, 8, 2, { fill: '#000', opacity: 0.5, filter: 'url(#b1)' });
        in_ += R(px(66) - 30, wy, 60, 9, 2, { fill: c.lg([[0, dk(col, 0.35)], [1, dk(col, 0.2)]], 0, wy, 0, wy + 9) });
        in_ += R(px(66) - 31, wy - 4, 62, 3.5, 1.5, { fill: c.lg([[0, lt(col, 0.14)], [1, col]], 0, wy - 4, 0, wy), stroke: dk(col, 0.35), stroke_width: 0.6 });
        in_ += R(px(66) - 31, wy + 9, 62, 3.5, 1.5, { fill: c.lg([[0, col], [1, dk(col, 0.12)]], 0, wy + 9, 0, wy + 13), stroke: dk(col, 0.35), stroke_width: 0.6 });
        in_ += stitch(`M${px(66) - 28} ${wy - 6} H${px(66) + 28}`, th, 1, 0.55, '3 2.5');
        in_ += button(c, px(66), wy + 30, 'self', col);
      }
    }
    if (jean && s.patch) { // blank patch
      const px = cx + 28, py = y0 + 8, pw = 66, ph = 26;
      const pg = c.lg([[0, lt(s.patch, 0.14)], [1, dk(s.patch, 0.2)]], px, py, px + pw, py + ph);
      in_ += R(px + 1, py + 2, pw, ph, 3, { fill: '#000', opacity: 0.35, filter: 'url(#b2)' });
      in_ += R(px, py, pw, ph, 3, { fill: pg, stroke: dk(s.patch, 0.4), stroke_width: 0.8 });
      in_ += R(px + 2, py + 2, pw - 4, 3, 1.5, { fill: '#fff', opacity: 0.18 });
      in_ += stitch(`M${px + 5} ${py + 5} H${px + pw - 5} V${py + ph - 5} H${px + 5}Z`, lt(s.patch, 0.45), 1, 0.8, '3.5 2.5');
    }
    if (jean && s.whisk) for (const sd of [-1, 1]) for (let i = 0; i < 4; i++) {
      in_ += P(`M${cx + sd * (120 - i * 2)} ${360 + i * 10} Q${cx + sd * 80} ${340 + i * 14} ${cx + sd * 40} ${352 + i * 12}`, { fill: 'none', stroke: s.wash ? '#a9acb4' : '#9db8dd', stroke_width: 1.2, opacity: 0.15, filter: 'url(#b1)' });
    }
  }
  // inner rim shading
  in_ += P(body, { fill: 'none', stroke: '#000', stroke_width: 8, opacity: 0.2, filter: 'url(#b4)' });
  o += G(in_, { clip_path: cl });
  o += P(body, { fill: 'none', stroke: dk(col, 0.45), stroke_width: 0.8, opacity: 0.5 });
  if (!worn) o += clipPair(c, [215, 429], 150);
  return c.svg(o);
}
function offsY(d, dy) { return `<g></g>` && d.replace(/(-?\d+\.?\d*) (-?\d+\.?\d*)/g, (m, a, b) => `${a} ${r1(parseFloat(b) + dy)}`); }

/** A drawstring waist: the cloth gathered under the elastic, and on the front its two cords. */
function gathers(waist, cx, y0, cords) {
  let o = '';
  for (let i = 0; i < 26; i++) { const x = cx - waist + 6 + i * ((waist * 2 - 12) / 25); o += fold(`M${r1(x)} ${y0 + 4} L${r1(x + ((i % 3) - 1) * 1.5)} ${y0 + 46 + (i % 4) * 9}`, 2.4, 0.22, 1) + fold(`M${r1(x + 3)} ${y0 + 5} L${r1(x + 3)} ${y0 + 34}`, 1.4, 0.16, 1, '#fff'); }
  for (const sd of cords ? [-1, 1] : []) {
    const d = `M${cx + sd * 12} ${y0 + 20} Q${cx + sd * 20} ${y0 + 70} ${cx + sd * 13} ${y0 + 126 + sd * 6}`;
    o += P(d, { fill: 'none', stroke: '#000', stroke_width: 7, opacity: 0.3, filter: 'url(#b2)', transform: 'translate(2,3)' }) + P(d, { fill: 'none', stroke: '#d4d4d4', stroke_width: 5, stroke_linecap: 'round' });
  }
  return o;
}

function trouserSide(name, s) {
  const W = 645, H = 1000, cx = 322, c = new Ctx(W, H);
  const { hemY, crotch } = s.cut, col = s.color, th = s.thread, y0 = 168;
  const k = s.fit === 'relaxed' ? 1.12 : s.fit === 'cargo' ? 1.1 : s.fit === 'straight' ? 1.04 : 1;
  const hd = Math.round((s.cut.hem - s.cut.gap) * 0.36);
  const fr = [[cx + 46 * k, y0], [cx + 52 * k, 252], [cx + 48 * k, crotch], [cx + (hd + 8), (crotch + hemY) / 2], [cx + hd, hemY]];
  const bk = [[cx - 50 * k, y0], [cx - 72 * k, 262], [cx - 62 * k, crotch - 20], [cx - hd - 8, (crotch + hemY) / 2], [cx - hd, hemY]];
  const body = sm(fr) + ` L${cx - hd} ${hemY}` + sm(bk.slice().reverse(), false, false) + 'Z';
  const farBody = sm(offs(fr, 10)) + ` L${cx - hd + 10} ${hemY - 6}` + sm(offs(bk, 10).slice().reverse(), false, false) + 'Z';
  const cl = c.clip(body);
  let o = s.bare ? '' : hook(c) + sideBlock(c) + R(316, 134, 12, 20, 3, { fill: c.lg([[0, '#6b7178'], [0.4, '#f1f3f5'], [1, '#5a6068']], 316, 0, 328, 0) });
  o += P(farBody, { fill: dk(col, 0.35) });
  o += P(body, { fill: c.lg([[0, dk(col, 0.05)], [0.5, lt(col, 0.05)], [1, dk(col, 0.1)]], cx - 70, 0, cx + 55, 0) });
  let in_ = R(cx - 90, 150, 180, 800, 0, { fill: c.lg([[0, '#000', 0.34], [0.12, '#000', 0.12], [0.4, '#fff', 0.1], [0.65, '#000', 0.04], [0.9, '#000', 0.16], [1, '#000', 0.34]], cx - 80, 0, cx + 60, 0) });
  in_ += R(cx - 90, 150, 180, 800, 0, { fill: c.lg([[0, '#fff', 0.1], [0.15, '#000', 0], [1, '#000', 0.14]], 0, y0, 0, hemY) });
  in_ += R(cx - 90, 150, 180, 800, 0, { fill: s.kind === 'chino' ? flatGrain(c, '#000') : twill(c, '#000'), opacity: 0.1 });
  // side seam
  const seam = [[cx + 12, 206], [cx + 16, 340], [cx + 12, 560], [cx + 10, 760], [cx + 9, hemY]];
  in_ += fold(sm(seam), 5, 0.22, 2);
  in_ += stitch(sm(offs(seam, -4)), th, 1.1, 0.8) + stitch(sm(offs(seam, 4)), th, 1.1, 0.8);
  in_ += L(cx + 12, 206, cx + 9, hemY, { stroke: dk(col, 0.4), stroke_width: 0.9, opacity: 0.0 });
  // waistband
  in_ += R(cx - 90, y0, 180, 38, 0, { fill: dk(col, 0.05), opacity: 0.45 }) + R(cx - 90, y0, 180, 3, 0, { fill: '#fff', opacity: 0.25 });
  in_ += R(cx - 90, y0 + 38, 180, 5, 0, { fill: '#000', opacity: 0.22, filter: 'url(#b2)' });
  in_ += L(cx - 90, y0 + 38, cx + 90, y0 + 38, { stroke: dk(col, 0.35), stroke_width: 1.3, opacity: 0.7 });
  in_ += stitch(`M${cx - 80} ${y0 + 33} H${cx + 80}`, th, 1.2, 0.85) + stitch(`M${cx - 80} ${y0 + 6} H${cx + 80}`, th, 1.2, 0.7);
  // pocket opening hint on the front, folds
  in_ += fold(`M${cx + 54} 254 C${cx + 36} 262 ${cx + 28} 290 ${cx + 26} 330`, 4, 0.22, 2) + stitch(`M${cx + 48} 258 C${cx + 34} 268 ${cx + 30} 292 ${cx + 29} 322`, th, 1.1, 0.7);
  in_ += fold(`M${cx - 60} 300 Q${cx - 40} 340 ${cx - 52} 392`, 8, 0.12, 6);
  in_ += fold(`M${cx - 40} ${crotch + 30} Q${cx - 20} ${crotch + 60} ${cx - 8} ${crotch + 110}`, 5, 0.15, 4);
  const ky = (crotch + hemY) / 2;
  in_ += fold(`M${cx - hd - 6} ${ky} Q${cx} ${ky + 8} ${cx + hd + 6} ${ky - 4}`, 4, 0.18, 3) + fold(`M${cx - hd} ${ky + 30} Q${cx} ${ky + 36} ${cx + hd} ${ky + 26}`, 3, 0.12, 3);
  for (let i = 0; i < 3; i++) in_ += fold(`M${cx - hd + 2} ${hemY - 54 - i * 24} Q${cx} ${hemY - 46 - i * 24} ${cx + hd - 2} ${hemY - 56 - i * 24}`, 3.4 - i * 0.6, 0.15, 3);
  // hem
  in_ += L(cx - hd - 4, hemY - 24, cx + hd + 4, hemY - 24, { stroke: dk(col, 0.3), stroke_width: 1.2, opacity: 0.6 }) + stitch(`M${cx - hd} ${hemY - 18} H${cx + hd}`, th, 1.2, 0.85);
  // belt loop edge-on (back)
  if (s.soft) in_ += gathers(84, cx, y0, 0);
  else in_ += R(cx - 58, y0 - 3, 8, 47, 2, { fill: c.lg([[0, dk(col, 0.1)], [1, dk(col, 0.3)]], cx - 58, 0, cx - 50, 0), stroke: dk(col, 0.4), stroke_width: 0.7 });
  if (s.cuff) in_ += R(cx - 90, hemY - 52, 180, 52, 0, { fill: ribPat(c) }) + L(cx - 90, hemY - 52, cx + 90, hemY - 52, { stroke: '#000', stroke_width: 3, opacity: 0.35, filter: 'url(#b1)' });
  if (s.pocketY) { // a cargo pocket seen flat on
    const yA = s.pocketY, x = cx - 44, w = 92;
    in_ += R(x + 2, yA + 8, w, 108, 3, { fill: '#000', opacity: 0.3, filter: 'url(#b4)' }) + R(x, yA, w, 108, 3, { fill: c.lg([[0, lt(col, 0.1)], [1, dk(col, 0.12)]], x, yA, x + w, yA + 108), stroke: dk(col, 0.4), stroke_width: 1 });
    in_ += stitch(`M${x + 5} ${yA + 4} V${yA + 103} H${x + w - 5} V${yA + 4}`, th, 1.2, 0.8) + R(x - 1, yA - 3, w + 2, 40, 4, { fill: '#000', opacity: 0.35, filter: 'url(#b2)', transform: 'translate(0,5)' });
    in_ += R(x - 1, yA - 3, w + 2, 40, 3, { fill: c.lg([[0, lt(col, 0.14)], [1, dk(col, 0.08)]], x, yA, x + w, yA + 40), stroke: dk(col, 0.4), stroke_width: 1 }) + stitch(`M${x + 5} ${yA + 2} V${yA + 31} H${x + w - 5} V${yA + 2}`, th, 1.1, 0.75, '4 3');
  }
  if (s.kind === 'shorts' && s.pocketY == null) { in_ += P(`M${cx + 48} 400 L${cx + 62} 404 L${cx + 62} 498 L${cx + 48} 500Z`, { fill: c.lg([[0, lt(col, 0.1)], [1, dk(col, 0.2)]], cx + 48, 0, cx + 62, 0), stroke: dk(col, 0.4), stroke_width: 0.8 }); }
  in_ += P(body, { fill: 'none', stroke: '#000', stroke_width: 8, opacity: 0.2, filter: 'url(#b4)' });
  o += G(in_, { clip_path: cl });
  o += P(body, { fill: 'none', stroke: dk(col, 0.45), stroke_width: 0.8, opacity: 0.5 });
  const cg = c.lg([[0, '#6b7178'], [0.4, '#f1f3f5'], [1, '#5a6068']], cx - 8, 0, cx + 8, 0);
  if (!s.bare) o += R(cx - 6, 150, 12, 40, 4, { fill: cg }) + R(cx - 6, 176, 12, 2, 1, { fill: '#222', opacity: 0.6 });
  return c.svg(o);
}

// ---------------------------------------------------------------- socks
const SK = {
  'socks-white': { base: '#f4f4f1', trim: '#c4c8cd', w: 92, knit: true },
  'socks-charcoal': { base: '#3c3e43', trim: '#2a2b2f', w: 92, ribAll: true },
  'socks-stripe': { base: '#1d2b4c', trim: '#17223e', w: 92, knit: true, stripes: true },
  'socks-oat': { base: '#d8ccb2', trim: '#6c4b2d', w: 102, knit: true, speck: true, thick: true },
};
function ribPat(c) { return c.pat(6, 10, `<rect x="0" y="0" width="2.6" height="10" fill="#000" opacity="0.2"/><rect x="2.6" y="0" width="1.2" height="10" fill="#fff" opacity="0.16"/>`); }
function knitPat(c) { return c.pat(5, 5, `<path d="M0 0 L2.5 4.2 L5 0" fill="none" stroke="#000" stroke-width="0.8" opacity="0.1"/><path d="M0 1 L2.5 5 L5 1" fill="none" stroke="#fff" stroke-width="0.6" opacity="0.1"/>`); }
function sockClip(c, x, y) {
  const g = c.lg([[0, '#6b7178'], [0.35, '#f1f3f5'], [0.65, '#aab0b7'], [1, '#5a6068']], x - 20, 0, x + 20, 0);
  const d = c.lg([[0, '#c9ced4'], [1, '#6a7077']], 0, 130, 0, y);
  return R(x - 4, 130, 8, y - 128, 3, { fill: d }) + E(x, y + 38, 24, 6, { fill: '#000', opacity: 0.3, filter: 'url(#b4)' }) +
    R(x - 20, y, 40, 36, 8, { fill: g }) + R(x - 20, y + 23, 40, 2.2, 1, { fill: '#2b3036', opacity: 0.7 }) + R(x - 16, y + 4, 5, 16, 2.5, { fill: '#fff', opacity: 0.6 }) + R(x - 20, y + 28, 40, 8, 4, { fill: '#000', opacity: 0.1 });
}
function bandsOf(s, yA, yB) { // colored horizontal bands for the leg
  if (!s.stripes) return [];
  const seq = [['#c1272d', 15], ['#f3f3f0', 7], ['#c1272d', 15], [s.base, 36]]; const out = []; let y = yA, i = 0;
  while (y < yB) { const [col, h] = seq[i++ % seq.length]; if (col !== s.base) out.push([y, h, col]); y += h; }
  return out;
}
function sock(c, s, cx, y0, d, back) {
  const w = s.w, LEN = 300, F = s.thick ? 158 : 150, ya = y0 + LEN, col = s.base;
  const pts = [[cx - d * w / 2, y0], [cx - d * w / 2, ya - 20], [cx - d * (w / 2 + 14), ya + 38], [cx - d * (w / 2 + 6), ya + 95], [cx - d * (w / 2 - 14), ya + 115],
    [cx + d * (w / 2 + F * 0.45), ya + 115], [cx + d * (w / 2 + F - 14), ya + 105], [cx + d * (w / 2 + F), ya + 80], [cx + d * (w / 2 + F - 26), ya + 50], [cx + d * (w / 2 + 48), ya + 28], [cx + d * w / 2, ya - 14], [cx + d * w / 2, y0]];
  const body = sm(pts) + 'Z', cl = c.clip(body), cuffH = s.thick ? 54 : 48;
  let o = P(body, { fill: c.lg([[0, lt(col, 0.1)], [1, dk(col, 0.1)]], cx - 60, y0, cx + 60, ya) });
  let i = '';
  const x1 = Math.min(cx - w, cx - w / 2 - 30), wide = 400;
  for (const [by, bh, bc] of bandsOf(s, y0 + cuffH + 8, ya - 10)) i += R(cx - w, by, w * 2, bh, 0, { fill: bc });
  if (s.speck) {
    const rr = rng(11);
    for (let k = 0; k < 520; k++) { const x = cx - w / 2 - 20 + rr() * (w + 40 + 160), y = y0 + rr() * (LEN + 100); i += C(x, y, 0.7 + rr() * 1.2, { fill: rr() < 0.7 ? '#7a5a3a' : '#fbf6ea', opacity: 0.45 + rr() * 0.4 }); }
  }
  if (s.ribAll) i += R(cx - w, y0, w * 2, LEN - 10, 0, { fill: ribPat(c) });
  else if (s.thick) i += R(cx - w, y0 + cuffH, w * 2, LEN - cuffH, 0, { fill: knitPat(c), opacity: 1.3 });
  i += R(cx - w, y0, w * 2 + 200, LEN + 120, 0, { fill: knitPat(c) });
  // heel + toe
  const hcx = cx - d * (w / 2 - 6), hcy = ya + 72, tcx = cx + d * (w / 2 + F - 6), tcy = ya + 80;
  i += E(hcx, hcy, 42, 56, { fill: s.trim }) + E(tcx, tcy, 48, 42, { fill: s.trim });
  if (s.stripes) { i += E(hcx, hcy, 42, 56, { fill: knitPat(c) }); }
  i += P(`M${cx - d * (w / 2 + 14)} ${ya + 10} Q${hcx} ${hcy - 36} ${cx + d * (w / 2 - 18)} ${ya + 8}`, { fill: 'none', stroke: s.trim, stroke_width: 14, opacity: 0.0 });
  i += E(hcx, hcy, 42, 56, { fill: 'none', stroke: lt(s.trim, 0.5), stroke_width: 1.2, stroke_dasharray: '4 3', opacity: 0.55 });
  i += E(tcx, tcy, 48, 42, { fill: 'none', stroke: lt(s.trim, 0.5), stroke_width: 1.2, stroke_dasharray: '4 3', opacity: 0.55 });
  // cuff
  const cg = c.lg([[0, lt(col, 0.05)], [1, dk(col, 0.06)]], 0, y0, 0, y0 + cuffH);
  i += R(cx - w, y0, w * 2, cuffH, 0, { fill: s.stripes ? '#1d2b4c' : col }) + (s.stripes ? R(cx - w, y0 + 8, w * 2, 5, 0, { fill: '#f3f3f0' }) + R(cx - w, y0 + 16, w * 2, 5, 0, { fill: '#c1272d' }) : '');
  i += R(cx - w, y0, w * 2, cuffH, 0, { fill: ribPat(c) });
  i += R(cx - w, y0 + cuffH - 6, w * 2, 12, 0, { fill: '#000', opacity: 0.22, filter: 'url(#b4)' }) + L(cx - w, y0 + cuffH, cx + w, y0 + cuffH, { stroke: '#000', stroke_width: 1.2, opacity: 0.2 });
  i += R(cx - w, y0, w * 2, 3.5, 0, { fill: '#fff', opacity: 0.35 });
  // tube shading
  i += R(cx - w / 2 - 20, y0, w + 40, LEN + 30, 0, { fill: c.lg([[0, '#000', 0.34], [0.14, '#000', 0.1], [0.3, '#fff', 0.16], [0.6, '#000', 0], [0.86, '#000', 0.12], [1, '#000', 0.34]], cx - w / 2, 0, cx + w / 2, 0) });
  // foot shading
  i += P(sm([pts[3], pts[4], pts[5], pts[6], pts[7]]), { fill: 'none', stroke: '#000', stroke_width: 16, opacity: 0.3, filter: 'url(#b8)' });
  i += P(sm([pts[8], pts[9], pts[10]]), { fill: 'none', stroke: '#fff', stroke_width: 7, opacity: 0.22, filter: 'url(#b4)' });
  i += E(cx + d * (w / 2 + F * 0.5), ya + 65, 50, 10, { fill: '#fff', opacity: 0.1, filter: 'url(#b4)' });
  // wrinkles
  for (let k = 0; k < 3; k++) { const yy = ya - 150 + k * 52; i += fold(`M${cx - w / 2 + 6} ${yy} Q${cx} ${yy + 8} ${cx + w / 2 - 6} ${yy - 3}`, 4, 0.12, 3); i += fold(`M${cx - w / 2 + 8} ${yy - 3} Q${cx} ${yy + 5} ${cx + w / 2 - 8} ${yy - 6}`, 2, 0.1, 2, '#fff'); }
  for (let k = 0; k < 2; k++) i += fold(`M${cx - d * (w / 2 - 6)} ${ya - 8 + k * 14} Q${cx} ${ya + 8 + k * 14} ${cx + d * (w / 2 - 6)} ${ya - 14 + k * 14}`, 4, 0.18, 3);
  if (back) i += P(`M${hcx - d * 0} ${hcy - 52} L${hcx} ${hcy - 20}`, { stroke: lt(s.trim, 0.5), stroke_width: 1, opacity: 0.0 });
  i += P(body, { fill: 'none', stroke: '#000', stroke_width: 8, opacity: 0.16, filter: 'url(#b4)' });
  o += G(i, { clip_path: cl });
  return { svg: o, body, cl };
}
function sockPair(name, s, view) {
  const W = 645, H = 1000, flip = view === 'back', c = new Ctx(W, H, flip);
  if (view === 'side') return sockSide(s);
  const worn = view === 'worn';
  let o = worn ? '' : hook(c) + neck(c) + bar(c, 232, 412, 104, 132);
  const yA = 176, yB = 212;
  const A = sock(c, s, 282, yA, -1, flip), B = sock(c, s, 366, yB, 1, flip);
  if (!worn) o += sockClip(c, 282, yA - 18);
  o += A.svg + G(P(B.body, { fill: '#000', opacity: 0.38, filter: 'url(#b4)', transform: 'translate(-5,4)' }), { clip_path: A.cl }) + (worn ? '' : sockClip(c, 366, yB - 18)) + B.svg;
  if (worn) return c.svg(o);
  o += (() => { // clip on the lower sock, drawn over its cuff
    const x = 366, y = yB - 18, g = c.lg([[0, '#6b7178'], [0.35, '#f1f3f5'], [0.65, '#aab0b7'], [1, '#5a6068']], x - 20, 0, x + 20, 0);
    return R(x - 20, y, 40, 36, 8, { fill: g }) + R(x - 20, y + 23, 40, 2.2, 1, { fill: '#2b3036', opacity: 0.7 }) + R(x - 16, y + 4, 5, 16, 2.5, { fill: '#fff', opacity: 0.6 }) + R(x - 20, y + 28, 40, 8, 4, { fill: '#000', opacity: 0.1 });
  })();
  // top-sock clip over its cuff
  { const x = 282, y = yA - 18, g = c.lg([[0, '#6b7178'], [0.35, '#f1f3f5'], [0.65, '#aab0b7'], [1, '#5a6068']], x - 20, 0, x + 20, 0);
    o += R(x - 20, y, 40, 36, 8, { fill: g }) + R(x - 20, y + 23, 40, 2.2, 1, { fill: '#2b3036', opacity: 0.7 }) + R(x - 16, y + 4, 5, 16, 2.5, { fill: '#fff', opacity: 0.6 }) + R(x - 20, y + 28, 40, 8, 4, { fill: '#000', opacity: 0.1 }); }
  return c.svg(o);
}
function sockSide(s) {
  const W = 645, H = 1000, cx = 322, c = new Ctx(W, H), col = s.base, y0 = 176, ya = y0 + 300, cuffH = 48;
  let o = hook(c) + sideBlock(c).replace(/y="98"/g, 'y="98"');
  const mk = (dx, dy, dark) => {
    const pts = [[cx - 18 + dx, y0 + dy], [cx - 15 + dx, y0 + dy + cuffH], [cx - 14 + dx, ya + dy - 30], [cx - 19 + dx, ya + dy + 30], [cx - 22 + dx, ya + dy + 90], [cx + 22 + dx, ya + dy + 92], [cx + 26 + dx, ya + dy + 56], [cx + 16 + dx, ya + dy - 20], [cx + 17 + dx, y0 + dy + cuffH], [cx + 18 + dx, y0 + dy]];
    const body = sm(pts) + 'Z', cl = c.clip(body);
    let i = P(body, { fill: col });
    for (const [by, bh, bc] of bandsOf(s, y0 + dy + cuffH + 8, ya + dy - 10)) i += R(cx - 60, by, 120, bh, 0, { fill: bc });
    if (s.speck) { const rr = rng(5); for (let k = 0; k < 90; k++) i += C(cx - 20 + rr() * 44 + dx, y0 + dy + rr() * 500, 0.7 + rr() * 1, { fill: rr() < 0.7 ? '#7a5a3a' : '#fbf6ea', opacity: 0.6 }); }
    if (s.ribAll) i += R(cx - 60, y0 + dy, 120, 390, 0, { fill: ribPat(c) });
    i += R(cx - 60, y0 + dy, 120, 520, 0, { fill: knitPat(c) });
    i += R(cx - 60, ya + dy + 22, 120, 90, 0, { fill: s.trim });
    i += R(cx - 60, y0 + dy, 120, cuffH, 0, { fill: s.stripes ? '#1d2b4c' : col }) + (s.stripes ? R(cx - 60, y0 + dy + 8, 120, 5, 0, { fill: '#f3f3f0' }) + R(cx - 60, y0 + dy + 16, 120, 5, 0, { fill: '#c1272d' }) : '') + R(cx - 60, y0 + dy + cuffH - 4, 120, 8, 0, { fill: '#000', opacity: 0.2, filter: 'url(#b2)' });
    for (let k = 0; k < 7; k++) i += L(cx - 30, y0 + dy + 6 + k * 6.5, cx + 30, y0 + dy + 6 + k * 6.5, { stroke: '#000', stroke_width: 1, opacity: 0.12 });
    i += R(cx - 60, y0 + dy, 120, 3, 0, { fill: '#fff', opacity: 0.35 });
    i += R(cx - 40 + dx, y0 + dy, 80, 560, 0, { fill: c.lg([[0, '#000', 0.34], [0.2, '#000', 0.08], [0.35, '#fff', 0.2], [0.65, '#000', 0.02], [1, '#000', 0.4]], cx - 24 + dx, 0, cx + 26 + dx, 0) });
    for (let k = 0; k < 3; k++) i += fold(`M${cx - 14 + dx} ${ya - 140 + k * 50 + dy} Q${cx + dx} ${ya - 134 + k * 50 + dy} ${cx + 16 + dx} ${ya - 142 + k * 50 + dy}`, 3, 0.14, 2);
    if (dark) i += R(cx - 60, 0, 140, 1000, 0, { fill: '#000', opacity: 0.28 });
    return G(i, { clip_path: cl }) + P(body, { fill: 'none', stroke: '#000', stroke_width: 0.6, opacity: 0.25 });
  };
  o += mk(9, 16, true) + mk(0, 0, false);
  const g = c.lg([[0, '#6b7178'], [0.4, '#f1f3f5'], [1, '#5a6068']], cx - 6, 0, cx + 6, 0);
  o += R(cx - 6, 130, 12, 70, 4, { fill: g }) + R(cx - 6, 176, 12, 2, 1, { fill: '#222', opacity: 0.6 });
  return c.svg(o);
}

// ---------------------------------------------------------------- shoes
const lace = (x1, y1, x2, y2, col = '#f4f5f6', w = 9) => P(`M${x1} ${y1} L${x2} ${y2}`, { stroke: '#000', stroke_width: w + 2, opacity: 0.25, stroke_linecap: 'round', filter: 'url(#b1)', transform: 'translate(1,2)' }) + P(`M${x1} ${y1} L${x2} ${y2}`, { stroke: col, stroke_width: w, stroke_linecap: 'round' }) + P(`M${x1} ${y1 - 2} L${x2} ${y2 - 2}`, { stroke: '#fff', stroke_width: 1.6, opacity: 0.5, stroke_linecap: 'round' });
const eyelet = (x, y, col = '#9aa0a8') => C(x, y, 4.2, { fill: '#000', opacity: 0.35 }) + C(x, y, 3.6, { fill: 'none', stroke: col, stroke_width: 1.6 });
function suedeFilters(c) {
  c.defs.push(`<filter id="sueD" filterUnits="userSpaceOnUse" x="0" y="0" width="${c.W}" height="${c.H}"><feTurbulence type="fractalNoise" baseFrequency="0.9" numOctaves="2" seed="4"/><feColorMatrix type="matrix" values="0 0 0 0 0.25  0 0 0 0 0.12  0 0 0 0 0.03  0 0 0 1.6 -0.5"/></filter>`);
  c.defs.push(`<filter id="sueL" filterUnits="userSpaceOnUse" x="0" y="0" width="${c.W}" height="${c.H}"><feTurbulence type="fractalNoise" baseFrequency="1.2" numOctaves="2" seed="9"/><feColorMatrix type="matrix" values="0 0 0 0 1  0 0 0 0 0.9  0 0 0 0 0.75  0 0 0 1.6 -0.62"/></filter>`);
}
function dome_(cx, top, hw, bot) { return `M${cx - hw} ${bot} Q${cx - hw} ${top + 34} ${cx} ${top} Q${cx + hw} ${top + 34} ${cx + hw} ${bot}Z`; }

function sneakerP(c) {
  const up = [[98, 500], [95, 420], [100, 332], [128, 294], [205, 314], [262, 300], [326, 238], [372, 262], [480, 318], [600, 352], [740, 384], [838, 414], [890, 458], [896, 496], [892, 508], [700, 510], [400, 516], [200, 512]];
  const body = sm(up, true), cl = c.clip(body);
  let o = P(body, { fill: c.lg([[0, '#ffffff'], [0.5, '#f1f2f3'], [1, '#d3d6da']], 0, 230, 0, 520) });
  let i = R(60, 200, 860, 340, 0, { fill: c.lg([[0, '#fff', 0.5], [0.3, '#fff', 0], [0.75, '#000', 0.03], [1, '#000', 0.14]], 80, 0, 900, 0) });
  i += P('M98 505 L95 420 L100 332 L128 294 L190 312 Q222 400 206 508Z', { fill: '#000', opacity: 0.04 });
  i += stitch('M184 320 Q214 400 200 505', '#b9bdc3', 1.3, 0.9) + P('M190 312 Q222 400 206 508', { fill: 'none', stroke: '#9da2a9', stroke_width: 1.1, opacity: 0.6 });
  i += P('M130 294 Q200 332 262 302 Q200 292 130 294Z', { fill: '#a9aeb5' });
  i += fold('M140 300 Q200 326 258 306', 6, 0.35, 4);
  i += P(sm([[128, 296], [205, 316], [262, 302]]), { fill: 'none', stroke: '#e6e8ea', stroke_width: 5 }) + P(sm([[128, 292], [205, 312], [262, 298]]), { fill: 'none', stroke: '#fff', stroke_width: 1.6, opacity: 0.9 });
  const top = [[330, 250], [372, 266], [480, 322], [600, 356]], low = [[318, 298], [372, 306], [480, 358], [592, 392]];
  i += P(sm(top) + sm(low.slice().reverse(), false, false).replace(/^M/, 'L') + 'Z', { fill: '#f3f4f5', stroke: '#c9cdd2', stroke_width: 1 });
  i += stitch(sm(low.map(([x, y]) => [x, y - 5])), '#b8bdc4', 1.2, 0.9);
  i += fold(sm(low), 7, 0.22, 4);
  i += P('M646 372 Q706 430 688 518 L930 518 L930 372Z', { fill: '#fff', opacity: 0.55 }) + P('M646 372 Q706 430 688 518', { fill: 'none', stroke: '#b4b9bf', stroke_width: 1.2, opacity: 0.8 });
  i += stitch('M654 376 Q712 430 696 512', '#b8bdc4', 1.2, 0.9);
  for (let k = 0; k < 9; k++) i += C(760 + (k % 3) * 16 + (Math.floor(k / 3) % 2) * 8, 440 + Math.floor(k / 3) * 14 + (k % 3) * 6, 2.1, { fill: '#9ea3aa', opacity: 0.8 });
  i += fold('M560 420 Q600 400 640 410', 6, 0.05, 5);
  i += P('M92 356 Q92 320 112 296 L146 302 Q128 336 128 378 L94 384Z', { fill: c.lg([[0, '#43a977'], [1, '#216b45']], 90, 300, 140, 380) }) + P('M98 352 Q100 324 116 304', { fill: 'none', stroke: '#8fdcb5', stroke_width: 1.6, opacity: 0.7 });
  i += P(body, { fill: 'none', stroke: '#000', stroke_width: 8, opacity: 0.1, filter: 'url(#b4)' });
  o += G(i, { clip_path: cl });
  o += P(body, { fill: 'none', stroke: '#b9bec4', stroke_width: 0.8, opacity: 0.8 });
  for (const [x, y] of [[385, 283], [425, 302], [466, 322], [508, 340], [550, 351], [588, 361]]) o += lace(x - 4, y + 10, x + 6, y - 12) + eyelet(x, y + 8);
  const solB = 'M94 498 L96 540 Q98 560 124 560 L836 560 Q892 558 894 514 L894 500 Q840 506 780 504 L420 516 L260 514 L94 498Z';
  const sc = c.clip(solB);
  o += P(solB, { fill: '#000', opacity: 0.2, filter: 'url(#b4)', transform: 'translate(0,3)' }) + P(solB, { fill: c.lg([[0, '#ffffff'], [0.5, '#f1f2f3'], [1, '#c8ccd1']], 0, 498, 0, 560) });
  o += G(R(60, 540, 860, 22, 0, { fill: '#000', opacity: 0.12, filter: 'url(#b2)' }) + stitch('M110 524 L860 530', '#b9bdc3', 1.3, 0.8, '6 4') + P('M100 552 L860 556', { stroke: '#9ea3aa', stroke_width: 1.2, opacity: 0.7, fill: 'none' }) + E(190, 520, 60, 8, { fill: '#fff', opacity: 0.6, filter: 'url(#b2)' }), { clip_path: sc });
  o += fold('M96 500 Q500 520 894 502', 3, 0.22, 2);
  return o;
}

function runnerP(c) {
  const col = '#1d1f23', V = '#d4ff3a';
  const up = [[104, 470], [100, 392], [108, 326], [140, 292], [215, 322], [286, 268], [332, 270], [420, 320], [540, 352], [660, 372], [780, 392], [860, 424], [894, 458], [896, 476], [888, 480], [700, 480], [420, 486], [200, 482]];
  const body = sm(up, true), cl = c.clip(body);
  const knit = c.pat(6, 6, '<path d="M0 0 L3 5 L6 0" fill="none" stroke="#fff" stroke-width="0.9" opacity="0.2"/><path d="M0 3 L3 8 L6 3" fill="none" stroke="#000" stroke-width="0.8" opacity="0.3"/>');
  const mesh = c.pat(7, 7, '<circle cx="3.5" cy="3.5" r="1.7" fill="#000" opacity="0.55"/>');
  let o = P(body, { fill: c.lg([[0, lt(col, 0.18)], [1, col]], 100, 270, 500, 500) });
  let i = R(60, 240, 860, 300, 0, { fill: knit });
  i += P('M560 350 Q760 380 892 470 L560 480Z', { fill: mesh });
  i += R(60, 240, 860, 300, 0, { fill: c.lg([[0, '#fff', 0.22], [0.25, '#fff', 0.03], [0.7, '#000', 0.05], [1, '#000', 0.4]], 80, 260, 900, 520) });
  i += P('M100 480 L100 392 L108 326 L140 292 L200 318 Q238 400 222 484Z', { fill: '#2a2d33', opacity: 0.9 }) + stitch('M196 326 Q232 400 214 480', V, 1.4, 0.9);
  i += P('M130 296 Q200 336 286 270 Q200 292 130 296Z', { fill: '#0e0f11' }) + fold('M150 306 Q210 330 270 286', 5, 0.35, 3);
  i += P(sm([[134, 296], [215, 326], [286, 270]]), { fill: 'none', stroke: '#2f3238', stroke_width: 5 });
  i += P('M232 440 Q330 392 470 372 Q560 362 640 380', { fill: 'none', stroke: V, stroke_width: 11, stroke_linecap: 'round' }) + P('M232 437 Q330 388 470 369', { fill: 'none', stroke: '#fff', stroke_width: 2, opacity: 0.45 });
  i += P('M862 452 Q892 470 890 484 L848 484Z', { fill: '#2a2d33' }) + P('M820 444 Q864 452 888 480', { fill: 'none', stroke: V, stroke_width: 3 });
  i += P(sm([[330, 276], [420, 326], [540, 358], [640, 378]]), { fill: 'none', stroke: '#2b2e34', stroke_width: 12 });
  i += fold('M300 400 Q330 440 320 478', 12, 0.2, 7) + fold('M640 400 Q700 420 720 470', 8, 0.2, 6);
  i += P('M92 376 Q92 336 112 306 L140 302 Q122 340 122 398 L96 404Z', { fill: c.lg([[0, '#e9ff7a'], [1, '#aedc1c']], 90, 300, 140, 400) });
  i += P(body, { fill: 'none', stroke: '#000', stroke_width: 8, opacity: 0.25, filter: 'url(#b4)' });
  o += G(i, { clip_path: cl });
  for (const [x, y] of [[352, 288], [392, 308], [432, 327], [474, 343], [516, 353], [558, 361]]) o += lace(x - 8, y + 8, x + 6, y - 12, '#2d3036', 8) + P(`M${x - 6} ${y + 10} L${x + 4} ${y - 8}`, { stroke: V, stroke_width: 2.5, stroke_linecap: 'round' });
  o = G(o, { transform: 'translate(0,480) scale(1,1.22) translate(0,-480)' });
  const mid = 'M90 456 Q86 556 128 560 L832 560 Q896 560 898 504 Q870 476 790 470 L560 478 L330 488 L150 466Z';
  const mc = c.clip(mid);
  o += P(mid, { fill: '#000', opacity: 0.2, filter: 'url(#b4)', transform: 'translate(0,3)' }) + P(mid, { fill: c.lg([[0, '#fbfbfc'], [0.5, '#e7e9ec'], [1, '#bfc4ca']], 0, 460, 0, 560) });
  let m = P('M96 506 Q300 486 520 492 Q760 496 896 504', { fill: 'none', stroke: V, stroke_width: 7 }) + P('M96 502 Q300 482 520 488', { fill: 'none', stroke: '#fff', stroke_width: 1.5, opacity: 0.5 });
  m += P('M100 532 Q300 520 520 524 Q760 528 896 530', { fill: 'none', stroke: '#9aa0a8', stroke_width: 2, opacity: 0.6 }) + P('M90 520 Q300 510 520 514 Q760 518 896 522', { fill: 'none', stroke: '#9aa0a8', stroke_width: 1.2, opacity: 0.4 });
  for (let k = 0; k < 18; k++) m += P(`M${160 + k * 38} ${528 + (k % 2) * 4} q8 12 0 24`, { fill: 'none', stroke: '#8a9098', stroke_width: 1.6, opacity: 0.35 });
  m += R(60, 546, 860, 20, 0, { fill: '#202226' }) + R(60, 540, 860, 6, 0, { fill: '#000', opacity: 0.15, filter: 'url(#b2)' });
  m += E(180, 470, 70, 7, { fill: '#fff', opacity: 0.7, filter: 'url(#b2)' });
  o += G(m, { clip_path: mc });
  return o;
}

function chelseaP(c) {
  suedeFilters(c);
  const col = '#b07a4a';
  const up = [[160, 512], [150, 420], [148, 300], [155, 200], [162, 152], [300, 148], [425, 160], [442, 218], [484, 312], [560, 384], [680, 408], [790, 416], [860, 438], [890, 476], [892, 512], [884, 530], [700, 536], [500, 532], [300, 526]];
  const body = sm(up, true), cl = c.clip(body);
  let o = P(`M150 188 Q118 190 118 224 Q120 252 152 262`, { fill: 'none', stroke: '#8e5f36', stroke_width: 12, stroke_linecap: 'round' }) + P(`M150 188 Q124 192 124 224 Q126 248 152 256`, { fill: 'none', stroke: '#c79563', stroke_width: 4, stroke_linecap: 'round' });
  o += P(body, { fill: c.lg([[0, lt(col, 0.12)], [0.5, col], [1, dk(col, 0.2)]], 150, 150, 850, 540) });
  let i = R(60, 100, 860, 460, 0, { fill: c.lg([[0, '#fff', 0.2], [0.35, '#fff', 0], [0.8, '#000', 0.05], [1, '#000', 0.3]], 140, 120, 880, 540) });
  i += R(60, 100, 860, 460, 0, { fill: 'url(#sueD)', opacity: 0.5 }) + R(60, 100, 860, 460, 0, { fill: 'url(#sueL)', opacity: 0.45 });
  const gp = 'M262 152 L428 160 Q432 200 418 250 Q392 330 372 372 Q330 372 318 332 Q296 240 262 152Z';
  i += P(gp, { fill: '#000', opacity: 0.4, filter: 'url(#b4)', transform: 'translate(3,5)' });
  i += P(gp, { fill: c.lg([[0, '#3a3532'], [0.5, '#221e1c'], [1, '#131110']], 262, 150, 430, 372) });
  for (let k = 0; k < 16; k++) i += P(`M${270 + k * 10} 152 Q${300 + k * 6} 260 ${328 + k * 3} 368`, { fill: 'none', stroke: '#6b6360', stroke_width: 1, opacity: 0.35 });
  i += P(gp, { fill: 'none', stroke: dk(col, 0.45), stroke_width: 1.4 }) + stitch('M270 156 Q304 244 324 328 Q338 362 368 366', '#d9b98d', 1.2, 0.85) + stitch('M420 168 Q426 204 410 252 Q388 322 372 362', '#d9b98d', 1.2, 0.85);
  i += P('M262 152 Q296 240 318 332 Q330 372 372 372', { fill: 'none', stroke: '#000', stroke_width: 5, opacity: 0.25, filter: 'url(#b2)' });
  i += P('M158 154 L425 162', { stroke: dk(col, 0.4), stroke_width: 2, opacity: 0.8 }) + stitch('M162 166 L424 174', '#d9b98d', 1.2, 0.8);
  i += P('M442 220 Q470 300 560 384', { fill: 'none', stroke: '#000', stroke_width: 6, opacity: 0.2, filter: 'url(#b2)' });
  i += stitch('M446 232 Q482 310 556 378 Q620 410 700 420', '#d9b98d', 1.2, 0.85);
  i += P('M760 436 Q790 470 780 538', { fill: 'none', stroke: dk(col, 0.4), stroke_width: 1.2, opacity: 0.6 }) + stitch('M752 440 Q780 470 772 534', '#d9b98d', 1.1, 0.7);
  i += fold('M200 330 Q250 380 230 480', 14, 0.07, 9) + fold('M470 330 Q520 360 540 420', 10, 0.1, 7) + fold('M640 420 Q700 420 760 450', 8, 0.1, 6);
  i += E(520, 400, 80, 14, { fill: '#fff', opacity: 0.14, filter: 'url(#b8)', transform: 'rotate(28 520 400)' });
  i += P('M148 340 Q152 420 162 504', { fill: 'none', stroke: '#000', stroke_width: 4, opacity: 0.3, filter: 'url(#b2)' });
  i += P(body, { fill: 'none', stroke: '#000', stroke_width: 9, opacity: 0.22, filter: 'url(#b4)' });
  o += G(i, { clip_path: cl });
  const sole = 'M296 526 Q500 540 700 538 Q800 536 856 534 Q890 530 892 512 L894 536 Q890 556 850 558 L680 560 L420 556 L300 548Z';
  o += P(sole, { fill: c.lg([[0, '#4a3b30'], [1, '#1f1814']], 0, 524, 0, 560) });
  o += stitch('M310 531 Q500 542 700 541 Q800 540 850 538', '#d9b98d', 1.1, 0.5);
  const heel = 'M150 508 L300 520 L304 560 L162 560 Q150 560 150 548Z', hc = c.clip(heel);
  o += P(heel, { fill: '#000', opacity: 0.25, filter: 'url(#b4)', transform: 'translate(2,3)' }) + P(heel, { fill: c.lg([[0, '#7a5232'], [1, '#432a17']], 150, 508, 150, 560) });
  let h = '';
  for (let k = 0; k < 4; k++) h += L(140, 520 + k * 9, 310, 530 + k * 9, { stroke: k % 2 ? '#2a1a0d' : '#9b6c43', stroke_width: 1.2, opacity: 0.7 });
  h += R(140, 546, 180, 16, 0, { fill: '#1d1612' }) + R(140, 505, 40, 55, 0, { fill: '#fff', opacity: 0.1, filter: 'url(#b4)' }) + R(250, 505, 60, 55, 0, { fill: '#000', opacity: 0.25, filter: 'url(#b8)' });
  o += G(h, { clip_path: hc });
  return o;
}

function loaferP(c) {
  const col = '#4a2a18';
  const up = [[142, 536], [136, 470], [140, 402], [176, 380], [300, 398], [372, 378], [452, 356], [560, 366], [680, 388], [790, 418], [862, 460], [894, 504], [884, 538], [700, 540], [500, 538], [300, 540]];
  const body = sm(up, true), cl = c.clip(body);
  let o = P(body, { fill: c.lg([[0, lt(col, 0.2)], [0.5, col], [1, dk(col, 0.35)]], 140, 380, 800, 540) });
  let i = R(60, 340, 860, 240, 0, { fill: c.lg([[0, '#fff', 0.16], [0.4, '#fff', 0], [0.8, '#000', 0.1], [1, '#000', 0.35]], 100, 360, 800, 560) });
  i += P('M176 400 Q250 424 300 416 Q250 404 176 400Z', { fill: '#1d0f07' }) + P(sm([[140, 414], [176, 400], [300, 416], [372, 394]]), { fill: 'none', stroke: lt(col, 0.18), stroke_width: 4 }) + P(sm([[140, 410], [176, 396], [300, 412], [372, 390]]), { fill: 'none', stroke: '#fff', stroke_width: 1.2, opacity: 0.35 });
  const sp = 'M404 364 L476 352 Q500 410 490 488 L420 492 Q426 430 404 364Z';
  i += P(sp, { fill: '#000', opacity: 0.4, filter: 'url(#b4)', transform: 'translate(3,5)' }) + P(sp, { fill: c.lg([[0, lt(col, 0.18)], [1, dk(col, 0.1)]], 404, 372, 490, 490), stroke: dk(col, 0.5), stroke_width: 1 });
  i += R(422, 408, 54, 20, 6, { fill: '#120904', transform: 'rotate(8 450 418)' }) + R(424, 410, 50, 4, 2, { fill: '#000', opacity: 0.6, transform: 'rotate(8 450 418)' }) + R(422, 426, 54, 2, 1, { fill: '#fff', opacity: 0.35, transform: 'rotate(8 450 418)' });
  i += stitch('M410 384 Q432 430 424 484', '#c9a074', 1.1, 0.8) + stitch('M470 378 Q492 426 484 484', '#c9a074', 1.1, 0.8);
  i += stitch('M510 396 Q600 400 680 432 Q760 466 830 506', '#c9a074', 1.3, 0.9, '5 3.5');
  i += P('M520 392 Q620 398 700 436 Q780 470 840 510', { fill: 'none', stroke: '#000', stroke_width: 4, opacity: 0.25, filter: 'url(#b2)' });
  i += fold('M170 420 Q180 480 190 526', 10, 0.18, 6);
  i += E(790, 470, 70, 8, { fill: '#fff', opacity: 0.55, filter: 'url(#b4)', transform: 'rotate(26 790 470)' }) + E(250, 470, 8, 44, { fill: '#fff', opacity: 0.25, filter: 'url(#b4)' }) + E(600, 410, 60, 7, { fill: '#fff', opacity: 0.35, filter: 'url(#b4)', transform: 'rotate(16 600 410)' }) + E(520, 384, 28, 5, { fill: '#fff', opacity: 0.5, filter: 'url(#b2)', transform: 'rotate(-6 520 384)' });
  i += P(body, { fill: 'none', stroke: '#000', stroke_width: 9, opacity: 0.25, filter: 'url(#b4)' });
  o += G(i, { clip_path: cl });
  o = G(o, { transform: 'translate(0,540) scale(1,1.45) translate(0,-540)' });
  const sole = 'M148 536 L300 540 L700 540 Q850 540 884 536 Q894 528 892 520 L896 540 Q890 558 850 560 L300 560 L150 560 Q140 558 142 546Z';
  o += P(sole, { fill: c.lg([[0, '#4a3326'], [1, '#17100b']], 0, 536, 0, 560) }) + stitch('M156 543 L700 546 Q850 546 882 542', '#b98d5f', 1.1, 0.6) + L(142, 538, 890, 538, { stroke: '#d1a679', stroke_width: 1.3, opacity: 0.55 });
  const heel = 'M146 540 L292 542 L292 560 L152 560 Q142 560 144 548Z';
  o += P(heel, { fill: c.lg([[0, '#3a2a20'], [1, '#150e0a']], 0, 540, 0, 560) }) + R(150, 548, 140, 3, 0, { fill: '#000', opacity: 0.4 });
  return o;
}

const SH = {
  'shoe-white-sneaker': { p: sneakerP, kind: 'sneaker' },
  'shoe-runner': { p: runnerP, kind: 'runner' },
  'shoe-chelsea': { p: chelseaP, kind: 'chelsea' },
  'shoe-loafer': { p: loaferP, kind: 'loafer' },
};
function shoe(id, s, view) {
  const W = 960, H = 600;
  if (view === 'front' || view === 'back') { const c = new Ctx(W, H, view === 'back'); return c.svg(s.p(c)); }
  const c = new Ctx(W, H);
  return c.svg(shoeEnd(c, s.kind, view === 'side'));
}

// toe-on (toe=true) and heel-on views; centred on x=480, sole at y=560
function shoeEnd(c, kind, toe) {
  const cx = 480; let o = '';
  const dome = (top, hw, bot, col) => P(dome_(cx, top, hw, bot), { fill: c.rg([[0, lt(col, 0.22)], [0.6, col], [1, dk(col, 0.25)]], cx - hw * 0.4, top + 36, hw * 1.5) }) + P(dome_(cx, top, hw, bot), { fill: 'none', stroke: '#000', stroke_width: 5, opacity: 0.12, filter: 'url(#b2)' });
  const slab = (x, y, w, h, r, top, bot) => R(x + 2, y + 5, w, h, r, { fill: '#000', opacity: 0.2, filter: 'url(#b4)' }) + R(x, y, w, h, r, { fill: c.lg([[0, top], [1, bot]], 0, y, 0, y + h) }) + R(x + 6, y + 3, w - 12, 3.5, 2, { fill: '#fff', opacity: 0.5 });
  if (kind === 'sneaker') {
    if (toe) {
      o += P(`M392 380 Q392 292 480 286 Q568 292 568 380Z`, { fill: c.lg([[0, '#e6e8ea'], [1, '#c8ccd1']], 0, 290, 0, 380) });
      o += P(`M410 330 L550 330 L560 372 L400 372Z`, { fill: '#f9f9f9', stroke: '#cdd1d5', stroke_width: 1 });
      for (let k = 0; k < 3; k++) o += lace(414, 340 + k * 14, 546, 340 + k * 14, '#fff', 8) + eyelet(412, 340 + k * 14) + eyelet(548, 340 + k * 14);
      o += dome(380, 150, 524, '#f6f7f7') + P('M385 470 Q480 440 575 470', { fill: 'none', stroke: '#c9ced3', stroke_width: 1.3 }) + stitch('M392 478 Q480 450 568 478', '#b8bdc4', 1.1, 0.9);
      for (let k = 0; k < 7; k++) o += C(450 + k * 10, 430 - Math.abs(3 - k) * 3, 1.8, { fill: '#9ea3aa' });
      o += slab(330, 514, 300, 46, 20, '#ffffff', '#c9cdd2') + stitch('M350 531 H610', '#b9bdc3', 1.2, 0.8);
    } else {
      o += P(`M368 520 Q356 420 372 330 Q392 300 480 296 Q568 300 588 330 Q604 420 592 520Z`, { fill: c.lg([[0, '#dfe2e5'], [0.35, '#fcfcfc'], [1, '#c7cbd0']], 368, 0, 592, 0) });
      o += P('M372 330 Q392 306 480 304 Q568 306 588 330 Q480 352 372 330Z', { fill: '#fff', stroke: '#d1d5d9', stroke_width: 1.2 });
      o += P('M452 316 L508 316 Q512 360 500 396 L460 396 Q448 360 452 316Z', { fill: c.lg([[0, '#43a977'], [1, '#216b45']], 452, 316, 510, 396) });
      o += P('M392 440 Q480 420 568 440', { fill: 'none', stroke: '#cfd3d7', stroke_width: 1.2 }) + stitch('M400 460 Q480 440 560 460', '#b8bdc4', 1.1, 0.8);
      o += fold('M388 340 Q384 420 394 500', 8, 0.1, 6);
      o += slab(350, 514, 260, 46, 18, '#ffffff', '#c9cdd2') + stitch('M370 531 H590', '#b9bdc3', 1.2, 0.8);
    }
  } else if (kind === 'runner') {
    const V = '#d4ff3a', col = '#1d1f23';
    const knit = c.pat(6, 6, '<path d="M0 0 L3 5 L6 0" fill="none" stroke="#fff" stroke-width="0.9" opacity="0.2"/>');
    if (toe) {
      o += P(`M400 400 Q400 330 480 324 Q560 330 560 400Z`, { fill: '#0f1012' }) + P('M420 350 L540 350', { stroke: V, stroke_width: 5, stroke_linecap: 'round' });
      for (let k = 0; k < 3; k++) o += lace(424, 366 + k * 12, 536, 366 + k * 12, '#35383e', 7);
      o += dome(396, 150, 500, col) + P(dome_(cx, 396, 150, 500), { fill: knit }) + P('M370 470 Q480 430 590 470', { fill: 'none', stroke: V, stroke_width: 5 });
      for (let k = 0; k < 9; k++) o += C(444 + k * 9, 440 - Math.abs(4 - k) * 2, 1.6, { fill: '#000', opacity: 0.6 });
      o += slab(322, 480, 316, 80, 28, '#fbfbfc', '#bdc2c8') + R(322, 538, 316, 22, 8, { fill: '#202226' }) + P('M338 510 H622', { stroke: V, stroke_width: 5, stroke_linecap: 'round' }) + P('M340 526 H620', { stroke: '#9aa0a8', stroke_width: 1.5, opacity: 0.6 });
    } else {
      o += P(`M370 500 Q356 400 376 330 Q420 300 480 300 Q540 300 584 330 Q604 400 590 500Z`, { fill: c.lg([[0, lt(col, 0.18)], [0.5, col], [1, dk(col, 0.1)]], 370, 300, 590, 500) }) + P(`M376 500 Q362 400 380 340 L584 340 Q600 400 586 500Z`, { fill: knit });
      o += P('M440 300 Q480 296 520 300 L516 380 Q480 392 444 380Z', { fill: c.lg([[0, '#e9ff7a'], [1, '#aedc1c']], 440, 300, 520, 390) });
      o += P('M376 345 Q480 372 584 345', { fill: 'none', stroke: '#0e0f11', stroke_width: 8, opacity: 0.8 }) + fold('M390 420 Q480 440 580 420', 8, 0.25, 6);
      o += slab(346, 480, 268, 80, 28, '#fbfbfc', '#bdc2c8') + R(346, 538, 268, 22, 8, { fill: '#202226' }) + P('M360 506 H600', { stroke: V, stroke_width: 5, stroke_linecap: 'round' });
    }
  } else if (kind === 'chelsea') {
    suedeFilters(c); const col = '#b07a4a';
    const shaft = toe ? `M388 510 Q384 360 392 200 Q480 186 568 200 Q576 360 572 510Z` : `M380 520 Q372 360 386 192 Q480 178 574 192 Q588 360 580 520Z`;
    const g = c.lg([[0, dk(col, 0.25)], [0.3, lt(col, 0.14)], [0.7, col], [1, dk(col, 0.35)]], 380, 0, 580, 0), sc = c.clip(shaft);
    o += P(shaft, { fill: '#000', opacity: 0.2, filter: 'url(#b4)', transform: 'translate(3,4)' }) + P(shaft, { fill: g }) + R(380, 150, 200, 420, 0, { fill: 'url(#sueD)', opacity: 0.5, clip_path: sc }) + R(380, 150, 200, 420, 0, { fill: 'url(#sueL)', opacity: 0.45, clip_path: sc });
    if (toe) {
      o += R(390, 196, 18, 240, 0, { fill: '#221e1c', opacity: 0.9, clip_path: sc }) + R(552, 196, 18, 240, 0, { fill: '#221e1c', opacity: 0.9, clip_path: sc });
      o += P(`M392 200 Q480 186 568 200`, { fill: 'none', stroke: '#6b4526', stroke_width: 3 });
      const tp = `M340 540 Q340 440 480 420 Q620 440 620 540Z`;
      o += P(tp, { fill: c.rg([[0, lt(col, 0.2)], [0.7, col], [1, dk(col, 0.3)]], 440, 460, 180) }) + R(340, 420, 280, 140, 0, { fill: 'url(#sueD)', opacity: 0.4, clip_path: c.clip(tp) });
      o += stitch('M356 500 Q480 450 604 500', '#d9b98d', 1.1, 0.8) + E(480, 470, 60, 8, { fill: '#fff', opacity: 0.15, filter: 'url(#b4)' });
      o += slab(334, 534, 292, 26, 12, '#4a3b30', '#1f1814');
    } else {
      o += P('M432 196 Q430 128 440 118 Q452 112 460 126 L466 196', { fill: 'none', stroke: '#8e5f36', stroke_width: 12, stroke_linecap: 'round' }) + P('M436 196 Q434 130 442 122', { fill: 'none', stroke: '#c79563', stroke_width: 3 });
      o += P('M392 200 Q480 186 568 200', { fill: 'none', stroke: '#6b4526', stroke_width: 3 });
      o += P('M480 200 L480 470', { stroke: '#000', stroke_width: 5, opacity: 0.2, filter: 'url(#b2)' }) + stitch('M474 206 L474 470', '#d9b98d', 1.1, 0.8) + stitch('M486 206 L486 470', '#d9b98d', 1.1, 0.8);
      o += R(372, 508, 216, 52, 6, { fill: c.lg([[0, '#6a4528'], [1, '#3a2412']], 0, 508, 0, 560) });
      for (let k = 0; k < 4; k++) o += L(372, 522 + k * 9, 588, 522 + k * 9, { stroke: k % 2 ? '#2a1a0d' : '#9b6c43', stroke_width: 1.2, opacity: 0.7 });
      o += R(372, 546, 216, 14, 0, { fill: '#1d1612' }) + R(372, 508, 216, 8, 0, { fill: '#000', opacity: 0.35, filter: 'url(#b2)' });
    }
  } else { // loafer
    const col = '#4a2a18';
    if (toe) {
      o += P('M396 520 Q396 430 440 408 L520 408 Q564 430 564 520Z', { fill: '#2b180d' });
      o += P(dome_(cx, 424, 152, 530), { fill: c.rg([[0, lt(col, 0.25)], [0.6, col], [1, dk(col, 0.4)]], 440, 460, 190) });
      o += stitch('M370 480 Q480 438 590 480', '#c9a074', 1.2, 0.9) + P('M370 490 Q480 446 590 490', { fill: 'none', stroke: '#000', stroke_width: 4, opacity: 0.2, filter: 'url(#b2)' });
      o += E(440, 450, 50, 7, { fill: '#fff', opacity: 0.5, filter: 'url(#b4)', transform: 'rotate(-14 440 450)' }) + E(530, 488, 40, 5, { fill: '#fff', opacity: 0.3, filter: 'url(#b4)' });
      o += slab(326, 536, 308, 24, 12, '#4a3326', '#17100b');
    } else {
      o += P('M372 540 Q362 460 374 420 Q400 394 480 392 Q560 394 586 420 Q598 460 588 540Z', { fill: c.lg([[0, lt(col, 0.1)], [0.4, lt(col, 0.2)], [1, dk(col, 0.35)]], 372, 0, 588, 0) });
      o += P('M376 424 Q400 404 480 402 Q560 404 584 424 Q480 436 376 424Z', { fill: '#1d0f07' }) + P('M376 422 Q400 402 480 400 Q560 402 584 422', { fill: 'none', stroke: lt(col, 0.2), stroke_width: 4 });
      o += P('M480 410 L480 530', { stroke: '#000', stroke_width: 4, opacity: 0.2, filter: 'url(#b2)' }) + stitch('M476 428 L476 528', '#c9a074', 1.1, 0.8) + stitch('M484 428 L484 528', '#c9a074', 1.1, 0.8);
      o += E(412, 470, 8, 40, { fill: '#fff', opacity: 0.3, filter: 'url(#b4)' }) + E(540, 460, 20, 5, { fill: '#fff', opacity: 0.4, filter: 'url(#b2)' });
      o += R(372, 530, 216, 30, 4, { fill: c.lg([[0, '#4a3326'], [1, '#17100b']], 0, 530, 0, 560) }) + R(372, 538, 216, 2, 0, { fill: '#d1a679', opacity: 0.5 });
    }
  }
  return o;
}

// ---------------------------------------------------------------- watches (top-down, 400 x 800, case centred on 200,400)
const WX = 200, WY = 400;
const DIG = { 0: 'M3 0 C0 0 0 2 0 5 C0 8 0 10 3 10 C6 10 6 8 6 5 C6 2 6 0 3 0Z', 1: 'M1.5 2 L3.5 0 L3.5 10', 2: 'M0.3 2.5 C0.5 0 5.5 -0.3 5.7 3 C5.7 5.5 1 7.5 0.2 10 L6 10', 3: 'M0.5 1 C2 -0.5 5.8 0 5.6 3 C5.4 5 3 4.8 2.6 5 C5.8 5 6.2 6.5 5.8 8 C5 10.5 1.5 10.5 0.2 8.5', 4: 'M4.5 10 L4.5 0 L0 7 L6.5 7', 5: 'M5.6 0 L1 0 L0.6 4.5 C3 3.5 6 4 5.9 7 C5.8 10 2 10.5 0.2 8.5', 6: 'M5 1 C2 -0.5 0.3 2 0.3 6 C0.3 10.5 5.8 10.5 5.8 7 C5.8 4 1 3.5 0.4 6.5', 7: 'M0 0 L6 0 L2.5 10', 8: 'M3 5 C0 4.5 0.3 0 3 0 C5.7 0 6 4.5 3 5 C0 5.5 -0.2 10 3 10 C6 10 6.2 5.5 3 5', 9: 'M1 9 C4 10.5 5.7 8 5.7 4 C5.7 -0.5 0.2 -0.5 0.2 3 C0.2 6 5 6.5 5.6 3.5' };
// numeral string centred at (x,y), digit height h
function num(str, x, y, h, col, sw, rot = 0) {
  const s = h / 10, gw = 6 * s, gap = 2.4 * s, tw = str.length * gw + (str.length - 1) * gap; let o = '';
  [...str].forEach((ch, k) => { const gx = -tw / 2 + k * (gw + gap); o += P(DIG[ch], { fill: 'none', stroke: col, stroke_width: sw / s, stroke_linecap: 'round', stroke_linejoin: 'round', transform: `translate(${r1(gx)},${r1(-h / 2)}) scale(${r1(s * 1000) / 1000})` }); });
  return G(o, { transform: `translate(${r1(x)},${r1(y)}) rotate(${rot})` });
}
const pol = (a, r, cx = WX, cy = WY) => [cx + r * Math.sin(a * Math.PI / 180), cy - r * Math.cos(a * Math.PI / 180)];
const STEEL = (c, x1, x2, d = 0) => c.lg([[0, dk('#868c94', d)], [0.2, dk('#f6f8fa', d)], [0.45, dk('#b6bbc2', d)], [0.7, dk('#eef0f3', d)], [1, dk('#737980', d)]], x1, 0, x2, 0);
const vgrad = (c, y1, y2, top, bot) => c.lg([[0, top], [1, bot]], 0, y1, 0, y2);
function strip(yN, yF, hN, hF, r = 10, cx = WX) {
  const s = Math.sign(yF - yN), a = cx - hN, b = cx + hN, a2 = cx - hF, b2 = cx + hF, e = yF - s * r;
  return `M${a} ${yN} L${a2} ${e} Q${a2} ${yF} ${a2 + r} ${yF} L${b2 - r} ${yF} Q${b2} ${yF} ${b2} ${e} L${b} ${yN}Z`;
}
const lerp = (a, b, t) => a + (b - a) * t;
function bracelet(c, yN, yF, hN, hF, inner) {
  const s = Math.sign(yF - yN), len = Math.abs(yF - yN), n = Math.floor(len / 36); let o = '';
  const tp = strip(yN, yF, hN, hF, 14);
  o += P(tp, { fill: '#000', opacity: 0.3, filter: 'url(#b4)', transform: 'translate(4,6)' }) + P(tp, { fill: '#9aa0a8' });
  for (let k = 0; k < n; k++) {
    const ya = yN + s * k * 36, yb = ya + s * 34, t = (k * 36 + 17) / len, hw = lerp(hN, hF, t), y0 = Math.min(ya, yb), last = k === n - 1;
    const ci = hw * 0.27, d = inner ? 0.12 : 0;
    const links = inner ? [[-hw + 1, hw - 1]] : [[-hw + 1, -ci - 1.5], [-ci, ci], [ci + 1.5, hw - 1]];
    for (const [l, rr] of links) {
      o += R(WX + l, y0, rr - l, 34, last ? 6 : 2.5, { fill: STEEL(c, WX + l, WX + rr, d) });
      o += R(WX + l, y0, rr - l, 34, last ? 6 : 2.5, { fill: c.lg([[0, '#fff', 0.5], [0.12, '#fff', 0.0], [0.8, '#000', 0.0], [1, '#000', 0.3]], 0, y0, 0, y0 + 34) });
      if (!inner) o += R(WX + l + 2, y0 + 5, rr - l - 4, 24, 3, { fill: 'none', stroke: '#fff', stroke_width: 1, opacity: 0.25 });
      for (let q = 0; q < 6; q++) o += L(WX + l + 3, y0 + 4 + q * 5.5, WX + rr - 3, y0 + 4 + q * 5.5, { stroke: '#fff', stroke_width: 0.6, opacity: 0.1 });
    }
  }
  return o;
}
function leather(c, yN, yF, hN, hF, col, inner, buckle) {
  const body = strip(yN, yF, hN, hF, buckle ? 6 : 26), cl = c.clip(body), s = Math.sign(yF - yN);
  const base = inner ? '#c3a07a' : col; let o = P(body, { fill: '#000', opacity: 0.3, filter: 'url(#b4)', transform: 'translate(4,6)' }) + P(body, { fill: base });
  let i = R(WX - 80, Math.min(yN, yF) - 4, 160, 330, 0, { fill: c.lg([[0, '#000', 0.34], [0.12, '#000', 0.05], [0.3, '#fff', 0.2], [0.6, '#fff', 0.02], [0.9, '#000', 0.2], [1, '#000', 0.4]], WX - 62, 0, WX + 62, 0) });
  i += R(WX - 80, Math.min(yN, yF) - 4, 160, 330, 0, { fill: c.pat(4, 4, '<circle cx="1" cy="1" r="0.6" fill="#000" opacity="0.35"/><circle cx="3" cy="3" r="0.5" fill="#fff" opacity="0.2"/>'), opacity: 0.6 });
  i += R(WX - 80, Math.min(yN, yF) - 4, 160, 330, 0, { fill: c.lg([[0, '#000', 0.35], [0.15, '#000', 0], [1, '#000', 0]], 0, yN, 0, yN + s * 50) });
  const line = (dx) => `M${WX + dx * hN} ${yN} L${WX + dx * hF} ${yF}`;
  if (!inner) i += stitch(offsX(line(-1), 8), lt(col, 0.55), 1.5, 0.95, '6 4') + stitch(offsX(line(1), -8), lt(col, 0.55), 1.5, 0.95, '6 4');
  i += P(line(-1), { stroke: '#000', stroke_width: 3, opacity: 0.2, filter: 'url(#b1)', fill: 'none' }) + P(line(1), { stroke: '#000', stroke_width: 3, opacity: 0.2, filter: 'url(#b1)', fill: 'none' });
  if (!buckle) for (let k = 0; k < 5; k++) { const y = yF - s * (56 + k * 26); i += C(WX + 0.7, y + 1.5, 5.6, { fill: '#fff', opacity: inner ? 0.0 : 0.25 }) + C(WX, y, 5.2, { fill: '#17100b', opacity: 0.9 }) + C(WX, y - 1, 3.8, { fill: '#000', opacity: 0.5 }); }
  o += G(i, { clip_path: cl }) + P(body, { fill: 'none', stroke: dk(base, 0.5), stroke_width: 0.8, opacity: 0.6 });
  if (buckle) { // steel buckle frame
    const by = yF + 2, bw = hF + 6, g = STEEL(c, WX - bw, WX + bw);
    o += R(WX - bw + 2, by - 8, bw * 2, 34, 8, { fill: '#000', opacity: 0.3, filter: 'url(#b2)' }) + R(WX - bw, by - 12, bw * 2, 34, 8, { fill: g }) + R(WX - bw + 9, by - 3, bw * 2 - 18, 16, 3, { fill: '#2b2f34' }) + R(WX - bw + 9, by - 3, bw * 2 - 18, 3, 1, { fill: '#000', opacity: 0.5 }) + R(WX - bw + 4, by - 11, bw * 2 - 8, 3, 1.5, { fill: '#fff', opacity: 0.7 });
    o += R(WX - 3, by - 6, 6, 40, 3, { fill: STEEL(c, WX - 3, WX + 3) });
  }
  return o;
}
const offsX = (d, dx) => d.replace(/M(-?\d+\.?\d*) /, (m, a) => `M${r1(parseFloat(a) + dx)} `).replace(/L(-?\d+\.?\d*) /, (m, a) => `L${r1(parseFloat(a) + dx)} `);
function canvasStrap(c, yN, yF, hN, hF, col, inner, buckle) {
  let o = leather(c, yN, yF, hN, hF, inner ? lt(col, 0.2) : col, false, buckle);
  const body = strip(yN, yF, hN, hF, buckle ? 6 : 26), cl = c.clip(body);
  const weave = c.pat(5, 5, '<rect width="5" height="2" fill="#000" opacity="0.18"/><rect y="2.5" width="2" height="2.5" fill="#fff" opacity="0.14"/>');
  return o + G(R(WX - 80, Math.min(yN, yF), 160, 260, 0, { fill: weave }), { clip_path: cl });
}
function sportBand(c, yN, yF, hN, hF, col, inner) {
  const body = strip(yN, yF, hN, hF, 30), cl = c.clip(body), s = Math.sign(yF - yN);
  let o = P(body, { fill: '#000', opacity: 0.3, filter: 'url(#b4)', transform: 'translate(4,6)' }) + P(body, { fill: inner ? lt(col, 0.12) : col });
  let i = R(WX - 90, Math.min(yN, yF), 180, 280, 0, { fill: c.lg([[0, '#000', 0.4], [0.15, '#000', 0.05], [0.32, '#fff', 0.22], [0.6, '#fff', 0.02], [0.9, '#000', 0.25], [1, '#000', 0.45]], WX - 68, 0, WX + 68, 0) });
  i += R(WX - 90, Math.min(yN, yF), 180, 280, 0, { fill: c.lg([[0, '#000', 0.4], [0.2, '#000', 0]], 0, yN, 0, yN + s * 40) });
  if (yF > yN) for (let k = 0; k < 7; k++) { const y = yF - 50 - k * 28; i += C(WX, y + 1.2, 6, { fill: '#fff', opacity: 0.15 }) + C(WX, y, 5.5, { fill: '#05070d', opacity: 0.85 }) + C(WX - 1, y - 1.2, 3.8, { fill: '#000', opacity: 0.6 }); }
  else i += R(WX - hF + 6, yF + 36, hF * 2 - 12, 18, 9, { fill: dk(col, 0.25), opacity: 0.8 }) + R(WX - hF + 8, yF + 38, hF * 2 - 16, 4, 2, { fill: '#fff', opacity: 0.2 });
  return o + G(i, { clip_path: cl });
}
function lugs(c, hw, r, col = null, w = 20) {
  let o = '';
  for (const sx of [-1, 1]) for (const sy of [-1, 1]) {
    const x = WX + sx * (hw + 8) - w / 2, y = sy < 0 ? WY - r - 22 : WY + r - 20;
    o += R(x + 2, y + 6, w, 42, 8, { fill: '#000', opacity: 0.3, filter: 'url(#b2)' }) + R(x, y, w, 42, 8, { fill: col || STEEL(c, x, x + w) }) + R(x + 3, y + 4, 4, 34, 2, { fill: '#fff', opacity: 0.4 });
  }
  return o;
}
function crown(c, r, y = WY, h = 28, col = null) {
  const x = WX + r - 6, g = col || c.lg([[0, '#f3f5f7'], [0.5, '#a3a9b0'], [1, '#6a7078']], 0, y - h / 2, 0, y + h / 2);
  let o = R(x + 1, y - h / 2 + 3, 26, h, 5, { fill: '#000', opacity: 0.3, filter: 'url(#b2)' }) + R(x, y - h / 2, 24, h, 5, { fill: g });
  for (let k = 0; k < 6; k++) o += L(x + 5 + k * 3.2, y - h / 2 + 1, x + 5 + k * 3.2, y + h / 2 - 1, { stroke: '#000', stroke_width: 1, opacity: 0.35 });
  return o;
}
function caseShadow(r) { return C(WX + 4, WY + 8, r + 3, { fill: '#000', opacity: 0.32, filter: 'url(#b8)' }); }
function glare(c, r) {
  const cl = c.clip(`M${WX - r} ${WY} A${r} ${r} 0 1 0 ${WX + r} ${WY} A${r} ${r} 0 1 0 ${WX - r} ${WY}Z`);
  return G(P(`M${WX - r} ${WY - r} L${WX + r * 0.1} ${WY - r} L${WX - r * 0.7} ${WY + r * 0.5} L${WX - r} ${WY + r * 0.3}Z`, { fill: c.lg([[0, '#fff', 0.3], [1, '#fff', 0.0]], WX - r, WY - r, WX, WY), filter: 'url(#b2)' }), { clip_path: cl });
}
function hands(c, o) { // 10:10, with seconds
  const h = (ang, len, tail, w, fill, edge) => G(P(`M${WX} ${WY + tail} L${WX - w} ${WY + tail * 0.2} L${WX - w * 0.7} ${WY - len * 0.82} L${WX} ${WY - len} L${WX + w * 0.7} ${WY - len * 0.82} L${WX + w} ${WY + tail * 0.2}Z`, { fill, stroke: edge, stroke_width: 1.2 }) + (o.lume ? P(`M${WX} ${WY - 10} L${WX - w * 0.45} ${WY - 18} L${WX - w * 0.35} ${WY - len * 0.8} L${WX} ${WY - len * 0.9} L${WX + w * 0.35} ${WY - len * 0.8} L${WX + w * 0.45} ${WY - 18}Z`, { fill: o.lume }) : ''), { transform: `rotate(${ang} ${WX} ${WY})` });
  const sh = (a) => G(h(a, o.hl, 14, o.w + 0.5, o.fill, o.edge), { filter: 'url(#b2)', opacity: 0.35, transform: 'translate(3,4)' });
  const sec = G(L(WX, WY + 28, WX, WY - o.r * 0.9, { stroke: o.sec, stroke_width: 1.6 }) + C(WX, WY - o.r * 0.7, 3, { fill: o.sec }), { transform: `rotate(40 ${WX} ${WY})` });
  return sh(305) + h(305, o.hl * 0.62, 14, o.w + 2, o.fill, o.edge) + sh(60) + h(60, o.hl, 14, o.w, o.fill, o.edge) + sec +
    C(WX, WY, 7, { fill: c.rg([[0, '#fff'], [0.5, o.cap || '#c8ccd2'], [1, '#6a7078']], WX - 2, WY - 2, 8) }) + C(WX, WY, 2.6, { fill: '#2b2f34' });
}
function ticks(r1_, r2, n, w, col, skip = 0, op = 1) {
  let o = '';
  for (let k = 0; k < n; k++) { if (skip && k % skip === 0) continue; const a = (360 / n) * k, [x1, y1] = pol(a, r1_), [x2, y2] = pol(a, r2); o += L(x1, y1, x2, y2, { stroke: col, stroke_width: w, opacity: op, stroke_linecap: 'butt' }); }
  return o;
}
function backCase(c, r, o = {}) {
  const cl = o.col || null;
  let s = C(WX, WY, r, { fill: c.lg([[0, '#f4f6f8'], [0.3, '#aeb3ba'], [0.55, '#e9ecef'], [1, '#777d85']], WX - r, WY - r, WX + r, WY + r) });
  s += C(WX, WY, r - 8, { fill: 'none', stroke: '#fff', stroke_width: 1.4, opacity: 0.6 }) + C(WX, WY, r - 10, { fill: 'none', stroke: '#000', stroke_width: 1, opacity: 0.25 });
  for (const rr of [r - 22, r - 34, r - 46, r - 58, r - 70]) s += C(WX, WY, rr, { fill: 'none', stroke: '#000', stroke_width: 1, opacity: 0.2 }) + C(WX, WY, rr + 1.2, { fill: 'none', stroke: '#fff', stroke_width: 1, opacity: 0.35 });
  for (let k = 0; k < 8; k++) { const [x, y] = pol(k * 45 + 22.5, r - 16); s += C(x, y, 3.6, { fill: '#000', opacity: 0.25 }) + C(x, y, 2.8, { fill: c.rg([[0, '#fff'], [1, '#7c828a']], x - 1, y - 1, 4) }); }
  s += C(WX, WY, r - 76, { fill: c.rg([[0, '#2d3a4a'], [0.7, '#10161e'], [1, '#05080c']], WX - 12, WY - 12, 60) });
  s += P(`M${WX - 28} ${WY - 18} A34 34 0 0 1 ${WX + 10} ${WY - 32}`, { fill: 'none', stroke: '#fff', stroke_width: 3, opacity: 0.35, stroke_linecap: 'round' });
  const brushed = c.pat(3, 3, '<path d="M0 1.5 H3" stroke="#000" stroke-width="0.4" opacity="0.18"/>');
  s += C(WX, WY, r, { fill: brushed, opacity: 0.5 });
  return s;
}

// ---- the five watches
const WATCHES = {
  'watch-diver': { strap: 'bracelet', r: 114 },
  'watch-dress': { strap: 'leather', r: 106, col: '#6b4423' },
  'watch-field': { strap: 'canvas', r: 112, col: '#5d6340' },
  'watch-smart': { strap: 'sport', r: 0, col: '#1c2742' },
  'watch-chrono': { strap: 'bracelet', r: 114 },
};
function straps(c, id, inner) {
  const w = WATCHES[id], hN = id === 'watch-smart' ? 62 : id === 'watch-dress' ? 46 : 58, hF = id === 'watch-smart' ? 58 : id === 'watch-dress' ? 38 : 50;
  const top = id === 'watch-smart' ? 270 : WY - w.r + 10, bot = id === 'watch-smart' ? 530 : WY + w.r - 10, yt = 44, yb = 756;
  if (w.strap === 'bracelet') return bracelet(c, top, yt + 8, hN, hF, inner) + bracelet(c, bot, yb - 8, hN, hF, inner);
  if (w.strap === 'leather') return leather(c, top, yt + 16, hN, hF, w.col, inner, true) + leather(c, bot, yb, hN, hF, w.col, inner, false);
  if (w.strap === 'canvas') return canvasStrap(c, top, yt + 14, hN, hF, w.col, inner, true) + canvasStrap(c, bot, yb, hN, hF, w.col, inner, false);
  return sportBand(c, top, yt, hN, hF, w.col, inner) + sportBand(c, bot, yb, hN, hF, w.col, inner);
}

function frontDiver(c) {
  const r = 114; let o = caseShadow(r) + crown(c, r) + lugs(c, 58, r);
  o += C(WX, WY, r, { fill: c.lg([[0, '#f4f6f8'], [0.35, '#a4aab1'], [0.6, '#eceff2'], [1, '#6f757d']], WX - r, WY - r, WX + r, WY + r) });
  for (let k = 0; k < 120; k++) { const [x1, y1] = pol(k * 3, r), [x2, y2] = pol(k * 3, r - 4); o += L(x1, y1, x2, y2, { stroke: '#000', stroke_width: 1.2, opacity: 0.3 }); }
  o += C(WX, WY, r - 6, { fill: c.rg([[0, '#2a2c30'], [0.8, '#101114'], [1, '#050506']], WX - 30, WY - 40, 120) });
  o += C(WX, WY, r - 6, { fill: 'none', stroke: '#fff', stroke_width: 1.2, opacity: 0.35 });
  o += ticks(r - 8, r - 14, 60, 1.4, '#f1f1ec') + ticks(r - 8, r - 20, 12, 3, '#f1f1ec') + ticks(r - 8, r - 17, 60, 0, '#fff', 0) ;
  for (const a of [90, 180, 270, 150, 210, 240, 120, 60, 30, 330, 300]) { const [x, y] = pol(a, r - 14); o += C(x, y, 2.2, { fill: '#f1f1ec', opacity: a % 30 ? 1 : 0 }); }
  o += P(`M${WX - 8} ${WY - r + 8} L${WX + 8} ${WY - r + 8} L${WX} ${WY - r + 22}Z`, { fill: '#dff7d0' }) + C(WX, WY - r + 15, 0.1, {});
  o += C(WX, WY, 84, { fill: c.rg([[0, '#1c1d21'], [1, '#000']], WX - 20, WY - 28, 100), stroke: '#8d949b', stroke_width: 2 });
  // sunburst-free matte dial: markers
  for (let k = 0; k < 12; k++) { if (k === 0) continue; const [x, y] = pol(k * 30, 68); const big = k % 3 === 0;
    o += big ? G(R(WX - 4, WY - 76, 8, 22, 2, { fill: '#e9f3e1', stroke: '#9aa093', stroke_width: 1.2 }), { transform: `rotate(${k * 30} ${WX} ${WY})` }) : C(x, y, 5.5, { fill: '#e9f3e1', stroke: '#9aa093', stroke_width: 1.2 }); }
  o += P(`M${WX - 9} ${WY - 54} L${WX + 9} ${WY - 54} L${WX} ${WY - 76}Z`, { fill: '#e9f3e1', stroke: '#9aa093', stroke_width: 1.2 });
  o += R(WX + 36, WY - 8, 24, 16, 2, { fill: '#f3f3ef', stroke: '#8d949b', stroke_width: 1.5 }) + R(WX + 38, WY - 6, 20, 5, 1, { fill: '#000', opacity: 0.18 }) + R(WX + 38, WY - 6, 20, 12, 0, { fill: 'none' });
  o += hands(c, { hl: 66, w: 5.4, fill: c.lg([[0, '#f6f7f8'], [1, '#aeb4ba']], WX - 5, 0, WX + 5, 0), edge: '#6a7078', lume: '#dcf5cc', r: 80, sec: '#e9ece9' });
  return o + glare(c, 84);
}
function frontDress(c) {
  const r = 106; let o = caseShadow(r) + crown(c, r, WY, 24) + lugs(c, 46, r, null, 16);
  o += C(WX, WY, r, { fill: c.lg([[0, '#f7f9fb'], [0.4, '#b0b6bd'], [0.65, '#f0f2f5'], [1, '#80868e']], WX - r, WY - r, WX + r, WY + r) });
  o += C(WX, WY, r - 9, { fill: 'none', stroke: '#fff', stroke_width: 2, opacity: 0.7 }) + C(WX, WY, r - 12, { fill: c.lg([[0, '#8a9098'], [1, '#d9dde1']], WX - r, WY - r, WX + r, WY + r) });
  o += C(WX, WY, 94, { fill: c.rg([[0, '#f8f1dd'], [0.7, '#ece1c4'], [1, '#d6c7a2']], WX - 24, WY - 30, 120) });
  o += C(WX, WY, 94, { fill: 'none', stroke: '#000', stroke_width: 5, opacity: 0.12, filter: 'url(#b2)' });
  o += ticks(86, 91, 60, 0.9, '#5a4a38', 5, 0.8);
  for (let k = 0; k < 12; k++) o += G(R(WX - (k % 3 ? 1.7 : 2.6), WY - 84, k % 3 ? 3.4 : 5.2, k % 3 ? 14 : 20, 1, { fill: c.lg([[0, '#fff'], [1, '#8b9199']], WX - 3, 0, WX + 3, 0), stroke: '#6a7078', stroke_width: 0.6 }), { transform: `rotate(${k * 30} ${WX} ${WY})` });
  o += hands(c, { hl: 72, w: 3.4, fill: '#2a3140', edge: '#10141c', r: 80, sec: '#8a6a3a', cap: '#c8ccd2' });
  return o + glare(c, 94);
}
function frontField(c) {
  const r = 112; let o = caseShadow(r) + crown(c, r) + lugs(c, 56, r, c.lg([[0, '#8a9097'], [0.5, '#4d5258'], [1, '#2f3338']], 0, 0, 40, 0));
  const matte = (a, b) => c.lg([[0, a], [1, b]], WX - r, WY - r, WX + r, WY + r);
  o += C(WX, WY, r, { fill: matte('#aab0b7', '#3d4247') }) + C(WX, WY, r - 8, { fill: matte('#6d737a', '#2c3034') });
  o += C(WX, WY, r - 10, { fill: 'none', stroke: '#fff', stroke_width: 1, opacity: 0.3 });
  o += C(WX, WY, 100, { fill: c.rg([[0, '#17181b'], [1, '#050506']], WX - 20, WY - 30, 120) });
  o += ticks(96, 100, 60, 1, '#fff', 0, 0.7);
  for (let k = 1; k <= 12; k++) { const [x, y] = pol(k * 30, 74); o += num(String(k), x, y, 22, '#f4f4ef', 3.6); }
  for (let k = 1; k <= 12; k++) { const [x, y] = pol(k * 30, 42); if (k % 2 === 0) o += num(String(k + 12), x, y, 8, '#c9ccd0', 1.2); else o += C(x, y, 1.4, { fill: '#c9ccd0' }); }
  o += hands(c, { hl: 62, w: 5.2, fill: '#f1f1ec', edge: '#7a7f85', r: 80, sec: '#e8d54a', cap: '#d9dde1' });
  return o + glare(c, 100);
}
function frontChrono(c) {
  const r = 114; let o = caseShadow(r) + crown(c, r, WY, 28);
  for (const a of [-32, 32]) o += G(R(WX + r - 4, WY - 8, 20, 16, 3, { fill: c.lg([[0, '#f3f5f7'], [1, '#7d838b']], 0, WY - 8, 0, WY + 8) }) + R(WX + r + 12, WY - 6, 8, 12, 2, { fill: '#aeb3ba' }), { transform: `rotate(${a} ${WX} ${WY})` });
  o += lugs(c, 58, r);
  o += C(WX, WY, r, { fill: c.lg([[0, '#f4f6f8'], [0.35, '#a4aab1'], [0.6, '#eceff2'], [1, '#6f757d']], WX - r, WY - r, WX + r, WY + r) });
  o += C(WX, WY, r - 7, { fill: c.lg([[0, '#dfe3e7'], [1, '#8d939b']], WX - r, WY - r, WX + r, WY + r) });
  o += ticks(r - 8, r - 16, 120, 1, '#2b2f34', 0, 0.75) + ticks(r - 8, r - 20, 12, 2.4, '#2b2f34');
  o += C(WX, WY, 90, { fill: 'none', stroke: '#fff', stroke_width: 1.5, opacity: 0.7 }) + C(WX, WY, 91, { fill: 'none', stroke: '#000', stroke_width: 1, opacity: 0.3 });
  o += C(WX, WY, 88, { fill: c.rg([[0, '#3a5fa0'], [0.55, '#1c3a73'], [1, '#0a1a3a']], WX - 24, WY - 30, 120) });
  const rays = c.pat(8, 8, '<path d="M0 0 L8 8" stroke="#fff" stroke-width="0.4" opacity="0.1"/>'); // fine texture
  let rr = ''; for (let k = 0; k < 90; k++) { const [x1, y1] = pol(k * 4, 6), [x2, y2] = pol(k * 4, 88); rr += L(x1, y1, x2, y2, { stroke: '#fff', stroke_width: 0.7, opacity: 0.05 + 0.07 * Math.abs(Math.sin(k * 0.7)) }); }
  o += G(rr, { clip_path: c.clip(`M${WX - 88} ${WY} A88 88 0 1 0 ${WX + 88} ${WY} A88 88 0 1 0 ${WX - 88} ${WY}Z`) });
  o += ticks(80, 86, 60, 0.9, '#e7ebf2', 0, 0.8);
  for (let k = 0; k < 12; k++) { if (k % 3 === 0) continue; o += G(R(WX - 2, WY - 80, 4, 14, 1, { fill: '#eef1f5', stroke: '#8d939b', stroke_width: 0.5 }), { transform: `rotate(${k * 30} ${WX} ${WY})` }); }
  for (const [sx, sy] of [[WX - 44, WY], [WX + 44, WY], [WX, WY + 46]]) {
    o += C(sx, sy, 25, { fill: '#0a1a3a', stroke: '#c9ced4', stroke_width: 1.6 }) + C(sx, sy, 25, { fill: 'none', stroke: '#000', stroke_width: 5, opacity: 0.25, filter: 'url(#b2)' }) + ticks2(sx, sy, 20, 24, 12, '#e7ebf2');
    o += G(L(sx, sy, sx, sy - 17, { stroke: '#e7ebf2', stroke_width: 1.6, stroke_linecap: 'round' }) + C(sx, sy, 2.2, { fill: '#e7ebf2' }), { transform: `rotate(${sx < WX ? 300 : sx > WX ? 60 : 180} ${sx} ${sy})` });
  }
  o += hands(c, { hl: 68, w: 4.6, fill: c.lg([[0, '#f7f8f9'], [1, '#b0b6bc']], WX - 5, 0, WX + 5, 0), edge: '#6a7078', lume: '#e8f0ff', r: 80, sec: '#e9ece9' });
  return o + glare(c, 88);
}
function ticks2(cx, cy, r1_, r2, n, col) { let o = ''; for (let k = 0; k < n; k++) { const [x1, y1] = pol(k * 360 / n, r1_, cx, cy), [x2, y2] = pol(k * 360 / n, r2, cx, cy); o += L(x1, y1, x2, y2, { stroke: col, stroke_width: 1, opacity: 0.8 }); } return o; }
function arc(cx, cy, r, f, col, w) {
  const a = f * 359.9, [x1, y1] = pol(0, r, cx, cy), [x2, y2] = pol(a, r, cx, cy);
  return P(`M${r1(x1)} ${r1(y1)} A${r} ${r} 0 ${a > 180 ? 1 : 0} 1 ${r1(x2)} ${r1(y2)}`, { fill: 'none', stroke: col, stroke_width: w, stroke_linecap: 'round' });
}
function smartBody(c, back) {
  const w = 210, h = 250, x = WX - w / 2, y = WY - h / 2; let o = '';
  const rr = 58, rrect = (x_, y_, w_, h_, r_) => R(x_, y_, w_, h_, r_);
  o += R(x + 6, y + 12, w, h, rr, { fill: '#000', opacity: 0.35, filter: 'url(#b8)' });
  // button + crown on the right
  o += R(x + w - 6, y + 52, 22, 54, 9, { fill: c.lg([[0, '#e4e7ea'], [1, '#7e848b']], 0, y + 52, 0, y + 106) }) + R(x + w + 6, WY - 54 + 8, 6, 18, 3, { fill: '#000', opacity: 0.0 });
  o += R(x + w - 4, y + 150, 14, 50, 6, { fill: c.lg([[0, '#d9dde1'], [1, '#70767d']], 0, y + 150, 0, y + 200) }) + R(x + w - 6, y + 150, 5, 50, 2, { fill: '#000', opacity: 0.25 });
  for (let k = 0; k < 7; k++) o += L(x + w + 2 + (k % 2) * 4, y + 56 + k * 7, x + w + 14, y + 56 + k * 7, { stroke: '#000', stroke_width: 1, opacity: 0.25 });
  o += R(x, y, w, h, rr, { fill: c.lg([[0, '#f1f3f5'], [0.4, '#b9bec4'], [0.7, '#e6e9ec'], [1, '#7a8087']], x, y, x + w, y + h) });
  o += R(x + 5, y + 5, w - 10, h - 10, rr - 5, { fill: 'none', stroke: '#fff', stroke_width: 1.3, opacity: 0.6 });
  if (back) {
    const wc = '#15181d';
    o += R(x + 12, y + 12, w - 24, h - 24, rr - 12, { fill: c.rg([[0, '#2a3038'], [1, '#0d0f12']], WX - 20, WY - 40, 160) });
    o += C(WX, WY, 64, { fill: 'none', stroke: '#454c55', stroke_width: 2 }) + C(WX, WY, 50, { fill: '#0a0c0f', stroke: '#3b424a', stroke_width: 1.5 });
    for (const [dx, dy] of [[-22, -22], [22, -22], [-22, 22], [22, 22]]) o += C(WX + dx, WY + dy, 13, { fill: c.rg([[0, '#30531f'], [1, '#07100a']], WX + dx - 4, WY + dy - 4, 16), stroke: '#555d66', stroke_width: 1.2 }) + C(WX + dx - 3, WY + dy - 4, 3, { fill: '#fff', opacity: 0.35 });
    o += C(WX, WY, 10, { fill: '#1b2128', stroke: '#555d66', stroke_width: 1 });
    o += P(`M${x + 40} ${y + 24} L${x + w - 40} ${y + 24}`, { stroke: '#fff', stroke_width: 2, opacity: 0.12, stroke_linecap: 'round' });
    return o;
  }
  const gx = x + 12, gy = y + 12, gw = w - 24, gh = h - 24;
  o += R(gx, gy, gw, gh, rr - 12, { fill: c.lg([[0, '#1b1d22'], [1, '#050506']], gx, gy, gx + gw, gy + gh) });
  // activity rings + time
  o += num('10:09', WX, WY - 76, 24, '#f4f4f4', 3.4);
  for (const [r_, f, col] of [[68, 0.8, '#ff2d55'], [50, 0.62, '#a4ff00'], [32, 0.88, '#00e5ff']]) o += C(WX, WY + 20, r_, { fill: 'none', stroke: col, stroke_width: 13, opacity: 0.2 }) + arc(WX, WY + 20, r_, f, col, 13);
  o += R(gx, gy, gw, gh, rr - 12, { fill: 'none', stroke: '#000', stroke_width: 1.5 });
  o += P(`M${gx + 20} ${gy + 6} L${gx + gw - 30} ${gy + 6} L${gx + 6} ${gy + 120} L${gx + 6} ${gy + 40}Z`, { fill: c.lg([[0, '#fff', 0.2], [1, '#fff', 0]], gx, gy, gx + 80, gy + 120), opacity: 0.9, clip_path: c.clip(`M${gx + rr - 12} ${gy} H${gx + gw - rr + 12} Q${gx + gw} ${gy} ${gx + gw} ${gy + rr - 12} V${gy + gh - rr + 12} Q${gx + gw} ${gy + gh} ${gx + gw - rr + 12} ${gy + gh} H${gx + rr - 12} Q${gx} ${gy + gh} ${gx} ${gy + gh - rr + 12} V${gy + rr - 12} Q${gx} ${gy} ${gx + rr - 12} ${gy}Z`) });
  return o;
}

function watchFront(id, back) {
  const c = new Ctx(400, 800, back); let o = '';
  const w = WATCHES[id];
  o += straps(c, id, back);
  if (id === 'watch-smart') return c.svg(o + smartBody(c, back));
  if (back) { // crown/pushers poke out from the underside, then the case back
    o += caseShadow(w.r) + crown(c, w.r, WY, 26) + (id === 'watch-chrono' ? [-32, 32].map((a) => G(R(WX + w.r - 4, WY - 8, 20, 16, 3, { fill: '#9aa0a7' }), { transform: `rotate(${a} ${WX} ${WY})` })).join('') : '') + lugs(c, id === 'watch-dress' ? 46 : id === 'watch-smart' ? 60 : 58, w.r, id === 'watch-field' ? c.lg([[0, '#8a9097'], [1, '#2f3338']], 0, 0, 40, 0) : null);
    return c.svg(o + backCase(c, w.r - (id === 'watch-dress' ? 6 : 0)));
  }
  const fn = { 'watch-diver': frontDiver, 'watch-dress': frontDress, 'watch-field': frontField, 'watch-chrono': frontChrono }[id];
  return c.svg(o + fn(c));
}

function watchSide(id) {
  const c = new Ctx(400, 800), w = WATCHES[id], smart = id === 'watch-smart';
  const half = smart ? 125 : w.r, cw = smart ? 58 : id === 'watch-dress' ? 52 : id === 'watch-diver' ? 72 : 66;
  const x0 = WX - cw / 2 - 4, y0 = WY - half, hh = half * 2;
  let o = '';
  // strap edge-on
  const t = w.strap === 'bracelet' ? 13 : w.strap === 'leather' ? 8 : w.strap === 'canvas' ? 7 : 12, sx = WX + 6;
  const col = w.strap === 'bracelet' ? null : w.col;
  for (const [a, b] of [[44, y0 + 10], [WY + half - 10, 756]]) {
    const ya = Math.min(a, b), hgt = Math.abs(b - a), g = col ? c.lg([[0, dk(col, 0.35)], [0.4, lt(col, 0.1)], [1, dk(col, 0.4)]], sx - t / 2, 0, sx + t / 2, 0) : STEEL(c, sx - t / 2, sx + t / 2);
    o += R(sx - t / 2 + 3, ya + 4, t, hgt, 3, { fill: '#000', opacity: 0.25, filter: 'url(#b2)' }) + R(sx - t / 2, ya, t, hgt, col ? 3 : 4, { fill: g });
    if (w.strap === 'bracelet') for (let y = ya; y < ya + hgt; y += 36) o += L(sx - t / 2, y, sx + t / 2, y, { stroke: '#000', stroke_width: 1.2, opacity: 0.45 });
    else if (w.strap === 'leather') o += L(sx - 1, ya + 4, sx - 1, ya + hgt - 4, { stroke: lt(col, 0.5), stroke_width: 1, stroke_dasharray: '5 4', opacity: 0.7 });
    else if (w.strap === 'canvas') o += R(sx - t / 2, ya, t, hgt, 3, { fill: c.pat(3, 3, '<rect width="3" height="1.2" fill="#000" opacity="0.2"/>') });
    else o += R(sx - t / 2 + 2, ya + 3, 2.2, hgt - 6, 1, { fill: '#fff', opacity: 0.3 });
  }
  // case band
  o += R(x0 + 4, y0 + 8, cw, hh, 22, { fill: '#000', opacity: 0.3, filter: 'url(#b8)' });
  const body = smart ? R(x0, y0, cw, hh, 24, {}) : R(x0, y0, cw, hh, 28, {});
  const midG = smart ? c.lg([[0, '#8a9097'], [0.3, '#f1f3f5'], [0.55, '#b9bec4'], [1, '#6e747b']], x0, 0, x0 + cw, 0) : id === 'watch-field' ? c.lg([[0, '#4f545a'], [0.3, '#a8aeb5'], [0.6, '#6d737a'], [1, '#33373c']], x0, 0, x0 + cw, 0) : c.lg([[0, '#8a9097'], [0.22, '#f6f8fa'], [0.5, '#b4b9c0'], [0.78, '#eceff2'], [1, '#6f757d']], x0, 0, x0 + cw, 0);
  // caseback bulge (right) and crystal dome (left)
  o += R(x0 + cw - 4, y0 + 24, 16, hh - 48, 12, { fill: smart ? '#20252b' : c.lg([[0, '#c9ced4'], [1, '#6a7078']], x0 + cw, 0, x0 + cw + 14, 0) });
  o += R(x0 - 9, y0 + 20, 16, hh - 40, 14, { fill: c.lg([[0, '#e9f1f7', 0.7], [1, '#9fb0bd', 0.35]], x0 - 9, 0, x0 + 7, 0), stroke: '#fff', stroke_width: 1, opacity: 0.8 });
  o += R(x0, y0, cw, hh, smart ? 26 : 30, { fill: midG });
  // brushed lines + edge lines
  for (let k = 0; k < 36; k++) o += L(x0 + 3, y0 + 14 + k * (hh - 28) / 35, x0 + cw - 3, y0 + 14 + k * (hh - 28) / 35, { stroke: k % 2 ? '#fff' : '#000', stroke_width: 0.6, opacity: 0.07 });
  o += R(x0, y0, cw, hh, 30, { fill: c.lg([[0, '#fff', 0.35], [0.1, '#fff', 0], [0.9, '#000', 0], [1, '#000', 0.2]], 0, y0, 0, y0 + hh) });
  o += R(x0 + 4, y0 + 10, 4, hh - 20, 2, { fill: '#fff', opacity: 0.55 }) + L(x0 + cw * 0.22, y0 + 20, x0 + cw * 0.22, y0 + hh - 20, { stroke: '#000', stroke_width: 1, opacity: 0.2 });
  if (id === 'watch-diver') for (let k = 0; k < 40; k++) o += L(x0 + 2, y0 + 16 + k * (hh - 32) / 39, x0 + 11, y0 + 16 + k * (hh - 32) / 39, { stroke: '#000', stroke_width: 1.3, opacity: 0.45 });
  // lug stubs seen end-on
  for (const yy of [y0 - 4, y0 + hh - 22]) o += R(x0 + 6, yy, cw - 12, 26, 10, { fill: STEEL(c, x0, x0 + cw) });
  // crown (end-on, centred on band)
  const crx = x0 + cw * 0.5 + 2, ccy = WY;
  const crownR = smart ? 15 : 17;
  o += C(crx + 1.5, ccy + 3, crownR + 2, { fill: '#000', opacity: 0.35, filter: 'url(#b2)' }) + C(crx, ccy, crownR, { fill: c.rg([[0, '#f5f7f9'], [0.6, '#a9aeb5'], [1, '#6a7078']], crx - 5, ccy - 5, crownR * 1.6) });
  for (let k = 0; k < 16; k++) { const [x, y] = pol(k * 22.5, crownR - 1, crx, ccy), [x2, y2] = pol(k * 22.5, crownR - 5, crx, ccy); o += L(x, y, x2, y2, { stroke: '#000', stroke_width: 1.4, opacity: 0.45 }); }
  o += C(crx, ccy, crownR - 7, { fill: c.rg([[0, '#e9ecef'], [1, '#8a9097']], crx - 2, ccy - 2, 10), stroke: '#000', stroke_width: 0.6 });
  if (id === 'watch-chrono') for (const dy of [-56, 56]) o += C(crx, ccy + dy, 9, { fill: c.rg([[0, '#f3f5f7'], [1, '#6f757d']], crx - 3, ccy + dy - 3, 12) }) + C(crx, ccy + dy, 9, { fill: 'none', stroke: '#000', stroke_width: 0.7, opacity: 0.4 });
  if (smart) o = o.replace('', '');
  return c.svg(o);
}

// ---------------------------------------------------------------- shoes and watches hanging on the rail
// Built from the drawings above (read back from web/public/art), on the trouser hanger parts,
// so they hang on the same straight rail as the clothes: 645 x 1000, hook tip at the top centre.
const art = (n) => path.join(OUT[1], n + '.webp');
const clear = { r: 0, g: 0, b: 0, alpha: 0 };
async function hangerLayer(draw) { const c = new Ctx(645, 1000); const body = draw(c); return sharp(Buffer.from(c.svg(body)), { density: 72 }).png().toBuffer(); }
async function emitLayers(name, layers) {
  if (FILTER && !name.includes(FILTER)) return;
  const buf = await sharp({ create: { width: 645, height: 1000, channels: 4, background: clear } }).composite(layers).webp({ quality: 90, alphaQuality: 100, effort: 5 }).toBuffer();
  for (const d of OUT) fs.writeFileSync(path.join(d, name + '.webp'), buf);
  results.push([name, buf.length]);
}
async function trimmed(file, rotate, height, extra = (s) => s) {
  const t = await sharp(file).rotate(rotate, { background: clear }).trim().png().toBuffer();
  const out = await extra(sharp(t).resize({ height })).png().toBuffer({ resolveWithObject: true });
  return out;
}

// A pair clipped by the heels, toes down. front = outer sides; back = inner sides (mirrored).
async function shoeHang(id, view) {
  if (view === 'side') {
    const s = await trimmed(art(`${id}-front`), 90, 660, (x) => x);
    const thin = await sharp(s.data).resize({ width: Math.max(40, Math.round(s.info.width * 0.38)), height: s.info.height, fit: 'fill' }).png().toBuffer();
    const w = Math.max(40, Math.round(s.info.width * 0.38));
    return emitLayers(`${id}-hang-side`, [{ input: thin, left: Math.round(322 - w / 2), top: 132 }, { input: await hangerLayer((c) => hook(c) + sideBlock(c)), left: 0, top: 0 }]);
  }
  const back = view === 'back';
  const near = await trimmed(art(`${id}-${back ? 'back' : 'front'}`), back ? -90 : 90, 660);
  const far = await sharp(near.data).modulate({ brightness: 0.8 }).png().toBuffer();
  const xs = back ? [372, 285] : [285, 372]; // near shoe, far shoe (centres)
  const w = near.info.width;
  return emitLayers(`${id}-hang-${view}`, [
    { input: far, left: Math.round(xs[1] - w / 2), top: 160 },
    { input: near.data, left: Math.round(xs[0] - w / 2), top: 172 },
    { input: await hangerLayer((c) => hook(c) + bar(c, 196, 449) + neck(c) + clipPair(c, xs, 150)), left: 0, top: 0 },
  ]);
}

// A watch hung by its strap over a short bar, dial facing out.
async function watchHang(id, view) {
  const img = await sharp(art(`${id}-${view}`)).resize({ height: 780 }).png().toBuffer({ resolveWithObject: true });
  const hanger = view === 'side' ? (c) => hook(c) + sideBlock(c) : (c) => hook(c) + bar(c, 236, 409) + neck(c);
  return emitLayers(`${id}-hang-${view}`, [
    { input: img.data, left: Math.round(322 - img.info.width / 2), top: 92 },
    { input: await hangerLayer(hanger), left: 0, top: 0 },
  ]);
}

// ---------------------------------------------------------------- worn (hanger-free) pictures
// Same 645 x 1000 canvas as the hanging ones, so pieces keep their size next to each other.
const WORN = [path.join(ROOT, 'app', 'assets', 'worn'), path.join(ROOT, 'web', 'public', 'worn')];
async function emitWorn(name, img) {
  if (FILTER && !name.includes(FILTER) && FILTER !== 'worn') return;
  const buf = await img.webp({ quality: 90, alphaQuality: 100, effort: 5 }).toBuffer();
  for (const d of WORN) { fs.mkdirSync(d, { recursive: true }); fs.writeFileSync(path.join(d, name + '.webp'), buf); }
  results.push(['worn/' + name, buf.length]);
}
const TOPS = ['1485bf44', 'd769f183', '470a7723', '581b13c5', '51750ba0', '8e38660e', '19fe43cb', '84aa4b0e', '096002a9', '7208c811']; // fronts of the photographed tops
// The photos carry a chrome hook and a wooden hanger in the neck. Nothing above y = 105 is cloth; below it
// the hanger is the wood-coloured patch joined to that, so it is flooded out and its edge softened.
async function bareTop(file) {
  const { data, info } = await sharp(file).ensureAlpha().raw().toBuffer({ resolveWithObject: true });
  const W = info.width, H = info.height, gone = new Uint8Array(W * H), q = [];
  const wood = (i) => {
    const r = data[i * 4], g = data[i * 4 + 1], b = data[i * 4 + 2], mx = Math.max(r, g, b), d = mx - Math.min(r, g, b);
    if (mx < 95 || r !== mx || d === 0) return false;
    const hue = 60 * ((g - b) / d), sat = d / mx;
    return hue > 16 && hue < 42 && sat > 0.2 && sat < 0.62; // the ochre tee's own colour is more saturated than the wood
  };
  for (let y = 0; y < 105; y++) for (let x = 0; x < W; x++) { gone[y * W + x] = 1; if (y === 104) q.push(y * W + x); }
  while (q.length) {
    const i = q.pop(), x = i % W, y = (i / W) | 0;
    for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
      const X = x + dx, Y = y + dy, j = Y * W + X;
      if (X < 150 || X > 495 || Y > 235 || Y < 0 || gone[j] || data[j * 4 + 3] < 8 || !wood(j)) continue;
      gone[j] = 1; q.push(j);
    }
  }
  // The wood also hid where the back of the collar meets its sides: an arc from tip to tip through the back
  // collar is filled in behind with the inside colour, in shade.
  const solid = (x, y) => !gone[y * W + x] && data[(y * W + x) * 4 + 3] > 200, cx = 322;
  const lows = []; for (let x = cx - 12; x <= cx + 12; x++) { let y = 235; while (y > 105 && solid(x, y)) y--; lows.push(y + 1); }
  const yc = lows.sort((a, b) => a - b)[lows.length >> 1];
  let L = null, Rt = null;
  for (let y = 105; y < yc && !(L && Rt); y++) for (let x = 150; x < 495; x++) if (gone[y * W + x]) {
    if (!L && x < cx && solid(x - 2, y)) L = [x, y];
    if (!Rt && x > cx && solid(x + 2, y)) Rt = [x, y];
  }
  if (L && Rt) {
    const px = [0, 1, 2].map((k) => { const a = []; for (let y = yc + 8; y < yc + 15; y++) for (let x = cx - 30; x <= cx + 30; x += 3) a.push(data[(y * W + x) * 4 + k]); return a.sort((m, n) => m - n)[a.length >> 1]; });
    const arc = (x) => L[1] * ((x - cx) * (x - Rt[0])) / ((L[0] - cx) * (L[0] - Rt[0])) + yc * ((x - L[0]) * (x - Rt[0])) / ((cx - L[0]) * (cx - Rt[0])) + Rt[1] * ((x - L[0]) * (x - cx)) / ((Rt[0] - L[0]) * (Rt[0] - cx));
    for (let x = L[0] - 40; x <= Rt[0] + 40; x++) for (let y = Math.max(105, Math.ceil(x < L[0] ? L[1] + 2 : x > Rt[0] ? Rt[1] + 2 : arc(x))); y < 240; y++) {
      const i = y * W + x;
      // widen by 2 px so no see-through hairline is left between the patch and the cloth
      const hole = gone[i] || (x >= L[0] && x <= Rt[0] && data[i * 4 + 3] < 200);
      if (!hole && ![-2, 2].some((d) => gone[i + d] || gone[i + d * W])) continue;
      const a = hole ? 1 : 0.6, shade = 0.86;
      for (let k = 0; k < 3; k++) data[i * 4 + k] = Math.round(data[i * 4 + k] * (1 - a) + px[k] * shade * a);
      data[i * 4 + 3] = 255; gone[i] = 0;
    }
  }
  const mask = await sharp(Buffer.from(gone.map((v) => v * 255)), { raw: { width: W, height: H, channels: 1 } }).blur(1.6).toColourspace('b-w').raw().toBuffer(); // spreads ~2 px into the anti-aliased edge
  for (let i = 0; i < W * H; i++) data[i * 4 + 3] = Math.round(data[i * 4 + 3] * Math.max(0, 1 - Math.min(1, mask[i] / 70)));
  return sharp(data, { raw: { width: W, height: H, channels: 4 } });
}
async function wornAll() {
  const svg = (s) => sharp(Buffer.from(s), { density: 72 });
  for (const [id, s] of Object.entries(TR)) await emitWorn(id, svg(trouser(id, s, 'worn')));
  for (const [id, s] of Object.entries(SK)) await emitWorn(id, svg(sockPair(id, s, 'worn')).trim()); // only ever shown small
  const dir = path.join(ROOT, 'app', 'assets', 'garments');
  for (const f of fs.readdirSync(dir)) if (TOPS.some((t) => f.startsWith(t))) await emitWorn(f.replace('.webp', ''), await bareTop(path.join(dir, f)));
}

// ---------------------------------------------------------------- the studio's templates of bottoms
// 308 x 772: the part of the canvas from x 168 and y 168 where the built-in trousers hang (cutBox in product-rail-gallery.tsx).
// Grey = the light on the cloth, its middle at 128; alpha = cloth.
async function legTemplates(dirs) {
  for (const [id, s] of Object.entries(LEGS)) for (const v of ['front', 'back', 'side']) {
    const thread = s.kind === 'jeans' ? '#cfcfcf' : '#a2a2a2';
    const { data } = await sharp(Buffer.from(trouser(id, { rivet: null, fly: 1, ...s, color: '#808080', thread, bare: true }, v)), { density: 72 }).extract({ left: 168, top: 168, width: 308, height: 772 }).ensureAlpha().raw().toBuffer({ resolveWithObject: true });
    const hist = new Array(256).fill(0); let n = 0;
    for (let i = 0; i < data.length; i += 4) if (data[i + 3] > 200) { hist[data[i + 1]]++; n++; }
    let mid = 0; for (let t = 0; t < n / 2; mid++) t += hist[mid];
    for (let i = 0; i < data.length; i += 4) data[i] = data[i + 1] = data[i + 2] = Math.min(255, Math.round(data[i + 1] / mid * 128));
    // a side has its front to the left, as the tops' and the owner's own photos have
    for (const d of dirs) { fs.mkdirSync(d, { recursive: true }); results.push([id, await sharp(data, { raw: { width: 308, height: 772, channels: 4 } }).flop(v === 'side').webp({ quality: 88, alphaQuality: 100, effort: 5 }).toFile(path.join(d, `${id}-${v}.webp`))]); }
  }
}

// ---------------------------------------------------------------- MAIN
async function main() {
  if (FILTER === 'studio') { await legTemplates(process.argv[3] ? [process.argv[3]] : [path.join(ROOT, 'web', 'public', 'studio'), path.join(ROOT, 'app', 'assets', 'studio')]); console.log(`wrote ${results.length} templates`); return; }
  if (FILTER === 'worn') { await wornAll(); console.log(`wrote ${results.length} worn images`); return; }
  for (const [id, s] of Object.entries(TR)) for (const v of ['front', 'back', 'side']) await emit(`${id}-${v}`, trouser(id, s, v));
  for (const [id, s] of Object.entries(SK)) for (const v of ['front', 'back', 'side']) await emit(`${id}-${v}`, sockPair(id, s, v));
  for (const [id, s] of Object.entries(SH)) for (const v of ['front', 'back', 'side', 'side2']) await emit(`${id}-${v}`, shoe(id, s, v));
  for (const id of Object.keys(WATCHES)) { await emit(`${id}-front`, watchFront(id, false)); await emit(`${id}-back`, watchFront(id, true)); await emit(`${id}-side`, watchSide(id)); }
  for (const id of Object.keys(SH)) for (const v of ['front', 'back', 'side']) await shoeHang(id, v);
  for (const id of Object.keys(WATCHES)) for (const v of ['front', 'back', 'side']) await watchHang(id, v);
  await wornAll();
  let tot = 0; for (const [n, b] of results) { tot += b; }
  console.log(`wrote ${results.length} images x ${OUT.length} folders, ${(tot / 1024).toFixed(0)} KB per folder`);
  for (const [n, b] of results) if (b > 120 * 1024) console.log('LARGE', n, (b / 1024).toFixed(0) + 'KB');
}
main();
