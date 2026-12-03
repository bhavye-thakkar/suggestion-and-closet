"use client";

// "Find something to buy" (docs/shopping/DESIGN.md §2, the twin of app/lib/shop_sheet.dart): what, from and up to how
// much, size (the last one of each kind of thing is remembered), for whom and which stores, with a button for each store
// that only opens in the browser; then its results. Also the small sheet the round + opens (Add a piece · Find
// something to buy · Find something like this).
import * as React from "react";
import { Dialog } from "@base-ui/react/dialog";
import { ArrowUpRight, ChevronDown, ImageIcon, Plus, Search, ShoppingBag } from "lucide-react";
import type { RailGarment } from "@/components/ui/product-rail-gallery";
import { usePage } from "./back.ts";
import { BackArrow, useDark } from "./common";
import { FullDialog, OUTLINE, SOLID, chip } from "./full-dialog";
import { GlassMenu } from "./glass";
import { LINK_STORES, READ_STORES, SIZES, STORE_NAMES, isOn, makeWant, sameAsk, sellsIt, sizeGroup, storeLink, type Want } from "./shop.ts";
import { useWants } from "./wants-view";
import { ShopResults, type OnBought } from "./shop-results";
import type { DayWeather } from "./weather.ts";
import { useShopSwitches } from "./shop-settings";

/** What the round + offers. */
export function PlusSheet({ onAdd, onFind, onLike, onClose }: { onAdd: () => void; onFind: () => void; onLike: () => void; onClose: () => void }) {
  usePage(onClose);
  const chosen = React.useRef(false); // the page it opens has the focus then: giving it back to the + would take it away
  const pick = (go: () => void) => () => { chosen.current = true; go(); };
  return (
    <Dialog.Root open onOpenChange={(o) => { if (!o) onClose(); }}>
      <Dialog.Portal>
        <Dialog.Backdrop className="fixed inset-0 z-[70] bg-background/70 transition-opacity data-[ending-style]:opacity-0 data-[starting-style]:opacity-0 motion-reduce:transition-none" />
        <Dialog.Popup finalFocus={() => !chosen.current} className="fixed inset-x-4 z-[70] mx-auto flex max-w-[400px] flex-col gap-2 rounded-3xl border border-border bg-card p-4 text-card-foreground shadow-xl outline-none transition-opacity data-[ending-style]:opacity-0 data-[starting-style]:opacity-0 motion-reduce:transition-none" style={{ bottom: "calc(96px + env(safe-area-inset-bottom))" }}>
          <Dialog.Title className="sr-only">Add</Dialog.Title>
          <button type="button" onClick={pick(onAdd)} className={SOLID}><Plus aria-hidden="true" className="size-5" /> Add a piece</button>
          <button type="button" onClick={pick(onFind)} className={OUTLINE}><ShoppingBag aria-hidden="true" className="size-5" /> Find something to buy</button>
          <button type="button" onClick={pick(onLike)} className={OUTLINE}><ImageIcon aria-hidden="true" className="size-5" /> Find something like this</button>
        </Dialog.Popup>
      </Dialog.Portal>
    </Dialog.Root>
  );
}

const SIZE_KEY = "closet-sizes-v1";
/** The size last picked of each kind of thing (sizeGroup), kept in this browser. */
function useSizes() {
  const [sizes, setSizes] = React.useState<Record<string, string>>({});
  React.useEffect(() => {
    try {
      const j = JSON.parse(localStorage.getItem(SIZE_KEY) ?? "{}") as Record<string, unknown>;
      setSizes(Object.fromEntries(Object.keys(SIZES).flatMap((k) => (SIZES[k]!.includes(j?.[k] as string) ? [[k, j[k] as string]] : []))));
    } catch { /* unreadable: no size picked yet */ }
  }, []);
  const put = (group: string, size: string) => {
    const next = { ...sizes, [group]: size };
    setSizes(next);
    try { localStorage.setItem(SIZE_KEY, JSON.stringify(next)); } catch { /* full or blocked: this visit only */ }
  };
  return [sizes, put] as const;
}

/** A whole number of rupees, or undefined. */
const rupeesIn = (s: string) => (s && Number.isFinite(Number(s)) && Number(s) >= 1 ? Math.round(Number(s)) : undefined);
const FIELD = "min-h-12 w-full rounded-2xl bg-foreground/[.06] px-4 text-[15px] outline-none focus-visible:ring-2 focus-visible:ring-ring";
const LABEL = "text-[12px] font-semibold tracking-[0.2em] text-muted-foreground";

/** Said under the stores: the ones that only open, and where a brand's clothes come from. */
const NOT_READ = `${LINK_STORES.map((s) => STORE_NAMES[s]).join(", ")} don’t let Ambara search them: on the results, each is a button to its own page. Brands like Nike are searched at Myntra.`;

/** The want form. `who` is the quiz's answer (the For chips start there); `first` fills the words in (like-flow.tsx);
 *  `onSearch` gets the new want. */
export function ShopSheet({ who, first = "", onSearch, onClose }: { who?: "women" | "men" | "both"; first?: string; onSearch: (w: Want) => void; onClose: () => void }) {
  const switches = useShopSwitches(), wants = useWants();
  const [words, setWords] = React.useState(first);
  const [from, setFrom] = React.useState("");
  const [max, setMax] = React.useState("");
  const [sizes, setSize] = useSizes();
  const dark = useDark();
  const box = React.useRef<HTMLInputElement>(null);
  const [forWhom, setForWhom] = React.useState<"men" | "women" | undefined>(who === "men" || who === "women" ? who : undefined);
  const [skip, setSkip] = React.useState<string[]>([]); // stores left out of this want
  const sells = (s: string) => sellsIt(s, { words, forWhom }); // only the stores that sell what is typed so far
  const on = [...READ_STORES.filter((s) => isOn(s, switches.on)), ...LINK_STORES], offered = on.filter(sells);
  // what can't be picked only opens in the browser: the stores switched off in Settings, all of them with Shopping off
  const opens = [...READ_STORES, ...LINK_STORES].filter((s) => sells(s) && (!switches.shopping || !on.includes(s)));
  const group = sizeGroup(words), size = sizes[group];
  /** The want as typed so far; a price range the wrong way round is turned. */
  const want = () => {
    const [a, b] = [rupeesIn(from), rupeesIn(max)], turned = a != null && b != null && a > b;
    return makeWant({
      id: `w-${Date.now().toString(36)}`,
      words: words.trim().replace(/\s+/g, " ").slice(0, 120),
      minPrice: turned ? b : a,
      maxPrice: turned ? a : b,
      size: (SIZES[group]!.length && size) || undefined,
      forWhom,
      stores: on.filter((s) => !skip.includes(s)), // the ones switched on now, as the app keeps them
    });
  };
  const search = (e: React.FormEvent) => {
    e.preventDefault();
    const w = want();
    if (w.words) onSearch(wants?.find((x) => sameAsk(x, w)) ?? w);
  };
  return (
    <FullDialog title="Find something to buy" hideTitle focusFirst={!first} onClose={onClose}>
      <div className="flex items-center gap-1 pl-2 pr-5 pt-4">
        <BackArrow />
        <h2 className="min-w-0 flex-1 text-[22px] font-bold tracking-tight">Find something to buy</h2>
      </div>
      <form onSubmit={search} className="flex flex-col gap-4 px-5 pb-6 pt-3">
        <label className="flex flex-col gap-1.5">
          <span className={LABEL}>WHAT</span>
          {/* Search is never greyed out: on an empty box the browser points here and says so */}
          <input ref={box} autoFocus={!first} required pattern=".*\S.*" title="Type what you want, like white linen shirt" value={words} onChange={(e) => setWords(e.target.value)} placeholder="e.g. white linen shirt" maxLength={120} className={FIELD} />
        </label>
        <div className="grid grid-cols-2 gap-3">
          <label className="flex flex-col gap-1.5">
            <span className={LABEL}>FROM ₹</span>
            <input type="number" inputMode="numeric" min={1} step={1} value={from} onChange={(e) => setFrom(e.target.value)} placeholder="500" className={FIELD} />
          </label>
          <label className="flex flex-col gap-1.5">
            <span className={LABEL}>TO ₹</span>
            <input type="number" inputMode="numeric" min={1} step={1} value={max} onChange={(e) => setMax(e.target.value)} placeholder="1500" className={FIELD} />
          </label>
        </div>
        {SIZES[group]!.length > 0 && (
          <div className="flex flex-col gap-1.5">
            <span className={LABEL}>SIZE</span>
            <GlassMenu
              dark={dark}
              layer="z-[80]"
              grid
              trigger={
                <button type="button" aria-label={`Size: ${size || "any"}`} className={`${FIELD} flex cursor-pointer items-center justify-between text-left`}>
                  {size || <span className="text-muted-foreground">Any size</span>} <ChevronDown aria-hidden="true" className="size-5" />
                </button>
              }
              items={["", ...SIZES[group]!].map((s) => ({ label: s || "Any size", selected: s === (size ?? ""), onSelect: () => setSize(group, s) }))}
            />
          </div>
        )}
        <div role="group" aria-label="For" className="flex flex-wrap items-center gap-2">
          <span className={`${LABEL} mr-1`}>FOR</span>
          {([["men", "Men"], ["women", "Women"], [undefined, "Both"]] as const).map(([v, label]) => (
            <button key={label} type="button" aria-pressed={forWhom === v} onClick={() => setForWhom(v)} className={`${chip(forWhom === v)} min-h-12`}>{label}</button>
          ))}
        </div>
        <div className="flex flex-col gap-2">
          <span className={LABEL}>STORES</span>
          {switches.shopping ? (
            <>
              <div role="group" aria-label="Stores" className="flex flex-wrap gap-2">
                {offered.map((s) => {
                  const picked = !skip.includes(s);
                  return <button key={s} type="button" aria-pressed={picked} onClick={() => setSkip(picked ? [...skip, s] : skip.filter((x) => x !== s))} className={`${chip(picked)} min-h-12`}>{STORE_NAMES[s]}</button>;
                })}
              </div>
              <p className="text-[13px] text-muted-foreground">{NOT_READ}</p>
            </>
          ) : (
            <p className="text-[13px] text-muted-foreground">Shopping is off in Settings, so no store is searched. The ones below open in your browser.</p>
          )}
        </div>
        {opens.length > 0 && (
          <div className="flex flex-col gap-2">
            <span className={LABEL}>OR OPEN IN YOUR BROWSER</span>
            <div role="group" aria-label="Open in your browser" className="flex flex-wrap gap-2">
              {opens.map((s) => (
                <a key={s} href={storeLink(s, want())} target="_blank" rel="noopener noreferrer"
                  // nothing typed yet: the browser points at the box, as Search does
                  onClick={(e) => { if (!words.trim()) { e.preventDefault(); box.current?.reportValidity(); } }} className={`${chip(false)} min-h-12`}>
                  {STORE_NAMES[s]} <ArrowUpRight aria-hidden="true" className="size-4 opacity-65" />
                </a>
              ))}
            </div>
          </div>
        )}
        {/* always in reach, however many stores there are */}
        <div className="sticky bottom-0 -mb-2 bg-linear-to-t from-background from-75% to-transparent pb-3 pt-6">
          <button type="submit" className={SOLID}><Search aria-hidden="true" className="size-5" /> Search</button>
        </div>
        <p className="text-center text-[13px] text-muted-foreground">Your words and price go to these stores. Nothing about your closet does.</p>
      </form>
    </FullDialog>
  );
}

/** The form (with its words filled in, when `start` is text), then its results; or straight to a saved want's results. */
export function ShopFlow({ start, closet, weather, who, onBought, onClose }: { start?: Want | string; closet: Record<string, RailGarment[]>; weather: DayWeather | null; who?: "women" | "men" | "both"; onBought: OnBought; onClose: () => void }) {
  const [want, setWant] = React.useState<Want | undefined>(typeof start === "string" ? undefined : start);
  return want ? <ShopResults want={want} closet={closet} weather={weather} onBought={onBought} onClose={onClose} /> : <ShopSheet who={who} first={typeof start === "string" ? start : undefined} onSearch={setWant} onClose={onClose} />;
}
