// The two MediaPipe models themselves (see clothes-model.ts), and the Worker that runs them off the page's thread, so
// MagicTouch's 5 s and the models' start-up no longer freeze the making screen or the batch's Stop. clothes-model.ts
// starts this file as a Worker and also imports it, to run the models on the page when no Worker can load them.
// ponytail: a classic Worker, not { type: "module" }: Next 15.5's Turbopack starts every Worker from a blob: script that
// loads its chunks with importScripts, which a module Worker refuses. MediaPipe then loads its WASM the same way.
import type { BrushMode, ImageSegmenter, InteractiveSegmenter } from "@mediapipe/tasks-vision";
import type { Classes, Mask, Pix } from "./cutout.ts";

const RUNTIME = "https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@1.2.3/wasm"; // = package.json's exact version
let hushed = false;

/** MediaPipe's runtime keeps the console.error it finds when it starts and prints its own notes through it ("INFO: Created TensorFlow Lite XNNPACK delegate", and log lines such as "I1130 09:48:53 … GL version" or "W1130 … Feedback manager …"), which Next's dev overlay counts as issues, slowly: from the first model on, such notes go to console.debug. Its real errors ("E…") stay errors. (The page and the Worker each have their own console.) */
function hush() {
  if (hushed) return;
  hushed = true;
  const error = console.error, note = /^(INFO:|[IW]\d{4} )/;
  console.error = (...a: unknown[]) => { if (note.test(String(a[0]))) console.debug(...a); else error(...a); };
}

async function vision() {
  const v = await import("@mediapipe/tasks-vision");
  hush();
  return { v, files: await v.FilesetResolver.forVisionTasks(RUNTIME) };
}

// The model files are the app's own (public/models). `origin` is the site's own address: a Worker started from a blob:
// URL can't find "/models/…" by itself.

/** The multiclass selfie model: what each pixel of a person is. */
export const clothesModel = (origin: string) =>
  vision().then(({ v, files }) => v.ImageSegmenter.createFromOptions(files, {
    baseOptions: { modelAssetPath: `${origin}/models/selfie_multiclass_256x256.tflite`, delegate: "CPU" },
    runningMode: "IMAGE",
    outputCategoryMask: true,
    outputConfidenceMasks: false,
  }));

/** MagicTouch: the object at a point, for photos with no person. */
export const objectModel = (origin: string) =>
  vision().then(({ v, files }) => v.InteractiveSegmenter.createFromOptions(files, {
    baseOptions: { modelAssetPath: `${origin}/models/interactive_segmentation.task`, delegate: "CPU" },
  }));

const imageOf = (p: Pix) => new ImageData(Uint8ClampedArray.from(p.rgba), p.w, p.h);

/** What the clothes model says of each pixel of `p` (cutout.ts Classes); undefined when its answer isn't the photo's size. */
export function classesWith(seg: ImageSegmenter, p: Pix): Classes | undefined {
  const res = seg.segment(imageOf(p));
  try {
    const m = res.categoryMask;
    return m && m.width === p.w && m.height === p.h ? m.getAsUint8Array().slice() : undefined;
  } finally {
    res.close();
  }
}

/** A point of a photo, from 0 to 1 across and down. */
export type Spot = { x: number; y: number };

/** MagicTouch's mask of the object at `at` (the middle when not given) of `p`, 1 where it is; undefined when its answer isn't the photo's size. */
export function subjectWith(seg: InteractiveSegmenter, p: Pix, at: Spot = { x: 0.5, y: 0.5 }): Mask | undefined {
  // Its docs say setImage does the slow half once and each segment is light. Measured (2 Dec 2026, this PC): setImage 33 ms,
  // every segment 7-10 s, so keeping the photo for a second point would save nothing.
  seg.setImage(imageOf(p));
  const m = seg.segment([{ brushMode: 1 as BrushMode, point: [at], isCompleted: true }]);
  try {
    return m.width === p.w && m.height === p.h ? Uint8Array.from(m.getAsFloat32Array(), (v) => (v > 0.5 ? 1 : 0)) : undefined;
  } finally {
    m.close();
  }
}

/** A message from the page: load `model` (no `pix`), or load it and run it on `pix` (the object model at `at`). */
export type Ask = { id: number; model: "clothes" | "objects"; origin: string; pix?: Pix; at?: Spot };
/** The answer: the mask (absent when only loading, or when the model's answer didn't fit), or why it failed. */
export type Answer = { id: number; mask?: Mask; error?: string };

// Only inside the Worker: on the page this file just lends the functions above.
if ("WorkerGlobalScope" in globalThis) {
  // each model loads once; a failed load is tried again on the next message
  let clothes: Promise<ImageSegmenter> | undefined, objects: Promise<InteractiveSegmenter> | undefined;
  self.onmessage = async ({ data }: MessageEvent<Ask>) => {
    const { id, model, origin, pix, at } = data;
    try {
      let mask: Mask | undefined;
      if (model === "clothes") {
        const seg = await (clothes ??= clothesModel(origin).catch((e) => { clothes = undefined; throw e; }));
        if (pix) mask = classesWith(seg, pix);
      } else {
        const seg = await (objects ??= objectModel(origin).catch((e) => { objects = undefined; throw e; }));
        if (pix) mask = subjectWith(seg, pix, at);
      }
      self.postMessage({ id, mask } satisfies Answer, { transfer: mask ? [mask.buffer as ArrayBuffer] : [] });
    } catch (e) {
      self.postMessage({ id, error: e instanceof Error ? e.message : String(e) } satisfies Answer);
    }
  };
}
