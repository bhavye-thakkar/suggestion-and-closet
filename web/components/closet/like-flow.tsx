"use client";

// "Find something like this" (docs/shopping S8, the twin of app/lib/like_flow.dart): a photo, what kind of thing it
// shows, and the words for the want form ("Black striped shirt"), from the cut-out, colour and pattern every new piece
// gets. Nothing is sent before Search there; the photo never leaves the browser and isn't kept.
import * as React from "react";
import { Camera, ImageIcon, Loader2 } from "lucide-react";
import { autoName, cutOut, photoOf } from "@/components/add-flow";
import { shrink } from "@/components/add-piece-dialog";
import type { RailGarment } from "@/components/ui/product-rail-gallery";
import { RAIL_CATEGORIES, TYPES } from "./catalog";
import { warmModels } from "./clothes-model";
import { FullDialog, OUTLINE, SOLID, chip } from "./full-dialog";
import { readLook } from "./shop.ts";

/** A new piece's name as the search's words; a store needs "watch" to know a diver from a swimmer. */
const wordsOf = (colour?: string | null, pattern?: string | null, type?: string | null) =>
  autoName(colour ?? undefined, pattern ?? undefined, type === "Diver" || type === "Chronograph" ? `${type} watch` : type ?? undefined);

/** The words for a piece that says enough itself; else its photo to look at; else only its name. */
export function likePiece(g: RailGarment): { words: string } | { photo: string } {
  const look = readLook(g), photo = photoOf(g);
  if (look.type && (look.colour || !photo)) return { words: wordsOf(look.colour, look.pattern, look.type) };
  return photo ? { photo } : { words: g.name };
}

/** `photo`: a piece's own; absent, one is chosen or taken first. `onWords` gets the words to search for, to edit. */
export function LikeFlow({ photo: first, onWords, onClose }: { photo?: string; onWords: (words: string) => void; onClose: () => void }) {
  const gallery = React.useRef<HTMLInputElement>(null), camera = React.useRef<HTMLInputElement>(null), gone = React.useRef(false);
  const [photo, setPhoto] = React.useState(first), [type, setType] = React.useState<string>();
  const [busy, setBusy] = React.useState(false), [error, setError] = React.useState("");
  React.useEffect(() => {
    gone.current = false;
    warmModels(); // they load while a photo is picked
    return () => { gone.current = true; };
  }, []);
  const take = async (file?: File) => {
    if (!file) return;
    setBusy(true);
    setError("");
    try { setPhoto(await shrink(file, 1400)); } catch (e) { setError(e instanceof Error ? e.message : "Could not read that photo."); }
    setBusy(false);
  };
  // the kind says where in the photo to look; where nothing came away only the kind is said: the colour would be the room's
  const read = async (category: string, t: string) => {
    setType(t);
    const look = await cutOut(photo!, category).catch(() => null);
    if (!gone.current) onWords(wordsOf(look?.colour, look?.pattern, t));
  };
  const input = (ref: React.RefObject<HTMLInputElement | null>, label: string, capture?: "environment") => (
    <input ref={ref} type="file" accept="image/*" capture={capture} aria-label={label} tabIndex={-1} className="sr-only" onChange={(e) => { void take(e.target.files?.[0]); e.target.value = ""; }} />
  );
  return (
    <FullDialog title={!photo ? "Find something like this" : type ? "Making your cut-out" : "What is it?"} onClose={onClose}>
      <div className="flex flex-col gap-4 px-5 pb-6 pt-3">
        {!photo ? (
          <>
            <p className="text-[13.5px] text-muted-foreground">Ambara reads its colour and pattern in your browser and fills in the words. You change them and press Search; only the words are sent.</p>
            {input(gallery, "Choose a photo")}
            {input(camera, "Take a photo", "environment")}
            <button type="button" disabled={busy} onClick={() => gallery.current?.click()} className={SOLID}>{busy ? <Loader2 aria-hidden="true" className="size-5 animate-spin" /> : <ImageIcon aria-hidden="true" className="size-5" />} Choose a photo</button>
            <button type="button" disabled={busy} onClick={() => camera.current?.click()} className={`${OUTLINE} -mt-1.5`}><Camera aria-hidden="true" className="size-5" /> Take a photo</button>
            {error && <p role="alert" className="text-center text-sm text-red-600 dark:text-red-400">{error}</p>}
          </>
        ) : (
          <>
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src={photo} alt="Your photo" className={`mx-auto max-w-full rounded-2xl object-contain ${type ? "max-h-80" : "max-h-44"}`} />
            {type ? (
              <div role="status" className="flex flex-col items-center gap-1.5 text-center">
                <p className="flex items-center gap-2.5 text-[15px] font-semibold"><Loader2 aria-hidden="true" className="size-4 animate-spin" /> Reading its colour and pattern</p>
                <p className="text-[13px] text-muted-foreground">In your browser. Nothing is uploaded.</p>
              </div>
            ) : (
              <>
                <p className="text-[13.5px] text-muted-foreground">Tap what you are looking for.</p>
                {RAIL_CATEGORIES.map((c) => (
                  <div key={c.id} role="group" aria-label={c.label} className="flex flex-col gap-2">
                    <span className="text-xs font-semibold text-muted-foreground">{c.label}</span>
                    <div className="flex flex-wrap gap-2">
                      {(TYPES[c.id] ?? []).map((t) => <button key={t} type="button" onClick={() => void read(c.id, t)} className={`${chip(false)} min-h-12`}>{t}</button>)}
                    </div>
                  </div>
                ))}
              </>
            )}
          </>
        )}
      </div>
    </FullDialog>
  );
}
