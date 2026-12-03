// "Ask ChatGPT which one to buy": what is told of the closet and the finds (the same checks as app/test/chatgpt_test.dart), and the
// site's /api/suggest and /api/chatgpt with a pretend backend in fetch's place (the real one's own rules: cargo test). Nobody is asked.
import assert from "node:assert/strict";
import { makeWant, type Product } from "../components/closet/shop.ts";
import type { Piece } from "../components/closet/stylist.ts";
import { briefFor, dayWords, wearable } from "../components/closet/suggest.ts";
import type { DayWeather } from "../components/closet/weather.ts";
import { POST as SIGN } from "../app/api/chatgpt/route.ts";
import { POST } from "../app/api/suggest/route.ts";

const g = (id: string, name: string, status = "available"): Piece => ({ id, name, status });
const closet = {
  "tees-shirts": [g("t1", "White linen shirt"), g("t2", "Navy tee", "washing"), g("t3", "Grey puffer jacket")],
  shoes: [g("f1", "Brown suede loafers"), g("f2", "White sneakers")],
};
const day = (d: Partial<DayWeather>): DayWeather => ({ date: "", code: 0, hi: 34, lo: 26, feelsHi: 36, feelsLo: 27, rainChance: 0, wind: 0, ...d });
const rain = day({ code: 63, hi: 30, lo: 25, feelsHi: 32, feelsLo: 25, rainChance: 80 });
const ids = (d: DayWeather | null) => wearable(closet, d).map((p) => p.id);
assert.deepEqual(ids(null), ["t1", "t3", "f1", "f2"], "not what is in the wash");
assert.deepEqual(ids(day({})), ["t1", "f1", "f2"], "no puffer at 34°");
assert.deepEqual(ids(rain), ["f2"], "linen and suede stay in");
assert.equal(dayWords(rain), "30° / 25°, rain 80%");
assert.equal(wearable({ socks: Array.from({ length: 200 }, (_, i) => g(`s${i}`, "Socks")) }, null).length, 150);

const find = (id: string, price: number): Product => ({ store: "myntra", id, name: `Shirt ${id}`, price, url: `https://www.myntra.com/${id}`, sizes: [], image: "https://assets.myntassets.com/a.jpg" }) as unknown as Product;
const want = makeWant({ id: "w", words: "white shirt", maxPrice: 1500, size: "M", stores: ["myntra"] });
const made = briefFor(want, [find("0", 0), ...Array.from({ length: 25 }, (_, i) => find(String(i + 1), 100 + i))], closet, rain);
assert.deepEqual([made.finds.length, made.finds[0]!.id, made.brief.finds.length], [20, "1", 20], "one without a price isn't asked about");
assert.ok(!JSON.stringify(made.brief).match(/https?:|\.jpg/), "no links and no pictures");

// the route: only this PC's own pages, the two requests as they came, the backend's words and status back
const posted: [string, unknown][] = [];
let says = () => Response.json({ text: "Hello" });
globalThis.fetch = (async (to: string, o: RequestInit) => {
  posted.push([to, JSON.parse(String(o.body))]);
  return says();
}) as typeof fetch;
const ask = async (body: unknown, headers: Record<string, string> = {}, to = POST) => {
  const res = await to(new Request("http://localhost/api/suggest", { method: "POST", headers: { host: "localhost:3017", ...headers }, body: typeof body === "string" ? body : JSON.stringify(body) }));
  return [res.status, await res.json()];
};
for (const headers of [{ host: "192.168.1.5:3017" }, { host: "evil.example" }, { "sec-fetch-site": "cross-site" }]) assert.equal((await ask({ brief: made.brief }, headers as Record<string, string>))[0], 403, JSON.stringify(headers));
for (const body of ["", "{", "null", {}, { brief: "x" }, { text: "send this" }]) assert.equal((await ask(body))[0], 400, JSON.stringify(body));
assert.equal((await ask({ brief: { want: "x".repeat(200_000) } }))[0], 413);
assert.equal(posted.length, 0, "nothing went on for any of these");

const sent = JSON.parse(JSON.stringify(made.brief)) as unknown;
assert.deepEqual(await ask({ brief: made.brief }), [200, { text: "Hello" }]);
says = () => Response.json({ error: "You’ve used up your ChatGPT limit.", usage: true }, { status: 502 });
assert.deepEqual(await ask({ brief: made.brief, text: "Hello" }), [502, { error: "You’ve used up your ChatGPT limit.", usage: true }]);
assert.deepEqual(posted, [["http://127.0.0.1:8787/suggest/draft", sent], ["http://127.0.0.1:8787/suggest/ask", { brief: sent, text: "Hello" }]]);
says = () => new Response("Failed to deserialize", { status: 422 });
assert.deepEqual(await ask({ brief: {} }), [422, { error: "That couldn’t be read." }]);

// the sign-in: one word goes on, and only from this PC's own pages
posted.length = 0;
for (const headers of [{ host: "192.168.1.5:3017" }, { "sec-fetch-site": "cross-site" }]) assert.equal((await ask({ do: "out" }, headers as Record<string, string>, SIGN))[0], 403);
for (const body of ["", "{", "null", {}, { do: 1 }, { do: "x".repeat(200) }]) assert.equal((await ask(body, {}, SIGN))[0], 400, JSON.stringify(body));
assert.equal(posted.length, 0);
says = () => Response.json({ on: false, busy: true, url: "https://auth.openai.com/x" });
assert.deepEqual(await ask({ do: "start", more: 1 }, {}, SIGN), [200, { on: false, busy: true, url: "https://auth.openai.com/x" }]);
assert.deepEqual(posted, [["http://127.0.0.1:8787/chatgpt", { do: "start" }]]);
console.log("suggest: ok");
