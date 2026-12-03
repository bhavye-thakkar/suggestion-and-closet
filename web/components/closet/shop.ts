// Finding something to buy: wants, the stores Ambara may read, and how a find sits with the closet. The twin of
// app/lib/shop.dart (same names in TypeScript case), both pinned by app/test/shop_cases.json through
// scripts/check-shop.mts (docs/shopping/TRD.md §3, §4). A browser can't call the stores (CORS), so on the site each
// store is asked through the PC's own route, app/api/shop/route.ts, which runs ShopEngine; the page uses askSite.
//
// ponytail: no picks yet: Want has no last.
import { TYPES } from "./catalog.ts";
import { COLOURS, PATTERNS } from "./cutout.ts";
import { SLOTS, pairScore, type Piece } from "./stylist.ts";
import { pieceWords } from "./taste.ts";

/** Every store request says who it is, and nothing else about the device. */
export const SHOP_AGENT = "Ambara/1.0 (personal wardrobe app)";
export const SHOP_TIMEOUT_MS = 12_000;

/** Tier A: Shopify's own Storefront API, free and allowed. */
export const RARE_RABBIT = "shopify:thehouseofrare.com";

/** The stores Ambara reads, tier A first. The tier B ones (TIER_B) each have a switch, all on unless switched off. */
export const READ_STORES = [
  RARE_RABBIT,
  "shopify:vahro.in",
  "shopify:www.bonkerscorner.com",
  "shopify:thebearhouse.com",
  "shopify:nobero.com",
  "shopify:www.powerlook.in",
  "shopify:levi.in",
  "shopify:spykar.com",
  "shopify:shop.timexindia.com",
  "shopify:www.gonoise.com",
  "shopify:heelium.in",
  "shopify:socksxpress.com",
  "shopify:www.mintandoak.in",
  "shopify:soxytoes.com",
  "shopify:www.jockey.in",
  "shopify:xyxxcrew.com",
  "shopify:bummer.in",
  "shopify:freecultr.com",
  "myntra", "hm", "uniqlo", "zara", "flipkart",
  "bewakoof", "souledstore", "mango", "snitch", "nike", "adidas", "underarmour", "bershka", "marksandspencer", "titan", "fastrack", "fossil", "casio",
];
export const TIER_B = new Set(["myntra", "hm", "uniqlo", "zara", "flipkart"]);

/** Brands whose own sites keep programs out, searched where they also sell: at Myntra, one request each, under its name
 *  for them (its own brand filter's, 2 Dec 2026). Their switch is Myntra's, and so is a no (NOTES ADR-50). */
export const AT_MYNTRA: Record<string, string[]> = {
  bewakoof: ["Bewakoof", "Bewakoof Heavy Duty", "Bewakoof Plus", "Bewakoof AIR"],
  souledstore: ["The Souled Store"],
  mango: ["MANGO MAN", "MANGO", "MANGO MNG"],
  snitch: ["Snitch"],
  nike: ["Nike"],
  adidas: ["ADIDAS", "ADIDAS Originals"],
  underarmour: ["UNDER ARMOUR"],
  bershka: ["Bershka"],
  marksandspencer: ["Marks & Spencer"],
  titan: ["Titan"],
  fastrack: ["Fastrack"],
  fossil: ["Fossil"],
  casio: ["CASIO"],
};
/** The store that answers for `store`: itself, or Myntra. */
export const servedBy = (store: string) => (store in AT_MYNTRA ? "myntra" : store);
/** "Zara", "Nike at Myntra": where a find of `store` is sold. */
export const soldAt = (store: string) => (STORE_NAMES[store] ?? store) + (store in AT_MYNTRA ? " at Myntra" : "");
/** Whether the Settings switches let `store` be read (`on` undefined: all of them). */
export const isOn = (store: string, on?: readonly string[] | null) => on == null || !TIER_B.has(servedBy(store)) || on.includes(servedBy(store));

/** Tier C: they refuse programs and sell nowhere Ambara may read. Picked like the others, they are a button on the results
 *  that opens their own search page (storeLink). */
export const LINK_STORES = ["amazon", "ajio", "nykaa", "tatacliq"];

/** What a shop sells, for the ones that don't sell everything: a want for a watch is never sent to a shirt shop, so a
 *  search asks 8 Shopify shops at most. A store not listed here is asked for anything. */
export const SELLS: Record<string, string[]> = {
  "shopify:vahro.in": ["clothes"],
  "shopify:www.bonkerscorner.com": ["clothes"],
  "shopify:thebearhouse.com": ["clothes"],
  "shopify:nobero.com": ["clothes"],
  "shopify:www.powerlook.in": ["clothes"],
  "shopify:levi.in": ["clothes"],
  "shopify:spykar.com": ["clothes"],
  "shopify:shop.timexindia.com": ["watch"],
  "shopify:www.gonoise.com": ["watch"],
  "shopify:heelium.in": ["socks"],
  "shopify:socksxpress.com": ["socks"],
  "shopify:www.mintandoak.in": ["socks"],
  "shopify:soxytoes.com": ["socks"],
  "shopify:www.jockey.in": ["innerwear", "socks"],
  "shopify:xyxxcrew.com": ["innerwear"],
  "shopify:bummer.in": ["innerwear"],
  "shopify:freecultr.com": ["innerwear"],
  bewakoof: ["clothes", "shoes", "innerwear"],
  souledstore: ["clothes", "shoes", "socks", "innerwear"],
  mango: ["clothes", "shoes"],
  snitch: ["clothes", "shoes"],
  nike: ["clothes", "shoes", "socks"],
  adidas: ["clothes", "shoes", "socks"],
  underarmour: ["clothes", "shoes", "socks", "innerwear"],
  bershka: ["clothes", "shoes"],
  marksandspencer: ["clothes", "shoes", "socks", "innerwear"],
  titan: ["watch"],
  fastrack: ["watch"],
  fossil: ["watch"],
  casio: ["watch"],
};

/** Men's shops: not asked for a want for women. */
export const MENS_SHOPS = new Set(["shopify:vahro.in", "shopify:thebearhouse.com", "shopify:www.powerlook.in", "shopify:xyxxcrew.com"]);

export const STORE_NAMES: Record<string, string> = {
  [RARE_RABBIT]: "Rare Rabbit",
  "shopify:vahro.in": "Vahro",
  "shopify:www.bonkerscorner.com": "Bonkers Corner",
  "shopify:thebearhouse.com": "The Bear House",
  "shopify:nobero.com": "Nobero",
  "shopify:www.powerlook.in": "Powerlook",
  "shopify:levi.in": "Levi’s",
  "shopify:spykar.com": "Spykar",
  "shopify:shop.timexindia.com": "Timex",
  "shopify:www.gonoise.com": "Noise",
  "shopify:heelium.in": "Heelium",
  "shopify:socksxpress.com": "SocksXpress",
  "shopify:www.mintandoak.in": "Mint & Oak",
  "shopify:soxytoes.com": "SoxyToes",
  "shopify:www.jockey.in": "Jockey",
  "shopify:xyxxcrew.com": "XYXX",
  "shopify:bummer.in": "Bummer",
  "shopify:freecultr.com": "Freecultr",
  myntra: "Myntra",
  hm: "H&M",
  uniqlo: "Uniqlo",
  zara: "Zara",
  flipkart: "Flipkart",
  amazon: "Amazon",
  ajio: "Ajio",
  nykaa: "Nykaa Fashion",
  tatacliq: "Tata CLiQ",
  bewakoof: "Bewakoof",
  souledstore: "The Souled Store",
  mango: "Mango",
  snitch: "Snitch",
  nike: "Nike",
  adidas: "Adidas",
  underarmour: "Under Armour",
  bershka: "Bershka",
  marksandspencer: "Marks & Spencer",
  titan: "Titan",
  fastrack: "Fastrack",
  fossil: "Fossil",
  casio: "Casio",
};

/** One store result, kept with its want until the next one (`aged`, ADR-43). `image` is the store's own https link,
 *  shown from there and never downloaded. `colour`, `type`, `gender` are the store's own words. */
export type Product = {
  store: string;
  id: string;
  name: string;
  url: string;
  brand?: string;
  image?: string;
  /** Its other pictures, where the search says them and they are of this very colour (a Shopify product in one colour): for the model. */
  images?: string[];
  /** Rupees, what you pay now (0: no longer known, see `aged`); `mrp` is the struck-through price (absent when there is none). */
  price: number;
  mrp?: number;
  sizes: string[];
  /** false: `sizes` are the sizes offered, not the ones in stock (Uniqlo's search). */
  sizesInStock: boolean;
  colour?: string;
  type?: string;
  gender?: string;
  /** The store's own average, out of 5 (Myntra's search says it; the others' don't). */
  rating?: number;
  /** When the shop put it up, "2026-10-01T…" (Shopify shops). */
  listed?: string;
  /** Size → the shop's own number for it, the sizes in stock ("" where it has none): for cartLink. */
  buy?: Record<string, string>;
  /** A kept find whose price isn't from just now: when the store said it. */
  seen?: Date;
};

/** The same search, typed again: the want there is opens, with its finds, instead of a second one like it. */
export function sameAsk(a: Want, b: Want) {
  const ask = (w: Want) => JSON.stringify([w.words.trim().toLowerCase().replace(/\s+/g, " "), w.minPrice, w.maxPrice, w.size, w.forWhom, [...w.stores].sort()]);
  return ask(a) === ask(b);
}

/** What a want keeps of each store: its last answer, never a history. */
export type Finds = Record<string, { at: Date; products: Product[] }>;
/** Still as the store had it: shown whole, and the store isn't asked again. Shopify's terms let a price stand for 10 minutes. */
export const isFresh = (at: Date, now: Date) => Math.abs(now.getTime() - at.getTime()) < 10 * 60_000;
/** A kept find after that: its sizes are only the ones offered; at a Shopify shop the price and the cart numbers are gone, another store’s price says when it was seen. */
export const aged = (p: Product, at: Date): Product =>
  p.store.startsWith("shopify:") ? { ...p, price: 0, mrp: undefined, sizesInStock: false, buy: undefined } : { ...p, sizesInStock: false, seen: at };
/** "₹1,299", "₹1,299 at 15:10", "₹1,299 on 2 Dec"; "" once it is no longer known. */
export function priceSeen({ price, seen }: Product, now: Date) {
  if (!price || !seen) return price ? rupees(price) : "";
  const two = (n: number) => String(n).padStart(2, "0");
  return `${rupees(price)} ${seen.toDateString() === now.toDateString() ? `at ${two(seen.getHours())}:${two(seen.getMinutes())}` : `on ${seen.getDate()} ${"Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec".split(" ")[seen.getMonth()]}`}`;
}

/** Something the owner wants: kept until deleted (its finds beside it, `Finds`). `stores`: the stores it is searched in
 *  (tier C and switched-off ones are skipped anyway). `count`: how many results the last search found. `shown`:
 *  "store:id" of the finds its results screen showed, the latest first and 300 at most; undefined: not known yet (a
 *  want of an earlier version), so its first re-check marks nothing new. `fresh`: found by a re-check and not shown since. */
export type Want = { id: string; words: string; minPrice?: number; maxPrice?: number; size?: string; forWhom?: "men" | "women"; stores: string[]; lastChecked?: Date; count: number; shown?: string[]; fresh?: string[] };

export const makeWant = (w: Omit<Want, "stores" | "count"> & { stores?: string[]; count?: number }): Want => ({ ...w, stores: w.stores ?? [...READ_STORES], count: w.count ?? 0 });
/** "store:id": which product it is, all a want keeps of it. A brand's find at Myntra is the same one as Myntra's own. */
export const keyOf = (p: Product) => `${servedBy(p.store)}:${p.id}`;
/** Each find once: what Myntra's own search and a brand's both have stands under the brand. */
export function once(finds: Product[]) {
  const brands = new Set(finds.filter((p) => p.store in AT_MYNTRA).map(keyOf));
  return finds.filter((p) => p.store !== "myntra" || !brands.has(keyOf(p)));
}
const ids300 = (ids: string[]) => [...new Set(ids)].slice(0, 300);
/** Searched on its results screen, where the owner saw `ids` ("store:id"): nothing is new any more. */
export const checked = (w: Want, found: number, at: Date, ids: string[] = []): Want => ({ ...w, lastChecked: at, count: found, shown: ids300([...ids, ...(w.shown ?? [])]), fresh: undefined });
/** Searched again by itself (`answered`: the stores that did answer): what was never shown is new. */
export function rechecked(w: Want, ids: string[], answered: string[], at: Date): Want {
  const { shown } = w, now = { ...w, lastChecked: at, count: ids.length };
  if (!shown) return { ...now, shown: ids300(ids), fresh: undefined };
  // a store that didn't answer this time keeps what it had
  const had = (w.fresh ?? []).filter((k) => !answered.some((s) => k.startsWith(`${s}:`)));
  return { ...now, fresh: ids300([...had, ...ids.filter((k) => !shown.includes(k))]) };
}

export function wantToJson(w: Want) {
  return {
    id: w.id,
    words: w.words,
    ...(w.minPrice != null && { minPrice: w.minPrice }),
    ...(w.maxPrice != null && { maxPrice: w.maxPrice }),
    ...(w.size != null && { size: w.size }),
    ...(w.forWhom != null && { forWhom: w.forWhom }),
    stores: [...READ_STORES, ...LINK_STORES].filter((s) => w.stores.includes(s)),
    ...(w.lastChecked && { lastChecked: isoLocal(w.lastChecked) }),
    count: w.count,
    ...(w.shown && { shown: w.shown }),
    ...(!!w.fresh?.length && { fresh: w.fresh }),
  };
}

// ponytail: a want from before the brands could be picked has them all if it had Myntra; take this out in 2027
const BRANDS_SINCE = new Date(2026, 11, 4);
function withBrands(stores: string[] | undefined, at: Date | undefined) {
  const added = [...Object.keys(AT_MYNTRA), ...LINK_STORES];
  return stores?.includes("myntra") && at && at < BRANDS_SINCE && !stores.some((s) => added.includes(s)) ? [...stores, ...added] : stores;
}

/** undefined when `j` isn't a want (never a crash). */
export function wantFromJson(j: unknown): Want | undefined {
  const m = map(j), id = str(m?.id), words = str(m?.words);
  if (!m || id == null || words == null) return undefined;
  const at = parseTime(str(m.lastChecked) ?? "");
  const who = str(m.forWhom), ids = (o: unknown) => [...new Set(list(o).slice(0, 300).filter((s): s is string => typeof s === "string"))];
  return makeWant({
    id,
    words,
    minPrice: int(m.minPrice),
    maxPrice: int(m.maxPrice),
    size: str(m.size),
    forWhom: who === "men" || who === "women" ? who : undefined,
    stores: withBrands(Array.isArray(m.stores) ? [...new Set(m.stores.filter((s): s is string => typeof s === "string"))] : undefined, at),
    lastChecked: at,
    count: int(m.count) ?? 0,
    shown: Array.isArray(m.shown) ? ids(m.shown) : undefined,
    fresh: ids(m.fresh),
  });
}

/** A Zara category Ambara can ask for: `id` is the one to request (its "view all" when it has one). */
export type ZaraCat = { id: number; section: string; name: string; parent: string };

/** What wants.json holds: the wants, the stores that said no (until when), Zara's weekly category list, and the
 *  Settings → Shopping switches: `on` = the tier B stores switched on (undefined: all five, the owner's choice of
 *  1 Dec 2026); `shopping` false = no store is asked anything; `sizes`: the last one picked of each kind of thing, in the
 *  app only (the site keeps its own in localStorage, shop-sheet.tsx). The site keeps the wants in IndexedDB, the switches in
 *  localStorage (shop-settings.tsx) and the rest on the PC (web/.data/shop-blocks.json). */
export type ShopData = { wants: Want[]; blockedUntil: Record<string, Date>; zara?: { at: Date; list: ZaraCat[] }; on?: string[]; shopping: boolean; sizes?: Record<string, string> };

export function encodeShop(d: ShopData) {
  return JSON.stringify({
    wants: d.wants.map(wantToJson),
    blockedUntil: Object.fromEntries(Object.entries(d.blockedUntil).map(([k, t]) => [k, isoLocal(t)])),
    ...(!d.shopping && { shopping: false }),
    ...(d.on && { on: [...TIER_B].filter((s) => d.on!.includes(s)) }),
    ...(Object.keys(d.sizes ?? {}).length > 0 && { sizes: d.sizes }),
    ...(d.zara && { zara: { at: isoLocal(d.zara.at), list: d.zara.list.map((c) => ({ id: c.id, section: c.section, name: c.name, parent: c.parent })) } }),
  });
}

/** Nothing saved yet (no text) reads as empty; text that can't be read throws, so nobody takes it for an empty list and
 *  writes that over it. A want or a time in it that isn't one is left out. */
export function decodeShop(text?: string | null): ShopData {
  const m = map(JSON.parse(text ?? "{}"));
  if (!m) throw new Error("Not what Ambara saves");
  const z = map(m.zara), at = parseTime(str(z?.at) ?? "");
  return {
    wants: list(m.wants).map(wantFromJson).filter((w): w is Want => !!w),
    blockedUntil: Object.fromEntries(Object.entries(map(m.blockedUntil) ?? {}).flatMap(([k, v]) => {
      const t = parseTime(String(v));
      return t ? [[k, t]] : [];
    })),
    zara: at && {
      at,
      list: list(z?.list).flatMap((c) => {
        const x = map(c), id = int(x?.id);
        return x && id != null ? [{ id, section: str(x.section) ?? "", name: str(x.name) ?? "", parent: str(x.parent) ?? "" }] : [];
      }),
    },
    on: Array.isArray(m.on) ? [...new Set(m.on.filter((s): s is string => typeof s === "string" && TIER_B.has(s)))] : undefined,
    shopping: m.shopping !== false,
    sizes: Object.fromEntries(Object.entries(map(m.sizes) ?? {}).filter((e): e is [string, string] => Object.hasOwn(SIZES, e[0]) && SIZES[e[0]]!.includes(e[1] as string))),
  };
}

/** What to go on with when the saved text can't be read: who said no isn't known, so every store is left alone today. */
export const unreadShop = (now: Date): ShopData => ({ wants: [], blockedUntil: Object.fromEntries(READ_STORES.map((s) => [s, nextMidnight(now)])), shopping: true });

/** The saved list `text` changed by `edit`, to be written back. Throws, so nothing is written, when it can't be read or
 *  would come out shorter than by the `deleted` ones the owner took out (2 Dec 2026: a list read as empty was written
 *  back empty, and a want was gone). */
export function editWants(text: string | undefined, edit: (wants: Want[]) => Want[], deleted = 0) {
  const all = decodeShop(text).wants, wants = edit(all), had = text == null ? 0 : list((JSON.parse(text) as J).wants).length;
  if (all.length < had || wants.length < had - deleted) throw new Error("A want would be lost"); // one that can't be read, too
  return encodeShop({ wants, blockedUntil: {}, shopping: true });
}

/** found: the store answered (maybe with nothing); refused: it said no, so it is left alone until midnight;
 *  failed: no answer or an unreadable one; blocked: it said no earlier today; later: Zara's category list came this
 *  time, its products come next time. Site only: off, the PC's web/shop-stores.json doesn't allow it. */
export type ShopOutcome = "found" | "refused" | "failed" | "blocked" | "later" | "off";
export type StoreAnswer = { store: string; outcome: ShopOutcome; products: Product[] };
const answer = (store: string, outcome: ShopOutcome, products: Product[] = []): StoreAnswer => ({ store, outcome, products });

/** One request to a store, as sent: the Ambara user agent and only the headers the store needs. */
export type ShopAsk = { url: string; headers: Record<string, string>; body?: string };
export const sentHeaders = (a: ShopAsk): Record<string, string> => ({ "User-Agent": SHOP_AGENT, ...a.headers });
export const askJson = (a: ShopAsk) => ({ method: a.body == null ? "GET" : "POST", url: a.url, headers: sentHeaders(a), ...(a.body != null && { body: JSON.parse(a.body) as unknown }) });

/** How an answer is fetched: the PC route sends it with node:https; tests answer from recordings. `follow` says where a
 *  moved page is followed to (movedTo, unless the asker says otherwise); "enough": stop there, its 3xx is the answer.
 *  `bytes`: the answer as it came, for a picture. */
export type Follow = (from: URL, location: string) => URL | "enough" | undefined;
export type Send = (ask: ShopAsk, signal: AbortSignal, follow?: Follow) => Promise<{ status: number; body: string; bytes?: Uint8Array }>;

/** Where a store's page that moved may be followed to: the same host, by https, and never a page robots.txt keeps bots
 *  from (the app's ShopAsk.send); undefined = not followed. */
export function movedTo(from: URL, location: string): URL | undefined {
  let to: URL;
  try {
    to = new URL(location, from);
  } catch {
    return undefined;
  }
  return to.protocol === "https:" && to.host === from.host && !keptOut(to) ? to : undefined;
}

/** Whether robots.txt keeps bots from `u` (read on 1 Dec 2026, the parts a product link can meet): checked before a
 *  link is asked for, and before following a moved page (the app's link.dart). */
// ponytail: written in, not fetched. Myntra's file lists some 700 paths, most of them old sale and spam pages.
export function keptOut(u: URL) {
  if (u.pathname.split("/").filter(Boolean).at(-1) === "search") return true;
  const path = u.pathname.toLowerCase();
  if (u.hostname.endsWith("myntra.com")) return MYNTRA_OUT.test(path);
  if (u.hostname.endsWith("flipkart.com")) {
    return /\/(all|pp|product-reviews|search|filters)(\/|$)|^\/(dynamic|reviews|sc|ps|amp|alliances)\//.test(path) ||
      ["colorSelected", "sizeSelected", "layout", "primarySection", "sort", "page"].some((k) => u.searchParams.has(k));
  }
  return false;
}
const MYNTRA_OUT = new RegExp("/(name|brand|premium|designer|stylist|mystylist|redirect|mailers|size-chart|filters[^/]*|public|dist|html|cheap|worst|special-" +
  "|selected-|zara|ajio|amazon|meesho|decathlon|dunhill|erke|exclusivelane|facit|fnf|footfun|g-divas|genesis|gliders|hidekraft|homme|inaya|ipanema" +
  "|nallis?|pernia('s|%27s?)?|rmkv|ufo|ufo-clothing|ufym|vacation-shop|virat-kohli|anushka-sharma|bobby-brown|cobblerz|dhwani|dorall-collection)(/|$)" +
  "|^/(user|shop|proxy|gateway)/|duplicat|counter-?feit|first-?cry|ssss|bagsss|captcha|\\.(com|in)(/|$)");

/** The local midnight after `t`: how long a store that said no is left alone. */
export const nextMidnight = (t: Date) => new Date(t.getFullYear(), t.getMonth(), t.getDate() + 1);

const KINDS = new RegExp("\\b(?:(socks?|stockings?)|((?:smart)?watch(?:es)?)" +
  "|(innerwear|underwear|briefs?|boxers?|trunks?|vests?|bras?|panty|panties|thermals?)" +
  "|(shoes?|sneakers?|trainers?|loafers?|sandals?|slippers?|boots?|slides?))\\b");

/** What `words` ask for, as SELLS says it. */
// ponytail: the first such word decides ("sweater vest" counts as innerwear); the stores that sell everything are asked anyway.
export function kindOf(words: string) {
  const m = KINDS.exec(words.toLowerCase());
  return !m ? "clothes" : m[1] ? "socks" : m[2] ? "watch" : m[3] ? "innerwear" : "shoes";
}

/** Whether `store` sells what `w` asks for, to the people it is for. */
export const sellsIt = (store: string, w: Pick<Want, "words" | "forWhom">) =>
  (SELLS[store]?.includes(kindOf(w.words)) ?? true) && !(w.forWhom === "women" && MENS_SHOPS.has(store));

/** The stores `w` is searched in: its own that sell such a thing, never a tier C one, and a tier B one only while
 *  switched `on` (undefined = all on, the owner's choice of 1 Dec 2026), nor one whose robots.txt keeps bots from the
 *  page for these words ("zara" at Myntra). */
export const storesFor = (w: Want, on?: readonly string[] | null) =>
  READ_STORES.filter((s) => {
    if (!w.stores.includes(s) || !sellsIt(s, w) || !isOn(s, on)) return false;
    const ask = askFor(s, w);
    return !ask || !keptOut(new URL(ask.url));
  });

/** "Also look on": every store that sells it and isn't searched for `w` (switched off or left out of the want), then
 *  the tier C ones. */
export function alsoLookOn(w: Want, on?: readonly string[] | null) {
  const read = storesFor(w, on);
  return [...READ_STORES, ...LINK_STORES].filter((s) => !read.includes(s) && sellsIt(s, w));
}

const WEEK = 7 * 24 * 3600 * 1000;

/** Runs wants against the stores. `save` keeps `data` (the route: web/.data/shop-blocks.json). */
export class ShopEngine {
  data: ShopData;
  send: Send;
  now: () => Date;
  save: (d: ShopData) => Promise<void>;
  timeoutMs: number;

  /** The last thing each store was asked: the next waits for it, so a no is seen before anything more is asked. */
  private asking: Map<string, Promise<unknown>>;

  constructor(data: ShopData, { send, now = () => new Date(), save = async () => {}, timeoutMs = SHOP_TIMEOUT_MS, asking = new Map() }: { send: Send; now?: () => Date; save?: (d: ShopData) => Promise<void>; timeoutMs?: number; asking?: Map<string, Promise<unknown>> }) {
    this.data = data;
    this.send = send;
    this.now = now;
    this.save = save;
    this.timeoutMs = timeoutMs;
    this.asking = asking;
  }

  /** Said no earlier today. */
  blocked(store: string) {
    const t = this.data.blockedUntil[servedBy(store)];
    return !!t && t.getTime() > this.now().getTime();
  }

  /** Every store `w` is searched in, side by side; `each` hears each answer as its store answers. `on` defaults to
   *  the saved switches; with Shopping off nothing is asked. */
  search(w: Want, on?: readonly string[] | null, each?: (a: StoreAnswer) => void) {
    const stores = this.data.shopping ? storesFor(w, on ?? this.data.on) : [];
    return Promise.all(stores.map((s) => this.searchStore(s, w).then((a) => { each?.(a); return a; })));
  }

  /** `ask`s `store` after whatever is still under way there; `ask` never throws. */
  turn<T>(store: string, ask: () => Promise<T>): Promise<T> {
    const before = this.asking.get(store), run = before ? before.then(ask) : ask();
    this.asking.set(store, run);
    return run;
  }

  /** One request to `store` at most, after any still under way there. Never throws. */
  searchStore(store: string, w: Want): Promise<StoreAnswer> {
    return this.turn(servedBy(store), () => this.ask(store, w));
  }

  /** `send`, given up on after `timeoutMs`. */
  async sent(ask: ShopAsk, follow?: Follow) {
    const stop = new AbortController(), timer = setTimeout(() => stop.abort(), this.timeoutMs);
    try {
      return await Promise.race([
        this.send(ask, stop.signal, follow),
        new Promise<never>((_, no) => stop.signal.addEventListener("abort", () => no(new Error("No answer in time")))),
      ]);
    } finally {
      clearTimeout(timer);
    }
  }

  /** Sends `ask` to `store`, unless it said no today, and keeps a no. The body only when there is one to read.
   *  `page`: a product's own page, so 404 and 410 say it is gone, whatever words are on that page. */
  async fetch(store: string, ask: ShopAsk, page = false): Promise<{ outcome: ShopOutcome; body?: string }> {
    if (this.blocked(store)) return { outcome: "blocked" };
    if (keptOut(new URL(ask.url))) return { outcome: "failed" }; // never asked: robots.txt
    let status: number, body: string;
    try {
      ({ status, body } = await this.sent(ask));
    } catch {
      return { outcome: "failed" };
    }
    if (page && (status === 404 || status === 410)) return { outcome: "failed" };
    if (isRefusal(store, status, body)) return { outcome: await this.refused(store) };
    return status === 200 ? { outcome: "found", body } : { outcome: "failed" };
  }

  /** `store` said no: on disk before anything else, so a restart keeps away too. */
  async refused(store: string): Promise<ShopOutcome> {
    this.data.blockedUntil[store] = nextMidnight(this.now());
    try {
      await this.save(this.data);
    } catch { /* still refused */ }
    return "refused";
  }

  private async ask(store: string, w: Want): Promise<StoreAnswer> {
    if (!READ_STORES.includes(store)) return answer(store, "failed"); // a link-only store is never read
    if (this.blocked(store)) return answer(store, "blocked");
    const z = this.data.zara, listing = store === "zara" && (!z || this.now().getTime() - z.at.getTime() >= WEEK);
    const ask = listing ? ZARA_CATEGORIES_ASK : askFor(store, w, z?.list ?? []);
    if (!ask) return answer(store, "found"); // no Zara category fits the words: nothing to ask
    const { outcome, body } = await this.fetch(servedBy(store), ask);
    if (body == null) return answer(store, outcome);
    try {
      if (!listing) return answer(store, "found", readResults(store, body, w));
      this.data.zara = { at: this.now(), list: readZaraCategories(body) };
      await this.save(this.data);
      return answer(store, "later");
    } catch {
      return answer(store, "failed");
    }
  }

  /** Keeps `w` (replacing the want with its id), newest first. */
  keep(w: Want) {
    this.data.wants = [w, ...this.data.wants.filter((x) => x.id !== w.id)];
    return this.save(this.data);
  }

  drop(id: string) {
    this.data.wants = this.data.wants.filter((x) => x.id !== id);
    return this.save(this.data);
  }
}

// ---- the site: one store at a time through the PC's own route ----------------------------------------------

/** `store`'s answer for `w`, asked through /api/shop (a browser can't call a store itself). Never throws. */
export async function askSite(store: string, w: Want, signal?: AbortSignal): Promise<StoreAnswer> {
  const q = new URLSearchParams({ store, words: w.words });
  if (w.minPrice != null) q.set("min", String(w.minPrice));
  if (w.maxPrice != null) q.set("max", String(w.maxPrice));
  if (w.size) q.set("size", w.size);
  if (w.forWhom) q.set("for", w.forWhom);
  try {
    const j = map(await (await fetch(`/api/shop?${q}`, { signal, cache: "no-store" })).json());
    const outcome = j?.outcome as ShopOutcome | undefined;
    if (j?.store !== store || !outcome || !["found", "refused", "failed", "blocked", "later", "off"].includes(outcome)) return answer(store, "failed");
    // from this PC's own route, but still only https links in
    const products = list(j.products).filter((p): p is Product => {
      const m = map(p);
      return !!m && typeof m.name === "string" && typeof m.price === "number" && typeof m.url === "string" && m.url.startsWith("https://") && (m.image == null || (typeof m.image === "string" && m.image.startsWith("https://")));
    });
    return answer(store, outcome, products);
  } catch {
    return answer(store, "failed");
  }
}

/** Every store `w` is searched in, side by side through the route; `each` hears each as it answers. */
export const searchSite = (w: Want, on: readonly string[] | null | undefined, each: (a: StoreAnswer) => void, signal?: AbortSignal) =>
  Promise.all(storesFor(w, on).map((s) => askSite(s, w, signal).then((a) => { each(a); return a; })));

/** Searches again each of `wants` last checked 6 hours ago or more, one want after another (so one request per store at
 *  a time), and gives `put` each that was answered, with the want as it was. A want no store answered waits an hour
 *  (`tried`: when each was). Only ids are kept, never prices or pictures. The app's ShopEngine.recheck. */
export async function recheck(wants: Want[], { search, put, tried, now = () => new Date() }: { search: (w: Want) => Promise<StoreAnswer[]>; put: (w: Want, was: Want) => Promise<unknown>; tried: Map<string, Date>; now?: () => Date }) {
  for (const w of wants) {
    const within = (t: Date | undefined, hours: number) => !!t && now().getTime() - t.getTime() < hours * 3600_000;
    if (within(w.lastChecked, 6) || within(tried.get(w.id), 1)) continue;
    tried.set(w.id, now());
    // not the brands at Myntra, a request each: those only when the owner searches; the count is then that search's at least
    const some = { ...w, stores: w.stores.filter((s) => !(s in AT_MYNTRA)) };
    const found = (await search(some)).filter((a) => a.outcome === "found");
    if (!found.length) continue;
    const next = rechecked(w, found.flatMap((a) => a.products.filter((p) => inSize(p, w)).map(keyOf)), found.map((a) => a.store), now());
    await put(some.stores.length < w.stores.length ? { ...next, count: Math.max(next.count, w.count) } : next, w);
  }
}

// ---- requests ------------------------------------------------------------------------------------------------

/** A store that said no: 403, 429 or 430, or a page where its JSON should be (a page store: its page without the
 *  results) that came as its answer (2xx) or reads as a challenge. Any other error page is a failure, not a no. */
export function isRefusal(store: string, status: number, body: string) {
  if (status === 403 || status === 429 || status === 430) return true;
  const page = PAGES.get(store);
  const wrong = page == null ? body.trimStart().startsWith("<") : !marker(page).test(body);
  return wrong && ((status >= 200 && status < 300) || CHALLENGE.test(body));
}

const CHALLENGE = /just a moment|captcha|are you a human|access denied|verify you are human|unusual traffic/i;

/** The stores whose search is a web page carrying its results as JSON in a script. */
const PAGES = new Map([["myntra", "window.__myx"], ["flipkart", "window.__INITIAL_STATE__"]]);
const escape = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
const marker = (name: string) => new RegExp(`${escape(name)}\\s*=\\s*`);

export const rupees = (n: number) => `₹${n.toLocaleString("en-IN")}`;
/** "₹500–₹1,500", "from ₹500", "up to ₹1,500", "" without a price. */
export const priceLine = ({ minPrice: min, maxPrice: max }: Pick<Want, "minPrice" | "maxPrice">) =>
  min != null && max != null ? `${rupees(min)}–${rupees(max)}` : min != null ? `from ${rupees(min)}` : max != null ? `up to ${rupees(max)}` : "";

/** What a store is asked for: the want's words, with "men" or "women" in front when it is for one of them. */
export function askWords(w: Want) {
  const words = w.words.trim().replace(/\s+/g, " "), who = w.forWhom;
  return who == null || stems(words).has(who) ? words : `${who} ${words}`;
}

const slug = (q: string) => q.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "");

// The search fields of a Shopify product (TRD §3). The words go in as a variable; the filters are written out.
const SHOPIFY_QUERY = "query S($q: String!) @inContext(country: IN) { search(query: $q, first: 20, types: PRODUCT, " +
  "productFilters: [FILTERS], sortKey: RELEVANCE) { edges { node { ... on Product { id title handle vendor productType " +
  "onlineStoreUrl publishedAt priceRange { minVariantPrice { amount currencyCode } } compareAtPriceRange { maxVariantPrice { amount } } " +
  "featuredImage { url } images(first: 6) { nodes { url } } options { name optionValues { name } } variants(first: 40) { nodes { id title availableForSale image { url } " +
  "price { amount } } } } } } } }";

const JSON_ACCEPT = { Accept: "application/json" }, PAGE_ACCEPT = { Accept: "text/html" };

/** Zara's category list, asked for at most once a week. */
export const ZARA_CATEGORIES_ASK: ShopAsk = { url: "https://www.zara.com/in/en/categories?ajax=true", headers: JSON_ACCEPT };

/** Myntra's price filter, "" without a price ("from 500" alone: up to a lakh). */
const myntraPrice = ({ minPrice: min = 0, maxPrice: max }: Want) =>
  !min && max == null ? "" : `&rf=Price%3A${min}.0_${max ?? 100000}.0_${min}.0%20TO%20${max ?? 100000}.0`;

/** The one request for `w` at `store` (undefined: nothing to ask, as when no Zara category fits). `zara` is Zara's
 *  category list. Never a robots-disallowed path: no Flipkart /search?, no Zara search, no Uniqlo priceRanges. */
export function askFor(store: string, w: Want, zara: ZaraCat[] = []): ShopAsk | undefined {
  const q = askWords(w), e = encodeURIComponent(q), { minPrice: min, maxPrice: max } = w;
  if (store.startsWith("shopify:") && READ_STORES.includes(store)) {
    // Rare Rabbit is the men's label of the house, Rareism the women's; the other shops go by the words.
    const house = store === RARE_RABBIT;
    const vendor = !house ? undefined : w.forWhom === "men" ? "RARE RABBIT" : w.forWhom === "women" ? "RAREISM" : undefined;
    const price = [...(min != null ? [`min: ${min}`] : []), ...(max != null ? [`max: ${max}`] : [])].join(", ");
    const filters = [...(price ? [`{price: {${price}}}`] : []), ...(vendor != null ? [`{productVendor: "${vendor}"}`] : [])].join(", ");
    return {
      url: `https://${store.slice(8)}/api/2026-10/graphql.json`,
      headers: { ...JSON_ACCEPT, "Content-Type": "application/json" },
      body: JSON.stringify({ query: SHOPIFY_QUERY.replace("FILTERS", filters), variables: { q: house ? w.words.trim() : q } }),
    };
  }
  const brands = AT_MYNTRA[store];
  if (brands) return { url: `https://www.myntra.com/${slug(q)}?rawQuery=${e}&f=${encodeURIComponent(`Brand:${brands.join(",")}`)}${myntraPrice(w)}`, headers: PAGE_ACCEPT };
  switch (store) {
    case "myntra":
      return { url: `https://www.myntra.com/${slug(q)}?rawQuery=${e}${myntraPrice(w)}`, headers: PAGE_ACCEPT };
    case "hm":
      return {
        url: `https://api.hm.com/search-services/v1/en_in/search/resultpage?touchPoint=DESKTOP&query=${e}&page=1&sort=${min == null ? "PRICE_ASCENDING" : "RELEVANCE"}&pageId=%2Fsearch&page-size=36`, // the cheapest 36 may all be under min
        headers: JSON_ACCEPT,
      };
    case "uniqlo":
      // the web app's own public client id; never priceRanges (robots.txt)
      return { url: `https://www.uniqlo.com/in/api/commerce/v5/en/products?q=${e}&offset=0&limit=36&sort=2`, headers: { ...JSON_ACCEPT, "x-fr-clientid": "uq.in.web-spa" } };
    case "zara": {
      const id = zaraCategoryFor(w, zara);
      return id == null ? undefined : { url: `https://www.zara.com/in/en/category/${id}/products?ajax=true`, headers: JSON_ACCEPT };
    }
    case "flipkart":
      return { url: `https://www.flipkart.com/q/${slug(q)}`, headers: PAGE_ACCEPT }; // the first 40 only: no paging
  }
  return undefined;
}

/** The store's own search page for `w`, opened in the browser and never read by Ambara (tier C, switched-off
 *  stores, and "Open {store}" when one didn't answer). The price goes in where the store's link takes it. */
export function storeLink(store: string, w: Want) {
  const q = askWords(w), e = encodeURIComponent(q), { minPrice: min, maxPrice: max } = w;
  const section = w.forWhom === "men" ? "&section=MAN" : w.forWhom === "women" ? "&section=WOMAN" : "";
  if (store.startsWith("shopify:")) return `https://${store.slice(8)}/search?q=${e}&type=product`;
  switch (store) {
    case "myntra": return `https://www.myntra.com/${slug(q)}?rawQuery=${e}${myntraPrice(w)}`;
    case "hm": return `https://www2.hm.com/en_in/search-results.html?q=${e}`;
    case "uniqlo": return `https://www.uniqlo.com/in/en/search?q=${e}`;
    case "zara": return `https://www.zara.com/in/en/search?searchTerm=${e}${section}`;
    case "flipkart": return `https://www.flipkart.com/search?q=${e}${min == null && max == null ? "" : `&p%5B%5D=facets.price_range.from%3D${min ?? "Min"}&p%5B%5D=facets.price_range.to%3D${max ?? "Max"}`}`;
    case "amazon": return `https://www.amazon.in/s?k=${e}&i=fashion${min == null ? "" : `&low-price=${min}`}${max == null ? "" : `&high-price=${max}`}`;
    case "ajio": return `https://www.ajio.com/search/?text=${e}`;
    case "nykaa": return `https://www.nykaafashion.com/catalogsearch/result/?q=${e}`;
    case "tatacliq": return `https://www.tatacliq.com/search/?searchCategory=all&text=${e}`;
    case "bewakoof": return `https://www.bewakoof.com/search?q=${e}`;
    case "souledstore": return `https://www.thesouledstore.com/search?q=${e}`;
    case "mango": return `https://shop.mango.com/in/en/search/${w.forWhom ?? "men"}/q/${encodeURIComponent(w.words.trim())}`; // a section it must have
    case "snitch": return `https://www.snitch.com/search/${e}`;
    case "nike": return `https://www.nike.in/catalogsearch/result/?q=${e}`;
    case "adidas": return `https://www.adidas.co.in/search?q=${e}`;
    case "underarmour": return `https://www.underarmour.in/search?q=${e}`;
    case "bershka": return `https://www.bershka.com/in/en/q/${e}`;
    case "marksandspencer": return `https://www.marksandspencer.in/search?q=${e}`;
    case "titan": return `https://www.titan.co.in/search?q=${e}`;
    case "fastrack": return `https://www.fastrack.in/search?q=${e}`;
    case "fossil": return `https://www.fossil.in/search?q=${e}`;
    case "casio": return `https://www.casio.com/in/watches/`; // it has no search address
  }
  return `https://www.google.com/search?q=${e}`;
}

// ---- reading the answers -----------------------------------------------------------------------------------

/** `store`'s answer `body` as products for `w`: nothing outside its prices, of another colour or kind (`asksFor`), or for
 *  the other people, no repeats. */
export function readResults(store: string, body: string, w: Want): Product[] {
  const seen = new Set<string>(), { minPrice: min = 1, maxPrice: max } = w, asked = asksFor(w);
  return read(store, body, w).filter((p) => p.price >= Math.max(1, min) && (max == null || p.price <= max) && forWhom(p.gender, w.forWhom) && asked(p) && !seen.has(p.id) && !!seen.add(p.id));
}

/** The shades a colour's plain name also asks for. */
const SHADES: Record<string, string[]> = {
  Blue: ["Light blue", "Navy"],
  Green: ["Dark green", "Olive", "Sage"],
  Grey: ["Light grey", "Charcoal"],
  Red: ["Maroon"],
  Brown: ["Tan"],
  Purple: ["Lilac", "Plum"],
  Yellow: ["Mustard"],
};

/** The colours `w`'s words name, with their shades; none: any. "Denim" and "steel" are what it is made of. */
function askedColours(w: Want) {
  const named = coloursIn(w.words.toLowerCase().replace(/\b(denim|steel)\b/g, ""));
  return new Set(named.flatMap((c) => [c, ...(SHADES[c] ?? [])]));
}

/** Whether a find is what `w`'s words ask for. Their colour, where they name one: the find must say it or a shade of it, in
 *  its colour if the store gives one, else in its name or address. Never a thing for another place in the closet (jeans
 *  for a shirt). The Shopify shops answer with whatever holds any one of the words: "pink shirt" brought white shirts,
 *  "linen shirt" jeans (2 Dec 2026). */
function asksFor(w: Want) {
  const slot = slotOf(typeIn(w.words)), colours = askedColours(w);
  return (p: Product) => {
    const places = [p.type, p.name].map((t) => slotOf(typeIn(t))).filter((s) => s != null), its = coloursIn(p.colour);
    return (slot == null || !places.length || places.includes(slot)) &&
      (!colours.size || (its.length ? its : coloursIn(`${p.name} ${p.id}`)).some((c) => colours.has(c)));
  };
}

function read(store: string, body: string, w: Want): Product[] {
  if (store.startsWith("shopify:")) return readShopify(store, store.slice(8), body, w);
  const brands = AT_MYNTRA[store];
  if (brands) return readMyntra(body).filter((p) => brands.includes(p.brand ?? "")).map((p) => ({ ...p, store }));
  switch (store) {
    case "myntra": return readMyntra(body);
    case "hm": return readHm(body);
    case "uniqlo": return readUniqlo(body, w);
    case "zara": return readZara(body, w);
    case "flipkart": return readFlipkart(body);
  }
  return [];
}

/** Shopify's Storefront search: rupees as text, sizes from the variants that can be bought. Of a thing in several colours
 *  the one `w` asks for, else the first in stock: the picture, the sizes and the cart are that one's. */
export const readShopify = (store: string, domain: string, body: string, w: Want) => {
  const asked = askedColours(w);
  return each(list(map(map(map(JSON.parse(body))?.data)?.search)?.edges), (e): Product | undefined => {
    const n = map(e.node), money = map(map(n?.priceRange)?.minVariantPrice);
    const title = str(n?.title), vendor = str(n?.vendor), handle = str(n?.handle), price = int(money?.amount);
    if (!n || title == null || handle == null || price == null || money?.currencyCode !== "INR") return undefined;
    // The Bear House keeps a code ("PLOSH") as the title and the real name as the vendor
    const name = !title.includes(" ") && vendor != null && vendor.split(" ").length > 2 ? vendor : title;
    const options = list(n.options).map(map).filter((o): o is J => !!o);
    const named = (o: J) => str(o.name)?.toLowerCase();
    const sizeAt = options.findIndex((o) => named(o) === "size"), colourAt = options.findIndex((o) => named(o) === "color" || named(o) === "colour");
    const first = str(map(list(options[colourAt]?.optionValues)[0])?.name);
    const stock = list(map(n.variants)?.nodes).map(map).filter((v) => v?.availableForSale === true).map((v) => {
      const parts = (str(v?.title) ?? "").split(" / ");
      // "gid://shopify/ProductVariant/43100000000001"
      return { id: /\/(\d+)$/.exec(str(v?.id) ?? "")?.[1], image: https(map(v?.image)?.url), size: sizeAt < 0 ? "" : parts[sizeAt], colour: parts[colourAt] };
    });
    // ponytail: the first 40 variants decide; asking the shop for what is in stock would change every request
    if (!stock.length) return undefined; // sold out: nothing to buy
    const shown = stock.find((v) => coloursIn(v.colour).some((c) => asked.has(c))) ?? stock[0], colour = shown?.colour ?? first;
    const sizes: string[] = [], buy: Record<string, string> = {};
    for (const { id, size, colour: c } of stock) {
      if (c !== shown?.colour) continue;
      if (size && !sizes.includes(size)) sizes.push(size);
      if (id && size != null) buy[size] ??= id;
    }
    // a set for two or a pack, with choices under other names: they are made on the shop's page
    if (sizeAt < 0 && stock.filter((v) => v.colour === shown?.colour).length > 1) delete buy[""];
    const image = shown?.image ?? https(map(n.featuredImage)?.url);
    const images = list(options[colourAt]?.optionValues).length > 1 ? [] : list(map(n.images)?.nodes).map((i) => https(map(i)?.url)).filter((u): u is string => u != null && u !== image);
    return {
      store,
      id: handle,
      name,
      url: (https(n.onlineStoreUrl) ?? `https://${domain}/products/${handle}`) + (shown?.id && colour !== first ? `?variant=${shown.id}` : ""),
      brand: store === RARE_RABBIT ? vendor : STORE_NAMES[store] ?? vendor, // the others' vendors are codes and companies
      image,
      ...(images.length > 0 && { images }),
      price,
      mrp: above(int(map(map(n.compareAtPriceRange)?.maxVariantPrice)?.amount), price),
      sizes,
      sizesInStock: true,
      colour,
      type: str(n.productType),
      gender: genderIn(name) ?? genderIn(str(n.productType)),
      listed: str(n.publishedAt),
      ...(Object.keys(buy).length > 0 && { buy }),
    };
  });
};

/** Myntra's search page: its results are the JSON in `window.__myx = {...}`. */
export const readMyntra = (body: string) =>
  each(list(map(map(map(cutJson(body, "window.__myx"))?.searchData)?.results)?.products), (p): Product | undefined => {
    const id = int(p.productId), name = str(p.productName), price = int(p.price), path = str(p.landingPageUrl);
    if (id == null || name == null || price == null || path == null) return undefined;
    return {
      store: "myntra",
      id: String(id),
      name,
      url: `https://www.myntra.com/${path.replace(/^\/+/, "")}`,
      brand: str(p.brand),
      image: https(p.searchImage),
      price,
      mrp: above(int(p.mrp), price),
      // ponytail: the listing's sizes are the ones Myntra shows as available; a product's page has the stock per size
      sizes: (str(p.sizes) ?? "").split(",").map((s) => s.trim()).filter(Boolean),
      sizesInStock: true,
      colour: str(p.primaryColour),
      type: str(map(p.articleType)?.typeName) ?? str(p.category),
      gender: str(p.gender),
      rating: typeof p.rating === "number" && p.rating > 0 ? round(p.rating * 10) / 10 : undefined,
    };
  });

/** H&M's search API, cheapest first: the lower of the sale and the regular price; a size's stock 0 = sold out. */
export const readHm = (body: string) =>
  each(list(map(map(JSON.parse(body))?.searchHits)?.productList), (p): Product | undefined => {
    const prices = new Map<string | undefined, number | undefined>();
    for (const x of list(p.prices)) {
      const m = map(x);
      if (m) prices.set(str(m.priceType), int(m.price));
    }
    const white = prices.get("whitePrice"), red = prices.get("redPrice");
    const price = red != null && (white == null || red < white) ? red : white;
    const id = str(p.id), name = str(p.productName), path = str(p.url), cat = str(p.mainCatCode) ?? "";
    if (id == null || name == null || price == null || path == null || !path.startsWith("/")) return undefined;
    return {
      store: "hm",
      id,
      name,
      url: `https://www2.hm.com${path}`,
      brand: str(p.brandName),
      image: https(p.productImage) ?? https(p.modelImage),
      price,
      mrp: above(white, price),
      sizes: list(p.sizes).flatMap((s) => {
        const m = map(s), label = str(m?.label);
        return m && int(m.stock) !== 0 && label != null ? [label] : [];
      }),
      sizesInStock: true,
      colour: str(p.colorName),
      gender: cat.startsWith("ladies") ? "Women" : cat.startsWith("men") ? "Men" : cat.startsWith("kids") ? "Kids" : undefined,
    };
  });

/** Uniqlo's commerce API, cheapest first. Its search also matches by meaning ("Storage Bag" for "shirt"), so only
 *  names holding one of the words are kept. Sizes are those offered: stock needs a request per product. */
export function readUniqlo(body: string, w: Want) {
  const root = map(JSON.parse(body)), words = stems(w.words);
  if (root?.status === "nok") throw new Error("Uniqlo said nok");
  return each(list(map(root?.result)?.items), (p): Product | undefined => {
    const prices = map(p.prices), base = int(map(prices?.base)?.value), price = int(map(prices?.promo)?.value) ?? base;
    const id = str(p.productId), name = str(p.name), group = str(p.priceGroup) ?? "00";
    if (id == null || name == null || price == null || ![...stems(name)].some((x) => words.has(x))) return undefined;
    const main = map(map(p.images)?.main) ?? {}, rep = str(p.representativeColorDisplayCode);
    const code = rep != null && Object.hasOwn(main, rep) ? rep : Object.keys(main)[0];
    const colours = list(p.colors).map(map).filter((c): c is J => !!c);
    return {
      store: "uniqlo",
      id: `${id}/${group}`,
      name,
      url: `https://www.uniqlo.com/in/en/products/${id}/${group}`,
      image: https(map(code == null ? undefined : main[code])?.image),
      price,
      mrp: above(base, price),
      sizes: list(p.sizes).flatMap((s) => str(map(s)?.name) ?? []),
      sizesInStock: false,
      colour: str(colours.find((c) => str(c.displayCode) === code)?.name) ?? str(map(map(p.representative)?.color)?.name),
      gender: str(p.genderName),
    };
  });
}

/** One Zara category's products (paise). No text search is allowed, so only the products that hold the most of the
 *  want's words are kept ("white linen shirt": the white linen shirts of the linen shirts). */
export function readZara(body: string, w: Want) {
  const words = stems(w.words);
  const found = each(
    list(map(JSON.parse(body))?.productGroups).flatMap((g) => list(map(g)?.elements).flatMap((e) => list(map(e)?.commercialComponents))),
    (c): [Product, number] | undefined => {
      const seo = map(c.seo), colour = map(list(map(c.detail)?.colors)[0]);
      const id = int(c.id), name = str(c.name), paise = int(c.price), slug = str(seo?.keyword), ref = str(seo?.seoProductId);
      if (id == null || name == null || paise == null || slug == null || ref == null || (c.type != null && c.type !== "Product")) return undefined;
      const media = list(colour?.xmedia).map(map).filter((m): m is J => !!m);
      const shot = media.find((m) => m.kind === "plain") ?? media[0];
      const old = int(c.oldPrice), price = round(paise / 100);
      const p: Product = {
        store: "zara",
        id: String(id),
        name,
        url: `https://www.zara.com/in/en/${slug}-p${ref}.html?v1=${int(seo?.discernProductId) ?? id}`,
        image: https(map(shot?.extraInfo)?.deliveryUrl) ?? https(str(shot?.url)?.replaceAll("{width}", "750")),
        price,
        mrp: above(old == null ? undefined : round(old / 100), price),
        sizes: [],
        sizesInStock: false,
        colour: str(colour?.name),
        type: str(c.familyName),
        gender: genderIn(str(c.sectionName)),
      };
      const has = stems([name, c.familyName, c.subfamilyName, colour?.name].filter((x): x is string => typeof x === "string").join(" "));
      return [p, [...words].filter((x) => has.has(x)).length];
    },
  );
  const top = found.reduce((a, f) => (f[1] > a ? f[1] : a), 0);
  return found.filter(([, n]) => top > 0 && n === top).map(([p]) => p);
}

/** Zara's category tree as the categories Ambara can ask for (product lists only). */
export function readZaraCategories(body: string) {
  const out: ZaraCat[] = [];
  const walk = (c: unknown, parent: string, section: string) => {
    const m = map(c);
    if (!m) return;
    const name = str(m.name) ?? "", sec = str(m.sectionName) ?? section, id = int(m.redirectCategoryId) ?? int(m.id);
    if (id != null && name && m.layout === "products-category-view" && m.irrelevant !== true) out.push({ id, section: sec, name, parent });
    for (const s of list(m.subcategories)) walk(s, name, sec);
  };
  for (const c of list(map(JSON.parse(body))?.categories)) walk(c, "", "");
  if (!out.length) throw new Error("No Zara categories");
  return out;
}

/** The single Zara category that best fits `w`: a want's word in its own name counts 2, one more in its parent's
 *  name 1, and each word of its name the want doesn't have costs 1 ("linen shirt" → MAN > SHIRTS > LINEN, not
 *  DRESS SHIRTS). Only the man's or woman's section when the want is for one of them; the first of a tie. */
export function zaraCategoryFor(w: Want, cats: ZaraCat[]) {
  const words = [...stems(w.words)];
  const sections = w.forWhom === "men" ? ["MAN"] : w.forWhom === "women" ? ["WOMAN"] : ["MAN", "WOMAN"];
  let best: number | undefined, top = 0;
  for (const c of cats) {
    if (!sections.includes(c.section)) continue;
    const own = stems(c.name), up = new Set([...stems(c.parent)].filter((x) => !own.has(x)));
    const s = 2 * words.filter((x) => own.has(x)).length + words.filter((x) => up.has(x)).length - [...own].filter((x) => !words.includes(x)).length;
    if (s > top) [top, best] = [s, c.id];
  }
  return best;
}

/** Flipkart's /q/ page: the first 40 objects with titles and pricing in `window.__INITIAL_STATE__`. */
export function readFlipkart(body: string) {
  const found: J[] = [];
  const walk = (o: unknown): void => {
    if (found.length >= 40) return;
    const m = map(o);
    if (m && Object.hasOwn(m, "titles") && Object.hasOwn(m, "pricing")) found.push(m);
    else if (m) Object.values(m).forEach(walk);
    else if (Array.isArray(o)) o.forEach(walk);
  };
  walk(cutJson(body, "window.__INITIAL_STATE__"));
  return each(found, (p): Product | undefined => {
    const titles = map(p.titles), prices = new Map<string | undefined, number | undefined>();
    for (const x of list(map(p.pricing)?.prices)) {
      const m = map(x);
      if (m) prices.set(str(m.priceType), int(m.value));
    }
    const id = str(p.id), name = str(titles?.title), path = str(p.baseUrl), price = prices.get("SPECIAL_PRICE") ?? prices.get("FSP");
    if (id == null || name == null || price == null || path == null || !path.startsWith("/")) return undefined;
    const picture = str(map(list(map(p.media)?.images)[0])?.url);
    return {
      store: "flipkart",
      id,
      name,
      url: `https://www.flipkart.com${path}`,
      brand: str(titles?.superTitle),
      image: https(picture?.replaceAll("{@width}", "416").replaceAll("{@height}", "416").replaceAll("{@quality}", "70")),
      price,
      mrp: above(prices.get("FSP"), price),
      sizes: [],
      sizesInStock: false,
      gender: genderIn(name) ?? genderIn(str(map(p.analyticsData)?.vertical)),
    };
  });
}

// ---- sizes, the cart and the order of the finds -------------------------------------------------------------

const LETTERS = ["XXS", "XS", "S", "M", "L", "XL", "XXL", "3XL", "4XL", "5XL", "6XL"];
/** Every size the form offers, by what is looked for (sizeGroup); a watch has none. */
export const SIZES: Record<string, string[]> = {
  tops: [...LETTERS, "36", "38", "39", "40", "42", "44", "46", "48"],
  bottoms: ["26", "28", "29", "30", "31", "32", "33", "34", "36", "38", "40", "42", "44", "46", ...LETTERS],
  shoes: ["UK 3", "UK 4", "UK 5", "UK 6", "UK 6.5", "UK 7", "UK 7.5", "UK 8", "UK 8.5", "UK 9", "UK 9.5", "UK 10", "UK 10.5", "UK 11", "UK 12", "UK 13"],
  socks: ["Free size", "S", "M", "L", "XL"],
  innerwear: [...LETTERS, "75", "80", "85", "90", "95", "100", "105", "110"],
  watch: [],
};

/** Which of SIZES `words` need; the last size of each is remembered. */
export function sizeGroup(words: string) {
  const kind = kindOf(words);
  return kind !== "clothes" ? kind : slotOf(typeIn(words)) === "bottom-wear" ? "bottoms" : "tops";
}

/** A size as shops write it, in its parts and made alike: "M-40" → m 40, "UK 8" → 8, "XXXL" → 3xl. */
const sizeParts = (s: string) =>
  s.trim().toLowerCase().replace(/^((uk|ind|india)[\s/.-]*)+(?=\d)/, "").split(/[-/\s()]+/).map((p) => p.replace(/^(x{2,6})([sl])$/, (_, x: string, e: string) => `${x.length}x${e}`));

/** Whether a find's size is the want's: the same size ("M-40" is an M and a 40), or one that fits all. */
export function fitsSize(has: string, size: string) {
  if (/^(free|one)[\s-]?(size)?$|^os$/i.test(has.trim())) return true;
  const h = sizeParts(has), w = sizeParts(size)[0]!;
  return h[0] === w || (/^(\d?x)?[sml]$/.test(h[0]!) && h.includes(w));
}

/** Men's tops by letter and by chest, as Rare Rabbit writes both ("M-40"); Myntra's shirts have the number alone. */
const CHEST = [["xs", "36"], ["s", "38"], ["m", "40"], ["l", "42"], ["xl", "44"], ["2xl", "46"], ["3xl", "48"]];
/** The sizes of a find that are the want's; every one when it has none. */
export function mySizes(p: Product, w: Pick<Want, "words" | "size" | "forWhom">) {
  const { size } = w;
  if (!size) return p.sizes;
  const men = w.forWhom !== "women" && genderIn(p.gender) !== "Women" && sizeGroup(w.words) === "tops";
  const pair = men ? CHEST.find((c) => c.includes(sizeParts(size)[0]!)) : undefined;
  return p.sizes.filter((s) => { const [has, more] = sizeParts(s); return fitsSize(s, size) || (more === undefined && !!pair?.includes(has!)); });
}

/** A find whose store doesn't say its sizes (Zara's and Flipkart's searches); a Shopify find without any has none to pick (a cap). */
export const noSizes = (p: Product) => !p.sizes.length && !p.store.startsWith("shopify:");
/** A want with a size has only the finds that say they come in it. */
export const inSize = (p: Product, w: Pick<Want, "words" | "size" | "forWhom">) => !w.size || mySizes(p, w).length > 0 || (!p.sizes.length && !noSizes(p));

/** The shop's own cart with `size` of `p` in it ("" for a thing without sizes), or with `now` its checkout: opened in
 *  the owner's browser on their tap, where the owner pays or picks Cash on Delivery. Ambara sends and places nothing.
 *  Only for the Shopify shops; undefined where there is no such link. */
export function cartLink(p: Product, size: string, now = false) {
  const id = p.buy?.[size];
  if (id == null || !/^\d+$/.test(id) || !p.store.startsWith("shopify:") || !READ_STORES.includes(p.store)) return undefined;
  const shop = `https://${p.store.slice(8)}/cart`;
  return now ? `${shop}/${id}:1` : `${shop}/add?id=${id}&quantity=1&return_to=/cart`;
}

/** The Shopify shops whose own pages say they take Cash on Delivery, with what it costs or needs, as read on 2 Dec 2026
 *  (docs/shopping/STORES.md). Vahro, Timex and Jockey don't plainly say. */
export const COD: Record<string, string> = {
  [RARE_RABBIT]: "₹100 more under ₹3,000",
  "shopify:www.bonkerscorner.com": "₹90 shipping",
  "shopify:thebearhouse.com": "₹99 shipping",
  "shopify:nobero.com": "about ₹100 more",
  "shopify:www.powerlook.in": "₹100–120 more",
  "shopify:levi.in": "up to ₹2,000, signed in",
  "shopify:spykar.com": "₹99 delivery",
  "shopify:www.gonoise.com": "up to ₹9,999",
  "shopify:heelium.in": "over ₹499",
  "shopify:socksxpress.com": "₹50 more",
  "shopify:www.mintandoak.in": "",
  "shopify:soxytoes.com": "",
  "shopify:xyxxcrew.com": "a charge shown at checkout",
  "shopify:bummer.in": "",
  "shopify:freecultr.com": "₹149 more, where offered",
};

/** The orders of a results page, as its menu names them. */
export const SORTS = {
  match: "Best match",
  low: "Price: low to high",
  high: "Price: high to low",
  off: "Biggest discount",
  rated: "Top rated",
  newest: "Newest first",
  goes: "Goes with your closet",
};
export type Sort = keyof typeof SORTS;
/** What a results page shows of its finds: undefined = all of them. */
export type Sift = { sort?: Sort; store?: string; type?: string; colour?: string; sale?: boolean; cod?: boolean };

/** How much is off the struck-through price, in percent. */
export const percentOff = (p: Product) => (p.mrp ? Math.round(((p.mrp - p.price) / p.mrp) * 100) : 0);

/** `finds` (each store's in its own order, the stores as asked) as `s` says. Best match: what a re-check found first,
 *  then the most of the want's words (the kind of thing asked for counts as one: a T-shirt says "shirt" too); every other
 *  order falls back on that too, then the stores take turns. What a store doesn't say (a rating, a date) comes last.
 *  `goes`: how many pieces of the closet a find goes with. */
export function sift(finds: Product[], w: Want, s: Sift = {}, goes: (p: Product) => number = () => 0): Product[] {
  const words = stems(w.words), kind = typeIn(w.words), ranks = new Map<string, number>(), { sort = "match" } = s;
  const first: Record<Sort, (p: Product) => number> = {
    match: (p) => (w.fresh?.includes(keyOf(p)) ? 0 : 1),
    low: (p) => p.price || 1e9, // one no longer known comes last
    high: (p) => -p.price,
    off: (p) => -percentOff(p),
    rated: (p) => -(p.rating ?? 0),
    newest: (p) => -(int((p.listed ?? "").slice(0, 10).replaceAll("-", "")) ?? 0),
    goes: (p) => -goes(p),
  };
  return finds
    .map((p) => {
      const rank = ranks.get(p.store) ?? 0;
      ranks.set(p.store, rank + 1);
      return { p, rank, store: [...ranks.keys()].indexOf(p.store) };
    })
    .filter(({ p }) => (!s.store || p.store === s.store) && (!s.type || readLook(p).type === s.type) && (!s.colour || readLook(p).colour === s.colour) && (!s.sale || p.mrp != null) && (!s.cod || p.store in COD))
    .map((r) => ({ ...r, key: first[sort](r.p), hits: [...stems(`${r.p.name} ${r.p.colour ?? ""} ${r.p.type ?? ""}`)].filter((x) => words.has(x)).length + (kind != null && readLook(r.p).type === kind ? 1 : 0) }))
    .sort((a, b) => a.key - b.key || b.hits - a.hits || a.rank - b.rank || a.store - b.store)
    .map((r) => r.p);
}

// ---- the closet match ----------------------------------------------------------------------------------------

/** Type, colour and pattern in Ambara's words (TYPES, COLOURS, PATTERNS); null where nothing says. */
export type PieceLook = { type: string | null; colour: string | null; pattern: string | null };

const isProduct = (x: unknown): x is Product => !!map(x) && typeof (x as J).store === "string" && typeof (x as J).url === "string" && typeof (x as J).price === "number";
const isPiece = (x: unknown): x is Piece => !!map(x) && typeof (x as J).id === "string" && typeof (x as J).name === "string";

/** For a Product or a piece: the fields first (a store's type and colour, a piece's own), else the words of its name,
 *  else (a piece) of all its words. Built-in pieces have no fields, so their words are read. */
export function readLook(x: unknown): PieceLook {
  if (isProduct(x)) return { type: typeIn(x.type) ?? typeIn(x.name) ?? null, colour: colourIn(x.colour) ?? colourIn(x.name) ?? null, pattern: patternIn(x.colour) ?? patternIn(x.name) ?? null };
  if (isPiece(x)) {
    return {
      type: x.type && ALL_TYPES.has(x.type) ? x.type : typeIn(x.name) ?? typeIn(pieceWords(x)) ?? null,
      colour: x.colour && Object.hasOwn(COLOURS, x.colour) ? x.colour : colourIn(x.name) ?? colourIn(pieceWords(x)) ?? null,
      pattern: x.pattern && PATTERNS.includes(x.pattern) ? x.pattern : patternIn(x.name) ?? patternIn(pieceWords(x)) ?? null,
    };
  }
  return { type: null, colour: null, pattern: null };
}

/** The closet place a type belongs to ("tees-shirts", "bottom-wear"…), undefined for an unknown type. */
export const slotOf = (type?: string | null) => (type == null ? undefined : Object.entries(TYPES).find(([, l]) => l.includes(type))?.[0]);

/** `p` as a piece, so the outfit rules can read it. */
export function asPiece(p: Product): Piece {
  const look = readLook(p);
  return { id: `shop-${p.store}-${p.id}`, name: p.name, image: p.image ?? "", description: p.brand, type: look.type ?? undefined, colour: look.colour ?? undefined, pattern: look.pattern ?? undefined };
}

// ponytail: "goes with" = the rules' pair score at least -0.5 (a calm pair a step apart in dressiness);
// tune it here (and in shop.dart) if the count feels too generous or too strict.
const GOES = -0.5;

/** Pieces in the other places that sit well with `p` by the rules' own pair score ([] when its type is unknown). */
export function goesWith<P extends Piece>(p: Product, closet: Record<string, P[]>): P[] {
  const slot = slotOf(readLook(p).type);
  if (slot == null) return [];
  const piece = asPiece(p);
  return SLOTS.filter((s) => s !== slot).flatMap((s) => (closet[s] ?? []).filter((g) => pairScore(piece, g) >= GOES));
}

/** A piece already owned with the same type, colour and pattern (no pattern word = plain), or undefined. */
export function alreadyOwn<P extends Piece>(p: Product, closet: Record<string, P[]>): P | undefined {
  const want = readLook(p), slot = slotOf(want.type);
  if (slot == null || want.colour == null) return undefined;
  return (closet[slot] ?? []).find((g) => {
    const have = readLook(g);
    return have.type === want.type && have.colour === want.colour && (have.pattern ?? "Solid") === (want.pattern ?? "Solid");
  });
}

const ALL_TYPES = new Set(Object.values(TYPES).flat());

const table = (rows: [string, string][]) => rows.map(([name, re]) => [name, new RegExp(`\\b(${re})\\b`)] as const);

// First match in this order wins, so the more telling kind stands first ("polo shirt" is a Polo).
const TYPE_WORDS = table([
  ["Polo", "polos?"],
  ["Henley", "henleys?"],
  ["Hoodie", "hoodies?|hooded"],
  ["Sweatshirt", "sweatshirts?"],
  ["Sweater", "sweaters?|jumpers?|cardigans?|pullovers?|knitwear"],
  ["Jacket", "jackets?|blazers?|coats?|overshirts?|shackets?|gilets?|puffers?|parkas?|bombers?|windcheaters?"],
  ["Kurta", "kurtas?|kurtis?"],
  ["T-shirt", "t[\\s-]?shirts?|tees?|breton"],
  ["Shirt", "shirts?"],
  ["Top", "tops?|blouses?|tanks?|camisoles?|bodysuits?"],
  ["Shorts", "shorts|bermudas?"],
  ["Joggers", "joggers?|track[\\s-]?pants|sweatpants"],
  ["Cargo pants", "cargos?"],
  ["Jeans", "jeans|denims?"],
  ["Chinos", "chinos?"],
  ["Trousers", "trousers?|pants|slacks"],
  ["Skirt", "skirts?"],
  ["Pyjama", "pyjamas?|pajamas?"],
  ["Wool socks", "(wool|woollen|merino|hiking|thermal)[\\s-]+socks?"],
  ["Ankle socks", "(ankle|no[\\s-]show|liner)[\\s-]+socks?"],
  ["Crew socks", "socks?"],
  ["Running shoes", "running|runners?|sports?[\\s-]shoes"],
  ["Sneakers", "sneakers?|trainers?|casual[\\s-]shoes"],
  ["Boots", "boots?|chelsea"],
  ["Loafers", "loafers?|moccasins?"],
  ["Sandals", "sandals?|slides?|flip[\\s-]flops?|slippers?"],
  ["Juttis", "juttis?|mojaris?"],
  ["Formal shoes", "formal[\\s-]shoes|derbys?|derbies|brogues?|oxford[\\s-]shoes|monk[\\s-]straps?"],
  ["Smartwatch", "smart[\\s-]?watch(es)?|fitness[\\s-]band"],
  ["Diver", "divers?|dive[\\s-]watch(es)?"],
  ["Dress watch", "dress[\\s-]watch(es)?"],
  ["Chronograph", "chronographs?|chrono"],
  ["Analog watch", "watch(es)?|analog(ue)?"],
]);

// The first colour word in the text wins (the longer at the same place: "light blue" over "blue").
const COLOUR_WORDS = table([
  ["Black", "black|onyx"],
  ["Charcoal", "charcoal|dark[\\s-]gr[ae]y|anthracite|graphite"],
  ["Light grey", "light[\\s-]gr[ae]y|silver"],
  ["Grey", "gr[ae]y|heather|steel|ash|melange|slate"],
  ["White", "white|off[\\s-]?white|optic white"],
  ["Cream", "cream|ivory|bone|ecru|vanilla"],
  ["Beige", "beige|oat|oatmeal|sand|natural|nude|taupe|mole"],
  ["Khaki", "khaki"],
  ["Tan", "tan|camel|caramel"],
  ["Brown", "brown|chocolate|coffee|toffee|mocha|cognac|walnut"],
  ["Maroon", "maroon|burgundy|wine|oxblood"],
  ["Red", "red|brick|crimson|cherry|scarlet"],
  ["Pink", "pink|rose|blush|fuchsia|magenta|peach"],
  ["Orange", "orange|rust|coral|tangerine|terracotta"],
  ["Mustard", "mustard|musturd|ochre"],
  ["Yellow", "yellow|lemon|volt|gold(en)?"],
  ["Olive", "olive"],
  ["Dark green", "dark[\\s-]green|forest([\\s-]green)?|bottle[\\s-]green|hunter[\\s-]green"],
  ["Sage", "sage|mint|light[\\s-]green|pistachio|pastel[\\s-]green"],
  ["Green", "green|emerald|lime"],
  ["Teal", "teal|turquoise|aqua|petrol"],
  ["Light blue", "light[\\s-]blue|sky([\\s-]blue)?|powder[\\s-]blue|baby[\\s-]blue|ice[\\s-]blue|pale[\\s-]blue|light[\\s-]wash"],
  ["Navy", "navy([\\s-]blue)?|midnight|ink|indigo|dark[\\s-]blue"],
  ["Blue", "blue|cobalt|denim"],
  ["Purple", "purple|violet"],
  ["Lilac", "lilac|lavender|light[\\s-]purple|mauve"],
  ["Plum", "plum|aubergine"],
  ["Multicolour", "multi|multi[\\s-]?colou?r(ed)?"],
]);

const PATTERN_WORDS = table([
  ["Striped", "pin[\\s-]?stripe[ds]?|stripe[ds]?|breton"],
  ["Checked", "checks?|checked|checkered|chequered|plaid|gingham|tartan|houndstooth|windowpane"],
  ["Printed", "prints?|printed|graphic|floral|paisley|camo|camouflage|tie[\\s-]?dye|patterned|abstract|tropical|polka"],
  ["Solid", "solid|plain"],
]);

function typeIn(text?: string) {
  const t = text?.toLowerCase();
  return t == null ? undefined : TYPE_WORDS.find(([, re]) => re.test(t))?.[0];
}

/** The names whose words come in `text`, first to last (the longer match where two start together). */
function namesIn(text: string | undefined, rows: readonly (readonly [string, RegExp])[]) {
  const out: string[] = [];
  for (let t = text?.toLowerCase() ?? ""; ;) {
    let best: string | undefined, at = -1, len = 0;
    for (const [name, re] of rows) {
      const m = re.exec(t);
      if (m && (at < 0 || m.index < at || (m.index === at && m[0].length > len))) [best, at, len] = [name, m.index, m[0].length];
    }
    if (best == null) return out;
    out.push(best);
    t = t.slice(at + len);
  }
}

const coloursIn = (text?: string) => namesIn(text, COLOUR_WORDS);
const colourIn = (text?: string) => coloursIn(text).at(0);
const patternIn = (text?: string) => namesIn(text, PATTERN_WORDS).at(0);

/** Men, Women or Kids from words such as "Men's", "WOMAN", "Boys". */
function genderIn(text?: string) {
  const m = /\b(women|woman|ladies|men|man|boy|girl|kid|baby)s?\b/.exec(text?.toLowerCase() ?? "")?.[1];
  return m == null ? undefined : m === "women" || m === "woman" || m === "ladies" ? "Women" : m === "men" || m === "man" ? "Men" : "Kids";
}

/** Whether a product for `gender` suits a want for `who` (undefined = women and men). Never children's things;
 *  unisex and unknown suit both. */
function forWhom(gender: string | undefined, who: string | undefined) {
  const g = genderIn(gender);
  return g !== "Kids" && (who == null || g == null || g.toLowerCase() === who);
}

// ---- reading JSON without trusting it ------------------------------------------------------------------------

type J = Record<string, unknown>;
const map = (o: unknown): J | undefined => (o != null && typeof o === "object" && !Array.isArray(o) ? (o as J) : undefined);
const list = (o: unknown): unknown[] => (Array.isArray(o) ? o : []);
const str = (o: unknown) => (typeof o === "string" && o.trim() ? o.trim() : undefined);
/** Dart's round: halves away from zero. */
const round = (n: number) => Math.sign(n) * Math.round(Math.abs(n));
const NUMBER = /^[+-]?(\d+\.?\d*|\.\d+)(e[+-]?\d+)?$/i;
function int(o: unknown) {
  if (typeof o === "number") return Number.isFinite(o) ? round(o) : undefined;
  return typeof o === "string" && NUMBER.test(o.trim()) ? round(parseFloat(o)) : undefined;
}
const above = (mrp: number | undefined, price: number) => (mrp != null && mrp > price ? mrp : undefined);

/** An https link, or undefined (http is upgraded; anything else is dropped). */
function https(o: unknown) {
  const s = str(o);
  if (s == null) return undefined;
  const u = s.startsWith("//") ? `https:${s}` : s.startsWith("http://") ? `https://${s.slice(7)}` : s;
  return u.startsWith("https://") ? u : undefined;
}

/** Each item that reads as a product; one that doesn't is skipped, never a crash. */
function each<T>(items: unknown[], one: (m: J) => T | undefined): T[] {
  const out: T[] = [];
  for (const i of items) {
    const m = map(i);
    if (!m) continue;
    try {
      const t = one(m);
      if (t != null) out.push(t);
    } catch { /* skipped */ }
  }
  return out;
}

/** The JSON a page assigns to `name` in a script (`name = {...}` up to the end of that script). */
function cutJson(body: string, name: string): unknown {
  const m = marker(name).exec(body);
  if (!m) return undefined;
  const start = m.index + m[0].length, end = body.indexOf("</script>", start);
  let text = body.substring(start, end < 0 ? body.length : end).trim();
  if (text.endsWith(";")) text = text.slice(0, -1);
  return JSON.parse(text);
}

const stem = (w: string) => (w.length > 3 && w.endsWith("s") && !w.endsWith("ss") ? w.slice(0, -1) : w);

/** The same reading for a product's own page (link.ts; one library in the app). */
export { map, list, str, int, https, each, cutJson, typeIn, colourIn, patternIn };

/** The words of `text`, lower case, plurals cut ("SHIRTS" → shirt). */
const stems = (text: string) => new Set(text.toLowerCase().split(/[^a-z0-9]+/).filter(Boolean).map(stem));

// ---- times, as the app writes them: local, no zone ("2026-12-02T00:00:00.000") --------------------------------

const pad = (n: number, w = 2) => String(n).padStart(w, "0");
export const isoLocal = (d: Date) =>
  `${pad(d.getFullYear(), 4)}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}.${pad(d.getMilliseconds(), 3)}`;

const TIME = /^(\d{4})-(\d\d)-(\d\d)(?:[T ](\d\d):(\d\d)(?::(\d\d)(?:\.(\d{1,6}))?)?)?(Z|[+-]\d\d:?\d\d)?$/;
/** A time as Dart's DateTime.tryParse reads the app's files (local unless it says Z or an offset); undefined otherwise. */
export function parseTime(s: string) {
  const m = TIME.exec(s.trim());
  if (!m) return undefined;
  if (m[8]) {
    const t = new Date(s.trim().replace(" ", "T"));
    return Number.isNaN(t.getTime()) ? undefined : t;
  }
  const [y, mo, d, h, mi, sec, frac] = m.slice(1, 8).map((x, i) => (i === 6 ? Math.floor(Number((x ?? "0").padEnd(3, "0").slice(0, 3))) : Number(x ?? 0)));
  return new Date(y!, mo! - 1, d!, h!, mi!, sec!, frac!);
}
