"use client";

// Results for a want (docs/shopping/DESIGN.md §3, the twin of app/lib/shop_results.dart): one list from every store
// that answers, each card with the store's own picture (loaded from the store, never copied), price, size, how it sits
// with the closet, View on store and, at the Shopify shops, Add to cart and Order now (the shop's own cart and checkout,
// opened in the browser: Ambara orders nothing); a line for a store that didn't answer; "Also look on" for the rest. A
// want with a size shows only what comes in it. Back from a find's shop it is asked once whether it was bought; a yes makes
// the piece and hangs it (ADR-51). Searching
// keeps the want in Wants, with what was found (wants-view.tsx: Finds): that shows at once the next time, and a store is
// asked again only when its answer is 10 minutes old (ADR-43).
import * as React from "react";
import { ArrowUpRight, ChevronDown } from "lucide-react";
import type { RailGarment } from "@/components/ui/product-rail-gallery";
import { AiPick, AskChatGpt } from "./ai-pick";
import { NOT_HERE } from "./chatgpt";
import { useDark } from "./common";
import { FullDialog, QUIET, chip } from "./full-dialog";
import { GlassMenu, type GlassItem } from "./glass";
import { WornPhoto } from "./outfit";
import { AT_MYNTRA, COD, LINK_STORES, SORTS, STORE_NAMES, aged, alreadyOwn, alsoLookOn, askSite, cartLink, checked, fitsSize, goesWith, inSize, isFresh, keyOf, kindOf, mySizes, noSizes, once, percentOff, priceLine, priceSeen, readLook, rupees, sellsIt, sift, soldAt, storeLink, storesFor, type Finds, type Product, type Sift, type Sort, type StoreAnswer, type Want } from "./shop.ts";
import { firstTime, onPc, readSwitches, wake } from "./shop-settings";
import { briefFor } from "./suggest.ts";
import { dropWant, keepFinds, keepWant, readFinds, updateWant, useWants } from "./wants-view";
import type { DayWeather } from "./weather.ts";

/** `want`: as it is kept in Wants, with its count and time once the stores answered; `saving`: on its way there.
 *  `old`: what each store had the last time, shown until it answers. */
type Search = { want: Want; stores: string[]; answers: StoreAnswer[]; old: Record<string, Product[]>; saving?: boolean; /** Every store answered. */ done?: boolean; listeners: Set<() => void>; /** Tier B stores asked for the first time (shop-settings.tsx). */ told: string[] };
/** Every find there is now, the stores in the order asked. */
const findsOf = ({ stores, answers, old }: Pick<Search, "stores" | "answers" | "old">) =>
  once(stores.flatMap((s) => answers.find((a) => a.store === s && a.outcome === "found")?.products ?? old[s] ?? []));
/** The want whose results are open in this tab, so coming back from a shop's page opens them again (closet-app.tsx). */
export const OPEN_WANT = "closet-open-want";
/** The find whose shop was opened last, until it is said whether it was bought: in this tab, as OPEN_WANT is. */
const WENT = "closet-went";
type Went = { want: string; p: Product; size?: string };
function wentFrom(want: Want): Went | null {
  try {
    const w = JSON.parse(sessionStorage.getItem(WENT) ?? "null") as Went | null;
    return w?.want === want.id ? w : null;
  } catch {
    return null;
  }
}
/** A find was bought, in `size` (absent: not known), or is `owned` already: closet-app.tsx makes the piece and hangs it. */
export type OnBought = (p: Product, size?: string, owned?: boolean) => void;
// One search per want, however often React runs the effect (twice in development) and when it is closed and opened again
// meanwhile: one request per store. It goes when its stores have answered and nobody looks at it.
const searches = new Map<string, Search>();
const left = (s: Search) => { if (s.done && !s.listeners.size) searches.delete(s.want.id); };

function start(want: Want): Search {
  const had = searches.get(want.id);
  if (had) return had;
  const sw = readSwitches();
  const s: Search = { want, stores: sw.shopping ? storesFor(want, sw.on) : [], answers: [], old: {}, listeners: new Set(), told: [] };
  s.told = firstTime(s.stores);
  searches.set(want.id, s);
  keep(s);
  void search(s).finally(() => { s.done = true; left(s); });
  return s;
}
async function search(s: Search) {
  const { want } = s, kept = await readFinds(want.id).catch(() => ({}) as Finds), now = new Date();
  const ask = s.stores.filter((x) => !kept[x] || !isFresh(kept[x].at, now));
  s.answers = s.stores.filter((x) => !ask.includes(x)).map((store) => ({ store, outcome: "found", products: kept[store]!.products }));
  s.old = Object.fromEntries(Object.entries(kept).map(([x, f]) => [x, f.products.map((p) => aged(p, f.at))]));
  s.listeners.forEach((l) => l());
  const came = (await Promise.all(ask.map((store) => askSite(store, want).then((a) => {
    s.answers = [...s.answers, a];
    if (a.outcome === "found") void keepFinds(want.id, [a]); // at once: a reload halfway asks only the others
    s.listeners.forEach((l) => l());
    return a;
  })))).filter((a) => a.outcome === "found");
  // offline, switched off, or every store kept away: nothing was checked (shop_results.dart)
  if (!came.length) return;
  const ids = findsOf(s).filter((p) => inSize(p, want)).map(keyOf);
  s.want = checked(want, ids.length, new Date(), ids);
  void updateWant(s.want).catch(() => {}); // only if it is still kept: taken out here or in Wants meanwhile, it stays out
}
/** Into Wants; a full or blocked storage never stops the search, and the page then says it isn't there. */
function keep(s: Search) {
  s.saving = true;
  void keepWant(s.want).catch(() => {}).finally(() => { s.saving = false; s.listeners.forEach((l) => l()); });
}

const name = (store: string) => STORE_NAMES[store] ?? store;
const LINK = "inline-flex min-h-12 cursor-pointer items-center gap-1 text-[13.5px] font-medium underline-offset-4 outline-none hover:underline focus-visible:ring-2 focus-visible:ring-ring";

const NONE: never[] = [];
const PAGE = 40; // cards drawn at a time: a search can find 900

/** One of the menus over the finds, on the closet's own glass. */
function Choose({ label, value, items }: { label: string; value: string; items: GlassItem[] }) {
  return (
    <GlassMenu
      dark={useDark()}
      layer="z-[80]"
      align="start"
      trigger={<button type="button" aria-label={`${label}: ${value}`} className={`${chip(false)} min-h-12`}>{value} <ChevronDown aria-hidden="true" className="size-4" /></button>}
      items={items}
    />
  );
}

/** What `of` says of each find, the most common first, with how many. */
function tally(finds: Product[], of: (p: Product) => string | null) {
  const n = new Map<string, number>();
  for (const p of finds) {
    const k = of(p);
    if (k) n.set(k, (n.get(k) ?? 0) + 1);
  }
  return [...n].sort((a, b) => b[1] - a[1]);
}

/** `weather`: today's, for what can be worn when ChatGPT is asked. */
export function ShopResults({ want, closet, weather, onBought, onClose }: { want: Want; closet: Record<string, RailGarment[]>; weather: DayWeather | null; onBought: OnBought; onClose: () => void }) {
  const [search, setSearch] = React.useState<Search | null>(null);
  const [, bump] = React.useReducer((x: number) => x + 1, 0);
  const [by, setBy] = React.useState<Sift>({});
  const [drawn, setDrawn] = React.useState(PAGE);
  /** What ChatGPT is asked about: the finds as they stood at the tap. */
  const [asked, setAsked] = React.useState<ReturnType<typeof briefFor> | null>(null);
  const choose = (next: Sift) => { setBy({ ...by, ...next }); setDrawn(PAGE); };
  React.useEffect(() => {
    const s = start(want);
    setSearch(s);
    s.listeners.add(bump);
    bump();
    try { sessionStorage.setItem(OPEN_WANT, want.id); } catch { /* then it isn't opened again */ }
    return () => {
      s.listeners.delete(bump);
      try { sessionStorage.removeItem(OPEN_WANT); } catch { /* as above */ }
      // closed for good (not React running the effect again): opening it later starts from what was kept
      window.setTimeout(() => left(s), 0);
    };
  }, [want]);

  // Ambara can't see a purchase (the shop's pages are the browser's), so it asks, once, on coming back from one
  const [went, setWent] = React.useState<Went | null>(null);
  React.useEffect(() => {
    const back = () => { if (document.visibilityState === "visible") setWent(wentFrom(want)); };
    back();
    document.addEventListener("visibilitychange", back);
    return () => document.removeEventListener("visibilitychange", back);
  }, [want]);
  const goTo = (p: Product, size?: string) => {
    if (kindOf(want.words) === "innerwear") return; // the closet has no place for it
    try { sessionStorage.setItem(WENT, JSON.stringify({ want: want.id, p, size } satisfies Went)); } catch { /* then it isn't asked */ }
  };
  const answer = (yes: boolean) => {
    try { sessionStorage.removeItem(WENT); } catch { /* none was kept */ }
    setWent(null);
    if (yes && went) onBought(went.p, went.size);
  };
  /** "Add in the wardrobe" on ChatGPT's picks, and "Already owned" on a card: hung as a bought find is (`owned`: here already, and nobody knows what was paid), and not asked about again. */
  const hang = (p: Product, size?: string, owned?: boolean) => {
    if (went && keyOf(went.p) === keyOf(p)) answer(false);
    onBought(p, size, owned);
  };
  const hangs = kindOf(want.words) !== "innerwear"; // the closet has no place for it

  const answers = search?.answers ?? NONE, stores = search?.stores ?? NONE, old = search?.old;
  const done = !!search && answers.length === stores.length;
  // what the saved list itself says, read again after every change: never "Saved" on trust
  const wants = useWants(), kept = wants === null || !search || search.saving ? null : !!wants?.some((w) => w.id === want.id);
  const size = want.size?.trim();
  const every = React.useMemo(() => findsOf({ stores, answers, old: old ?? {} }), [answers, stores, old]);
  const all = React.useMemo(() => every.filter((p) => inSize(p, want)), [every, want]);
  const types = React.useMemo(() => tally(all, (p) => readLook(p).type), [all]);
  const colours = React.useMemo(() => tally(all, (p) => readLook(p).colour), [all]);
  const shops = React.useMemo(() => tally(all, (p) => p.store), [all]);
  const goes = React.useMemo(() => {
    const n = new Map<Product, number>();
    return (p: Product) => n.get(p) ?? (n.set(p, goesWith(p, closet).length), n.get(p)!);
  }, [closet]);
  const shown = React.useMemo(() => sift(all, want, by, goes), [all, want, by, goes]);
  /** Found by a re-check since its results were last looked at: first in the best match order. */
  const isNew = (p: Product) => !!want.fresh?.includes(keyOf(p));
  // the orders that no find here could be put in are left out: a rating is Myntra's, a date the Shopify shops'
  const sorts = (Object.keys(SORTS) as Sort[]).filter((s) => (s !== "rated" || all.some((p) => p.rating)) && (s !== "newest" || all.some((p) => p.listed)) && (s !== "off" || all.some((p) => p.mrp)));
  const prices = priceLine(want), filtered = !!(by.store || by.type || by.colour || by.sale || by.cod);
  const missing = answers.filter((a) => a.outcome !== "found" && !(a.store in AT_MYNTRA));
  // the brands at Myntra that didn't answer are one line, and links below with the rest
  const silent = answers.filter((a) => a.outcome !== "found" && a.store in AT_MYNTRA).map((a) => a.store);
  const own = LINK_STORES.filter((s) => want.stores.includes(s) && sellsIt(s, want));
  const also = alsoLookOn({ ...want, stores: stores.filter((s) => !silent.includes(s)) }).filter((s) => !own.includes(s));
  const opens = (list: string[]) => list.map((s) => (
    <a key={s} href={storeLink(s, want)} target="_blank" rel="noopener noreferrer" className={`${chip(false)} min-h-12`}>{name(s)} <ArrowUpRight aria-hidden="true" className="size-4 opacity-65" /></a>
  ));
  const unsaid = size ? stores.filter((s) => every.some((p) => p.store === s && noSizes(p)) && !all.some((p) => p.store === s)) : NONE;
  const offline = done && stores.length > 0 && answers.every((a) => a.outcome === "failed"), cut = offline && !navigator.onLine;
  // on the copy on Vercel: is it the stores, or is something missing there? (with a wrong key every store but Zara fails)
  const none = done && stores.length > 0 && !answers.some((a) => ["found", "refused", "blocked"].includes(a.outcome));
  const [problem, setProblem] = React.useState<string>();
  React.useEffect(() => { if (none) void wake().then(setProblem); }, [none]);
  const toggle = () => {
    if (!search) return;
    if (kept) return void dropWant(want.id).catch(() => {});
    keep(search); // with its count, once the stores answered
    bump();
  };
  const title = [want.words, prices].filter(Boolean).join(" · ");
  // on the results and over the AI's picks alike: whichever page is in front
  const bought = went && (
    <div role="group" aria-label="Did you buy it?" className="sticky bottom-0 z-10 mt-auto flex flex-col gap-2.5 border-t border-foreground/10 bg-background px-4 py-3">
      <div className="flex items-center gap-3">
        {/* eslint-disable-next-line @next/next/no-img-element */}
        {went.p.image && <img src={went.p.image} alt="" width={36} height={48} referrerPolicy="no-referrer" className="h-12 w-9 shrink-0 rounded-lg bg-foreground/5 object-cover" />}
        <p role="status" className="min-w-0 text-[15px] font-semibold leading-snug">
          Did you buy it?
          <span className="line-clamp-1 text-[13px] font-normal text-muted-foreground">{went.p.name}{went.size ? ` · ${went.size}` : ""}</span>
        </p>
      </div>
      <div className="grid grid-cols-2 gap-2">
        <button type="button" onClick={() => answer(false)} className={`${chip(false)} min-h-12 justify-center`}>Not yet</button>
        <button type="button" onClick={() => answer(true)} className={`${chip(true)} min-h-12 justify-center`}>Yes, hang it</button>
      </div>
    </div>
  );

  return (
    <FullDialog title={title} onClose={onClose}>
      <div className="flex flex-col px-4 pb-6 text-center">
        <p role="status" className="flex min-h-12 items-center justify-center gap-1 text-[13px] text-muted-foreground">
          {kept == null ? "Saving to Wants…" : kept ? "Saved to Wants ·" : "Not in Wants ·"}
          {kept != null && <button type="button" onClick={toggle} className={`${QUIET} min-h-12 px-2 text-foreground`}>{kept ? "Remove" : "Save"}</button>}
        </p>
        {!done && <progress value={answers.length} max={Math.max(1, stores.length)} aria-label="Stores answering" className="h-1 w-full overflow-hidden rounded-full accent-current" />}
        <div className="flex flex-wrap items-center justify-center gap-2 py-2">
          <span className="w-full text-[13px] text-muted-foreground">{shown.length}{filtered ? ` of ${all.length}` : ""} found{size ? ` in size ${size}` : ""}</span>
          <Choose label="Sort" value={SORTS[by.sort ?? "match"]} items={sorts.map((s) => ({ label: SORTS[s], selected: s === (by.sort ?? "match"), onSelect: () => choose({ sort: s }) }))} />
          {(shops.length > 1 || by.store) && (
            <Choose label="Store" value={by.store ? name(by.store) : "All stores"} items={[
              { label: "All stores", selected: !by.store, onSelect: () => choose({ store: undefined }) },
              ...shops.map(([s, n]) => ({ label: name(s), note: String(n), selected: s === by.store, onSelect: () => choose({ store: s }) })),
            ]} />
          )}
          {(types.length > 1 || by.type) && (
            <Choose label="Type" value={by.type ?? "Any type"} items={[
              { label: "Any type", selected: !by.type, onSelect: () => choose({ type: undefined }) },
              ...types.map(([t, n]) => ({ label: t, note: String(n), selected: t === by.type, onSelect: () => choose({ type: t }) })),
            ]} />
          )}
          {(colours.length > 1 || by.colour) && (
            <Choose label="Colour" value={by.colour ?? "Any colour"} items={[
              { label: "Any colour", selected: !by.colour, onSelect: () => choose({ colour: undefined }) },
              ...colours.map(([c, n]) => ({ label: c, note: String(n), selected: c === by.colour, onSelect: () => choose({ colour: c }) })),
            ]} />
          )}
          {all.some((p) => p.store in COD) && <button type="button" aria-pressed={!!by.cod} onClick={() => choose({ cod: !by.cod })} className={`${chip(!!by.cod)} min-h-12`}>Cash on Delivery</button>}
          {all.some((p) => p.mrp) && <button type="button" aria-pressed={!!by.sale} onClick={() => choose({ sale: !by.sale })} className={`${chip(!!by.sale)} min-h-12`}>On sale</button>}
        </div>
        {own.length > 0 && (
          <div role="group" aria-label="On their own page" className="flex flex-wrap items-center justify-center gap-2 py-2">
            <span className="w-full text-[13px] text-muted-foreground">On their own page, with your words:</span>
            {opens(own)}
          </div>
        )}
        {!!search?.told.length && (
          <p className="pb-1 text-[12.5px] text-muted-foreground">First search at {search.told.map(name).join(", ")}: their terms don’t allow apps to read them automatically. Ambara does it only when you search, re-check your wants or add a piece from a link, at your own risk. Each has a switch in Settings, Shopping.</p>
        )}
        {all.some((p) => p.buy) && (
          <p className="pb-1 text-[12.5px] text-muted-foreground">Add to cart and Order now open the shop’s own page. There you pick Cash on Delivery and place the order yourself.</p>
        )}

        {!onPc() && shown.some((p) => p.price > 0) && <p className="pb-1 text-[12.5px] text-muted-foreground">{NOT_HERE}</p>}
        {/* `key`: after its page closes, whether he is signed in is asked again */}
        {onPc() && shown.some((p) => p.price > 0) && <AskChatGpt key={String(!!asked)} onClick={() => setAsked(briefFor(want, shown, closet, weather))} />}

        <ul className="flex flex-col divide-y divide-foreground/10">
          {shown.slice(0, drawn).map((p) => <Card key={keyOf(p)} p={p} want={want} closet={closet} isNew={isNew(p)} onGo={(size) => goTo(p, size)} onOwn={hangs ? (size) => hang(p, size, true) : undefined} />)}
        </ul>
        {shown.length > drawn && <More key={drawn} onSeen={() => setDrawn((n) => n + PAGE)} />}

        {none && !onPc() && !cut && (
          <p role="status" className="pt-6 text-[14px] font-semibold">
            {problem === "settings"
              ? "Shopping isn’t set up on this website yet. On Vercel, AMBARA_BACKEND or AMBARA_KEY is missing or too short, or the site wasn’t deployed again after they were added."
              : problem === "key"
                ? "The server on Render doesn’t accept this website’s key. AMBARA_KEY must be the same on Render and on Vercel, 32 characters or more."
                : "The server may still be waking up. Wait a minute, then search again from Wants."}
          </p>
        )}
        {done && !shown.length && (
          <p className="py-6 text-center text-[14px] text-muted-foreground">
            {offline
              ? cut ? "No connection. Your wants are saved; search again from Wants when you’re online." : "No store answered. Your wants are saved; search again from Wants."
              : !stores.length
                ? "No store is switched on for this. The stores below open in your browser."
                : filtered
                  ? "Nothing left with these filters. Take one off to see more."
                  : every.length
                    ? `None of the ${every.length} finds says it comes in size ${size}. For another size, search again from +.`
                  : `Nothing${prices ? ` ${prices}` : ""} in these stores. Try other words${prices ? ", another price," : ""} or the stores below.`}
          </p>
        )}
        {offline && shown.length > 0 && <p className="text-[13.5px]">{cut ? "No connection" : "No store answered"}: these are the finds from last time.</p>}
        {[
          ...(offline ? NONE : missing).map((a): [string, string] => [a.store, a.outcome === "off" ? (onPc() ? "is off on this PC (web/shop-stores.json)." : "isn’t searched from here.") : a.outcome === "later" ? "next time." : "didn’t answer."]),
          ...unsaid.map((s): [string, string] => [s, "doesn’t say its sizes."]),
        ].map(([s, why]) => (
          <p key={`${s} ${why}`} className="flex flex-wrap items-center justify-center gap-x-1 text-[13.5px]">
            {name(s)} {why}
            <a href={storeLink(s, want)} target="_blank" rel="noopener noreferrer" className={LINK}>Open {name(s)} <ArrowUpRight aria-hidden="true" className="size-4" /></a>
          </p>
        ))}

        {!offline && silent.length > 0 && <p className="py-3 text-[13.5px]">{silent.map(name).join(", ")} didn’t answer at Myntra.</p>}

        {also.length > 0 && (
          <>
            <p className="mt-4 text-[12px] font-semibold tracking-[0.2em] text-muted-foreground">ALSO LOOK ON</p>
            {/* every store not searched (with Shopping off, all of them) or not answering, and not a button above */}
            <div className="mt-2 flex flex-wrap justify-center gap-2">{opens(also)}</div>
          </>
        )}
        <p className="mt-4 text-[12.5px] text-muted-foreground">Prices are the stores’ own. One with a time is what it was then.</p>
      </div>
      {bought}
      {asked && <AiPick brief={asked.brief} finds={asked.finds} closet={closet} foot={bought} onClose={() => setAsked(null)}
        card={(p) => <Card p={p} want={want} closet={closet} isNew={isNew(p)} onGo={(size) => goTo(p, size)} onAdd={hangs ? (size) => hang(p, size) : undefined} />} />}
    </FullDialog>
  );
}

/** The end of the cards drawn so far: the next ones come once it is near the screen. */
function More({ onSeen }: { onSeen: () => void }) {
  const end = React.useRef<HTMLDivElement>(null), seen = React.useRef(onSeen);
  React.useEffect(() => {
    const o = new IntersectionObserver((e) => { if (e.some((x) => x.isIntersecting)) seen.current(); }, { rootMargin: "800px" });
    o.observe(end.current!);
    return () => o.disconnect();
  }, []);
  return <div ref={end} aria-hidden="true" className="h-12" />;
}

/** One result: picture, name, store and price, the want's size (every size when it has none), the closet line; under them,
 *  across the card, the cart links where the shop has them, View on store, what Cash on Delivery costs under its button, and Already owned.
 *  `onGo`: its shop was opened, with the size if one is known. `onAdd`: "Add in the wardrobe" too (the AI's picks only); `onOwn`: "Already owned" (everywhere else). */
function Card({ p, want, closet, isNew, onGo, onAdd, onOwn }: { p: Product; want: Want; closet: Record<string, RailGarment[]>; isNew: boolean; onGo: (size?: string) => void; onAdd?: (size?: string) => void; onOwn?: (size?: string) => void }) {
  const own = React.useMemo(() => alreadyOwn(p, closet), [p, closet]);
  const goes = React.useMemo(() => (own ? [] : goesWith(p, closet)), [p, closet, own]);
  const mine = want.size, sizes = mySizes(p, want);
  /** A shirt sized by chest says which of the owner's it is: "40 (M)". */
  const said = (s: string) => (!mine || fitsSize(s, mine) ? s : `${s} (${mine})`);
  // the size for the cart: the want's, the only one, or none to pick (""); else the owner picks
  const [picked, setPicked] = React.useState<string>();
  const size = picked ?? (!p.sizes.length ? "" : mine || sizes.length === 1 ? sizes[0] : undefined);
  const [ask, setAsk] = React.useState(false);
  const offered = !sizes.length ? null : p.sizesInStock ? `${sizes.map(said).join(" ")} in stock` : `Size${sizes.length > 1 ? "s" : ""} ${said(sizes[0]!)}${sizes.length > 1 ? `–${said(sizes.at(-1)!)}` : ""} offered`;
  const note = !p.buy ? "" : ask ? "Pick a size first." : COD[p.store] != null ? ["Cash on Delivery", COD[p.store]].filter(Boolean).join(": ") : "";
  const wide = "min-h-12 justify-center px-2! text-[13px]!";
  return (
    <li className="py-4">
      <div className="flex gap-3 text-left">
        {p.image ? (
          // the store's own picture, straight from the store: never downloaded or kept
          // eslint-disable-next-line @next/next/no-img-element
          <img src={p.image} alt="" width={96} height={128} loading="lazy" referrerPolicy="no-referrer" className="h-32 w-24 shrink-0 rounded-xl bg-foreground/5 object-cover" />
        ) : (
          <span aria-hidden="true" className="h-32 w-24 shrink-0 rounded-xl bg-foreground/5" />
        )}
        <div className="flex min-w-0 flex-1 flex-col">
          {isNew && <p className="text-[12px] font-bold">New</p>}
          <p className="line-clamp-2 text-[15px] font-medium leading-snug">{p.name}</p>
          <p className="mt-0.5 text-[13.5px]">
            {soldAt(p.store)} · {p.price ? <span className="font-semibold">{priceSeen(p, new Date())}</span> : "price at the shop"}
            {p.mrp != null && <> <s className="text-muted-foreground">{rupees(p.mrp)}</s> {percentOff(p)}%{"\u00a0"}off</>}
            {p.rating != null && <> · ★{"\u00a0"}{p.rating}</>}
          </p>
          {p.buy && sizes.length > 0 ? (
            <div role="group" aria-label="Size" className="mt-1.5 flex flex-wrap gap-2">
              {sizes.map((s) => (
                <button key={s} type="button" aria-pressed={s === size} onClick={() => { setPicked(s); setAsk(false); }} className={`${chip(s === size)} relative min-h-10! min-w-10 justify-center px-2.5! before:absolute before:-inset-1`}>{said(s)}</button>
              ))}
            </div>
          ) : offered && <p className="text-[13px] text-muted-foreground">{offered}</p>}
          {own ? (
            <p className="mt-1 flex items-center gap-2 text-[13px]">
              <span className="relative h-9 w-8 shrink-0"><WornPhoto piece={own} /></span>
              You already own: {own.name}
            </p>
          ) : goes.length > 0 && (
            <details className="mt-1 text-[13px]">
              <summary className="flex min-h-12 cursor-pointer list-none items-center gap-1 outline-none focus-visible:ring-2 focus-visible:ring-ring">Goes with {goes.length} of your pieces ›</summary>
              <ul className="flex flex-wrap gap-x-3 gap-y-1 pb-1 text-muted-foreground">{goes.map((g) => <li key={g.id}>{g.name}</li>)}</ul>
            </details>
          )}
        </div>
      </div>
      <div className="mt-3 grid grid-cols-2 gap-2">
        {p.buy && ([false, true] as const).map((now) => {
          const link = size != null && cartLink(p, size, now), label = !now ? "Add to cart" : p.store in COD ? "Order now · COD" : "Order now";
          return link
            ? <a key={label} href={link} onClick={() => onGo(size)} target="_blank" rel="noopener noreferrer" className={`${chip(!now)} ${wide}`}>{label}</a>
            : <button key={label} type="button" onClick={() => setAsk(true)} className={`${chip(!now)} ${wide}`}>{label}</button>;
        })}
        <a href={p.url} onClick={() => onGo(size)} target="_blank" rel="noopener noreferrer" className={`${chip(false)} ${wide} ${note || onOwn ? "" : "col-span-2"}`}>View on store</a>
        {p.buy && <p role="status" className={note ? `self-center text-balance text-[12.5px] leading-snug ${ask ? "font-semibold" : "text-muted-foreground"}` : "sr-only"}>{note}</p>}
        {onOwn && <button type="button" onClick={() => onOwn(size)} className={`${chip(false)} ${wide} ${note ? "col-span-2" : ""}`}>Already owned</button>}
        {onAdd && <button type="button" onClick={() => onAdd(size)} className={`${chip(!p.buy)} ${wide} col-span-2`}>Add in the wardrobe</button>}
      </div>
    </li>
  );
}
