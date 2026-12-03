"use client";

// "Add a piece" with a photo (app/lib/add_flow.dart): a few tips, then a photo, its background cut away in the browser
// ("Making your cut-out"), and a review: what kind of piece, its colour, pattern and fit (read from the photo), the
// occasions it is for, then Save. No photo? One of the drawings (add-piece-dialog.tsx). The same review edits a piece
// later, and cuts its photo out again.
import * as React from "react";
import { Camera, Check, ChevronDown, ClipboardPaste, Eraser, Hand, ImageIcon, Link2, Loader2, Paintbrush, Plus, RotateCcw, Sparkles, Undo2, X } from "lucide-react";
import { shrink } from "@/components/add-piece-dialog";
import { appleSafari } from "@/components/closet/apple.ts";
import { isPhoto } from "@/components/closet/backup";
import { OCCASIONS, RAIL_CATEGORIES, TYPES, startingCloset } from "@/components/closet/catalog";
import { classesOf, subjectOf, warmModels } from "@/components/closet/clothes-model";
import { CLOTHES, COLOURS, MASK_SIDE, PATTERNS, alreadyCut, autoMask, brush, cropOf, exposureOf, facesRight, hasPerson, maskArea, readPiece, softAlpha, tapMask, type Classes, type Mask, type Pix } from "@/components/closet/cutout.ts";
import { FullDialog, OUTLINE, QUIET, SOLID, chip } from "@/components/closet/full-dialog";
import { OutfitFigure, WornPhoto, wornImage } from "@/components/closet/outfit";
import { legsCut, shortSleeves, studio, studioCut, type StudioView } from "@/components/closet/studio.ts";
import { BOTTOM, SHOES, SOCKS, TOP, WATCH } from "@/components/closet/stylist.ts";
import type { RailGarment } from "@/components/ui/product-rail-gallery";

const FITS = ["Fitted", "Regular", "Relaxed", "Oversized"];
/** The big word behind a piece being reviewed. */
const CATEGORY_WORDS: Record<string, string> = { [TOP]: "TOPS", [BOTTOM]: "BOTTOMS", [SOCKS]: "SOCKS", [SHOES]: "SHOES", [WATCH]: "WATCHES" };
const STEPS = ["Finding the clothes", "Lifting it off the background", "Tidying the edges"];
/** How far down the clothes or object the first look aims, in percent: a top high up, trousers low. */
export const aimFor = (category: string) => (category === TOP ? 30 : category === BOTTOM ? 65 : 50);

/** What the models say of a photo: the clothes (a person in it), else the object at its middle. The last photo's
 * answer is kept, so a second look at it (React runs a page's effects twice while developing) doesn't wait again. */
let lastModels: { photo: string; models: Promise<{ cls?: Classes; subject?: Mask }> } | undefined;
function modelsOf(pix: Pix, photo: string): Promise<{ cls?: Classes; subject?: Mask }> {
  if (alreadyCut(pix)) return Promise.resolve({}); // cut out already: nothing for the models to do
  if (lastModels?.photo !== photo) {
    lastModels = { photo, models: classesOf(pix).then(async (cls) => ({ cls, subject: cls && hasPerson(cls) ? undefined : await subjectOf(pix) })) };
  }
  return lastModels.models;
}

/** "Navy shirt", "Red checked shirt", "Printed T-shirt". */
export function autoName(colour?: string, pattern?: string, type?: string) {
  const kind = type ?? "Piece", what = kind === "T-shirt" ? kind : kind.toLowerCase();
  const look = !pattern || pattern === "Solid" ? "" : `${pattern.toLowerCase()} `;
  if (!colour || colour === "Multicolour") return look ? `${look[0]!.toUpperCase()}${look.slice(1)}${what}` : kind;
  return `${colour} ${look}${what}`;
}

/** The owner's photo of a piece that a cut-out can be made from. */
export const photoOf = (g: RailGarment) => g.original ?? (isPhoto(g.image) && !g.cutout ? g.image : undefined);

// ---- pictures -------------------------------------------------------------------------------------

export const loadImg = (url: string) =>
  new Promise<HTMLImageElement>((ok, no) => {
    const img = new Image();
    img.onload = () => ok(img);
    img.onerror = () => no(new Error("That file is not an image."));
    img.src = url;
  });

/** The picture's pixels with its long side at most `side`. */
export function pixOf(img: HTMLImageElement, side: number): Pix {
  const k = Math.min(1, side / Math.max(img.naturalWidth, img.naturalHeight));
  const w = Math.max(1, Math.round(img.naturalWidth * k)), h = Math.max(1, Math.round(img.naturalHeight * k));
  const c = Object.assign(document.createElement("canvas"), { width: w, height: h }).getContext("2d", { willReadFrequently: true })!;
  c.drawImage(img, 0, 0, w, h);
  return { w, h, rgba: c.getImageData(0, 0, w, h).data };
}

/** The mask as a picture with a soft edge just inside it (softAlpha), drawn over the photo with destination-in: clean edges, no halo. */
function maskCanvas(m: Mask, w: number, h: number) {
  const canvas = Object.assign(document.createElement("canvas"), { width: w, height: h }), c = canvas.getContext("2d")!;
  const data = c.createImageData(w, h), a = softAlpha(m, w, h);
  for (let k = 0; k < m.length; k++) data.data[k * 4 + 3] = a[k]!;
  c.putImageData(data, 0, 0);
  return canvas;
}

/** The photo with only the piece left, cropped round it with a little air (or to `crop`), as a data URL. `gain` brightens a
 *  dim photo (exposureOf); `mirror` turns it left to right. */
function cutoutUrl(img: HTMLImageElement, m: Mask, mw: number, mh: number, gain = 1, crop = cropOf(m, mw, mh), mirror = false) {
  const W = img.naturalWidth, H = img.naturalHeight, [x0, y0, x1, y1] = [Math.floor(crop[0] * W), Math.floor(crop[1] * H), Math.ceil(crop[2] * W), Math.ceil(crop[3] * H)];
  const canvas = Object.assign(document.createElement("canvas"), { width: x1 - x0, height: y1 - y0 }), c = canvas.getContext("2d")!;
  if (mirror) c.setTransform(-1, 0, 0, 1, x1 - x0, 0);
  if (gain > 1) c.filter = `brightness(${gain})`;
  c.drawImage(img, -x0, -y0);
  c.filter = "none";
  // the small mask stretched smoothly over the photo: soft, not stair-stepped, edges
  c.globalCompositeOperation = "destination-in";
  c.imageSmoothingQuality = "high";
  c.drawImage(maskCanvas(m, mw, mh), -x0, -y0, W, H);
  const webp = canvas.toDataURL("image/webp", 0.9);
  return webp.startsWith("data:image/webp") ? webp : canvas.toDataURL("image/png");
}

/** A cut-out as the studio needs it: its photo, its mask and what the clothes model saw. */
type Shot = { img: HTMLImageElement; m: Mask; w: number; h: number; cls?: Classes };

/** `views` of a new top or bottom as the closet's own look (studio.ts), as pictures; null when the closet has none like it or the photo says too little: then its photo hangs.
 *  `back`: a photo of its back, for what is printed there. */
async function studioPictures(g: { slot: string; type?: string; name: string; fit?: string }, front: Shot, gain: number, views: readonly StudioView[], back?: Shot): Promise<string[] | null> {
  const cut = g.slot === BOTTOM ? legsCut(g.type, g.name, g.fit) : studioCut(g.type, g.name, front.m, front.w, front.h, front.cls), out: string[] = [];
  if (!cut) return null;
  const of = new Map<Shot, Pix>();
  for (const view of views) {
    // a bottom's own back photo is only another light on the same cloth: no print comes from it
    const shot = view === "back" && back && g.slot !== BOTTOM ? back : front, photo = of.get(shot) ?? pixOf(shot.img, 1400), t = pixOf(await loadImg(`/studio/${cut}-${view}.webp`), 1000);
    of.set(shot, photo);
    const made = studio(t, cut, view, photo, shot.m, shot.w, shot.h, { cls: shot.cls, exposure: Math.round(gain * 100), own: view === "front" || shot === back });
    if (!made) return null;
    const canvas = Object.assign(document.createElement("canvas"), { width: made.w, height: made.h });
    canvas.getContext("2d")!.putImageData(new ImageData(new Uint8ClampedArray(made.rgba), made.w, made.h), 0, 0);
    const webp = canvas.toDataURL("image/webp", 0.9);
    out.push(webp.startsWith("data:image/webp") ? webp : canvas.toDataURL("image/png"));
    await new Promise((r) => window.setTimeout(r)); // the page breathes between two
  }
  return out;
}

/** The batch cut-out: the piece cut out of its photo with the first look alone, `g`, a top or a bottom, in the studio look (not when the clothes model didn't run: nobody looks, and the colours alone can take a face for the piece); null when nothing sensible was found. */
export async function cutOut(url: string, category: string, g?: RailGarment): Promise<Pick<RailGarment, "image" | "backImage" | "sideImage" | "colour" | "pattern"> | null> {
  const img = await loadImg(url), pix = pixOf(img, MASK_SIDE), { cls, subject } = await modelsOf(pix, url), look = autoMask(pix, cls, subject, aimFor(category));
  if (!look.found) return null;
  const gain = exposureOf(pix) / 100, made = g && (category === TOP || category === BOTTOM) && (cls || alreadyCut(pix)) ? await studioPictures({ slot: category, name: g.name, fit: g.fit, type: g.type ?? (category === TOP && shortSleeves(look.mask, pix.w, pix.h, cls) ? "T-shirt" : undefined) }, { img, m: look.mask, w: pix.w, h: pix.h, cls }, gain, ["front", "back", "side"]) : null;
  return { image: made?.[0] ?? cutoutUrl(img, look.mask, pix.w, pix.h, gain), backImage: made?.[1], sideImage: made?.[2], ...readPiece(pix, look.mask) };
}

/** Photos of a new piece's back and side, as data URLs. */
export type Views = { back?: string; side?: string };
/** They as cut out (null: it didn't come away from its background). */
type Sides = { [face in keyof Views]?: (Shot & { mirror: boolean }) | null };
const FACES = ["back", "side"] as const;

/** The back and the side by the first look alone (a tap changes only the front); `each` hears after each. A side photo
 *  turned to the right is mirrored: the 360° shows the piece's left. */
async function cutSides(views: Views, category: string, each: (s: Sides) => void) {
  let sides: Sides = {};
  for (const face of FACES) {
    const url = views[face];
    if (!url) continue;
    sides = { ...sides, [face]: null };
    try {
      const img = await loadImg(url), pix = pixOf(img, MASK_SIDE), { cls, subject } = await modelsOf(pix, url);
      const { mask: m, found } = autoMask(pix, cls, subject, aimFor(category)), area = maskArea(m);
      if (found && area > 0 && area < m.length) sides = { ...sides, [face]: { img, m, w: pix.w, h: pix.h, cls, mirror: face === "side" && facesRight(cls, pix.w) } };
    } catch { /* an unreadable photo */ }
    each(sides);
  }
  return sides;
}

const fitRect = (iw: number, ih: number, bw: number, bh: number) => {
  const k = Math.min(bw / iw, bh / ih), w = iw * k, h = ih * k;
  return { x: (bw - w) / 2, y: (bh - h) / 2, w, h };
};

// ---- tips -----------------------------------------------------------------------------------------

const CLOSET = startingCloset();
const TEE = wornImage(CLOSET[TOP]![0]!.image!);
const LOOK = { [TOP]: CLOSET[TOP]![0], [BOTTOM]: CLOSET[BOTTOM]![1], [WATCH]: CLOSET[WATCH]![1], [SOCKS]: CLOSET[SOCKS]![0], [SHOES]: CLOSET[SHOES]![0] };
const TIPS = [
  ["flat", "Lay it flat", "Floor or bed"],
  ["worn", "Wear it", "Mirror, one hand"],
  ["busy", "Busy room", "We cut it out"],
  ["hidden", "Half hidden", "Arms in the way"],
] as const;

/** Example photos drawn from the closet's own pictures, with a tick, a cross or a sparkle on each; `only` picks some by index. */
export function TipGrid({ only = [0, 1, 2, 3] }: { only?: number[] }) {
  return (
    <ul className={`mx-auto grid w-full gap-x-2.5 gap-y-3 ${only.length === 1 ? "max-w-[180px] grid-cols-1" : "max-w-[370px] grid-cols-2"}`}>
      {only.map((i) => {
        const [kind, title, note] = TIPS[i]!;
        const tee = <img src={TEE} alt="" draggable={false} className="absolute inset-0 size-full object-contain p-3.5" />; // eslint-disable-line @next/next/no-img-element
        return (
          <li key={kind} aria-label={`${title}: ${note}`}>
            <div aria-hidden="true" className="relative aspect-[0.82] overflow-hidden rounded-2xl">
              {kind === "flat" && <><span className="absolute inset-0" style={{ background: "repeating-linear-gradient(to bottom, transparent 0 calc(20% - 1px), rgba(0,0,0,.13) calc(20% - 1px) 20%), linear-gradient(90deg, #c89b6a, #b3824f)" }} />{tee}</>}
              {kind === "worn" && <><span className="absolute inset-0 bg-[#edebe6]" /><span className="absolute inset-x-[18px] bottom-1 top-2.5"><OutfitFigure look={LOOK} /></span></>}
              {kind === "busy" && <><span className="absolute inset-0" style={{ background: "radial-gradient(40% 18% at 20% 25%, #8b8375, transparent), radial-gradient(35% 14% at 80% 70%, #d9b46a, transparent), radial-gradient(45% 20% at 60% 15%, #a79d8c, transparent), radial-gradient(30% 22% at 30% 85%, #59544b, transparent), #6f6a60" }} />{tee}</>}
              {kind === "hidden" && <><span className="absolute inset-0 bg-[#e3e1dc]" />{tee}<span className="absolute left-[-10%] top-[66%] h-[16%] w-[80%] origin-left -rotate-[24deg] rounded-full bg-[#c99a7a]" /><span className="absolute right-[-10%] top-[70%] h-[16%] w-[70%] origin-right rotate-[25deg] rounded-full bg-[#c99a7a]" /></>}
              <span className={`absolute right-2 top-2 flex size-[26px] items-center justify-center rounded-full border-[1.5px] border-white ${kind === "busy" ? "bg-[#f08a24] text-white" : kind === "hidden" ? "bg-[#e5484d] text-white" : "bg-white text-[#111113]"}`}>
                {kind === "busy" ? <Sparkles className="size-4" /> : kind === "hidden" ? <X className="size-4" /> : <Check className="size-4" />}
              </span>
            </div>
            <p className="mt-1.5 text-[13.5px] font-semibold">{title}</p>
            <p className={`text-xs ${kind === "hidden" ? "text-[#e5484d]" : "text-muted-foreground"}`}>{note}</p>
          </li>
        );
      })}
    </ul>
  );
}

/** "Paste a cut-out": a piece copied out of a photo (on an iPhone: touch and hold it, Copy), by the button (`paste`) or with
 *  Ctrl+V anywhere while `on`. `take` gets the picture; `fail` why there is none. */
function usePaste(on: boolean, take: (file: File) => unknown, fail: (why: string) => void) {
  const takeRef = React.useRef(take);
  takeRef.current = take;
  React.useEffect(() => {
    if (!on) return;
    const onPaste = (e: ClipboardEvent) => {
      const file = [...(e.clipboardData?.files ?? [])].find((f) => f.type.startsWith("image/"));
      if (!file) return;
      e.preventDefault();
      takeRef.current(file);
    };
    window.addEventListener("paste", onPaste);
    return () => window.removeEventListener("paste", onPaste);
  }, [on]);
  return async () => {
    fail("");
    try {
      for (const item of await navigator.clipboard.read()) {
        const type = item.types.find((t) => t.startsWith("image/"));
        if (type) return void take(new File([await item.getType(type)], "pasted", { type }));
      }
      fail("Nothing to paste yet: copy a piece first.");
    } catch {
      fail("Couldn't read the clipboard: tap Paste when your phone asks, or press Ctrl+V on a computer.");
    }
  };
}

/** The first page of "Add a piece": what makes a good photo, and where to get one. `onPhoto` gets it as a data URL, and whether it was pasted. */
export function AddSheet({ onClose, onPhoto, onDrawing, onLink }: {
  onClose: () => void;
  onPhoto: (photo: string, pasted: boolean) => void;
  onDrawing: () => void;
  /** "Paste a link" (link-flow.tsx); absent while Shopping is off. */
  onLink?: () => void;
}) {
  const gallery = React.useRef<HTMLInputElement>(null), camera = React.useRef<HTMLInputElement>(null);
  const [busy, setBusy] = React.useState(false), [error, setError] = React.useState("");
  React.useEffect(() => { warmModels(); }, []); // the models load while a photo is picked
  const take = async (file?: File, pasted = false) => {
    if (!file) return;
    setBusy(true);
    setError("");
    try { onPhoto(await shrink(file, 1400), pasted); } catch (e) { setError(e instanceof Error ? e.message : "Could not read that photo."); }
    setBusy(false);
  };
  const paste = usePaste(true, (file) => take(file, true), setError);
  const input = (ref: React.RefObject<HTMLInputElement | null>, label: string, capture?: "environment") => (
    <input ref={ref} type="file" accept="image/*" capture={capture} aria-label={label} tabIndex={-1} className="sr-only" onChange={(e) => { void take(e.target.files?.[0]); e.target.value = ""; }} />
  );
  return (
    <FullDialog title="Add a piece" onClose={onClose} layer="z-[70]">
      <div className="flex flex-col gap-4 px-5 pb-6 pt-1">
        <p className="text-center text-[13.5px] text-muted-foreground">One piece, all of it in the photo, in good light.</p>
        <TipGrid />
        {input(gallery, "Choose a photo")}
        {input(camera, "Take a photo", "environment")}
        <button type="button" disabled={busy} onClick={() => gallery.current?.click()} className={SOLID}>{busy ? <Loader2 aria-hidden="true" className="size-5 animate-spin" /> : <ImageIcon aria-hidden="true" className="size-5" />} Choose a photo</button>
        <button type="button" disabled={busy} onClick={() => camera.current?.click()} className={`${OUTLINE} -mt-1.5`}><Camera aria-hidden="true" className="size-5" /> Take a photo</button>
        <button type="button" disabled={busy} onClick={() => void paste()} className={`${OUTLINE} -mt-1.5`}><ClipboardPaste aria-hidden="true" className="size-5" /> Paste a cut-out</button>
        <p className="-mt-2 text-center text-[12.5px] text-muted-foreground">On iPhone, touch and hold the piece in a photo, tap Copy, then paste it here.</p>
        {onLink && (
          <>
            <button type="button" disabled={busy} onClick={onLink} className={`${OUTLINE} -mt-1.5`}><Link2 aria-hidden="true" className="size-5" /> Paste a link</button>
            <p className="-mt-2 text-center text-[12.5px] text-muted-foreground">Bought it online? Copy the product’s link in the store, then tap here.</p>
          </>
        )}
        {error && <p role="alert" className="text-center text-sm text-red-600 dark:text-red-400">{error}</p>}
        <button type="button" onClick={onDrawing} className={`${QUIET} -mt-2 self-center`}>No photo? Pick a drawing</button>
      </div>
    </FullDialog>
  );
}

// ---- review ---------------------------------------------------------------------------------------

/** `cls`: what the clothes model says of each pixel; `subject`: the object model's mask (each absent when it didn't run); `gain`: how much a dim photo is brightened (exposureOf), read once. */
type Cut = { pix: Pix; img: HTMLImageElement; first: Mask; cls?: Classes; subject?: Mask; gain: number };

/** A pill that opens a list of choices (a native select under it). */
function Pick({ label, value, options, onPick, dot }: { label: string; value?: string; options: string[]; onPick: (v: string) => void; dot?: string }) {
  return (
    <label className="relative inline-flex min-h-10 cursor-pointer items-center gap-1.5 rounded-full bg-foreground/[.07] pl-3 pr-2 text-[13.5px] font-medium focus-within:ring-2 focus-within:ring-ring">
      {dot !== undefined && <span aria-hidden="true" className="size-3.5 rounded-full border border-foreground/25" style={{ background: dot }} />}
      <span className={value ? "" : "text-muted-foreground"}>{value ?? label}</span>
      <ChevronDown aria-hidden="true" className="size-4 text-muted-foreground" />
      <select aria-label={label} value={value ?? ""} onChange={(e) => onPick(e.target.value)} className="absolute inset-0 cursor-pointer opacity-0">
        {!value && <option value="" disabled>{label}</option>}
        {options.map((o) => <option key={o} value={o}>{o}</option>)}
      </select>
    </label>
  );
}

/** The review page for a new photo, or to edit `piece` (and cut its photo out again). `onSave` gets its category and the piece. */
export function PieceReview({ category, photo: firstPhoto, pasted = false, piece, draft, views, auto = false, onSave, onClose }: {
  category: string;
  /** The photo to cut out (a data URL); absent keeps the piece's picture as it is. */
  photo?: string;
  /** It came from the clipboard, most likely cut out already. */
  pasted?: boolean;
  piece?: RailGarment;
  /** What a store already said of a new piece (link-flow.tsx): its name, type, colour, size, link… */
  draft?: Partial<RailGarment>;
  views?: Views;
  /** It saves itself once its cut-out is made (a piece just bought); one that didn't come away is left to the owner. */
  auto?: boolean;
  onSave: (category: string, piece: RailGarment) => void;
  onClose: () => void;
}) {
  const known = piece ?? draft;
  const [cat, setCat] = React.useState(category);
  const [photo, setPhoto] = React.useState(firstPhoto);
  const [name, setName] = React.useState<string | null>(known?.name || null); // null: follows the chips
  const [type, setType] = React.useState(piece ? piece.type : draft?.type ?? TYPES[category]?.[0]);
  const [colour, setColour] = React.useState(known?.colour), [pattern, setPattern] = React.useState(known?.pattern);
  const [fit, setFit] = React.useState(piece || category === TOP || category === BOTTOM ? known?.fit : undefined);
  // chosen by the owner, or said by the store: no longer read from the photo
  const chosen = React.useRef({ colour: !!known?.colour, pattern: piece ? !!piece.colour : !!draft?.pattern });
  const [details, setDetails] = React.useState(known?.details ?? []);
  const [tags, setTags] = React.useState<string[]>(known?.tags ?? []);
  const [occasions, setOccasions] = React.useState(() => [...OCCASIONS, ...(known?.tags ?? []).filter((t) => !OCCASIONS.includes(t))]);
  const [newTag, setNewTag] = React.useState<string | null>(null);
  // On an iPhone or iPad, Safari's own lift comes first (the page further down); ours is the other way there. NOT TESTED:
  // there is no iPhone or iPad here, so neither that iOS offers Copy Subject on this picture nor that its answer pastes
  // with a clear background has been seen. What is checked: which browsers get that page, and that ours still works.
  const [apple] = React.useState(() => appleSafari(navigator));
  const [lifting, setLifting] = React.useState(!!firstPhoto && !pasted && !draft && apple);
  /** The photo a pasted cut-out was lifted from, kept so it can be cut again. */
  const [from, setFrom] = React.useState<string | undefined>();
  // the cut-out
  const [making, setMaking] = React.useState(!!firstPhoto && !lifting);
  const [step, setStep] = React.useState(0);
  const [cut, setCut] = React.useState<Cut | null>(null);
  const [mask, setMask] = React.useState<Mask | null>(null);
  const maskRef = React.useRef(mask);
  maskRef.current = mask;
  const history = React.useRef<Mask[]>([]);
  const [found, setFound] = React.useState(true);
  const [tool, setTool] = React.useState<"tap" | "erase" | "keep">("tap");
  const [saving, setSaving] = React.useState(false), [error, setError] = React.useState("");
  const canvasRef = React.useRef<HTMLCanvasElement>(null);
  const shown = React.useRef({ x: 0, y: 0, w: 1, h: 1 });
  const stroke = React.useRef<{ id: number; x: number; y: number; moved: boolean } | null>(null);
  const editing = !!piece;
  // the back and the side of a new piece, cut out once the front is there
  const [sides, setSides] = React.useState<Sides>({}), sidesRead = React.useRef<Promise<Sides> | null>(null);
  React.useEffect(() => {
    if (cut && views && !piece) sidesRead.current ??= cutSides(views, category, setSides);
  }, [cut, views, piece, category]);
  // a long press: `hold` waits for it, `peek` shows the whole photo faintly meanwhile, `asking` while the model looks
  const hold = React.useRef(0);
  const [peek, setPeek] = React.useState(false), [asking, setAsking] = React.useState(false);
  const lift = React.useRef(0); // the latest one; whatever else changes the cut-out drops its answer
  const dropLift = () => { lift.current++; setAsking(false); };
  const endHold = () => { window.clearTimeout(hold.current); setPeek(false); };
  React.useEffect(() => () => { window.clearTimeout(hold.current); lift.current++; }, []);

  /** The piece's colour and pattern again, unless the owner chose them. */
  const readAgain = React.useCallback((m: Mask, c: Cut) => {
    if (!maskArea(m)) return;
    const read = readPiece(c.pix, m);
    if (!chosen.current.colour) setColour(read.colour);
    if (!chosen.current.pattern) setPattern(read.pattern);
  }, []);

  React.useEffect(() => {
    if (!photo || !making) return;
    let gone = false;
    const began = performance.now(), ticker = window.setInterval(() => setStep((s) => Math.min(s + 1, STEPS.length - 1)), 650);
    (async () => {
      try {
        const img = await loadImg(photo), pix = pixOf(img, MASK_SIDE);
        await new Promise((r) => window.setTimeout(r, 30)); // the making screen paints before the work
        const { cls, subject } = await modelsOf(pix, photo), look = autoMask(pix, cls, subject, aimFor(category));
        // long enough to see it happen, never longer than the work
        const rest = 1200 - (performance.now() - began);
        if (rest > 0) await new Promise((r) => window.setTimeout(r, rest));
        if (gone) return;
        const c = { pix, img, first: look.mask, cls, subject, gain: exposureOf(pix) / 100 };
        history.current = [];
        setCut(c);
        setMask(look.mask);
        setFound(look.found);
        if (category === TOP && !draft && !piece && shortSleeves(look.mask, pix.w, pix.h, cls)) setType("T-shirt"); // likelier than the first in the list, a shirt
        readAgain(look.mask, c);
        setMaking(false);
      } catch {
        if (gone) return;
        setError("Could not read that photo.");
        setMaking(false);
        setPhoto(undefined);
      } finally {
        window.clearInterval(ticker);
      }
    })();
    return () => { gone = true; window.clearInterval(ticker); };
  }, [photo, making, readAgain, category, draft, piece]);

  // the preview: the piece alone, and what was taken away faintly to aim at. Drawn on every brush dab, so it keeps its
  // two canvases: setting a canvas's size clears it and makes it anew even when the size is the same.
  const offRef = React.useRef<HTMLCanvasElement | null>(null);
  const draw = React.useCallback(() => {
    const canvas = canvasRef.current, box = canvas?.parentElement;
    if (!canvas || !box || !cut || !mask) return;
    const { width: bw, height: bh } = box.getBoundingClientRect(), dpr = window.devicePixelRatio || 1;
    const W = Math.round(bw * dpr), H = Math.round(bh * dpr), off = (offRef.current ??= document.createElement("canvas"));
    for (const k of [canvas, off]) if (k.width !== W || k.height !== H) Object.assign(k, { width: W, height: H });
    const c = canvas.getContext("2d")!, o = off.getContext("2d")!, r = fitRect(cut.img.naturalWidth, cut.img.naturalHeight, bw, bh);
    shown.current = r;
    c.clearRect(0, 0, W, H);
    o.clearRect(0, 0, W, H);
    c.save();
    c.setTransform(dpr, 0, 0, dpr, 0, 0);
    if (tool !== "tap" || !found || peek || asking) {
      c.globalAlpha = 0.2;
      c.drawImage(cut.img, r.x, r.y, r.w, r.h);
    }
    c.restore();
    o.save(); // each draw starts from the canvas's first settings, as a new canvas did
    o.setTransform(dpr, 0, 0, dpr, 0, 0);
    if (cut.gain > 1) o.filter = `brightness(${cut.gain})`;
    o.drawImage(cut.img, r.x, r.y, r.w, r.h);
    o.filter = "none";
    o.globalCompositeOperation = "destination-in";
    o.imageSmoothingQuality = "high";
    o.drawImage(maskCanvas(mask, cut.pix.w, cut.pix.h), r.x, r.y, r.w, r.h);
    o.restore();
    c.drawImage(off, 0, 0);
  }, [cut, mask, tool, found, peek, asking]);
  const drawRef = React.useRef(draw);
  drawRef.current = draw;
  React.useLayoutEffect(draw, [draw]);
  // one observer for each cut (the canvas exists once there is a cut), not a new one, and a second draw, on every dab
  React.useEffect(() => {
    const box = canvasRef.current?.parentElement;
    if (!box) return;
    const ro = new ResizeObserver(() => drawRef.current());
    ro.observe(box);
    return () => ro.disconnect();
  }, [cut]);

  /** A point on the preview, in the mask's own pixels. */
  const at = (e: React.PointerEvent) => {
    const r = shown.current, b = e.currentTarget.getBoundingClientRect(), x = e.clientX - b.left - r.x, y = e.clientY - b.top - r.y;
    if (!cut || x < 0 || y < 0 || x > r.w || y > r.h) return null;
    return [Math.min(cut.pix.w - 1, Math.floor((x / r.w) * cut.pix.w)), Math.min(cut.pix.h - 1, Math.floor((y / r.h) * cut.pix.h))] as const;
  };
  const dab = (e: React.PointerEvent) => {
    const p = at(e), m = maskRef.current;
    if (!p || !m || !cut) return;
    const copy = Uint8Array.from(m);
    brush(copy, cut.pix.w, cut.pix.h, p[0], p[1], Math.max(3, Math.floor(Math.max(cut.pix.w, cut.pix.h) / 28)), tool === "keep");
    setMask(copy);
  };
  const setOwnMask = (m: Mask) => {
    dropLift();
    if (maskRef.current) history.current.push(maskRef.current);
    setMask(m);
    if (cut) readAgain(m, cut);
  };
  /** A long press: the thing under the pointer comes away. The tap's own path (tapMask), with the object model pointed at
   *  that spot instead of the photo's middle; on a person's clothes the clothes model has said it all already. */
  const liftAt = async (x: number, y: number) => {
    if (!cut) return;
    const { pix, cls } = cut, mine = ++lift.current;
    navigator.vibrate?.(15);
    setAsking(true);
    const known = alreadyCut(pix) || (cls && hasPerson(cls) && cls[y * pix.w + x] === CLOTHES);
    const subject = known ? undefined : await subjectOf(pix, { x: (x + 0.5) / pix.w, y: (y + 0.5) / pix.h });
    if (mine === lift.current) setOwnMask(tapMask(pix, x, y, cls, subject ?? cut.subject));
  };

  /** Safari's own cut-out, pasted over the photo it was lifted from; a plain photo is cut out here as usual. */
  const pasteOver = async (file: File) => {
    try {
      const cutout = await shrink(file, 1400);
      setFrom(photo);
      setPhoto(cutout);
      startMaking();
    } catch (e) {
      setError(e instanceof Error ? e.message : "Could not read that photo.");
    }
  };
  const startMaking = () => { setError(""); setLifting(false); setStep(0); setMaking(true); };
  const paste = usePaste(lifting, pasteOver, setError);

  const shownName = name ?? autoName(colour, pattern, type);
  // a top or a bottom in the closet's own studio look, or its photo as it is
  const unseen = auto && found, [asPhoto, setAsPhoto] = React.useState(false), [looks, setLooks] = React.useState<string | null>(null);
  const shot = React.useMemo(() => {
    const area = cut && mask ? maskArea(mask) : 0;
    if (unseen && !cut?.cls && !(cut && alreadyCut(cut.pix))) return null; // hung without a look: never by the colours alone
    return cut && mask && (cat === TOP || cat === BOTTOM) && area > 0 && area < mask.length ? { img: cut.img, m: mask, w: cut.pix.w, h: cut.pix.h, cls: cut.cls } : null;
  }, [cut, mask, cat, unseen]);
  React.useEffect(() => {
    if (!shot || unseen) return setLooks(null);
    let gone = false;
    const wait = window.setTimeout(() => void studioPictures({ slot: cat, type, name: shownName, fit }, shot, cut!.gain, ["front"]).catch(() => null).then((p) => { if (!gone) setLooks(p?.[0] ?? null); }), 300); // not on every dab of a brush
    return () => { gone = true; window.clearTimeout(wait); };
  }, [shot, cat, type, shownName, fit, unseen, cut]);
  /** Left while it was saving: then nothing is saved. */
  const gone = React.useRef(false);
  React.useEffect(() => { gone.current = false; return () => { gone.current = true; }; }, []);
  const save = async () => {
    setSaving(true);
    setError("");
    try {
      const cutToo = (await sidesRead.current) ?? {}, wasCut = !!piece?.cutout && !!piece.link;
      let image = piece?.image ?? photo, cutout = !!piece?.cutout, original = piece?.original, back = piece?.backImage, side = piece?.sideImage, studioMade = false;
      if (photo && cut && mask) {
        const area = maskArea(mask);
        if (area > 0 && area < cut.pix.w * cut.pix.h) {
          // one crop for all its sides, so they line up in the 360°
          const crop = [cropOf(mask, cut.pix.w, cut.pix.h), ...FACES.flatMap((f) => cutToo[f] ? [cropOf(cutToo[f].m, cutToo[f].w, cutToo[f].h)] : [])]
            .reduce((a, b) => [Math.min(a[0], b[0]), Math.min(a[1], b[1]), Math.max(a[2], b[2]), Math.max(a[3], b[3])]);
          const also = (f: keyof Views) => cutToo[f] ? cutoutUrl(cutToo[f].img, cutToo[f].m, cutToo[f].w, cutToo[f].h, cut.gain, crop, cutToo[f].mirror) : undefined;
          [image, cutout, original] = [cutoutUrl(cut.img, mask, cut.pix.w, cut.pix.h, cut.gain, crop), true, from ?? photo];
          const made = shot && !asPhoto ? await studioPictures({ slot: cat, type, name: shownName, fit }, shot, cut.gain, ["front", "back", "side"], cutToo.back ?? undefined) : null;
          if (made) [image, back, side] = made;
          else if (!piece) [back, side] = [also("back"), also("side")];
          studioMade = !!made;
        } else {
          [image, cutout] = [photo, false]; // nothing taken away: the plain photo
          if (!piece) back = views?.back;
        }
      }
      const same = image === piece?.image;
      const out: RailGarment = { ...known, id: piece?.id ?? `own-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 6)}`, name: shownName.trim() || autoName(colour, pattern, type) };
      if (image) out.image = image;
      if (!same) { delete out.kind; delete out.color; delete out.trim; }
      if (piece && !same && !studioMade && !(cutout && wasCut)) back = side = undefined; // they would no longer match the front
      for (const [key, v] of [["type", type], ["colour", colour], ["pattern", pattern], ["fit", fit], ["original", original], ["backImage", back], ["sideImage", side]] as const) {
        if (v) out[key] = v;
        else delete out[key];
      }
      const kept = occasions.filter((t) => tags.includes(t));
      if (kept.length) out.tags = kept;
      else delete out.tags;
      if (details.length) out.details = details;
      else delete out.details;
      if (cutout) out.cutout = true;
      else delete out.cutout;
      if (!gone.current) onSave(cat, out);
    } catch (e) {
      setSaving(false);
      setError(e instanceof Error ? `Could not save the piece: ${e.message}` : "Could not save the piece.");
    }
  };

  const hangs = auto && found && !!cut && !error, hung = React.useRef(false);
  React.useEffect(() => {
    if (!hangs || hung.current) return;
    hung.current = true; // once, however often React runs this
    void save();
  });

  const again = editing && !cut ? photoOf(piece) : undefined;
  const word = CATEGORY_WORDS[cat] ?? "PIECE";
  const toolButton = (id: typeof tool, label: string, icon: React.ReactNode) => (
    <button type="button" aria-pressed={tool === id} onClick={() => setTool(id)} className={chip(tool === id)}>{icon}{label}</button>
  );

  return (
    <FullDialog title={lifting ? "Cut it out" : making || hangs ? "Making your cut-out" : editing ? "Edit piece" : "Review piece"} onClose={onClose}>
      {/* not while the cut-out is made: its longer title needs the room on a phone, and the arrow is right there */}
      {!making && !hangs && (
        <button type="button" onClick={onClose} className="absolute right-3 top-2 z-10 inline-flex min-h-12 cursor-pointer items-center rounded-full bg-foreground/[.07] px-4 text-sm font-medium outline-none hover:bg-foreground/10 focus-visible:ring-2 focus-visible:ring-ring" style={{ marginTop: "env(safe-area-inset-top)" }}>
          {editing ? "Cancel" : "Discard"}
        </button>
      )}
      {lifting ? (
        <div className="flex flex-1 flex-col items-center gap-4 px-5 pb-7 pt-4">
          <p className="text-center text-[15px] font-medium">Touch and hold the piece, tap Copy Subject, then Paste a cut-out.</p>
          {/* a plain picture with nothing over it and nothing held back, so iOS's own touch and hold works on it */}
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src={photo} alt="Your photo: touch and hold the piece to copy it" className="my-auto block max-h-[56svh] max-w-full rounded-2xl" style={{ WebkitTouchCallout: "default", WebkitUserSelect: "auto", userSelect: "auto", touchAction: "auto" }} />
          <button type="button" onClick={() => void paste()} className={SOLID}><ClipboardPaste aria-hidden="true" className="size-5" /> Paste a cut-out</button>
          <button type="button" onClick={startMaking} className={`${OUTLINE} -mt-1.5`}><Sparkles aria-hidden="true" className="size-5" /> Let Ambara cut it out</button>
          {error && <p role="alert" className="text-center text-sm text-red-600 dark:text-red-400">{error}</p>}
        </div>
      ) : making || hangs ? (
        <div className="flex flex-1 flex-col items-center justify-center gap-4 p-6">
          <div className="relative overflow-hidden rounded-[22px]">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src={photo} alt="" className="block max-h-[360px] max-w-[min(300px,80vw)] brightness-[.65]" />
            <span aria-hidden="true" className="absolute inset-0 animate-[scan_1.4s_ease-in-out_infinite_alternate] motion-reduce:animate-none">
              <span className="absolute inset-x-0 top-0 h-0.5 bg-background shadow-[0_0_14px_4px_var(--color-background)] motion-reduce:top-1/2" />
            </span>
          </div>
          <p role="status" className="flex items-center gap-2.5 text-[15px] font-semibold"><Loader2 aria-hidden="true" className="size-4 animate-spin" /> {STEPS[step]}</p>
          <p className="-mt-2 text-[12.5px] text-muted-foreground">In your browser. Nothing is uploaded.</p>
        </div>
      ) : (
        <div className="flex flex-col gap-4 px-5 pb-7 pt-2">
          <div className="relative" style={{ height: "clamp(220px, 42svh, 420px)", containerType: "size" }}>
            <p aria-hidden="true" className="absolute inset-x-0 top-0 select-none overflow-hidden whitespace-nowrap text-center font-black leading-none tracking-tight opacity-[.08]" style={{ fontSize: `min(${(150 / word.length).toFixed(1)}cqw, 30cqh)` }}>{word}</p>
            {cut ? (
              <canvas
                ref={canvasRef}
                role="img"
                aria-label={`The piece. Tap it to keep only it, ${apple ? "" : "hold another thing in the photo to lift that instead, "}or brush to fix the edges.`}
                className="absolute inset-0 size-full cursor-crosshair touch-none select-none"
                // Android's own long-press menu would end the press; a right click keeps its menu
                onContextMenu={(e) => { if (stroke.current) e.preventDefault(); }}
                onPointerDown={(e) => {
                  try { e.currentTarget.setPointerCapture(e.pointerId); } catch { /* a pointer already gone: no capture needed */ }
                  const s = { id: e.pointerId, x: e.clientX, y: e.clientY, moved: false as boolean };
                  stroke.current = s;
                  if (tool !== "tap") {
                    dropLift();
                    if (maskRef.current) history.current.push(maskRef.current);
                    dab(e);
                    return;
                  }
                  const p = at(e);
                  endHold();
                  if (!p || apple || e.button !== 0) return; // on an iPhone or iPad the long press is Safari's
                  // the whole photo shows faintly first, then what is under the pointer comes away
                  hold.current = window.setTimeout(() => {
                    setPeek(true);
                    hold.current = window.setTimeout(() => {
                      if (stroke.current !== s || s.moved) return;
                      s.moved = true; // letting go is no tap any more
                      setPeek(false);
                      void liftAt(p[0], p[1]);
                    }, 350);
                  }, 150);
                }}
                onPointerMove={(e) => {
                  const s = stroke.current;
                  if (!s || s.id !== e.pointerId) return;
                  if (!s.moved && Math.abs(e.clientX - s.x) + Math.abs(e.clientY - s.y) > 6) { s.moved = true; endHold(); }
                  if (tool !== "tap") dab(e);
                }}
                onPointerUp={(e) => {
                  endHold();
                  const s = stroke.current;
                  stroke.current = null;
                  if (!s || !cut) return;
                  if (tool !== "tap") { if (maskRef.current) readAgain(maskRef.current, cut); return; }
                  const p = at(e);
                  if (!s.moved && p) setOwnMask(tapMask(cut.pix, p[0], p[1], cut.cls, cut.subject));
                }}
                onPointerCancel={() => { endHold(); stroke.current = null; }}
              />
            ) : piece ? (
              <span className="absolute inset-0 py-3"><WornPhoto piece={piece} /></span>
            ) : null}
          </div>
          {cut && (
            <>
              {/* two lines' room, so nothing under it moves while a lift is under way */}
              <p role="status" className="flex min-h-[38px] items-center justify-center gap-2 text-center text-[12.5px] text-muted-foreground">
                {asking
                  ? <><Loader2 aria-hidden="true" className="size-4 animate-spin" /> Lifting it out of the photo…</>
                  : found
                    ? `Not quite? Tap the piece to keep only it${apple ? "" : ", hold another thing to lift that"}, or brush the edges.`
                    : `Tap the piece to cut it out of the photo${apple ? "" : ", or hold it to lift it"}.`}
              </p>
              <div className="flex flex-wrap justify-center gap-2">
                {toolButton("tap", "Tap the piece", <Hand aria-hidden="true" className="size-4" />)}
                {toolButton("erase", "Erase", <Eraser aria-hidden="true" className="size-4" />)}
                {toolButton("keep", "Restore", <Paintbrush aria-hidden="true" className="size-4" />)}
                <button type="button" disabled={!history.current.length} onClick={() => { dropLift(); const m = history.current.pop(); if (m) { setMask(m); readAgain(m, cut); } }} className={chip(false)}><Undo2 aria-hidden="true" className="size-4" />Undo</button>
                <button type="button" onClick={() => setOwnMask(cut.first)} className={chip(false)}><RotateCcw aria-hidden="true" className="size-4" />Start again</button>
              </div>
            </>
          )}
          {cut && !piece && FACES.map((f) => views?.[f] && (
            <p key={f} role="status" className="-mt-2 text-center text-[12.5px] text-muted-foreground">
              {sides[f] === undefined ? `Cutting out its ${f}…` : sides[f] ? `Its ${f} is cut out too, for the 360°.` : `Its ${f} didn’t come away, so it is left out.`}
            </p>
          ))}
          {again && (
            <button type="button" onClick={() => { setPhoto(again); if (apple) setLifting(true); else startMaking(); }} className={`${QUIET} self-center text-foreground`}>
              <Sparkles aria-hidden="true" className="size-[18px]" /> {piece?.cutout ? "Cut out the photo again" : "Cut out the background"}
            </button>
          )}
          <input aria-label="Name" value={shownName} placeholder="Name it" onChange={(e) => setName(e.target.value)} className="mt-1 w-full bg-transparent text-center text-[22px] font-bold outline-none placeholder:text-muted-foreground focus-visible:underline" />
          <div className="flex flex-wrap justify-center gap-2">
            <Pick label="Where it goes" value={RAIL_CATEGORIES.find((c) => c.id === cat)?.label} options={RAIL_CATEGORIES.map((c) => c.label)} onPick={(label) => {
              const next = RAIL_CATEGORIES.find((c) => c.label === label)!.id;
              setCat(next);
              if (!TYPES[next]?.includes(type ?? "")) setType(TYPES[next]?.[0]);
              if (next !== TOP && next !== BOTTOM) setFit(undefined);
            }} />
            <Pick label="Type" value={type} options={TYPES[cat] ?? []} onPick={setType} />
            <Pick label="Colour" value={colour} options={Object.keys(COLOURS)} dot={colour ? COLOURS[colour] ?? "#9e9e9e" : "transparent"} onPick={(v) => { chosen.current.colour = true; setColour(v); }} />
            <Pick label="Pattern" value={pattern} options={PATTERNS} onPick={(v) => { chosen.current.pattern = true; setPattern(v); }} />
            {(cat === TOP || cat === BOTTOM) && <Pick label="Fit" value={fit} options={FITS} onPick={setFit} />}
          </div>
          {looks && (
            <div className="flex items-center justify-center gap-3">
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src={asPhoto ? photo : looks} alt={asPhoto ? "Your photo" : "How it will hang"} className="h-20 w-16 object-contain" />
              <div role="group" aria-label="How it hangs" className="flex flex-wrap gap-2">
                <button type="button" aria-pressed={!asPhoto} onClick={() => setAsPhoto(false)} className={chip(!asPhoto)}>Like your other {cat === BOTTOM ? "bottoms" : "tops"}</button>
                <button type="button" aria-pressed={asPhoto} onClick={() => setAsPhoto(true)} className={chip(asPhoto)}>As in the photo</button>
              </div>
            </div>
          )}
          <p className="mt-1 text-center text-[12.5px] font-semibold text-muted-foreground">Occasions</p>
          <div className="flex flex-wrap justify-center gap-2">
            {occasions.map((t) => (
              <button key={t} type="button" aria-pressed={tags.includes(t)} onClick={() => setTags((x) => (x.includes(t) ? x.filter((y) => y !== t) : [...x, t]))} className={chip(tags.includes(t))}>
                {tags.includes(t) && <Check aria-hidden="true" className="size-3.5" />}{t}
              </button>
            ))}
            {newTag === null ? (
              <button type="button" onClick={() => setNewTag("")} className={chip(false)}><Plus aria-hidden="true" className="size-4" />Add tag</button>
            ) : (
              <form className="flex items-center gap-1.5" onSubmit={(e) => {
                e.preventDefault();
                const t = newTag.trim().slice(0, 30);
                if (t) { setOccasions((o) => (o.includes(t) ? o : [...o, t])); setTags((x) => (x.includes(t) ? x : [...x, t])); }
                setNewTag(null);
              }}>
                <input autoFocus aria-label="New tag" maxLength={30} value={newTag} placeholder="e.g. Travel" onChange={(e) => setNewTag(e.target.value)} onKeyDown={(e) => { if (e.key === "Escape") { e.stopPropagation(); setNewTag(null); } }} className="min-h-9 w-32 rounded-full border border-foreground/25 bg-transparent px-3 text-[13.5px] outline-none focus-visible:ring-2 focus-visible:ring-ring" />
                <button type="submit" className={chip(true)}>Add</button>
              </form>
            )}
          </div>
          {known?.link && !!details.length && (
            <>
              <p className="mt-1 text-center text-[12.5px] font-semibold text-muted-foreground">Details</p>
              <div className="flex flex-wrap justify-center gap-2">
                {details.map((d) => (
                  <button key={d} type="button" aria-label={`Take out “${d}”`} title={`Take out “${d}”`} onClick={() => setDetails((x) => x.filter((y) => y !== d))} className={chip(false)}>{d}<X aria-hidden="true" className="size-3.5" /></button>
                ))}
              </div>
            </>
          )}
          {error && <p role="alert" className="text-center text-sm text-red-600 dark:text-red-400">{error}</p>}
          <button type="button" disabled={saving || (!!photo && !cut)} onClick={() => void save()} className={`${SOLID} mt-2`}>
            {saving ? <Loader2 aria-hidden="true" className="size-5 animate-spin" /> : <Check aria-hidden="true" className="size-5" />} {editing ? "Save changes" : "Save to wardrobe"}
          </button>
        </div>
      )}
    </FullDialog>
  );
}
