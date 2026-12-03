"use client";

// The Wardrobe's other views (app/lib/laundry.dart): what was worn (on the chair) and what is in the wash, with a button
// to move each piece on; search; and cutting the background out of photos added before.
import * as React from "react";
import { CircleCheck, Search, WashingMachine } from "lucide-react";
import { cutOut } from "@/components/add-flow";
import type { RailGarment } from "@/components/ui/product-rail-gallery";
import { RAIL_CATEGORIES, STATUSES, STATUS_LABELS, statusOf, type Closet } from "./catalog";
import { BackArrow } from "./common";
import { FullDialog, QUIET, SOLID, chip } from "./full-dialog";
import { WornPhoto } from "./outfit";
import { pieceWords } from "./taste.ts";

/** A piece and the category it hangs in. */
export type Placed = { category: string; piece: RailGarment };
export const placed = (closet: Closet, keep: (g: RailGarment) => boolean): Placed[] =>
  RAIL_CATEGORIES.flatMap((c) => (closet[c.id] ?? []).filter(keep).map((piece) => ({ category: c.id, piece })));
/** The owner's pieces that are still plain photos. */
// only checked photos ever enter the closet (import checks isPhoto, the add flow makes them), so the prefix is enough: no regex over
// every photo on every render (a hanger swap while dragging renders each step)
export const uncut = (closet: Closet) => placed(closet, (g) => !!g.image?.startsWith("data:image/") && !g.cutout);

/** The pieces whose words hold every word of the query, and are `status` (undefined: any). */
export function searchCloset(closet: Closet, query: string, status?: string) {
  const words = query.toLowerCase().split(/\s+/).filter(Boolean);
  return placed(closet, (g) => (!status || statusOf(g) === status) && words.every((w) => pieceWords(g).includes(w)));
}

/** The chair (worn) or the wash: the pieces there, each with what comes next for it. */
export function LaundryView({ status, pieces, onStatus, onOpen }: { status: "worn" | "washing"; pieces: Placed[]; onStatus: (p: Placed, status: string) => void; onOpen: (p: Placed) => void }) {
  const chair = status === "worn";
  if (!pieces.length) {
    return (
      <div className="flex flex-col items-center px-6 pt-5 text-center">
        <p className="text-[11px] font-semibold tracking-[0.25em] text-muted-foreground">ALL CLEAR</p>
        <h2 className="mt-2 text-[26px] font-bold leading-tight tracking-tight">{chair ? "Nothing on the chair" : "The wash is empty"}</h2>
        <p className="mt-1.5 text-[13px] text-muted-foreground">{chair ? "Pieces you mark as worn wait here until they’re washed." : "Send pieces to the wash and they gather here."}</p>
        {chair ? (
          <svg aria-hidden="true" viewBox="0 0 200 210" className="mt-5 h-[210px] w-[200px]">
            <g fill="none" stroke="#8a6a47" strokeWidth="7" strokeLinecap="round">
              <path d="M72 117.6 L72 42 C72 4.2 128 4.2 128 42 L128 117.6" />
              <path d="M60 130 L48 205.8 M140 130 L152 205.8 M84 130 L80 205.8 M116 130 L120 205.8" />
              <ellipse cx="100" cy="170" rx="40" ry="6.3" strokeWidth="4" />
            </g>
            <ellipse cx="100" cy="121.8" rx="52" ry="12.6" fill="#9c7a52" />
          </svg>
        ) : (
          <svg aria-hidden="true" viewBox="0 0 200 200" className="mt-5 size-[200px]">
            <defs>
              <linearGradient id="washer-body" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stopColor="#e4e7e6" /><stop offset="1" stopColor="#b9bebd" /></linearGradient>
              <radialGradient id="washer-glass"><stop offset="0" stopColor="#3e4747" /><stop offset="1" stopColor="#1e2424" /></radialGradient>
            </defs>
            <rect x="2" y="2" width="196" height="196" rx="31" fill="url(#washer-body)" className="dark:opacity-70" />
            <circle cx="100" cy="100" r="76" fill="#f2f4f3" className="dark:fill-[#b7bdbc]" />
            <circle cx="100" cy="100" r="60" fill="url(#washer-glass)" />
            <path d="M58 68 A48 48 0 0 1 82 54" fill="none" stroke="rgba(255,255,255,.35)" strokeWidth="6" strokeLinecap="round" />
            <rect x="166" y="80" width="12" height="40" rx="6" fill="#dde1e0" />
          </svg>
        )}
      </div>
    );
  }
  const next = chair ? "washing" : "available";
  return (
    <div className="px-4 pt-3.5">
      <div className="flex items-center gap-2">
        <p className="flex-1 text-sm font-semibold">{pieces.length} {pieces.length === 1 ? "piece" : "pieces"} {chair ? "on the chair" : "in the wash"}</p>
        <button type="button" onClick={() => pieces.forEach((p) => onStatus(p, next))} className={QUIET + " text-foreground"}>
          {chair ? <WashingMachine aria-hidden="true" className="size-[18px]" /> : <CircleCheck aria-hidden="true" className="size-[18px]" />}
          {chair ? "Wash them all" : "All clean"}
        </button>
      </div>
      <ul className="mt-2 grid grid-cols-[repeat(auto-fill,minmax(150px,1fr))] gap-x-2.5 gap-y-3">
        {pieces.map((p) => (
          <li key={p.piece.id} className="flex flex-col gap-1.5">
            <button type="button" onClick={() => onOpen(p)} aria-label={`Open ${p.piece.name}`} className="relative aspect-[0.9] cursor-pointer rounded-[18px] bg-foreground/5 p-2.5 outline-none focus-visible:ring-2 focus-visible:ring-ring">
              <span className="relative block size-full"><WornPhoto piece={p.piece} /></span>
            </button>
            <p className="line-clamp-2 text-[13px] font-medium">{p.piece.name}</p>
            <div className="flex flex-wrap gap-1.5">
              {chair && <button type="button" onClick={() => onStatus(p, "washing")} className={chip(false)}>Wash</button>}
              <button type="button" onClick={() => onStatus(p, "available")} className={chip(false)}>{chair ? "Wear again" : "Clean"}</button>
            </div>
          </li>
        ))}
      </ul>
    </div>
  );
}

/** Finds pieces by their words (name, type, colour, pattern, fit, occasions), and narrows by where they are. */
export function SearchDialog({ closet, onOpen, onClose }: { closet: Closet; onOpen: (p: Placed) => void; onClose: () => void }) {
  const [q, setQ] = React.useState(""), [status, setStatus] = React.useState<string | undefined>();
  const found = searchCloset(closet, q, status);
  return (
    <FullDialog title="Search the wardrobe" hideTitle focusFirst onClose={onClose}>
      <div className="flex min-h-0 flex-1 flex-col gap-2 pt-4 sm:h-[80svh]">
        <div className="flex items-center gap-1 pl-2 pr-4">
          <BackArrow />
          <label className="flex min-h-12 min-w-0 flex-1 items-center gap-2.5 rounded-full bg-foreground/[.06] px-4 focus-within:ring-2 focus-within:ring-ring">
            <Search aria-hidden="true" className="size-5 shrink-0 text-muted-foreground" />
            <input autoFocus type="search" aria-label="Search the wardrobe" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search: “navy”, “office”, “jeans”" className="min-w-0 flex-1 bg-transparent text-[15px] outline-none" />
          </label>
        </div>
        <div role="group" aria-label="Where it is" className="flex gap-2 overflow-x-auto px-4 pb-1 [scrollbar-width:none]">
          {[undefined, ...STATUSES].map((s) => (
            <button key={s ?? "any"} type="button" aria-pressed={status === s} onClick={() => setStatus(s)} className={`${chip(status === s)} shrink-0`}>{s ? STATUS_LABELS[s] : "Anywhere"}</button>
          ))}
        </div>
        <p role="status" className="px-4 text-[12.5px] text-muted-foreground">{found.length} {found.length === 1 ? "piece" : "pieces"}</p>
        {found.length === 0 ? (
          <p className="flex-1 py-10 text-center text-muted-foreground">Nothing matches.</p>
        ) : (
          <ul className="flex-1 overflow-y-auto px-2 pb-6">
            {found.map((p) => {
              const g = p.piece, label = RAIL_CATEGORIES.find((c) => c.id === p.category)?.label;
              return (
                <li key={g.id}>
                  <button type="button" onClick={() => { onClose(); onOpen(p); }} className="flex min-h-16 w-full cursor-pointer items-center gap-3 rounded-2xl px-2 text-left outline-none hover:bg-foreground/5 focus-visible:ring-2 focus-visible:ring-ring">
                    <span className="relative h-12 w-11 shrink-0"><WornPhoto piece={g} /></span>
                    <span className="min-w-0">
                      <span className="block truncate text-[15px]">{g.name}</span>
                      <span className="block truncate text-[13px] text-muted-foreground">{[label, g.colour, statusOf(g) !== "available" ? STATUS_LABELS[statusOf(g)] : undefined].filter(Boolean).join(" · ")}</span>
                    </span>
                  </button>
                </li>
              );
            })}
          </ul>
        )}
      </div>
    </FullDialog>
  );
}

/** Cuts the background out of the chosen photos, one by one; `onDone` gets the pieces as they are now (by id). */
export function CleanupDialog({ pieces, onDone, onClose }: { pieces: Placed[]; onDone: (changed: Record<string, RailGarment>) => void; onClose: () => void }) {
  const [on, setOn] = React.useState(() => new Set(pieces.map((p) => p.piece.id)));
  const [done, setDone] = React.useState<number | null>(null); // how many so far, while it runs
  const stop = React.useRef(false), [stopping, setStopping] = React.useState(false);
  const halt = () => { stop.current = true; setStopping(true); };
  const n = on.size;
  const run = async () => {
    const out: Record<string, RailGarment> = {};
    setDone(0);
    for (const { piece: g, category } of pieces) {
      if (stop.current) break;
      if (!on.has(g.id) || !g.image) continue;
      try {
        const cut = await cutOut(g.image, category, g);
        // its back and side are the studio's, or none: a plain one no longer matches
        if (cut) out[g.id] = { ...g, image: cut.image, backImage: cut.backImage, sideImage: cut.sideImage, cutout: true, original: g.image, colour: g.colour ?? cut.colour, pattern: g.pattern ?? cut.pattern };
      } catch { /* a photo that won't read stays as it is */ }
      setDone((d) => (d ?? 0) + 1);
      await new Promise((r) => window.setTimeout(r, 0)); // let the progress paint
    }
    onDone(out);
  };
  const running = done !== null;
  // a second Back would leave the site with the photos cut out so far: the browser asks first
  React.useEffect(() => {
    if (!running) return;
    const ask = (e: BeforeUnloadEvent) => e.preventDefault();
    window.addEventListener("beforeunload", ask);
    return () => window.removeEventListener("beforeunload", ask);
  }, [running]);
  return (
    // Back while it runs is its Stop, so the photos already cut out are kept
    <FullDialog title="Cut out your photos" onClose={() => { if (!running) onClose(); }} onBack={() => { if (running) halt(); else onClose(); }}>
      <div className="flex flex-col gap-3 px-5 pb-6 pt-1">
        <p className="text-center text-[13px] text-muted-foreground">The background comes away in your browser; the photo you took is kept, so Edit can cut it again.</p>
        {pieces.length === 0 ? (
          <p className="py-6 text-center text-muted-foreground">Every photo is cut out already.</p>
        ) : (
          <ul className="max-h-[45svh] overflow-y-auto">
            {pieces.map(({ piece: g }) => (
              <li key={g.id}>
                <label className="flex min-h-14 cursor-pointer items-center gap-3 rounded-xl px-1 has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-ring">
                  <span className="relative h-12 w-10 shrink-0"><WornPhoto piece={g} /></span>
                  <span className="min-w-0 flex-1 truncate text-[15px]">{g.name}</span>
                  <input type="checkbox" disabled={running} checked={on.has(g.id)} onChange={(e) => setOn((s) => { const x = new Set(s); if (e.target.checked) x.add(g.id); else x.delete(g.id); return x; })} className="size-5 accent-current" />
                </label>
              </li>
            ))}
          </ul>
        )}
        {running ? (
          <>
            <progress value={done} max={n} aria-label="Cutting out" className="h-1.5 w-full overflow-hidden rounded-full accent-current" />
            <p role="status" className="text-center text-muted-foreground">{stopping ? "Stopping after this photo…" : `Cutting out ${Math.min(done + 1, n)} of ${n}…`}</p>
            <button type="button" disabled={stopping} onClick={halt} className={`${QUIET} self-center`}>Stop</button>
          </>
        ) : (
          <>
            <button type="button" disabled={n === 0} onClick={() => void run()} className={SOLID}>{n === 1 ? "Cut out 1 photo" : `Cut out ${n} photos`}</button>
            <button type="button" onClick={onClose} className={`${QUIET} self-center`}>Not now</button>
          </>
        )}
      </div>
    </FullDialog>
  );
}
