// A product link (pasted, or a result the owner bought) read into what a piece needs: its name, brand, type, colour,
// pattern, fit, sizes, price and pictures (docs/shopping/TRD.md §11.1, §11.2). The twin of app/lib/link.dart, both
// pinned by app/test/link_cases.json (scripts/check-link.mts). Only the stores below, only their product's own page, by
// the search's own sending rules; every other store is never asked for anything. The PC asks (app/api/link/route.ts:
// readLink, pictureOf); the page uses askLink and askPicture.
import { httpsLink } from "./catalog.ts";
import { hasPerson, maskArea, maskBox, type Classes, type Mask } from "./cutout.ts";
import {
  RARE_RABBIT, STORE_NAMES, TIER_B, askJson, colourIn, cutJson, each, https, int, keptOut, list, map, movedTo, patternIn, readLook, servedBy, str, typeIn,
  type Product, type ShopAsk, type ShopEngine, type ShopOutcome,
} from "./shop.ts";

/** Where a link goes: the store's `name`, the `link` as a piece keeps it (https, without the trackers), `key` (two links
 *  with the same one are the same product), and how to read it: `ask`, null where Ambara may not. `store` null: one
 *  Ambara doesn't know. `short`: a store's own short link, its answer says where the product is. */
export type LinkTo = { store: string | null; name: string; link: string | null; key: string; ask: ShopAsk | null; short?: true };
export const linkJson = (to: LinkTo) => ({ ...to, ask: to.ask && askJson(to.ask) });

/** A product as its own page tells it, in Ambara's words where it has them (null: the page doesn't say). `price`:
 *  rupees, what it costs now. `sizes`: every size it comes in (the one bought may be sold out by now), `inStock` those
 *  in stock. `images`: the store's own pictures in its order, asked for at about 1024 px. */
export type Imported = {
  store: string; name: string; link: string; brand: string | null; type: string | null; colour: string | null; pattern: string | null; fit: string | null;
  occasions: string[]; price: number | null; sizes: string[]; inStock: string[]; images: string[];
};

// ---- which store, which product -------------------------------------------------------------------

/** The first web link in `text` (a store's app shares a sentence with one in it), as https; null when there is none. */
export function findLink(text?: string | null): URL | null {
  const m = /(?:https?:\/\/|www\.)[^\s<>"'\\]+/i.exec(text ?? "")?.[0];
  if (!m || m.length > 2000) return null;
  try {
    const u = new URL(`https://${m.replace(/^https?:\/\//i, "").replace(/[.,;:!?)\]}]+$/, "")}`);
    return !u.hostname.includes(".") || u.username || u.password || u.port ? null : u;
  } catch {
    return null;
  }
}

/** The stores whose product pages Ambara reads (the tier B ones while their switch is on). The other Shopify shops
 *  (Bonkers Corner, The Bear House, Powerlook, Timex, Noise, Mint & Oak, Jockey) are searched only: on 2 Dec 2026 they
 *  answered a product's page with 429, and a no to a page would keep their search away for the day. */
export const PAGE_STORES = new Set([
  RARE_RABBIT,
  "shopify:vahro.in",
  "shopify:nobero.com",
  "shopify:levi.in",
  "shopify:spykar.com",
  "shopify:heelium.in",
  "shopify:socksxpress.com",
  "shopify:soxytoes.com",
  "shopify:xyxxcrew.com",
  "shopify:bummer.in",
  "shopify:freecultr.com",
  "myntra", "uniqlo", "flipkart",
]);

const LINK_HOSTS: Record<string, string> = {
  "myntra.com": "myntra",
  "myntr.it": "myntra",
  "uniqlo.com": "uniqlo",
  "zara.com": "zara",
  "hm.com": "hm",
  "flipkart.com": "flipkart",
  "fktr.in": "flipkart",
  "amazon.in": "amazon",
  "amazon.com": "amazon",
  "amzn.in": "amazon",
  "amzn.to": "amazon",
  "ajio.com": "ajio",
  "nykaafashion.com": "nykaa",
  "nykaa.com": "nykaa",
  "tatacliq.com": "tatacliq",
  "bewakoof.com": "bewakoof",
  "thesouledstore.com": "souledstore",
  "mango.com": "mango",
  "snitch.com": "snitch",
  "snitch.co.in": "snitch",
  "nike.in": "nike",
  "nike.com": "nike",
  "adidas.co.in": "adidas",
  "underarmour.in": "underarmour",
  "bershka.com": "bershka",
  "marksandspencer.in": "marksandspencer",
  "titan.co.in": "titan",
  "fastrack.in": "fastrack",
  "fossil.in": "fossil",
  "casio.com": "casio",
  // the Shopify shops are named after their address
  ...Object.fromEntries(Object.keys(STORE_NAMES).filter((s) => s.startsWith("shopify:")).map((s) => [s.slice(8).replace(/^www\./, ""), s])),
};

/** Flipkart's own short links: fktr.in → dl.flipkart.com → its product page. */
const FLIPKART_SHORT = ["fktr.in", "dl.flipkart.com"];
const PAGE = { Accept: "text/html" }, JSON_PAGE = { Accept: "application/json" };
const uniqlo = (path: string): ShopAsk => ({ url: `https://www.uniqlo.com/in/api/commerce/v5/en/products/${path}`, headers: { ...JSON_PAGE, "x-fr-clientid": "uq.in.web-spa" } });

/** The product page a link is for. Readable: PAGE_STORES, Flipkart only with its `pid=` (without it Flipkart shows
 *  another seller's product). Not H&M (its product pages refuse Ambara, and that no would stop its search for the day),
 *  not Zara (untried), no tier C store, no unknown one. Never a path robots.txt keeps bots from. */
export function linkTo(u: URL): LinkTo {
  const host = u.hostname, path = u.pathname, query = u.searchParams;
  const store = Object.entries(LINK_HOSTS).find(([h]) => host === h || host.endsWith(`.${h}`))?.[1] ?? null;
  const name = (store && STORE_NAMES[store]) ?? host.replace("www.", "");
  const found = (id: string, link: string, ask: ShopAsk | null = null): LinkTo => ({ store, name, link, key: `${store}:${id}`, ask: ask && !keptOut(new URL(ask.url)) ? ask : null });
  const at = (re: RegExp) => re.exec(path);
  let m: RegExpExecArray | null;

  if (store?.startsWith("shopify:")) {
    if ((m = at(/\/products\/([a-z0-9][a-z0-9_-]*)/i))) {
      const handle = m[1]!.toLowerCase(), link = `https://${store.slice(8)}/products/${handle}`;
      return found(handle, link, PAGE_STORES.has(store) ? { url: `${link}.js`, headers: JSON_PAGE } : null);
    }
  } else if (store === "myntra") {
    // …/{id}/buy, or just /{id}
    if (host.endsWith("myntra.com") && (m = at(/^\/(?:.*\/)?(\d{5,})(?:\/buy)?\/?$/i))) {
      const link = httpsLink(`https://www.myntra.com${path.replace(/\/+$/, "")}`) ?? `https://www.myntra.com/${m[1]}`;
      return found(m[1]!, link, { url: link, headers: PAGE });
    }
  } else if (store === "uniqlo") {
    if ((m = at(/^\/in\/en\/products\/(E\d{6}-\d{3})(?:\/(\d{2}))?/i))) {
      const id = m[1]!.toUpperCase(), group = m[2] ?? "00", colour = query.get("colorDisplayCode") ?? "";
      return found(
        id,
        `https://www.uniqlo.com/in/en/products/${id}/${group}${/^\d\d$/.test(colour) ? `?colorDisplayCode=${colour}` : ""}`,
        uniqlo(`${id}/price-groups/${group}/details?includeModelSize=false&httpFailure=true`),
      );
    }
  } else if (store === "flipkart") {
    const pid = query.get("pid") ?? "";
    m = at(/^(?:\/dl)?(\/[^/]+\/p\/itm[0-9a-z]+)/i);
    if (m && /^[A-Z0-9]{8,24}$/.test(pid)) {
      const link = `https://www.flipkart.com${m[1]}?pid=${pid}`; // nothing else of the query: robots.txt forbids much of it
      return found(pid, link, { url: link, headers: PAGE });
    }
    if (!m && FLIPKART_SHORT.includes(host)) {
      const link = `https://${host}${path}`;
      return { store, name, link, key: link, ask: { url: link, headers: PAGE }, short: true };
    }
  } else if (store === "zara") {
    if ((m = at(/^\/([a-z]{2}\/[a-z]{2}\/[^/]+-p(\d+)\.html)/i))) return found(m[2]!, `https://www.zara.com/${m[1]}`);
  } else if (store === "hm") {
    if ((m = at(/\/productpage\.(\d+)\.html/i))) return found(m[1]!, `https://www2.hm.com/en_in/productpage.${m[1]}.html`);
  } else if (store === "amazon") {
    if ((m = at(/\/(?:dp|gp\/product|gp\/aw\/d)\/([a-z0-9]{10})(?:\/|$)/i))) return found(m[1]!.toUpperCase(), `https://www.amazon.in/dp/${m[1]!.toUpperCase()}`);
  } else if (store === "ajio") {
    if ((m = at(/\/p\/(\d{6,}(?:_[a-z0-9]+)?)\/?$/i))) return found(m[1]!.toLowerCase(), `https://${host}${path}`);
  } else if (store === "nykaa" && host.endsWith("nykaafashion.com")) {
    if ((m = at(/\/p\/(\d{4,})\/?$/i))) return found(m[1]!, `https://${host}${path}`);
  } else if (store === "tatacliq") {
    if ((m = at(/\/p-(mp\d{6,})\/?$/i))) return found(m[1]!.toLowerCase(), `https://${host}${path}`);
  }
  // a store Ambara knows says which product in the path; another may say it in the query, so only the trackers go
  const kept = new URLSearchParams(store ? [] : [...query].filter(([k]) => !/^(utm_|fbclid|gclid|igsh|srsltid)/.test(k)));
  const bare = `https://${host}${path}`, full = kept.size ? `${bare}?${kept}` : bare;
  const link = httpsLink(full) ?? httpsLink(bare);
  return { store, name, link, key: link ?? full, ask: null };
}

/** When a piece was added, as its id says: "3 Dec"; null for a built-in one. ("own-" and the milliseconds on this site,
 *  "mine-" and the microseconds in the app.) */
export function addedOn({ id }: { id: string }) {
  const site = /^own-([0-9a-z]{8})-/.exec(id)?.[1], app = /^mine-(\d{16})$/.exec(id)?.[1];
  if (!site && !app) return null;
  const d = new Date(site ? parseInt(site, 36) : Number(app) / 1000);
  return `${d.getDate()} ${d.toLocaleDateString("en-US", { month: "short" })}`;
}

// ---- reading a product page -----------------------------------------------------------------------

/** `body` (the answer to `to`'s ask) as a product; throws when it can't be read, or is another product. `stock`:
 *  Uniqlo's second answer (l2s), when it came. */
export function readProduct(to: LinkTo, body: string, stock?: string): Imported {
  if (to.store && PAGE_STORES.has(to.store)) {
    if (to.store.startsWith("shopify:")) return readShopifyPage(to, body);
    if (to.store === "myntra") return readMyntraPage(to, body);
    if (to.store === "uniqlo") return readUniqloPage(to, body, stock);
    if (to.store === "flipkart") return readFlipkartPage(to, body);
  }
  throw new Error("Not a store Ambara reads");
}

type Read = { name?: string; link?: string | null; brand?: string; type?: string; colour?: string; pattern?: string; fit?: string; occasions?: string[]; price?: number; sizes?: string[]; inStock?: string[]; images: unknown[] };

function imported(to: LinkTo, p: Read): Imported {
  if (p.name == null) throw new Error("No product there");
  return {
    store: to.store!,
    name: shortName(p.name, p.brand),
    link: p.link ?? to.link!,
    brand: p.brand ?? null,
    type: typeIn(p.type) ?? typeIn(p.name) ?? null,
    colour: colourIn(p.colour) ?? colourIn(p.name) ?? null,
    pattern: patternIn(p.pattern) ?? patternIn(p.name) ?? null,
    fit: fitIn(p.fit) ?? fitIn(p.name),
    occasions: p.occasions ?? [],
    price: p.price == null || p.price <= 0 ? null : p.price,
    sizes: p.sizes ?? [],
    inStock: p.inStock ?? [],
    images: [...new Set(p.images.flatMap((i) => pictureAt(to.store!, i) ?? []))],
  };
}

/** A product's name without its brand in front (the brand has its own place), 120 letters at most. */
function shortName(name: string, brand?: string | null) {
  const s = brand && name.toLowerCase().startsWith(`${brand.toLowerCase()} `) ? name.slice(brand.length + 1).trim() : name;
  return s.slice(0, 120).trim();
}

const FIT_WORDS = "slim|skinny|fitted|tailored|tapered|regular|straight|classic|relaxed|loose|comfort|wide|baggy|oversized?|boxy";
const FITS = new RegExp(`\\b(${FIT_WORDS})[\\s-]+fit\\b|^(${FIT_WORDS})$`);

/** Ambara's word for how a piece fits: "Slim Fit" → Fitted. Only where "fit" follows, or the word is all there is. */
export function fitIn(text?: string | null) {
  const m = FITS.exec(text?.toLowerCase().trim() ?? ""), w = m?.[1] ?? m?.[2];
  if (!w) return null;
  return /regular|straight|classic/.test(w) ? "Regular" : /relaxed|loose|comfort|wide|baggy/.test(w) ? "Relaxed" : /oversize|boxy/.test(w) ? "Oversized" : "Fitted";
}

const maps = (o: unknown) => each(list(o), (m) => m);
const strings = (o: unknown[]) => o.flatMap((x) => str(x) ?? []);

/** Shopify's product JSON (/products/{handle}.js): its prices are in paise. */
function readShopifyPage(to: LinkTo, body: string) {
  const p = map(JSON.parse(body)), name = str(p?.title), options = maps(p?.options);
  const option = (...names: string[]) => options.findIndex((o) => names.includes(str(o.name)?.toLowerCase() ?? ""));
  const size = option("size"), colour = option("color", "colour");
  const values = (i: number) => (i < 0 ? [] : strings(list(options[i]!.values)));
  const price = int(p?.price), words = (str(p?.description) ?? "").replace(/<[^>]*>/g, " ");
  return imported(to, {
    name,
    brand: to.store === RARE_RABBIT ? str(p?.vendor) : STORE_NAMES[to.store!], // as in a search: the others' vendors are codes and companies
    type: str(p?.type),
    colour: values(colour)[0],
    pattern: patternIn(name) ?? words,
    fit: fitIn(name) ?? words,
    price: price == null ? undefined : Math.round(price / 100),
    sizes: values(size),
    inStock: size < 0 ? [] : [...new Set(each(list(p?.variants), (v) => (v.available === true ? str(v[`option${size + 1}`]) : undefined)))],
    images: list(p?.images),
  });
}

/** Myntra's product page: `pdpData` in its `window.__myx = {...}`. */
function readMyntraPage(to: LinkTo, body: string) {
  const p = map(map(cutJson(body, "window.__myx"))?.pdpData), says = map(p?.articleAttributes), price = map(p?.price);
  const id = to.key.split(":").at(-1)!;
  if (String(int(p?.id)) !== id) throw new Error("Another product");
  const albums = maps(map(p?.media)?.albums), album = albums.find((a) => a.name === "default") ?? albums[0];
  const sizes = maps(p?.sizes), page = str(p?.landingPageUrl), occasions = (str(says?.Occasions) ?? "").toLowerCase();
  return imported(to, {
    name: str(p?.name),
    link: page?.endsWith(`/${id}/buy`) ? httpsLink(`https://www.myntra.com/${page.replace(/^\/+/, "")}`) : null,
    brand: str(map(p?.brand)?.name),
    type: str(map(p?.analytics)?.articleType),
    colour: str(p?.baseColour),
    pattern: str(says?.Patterns) ?? str(says?.["Print or Pattern Types"]),
    fit: str(says?.Fit),
    occasions: [["formal", "Office"], ["casual", "Weekend"], ["party", "Party"], ["festive", "Special occasion"]].flatMap(([word, tag]) => (occasions.includes(word!) ? [tag!] : [])),
    price: int(price?.discounted) ?? int(price?.mrp) ?? int(p?.mrp),
    sizes: strings(sizes.map((s) => s.label)),
    inStock: strings(sizes.filter((s) => s.available === true).map((s) => s.label)),
    images: list(album?.images).map((i) => map(i)?.secureSrc ?? map(i)?.src),
  });
}

/** Uniqlo's product details: the pictures of the colour the link names (else the one its page opens on), then the extra
 *  shots; `stock`: what is in stock of that colour, size by size. */
function readUniqloPage(to: LinkTo, body: string, stock?: string) {
  const p = map(map(JSON.parse(body))?.result), images = map(p?.images), main = map(images?.main) ?? {};
  const colours = maps(p?.colors), sizes = maps(p?.sizes), prices = map(p?.prices);
  const asked = new URL(to.link!).searchParams.get("colorDisplayCode");
  const code = colours.some((c) => c.displayCode === asked) ? asked! : str(map(map(p?.representative)?.color)?.displayCode);
  let inStock: string[] = [];
  if (stock != null) {
    try {
      const r = map(map(JSON.parse(stock))?.result), stocks = map(r?.stocks);
      const codes = maps(r?.l2s)
        .filter((l) => map(l.color)?.displayCode === code && map(stocks?.[String(l.l2Id)])?.statusCode !== "STOCK_OUT" && l.sales !== false)
        .map((l) => map(l.size)?.displayCode);
      inStock = strings(sizes.filter((s) => codes.includes(s.displayCode)).map((s) => s.name));
    } catch { /* the piece doesn't need it */ }
  }
  return imported(to, {
    name: str(p?.name),
    brand: "Uniqlo",
    colour: str(colours.find((c) => c.displayCode === code)?.name),
    price: int(map(prices?.promo)?.value) ?? int(map(prices?.base)?.value),
    sizes: strings(sizes.map((s) => s.name)),
    inStock,
    images: [map(main[code ?? ""])?.image, ...list(images?.sub).map((s) => map(s)?.image)],
  });
}

/** Flipkart's page: its JSON-LD Product, and only when that is the product asked for (its sku is the link's `pid`). No
 *  sizes: the page doesn't list them reliably. */
function readFlipkartPage(to: LinkTo, body: string) {
  const pid = to.key.split(":").at(-1);
  for (const m of body.matchAll(/<script[^>]*application\/ld\+json[^>]*>([\s\S]*?)<\/script>/gi)) {
    let json: unknown;
    try {
      json = JSON.parse(m[1]!);
    } catch {
      continue;
    }
    for (const p of maps(Array.isArray(json) ? json : [json])) {
      if (p["@type"] !== "Product" || str(p.sku) !== pid) continue;
      const offer = map(Array.isArray(p.offers) ? p.offers[0] : p.offers);
      return imported(to, {
        name: str(p.name),
        brand: str(map(p.brand)?.name),
        type: str(p.category),
        colour: str(p.color),
        price: offer?.priceCurrency === "INR" ? int(offer.price) : undefined,
        images: Array.isArray(p.image) ? p.image : [p.image],
      });
    }
  }
  throw new Error("Not the product asked for");
}

/** The find `p` that was bought: what its page said, else what the result itself says. A Shopify page opens on the
 *  product's first colour, so of a find in another one (`?variant=`) the colour and the pictures are the find's. */
export function importedFrom(p: Product, page?: Imported | null): Imported {
  const store = servedBy(p.store), look = readLook(p), other = p.url.includes("?variant=");
  if (page && !other) return page;
  const own: Imported = {
    store,
    name: shortName(p.name, p.brand),
    link: linkTo(new URL(p.url)).link ?? p.url,
    brand: p.brand ?? null,
    ...look,
    fit: fitIn(p.name),
    occasions: [],
    price: p.price,
    sizes: p.sizes,
    inStock: p.sizesInStock ? p.sizes : [],
    images: [p.image, ...(p.images ?? [])].map((i) => pictureAt(store, i)).filter((i) => i != null),
  };
  return page ? { ...page, colour: own.colour ?? page.colour, images: own.images } : own;
}

/** Where each store keeps its pictures (a Shopify shop: Shopify's host or its own): one anywhere else is left out. */
const PICTURE_HOSTS: Record<string, string[]> = { myntra: ["myntassets.com"], uniqlo: ["image.uniqlo.com"], flipkart: ["flixcart.com"] };

/** A store's picture as Ambara asks for it: https, from the store's own picture host, about 1024 px high where the host
 *  makes sizes; null when it isn't one. */
export function pictureAt(store: string, o: unknown) {
  let s = https(o);
  if (s == null) return null;
  if (store === "myntra") s = s.replaceAll("($height)", "1024").replaceAll("($width)", "768").replaceAll("($qualityPercentage)", "90");
  if (store === "flipkart") s = s.replace(/\/image\/\d+\/\d+\//, "/image/1024/1024/");
  const shopify = store.startsWith("shopify:"), hosts = shopify ? ["cdn.shopify.com", store.slice(8)] : PICTURE_HOSTS[store] ?? [];
  try {
    const u = new URL(s);
    if (u.username || u.password || u.port || !hosts.some((h) => u.hostname === h || u.hostname.endsWith(`.${h}`))) return null;
    if (shopify) u.searchParams.set("height", "1024");
    return u.href;
  } catch {
    return null;
  }
}

// ---- asking: on the PC ----------------------------------------------------------------------------

/** found: `got` is the product; refused, blocked, failed: as a search's; null outcome: Ambara doesn't read `to`. */
export type LinkAnswer = { to: LinkTo; outcome: ShopOutcome | null; got: Imported | null };
/** The Settings → Shopping switches, as link.dart finds them in its data (`on` undefined: all). */
export type Switches = { shopping: boolean; on?: readonly string[] };

/** A no, whatever came with it. */
const NO = [403, 429, 430];
/** The most a product picture may weigh. */
const MAX_PICTURE = 8 * 1024 * 1024;

/** Whether a link to `to`'s store may be asked for now: Shopping on, and the store's own switch. */
export const reads = (to: LinkTo, { shopping, on }: Switches) => shopping && !!to.ask && (!TIER_B.has(to.store!) || (on?.includes(to.store!) ?? true));

/** A Shopify shop that is searched only: its product pages are never asked for (PAGE_STORES). */
export const searchOnly = ({ store }: LinkTo) => !!store?.startsWith("shopify:") && !PAGE_STORES.has(store);

/** The product behind `u`: one request (Uniqlo: a second for its stock; a Flipkart short link: its own hosts first),
 *  after any still under way at that store. A searched-only shop is asked nothing: "blocked" if it said no today, as the
 *  page has to know (link_flow.dart's _read asks the engine). Never throws. */
export async function readLink(engine: ShopEngine, u: URL): Promise<LinkAnswer> {
  const to = linkTo(u);
  if (reads(to, engine.data)) return engine.turn(to.store!, () => readNow(engine, to));
  return { to, outcome: searchOnly(to) && engine.blocked(to.store!) ? "blocked" : null, got: null };
}

async function readNow(engine: ShopEngine, first: LinkTo): Promise<LinkAnswer> {
  let to = first;
  if (first.short) {
    if (engine.blocked(to.store!)) return { to, outcome: "blocked", got: null };
    try {
      const { status } = await engine.sent(first.ask!, (from, location) => {
        const at = new URL(location, from), there = linkTo(at);
        if (there.store === "flipkart" && !there.short) {
          to = there;
          return "enough";
        }
        return FLIPKART_SHORT.includes(at.host) && at.protocol === "https:" && !keptOut(at) ? at : undefined;
      });
      if (NO.includes(status)) return { to, outcome: await engine.refused(to.store!), got: null };
    } catch {
      return { to: first, outcome: "failed", got: null };
    }
    if (!to.ask || to.short) return { to, outcome: null, got: null }; // without its pid, or nowhere
  }
  const { outcome, body } = await engine.fetch(to.store!, to.ask!, true);
  if (body == null) return { to, outcome, got: null };
  let stock: string | undefined;
  if (to.store === "uniqlo") {
    const m = /\/products\/([^/]+)\/(\d\d)/.exec(to.link!)!;
    ({ body: stock } = await engine.fetch("uniqlo", uniqlo(`${m[1]}/price-groups/${m[2]}/l2s?withPrices=true&withStocks=true&httpFailure=true`), true));
  }
  try {
    return { to, outcome, got: readProduct(to, body, stock) };
  } catch {
    return { to, outcome: "failed", got: null };
  }
}

/** One of a product's pictures; null when it didn't come. A no from the store's picture host is the store's no. */
export const pictureOf = (engine: ShopEngine, store: string, url: string) =>
  engine.turn(store, async (): Promise<Uint8Array | null> => {
    if (engine.blocked(store) || !engine.data.shopping) return null;
    try {
      const { status, bytes } = await engine.sent({ url, headers: { Accept: "image/*" } }, movedTo);
      if (NO.includes(status)) await engine.refused(store);
      return status === 200 && bytes && bytes.length <= MAX_PICTURE ? bytes : null;
    } catch {
      return null;
    }
  });

/** What kind of picture `b` is, by its first bytes: the only ones a piece keeps. */
export const pictureType = (b: Uint8Array) => ({ 0xff: "image/jpeg", 0x89: "image/png", 0x52: "image/webp" } as Record<number, string>)[b[0] ?? 0] ?? null;

// ---- asking: the page, through this PC's own route --------------------------------------------------

/** readLink through /api/link, unless the owner's `switches` leave the store out. "off": the PC's own list does. */
export async function askLink(u: URL, switches: Switches, signal?: AbortSignal): Promise<LinkAnswer> {
  const to = linkTo(u);
  if (!reads(to, switches) && !searchOnly(to)) return { to, outcome: null, got: null };
  try {
    const a = (await (await fetch(`/api/link?${new URLSearchParams({ url: u.href })}`, { signal, cache: "no-store" })).json()) as LinkAnswer;
    if (map(a.to) && (a.outcome === null || typeof a.outcome === "string")) return a;
  } catch { /* no answer */ }
  return { to, outcome: "failed", got: null };
}

/** pictureOf through /api/link. */
export async function askPicture(store: string, url: string, signal?: AbortSignal): Promise<Blob | null> {
  try {
    const res = await fetch(`/api/link?${new URLSearchParams({ store, picture: url })}`, { signal, cache: "no-store" });
    return res.status === 200 ? await res.blob() : null;
  } catch {
    return null;
  }
}

// ---- which photo is which -------------------------------------------------------------------------

/** What the clothes model sees in one photo, as shares of it: face skin, hair and clothes; `wide`: the width of the
 *  clothes over their height. All 0: no person in it (a flat photo, or no model). `legs`: only for a bottom, see legsLook. */
export type ShotLook = { face: number; hair: number; clothes: number; wide: number; legs?: number };

/** `c`: cutout.ts's Classes of a photo `w` × `h`. */
export function shotLook(c: Classes | null | undefined, w: number, h: number): ShotLook {
  if (!c || !hasPerson(c)) return { face: 0, hair: 0, clothes: 0, wide: 0 };
  const n = [0, 0, 0, 0, 0, 0];
  for (const v of c) if (v < 6) n[v]!++;
  const box = maskBox(Uint8Array.from(c, (v) => (v === 4 ? 1 : 0)), w, h), share = (k: number) => n[k]! / c.length;
  return { face: share(3), hair: share(1), clothes: share(4), wide: box ? (box[2] - box[0]) / (box[3] - box[1]) : 0 };
}

/** `look` for a bottom, whose cut-out of that photo is `m`: `wide` is the cut-out's own, `legs` its share of the photo, 0 when it
 *  doesn't stand whole and upright there (someone sits, or a pocket from close by). `short`: shorts. */
export function legsLook(look: ShotLook, m: Mask, w: number, h: number, short: boolean): ShotLook {
  const b = maskBox(m, w, h);
  if (!b) return { ...look, legs: 0 };
  const bw = b[2] - b[0], bh = b[3] - b[1], off = [b[0] <= 1, b[1] <= 1, b[2] >= w - 1, b[3] >= h - 1].filter(Boolean).length;
  return { ...look, wide: bw / bh, legs: off < 2 && bh * 10 >= bw * (short ? 7 : 15) ? maskArea(m) / (w * h) : 0 };
}

/** The views a piece can have, as the strip cycles through them (null: skip). */
export const VIEWS = ["Front", "Back", "Side"] as const;
export type View = (typeof VIEWS)[number] | null;

/** A guess at what each photo shows, in the store's order; the owner always confirms it. Hair without a face: the back.
 *  Clothes much narrower than the front's: the side. The first of the others (a face, a headless model, a flat photo):
 *  the front; of a bottom, the one it stands largest in. One photo each, the rest are skipped. */
// ponytail: a flat photo of a back reads as nothing (no labels, no person): the owner taps it once.
export function guessViews(shots: ShotLook[]): View[] {
  const out: View[] = shots.map(() => null);
  if (!shots.length) return out;
  const back = (s: ShotLook) => s.hair >= 0.004 && s.face < 0.002;
  const most = Math.max(...shots.map((s) => (back(s) ? 0 : s.legs ?? 0)));
  const front = Math.max(0, shots.findIndex((s) => !back(s) && (most === 0 || s.legs === most)));
  out[front] = "Front";
  shots.forEach((s, i) => {
    if (i === front) return;
    if (back(s)) {
      if (!out.includes("Back")) out[i] = "Back";
    } else if (s.wide > 0 && s.legs !== 0 && s.wide < shots[front]!.wide * 0.72 && !out.includes("Side")) out[i] = "Side";
  });
  return out;
}

/** A tap on photo `i`: Front → Back → Side → Skip; from Skip, the first view no photo has yet. Only one photo is each;
 *  the one before gives it up. */
export function turnView(views: View[], i: number): View[] {
  const at = views[i], next: View = at == null ? VIEWS.find((v) => !views.includes(v)) ?? "Front" : at === "Front" ? "Back" : at === "Back" ? "Side" : null;
  return views.map((v, k) => (k === i ? next : v === next ? null : v));
}
