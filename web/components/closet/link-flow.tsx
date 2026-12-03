"use client";

// "Paste a link" (the twin of app/lib/link_flow.dart): the product's page is read (link.ts, through
// /api/link), the owner says which of its first pictures is the front, the back and the side, and the usual review opens
// filled in (docs/shopping/DESIGN.md §8b). A store Ambara doesn't read goes on with a screenshot and what is known.
// A find that was bought asks nothing of this: the clothes model tells the photos apart and the review hangs the piece by
// itself (ADR-51).
// "Share to Ambara" is the app's only.
import * as React from "react";
import { Dialog } from "@base-ui/react/dialog";
import { ImageIcon, Loader2 } from "lucide-react";
import { aimFor, loadImg, pixOf, type Views } from "@/components/add-flow";
import { shrink } from "@/components/add-piece-dialog";
import type { RailGarment } from "@/components/ui/product-rail-gallery";
import { usePage } from "./back.ts";
import { httpsLink, type Closet } from "./catalog";
import { classesOf } from "./clothes-model";
import { MASK_SIDE, autoMask } from "./cutout.ts";
import { FullDialog, OUTLINE, QUIET, SOLID, chip, escapes } from "./full-dialog";
import { PAGE_STORES, addedOn, askLink, askPicture, findLink, guessViews, importedFrom, legsLook, linkTo, reads, searchOnly, shotLook, turnView, type Imported, type LinkTo, type ShotLook, type View } from "./link.ts";
import { rupees, slotOf, type Product } from "./shop.ts";
import { NOT_HERE, firstTime, mayShop, onPc, readSwitches } from "./shop-settings";
import { BOTTOM } from "./stylist.ts";

/** At most this many of a product's pictures are looked at (a back is often the fifth). */
const STORE_PICTURES = 6;

/** A small question over whatever is open. */
export function SmallDialog({ title, onClose, children }: { title: string; onClose: () => void; children: React.ReactNode }) {
  const popup = React.useRef<HTMLDivElement>(null);
  usePage(onClose);
  return (
    <Dialog.Root open onOpenChange={(o) => { if (!o) onClose(); }}>
      <Dialog.Portal>
        <Dialog.Backdrop className="fixed inset-0 z-[75] bg-background/70 transition-opacity data-[ending-style]:opacity-0 data-[starting-style]:opacity-0 motion-reduce:transition-none" />
        <Dialog.Popup ref={popup} initialFocus={() => popup.current?.querySelector("input") ?? popup.current} onKeyDown={escapes(onClose)} className="fixed left-1/2 top-1/2 z-[75] flex max-h-[calc(100svh-32px)] w-[min(400px,calc(100vw-32px))] -translate-x-1/2 -translate-y-1/2 flex-col gap-3.5 overflow-y-auto rounded-3xl border border-border bg-card p-5 text-card-foreground shadow-xl outline-none transition-opacity data-[ending-style]:opacity-0 data-[starting-style]:opacity-0 motion-reduce:transition-none">
          <Dialog.Title className="text-[22px] font-semibold leading-tight tracking-tight">{title}</Dialog.Title>
          {children}
        </Dialog.Popup>
      </Dialog.Portal>
    </Dialog.Root>
  );
}

/** A question with two answers. */
function Ask({ title, text, no, yes, onAnswer, onClose }: { title: string; text: string; no: string; yes: string; onAnswer: (yes: boolean) => void; onClose: () => void }) {
  return (
    <SmallDialog title={title} onClose={onClose}>
      <p className="text-[15px] text-muted-foreground">{text}</p>
      <div className="flex flex-wrap justify-end gap-2">
        <button type="button" onClick={() => onAnswer(false)} className={`${OUTLINE} w-auto!`}>{no}</button>
        <button type="button" onClick={() => onAnswer(true)} className={`${SOLID} min-h-12! w-auto!`}>{yes}</button>
      </div>
    </SmallDialog>
  );
}

const FIELD = "min-h-12 w-full rounded-2xl bg-foreground/[.06] px-4 text-[15px] outline-none focus-visible:ring-2 focus-visible:ring-ring";

/** The field for a link, with what was copied in it. */
function LinkField({ first, onDone }: { first: string; onDone: (link: URL | null) => void }) {
  const [text, setText] = React.useState(first), link = findLink(text);
  return (
    <SmallDialog title="Paste a link" onClose={() => onDone(null)}>
      <form className="flex flex-col gap-3.5" onSubmit={(e) => { e.preventDefault(); if (link) onDone(link); }}>
        <label className="flex flex-col gap-1.5 text-[13px] text-muted-foreground">
          Paste a product link
          <input inputMode="url" enterKeyHint="go" autoComplete="off" value={text} placeholder="https://…" onChange={(e) => setText(e.target.value)} className={`${FIELD} text-foreground`} />
        </label>
        <button type="submit" disabled={!link} className={SOLID}>Read the link</button>
      </form>
    </SmallDialog>
  );
}

/** "Which size?": a tap answers. With no `sizes` known it is typed. "" = skipped, null = left. `inStock`: the ones that
 *  can still be bought (the others are greyed, not shut: it was bought already); empty: not known. */
function SizeQuestion({ sizes, inStock, onDone }: { sizes: string[]; inStock: string[]; onDone: (size: string | null) => void }) {
  const [text, setText] = React.useState("");
  return (
    <SmallDialog title="Which size?" onClose={() => onDone(null)}>
      {sizes.length ? (
        <div className="flex flex-wrap gap-2">
          {sizes.map((s) => {
            const gone = inStock.length > 0 && !inStock.includes(s);
            return <button key={s} type="button" aria-label={gone ? `${s}, sold out` : s} onClick={() => onDone(s)} className={`${chip(false)} min-h-12 min-w-12 justify-center ${gone ? "border-foreground/10! text-muted-foreground" : ""}`}>{s}</button>;
          })}
        </div>
      ) : (
        <form className="flex flex-col gap-3.5" onSubmit={(e) => { e.preventDefault(); onDone(text.trim()); }}>
          <label className="flex flex-col gap-1.5 text-[13px] text-muted-foreground">
            Size
            <input autoCapitalize="characters" autoComplete="off" maxLength={12} value={text} placeholder="M" onChange={(e) => setText(e.target.value)} className={`${FIELD} text-foreground`} />
          </label>
          <button type="submit" className={SOLID}>Use this size</button>
        </form>
      )}
      <button type="button" onClick={() => onDone("")} className={`${QUIET} min-h-12 self-center text-foreground`}>Skip</button>
    </SmallDialog>
  );
}

// ---- reading, and which photo is which ------------------------------------------------------------

/** What the page read: the product (null: only its link is known), its photos and a guess at each; or `why` not. */
type Reading = { to: LinkTo; got: Imported | null; why?: string; photos: string[]; views: View[]; /** Its store was read for the first time (shop-settings.tsx). */ told?: boolean };
/** What the owner chose of it; `auto`: nobody had to choose. */
type LinkPick = { to: LinkTo; got: Imported | null; front: string; views: Views; auto?: boolean };

async function readAll(link: URL, bought: Product | undefined, signal: AbortSignal): Promise<Reading> {
  if (!mayShop()) return { to: linkTo(link), got: bought ? importedFrom(bought) : null, why: NOT_HERE, photos: [], views: [] };
  const a = await askLink(link, readSwitches(), signal), { to, outcome } = a, name = to.name;
  // no answer, but the find in hand has its name, its price and a picture; after a no the store is left alone
  const got = bought && (a.got || outcome === "failed" || (searchOnly(to) && outcome === null)) ? importedFrom(bought, a.got) : a.got;
  const no = (why: string): Reading => ({ to, got, why, photos: [], views: [] });
  if (!got) {
    if (outcome === null) return no(to.ask && !reads(to, readSwitches()) ? `${name} is switched off in Settings.` : `Ambara can’t read ${PAGE_STORES.has(to.store!) ? `this ${name} link` : name}.`);
    if (outcome === "refused" || outcome === "blocked") return no(`${name} didn’t want to be read today. Ambara leaves it alone until tomorrow.`);
    return no((outcome as string) === "off" ? `${name} ${onPc() ? "is off on this PC (web/shop-stores.json)" : "isn’t read from here"}.` : `${name} didn’t answer.`);
  }
  const photos: string[] = [], shots: ShotLook[] = [];
  for (const url of got.images.slice(0, STORE_PICTURES)) {
    const blob = await askPicture(got.store, url, signal);
    if (signal.aborted) break;
    if (!blob) continue;
    try {
      const photo = await shrink(blob, 1024, 1024);
      if (photos.includes(photo)) continue;
      const pix = pixOf(await loadImg(photo), MASK_SIDE), cls = await classesOf(pix), look = shotLook(cls, pix.w, pix.h);
      photos.push(photo);
      shots.push(slotOf(got.type) === BOTTOM ? legsLook(look, autoMask(pix, cls, undefined, aimFor(BOTTOM)).mask, pix.w, pix.h, got.type === "Shorts") : look);
    } catch { /* not a picture */ }
  }
  return photos.length ? { to, got, photos, views: guessViews(shots), told: !signal.aborted && firstTime([got.store]).length > 0 } : no(`${name}’s pictures didn’t come.`);
}

/** The photos as `views` says; one of them is the front. */
function picked(r: Reading, views: View[], auto = false): LinkPick {
  const of = (v: View) => (views.includes(v) ? r.photos[views.indexOf(v)] : undefined);
  return { to: r.to, got: r.got, front: of("Front")!, views: { back: of("Back"), side: of("Side") }, auto };
}

/** "Reading Myntra…", then "Which photo is which?" (`auto`: the guess is taken); or why not, and a screenshot instead. */
function LinkPage({ name, reading, auto, onDone }: { name: string; reading: Promise<Reading>; auto: boolean; onDone: (pick: LinkPick | null) => void }) {
  const [read, setRead] = React.useState<Reading | null>(null), [views, setViews] = React.useState<View[]>([]);
  const [error, setError] = React.useState("");
  const shot = React.useRef<HTMLInputElement>(null), done = React.useRef(onDone);
  done.current = onDone;
  React.useEffect(() => {
    let gone = false;
    void reading.then((r) => {
      if (gone) return;
      if (auto && !r.why) return done.current(picked(r, r.views, true));
      setRead(r);
      setViews(r.views);
    });
    return () => { gone = true; };
  }, [reading, auto]);
  const front = views.includes("Front");
  const screenshot = async (file?: File) => {
    if (!file || !read) return;
    try {
      onDone({ to: read.to, got: read.got, front: await shrink(file, 1400), views: {} });
    } catch (e) {
      setError(e instanceof Error ? e.message : "Could not read that photo.");
    }
  };
  const small = "text-center text-[13px] leading-snug text-muted-foreground";
  return (
    <FullDialog title={read?.to.name ?? name} onClose={() => onDone(null)}>
      <div className="my-auto flex flex-col items-center px-5 pb-7 pt-5">
        {!read ? (
          <>
            <p role="status" className="flex items-center gap-2.5 text-[15px] font-semibold"><Loader2 aria-hidden="true" className="size-4 animate-spin" /> Reading {name}…</p>
            <p className={`mt-1.5 ${small}`}>Only this product’s page and its pictures are asked for.</p>
          </>
        ) : read.why ? (
          <>
            <p role="status" className="text-center text-[17px] font-semibold leading-snug">{read.why}</p>
            <p className={`mt-1.5 ${small}`}>Share a screenshot of the product instead.</p>
            <input ref={shot} type="file" accept="image/*" aria-label="Choose a screenshot" tabIndex={-1} className="sr-only" onChange={(e) => { void screenshot(e.target.files?.[0]); e.target.value = ""; }} />
            <button type="button" onClick={() => shot.current?.click()} className={`${SOLID} mt-4.5 w-auto!`}><ImageIcon aria-hidden="true" className="size-5" /> Choose a screenshot</button>
            {error && <p role="alert" className="mt-3 text-center text-sm text-red-600 dark:text-red-400">{error}</p>}
          </>
        ) : (
          <>
            <p role="status" className="text-center text-[17px] font-semibold">Which photo is which?</p>
            <p className={`mt-1 ${small}`}>Tap a photo to change what it shows.</p>
            {/* four fit a 360 px phone */}
            <div className="mt-4 flex max-w-full overflow-x-auto">
              {read.photos.map((photo, i) => {
                const v = views[i] ?? null;
                return (
                  <button key={photo.slice(-60)} type="button" aria-label={`Photo ${i + 1}: ${v ?? "Skip"}`} onClick={() => setViews((all) => turnView(all, i))} className="flex shrink-0 cursor-pointer flex-col items-center gap-1.5 rounded-[14px] px-1 py-1.5 outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-ring">
                    <span className={`block h-24 w-[72px] overflow-hidden rounded-xl ${v ? "border-2 border-foreground" : "border border-foreground/15"}`}>
                      {/* eslint-disable-next-line @next/next/no-img-element */}
                      <img src={photo} alt="" draggable={false} className={`size-full object-cover ${v ? "" : "opacity-45"}`} />
                    </span>
                    <span className={`text-[13px] ${v ? "font-semibold" : "text-muted-foreground"}`}>{v ?? "Skip"}</span>
                  </button>
                );
              })}
            </div>
            <button type="button" disabled={!front} onClick={() => onDone(picked(read, views))} className={`${SOLID} mt-5 w-auto! min-w-[220px]`}>Use these</button>
            {!front && <p className={`mt-2 ${small}`}>One of them must be the front.</p>}
            {read.told && <p className={`mt-4 max-w-[420px] ${small}`}>First link from {read.to.name}: its terms don’t allow apps to read it automatically. Ambara does it only when you search, re-check your wants or add a piece from a link, at your own risk. Its switch is in Settings, Shopping.</p>}
          </>
        )}
      </div>
    </FullDialog>
  );
}

// ---- the whole way --------------------------------------------------------------------------------

/** What the review opens with; `auto`: it saves the piece by itself (never on a rail that was guessed). */
export type FromLink = { category: string; photo: string; views: Views; draft: Partial<RailGarment>; auto?: boolean };

/** The pages of a link being read, and the way to start one: from the clipboard's link or one typed, or from `bought`, a
 *  find the owner bought in `size`, which then waits as "On its way" (`owned`: had before, so it is here and what was paid isn't known). Gives what the review opens with; null when the
 *  owner left.
 *  `onOpen`: "Open it", for a product that is in the closet already. Start it from a press, never an effect (React runs
 *  those twice while developing, and each reading asks the store). */
export function useLinkFlow() {
  const [page, setPage] = React.useState<{ key: number; node: React.ReactNode } | null>(null);
  const keys = React.useRef(0);
  /** Shows a page until it answers. */
  const show = <T,>(make: (done: (answer: T) => void) => React.ReactNode) => new Promise<T>((ok) => {
    const key = ++keys.current;
    setPage({ key, node: make((answer) => { setPage((p) => (p?.key === key ? null : p)); ok(answer); }) });
  });

  async function read({ closet, category, bought, size: known, owned, onOpen }: { closet: Closet; category: string; bought?: Product; size?: string; owned?: boolean; onOpen: (g: RailGarment) => void }): Promise<FromLink | null> {
    let link = findLink(bought?.url);
    if (!link) {
      let copied: URL | null = null;
      try { copied = findLink(await navigator.clipboard.readText()); } catch { /* not allowed, or no text: the field */ }
      // a store's link goes straight on; anything else copied waits in the field for a yes
      link = copied && linkTo(copied).store ? copied : await show<URL | null>((done) => <LinkField first={copied?.href ?? ""} onDone={done} />);
    }
    if (!link) return null;
    /** false when the product is in the closet already and the owner doesn't want another (or opens the one there). */
    const another = async (key: string) => {
      const g = Object.values(closet).flat().findLast((x) => { const l = httpsLink(x.link); return !!l && linkTo(new URL(l)).key === key; });
      if (!g) return true;
      const on = addedOn(g);
      const yes = await show<boolean | null>((done) => <Ask title={on ? `You added this on ${on}.` : "You added this before."} text="Add another?" no="Open it" yes="Add another" onAnswer={done} onClose={() => done(null)} />);
      if (yes === false) onOpen(g);
      return !!yes;
    };
    const to = linkTo(link);
    if (!(await another(to.key))) return null;
    const stop = new AbortController(), reading = readAll(link, bought, stop.signal);
    const pick = await show<LinkPick | null>((done) => <LinkPage name={to.name} reading={reading} auto={!!bought} onDone={done} />);
    stop.abort();
    if (!pick) return null;
    const p = pick.got ?? (bought ? importedFrom(bought) : null);
    // a short link says which product only once it was followed
    if (pick.to.key !== to.key && !(await another(pick.to.key))) return null;
    const size = bought ? known : p && await show<string | null>((done) => <SizeQuestion sizes={p.sizes} inStock={p.inStock} onDone={done} />);
    const store = pick.to.name, price = owned ? undefined : bought?.price || p?.price;
    const draft: Partial<RailGarment> = {
      name: p?.name,
      description: !p?.brand || p.brand.toLowerCase() === store.toLowerCase() ? `From ${store}` : `${p.brand}, from ${store}`,
      details: [...(size ? [`Size ${size}`] : []), ...(price != null ? [`Paid ${rupees(price)} at ${store}`] : [])],
      type: p?.type ?? undefined,
      colour: p?.colour ?? undefined,
      pattern: p?.pattern ?? undefined,
      fit: p?.fit ?? undefined,
      tags: p?.occasions,
      status: bought && !owned ? "arriving" : undefined,
      link: httpsLink(p?.link) ?? pick.to.link ?? undefined,
    };
    // only what is known: an absent field stays absent in the saved piece
    for (const k of Object.keys(draft) as (keyof RailGarment)[]) if (draft[k] === undefined) delete draft[k];
    return { category: slotOf(p?.type) ?? category, photo: pick.front, views: pick.views, draft, auto: pick.auto && !!slotOf(p?.type) };
  }
  return [page && <React.Fragment key={page.key}>{page.node}</React.Fragment>, read] as const;
}
