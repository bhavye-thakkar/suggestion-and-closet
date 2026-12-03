"use client";

// "Add a piece": asks for the piece's information and its look (a photo, one of the category's drawings, or the rail's own illustration).
import * as React from "react";
import { createPortal } from "react-dom";
import { X } from "lucide-react";
import { usePage } from "@/components/closet/back.ts";
import { RAIL_CATEGORIES, startingCloset, type Closet } from "@/components/closet/catalog";
import { BackArrow } from "@/components/closet/common";
import type { GarmentKind, RailGarment } from "@/components/ui/product-rail-gallery";

const KINDS: GarmentKind[] = ["tee", "knit", "hoodie", "shirt", "jacket", "coat"];
type Look = "photo" | "drawn" | "built-in";

/** Downscale a photo to at most `tall` px tall (and `across` px wide) and return it as a data URL (so it survives a reload in storage). */
export async function shrink(file: Blob, tall = 600, across = Infinity): Promise<string> {
  const url = URL.createObjectURL(file);
  try {
    const img = await new Promise<HTMLImageElement>((ok, no) => {
      const el = new Image();
      el.onload = () => ok(el);
      el.onerror = () => no(new Error("That file is not an image."));
      el.src = url;
    });
    const k = Math.min(1, tall / img.naturalHeight, across / img.naturalWidth);
    const canvas = document.createElement("canvas");
    canvas.width = Math.max(1, Math.round(img.naturalWidth * k));
    canvas.height = Math.max(1, Math.round(img.naturalHeight * k));
    canvas.getContext("2d")?.drawImage(img, 0, 0, canvas.width, canvas.height);
    const webp = canvas.toDataURL("image/webp", 0.85);
    if (webp.startsWith("data:image/webp")) return webp;
    // Safari can't write WebP: a cut-out (a piece copied on an iPhone) stays PNG, as JPEG would turn its clear background black
    const c = canvas.getContext("2d"), px = c?.getImageData(0, 0, canvas.width, canvas.height).data;
    let clear = false;
    for (let i = 3; px && !clear && i < px.length; i += 4) clear = px[i]! < 255;
    return clear ? canvas.toDataURL("image/png") : canvas.toDataURL("image/jpeg", 0.85);
  } finally {
    URL.revokeObjectURL(url);
  }
}

const field = "w-full rounded-lg border border-border bg-background px-3 py-2 text-sm outline-none focus-visible:ring-2 focus-visible:ring-ring";

export function AddPieceDialog({ category, closet, photos, onPhoto, onForget, onAdd, onClose }: {
  /** The category chosen at first. */
  category: string;
  closet: Closet;
  /** Photos uploaded before, the newest first. */
  photos: string[];
  /** A photo was uploaded: it is remembered even if the form is cancelled. */
  onPhoto: (photo: string) => void;
  onForget: (photo: string) => void;
  onAdd: (category: string, piece: RailGarment) => void;
  onClose: () => void;
}) {
  const uid = React.useId();
  const [categoryId, setCategoryId] = React.useState(category);
  const tops = categoryId === "tees-shirts";
  /** The category's current pieces; their drawings can be reused. */
  const existing = closet[categoryId]?.length ? closet[categoryId] : (startingCloset()[categoryId] ?? []);
  const ref = React.useRef<HTMLDivElement>(null);
  const nameRef = React.useRef<HTMLInputElement>(null);
  const [name, setName] = React.useState("");
  const [description, setDescription] = React.useState("");
  const [details, setDetails] = React.useState("");
  const [look, setLook] = React.useState<Look>("photo");
  const [photo, setPhoto] = React.useState("");
  const [busy, setBusy] = React.useState(false);
  const [error, setError] = React.useState("");
  const [pick, setPick] = React.useState(0);
  const [kind, setKind] = React.useState<GarmentKind>("tee");
  const [color, setColor] = React.useState("#7a8b99");

  usePage(onClose);
  React.useEffect(() => {
    const before = document.activeElement as HTMLElement | null;
    nameRef.current?.focus();
    return () => before?.focus?.();
  }, []);

  const onKeyDown = (event: React.KeyboardEvent) => {
    if (event.key === "Escape") { event.preventDefault(); onClose(); return; }
    if (event.key !== "Tab") return;
    const nodes = [...(ref.current?.querySelectorAll<HTMLElement>("button, input, select, textarea, [href]") ?? [])].filter((n) => !(n as HTMLButtonElement).disabled);
    const first = nodes[0];
    const last = nodes.at(-1);
    if (!first || !last) return;
    if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus(); }
    else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
  };

  const choosePhoto = async (file?: File) => {
    if (!file) return;
    setBusy(true);
    setError("");
    try { const p = await shrink(file); setPhoto(p); onPhoto(p); } catch (e) { setError(e instanceof Error ? e.message : "Could not read that photo."); }
    setBusy(false);
  };

  const drawings = existing.filter((g) => g.image);
  const worn = new Set(Object.values(closet).flat().flatMap((g) => [g.image, g.original]));

  const submit = (event: React.FormEvent) => {
    event.preventDefault();
    const title = name.trim();
    if (!title) { setError("Give the piece a name."); nameRef.current?.focus(); return; }
    const piece: RailGarment = { id: `own-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 6)}`, name: title };
    if (description.trim()) piece.description = description.trim();
    const facts = details.split(",").map((d) => d.trim().slice(0, 60)).filter(Boolean).slice(0, 12); // as an import keeps them (backup.ts)
    if (facts.length) piece.details = facts;
    if (look === "photo") {
      if (!photo) { setError("Choose a photo, or pick another look."); return; }
      piece.image = photo;
    } else if (look === "drawn") {
      const from = drawings[pick];
      if (!from?.image) { setError("Pick a drawing."); return; }
      piece.image = from.image;
      piece.backImage = from.backImage;
      piece.sideImage = from.sideImage;
    } else {
      piece.kind = kind;
      piece.color = color;
    }
    onAdd(categoryId, piece);
  };

  const looks: [Look, string][] = [["photo", "Photo"], ["drawn", "Drawn"], ...(tops ? ([["built-in", "Built-in"]] as [Look, string][]) : [])];
  return createPortal(
    <div ref={ref} role="dialog" aria-modal="true" aria-labelledby={`${uid}-title`} className="fixed inset-0 z-[70] flex items-center justify-center overflow-y-auto p-4 text-foreground" onKeyDown={onKeyDown}>
      <div aria-hidden="true" className="absolute inset-0 bg-background/80 backdrop-blur-md" onClick={onClose} />
      <form onSubmit={submit} className="relative flex max-h-full w-full max-w-md flex-col gap-4 overflow-y-auto rounded-2xl border border-border bg-card p-6 text-card-foreground shadow-xl animate-in fade-in zoom-in-95 duration-200 motion-reduce:animate-none">
        <div className="-ml-4 -mt-3 flex items-center gap-1">
          <BackArrow />
          <div>
            <h2 id={`${uid}-title`} className="text-lg font-medium tracking-tight">Add a piece</h2>
            <p className="text-xs text-muted-foreground">It joins the end of its rail.</p>
          </div>
        </div>

        <label className="flex flex-col gap-1.5 text-sm font-medium" htmlFor={`${uid}-category`}>
          Where it goes
          <select id={`${uid}-category`} value={categoryId} onChange={(e) => { setCategoryId(e.target.value); setPick(0); if (look === "built-in") setLook("photo"); }} className={field}>
            {RAIL_CATEGORIES.map((c) => <option key={c.id} value={c.id}>{c.label}</option>)}
          </select>
        </label>

        <label className="flex flex-col gap-1.5 text-sm font-medium" htmlFor={`${uid}-name`}>
          Name
          <input id={`${uid}-name`} ref={nameRef} required maxLength={120} value={name} onChange={(e) => setName(e.target.value)} placeholder="Linen shirt · Sand" className={field} />
        </label>
        <label className="flex flex-col gap-1.5 text-sm font-medium" htmlFor={`${uid}-desc`}>
          Description <span className="font-normal text-muted-foreground">optional</span>
          <textarea id={`${uid}-desc`} rows={2} maxLength={600} value={description} onChange={(e) => setDescription(e.target.value)} className={field} />
        </label>
        <label className="flex flex-col gap-1.5 text-sm font-medium" htmlFor={`${uid}-details`}>
          Details <span className="font-normal text-muted-foreground">optional, separated by commas</span>
          <input id={`${uid}-details`} value={details} onChange={(e) => setDetails(e.target.value)} placeholder="Linen, Regular fit, Chest pocket" className={field} />
        </label>

        <fieldset className="flex flex-col gap-3">
          <legend className="mb-2 text-sm font-medium">Look</legend>
          <div role="group" aria-label="Look" className="inline-flex gap-1 self-start rounded-full bg-muted p-1">
            {looks.map(([id, label]) => (
              <button key={id} type="button" aria-pressed={look === id} onClick={() => setLook(id)} className={`rounded-full px-3 py-1 text-xs font-medium outline-none focus-visible:ring-2 focus-visible:ring-ring ${look === id ? "bg-foreground text-background" : "text-muted-foreground hover:text-foreground"}`}>
                {label}
              </button>
            ))}
          </div>

          {look === "photo" && (
            <div className="flex flex-col gap-3">
              <label htmlFor={`${uid}-photo`} className="sr-only">Photo of the piece</label>
              <input id={`${uid}-photo`} type="file" accept="image/*" onChange={(e) => { void choosePhoto(e.target.files?.[0]); e.target.value = ""; }} className="min-w-0 text-xs file:mr-3 file:min-h-9 file:cursor-pointer file:rounded-full file:border-0 file:bg-muted file:px-4 file:text-xs file:font-medium file:text-foreground" />
              {busy && <p role="status" className="text-xs text-muted-foreground">Reading…</p>}
              {photos.length > 0 && (
                <div role="radiogroup" aria-label="Your photos" className="grid max-h-64 grid-cols-4 gap-2 overflow-y-auto">
                  {photos.map((p, i) => (
                    <div key={p.slice(-64) + p.length} className="relative">
                      <button type="button" role="radio" aria-checked={photo === p} aria-label={`Photo ${i + 1}`} onClick={() => setPhoto(p)} className={`flex aspect-[2/3] w-full cursor-pointer items-center justify-center overflow-hidden rounded-lg border bg-background outline-none focus-visible:ring-2 focus-visible:ring-ring ${photo === p ? "border-foreground ring-1 ring-foreground" : "border-border hover:border-foreground/40"}`}>
                        {/* eslint-disable-next-line @next/next/no-img-element */}
                        <img src={p} alt="" draggable={false} className="size-full object-cover" />
                      </button>
                      {/* a photo a piece wears can't be forgotten */}
                      {!worn.has(p) && <button type="button" aria-label={`Forget photo ${i + 1}`} title="Forget this photo" onClick={() => { if (photo === p) setPhoto(""); onForget(p); }} className="absolute right-1 top-1 flex size-6 cursor-pointer items-center justify-center rounded-full bg-black/65 text-white outline-none hover:bg-black focus-visible:ring-2 focus-visible:ring-ring">
                        <X aria-hidden="true" className="size-3.5" />
                      </button>}
                    </div>
                  ))}
                </div>
              )}
            </div>
          )}

          {look === "drawn" && (
            <div role="radiogroup" aria-label="Drawing" className="grid grid-cols-4 gap-2">
              {drawings.map((g, i) => (
                <button key={g.id} type="button" role="radio" aria-checked={pick === i} aria-label={g.name} onClick={() => setPick(i)} className={`flex aspect-[2/3] items-center justify-center rounded-lg border bg-background p-1 outline-none focus-visible:ring-2 focus-visible:ring-ring ${pick === i ? "border-foreground ring-1 ring-foreground" : "border-border hover:border-foreground/40"}`}>
                  {/* eslint-disable-next-line @next/next/no-img-element */}
                  <img src={g.image} alt="" draggable={false} className="max-h-full max-w-full object-contain" />
                </button>
              ))}
            </div>
          )}

          {look === "built-in" && (
            <div className="flex flex-wrap items-center gap-3">
              <div role="radiogroup" aria-label="Shape" className="flex flex-wrap gap-1.5">
                {KINDS.map((k) => (
                  <button key={k} type="button" role="radio" aria-checked={kind === k} onClick={() => setKind(k)} className={`rounded-full border px-3 py-1 text-xs capitalize outline-none focus-visible:ring-2 focus-visible:ring-ring ${kind === k ? "border-foreground bg-foreground text-background" : "border-border text-muted-foreground hover:text-foreground"}`}>
                    {k}
                  </button>
                ))}
              </div>
              <label className="flex items-center gap-2 text-xs font-medium" htmlFor={`${uid}-color`}>
                Colour
                <input id={`${uid}-color`} type="color" value={color} onChange={(e) => setColor(e.target.value)} className="h-8 w-10 cursor-pointer rounded border border-border bg-transparent" />
              </label>
            </div>
          )}
        </fieldset>

        {error && <p role="alert" className="text-xs text-red-600 dark:text-red-400">{error}</p>}

        <div className="mt-1 flex justify-end gap-2">
          <button type="button" onClick={onClose} className="rounded-full px-4 py-2 text-sm text-muted-foreground outline-none hover:text-foreground focus-visible:ring-2 focus-visible:ring-ring">Cancel</button>
          <button type="submit" disabled={busy} className="rounded-full bg-foreground px-5 py-2.5 text-sm font-medium text-background shadow-sm outline-none transition-opacity hover:opacity-90 focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 disabled:opacity-50">Add to the rail</button>
        </div>
      </form>
    </div>,
    document.body,
  );
}
