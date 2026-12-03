"use client";

// A look shown as it is worn: the top over the trousers, the watch at the wrist, the socks and shoes on the feet;
// and the picture of it that "Share today's look" sends (app/lib/outfit.dart does the same).
import * as React from "react";
import { Plus } from "lucide-react";
import { GarmentDrawing, garmentPaths, type RailGarment } from "@/components/ui/product-rail-gallery";
import { useReducedMotion } from "./common";
import { GlassButton } from "./glass";
import { paintSky, skyLook } from "./sky";
import { BOTTOM, SHOES, SLOTS, SLOT_NAMES, SLOT_TITLES, SOCKS, TOP, WATCH, type Slot } from "./stylist.ts";
import type { DayLook } from "./use-day";
import type { Sky } from "./weather.ts";

/** The hanger-free picture of a hanging one (scripts/draw-art.mjs makes them into public/worn/). */
export function wornImage(url: string): string {
  const m = /^\/(garments|art)\/(.+)\.webp$/.exec(url);
  if (!m) return url;
  const name = m[2]!;
  if (name.endsWith("-hang-front")) return `/art/${name.replace(/-hang-front$/, "-front")}.webp`;
  return `/worn/${name.replace(/-front$/, "")}.webp`;
}
const isCutOut = (url: string) => wornImage(url) !== url;

/** The same piece on the body (scripts/worn.mts): socks on the legs, shoes on the feet, the watch round the wrist. */
export function bodyImage(url: string): string {
  const m = /^\/art\/(shoe|watch|socks)-(.+?)(-hang)?-front\.webp$/.exec(url);
  return m ? `/worn/${m[1]}-${m[2]}-${m[1] === "shoe" ? "feet" : m[1] === "watch" ? "wrist" : "legs"}.webp` : wornImage(url);
}

// The figure is laid out on the tops' own canvas (645 wide): the collar at 96, the waist tucked under the
// hem at 690, the trousers (drawn smaller than the tops) scaled up 1.4 from their waist at 168.
const CW = 645, COLLAR = 96, WAIST = 690, SCALE = 1.4, BOTTOM_WAIST = 168;
const px = (v: number) => `${((v / CW) * 100).toFixed(3)}%`;

// The same for every look, so another idea never moves or resizes anything: shorts simply end sooner.
const CH = 1970 - COLLAR;
const py = (v: number) => `${((v / CH) * 100).toFixed(3)}%`;

type Box = { left: string; top: string; width: string; height: string };
/** The parts of the figure, back to front: where the picture stands (x, y, width, height), and where in that the owner's own photo does. */
const PARTS: { slot: Slot; box: [number, number, number, number]; own: Box; from: string }[] = [
  { slot: SOCKS, box: [0, 1500, CW, 400], own: { left: "0%", top: "15%", width: "19%", height: "40%" }, from: "slide-in-from-bottom-2" },
  { slot: SHOES, box: [0, 1730, CW, 240], own: { left: "31%", top: "29%", width: "38%", height: "69%" }, from: "slide-in-from-bottom-2" },
  { slot: BOTTOM, box: [(CW - CW * SCALE) / 2, WAIST - BOTTOM_WAIST * SCALE, CW * SCALE, 1000 * SCALE], own: { left: "27%", top: "16.8%", width: "46%", height: "77.2%" }, from: "slide-in-from-bottom-2" },
  { slot: TOP, box: [0, 0, CW, 1000], own: { left: "16%", top: "13%", width: "68%", height: "70%" }, from: "slide-in-from-top-2" },
  { slot: WATCH, box: [519, 842, 128, 167], own: { left: "0%", top: "10%", width: "100%", height: "76%" }, from: "slide-in-from-right-2" },
];
/** Where each piece is tapped, in the order it is read, and where an empty place offers to fill it. */
const HITS: { slot: Slot; box: [number, number, number, number]; add: [number, number] }[] = [
  { slot: TOP, box: [20, COLLAR, 605, 734], add: [322, 420] },
  { slot: BOTTOM, box: [145, 830, 355, 790], add: [322, 1200] },
  { slot: WATCH, box: [505, 800, 140, 230], add: [583, 925] },
  { slot: SOCKS, box: [130, 1620, 385, 195], add: [70, 1660] },
  { slot: SHOES, box: [60, 1815, 525, 155], add: [322, 1890] },
];
const place = ([x, y, w, h]: [number, number, number, number]): Box => ({ left: px(x), top: py(y - COLLAR), width: px(w), height: py(h) });

/** One piece without its hanger, filling its box. `at` is where the owner's own photo (a plain rectangle) stands in it. */
export function WornPhoto({ piece, at, cover, onBody }: { piece: RailGarment; at?: Box; cover?: boolean; onBody?: boolean }) {
  if (!piece.image) return <span className="relative block size-full"><GarmentDrawing piece={piece} /></span>;
  const cut = isCutOut(piece.image);
  return (
    // eslint-disable-next-line @next/next/no-img-element
    <img
      key={piece.image}
      src={onBody ? bodyImage(piece.image) : wornImage(piece.image)}
      alt=""
      draggable={false}
      className={cut ? `size-full ${cover ? "object-cover" : "object-contain"}` : piece.cutout ? `object-contain ${at ? "absolute" : "size-full"}` : `rounded-lg object-cover ${at ? "absolute" : "size-full"}`}
      style={cut || !at ? undefined : { ...at }}
      onError={(e) => {
        // no worn picture: the hanging one, tried once (offline, both fail, and a second try would never stop)
        const el = e.currentTarget;
        if (!cut || !piece.image || el.dataset.fallback) return;
        el.dataset.fallback = "1";
        el.src = piece.image;
      }}
    />
  );
}

/** The whole outfit, as large as its box allows. `onTap` gets the slot of the piece clicked, `onAdd` that of an empty place. */
export function OutfitFigure({ look, onTap, onAdd, dark = false }: { look: DayLook; onTap?: (slot: Slot) => void; onAdd?: (slot: Slot) => void; dark?: boolean }) {
  return (
    // clipped: the pictures' transparent parts reach past the figure and would make the page scroll
    <div className="flex size-full items-center justify-center overflow-clip" style={{ containerType: "size" }}>
      <div className="relative" style={{ width: `min(100cqw, calc(100cqh * ${CW / CH}))`, aspectRatio: `${CW} / ${CH}` }}>
        {PARTS.map((part) => {
          const g = look[part.slot];
          return g && <Part key={part.slot} piece={g} part={part} />;
        })}
        {HITS.map(({ slot, box, add }) => {
          const g = look[slot];
          if (!g) {
            return onAdd && <span key={slot} className="absolute -translate-x-1/2 -translate-y-1/2" style={{ left: px(add[0]), top: py(add[1] - COLLAR) }}><AddPlace slot={slot} dark={dark} onAdd={() => onAdd(slot)} /></span>;
          }
          return (
            <button
              key={slot}
              type="button"
              disabled={!onTap}
              onClick={() => onTap?.(slot)}
              aria-label={onTap ? `${g.name}. Change ${SLOT_NAMES[slot]}` : g.name}
              title={g.name}
              className="absolute cursor-pointer rounded-2xl outline-none focus-visible:ring-2 focus-visible:ring-current disabled:cursor-default"
              style={place(box)}
            />
          );
        })}
      </div>
    </div>
  );
}

/** One place on the figure. A new piece slides in over the old one, which stays whole until the new picture is ready
 *  and then fades out (app/lib/outfit.dart), so the place never shows through and the old outline never vanishes at once. */
function Part({ piece, part: { box, own, from } }: { piece: RailGarment; part: (typeof PARTS)[number] }) {
  const reduced = useReducedMotion();
  const [now, setNow] = React.useState(piece);
  const [old, setOld] = React.useState<RailGarment | null>(null);
  if (piece !== now) {
    if (piece.id !== now.id) setOld(now); // another piece; else the same one, changed
    setNow(piece);
  }
  const top = React.useRef<HTMLSpanElement>(null), under = React.useRef<HTMLSpanElement>(null), fade = React.useRef<Animation | null>(null);
  React.useLayoutEffect(() => {
    // a quick swap back can hand the fading picture the top again: it shows whole
    fade.current?.cancel();
    fade.current = null;
    if (!old) return;
    let live = true;
    const gone = () => { if (live) setOld(null); };
    const img = top.current?.querySelector("img");
    // ponytail: waits 0.8 s at most, so an old piece never stays stuck under a picture that won't decode; a slower one
    // shows through until it arrives
    const ready = img ? Promise.race([img.decode().catch(() => {}), new Promise((r) => window.setTimeout(r, 800))]) : Promise.resolve();
    void ready.then(() => {
      const el = under.current;
      if (!live) return;
      if (reduced || !el) return gone();
      fade.current = el.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 160, easing: "ease-out", fill: "forwards" });
      void fade.current.finished.then(gone, () => {});
    });
    return () => { live = false; };
  }, [old, reduced]);

  // one class for both, so the span the old piece already has is kept as it is (its picture stays decoded)
  const at = place(box), cls = `pointer-events-none absolute block animate-in ${from} duration-200 motion-reduce:animate-none`;
  return (
    <>
      {old && <span ref={under} key={old.id} className={cls} style={at}><WornPhoto piece={old} at={own} onBody /></span>}
      <span ref={top} key={now.id} className={cls} style={at}><WornPhoto piece={now} at={own} onBody /></span>
    </>
  );
}

/** A place the closet has nothing for: it stays, and offers to add one. */
function AddPlace({ slot, dark, onAdd }: { slot: Slot; dark: boolean; onAdd: () => void }) {
  return (
    <span className="flex flex-col items-center gap-[3px]">
      <GlassButton dark={dark} radius={28} onClick={onAdd} aria-label={`Add ${SLOT_NAMES[slot]}`} className="flex size-11 shrink-0 items-center justify-center">
        <Plus aria-hidden="true" className="size-5 opacity-70" />
      </GlassButton>
      <span aria-hidden="true" className="text-[11px] font-semibold leading-tight opacity-80">{SLOT_TITLES[slot]}</span>
    </span>
  );
}

const WEEKDAYS = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"] as const;
const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"] as const;
export const weekday = (d: Date) => WEEKDAYS[d.getDay()]!;
export const monthOf = (d: Date) => MONTHS[d.getMonth()]!;
const headline = (d: Date) => ["MAKE", weekday(d).toUpperCase(), "YOURS"];

/** "MAKE / TUESDAY / YOURS", big and faint, as wide as its box; or other `words` in its place ("YOUR / FIRST / LOOK"). */
export function DayHeadline({ day, ink, words }: { day: Date; ink: string; words?: string[] }) {
  const lines = words ?? headline(day), widest = Math.max(...lines.map((l) => l.length));
  return (
    <div aria-hidden="true" className="absolute inset-x-5 inset-y-3 flex items-center justify-center" style={{ containerType: "size" }}>
      <div className="text-center font-black leading-none tracking-tight" style={{ color: ink, opacity: 0.085, fontSize: `min(${(142 / widest).toFixed(2)}cqw, 32cqh)` }}>
        {lines.map((l) => <div key={l}>{l}</div>)}
      </div>
    </div>
  );
}

/** The look in one line, for the shared text. */
export const lookInWords = (look: DayLook) => SLOTS.filter((s) => look[s]).map((s) => look[s]!.name.replaceAll(" · ", ", ")).join(" + ");

const loadImage = (url: string) =>
  new Promise<HTMLImageElement | null>((done) => {
    const img = new Image();
    img.onload = () => done(img);
    img.onerror = () => done(null);
    img.src = url;
  });

/** A 1080 × 1350 picture of the look on its sky, as PNG. */
export async function lookPicture({ look, day, sky, isDay, caption }: { look: DayLook; day: Date; sky: Sky; isDay: boolean; caption: string }): Promise<Blob> {
  const W = 1080, H = 1350, canvas = document.createElement("canvas");
  canvas.width = W;
  canvas.height = H;
  const c = canvas.getContext("2d");
  if (!c) throw new Error("No canvas");
  const tone = skyLook(sky, isDay), font = getComputedStyle(document.body).fontFamily;
  paintSky(c, W, H, sky, isDay, 3);
  c.textAlign = "center";
  c.textBaseline = "middle";
  c.fillStyle = tone.ink;
  c.globalAlpha = 0.085;
  c.font = `900 ${Math.min(210, (1500 / Math.max(...headline(day).map((l) => l.length))) | 0)}px ${font}`;
  headline(day).forEach((l, i) => c.fillText(l, W / 2, 640 + (i - 1) * 210));
  c.globalAlpha = 1;

  const draw = async (g: RailGarment, cut: [number, number, number, number], own: [number, number, number, number]) => {
    if (!g.image) {
      const [x, y, w, h] = cut, k = Math.min(w / 200, h / 310);
      c.save();
      c.translate(x + (w - 200 * k) / 2, y);
      c.scale(k, k);
      c.fillStyle = g.color ?? "#8a8f98";
      for (const d of garmentPaths(g.kind ?? "tee")) c.fill(new Path2D(d));
      c.restore();
      return;
    }
    const img = await loadImage(bodyImage(g.image));
    if (!img) return;
    const isCut = isCutOut(g.image), [x, y, w, h] = isCut ? cut : own, whole = isCut || !!g.cutout; // the owner's cut-out stands whole in its place
    const k = (whole ? Math.min : Math.max)(w / img.naturalWidth, h / img.naturalHeight), iw = img.naturalWidth * k, ih = img.naturalHeight * k;
    c.save();
    if (!whole) { c.beginPath(); c.roundRect(x, y, w, h, 24); c.clip(); }
    c.drawImage(img, x + (w - iw) / 2, y + (h - ih) / 2, iw, ih);
    c.restore();
  };
  const k = 0.58, left = W / 2 - (CW * k) / 2, top = 110;
  const on = (x: number, y: number, w: number, h: number): [number, number, number, number] => [left + x * k, top + (y - COLLAR) * k, w * k, h * k];
  for (const { slot, box: [x, y, w, h], own } of PARTS) {
    const g = look[slot], part = (v: string) => parseFloat(v) / 100;
    if (g) await draw(g, on(x, y, w, h), on(x + part(own.left) * w, y + part(own.top) * h, part(own.width) * w, part(own.height) * h));
  }
  c.fillStyle = tone.ink;
  c.font = `600 38px ${font}`;
  c.fillText(caption, W / 2, 1275, 980);
  return new Promise((done, fail) => canvas.toBlob((b) => (b ? done(b) : fail(new Error("No picture"))), "image/png"));
}
