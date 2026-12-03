// Product links (components/closet/link.ts) against the app's own cases and recorded pages (app/test/link_cases.json,
// shop_fixtures), the wants' re-check, and the site's /api/link. No store is asked: the route's requests end at a server
// in here.
import assert from "node:assert/strict";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import http from "node:http";
import https from "node:https";
import { syncBuiltinESMExports } from "node:module";
import { tmpdir } from "node:os";
import path from "node:path";
import { PAGE_STORES, addedOn, findLink, fitIn, guessViews, importedFrom, linkJson, linkTo, pictureAt, pictureOf, readLink, readProduct, shotLook, turnView, type Imported, type ShotLook, type View } from "../components/closet/link.ts";
import { RARE_RABBIT, SHOP_AGENT, ShopEngine, checked, decodeShop, encodeShop, keptOut, makeWant, movedTo, nextMidnight, recheck, sentHeaders, type Product, type Send, type ShopAsk, type Want } from "../components/closet/shop.ts";

type C = Record<string, unknown>;
const read = (f: string) => readFileSync(new URL(`../../app/${f}`, import.meta.url), "utf8");
const cases = JSON.parse(read("test/link_cases.json")) as Record<string, C[]>;
const now = new Date(2026, 11, 1, 10);

const RARE = "https://thehouseofrare.com/products/paintt-mens-shirt-green", MYNTRA = "https://www.myntra.com/32364224";
const FLIPKART = "https://www.flipkart.com/houseofcommon-men-solid-casual-black-shirt/p/itm6bdefb3e91ec8?pid=SHTHRJQH4CFYEAJX";

// what a link is, where it goes, and whether it may be asked for
for (const c of cases.find!) assert.equal(findLink(c.text as string | null)?.href ?? null, c.link, String(c.text));
for (const c of cases.links!) {
  const to = linkTo(new URL(c.url as string));
  assert.deepEqual(linkJson(to), c.to, String(c.url));
  if (to.ask) assert.ok(PAGE_STORES.has(to.store!) && !keptOut(new URL(to.ask.url)), `only these are read: ${c.url}`);
  if (to.link) assert.equal(linkTo(new URL(to.link)).key, to.key, `the link a piece keeps is still the same product: ${to.link}`);
}
for (const c of cases.fits!) assert.equal(fitIn(c.text as string | null), c.fit, String(c.text));

// each store's recorded product page as a piece; another product's page is none
for (const c of cases.pages!) {
  let got: Imported | null = null;
  try {
    got = readProduct(linkTo(new URL(c.url as string)), read(c.page as string), c.stock == null ? undefined : read(c.stock as string));
  } catch { /* null */ }
  assert.deepEqual(got, c.got, String(c.url));
}
for (const c of cases.bought!) assert.deepEqual(importedFrom(c.product as Product, c.page as Imported | undefined), c.got);

// which photo is which: a guess, then the owner's taps
for (const c of cases.views!) assert.deepEqual(guessViews(c.shots as ShotLook[]), c.views, String(c.name));
assert.deepEqual(shotLook(null, 4, 4), { face: 0, hair: 0, clothes: 0, wide: 0 });
assert.deepEqual(shotLook(Uint8Array.of(0, 3, 3, 0, 4, 4, 4, 4, 4, 4, 4, 4, 0, 0, 0, 0), 4, 4), { face: 0.125, hair: 0, clothes: 0.5, wide: 2 });
{
  let v: View[] = ["Front", "Back", null];
  for (const [i, next] of [[2, ["Front", "Back", "Side"]], [0, ["Back", null, "Side"]], [0, ["Side", null, null]], [0, [null, null, null]], [1, [null, "Front", null]]] as [number, View[]][]) {
    v = turnView(v, i);
    assert.deepEqual(v, next, `a tap on ${i}`);
  }
}
assert.deepEqual([addedOn({ id: `own-${new Date(2026, 11, 3, 9).getTime().toString(36)}-ab12` }), addedOn({ id: `mine-${new Date(2026, 11, 3).getTime()}000` }), addedOn({ id: "oxford-sky" }), addedOn({ id: "own-1" })], ["3 Dec", "3 Dec", null, null]);

// ---- asking -----------------------------------------------------------------------------------------

type Answer = { status: number; body?: string; bytes?: Uint8Array; to?: string };
const page = (f: string): Answer => ({ status: 200, body: read(`test/shop_fixtures/${f}`) });
/** What the recorded stores answer a product's page with. */
const recorded = (u: URL): Answer =>
  u.host === "thehouseofrare.com" ? page("link_rarerabbit.json") : u.host === "www.myntra.com" ? page("link_myntra.html")
    : u.host === "www.uniqlo.com" ? page(u.pathname.endsWith("/l2s") ? "link_uniqlo_l2s.json" : "link_uniqlo.json")
      : u.host === "www.flipkart.com" ? page("link_flipkart.html") : { status: 404 };

/** An engine on a network that answers with `say` (following moved pages as stores.ts does); every request is checked. */
function engine(asked: string[], say: (u: URL) => Answer, { data = decodeShop(null), saves = [], clock = () => now }: { data?: ReturnType<typeof decodeShop>; saves?: string[]; clock?: () => Date } = {}) {
  const send: Send = async (ask: ShopAsk, _, follow = movedTo) => {
    for (let u = new URL(ask.url); ;) {
      assert.equal(u.protocol, "https:");
      assert.equal(sentHeaders(ask)["User-Agent"], SHOP_AGENT);
      assert.deepEqual(Object.keys(sentHeaders(ask)).map((k) => k.toLowerCase()).filter((k) => !["user-agent", "accept", "x-fr-clientid"].includes(k)), [], u.href);
      assert.ok(!keptOut(u), u.href);
      asked.push(u.href);
      const a = say(u), next = a.to && follow(u, a.to);
      if (!next) return a.to ? Promise.reject(new Error("Sent elsewhere")) : { status: a.status, body: a.body ?? "", bytes: a.bytes };
      if (next === "enough") return { status: a.status, body: "" };
      u = next;
    }
  };
  return new ShopEngine(data, { send, now: clock, save: async (d) => { saves.push(encodeShop(d)); } });
}
const go = (e: ShopEngine, url: string) => readLink(e, new URL(url));

// one request a link (Uniqlo two), as Ambara; every other store none at all
{
  const asked: string[] = [], shop = engine(asked, recorded);
  for (const [url, requests] of [[RARE, 1], [MYNTRA, 1], [FLIPKART, 1], ["https://www.uniqlo.com/in/en/products/E476857-000/00", 2]] as const) {
    asked.length = 0;
    const a = await go(shop, url);
    assert.equal(a.outcome, "found", url);
    assert.ok(a.got!.images.length, url);
    assert.equal(asked.length, requests, url);
  }
  asked.length = 0;
  for (const c of cases.links!) {
    if (linkTo(new URL(c.url as string)).ask) continue;
    const a = await go(shop, c.url as string);
    assert.deepEqual([a.outcome, a.got], [null, null], String(c.url));
  }
  // switched off: not asked; Rare Rabbit has no switch, but Shopping itself has
  const off = engine(asked, recorded, { data: { ...decodeShop(null), on: [] } });
  assert.equal((await go(off, MYNTRA)).outcome, null);
  assert.equal((await go(engine(asked, recorded, { data: { ...decodeShop(null), shopping: false } }), RARE)).outcome, null);
  assert.deepEqual(asked, [], "H&M, Zara, Amazon, search-only shops, unknown stores, switched off: nothing is sent");
  assert.equal((await go(off, RARE)).outcome, "found");
  // a shop that is searched only says so when it said no today: "Bought it" then builds nothing from its find
  const bear = engine(asked, recorded, { data: { ...decodeShop(null), blockedUntil: { "shopify:thebearhouse.com": nextMidnight(now) } } });
  asked.length = 0;
  assert.deepEqual([(await go(bear, "https://thebearhouse.com/products/plosh")).outcome, asked], ["blocked", []]);
}

// a no is on disk first and shuts the store for the day, search and pictures too; a page that is gone is no such no
for (const [status, body] of [[403, ""], [429, ""], [200, "<html>Just a moment...</html>"]] as const) {
  const asked: string[] = [], saves: string[] = [], shop = engine(asked, () => ({ status, body }), { saves });
  const a = await go(shop, MYNTRA);
  assert.deepEqual([a.outcome, a.got], ["refused", null], String(status));
  assert.equal(decodeShop(saves[0]).blockedUntil.myntra?.getTime(), nextMidnight(now).getTime());
  assert.equal((await go(shop, MYNTRA)).outcome, "blocked");
  assert.equal((await shop.searchStore("myntra", makeWant({ id: "w", words: "shirt" }))).outcome, "blocked");
  assert.equal(await pictureOf(shop, "myntra", "https://assets.myntassets.com/a.jpg"), null);
  assert.deepEqual([asked.length, saves.length], [1, 1], "never again that day");
}
for (const status of [404, 410]) {
  const shop = engine([], () => ({ status, body: "Are you a human lost here?" }));
  assert.deepEqual([(await go(shop, MYNTRA)).outcome, shop.blocked("myntra")], ["failed", false], String(status));
}
{
  // a picture that is refused is the store's no as well
  const asked: string[] = [], saves: string[] = [], shop = engine(asked, () => ({ status: 403 }), { saves });
  assert.equal(await pictureOf(shop, "myntra", "https://assets.myntassets.com/a.jpg"), null);
  assert.equal(await pictureOf(shop, "myntra", "https://assets.myntassets.com/b.jpg"), null);
  assert.deepEqual([shop.blocked("myntra"), saves.length, asked.length], [true, 1, 1]);
}
// only from where the store keeps its pictures
for (const [store, url] of [["myntra", "https://evil.example/a.jpg"], ["myntra", "https://myntassets.com.evil.example/a.jpg"], ["myntra", "https://evilmyntassets.com/a.jpg"], ["myntra", "https://u:p@assets.myntassets.com/a.jpg"], ["myntra", "https://assets.myntassets.com:8443/a.jpg"],
  ["myntra", "https://cdn.shopify.com/a.jpg"], ["hm", "https://image.hm.com/a.jpg"], ["shopify:evil.example", "file:///a.jpg"], [RARE_RABBIT, "https://127.0.0.1/a.jpg"], ["", "https://cdn.shopify.com/a.jpg"]] as const) {
  assert.equal(pictureAt(store, url), null, `${store} ${url}`);
}

// a Flipkart short link is followed on Flipkart's own hosts, to a page with its pid
{
  const asked: string[] = [];
  const follow = (moves: Record<string, string>) => {
    asked.length = 0;
    return go(engine(asked, (u) => (moves[u.href] ? { status: 302, to: moves[u.href]! } : recorded(u))), "https://fktr.in/ab12CD");
  };
  const a = await follow({ "https://fktr.in/ab12CD": "https://dl.flipkart.com/s/x", "https://dl.flipkart.com/s/x": `${FLIPKART}&lid=LST1&cmpid=share` });
  assert.ok(a.got?.name);
  assert.equal(a.to.key, "flipkart:SHTHRJQH4CFYEAJX");
  assert.deepEqual(asked, ["https://fktr.in/ab12CD", "https://dl.flipkart.com/s/x", FLIPKART], "the page without the trackers");
  const bare = await follow({ "https://fktr.in/ab12CD": FLIPKART.split("?")[0]! });
  assert.deepEqual([bare.outcome, bare.got, asked.length], [null, null, 1], "no pid: another seller's product");
  for (const away of ["https://evil.example.com/x", "https://www.flipkart.com/search?q=shirt", "http://dl.flipkart.com/s/x", "http://["]) {
    assert.deepEqual([(await follow({ "https://fktr.in/ab12CD": away })).got, asked.length], [null, 1], `not followed: ${away}`);
  }
}

// ---- the wants' re-check ----------------------------------------------------------------------------

// last checked 6 hours ago: searched again; what is new is counted by id, and no price is kept (link_test.dart)
{
  const asked: string[] = [], tried = new Map<string, Date>(), data = decodeShop(null);
  let clock = now, body = page("rarerabbit.json"), news = 0, sent = 0;
  const shop = new ShopEngine(data, { now: () => clock, send: async (a) => { asked.push(a.url); return a.url.includes("myntra") ? { status: 403, body: "" } : { status: body.status, body: body.body ?? "" }; } });
  const w = (id: string, hours: number) => makeWant({ id, words: "linen shirt", stores: [RARE_RABBIT, "myntra"], lastChecked: new Date(now.getTime() - hours * 3600_000), count: 3 });
  let wants: Want[] = [w("old", 6), w("late", 5)];
  const old = () => wants.find((x) => x.id === "old")!;
  const again = () => recheck(wants, { search: (x) => shop.search(x), put: async (x) => { news++; wants = wants.map((y) => (y.id === x.id ? x : y)); }, tried, now: () => clock });

  await again();
  assert.deepEqual([asked.length, news, old().lastChecked], [2, 1, now], "one request a store, for the one want that is 6 hours old");
  assert.deepEqual([old().fresh, old().count], [undefined, old().shown!.length], "the first answer is what the next ones are measured by");
  await again();
  assert.equal(asked.length, 2, "not again within 6 hours");

  // 6 hours on, the same day: one product is new to it; Myntra is left alone
  wants = [{ ...old(), shown: old().shown!.slice(1) }];
  clock = new Date(now.getTime() + 6 * 3600_000);
  await again();
  assert.equal(asked.filter((u) => u.includes("myntra")).length, 1, "it said no today");
  assert.equal(old().fresh!.length, 1, "1 new");
  const text = encodeShop({ ...data, wants });
  assert.ok(!text.includes('price"') && !text.includes("http"), "ids only: no prices, names, links or pictures");
  const back = decodeShop(text).wants[0]!;
  assert.deepEqual([back.shown, back.fresh], [old().shown, old().fresh], "it reads back");
  assert.equal(checked(old(), 5, clock, old().fresh).fresh, undefined, "looked at: nothing is new any more");

  // no store answers: the want stays as it was, and is let be for an hour
  body = { status: 500 };
  clock = new Date(now.getTime() + 13 * 3600_000);
  const before = old();
  sent = asked.length;
  await again();
  clock = new Date(clock.getTime() + 30 * 60_000);
  await again();
  assert.deepEqual([old() === before, asked.length], [true, sent + 1]);
}

// ---- /api/link: the route, its sender and its file ------------------------------------------------------

const dir = mkdtempSync(path.join(tmpdir(), "ambara-link-")), home = process.cwd();
const seen: { was: string; headers: http.IncomingHttpHeaders }[] = [];
let answer: (u: URL) => { status: number; headers?: Record<string, string>; body?: string | Uint8Array } = () => ({ status: 404 });
const server = http.createServer((req, res) => {
  const { "x-was": was, ...headers } = req.headers;
  delete headers.host;
  delete headers.connection;
  seen.push({ was: String(was), headers });
  const a = answer(new URL(String(was)));
  res.writeHead(a.status, a.headers).end(a.body);
});
await new Promise<void>((r) => server.listen(0, "127.0.0.1", r));
// from here on every https request of this process goes to that server, whatever its address
https.request = ((url: URL, o: http.RequestOptions, got: (r: http.IncomingMessage) => void) =>
  http.request({ host: "127.0.0.1", port: (server.address() as { port: number }).port, method: o.method, signal: o.signal, headers: { ...(o.headers as Record<string, string>), "x-was": url.href } }, got)) as typeof https.request;
syncBuiltinESMExports();
try {
  process.chdir(dir); // its own shop-stores.json and .data, not the owner's
  const { GET } = await import("../app/api/link/route.ts");
  const ask = (q: Record<string, string>, headers: Record<string, string> = {}) => GET(new Request(`http://localhost/api/link?${new URLSearchParams(q)}`, { headers: { host: "localhost:3017", ...headers } }));
  const json = async (q: Record<string, string>) => (await (await ask(q)).json()) as C;
  const picture = "https://cdn.shopify.com/s/files/1/a.jpg";

  for (const headers of [{ host: "192.168.1.5:3017" }, { host: "evil.example" }, { "sec-fetch-site": "cross-site" }]) assert.equal((await ask({ url: RARE }, headers)).status, 403, JSON.stringify(headers));
  // no store is allowed here yet: nothing is sent
  assert.equal((await json({ url: RARE })).outcome, "off");
  assert.equal((await ask({ store: RARE_RABBIT, picture })).status, 400);

  writeFileSync("shop-stores.json", JSON.stringify({ on: [RARE_RABBIT, "myntra", "flipkart", "hm"] }));
  for (const url of ["https://evil.example/a", "https://www2.hm.com/en_in/productpage.1234567001.html", "https://thebearhouse.com/products/plosh", "https://www.amazon.in/dp/B0ABCD1234"]) assert.equal((await json({ url })).outcome, null, url);
  for (const q of [{}, { url: "file:///c:/a" }, { store: RARE_RABBIT, picture: "http://127.0.0.1/a.jpg" }, { store: RARE_RABBIT, picture: "https://evil.example/a.jpg" }, { store: "hm", picture: "https://image.hm.com/a.jpg" }, { store: "uniqlo", picture: "https://image.uniqlo.com/a.jpg" }] as Record<string, string>[]) assert.equal((await ask(q)).status, 400, JSON.stringify(q));
  assert.equal(seen.length, 0, "no proxy: nothing was sent for any of these");

  // a product, then its picture, each with Ambara's headers and no others
  answer = (u) => (u.host === "thehouseofrare.com" ? { status: 200, body: read("test/shop_fixtures/link_rarerabbit.json") } : { status: 200, headers: { "content-type": "text/html" }, body: Uint8Array.of(0xff, 0xd8, 0xff) });
  assert.equal(((await json({ url: `${RARE}?utm_source=x` })).got as Imported).colour, "Green");
  const res = await ask({ store: RARE_RABBIT, picture });
  assert.deepEqual([res.headers.get("content-type"), res.headers.get("x-content-type-options"), new Uint8Array(await res.arrayBuffer())], ["image/jpeg", "nosniff", Uint8Array.of(0xff, 0xd8, 0xff)], "its type is what its bytes say");
  assert.deepEqual(seen, [
    { was: `${RARE}.js`, headers: { "user-agent": SHOP_AGENT, accept: "application/json" } },
    { was: `${picture}?height=1024`, headers: { "user-agent": SHOP_AGENT, accept: "image/*" } },
  ]);
  answer = () => ({ status: 200, headers: { "content-type": "image/png" }, body: "<script>alert(1)</script>" });
  assert.equal((await ask({ store: RARE_RABBIT, picture })).status, 502, "a page is no picture, whatever it says it is");

  // a short link through the real sender, and a picture sent off to another host
  answer = (u) => (u.host === "fktr.in" ? { status: 302, headers: { location: `${FLIPKART}&lid=1` } } : u.host === "www.flipkart.com" ? { status: 200, body: read("test/shop_fixtures/link_flipkart.html") } : { status: 302, headers: { location: "https://evil.example/a.jpg" } });
  seen.length = 0;
  assert.equal((await json({ url: "https://fktr.in/ab12CD" })).outcome, "found");
  assert.equal((await ask({ store: RARE_RABBIT, picture })).status, 502);
  assert.deepEqual(seen.map((s) => s.was), ["https://fktr.in/ab12CD", FLIPKART, `${picture}?height=1024`]);

  // a no is in the file before the answer goes back; the search's route knows it too, and nothing more is sent
  answer = () => ({ status: 403 });
  seen.length = 0;
  assert.equal((await json({ url: MYNTRA })).outcome, "refused");
  assert.ok(existsSync(".data/shop-blocks.json") && decodeShop(readFileSync(".data/shop-blocks.json", "utf8")).blockedUntil.myntra);
  const search = await import("../app/api/shop/route.ts");
  // a search goes to the backend (a pretend one in fetch's place; its own rules: cargo test), and a no there is one here too
  const posted: unknown[] = [], real = globalThis.fetch, find = async (store: string) => ((await (await search.GET(new Request(`http://localhost/api/shop?store=${store}&words=shirt`, { headers: { host: "localhost:3017" } }))).json()) as C).outcome;
  let says: C = { outcome: "answered", status: 200, body: "{}" };
  globalThis.fetch = (async (to: string, o: RequestInit) => {
    const q = JSON.parse(String(o.body)) as C;
    posted.push([to, q.store, new URL(String(q.url)).host]);
    return Response.json(says);
  }) as typeof fetch;
  assert.notEqual(await find("hm"), "blocked");
  for (const outcome of ["off", "failed"]) {
    says = { outcome };
    assert.equal(await find("hm"), "failed", outcome);
  }
  says = { outcome: "blocked" };
  assert.deepEqual([await find("hm"), await find("hm")], ["refused", "blocked"]);
  assert.deepEqual(posted, Array(4).fill(["http://127.0.0.1:8787/store", "hm", "api.hm.com"]));
  globalThis.fetch = real;
  assert.equal(((await (await search.GET(new Request("http://localhost/api/shop?store=myntra&words=shirt", { headers: { host: "localhost:3017" } }))).json()) as C).outcome, "blocked");
  assert.equal((await json({ url: MYNTRA })).outcome, "blocked");
  assert.equal(seen.length, 1);

  // the server starts again: no file is no refusals; one that can't be read leaves every store alone today, its text kept
  const blocks = ".data/shop-blocks.json", startAgain = (text?: string) => {
    if (text === undefined) rmSync(blocks);
    else writeFileSync(blocks, text);
    (globalThis as unknown as { ambaraStores: { data?: unknown } }).ambaraStores.data = undefined;
  };
  startAgain();
  assert.equal((await json({ url: MYNTRA })).outcome, "refused");
  assert.equal(seen.length, 2);
  for (const half of ['{"blockedUntil":{"uniq', "null"]) {
    startAgain(half);
    for (const url of [MYNTRA, RARE]) assert.equal((await json({ url })).outcome, "blocked", half);
    assert.equal(await (await ask({ store: RARE_RABBIT, picture })).status, 502);
    assert.equal(readFileSync(`${blocks}.unread`, "utf8"), '{"blockedUntil":{"uniq', "the first such text is kept aside, never written over");
    assert.ok(decodeShop(readFileSync(blocks, "utf8")).blockedUntil[RARE_RABBIT]);
  }
  assert.equal(seen.length, 2, "nothing was sent");
} finally {
  server.close();
  process.chdir(home);
  rmSync(dir, { recursive: true, force: true });
}

console.log(`${cases.find!.length + cases.links!.length} links, ${cases.pages!.length} product pages, ${cases.bought!.length} bought finds and ${cases.views!.length} sets of photos agree with the app.`);
