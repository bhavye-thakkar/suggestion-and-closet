"use client";

// The pictures a piece's 360° is built from, and the body built from them. (app/lib/spin_view.dart)
import * as React from "react";
import { CLIP, CLIPS, CLIP_BAR, CLIP_HOOK, CLIP_STEEL, CLIP_STEM, CLIP_WOOD, EDGE_CLIP, EDGE_CLIP_BAR, EDGE_WOOD, EDGE_WOOD_HOOK, EDGE_WOOD_LIGHT, WOOD, WOOD_HOOK, WOOD_LIGHT, WOOD_LINE, WOOD_RIM, WOOD_SHINE, cutBox, garmentPaths, type RailGarment } from "@/components/ui/product-rail-gallery";
import { onHanger } from "./catalog";
import { buildSpin, drawSpin, type Pixels, type Spin, type SpinSource } from "./spin.ts";

/** `hang`: the owner's cut-out, drawn on its hanger (a top) or its clip bar, as on the rail. */
type Pictures = { front: string; back?: string; right?: string; left?: string; w: number; h: number; standing: boolean; hang?: "hanger" | "clips" } & Pick<SpinSource, "round" | "sideFlipped" | "hook" | "depth">;

/** Where a piece's pictures are. Shoes and watches come off their hanger for it; `tops`: it hangs on the tops' rail. */
export function spinPictures(p: RailGarment, tops = false): Pictures {
  const url = p.image ?? "", off = /^\/art\/(shoe|watch)-(.+)-hang-front\.webp$/.exec(url);
  if (off) {
    const at = (view: string) => `/art/${off[1]}-${off[2]}-${view}.webp`;
    return off[1] === "shoe"
      ? { front: at("front"), back: at("back"), right: at("side"), left: at("side2"), w: 768, h: 480, standing: true, round: 3.2 }
      : { front: at("front"), back: at("back"), right: at("side"), w: 350, h: 700, standing: true, round: 6 };
  }
  // the owner's cut-out: on its hanger like a built-in piece
  const hang = p.cutout && url ? { hang: onHanger(p, tops) ? "hanger" as const : "clips" as const } : undefined;
  // the drawn trousers' side has its front to the right; the photographed tops' to the left
  if (p.sideImage) return { front: url, back: p.backImage, right: p.sideImage, w: 451, h: 700, standing: false, hook: true, sideFlipped: url.startsWith("/art/"), ...hang };
  // without a side its depth isn't known: a board of it on its hanger (as the app's)
  if (hang) return { front: url, back: p.backImage, w: 451, h: 700, standing: false, hook: true, depth: 0.022, round: 8, ...hang };
  // the owner's photo: one picture, so a board of it; a drawn piece: its outline, filled out
  return { front: url, back: p.backImage, w: 451, h: 700, standing: false, ...(url ? { depth: 0.022, round: 8 } : { depth: 0.14 }) };
}

type Face = "front" | "back" | "side";

/** The hanger (a top) or the clip bar a cut-out hangs from, as product-rail-gallery.tsx draws them, on a 200 × 310 canvas; "over": the clips, over the piece. */
function drawHanger(c: CanvasRenderingContext2D, w: number, h: number, hang: "hanger" | "clips" | "over", face: Face) {
  const edge = face === "side";
  c.save();
  c.scale(w / 200, h / 310);
  if (face === "back") c.transform(-1, 0, 0, 1, 200, 0);
  c.lineCap = "round";
  if (hang === "hanger") {
    const hook = new Path2D(edge ? EDGE_WOOD_HOOK : WOOD_HOOK), wood = edge ? new Path2D() : new Path2D(WOOD), e = EDGE_WOOD;
    if (edge) wood.roundRect(e.x, e.y, e.w, e.h, e.r);
    c.strokeStyle = WOOD_LINE;
    c.lineWidth = 1.3;
    c.stroke(hook);
    c.strokeStyle = WOOD_SHINE;
    c.lineWidth = 0.35;
    c.stroke(hook);
    const light = edge ? c.createLinearGradient(e.x, 0, e.x + e.w, 0) : c.createLinearGradient(0, 22.3, 0, 49.2);
    for (const [v, at] of edge ? EDGE_WOOD_LIGHT : WOOD_LIGHT) light.addColorStop(at, v);
    c.fillStyle = light;
    c.fill(wood);
    if (!edge) {
      c.clip(wood);
      c.strokeStyle = WOOD_RIM;
      c.lineWidth = 0.9;
      c.stroke(wood);
    }
  } else {
    const box = (fill: string | CanvasGradient, x: number, y: number, bw: number, bh: number, r: number) => { c.fillStyle = fill; c.beginPath(); c.roundRect(x, y, bw, bh, r); c.fill(); };
    if (hang === "clips") {
      const b = edge ? EDGE_CLIP_BAR : CLIP_BAR, wood = c.createLinearGradient(0, b.y, 0, b.y + b.h);
      CLIP_WOOD.forEach((v, i) => wood.addColorStop([0, 0.4, 1][i]!, v));
      c.strokeStyle = "#b3b8bf";
      c.lineWidth = 1.6;
      c.stroke(new Path2D(CLIP_HOOK));
      box("rgba(0,0,0,.18)", b.x, b.y + 1.5, b.w, b.h, b.r);
      box(wood, b.x, b.y, b.w, b.h, b.r);
    } else {
      const cw = edge ? EDGE_CLIP.w : CLIP.w;
      for (const x of edge ? [EDGE_CLIP.x] : CLIPS) {
        const steel = c.createLinearGradient(x, 0, x + cw, 0);
        CLIP_STEEL.forEach((v, i) => steel.addColorStop([0, 0.35, 0.65, 1][i]!, v));
        box("#9ea4ab", x + (cw - CLIP_STEM.w) / 2, CLIP_STEM.y, CLIP_STEM.w, CLIP_STEM.h, 0.9);
        box("rgba(0,0,0,.25)", x, CLIP.y + 0.8, cw, CLIP.h, CLIP.r);
        box(steel, x, CLIP.y, cw, CLIP.h, CLIP.r);
        box("rgba(43,48,54,.7)", x, CLIP.y + 7.8, cw, 0.7, 0);
      }
    }
  }
  c.restore();
}

/** The pictures are drawn at the body's own size, so nothing is sampled twice. */
async function pixels(p: RailGarment, url: string, w: number, h: number, hang?: "hanger" | "clips", face: Face = "front"): Promise<Pixels> {
  const canvas = document.createElement("canvas");
  canvas.width = w;
  canvas.height = h;
  const c = canvas.getContext("2d", { willReadFrequently: true });
  if (!c) throw new Error("No canvas");
  if (!url) {
    c.scale(w / 200, h / 310);
    c.fillStyle = p.color ?? "#8a8f98";
    for (const d of garmentPaths(p.kind ?? "tee")) c.fill(new Path2D(d));
  } else {
    const img = new Image();
    img.src = url;
    await img.decode();
    if (hang) {
      // the hanger first, the piece over it, standing where the rail shows it
      drawHanger(c, w, h, hang, face);
      const box = cutBox(hang === "hanger"), bx = (w * parseFloat(box.left)) / 100, bw = (w * parseFloat(box.width)) / 100, by = (h * parseFloat(box.top)) / 100, bh = (h * parseFloat(box.height)) / 100;
      const k = Math.min(bw / img.naturalWidth, bh / img.naturalHeight), iw = img.naturalWidth * k, ih = img.naturalHeight * k;
      c.drawImage(img, bx + (bw - iw) / 2, by, iw, ih);
      if (hang === "clips") drawHanger(c, w, h, "over", face);
    } else {
      const k = Math.min(w / img.naturalWidth, h / img.naturalHeight), iw = img.naturalWidth * k, ih = img.naturalHeight * k;
      c.drawImage(img, (w - iw) / 2, url.startsWith("/") ? (h - ih) / 2 : 0, iw, ih);
    }
  }
  return { w, h, data: c.getImageData(0, 0, w, h).data };
}

type Reply = { id: number; body?: Spin | null; buffer?: ArrayBuffer; missing?: boolean };

/** spin.worker.ts, started on first use; null where there is none or once it has failed (then all is done here, as before). */
let worker: Worker | null | undefined;
const waiting = new Map<number, (reply: Reply | null) => void>();
let asks = 0;

function spinWorker(): Worker | null {
  if (worker !== undefined) return worker;
  worker = null;
  if (typeof Worker === "undefined") return null;
  try {
    // classic, not { type: "module" }: Turbopack starts workers from a blob: script that loads its chunks with
    // importScripts, which a module worker refuses (clothes-model.ts starts its worker the same way)
    const w = new Worker(new URL("./spin.worker.ts", import.meta.url));
    w.onmessage = (event: MessageEvent<Reply>) => { const done = waiting.get(event.data.id); waiting.delete(event.data.id); done?.(event.data); };
    w.onerror = () => { // it would not start: whatever waits on it is done here instead
      console.warn("The 360 worker stopped; drawing on the page instead.");
      w.terminate();
      worker = null;
      for (const done of waiting.values()) done(null);
      waiting.clear();
    };
    worker = w;
  } catch { /* no workers here: everything is done on this thread */ }
  return worker;
}

/** Ask the worker; null when there is no worker (any more). */
function ask(message: object, transfer: Transferable[] = []): Promise<Reply | null> {
  const w = spinWorker();
  if (!w) return Promise.resolve(null);
  const id = ++asks;
  return new Promise((done) => { waiting.set(id, done); w.postMessage({ ...message, id }, transfer); });
}

const keyOf = new WeakMap<Spin, string>(); // a body the worker built, by its name there
const bodies = new Map<string, Spin>(); // the last few, so going back and forth is instant

export async function spinBody(p: RailGarment, tops = false): Promise<Spin> {
  const at = spinPictures(p, tops), key = `${p.image ?? p.kind}|${p.color ?? ""}|${at.hang ?? ""}`, known = bodies.get(key);
  if (known) return known;
  const get = (url: string | undefined, face: Face) => (url === undefined ? undefined : pixels(p, url, at.w, at.h, at.hang, face));
  const [front, back, right, left] = await Promise.all([pixels(p, at.front, at.w, at.h, at.hang), get(at.back, "back"), get(at.right, "side"), get(at.left, "side")]);
  const src: SpinSource = { ...at, front, back, right, left };
  // ponytail: the pictures are copied to the worker (a few ms), not moved, so they are still here if it fails
  const reply = await ask({ key, build: src, height: at.h });
  if (reply && !reply.body) throw new Error("No body");
  const body = reply?.body ?? buildSpin(src, at.h);
  if (reply?.body) keyOf.set(body, key);
  bodies.set(key, body);
  if (bodies.size > 4) bodies.delete(bodies.keys().next().value!);
  return body;
}

/** What one canvas is drawing: one frame at a time, then the latest angle asked for meanwhile. `want`: the body asked for last; `on`: the body whose frame the canvas holds. */
type Painter = { busy: boolean; next: { body: Spin; deg: number } | null; want: Spin | null; on: Spin | null; buffer?: ArrayBuffer; image?: ImageData; first?: () => void };
const painters = new WeakMap<HTMLCanvasElement, Painter>();

/** Whether the canvas already holds a frame of this body. */
export function spinShown(canvas: HTMLCanvasElement, body: Spin): boolean {
  return painters.get(canvas)?.on === body;
}

function put(canvas: HTMLCanvasElement, body: Spin, image: ImageData) {
  if (canvas.width !== body.w || canvas.height !== body.h) { canvas.width = body.w; canvas.height = body.h; }
  canvas.getContext("2d")?.putImageData(image, 0, 0);
}

function drawHere(canvas: HTMLCanvasElement, p: Painter, body: Spin, deg: number) {
  let image = p.image;
  if (!image || image.width !== body.w || image.height !== body.h) image = p.image = new ImageData(body.w, body.h);
  drawSpin(body, deg, new Uint32Array(image.data.buffer));
  put(canvas, body, image);
  p.on = body;
}

async function pump(canvas: HTMLCanvasElement, p: Painter) {
  p.busy = true;
  try {
    while (p.next) {
      const { body, deg } = p.next, key = keyOf.get(body), size = body.w * body.h * 4, was = p.on;
      p.next = null;
      let reply: Reply | null = null;
      if (key) {
        const buffer = p.buffer?.byteLength === size ? p.buffer : undefined;
        p.buffer = undefined;
        reply = await ask({ key, draw: deg, buffer }, buffer ? [buffer] : []);
        if (reply?.missing) { // it let this body go: hand it back, then draw again
          worker?.postMessage({ key, load: body });
          reply = await ask({ key, draw: deg });
        }
      }
      if (!reply?.buffer) drawHere(canvas, p, body, deg); // built here, or the worker is gone: drawn here
      else if (p.want !== body) { p.buffer = reply.buffer; continue; } // another piece came into hand meanwhile
      else {
        put(canvas, body, new ImageData(new Uint8ClampedArray(reply.buffer), body.w, body.h));
        p.buffer = reply.buffer; // drawn into again next time
        p.on = body;
      }
      if (was !== body) p.first?.();
    }
  } finally {
    p.busy = false; // a failed frame must not stop the ones after it
  }
}

/**
 * Draw `body` turned `deg` into `canvas`. With a worker it is drawn there and put here when it comes back
 * (`first` is then called once the canvas holds its first frame of this body); while one frame is being drawn
 * only the latest angle asked for is kept. Without one it is drawn here, at once.
 */
export function paintSpin(canvas: HTMLCanvasElement, body: Spin, deg: number, first?: () => void) {
  let p = painters.get(canvas);
  if (!p) painters.set(canvas, (p = { busy: false, next: null, want: null, on: null }));
  p.first = first;
  p.want = body;
  if (!keyOf.has(body) || !spinWorker()) { if (!p.busy) drawHere(canvas, p, body, deg); else p.next = { body, deg }; return; }
  p.next = { body, deg };
  if (!p.busy) void pump(canvas, p);
}

/** A piece's body, once it is built (null before, and when a picture will not load). `tops`: it hangs on the tops' rail. */
export function useSpinBody(piece: RailGarment, tops = false): Spin | null {
  const [made, setMade] = React.useState<{ id: string; body: Spin } | null>(null);
  React.useEffect(() => {
    let gone = false;
    const timer = window.setTimeout(() => {
      spinBody(piece, tops).then((body) => { if (!gone) setMade({ id: piece.id, body }); }, () => {});
    }, 760); // after the piece has been lifted off the rail
    return () => { gone = true; window.clearTimeout(timer); };
  }, [piece, tops]);
  return made?.id === piece.id ? made.body : null;
}
