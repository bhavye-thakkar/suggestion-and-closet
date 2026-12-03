// The copy on Vercel (app/api/hosted.ts, ADR-65): who may ask, what goes to the backend, and a no kept by the browser. A
// pretend backend in fetch's place; nothing here reaches a store or the real one.
import assert from "node:assert/strict";

type C = Record<string, unknown>;
const key = "k".repeat(40), AT = "https://backend.example";
const env = (e: Record<string, string>) => {
  for (const k of ["VERCEL", "AMBARA_BACKEND", "AMBARA_KEY"]) delete process.env[k];
  Object.assign(process.env, e);
};
const all = { VERCEL: "1", AMBARA_BACKEND: `${AT}/ `, AMBARA_KEY: `${key}\n` };
env(all); // before the routes load, as on Vercel
const [awake, shop, link, suggest, chatgpt] = await Promise.all(["awake", "shop", "link", "suggest", "chatgpt"].map((r) => import(`../app/api/${r}/route.ts`)));
const SITE = "my-site.example";
const req = (path: string, { body, ...headers }: Record<string, string | object | undefined> = {}) =>
  new Request(`https://${SITE}${path}`, { method: body ? "POST" : "GET", body: body && JSON.stringify(body), headers: { host: SITE, "sec-fetch-site": "same-origin", ...(headers as Record<string, string>) } });
const said = async (res: Response) => [res.status, (await res.json()) as C] as const;

let posted: [string, string | null, C][] = [], says: C = { outcome: "answered", status: 200, body: "{}" }, sleepy = 0, woken = 0, theirs = key;
globalThis.fetch = (async (to: string, o: RequestInit) => {
  if (to === `${AT}/health`) return new Response(sleepy-- > 0 ? "<html>Starting…</html>" : "ok");
  if (to === `${AT}/awake`) return woken++, new Response(null, { status: new Headers(o.headers).get("authorization") === `Bearer ${theirs}` ? 404 : 403 });
  posted.push([to, new Headers(o.headers).get("authorization"), JSON.parse(String(o.body)) as C]);
  return Response.json(says);
}) as typeof fetch;
const search = (store: string, headers = {}) => shop.GET(req(`/api/shop?store=${store}&words=shirt`, headers)) as Promise<Response>;

// one setting missing or too short, or not on Vercel: it stays closed, whatever a request says of itself
for (const e of [{}, { VERCEL: "1" }, { ...all, VERCEL: "" }, { ...all, AMBARA_KEY: "short" }, { ...all, AMBARA_BACKEND: "http://backend.example" }, { ...all, AMBARA_BACKEND: "https://me@backend.example" }] as Record<string, string>[]) {
  env(e);
  assert.deepEqual(await said(await awake.GET(req("/api/awake"))), [200, { ready: false, problem: "settings" }], JSON.stringify(e));
  for (const host of [SITE, ...(e.VERCEL ? ["localhost", "127.0.0.1:3017"] : [])]) assert.equal((await search("hm", { host })).status, 403, host);
}
env(all);
assert.deepEqual([woken, posted.length], [0, 0], "nothing was sent for any of these");

// opening the site wakes the backend, for its own pages only
assert.deepEqual(await said(await awake.GET(req("/api/awake", { "sec-fetch-site": "cross-site" }))), [200, { ready: true }]);
assert.equal(woken, 0);
assert.deepEqual(await said(await awake.GET(req("/api/awake"))), [200, { ready: true }]);
assert.equal(woken, 1);
theirs = "another key on Render";
assert.deepEqual(await said(await awake.GET(req("/api/awake"))), [200, { ready: false, problem: "key" }]);

// anyone on the site's own pages: a search goes to the backend with its key, once it is awake; never Zara, nor a store Ambara doesn't ask
assert.equal((await search("hm", { "sec-fetch-site": "cross-site" })).status, 403);
assert.equal(posted.length, 0);
sleepy = 1;
const first = await search("hm");
assert.equal(first.status, 200);
assert.ok(!(await first.text()).includes(key));
assert.deepEqual(posted.map(([to, auth, q]) => [to, auth, q.store]), [[`${AT}/store`, `Bearer ${key}`, "hm"]]);
assert.ok(sleepy < 0, "it waited");
posted = [];
for (const store of ["zara", "amazon", "evil"]) assert.deepEqual(await said(await search(store)), [200, { store, outcome: "off", products: [] }]);
assert.equal(posted.length, 0);

// a no is kept by the browser until midnight in India, also when Vercel and Render have forgotten it
says = { outcome: "answered", status: 403, body: "" };
const refused = await search("myntra"), kept = refused.headers.getSetCookie();
assert.equal(((await refused.json()) as C).outcome, "refused");
assert.equal(kept.length, 1);
const left = Number(/^__Host-no-myntra=1; Path=\/; Max-Age=(\d+); HttpOnly; Secure; SameSite=Strict$/.exec(kept[0]!)?.[1]), india = (Date.now() / 1000 + 19_800) % 86_400;
assert.ok(Math.abs(left - (86_400 - india)) < 60, `until midnight in India: ${left}`);
posted = [];
says = { outcome: "answered", status: 200, body: "{}" };
(globalThis as unknown as { ambaraStores: { data?: unknown } }).ambaraStores.data = undefined;
const again = await search("myntra", { cookie: kept[0]!.split(";")[0]! });
assert.deepEqual([((await again.json()) as C).outcome, again.headers.getSetCookie(), posted.length], ["blocked", [], 0]);
assert.equal((await link.GET(req("/api/link?url=https://www.myntra.com/32364224")) as Response).headers.getSetCookie().length, 1, "told to a browser that doesn't know");
assert.equal(posted.length, 0);

// product links only for the site's own pages, and ChatGPT for nobody there: OpenAI allows its sign-in only on one's own device
assert.equal((await link.GET(req("/api/link?url=https://www.myntra.com/32364224", { "sec-fetch-site": "cross-site" }))).status, 403);
assert.equal((await suggest.POST(req("/api/suggest", { body: { brief: {} }, host: "localhost" }))).status, 403);
assert.equal((await chatgpt.POST(req("/api/chatgpt", { body: { do: "status" }, host: "localhost" }))).status, 403);
console.log("The copy on Vercel: shopping for its own pages, ChatGPT for nobody.");
