// Builds and draws the 360° bodies off the page's thread, so a piece's page answers while a body is built
// (about 1 s on a phone) and while it turns. spin-view.tsx talks to it; the app does the same in an isolate.
import { buildSpin, drawSpin, type Spin, type SpinSource } from "./spin.ts";

type Ask =
  | { id: number; key: string; build: SpinSource; height: number }
  | { id: number; key: string; draw: number; buffer?: ArrayBuffer }
  | { key: string; load: Spin };

// ponytail: the last two bodies (the one turning and the one before); the page sends back any other it asks to draw
const kept = new Map<string, Spin>();
const keep = (key: string, body: Spin) => {
  kept.delete(key);
  kept.set(key, body);
  if (kept.size > 2) kept.delete(kept.keys().next().value!);
};

self.addEventListener("message", (event: MessageEvent<Ask>) => {
  const ask = event.data;
  if ("load" in ask) { keep(ask.key, ask.load); return; }
  if ("build" in ask) {
    let body: Spin;
    try { body = buildSpin(ask.build, ask.height); } catch { self.postMessage({ id: ask.id, body: null }); return; }
    keep(ask.key, body);
    // the page gets its own copy (moved, not copied again): this one stays here to draw from
    const copy: Spin = { ...body, rows: body.rows.slice(), x: body.x.slice(), z: body.z.slice(), rgb: body.rgb.slice(), facing: body.facing.slice(), lit: body.lit.slice() };
    self.postMessage({ id: ask.id, body: copy }, { transfer: [copy.rows, copy.x, copy.z, copy.rgb, copy.facing, copy.lit].map((a) => a.buffer as ArrayBuffer) });
    return;
  }
  const body = kept.get(ask.key);
  if (!body) { self.postMessage({ id: ask.id, missing: true }); return; }
  keep(ask.key, body);
  const size = body.w * body.h, out = ask.buffer?.byteLength === size * 4 ? new Uint32Array(ask.buffer) : new Uint32Array(size);
  drawSpin(body, ask.draw, out);
  self.postMessage({ id: ask.id, buffer: out.buffer }, { transfer: [out.buffer] });
});
