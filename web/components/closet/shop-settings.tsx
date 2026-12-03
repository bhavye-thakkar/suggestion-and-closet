"use client";

// Settings → Shopping (docs/shopping/DESIGN.md §6, the twin of app/lib/shop_settings.dart): Shopping on or off, the
// stores Ambara reads (tier A always; each tier B one a switch with its terms note) and the ones that only open in
// the browser. Kept in this browser (localStorage "closet-shop-v1"); on this site the PC's web/shop-stores.json also
// has to allow a store before /api/shop asks it. The copy on Vercel is open to anyone (ADR-65).
import * as React from "react";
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
/** Elsewhere than on the PC: starts waking the backend, which sleeps when nobody asks, and says what is missing there (app/api/awake). */
export const wake = async (): Promise<string | undefined> => {
  if (onPc()) return undefined;
  const j = (await fetch("/api/awake", { cache: "no-store" }).then((r) => r.json()).catch(() => null)) as { problem?: string } | null;
  return j?.problem;
};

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
      <p className="text-xs text-muted-foreground">{onPc() ? "On this website the stores are asked from the PC Ambara runs on, and only those its web/shop-stores.json allows." : "Here the stores are asked from Ambara’s own servers. Zara isn’t."}</p>
    </section>
  );
}
