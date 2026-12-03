"use client";

// Settings → Shopping (docs/shopping/DESIGN.md §6, the twin of app/lib/shop_settings.dart): Shopping on or off, the
// stores Ambara reads (tier A always; each tier B one a switch with its terms note) and the ones that only open in
// the browser. Kept in this browser (localStorage "closet-shop-v1"); on this site the PC's web/shop-stores.json also
// has to allow a store before /api/shop asks it. On the copy on Vercel the owner's password opens shopping (ADR-64).
import * as React from "react";
import { OUTLINE, SOLID } from "./full-dialog";
import { AT_MYNTRA, LINK_STORES, READ_STORES, STORE_NAMES, TIER_B, servedBy } from "./shop.ts";

const KEY = "closet-shop-v1";
export type ShopSwitches = { shopping: boolean; on: string[] };
/** The owner's choice of 1 Dec 2026: Shopping on, all five tier B stores on. */
const ALL_ON: ShopSwitches = { shopping: true, on: [...TIER_B] };

export function readSwitches(): ShopSwitches {
  try {
    const j = JSON.parse(localStorage.getItem(KEY) ?? "null") as Partial<Record<keyof ShopSwitches, unknown>> | null;
    if (j) return { shopping: j.shopping !== false, on: Array.isArray(j.on) ? [...TIER_B].filter((s) => (j.on as unknown[]).includes(s)) : ALL_ON.on };
  } catch { /* unreadable: as the owner chose */ }
  return ALL_ON;
}

/** Whether this page runs on the owner's PC. */
export const onPc = () => ["localhost", "127.0.0.1", "[::1]"].includes(location.hostname);
const IN = "ambara-in-v1"; // until when this browser is in: only for what the page shows, /api goes by its own cookie
/** Whether /api asks stores for this page: on the PC, and elsewhere once the password was entered (ADR-64). */
export const mayShop = () => {
  if (onPc()) return true;
  try { return Number(localStorage.getItem(IN)) > Date.now(); } catch { return false; }
};
export const NOT_HERE = "Shopping on this website opens with your password, in Settings, Shopping. Without it no store is asked from here.";

type Entry = { ready: boolean; until: number };
/** Asks /api/enter (with `body`: the password, or out) and remembers its answer. Null: no answer, and nothing changes. */
async function entry(body?: object): Promise<(Entry & { error?: string }) | null> {
  try {
    const res = await fetch("/api/enter", { cache: "no-store", ...(body && { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) }) });
    const e = (await res.json()) as Entry & { error?: string };
    if (!res.ok) return { ready: true, until: 0, error: e.error ?? "That didn’t work. Try again." };
    if (e.until) localStorage.setItem(IN, String(e.until));
    else localStorage.removeItem(IN);
    return e;
  } catch {
    return null;
  }
}
/** When the site opens elsewhere, in already: is it still so? It also starts waking the backend. */
export const stillIn = () => { if (!onPc() && mayShop()) void entry(); };

/** Elsewhere than on the PC: the password that opens shopping. In Settings, and in a search that is locked: `onIn` then
 *  runs it. */
export function Password({ onIn }: { onIn?: () => void }) {
  const [e, setE] = React.useState<Awaited<ReturnType<typeof entry>>>(), [busy, setBusy] = React.useState(false), [word, setWord] = React.useState("");
  const opened = React.useRef(onIn);
  opened.current = onIn;
  React.useEffect(() => { void entry().then((now) => { setE(now); if (now?.until) opened.current?.(); }); }, []);
  const ask = async (body: object) => {
    setBusy(true);
    const now = await entry(body);
    setBusy(false);
    setE((was) => now ?? { ready: true, until: was?.until ?? 0, error: "The website didn’t answer. Try again." });
    if (!now?.until) return;
    setWord("");
    opened.current?.();
  };
  if (e === undefined) return null;
  if (!e || !e.ready) return <p className="text-xs text-muted-foreground">{e ? "Shopping isn’t set up on this copy of the website: its three settings on Vercel are missing or too short (backend/README.md)." : "The website didn’t answer. Open Settings again."}</p>;
  return (
    <form onSubmit={(ev) => { ev.preventDefault(); void ask({ password: word }); }} className="flex flex-col gap-2 py-1">
      {e.until ? (
        <>
          <p className="text-sm">Open in this browser until {new Date(e.until).toLocaleDateString("en-GB")}</p>
          <button type="button" disabled={busy} onClick={() => void ask({ out: true })} className={OUTLINE}>Lock it</button>
        </>
      ) : (
        <>
          <label htmlFor="shop-password" className="text-sm">Your password for shopping here</label>
          <input id="shop-password" type="password" autoComplete="current-password" value={word} onChange={(ev) => setWord(ev.target.value)} className="h-12 w-full rounded-full border border-foreground/20 bg-transparent px-5 text-base outline-none focus-visible:ring-2 focus-visible:ring-ring" />
          <button type="submit" disabled={busy || !word.trim()} className={SOLID}>{busy ? "Checking…" : "Open shopping"}</button>
        </>
      )}
      {e.error && <p role="alert" className="text-[13px] font-medium">{e.error}</p>}
    </form>
  );
}

/** The switches, read once in the browser (all on until then). */
export function useShopSwitches() {
  const [s, setS] = React.useState<ShopSwitches>(ALL_ON);
  React.useEffect(() => setS(readSwitches()), []);
  const put = (next: ShopSwitches) => {
    setS(next);
    try { localStorage.setItem(KEY, JSON.stringify(next)); } catch { /* full or blocked: this visit only */ }
  };
  return { ...s, setShopping: (shopping: boolean) => put({ ...s, shopping }), setStore: (store: string, on: boolean) => put({ ...s, on: [...TIER_B].filter((x) => (x === store ? on : s.on.includes(x))) }) };
}

const terms = (name: string) =>
  `${name}'s terms don't allow apps to read it automatically. Ambara would read it only when you search, re-check your wants, or add a piece from one of its links. On at your own risk.`;

/** The tier B stores among `stores` that are searched for the first time in this browser: their terms are told then, once. */
export function firstTime(stores: readonly string[]): string[] {
  const all = [...new Set(stores.map(servedBy))].filter((s) => TIER_B.has(s));
  try {
    const j: unknown = JSON.parse(localStorage.getItem("closet-shop-told-v1") ?? "[]"), told = Array.isArray(j) ? j : [];
    const now = all.filter((s) => !told.includes(s));
    if (now.length) localStorage.setItem("closet-shop-told-v1", JSON.stringify([...told, ...now]));
    return now;
  } catch {
    return all; // unreadable or blocked: rather twice than never
  }
}

const SWITCH = "size-5 shrink-0 cursor-pointer accent-current disabled:cursor-default";

/** The Shopping part of Settings: a section to put inside the Settings dialog. */
export function ShopSettings() {
  const s = useShopSwitches();
  const tierA = READ_STORES.filter((x) => x.startsWith("shopify:")).map((x) => STORE_NAMES[x]).join(" · ");
  return (
    <section aria-labelledby="set-shop" className="flex flex-col gap-1">
      <h3 id="set-shop" className="text-xs font-medium text-muted-foreground">Shopping</h3>
      {!onPc() && <Password />}
      <label className="flex min-h-12 cursor-pointer items-center justify-between gap-3">
        <span className="text-sm">Shopping</span>
        <input type="checkbox" role="switch" checked={s.shopping} onChange={(e) => s.setShopping(e.target.checked)} className={SWITCH} />
      </label>
      <p className="text-xs text-muted-foreground">Your words and price go only to the stores switched on here. Nothing about your closet does. {onPc() && "“Ask ChatGPT which one to buy” sends the names of your clothes to ChatGPT, only after you read the message."}</p>
      <p className="mt-2 text-sm font-medium">Stores Ambara reads</p>
      <p className="flex min-h-12 items-center text-sm">{tierA}</p>
      {READ_STORES.filter((x) => TIER_B.has(x)).map((x) => (
        <div key={x} className="flex flex-col">
          <label className="flex min-h-12 cursor-pointer items-center justify-between gap-3">
            <span className="text-sm">{STORE_NAMES[x]}</span>
            <input type="checkbox" role="switch" disabled={!s.shopping} checked={s.on.includes(x)} onChange={(e) => s.setStore(x, e.target.checked)} className={SWITCH} />
          </label>
          <p className="pb-1 text-xs text-muted-foreground">{terms(STORE_NAMES[x]!)}{x === "myntra" && ` With it: ${Object.keys(AT_MYNTRA).map((b) => STORE_NAMES[b]).join(", ")}, searched at Myntra.`}</p>
        </div>
      ))}
      <p className="mt-2 text-sm">On their own page only: {LINK_STORES.map((x) => STORE_NAMES[x]).join(", ")}</p>
      <p className="text-xs text-muted-foreground">{onPc() ? "On this website the stores are asked from the PC Ambara runs on, and only those its web/shop-stores.json allows." : "Here the stores are asked from your own servers, only after your password. Zara isn’t."}</p>
    </section>
  );
}
