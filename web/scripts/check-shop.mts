// The website's shop engine against the app's own answers (app/test/shop_cases.json and its recorded store answers):
// node --experimental-strip-types scripts/check-shop.mts. The same checks as app/test/shop_test.dart; if they
// disagree, the TypeScript is wrong (the cases are written by the Dart test with UPDATE_CASES=1).
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { startingCloset } from "../components/closet/catalog.ts";
import {
  AT_MYNTRA, COD, LINK_STORES, READ_STORES, SHOP_AGENT, SIZES, SORTS, STORE_NAMES, ShopEngine, alreadyOwn, alsoLookOn, askFor, askJson, cartLink, decodeShop, editWants, encodeShop, fitsSize, goesWith,
  isRefusal, makeWant, movedTo, readLook, readResults, readZaraCategories, sentHeaders, slotOf, storeLink, storesFor, wantFromJson, zaraCategoryFor,
  aged, checked, inSize, isFresh, keyOf, mySizes, noSizes, once, priceLine, recheck, servedBy, priceSeen, sameAsk, sift, sizeGroup, unreadShop, type Product, type ShopAsk, type Sift, type StoreAnswer,
} from "../components/closet/shop.ts";
import type { Piece } from "../components/closet/stylist.ts";
import { GET } from "../app/api/shop/route.ts";

type C = Record<string, unknown>;
const test = new URL("../../app/test/", import.meta.url);
const cases = JSON.parse(readFileSync(new URL("shop_cases.json", test), "utf8")) as C;
const at = (s: string) => {
  const [d, t] = s.split("T"), [y, mo, da] = d!.split("-").map(Number), [h, mi, sec] = (t ?? "0:0:0").split(":").map(Number);
  return new Date(y!, mo! - 1, da!, h!, mi!, Math.floor(sec!));
};
const now = at(cases.now as string);
const fixtures = cases.fixtures as Record<string, string>;
const read = (path: string) => readFileSync(new URL(path, test), "utf8");
const section = (name: string) => cases[name] as C[];
const want = (j: unknown) => wantFromJson(j)!;
const nameOf = (c: C) => String(c.name ?? c.store ?? JSON.stringify(c.want));
const plain = (x: unknown) => JSON.parse(JSON.stringify(x ?? null)) as unknown;
const bodyOf = (c: C) => (c.fixture != null ? read(c.fixture as string) : (c.body as string));
const zaraList = readZaraCategories(read(fixtures["zara-categories"]!));

/** Which store a request went to (undefined: not one Ambara may read). */
const STORE_HOSTS: Record<string, string> = { "thehouseofrare.com": READ_STORES[0]!, "www.myntra.com": "myntra", "api.hm.com": "hm", "www.uniqlo.com": "uniqlo", "www.zara.com": "zara", "www.flipkart.com": "flipkart" };
const brandOf = (u: URL) => Object.keys(AT_MYNTRA).find((s) => u.host === "www.myntra.com" && u.searchParams.get("f") === `Brand:${AT_MYNTRA[s]!.join(",")}`);
const storeOf = (u: URL) => brandOf(u) ?? STORE_HOSTS[u.host] ?? READ_STORES.find((s) => s === `shopify:${u.host}`);

/** What every request must be: to a store Ambara reads, saying who it is and nothing that passes for a browser,
 *  and never on a path robots.txt keeps bots from. */
function allowed(a: ShopAsk) {
  const u = new URL(a.url), store = storeOf(u), headers = sentHeaders(a);
  assert.ok(store, `only stores Ambara reads: ${u}`);
  assert.equal(u.protocol, "https:");
  assert.equal(headers["User-Agent"], SHOP_AGENT, `${u}`);
  assert.deepEqual(Object.keys(headers).map((k) => k.toLowerCase()).filter((k) => !["user-agent", "accept", "content-type", "x-fr-clientid"].includes(k)), [], `no other headers: ${u}`);
  if (store === "flipkart") {
    assert.ok(u.pathname.startsWith("/q/"), "never /search");
    assert.equal(u.search, "", "no paging, sorting or price facets");
  } else if (store === "zara") {
    assert.match(u.pathname, /^\/in\/en\/(categories|category\/\d+\/products)$/, "never the search API");
    assert.deepEqual([...u.searchParams], [["ajax", "true"]]);
  } else if (store === "uniqlo") {
    assert.ok(!u.searchParams.has("priceRanges"));
    assert.equal(headers["x-fr-clientid"], "uq.in.web-spa");
  } else if (servedBy(store) === "myntra") {
    assert.ok(!u.pathname.startsWith("/gateway"));
  }
}

/** A fake network that answers like the recorded stores, unless the case says otherwise; it remembers every request. */
const stores = (asked: ShopAsk[], answers: Record<string, C>) => async (a: ShopAsk) => {
  asked.push(a);
  const u = new URL(a.url), store = storeOf(u);
  if (!store) return { status: 404, body: "" };
  const x = answers[store];
  const body = !x ? read(fixtures[store === "zara" && u.pathname.endsWith("/categories") ? "zara-categories" : servedBy(store)]!) : bodyOf(x);
  return { status: (x?.status as number | undefined) ?? 200, body };
};
const said = (a: StoreAnswer) => (a.outcome === "found" ? `found ${a.products.length}` : a.outcome);
const method = (a: ShopAsk) => (a.body == null ? "GET" : "POST");

// each store: the request as sent, and its recorded answer as products
for (const c of section("stores")) {
  const store = c.store as string, w = want(c.want), ask = askFor(store, w, zaraList);
  assert.deepEqual(plain(ask && askJson(ask)), c.ask, nameOf(c));
  if (ask) allowed(ask);
  let found: unknown;
  try {
    found = plain(readResults(store, bodyOf(c), w));
  } catch {
    found = "unreadable";
  }
  assert.deepEqual(found, c.products, nameOf(c));
  if (Array.isArray(found)) {
    for (const p of found as Product[]) {
      assert.ok(p.url.startsWith("https://"), nameOf(c));
      if (p.image != null) assert.ok(p.image.startsWith("https://"), `pictures by https only, ${nameOf(c)}`);
      if (w.maxPrice != null) assert.ok(p.price <= w.maxPrice, nameOf(c));
      if (w.minPrice != null) assert.ok(p.price >= w.minPrice, nameOf(c));
      if (store === "uniqlo") assert.equal(p.sizesInStock, false, "Uniqlo shows sizes offered, not stock");
    }
  }
}

// Zara: the one category that fits best, from its weekly list
for (const c of section("zaraCategories")) {
  const id = zaraCategoryFor(want(c.want), zaraList), cat = zaraList.find((x) => x.id === id);
  assert.equal(cat ? `${cat.id} ${cat.section} > ${cat.parent} > ${cat.name}` : null, c.category, JSON.stringify(c.want));
}
assert.throws(() => readZaraCategories('{"categories": []}'), "an empty list is no list");

// refusals: 403, 429, 430, or a page where the answer should be
for (const c of section("refusals")) assert.equal(isRefusal(c.store as string, c.status as number, bodyOf(c)), c.refused, nameOf(c));

// searches against a fake network: who is asked, what each says, who is kept away
for (const c of section("runs")) {
  const asked: ShopAsk[] = [];
  const data = decodeShop(c.data == null ? null : JSON.stringify(c.data));
  if (typeof c.zaraListAt === "string") data.zara = { at: at(c.zaraListAt), list: readZaraCategories(read(fixtures["zara-categories"]!)) };
  let saves = 0;
  const engine = new ShopEngine(data, { send: stores(asked, (c.answers ?? {}) as Record<string, C>), now: () => now, save: async () => { saves++; } });
  const w = want(c.want), on = c.on as string[] | undefined;
  const answers: Record<string, string>[] = [];
  for (let i = 0; i < ((c.searches as number | undefined) ?? 1); i++) {
    const before = asked.length;
    answers.push(Object.fromEntries((await engine.search(w, on)).map((a) => [a.store, said(a)])));
    const hosts = asked.slice(before).map((a) => storeOf(new URL(a.url)));
    assert.equal(new Set(hosts).size, hosts.length, `one request per store per search: ${nameOf(c)}`);
  }
  asked.forEach(allowed);
  for (const s of storesFor(w, on)) assert.ok(s in answers[0]!, `every store searched answers: ${nameOf(c)}`);
  for (const s of LINK_STORES) assert.ok(!(s in answers[0]!), `tier C is never searched: ${nameOf(c)}`);
  const refused = answers.flatMap(Object.values).filter((v) => v === "refused").length;
  assert.ok(saves >= refused, `every refusal is saved: ${nameOf(c)}`);
  assert.deepEqual(plain({
    asked: asked.map((a) => `${method(a)} ${a.url}`).sort(),
    answers,
    blockedUntil: JSON.parse(encodeShop(data)).blockedUntil,
    zaraCategories: data.zara?.list.length ?? null,
  }), c.expect, nameOf(c));
}

// a refusal is saved before the answer comes back, and still keeps the store away after a restart
{
  const asked: ShopAsk[] = [];
  let disk: string | undefined;
  const save = async (d: Parameters<typeof encodeShop>[0]) => { await new Promise((r) => setTimeout(r, 5)); disk = encodeShop(d); };
  const send = stores(asked, { hm: { status: 403, body: "" } });
  const w = makeWant({ id: "w", words: "linen shirt", stores: ["hm"] });
  const first = new ShopEngine(decodeShop(disk), { send, now: () => now, save });
  assert.equal((await first.searchStore("hm", w)).outcome, "refused");
  assert.deepEqual(JSON.parse(disk!).blockedUntil, { hm: "2026-12-02T00:00:00.000" }, "the answer is only handed back once it is saved");
  const restarted = new ShopEngine(decodeShop(disk), { send, now: () => new Date(now.getTime() + 13 * 3600_000), save });
  assert.equal((await restarted.searchStore("hm", w)).outcome, "blocked", "23:00 the same day");
  assert.equal(asked.length, 1, "never asked again that day, with these headers or any others");
  const tomorrow = new ShopEngine(decodeShop(disk), { send, now: () => new Date(2026, 11, 2, 0, 1), save });
  assert.equal((await tomorrow.searchStore("hm", w)).outcome, "refused", "tried again after midnight");
  assert.equal(asked.length, 2);
  // 12 s (here 20 ms) without an answer is a failure, not a refusal
  const slow = new ShopEngine(decodeShop(null), { send: () => new Promise(() => {}), now: () => now, save, timeoutMs: 20 });
  assert.equal((await slow.searchStore("hm", w)).outcome, "failed");
  assert.deepEqual(slow.data.blockedUntil, {});
}

// one search at a time per store: two at once can't ask a store that just said no to the first (shop_test.dart)
{
  const asked: ShopAsk[] = [];
  let answerNow = () => {};
  const held = new Promise<void>((r) => { answerNow = r; });
  const engine = new ShopEngine(decodeShop(null), { now: () => now, send: async (a) => { asked.push(a); await held; return { status: 403, body: "" }; } });
  const w = makeWant({ id: "w", words: "linen shirt", stores: ["hm"] });
  const both = Promise.all([engine.searchStore("hm", w), engine.searchStore("hm", w)]);
  await new Promise((r) => setTimeout(r, 5));
  assert.equal(asked.length, 1, "the second search waits for the first");
  answerNow();
  assert.deepEqual((await both).map((a) => a.outcome), ["refused", "blocked"]);
  assert.equal(asked.length, 1, "and then has nothing to ask");
}

// the brands at Myntra: one switch and one no with Myntra, one after another there, each find once; never in a re-check
{
  const asked: ShopAsk[] = [], page = read(fixtures.myntra!), names = AT_MYNTRA.bewakoof!;
  const w = makeWant({ id: "w", words: "linen shirt", stores: ["myntra", "bewakoof", "nike", "amazon"], lastChecked: new Date(now.getTime() - 7 * 3600_000), count: 99 });
  assert.deepEqual([storesFor(w), storesFor(w, ["hm"]), storesFor({ ...w, words: "watch" })], [["myntra", "bewakoof", "nike"], [], ["myntra"]]);
  const all = readResults("myntra", page, w), theirs = readResults("bewakoof", page, w);
  assert.ok(theirs.length && theirs.length < all.length && theirs.every((p) => p.store === "bewakoof" && names.includes(p.brand!)), "only the brand's own");
  const each = once([...all, ...theirs]);
  assert.deepEqual([each.length, new Set(each.map(keyOf)).size, each.filter((p) => p.store === "bewakoof").length], [all.length, all.length, theirs.length]);
  let under = 0, most = 0;
  const open = new ShopEngine(decodeShop(null), { now: () => now, send: async (a) => { asked.push(a); most = Math.max(most, ++under); await new Promise((r) => setTimeout(r, 2)); under--; return { status: 200, body: page }; } });
  await recheck([w], { search: (x) => open.search(x), tried: new Map(), now: () => now, put: async (x) => assert.equal(x.count, 99, "the last search's count at least") });
  assert.deepEqual(asked.map((a) => storeOf(new URL(a.url))), ["myntra"]);
  await open.search(w);
  assert.deepEqual([asked.slice(1).map((a) => storeOf(new URL(a.url))), most], [["myntra", "bewakoof", "nike"], 1]);
  const no = new ShopEngine(decodeShop(null), { now: () => now, send: async (a) => { asked.push(a); return { status: 429, body: "" }; } });
  assert.deepEqual((await no.search(w)).map((a) => a.outcome), ["refused", "blocked", "blocked"]);
  assert.deepEqual([asked.length, Object.keys(no.data.blockedUntil)], [5, ["myntra"]]);
  // a want from before they could be picked has them all; one the owner has since picked stores for keeps its own
  const had = (stores: string[], lastChecked?: string) => wantFromJson({ id: "w", words: "x", stores, lastChecked })!.stores.length;
  assert.deepEqual([had(["myntra"], "2026-12-02T18:00:00"), had(["hm"], "2026-12-02T18:00:00"), had(["myntra", "nike"], "2026-12-02T18:00:00"), had(["myntra"], "2026-12-05T18:00:00"), had(["myntra"])], [1 + Object.keys(AT_MYNTRA).length + LINK_STORES.length, 1, 2, 1, 1]);
}

// a page that moved is followed on the same host only, by https, and never to a search page
{
  const from = new URL("https://www.myntra.com/linen-shirt?rawQuery=linen%20shirt");
  assert.equal(movedTo(from, "/linen-shirts")?.href, "https://www.myntra.com/linen-shirts");
  for (const to of ["http://www.myntra.com/linen-shirts", "https://m.myntra.com/linen-shirts", "https://www.google.com/", "/search?q=linen", "https://www.myntra.com/in/search/", "http://["]) {
    assert.equal(movedTo(from, to), undefined, to);
  }
}

// the site's route: only this PC, only this site's own pages, only the stores in web/shop-stores.json. Nothing here
// reaches a store: each is turned away before anything is sent.
{
  const ask = (host: string, query: string, headers: Record<string, string> = {}) => GET(new Request(`http://localhost/api/shop?${query}`, { headers: { host, ...headers } }));
  for (const host of ["192.168.1.5:3017", "evil.example", "localhost.evil.example", "localhost:3017@evil.example", "0.0.0.0:3017", ""]) {
    assert.equal((await ask(host, "store=amazon&words=shirt")).status, 403, `refused: ${host || "no host"}`);
  }
  for (const site of ["cross-site", "same-site"]) assert.equal((await ask("localhost:3017", "store=amazon&words=shirt", { "sec-fetch-site": site })).status, 403, site);
  assert.equal((await ask("localhost:3017", "store=amazon&words=%20")).status, 400, "nothing to look for");
  for (const host of ["localhost:3017", "127.0.0.1:3017", "[::1]:3017"]) {
    for (const store of [...LINK_STORES, "shopify:evil.example", "https://evil.example", ""]) {
      const res = await ask(host, `store=${encodeURIComponent(store)}&words=shirt&on=${encodeURIComponent(store)}`, { "sec-fetch-site": "same-origin" });
      assert.deepEqual([res.status, ((await res.json()) as C).outcome], [200, "off"], `never asked: ${store || "no store"}`);
    }
  }
}

// wants are kept newest first, and deleted
{
  let disk = "";
  const shop = new ShopEngine(decodeShop(null), { send: () => assert.fail("no requests"), now: () => now, save: async (d) => { disk = encodeShop(d); } });
  await shop.keep(makeWant({ id: "a", words: "linen shirt", maxPrice: 1500, size: "M", forWhom: "men" }));
  await shop.keep(makeWant({ id: "b", words: "rain boots", stores: ["myntra", "amazon"] }));
  await shop.keep(checked(shop.data.wants.at(-1)!, 7, now));
  let back = decodeShop(disk);
  assert.deepEqual(back.wants.map((w) => w.id), ["a", "b"]);
  assert.equal(back.wants[0]!.count, 7);
  assert.equal(back.wants[0]!.lastChecked?.getTime(), now.getTime());
  assert.equal(back.wants[0]!.size, "M");
  assert.deepEqual(new Set(back.wants[1]!.stores), new Set(["myntra", "amazon"]));
  assert.ok(!disk.includes('price"'), "no prices saved, only the limit");
  await shop.drop("a");
  back = decodeShop(disk);
  assert.deepEqual(back.wants.map((w) => w.id), ["b"]);
}

// 2 Dec 2026: a list that read as empty was written back empty, and the owner's want was gone
{
  const a = makeWant({ id: "a", words: "linen shirt" }), b = makeWant({ id: "b", words: "rain boots" });
  const one = editWants(undefined, (all) => [a, ...all]), two = editWants(one, (all) => [b, ...all]);
  assert.deepEqual(decodeShop(two).wants.map((w) => w.id), ["b", "a"]);
  assert.throws(() => editWants(two.slice(0, 40), (all) => [b, ...all]), "nothing is written when the list can't be read");
  assert.throws(() => editWants(two, () => [b]), "nor when a want would be lost");
  assert.throws(() => editWants('{"wants": [{"id": "a"}, {"id": "b", "words": "x"}]}', (all) => all), "nor one that doesn't read as a want");
  assert.throws(() => editWants('{"wants": [{"id": "a"}, {"id": "b", "words": "x"}]}', (all) => [a, ...all]), "nor when the new one would hide it");
  assert.deepEqual(decodeShop(editWants(two, (all) => all.filter((w) => w.id !== "a"), 1)).wants.map((w) => w.id), ["b"], "only the owner's delete");
  const unread = new ShopEngine(unreadShop(now), { send: () => assert.fail("no requests"), now: () => now });
  assert.deepEqual([...new Set((await unread.search(a)).map((x) => x.outcome))], ["blocked"], "who said no isn't known: no store is asked that day");
}

// wants.json: what a messy, broken or missing file reads as
for (const c of section("files")) {
  let reads: unknown = "unreadable";
  try { reads = JSON.parse(encodeShop(decodeShop(c.text as string | null))); } catch { /* as it should */ }
  assert.deepEqual(reads, c.reads, nameOf(c));
}

// prices, sizes, the cart links and the order of the finds
assert.deepEqual([SIZES, COD, SORTS], [cases.sizeLists, cases.cod, cases.sorts]);
for (const c of section("prices")) assert.equal(priceLine(want(c.want)), c.line);
for (const c of section("sizeGroups")) assert.equal(sizeGroup(c.words as string), c.group, c.words as string);
for (const c of section("fits")) assert.equal(fitsSize(c.has as string, c.size as string), c.fits, `${c.has} for ${c.size}`);
const finds = section("finds") as unknown as Product[];
const byChest: Product = { store: "myntra", id: "n", name: "Shirt", url: "https://example.com/n", price: 999, sizes: ["38", "40", "42", "44", "46"] };
for (const c of section("mine")) {
  const p = [...finds, byChest].find((x) => x.id === c.find)!;
  assert.deepEqual([mySizes(p, want(c.want)), inSize(p, want(c.want))], [c.mine, c.in], JSON.stringify(c));
}
const zara: Product = { store: "zara", id: "z", name: "Shirt", url: "https://example.com/z", price: 999, sizes: [] };
assert.deepEqual([noSizes(zara), inSize(zara, makeWant({ id: "w", words: "x", size: "M" })), inSize(zara, makeWant({ id: "w", words: "x" }))], [true, false, true]);
const shirts = read(fixtures[READ_STORES[0]!]!), anyShirt = makeWant({ id: "w", words: "shirt" });
assert.ok(readResults(READ_STORES[0]!, shirts, anyShirt).length);
assert.deepEqual(readResults(READ_STORES[0]!, shirts.replace(/"availableForSale":\s*true/g, '"availableForSale": false'), anyShirt), [], "sold out: nothing to buy");
for (const [named, carts] of [["Size", 3], ["Trunk", 0]] as const) {
  const set = readResults(READ_STORES[0]!, read("shop_fixtures/rarerabbit_cart.json").replaceAll('"name":"Size"', `"name":"${named}"`), anyShirt);
  assert.deepEqual([set.length, set.filter((p) => p.buy).length], [3, carts], "a choice that isn't called Size: nothing goes in the cart unasked");
}
for (const c of section("carts")) {
  const p = finds.find((x) => x.id === c.find)!, links = [false, true].map((n) => cartLink(p, c.size as string, n) ?? null);
  assert.deepEqual(links, c.links, `${c.find} ${c.size}`);
  for (const l of links) if (l) assert.equal(`shopify:${new URL(l).host}`, p.store, "the shop's own page, nowhere else");
}
assert.ok(sameAsk(makeWant({ id: "a", words: "Blue  jeans ", count: 4, lastChecked: now }), makeWant({ id: "b", words: "blue jeans" })));
assert.ok(!sameAsk(makeWant({ id: "a", words: "blue jeans", maxPrice: 900 }), makeWant({ id: "b", words: "blue jeans" })));
for (const c of section("kept")) {
  const p = finds.find((x) => x.id === c.find)!, t = at(c.at as string), old = aged(p, t);
  assert.equal(isFresh(t, now), c.fresh, JSON.stringify(c));
  assert.deepEqual(plain([old.price, old.mrp, old.sizes, !!old.sizesInStock, old.buy ?? {}]), c.left, JSON.stringify(c));
  assert.equal(priceSeen(old, now), c.line, JSON.stringify(c));
  assert.equal(sift([old, finds.find((x) => x.id === "c")!], makeWant({ id: "w", words: "shirt" }), { sort: "low" })[0]!.id, old.price ? "d" : "c", "no price: last");
}
for (const c of section("sifts")) assert.deepEqual(sift(finds, want(c.want), c.by as Sift, (p) => "defabc".indexOf(p.id)).map((p) => p.id), c.order, JSON.stringify(c.by));

// store links: the store's own search page, the price where its link takes it
for (const c of section("links")) {
  const url = storeLink(c.store as string, want(c.want));
  assert.equal(new URL(url).protocol, "https:");
  assert.equal(url, c.url, nameOf(c));
}
for (const s of [...READ_STORES, ...LINK_STORES]) {
  assert.ok(STORE_NAMES[s], s);
  assert.notEqual(new URL(storeLink(s, makeWant({ id: "x", words: "shirt" }))).host, "www.google.com", `every store has its own link: ${s}`);
}
for (const c of section("asks")) assert.deepEqual(storesFor(want(c.want)), c.stores, JSON.stringify(c.want));
for (const c of section("alsoLookOn")) assert.deepEqual(alsoLookOn(want(c.want), c.on as string[] | undefined), c.stores, JSON.stringify(c.want));

// closet match: the look of built-in pieces, own pieces and store products
const closet = startingCloset() as Record<string, Piece[]>;
for (const p of section("pieces")) {
  const { slot, ...piece } = p as C & { slot: string };
  closet[slot]!.push(piece as Piece);
}
const looks = Object.fromEntries(Object.values(closet).flat().map((g) => [g.id, readLook(g)]));
assert.deepEqual(looks, cases.builtInLooks, "the look of every piece");
for (const [slot, pieces] of Object.entries(startingCloset())) {
  for (const g of pieces) {
    const l = readLook(g);
    assert.ok(l.type, `every built-in piece reads as a type: ${g.id}`);
    assert.ok(l.colour, `and a colour: ${g.id}`);
    assert.equal(slotOf(l.type), slot, `in its own place: ${g.id}`);
  }
}
assert.deepEqual(readLook("not a piece"), { type: null, colour: null, pattern: null });
for (const c of section("matches")) {
  const p = c.product as Product, goes = goesWith(p, closet);
  assert.ok(!goes.some((g) => slotOf(readLook(g).type) === slotOf(readLook(p).type)), "only the other places");
  assert.deepEqual(readLook(p), c.look, p.name);
  assert.deepEqual(goes.map((g) => g.id), c.goesWith, p.name);
  assert.equal(alreadyOwn(p, closet)?.id ?? null, c.alreadyOwn, p.name);
}

// the PC's switches file: only stores Ambara reads (the route takes READ_STORES ∩ this list, never the request's word)
const pcStores = JSON.parse(readFileSync(new URL("../shop-stores.json", import.meta.url), "utf8")) as { on: string[] };
assert.deepEqual(pcStores.on.filter((s) => !READ_STORES.includes(s)), [], "web/shop-stores.json lists only stores Ambara reads");

const n = (k: string) => section(k).length;
console.log(`${n("stores")} store answers, ${n("refusals")} refusals, ${n("runs")} searches, ${n("links")} links and ${n("matches")} closet matches agree with the app.`);
