// The copy on Vercel (app/api/hosted.ts, ADR-64): the password, who may ask, what goes to the backend, and a no kept by the
// browser. A pretend backend in fetch's place; nothing here reaches a store or the real one.
import assert from "node:assert/strict";

type C = Record<string, unknown>;
const key = "k".repeat(40), password = "a long enough password", AT = "https://backend.example";
const env = (e: Record<string, string>) => {
  for (const k of ["VERCEL", "AMBARA_BACKEND", "AMBARA_KEY", "AMBARA_PASSWORD"]) delete process.env[k];
  Object.assign(process.env, e);
};
const all = { VERCEL: "1", AMBARA_BACKEND: `${AT}/ `, AMBARA_KEY: key, AMBARA_PASSWORD: `${password}\n` };
env(all); // before the routes load, as on Vercel
const [enter, shop, link, suggest, chatgpt] = await Promise.all(["enter", "shop", "link", "suggest", "chatgpt"].map((r) => import(`../app/api/${r}/route.ts`)));
const SITE = "my-site.example";
const req = (path: string, { body, ...headers }: Record<string, string | object | undefined> = {}) =>
  new Request(`https://${SITE}${path}`, { method: body ? "POST" : "GET", body: body && JSON.stringify(body), headers: { host: SITE, "sec-fetch-site": "same-origin", ...(headers as Record<string, string>) } });
const said = async (res: Response) => [res.status, (await res.json()) as C] as const;

let posted: [string, string | null, C][] = [], says: C = { outcome: "answered", status: 200, body: "{}" }, sleepy = 0;
globalThis.fetch = (async (to: string, o: RequestInit) => {
  if (to === `${AT}/health`) return new Response(sleepy-- > 0 ? "<html>Starting…</html>" : "ok");
  posted.push([to, new Headers(o.headers).get("authorization"), JSON.parse(String(o.body)) as C]);
  return Response.json(says);
}) as typeof fetch;
const search = (store: string, cookie?: string, headers = {}) => shop.GET(req(`/api/shop?store=${store}&words=shirt`, { ...(cookie && { cookie }), ...headers })) as Promise<Response>;

// one setting missing or too short, or not on Vercel: it stays closed, whatever a request says of itself
for (const e of [{}, { VERCEL: "1" }, { ...all, VERCEL: "" }, { ...all, AMBARA_KEY: "short" }, { ...all, AMBARA_PASSWORD: "only 15 letters" }, { ...all, AMBARA_BACKEND: "http://backend.example" }, { ...all, AMBARA_BACKEND: "https://me@backend.example" }] as Record<string, string>[]) {
  env(e);
  assert.deepEqual(await said(await enter.GET(req("/api/enter"))), [200, { ready: false, until: 0 }], JSON.stringify(e));
  assert.equal((await enter.POST(req("/api/enter", { body: { password } }))).status, 403);
  for (const host of [SITE, ...(e.VERCEL ? ["localhost", "127.0.0.1:3017"] : [])]) assert.equal((await search("hm", undefined, { host })).status, 403, host);
}
env(all);

// the password, once and for 30 days, in a cookie no script and no other site can use
assert.equal((await search("hm")).status, 403);
for (const body of [{ password: "wrong" }, { password: "" }, { password: 1 }, {}]) {
  const no = await enter.POST(req("/api/enter", { body }));
  assert.deepEqual([no.status, no.headers.get("set-cookie")], [403, null], JSON.stringify(body));
}
assert.equal((await enter.POST(req("/api/enter", { body: { password }, "sec-fetch-site": "cross-site" }))).status, 403);
const yes = (await enter.POST(req("/api/enter", { body: { password } }))) as Response, set = yes.headers.get("set-cookie")!, mine = set.split(";")[0]!;
assert.equal(yes.status, 200);
assert.match(set, /^__Host-ambara=\d+\.[\w-]+; Path=\/; Max-Age=2592000; HttpOnly; Secure; SameSite=Strict$/);
assert.ok(!set.includes(password) && !set.includes(key));
const [, state] = await said(await enter.GET(req("/api/enter", { cookie: mine })));
assert.ok(state.ready === true && Math.abs(Number(state.until) - Date.now() - 30 * 86_400_000) < 60_000);
const [, until, sign] = /=(\d+)\.(.+)/.exec(mine)!;
for (const bad of [`__Host-ambara=${Number(until) + 1}.${sign}`, `__Host-ambara=${until}.`, `__Host-ambara=${until}.${sign!.slice(1)}`, "__Host-ambara=", `x__Host-ambara=${until}.${sign}`]) assert.equal((await search("hm", bad)).status, 403, bad);
for (const [k, v] of [["AMBARA_PASSWORD", "another long password"], ["AMBARA_KEY", "q".repeat(40)]] as const) {
  env({ ...all, [k]: v });
  assert.equal((await search("hm", mine)).status, 403, `${k} changed: out everywhere`);
}
env(all);
const now = Date.now;
Date.now = () => now() + 31 * 86_400_000;
assert.equal((await search("hm", mine)).status, 403, "over");
Date.now = now;
assert.match((await enter.POST(req("/api/enter", { body: { out: true }, cookie: mine }))).headers.get("set-cookie")!, /^__Host-ambara=; .*Max-Age=0;/);

// in: a search goes to the backend with its key, once it is awake; never Zara, nor a store Ambara doesn't ask
assert.equal((await search("hm", mine, { "sec-fetch-site": "cross-site" })).status, 403);
assert.equal(posted.length, 0, "nothing was sent for any of these");
sleepy = 1;
assert.equal((await search("hm", mine)).status, 200);
assert.deepEqual(posted.map(([to, auth, q]) => [to, auth, q.store]), [[`${AT}/store`, `Bearer ${key}`, "hm"]]);
assert.ok(sleepy < 0, "it waited");
posted = [];
for (const store of ["zara", "amazon", "evil"]) assert.deepEqual(await said(await search(store, mine)), [200, { store, outcome: "off", products: [] }]);
assert.equal(posted.length, 0);

// a no is kept by the browser until midnight in India, also when Vercel and Render have forgotten it
says = { outcome: "answered", status: 403, body: "" };
const refused = await search("myntra", mine), kept = refused.headers.getSetCookie();
assert.equal(((await refused.json()) as C).outcome, "refused");
assert.equal(kept.length, 1);
const left = Number(/^__Host-no-myntra=1; Path=\/; Max-Age=(\d+); HttpOnly; Secure; SameSite=Strict$/.exec(kept[0]!)?.[1]), india = (Date.now() / 1000 + 19_800) % 86_400;
assert.ok(Math.abs(left - (86_400 - india)) < 60, `until midnight in India: ${left}`);
posted = [];
says = { outcome: "answered", status: 200, body: "{}" };
(globalThis as unknown as { ambaraStores: { data?: unknown } }).ambaraStores.data = undefined;
const again = await search("myntra", `${mine}; ${kept[0]!.split(";")[0]}`);
assert.deepEqual([((await again.json()) as C).outcome, again.headers.getSetCookie(), posted.length], ["blocked", [], 0]);
assert.equal((await link.GET(req("/api/link?url=https://www.myntra.com/32364224", { cookie: mine })) as Response).headers.getSetCookie().length, 1, "told to a browser that doesn't know");
assert.equal(posted.length, 0);

// product links only for who is in, and ChatGPT for nobody there
assert.equal((await link.GET(req("/api/link?url=https://www.myntra.com/32364224"))).status, 403);
assert.equal((await suggest.POST(req("/api/suggest", { body: { brief: {} }, cookie: mine, host: "localhost" }))).status, 403);
assert.equal((await chatgpt.POST(req("/api/chatgpt", { body: { do: "status" }, cookie: mine, host: "localhost" }))).status, 403);
console.log("The copy on Vercel opens only with the password.");
