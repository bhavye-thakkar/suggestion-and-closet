// The on-device models, the website's twins of classesOf and subjectOf in the app's cutout_io.dart, both
// MediaPipe (Apache 2.0) run in this browser, so the photo never leaves it: the multiclass selfie model (what
// each pixel of a person is) and MagicTouch (the object at a point, for photos with no person). They run in a
// Worker (clothes-worker.ts), so the page keeps moving meanwhile; where no Worker can load them, on the page as before.
import type { Classes, Mask, Pix } from "./cutout.ts";
import { classesWith, clothesModel, objectModel, subjectWith, type Answer, type Ask, type Spot } from "./clothes-worker.ts";

type Which = Ask["model"];
/** A loaded model: runs it on a photo (the object model at `at`, the middle when not given). */
type Run = (p: Pix, at?: Spot) => Promise<Mask | undefined>;


const models: Partial<Record<Which, Promise<Run>>> = {};
let worker: Worker | null | undefined; // null: no Worker here (or it stopped), the page runs the models
const asks = new Map<number, { ok: (m?: Mask) => void; no: (e: Error) => void }>();
let asked = 0;

function stopped(why: unknown) {
  console.warn("The models' worker stopped; they run on the page.", why);
  worker?.terminate();
  worker = null;
  for (const a of asks.values()) a.no(new Error("The models' worker stopped."));
  asks.clear();
}

function theWorker() {
  if (worker !== undefined) return worker;
  try {
    worker = new Worker(new URL("./clothes-worker.ts", import.meta.url));
    worker.onmessage = ({ data }: MessageEvent<Answer>) => {
      const a = asks.get(data.id);
      asks.delete(data.id);
      if (data.error === undefined) a?.ok(data.mask);
      else a?.no(new Error(data.error));
    };
    worker.onerror = (e) => stopped(e.message || e);
  } catch (e) {
    console.warn("No worker for the models; they run on the page.", e);
    worker = null;
  }
  return worker;
}

/** Loads `model` in the worker (no `pix`), or runs it there on `pix`. The photo's pixels are copied, not moved: the page still needs them. */
function ask(w: Worker, model: Which, pix?: Pix, at?: Spot) {
  if (worker !== w) return Promise.reject(new Error("The models' worker stopped."));
  return new Promise<Mask | undefined>((ok, no) => {
    const id = ++asked;
    asks.set(id, { ok, no });
    w.postMessage({ id, model, origin: location.origin, pix, at } satisfies Ask);
  });
}

/** The model on the page's own thread, as before the worker. */
async function onPage(model: Which): Promise<Run> {
  if (model === "clothes") {
    const seg = await clothesModel(location.origin);
    return async (p) => classesWith(seg, p);
  }
  const seg = await objectModel(location.origin);
  return async (p, at) => subjectWith(seg, p, at);
}

/** The model in the worker when it loads there, else on the page. */
function load(model: Which): Promise<Run> {
  const w = theWorker();
  if (!w) return onPage(model);
  return ask(w, model).then(
    (): Run => (p, at) => ask(w, model, p, at).catch((e) => {
      if (worker !== w) models[model] = undefined; // the worker died: the next photo loads the model on the page
      throw e;
    }),
    (e) => {
      console.warn(`The ${model} model didn't load in the worker; it runs on the page.`, e);
      return onPage(model);
    },
  );
}

/** Loads both models once and shares them; a failed load is tried again on the next call. */
export function warmModels() {
  for (const m of ["clothes", "objects"] as const) {
    if (!models[m]) (models[m] = load(m)).catch(() => { models[m] = undefined; });
  }
  return { clothes: models.clothes!, objects: models.objects! };
}

const late = (wait: number) => new Promise<never>((_, no) => setTimeout(no, wait));

/** What the clothes model says of each pixel of `p` (cutout.ts Classes), or undefined when it can't say within `wait` ms (still downloading, offline): then the colours alone decide. */
export async function classesOf(p: Pix, wait = 8000): Promise<Classes | undefined> {
  try {
    const run = await Promise.race([warmModels().clothes, late(wait)]);
    return await run(p);
  } catch (e) {
    console.warn("The clothes model didn't run; the colours decide.", e);
    return undefined;
  }
}

/** MagicTouch's mask of the object at the middle of `p`, or at `at` (a long press), 1 where it is; undefined when it can't say within `wait` ms (30 MB to download the first time, or offline). */
export async function subjectOf(p: Pix, at?: Spot, wait = 30000): Promise<Mask | undefined> {
  try {
    const run = await Promise.race([warmModels().objects, late(wait)]);
    return await run(p, at);
  } catch (e) {
    console.warn("The object model didn't run; the colours decide.", e);
    return undefined;
  }
}
