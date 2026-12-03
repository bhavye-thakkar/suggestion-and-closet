// What /api/shop, /api/link, /api/suggest and /api/chatgpt share: the stores this PC allows, the one engine with its file of refusals, how a request
// is sent, and who may ask. The rules are at the top of shop/route.ts. The Rust backend sends the searches
// (backend/README.md): the one on this PC, or for the copy on Vercel the one on Render (hosted.ts). Product pages and pictures are sent from here, as before it: on 3 Dec 2026 three Shopify shops
// answered its first product page with 429, one of them just after it had answered this sender with 200.
import { spawn } from "node:child_process";
import { existsSync } from "node:fs";
import { constants, copyFile, mkdir, readFile, rename, writeFile } from "node:fs/promises";
import { request } from "node:https";
import path from "node:path";
import zlib from "node:zlib";
import LIST from "../../shop-stores.json" with { type: "json" };
// by its path, not "@/…": scripts/check-shop.mts and check-link.mts run these files in plain node
import { READ_STORES, ShopEngine, decodeShop, encodeShop, movedTo, nextMidnight, sentHeaders, servedBy, unreadShop, type Send, type ShopData } from "../../components/closet/shop.ts";
import { cookie, hosted, setCookie } from "./hosted.ts";

// "until midnight" is the owner's midnight there too (Vercel's clock is on UTC)
if (process.env.VERCEL) process.env.TZ = "Asia/Kolkata";

const STORES_FILE = path.join(process.cwd(), "shop-stores.json");
const DATA_DIR = path.join(process.cwd(), ".data");
const BLOCKS_FILE = path.join(DATA_DIR, "shop-blocks.json");
const MAX_BYTES = 8 * 1024 * 1024;
const BACKEND = "http://127.0.0.1:8787";
const EXE = path.join(process.cwd(), "..", "backend", "target", "debug", "closet-backend.exe");

/** The stores this PC allows, from web/shop-stores.json (unreadable: none); with Myntra, the brands searched there. On
 *  Vercel the same list as it was when built, without Zara: its category list is kept for a week, and nothing is kept there. */
export async function allowed() {
  try {
    const j = (hosted() ? { on: LIST.on.filter((s) => s !== "zara") } : JSON.parse(await readFile(STORES_FILE, "utf8"))) as { on?: unknown };
    return Array.isArray(j.on) ? READ_STORES.filter((s) => (j.on as unknown[]).includes(servedBy(s))) : [];
  } catch {
    return [];
  }
}

// What the stores said, on globalThis: Next may load this file once for each route, and a refusal seen by one must be seen
// by all, each store asked one thing at a time, and the file written one save at a time.
type Shared = { data?: Promise<ShopData>; asking: Map<string, Promise<unknown>>; writes: Promise<unknown>; starting?: Promise<void>; awake?: number };
const server = globalThis as typeof globalThis & { ambaraStores?: Shared };
const shared: Shared = (server.ambaraStores ??= { asking: new Map(), writes: Promise.resolve() });

function save(d: ShopData) {
  if (hosted()) return Promise.resolve(); // no disk there: `noted` gives the browser each no to keep
  const run = shared.writes.then(async () => {
    const text = encodeShop({ ...d, wants: [] }), tmp = `${BLOCKS_FILE}.tmp`;
    await mkdir(DATA_DIR, { recursive: true });
    await writeFile(tmp, text);
    try {
      await rename(tmp, BLOCKS_FILE); // whole, then in place
    } catch {
      await writeFile(BLOCKS_FILE, text); // a virus scan holding the file on Windows
    }
  });
  shared.writes = run.catch(() => {});
  return run;
}

/** One request from here, for a product's page and its pictures, with exactly the headers asked for; a redirect is followed (5 at most) only where `follow` says: the same
 *  host, unless the asker says otherwise. */
const send: Send = (ask, signal, follow = movedTo) =>
  new Promise((ok, no) => {
    const go = (url: URL, hops: number) => {
      const headers: Record<string, string | number> = { ...sentHeaders(ask) };
      if (ask.body != null) headers["Content-Length"] = Buffer.byteLength(ask.body);
      const req = request(url, { method: ask.body == null ? "GET" : "POST", headers, signal }, (res) => {
        const status = res.statusCode ?? 0, to = res.headers.location;
        if (ask.body == null && to && status >= 301 && status <= 308 && hops < 5) {
          res.resume();
          let next: ReturnType<typeof follow>;
          try {
            next = follow(url, to);
          } catch { /* not an address */ }
          if (next === "enough") return ok({ status, body: "" });
          return next ? go(next, hops + 1) : no(new Error(`Sent elsewhere: ${to}`));
        }
        const chunks: Buffer[] = [];
        let size = 0;
        res.on("data", (c: Buffer) => {
          size += c.length;
          if (size > MAX_BYTES) res.destroy(new Error("Too big"));
          else chunks.push(c);
        });
        res.on("error", no);
        res.on("end", () => {
          try {
            // nothing asks for compression, but a store may send it anyway
            const raw = Buffer.concat(chunks), enc = res.headers["content-encoding"];
            const bytes = enc === "gzip" ? zlib.gunzipSync(raw) : enc === "br" ? zlib.brotliDecompressSync(raw) : enc === "deflate" ? zlib.inflateSync(raw) : raw;
            ok({ status, body: bytes.toString("utf8"), bytes });
          } catch (e) {
            no(e);
          }
        });
      });
      req.on("error", no);
      req.end(ask.body);
    };
    go(new URL(ask.url), 0);
  });

/** The Rust backend, started when it isn't running yet. It answers only this PC and stays on until the PC is off
 *  (to rebuild it: taskkill /f /im closet-backend.exe). On Vercel: the one on Render, with its key. */
export async function backend(where: string, ask: object, signal: AbortSignal) {
  const h = hosted(), key = h && { Authorization: `Bearer ${h.key}` };
  const post = () => fetch((h?.at ?? BACKEND) + where, { method: "POST", headers: { "Content-Type": "application/json", ...key }, body: JSON.stringify(ask), signal, cache: "no-store", redirect: "error" });
  try {
    return await post();
  } catch (e) {
    if (h) throw e;
    // only when nothing is there: a request that got through may have been passed on, and isn't sent twice
    if (signal.aborted || ((e as Error).cause as NodeJS.ErrnoException | undefined)?.code !== "ECONNREFUSED") throw e;
    await (shared.starting ??= start().finally(() => { shared.starting = undefined; }));
    return post();
  }
}
async function start() {
  if (!existsSync(EXE)) return console.error(`No store can be asked: the backend isn't built (backend/README.md): ${EXE}`);
  // Next gives what it starts its own PORT, and the backend would take that one
  const run = spawn(EXE, { detached: true, stdio: "ignore", windowsHide: true, env: { ...process.env, PORT: new URL(BACKEND).port } });
  run.on("error", (e) => console.error("The backend didn't start:", e));
  run.unref();
  for (let i = 0; i < 20; i++) {
    await new Promise((r) => setTimeout(r, 200));
    if (await fetch(`${BACKEND}/health`, { cache: "no-store" }).then((r) => r.ok, () => false)) return;
  }
}

/** On Vercel: waits (45 seconds at most) for the backend on Render, which sleeps when nobody asks, while a search waits only 12. */
export async function awake() {
  const h = hosted();
  if (!h || Date.now() - (shared.awake ?? 0) < 5 * 60_000) return;
  for (const end = Date.now() + 45_000; Date.now() < end; await new Promise((r) => setTimeout(r, 1500))) {
    const said = await fetch(`${h.at}/health`, { cache: "no-store", signal: AbortSignal.timeout(end - Date.now()) }).then((r) => r.text(), () => "");
    if (said !== "ok") continue; // a page that says it is starting
    shared.awake = Date.now();
    return;
  }
}

/** One search at `store`, through the backend (backend/src/store.rs): it sends only what Ambara asks for, with the same
 *  headers, follows a moved page by movedTo's rule, and keeps a no as well. */
const sendTo = (store: string): Send => async (ask, signal) => {
  const res = await backend("/store", { store, url: ask.url, body: ask.body }, signal);
  const a = (await res.json()) as { outcome: "answered"; status: number; body: string } | { outcome: "blocked" | "off" | "failed" };
  if (a.outcome === "blocked") return { status: 403, body: "" }; // it said no earlier today, and wasn't asked
  if (a.outcome !== "answered") throw new Error(`The backend: ${a.outcome}`);
  return { status: a.status, body: a.body };
};

/** The refusals saved before. No file: none yet. One that can't be read: who said no isn't known, so every store is left
 *  alone until midnight; a copy of it is kept aside (the first such one), and only then is it written over. */
async function readBlocks() {
  if (hosted()) return decodeShop(null);
  try {
    return decodeShop(await readFile(BLOCKS_FILE, "utf8"));
  } catch (e) {
    const code = (x: unknown) => (x as NodeJS.ErrnoException).code;
    if (code(e) === "ENOENT") return decodeShop(null);
    const data = unreadShop(new Date()), kept = await copyFile(BLOCKS_FILE, `${BLOCKS_FILE}.unread`, constants.COPYFILE_EXCL).then(() => true, (x) => code(x) === "EEXIST");
    if (kept) await save(data).catch(() => {}); // or each start would leave them alone for one more day
    return data;
  }
}
/** `searchIn`: the store a search goes to; absent, a product link's. Both know what the other was refused. */
export async function engine(req: Request, searchIn?: string) {
  const data = await (shared.data ??= readBlocks());
  if (hosted()) for (const s of READ_STORES) if (cookie(req, noCookie(s)) && !(+(data.blockedUntil[s] ?? 0) > Date.now())) data.blockedUntil[s] = nextMidnight(new Date());
  return new ShopEngine(data, { send: searchIn ? sendTo(searchIn) : send, save, asking: shared.asking });
}

// Vercel and a free Render keep nothing for long, so there the browser keeps who said no, a cookie each, until midnight.
// ponytail: another browser doesn't know of it; a small database, if the owner shops there from two
const noCookie = (store: string) => `__Host-no-${store.replace(":", ".")}`;
/** `res`, with the stores that said no today for the browser to keep. */
export async function noted(req: Request, res: Response) {
  if (hosted()) for (const [s, t] of Object.entries((await shared.data)?.blockedUntil ?? {})) {
    if (+t > Date.now() && !cookie(req, noCookie(s))) res.headers.append("Set-Cookie", setCookie(noCookie(s), "1", (+t - Date.now()) / 1000));
  }
  return res;
}

/** Only this site's own pages, not another site in the same browser. */
export function ownPage(req: Request) {
  const site = req.headers.get("sec-fetch-site");
  return !site || site === "same-origin" || site === "none";
}

/** Who may ask for stores and product links: this PC, and on Vercel anyone on the site's own pages. ChatGPT stays with fromHere.
 *  ponytail: nobody is counted (Vercel's copies share no memory); a rate limit on /api in Vercel's Firewall, if it is overused */
export const mayShop = (req: Request) => (hosted() ? ownPage(req) : fromHere(req));
export const closed = () => reply({ error: hosted() ? "This answers only this website’s own pages." : "This answers only on the PC it runs on." }, 403);

/** Only this PC, and only this site's own pages (not a renamed host). Never on Vercel, whatever a request says of itself. */
export function fromHere(req: Request) {
  if (process.env.VERCEL || !ownPage(req)) return false;
  try {
    return ["localhost", "127.0.0.1", "[::1]"].includes(new URL(`http://${req.headers.get("host") ?? ""}`).hostname);
  } catch {
    return false;
  }
}

export const reply = (body: unknown, status = 200) => Response.json(body, { status, headers: { "Cache-Control": "no-store" } });
