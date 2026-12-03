// GET /api/shop?store=…&words=…&min=…&max=…&size=…&for=men|women: asks ONE store, from this PC, for the site's
// "Find something to buy" (a browser page can't call the stores itself: CORS). docs/shopping/TRD.md §7.
// Its rules, and /api/link's (../stores.ts does them):
// - Only the stores listed in web/shop-stores.json are ever asked; the request can't add one (tier C never: it is
//   not a store Ambara reads at all).
// - A refusal (403/429/430, a challenge page) is written to web/.data/shop-blocks.json before the answer goes back,
//   and keeps that store away until the next local midnight, across restarts. The same file keeps Zara's weekly
//   category list. Never retried with other headers.
// - A search is sent by the Rust backend on this PC (backend/src/store.rs), a product link from ../stores.ts. They carry only "Ambara/1.0 (personal wardrobe
//   app)", Accept, and what the store needs.
// - One memory for the whole server, so a store is asked one thing at a time and a no is seen before the next one.
// - It answers only on this PC (localhost) and only to this site's own pages; run the site with -H 127.0.0.1 too.
// by its path, not "@/…": scripts/check-shop.mts runs this file in plain node
import { makeWant, servedBy, type Want } from "../../../components/closet/shop.ts";
import { allowed, engine, fromHere, reply } from "../stores.ts";

export const dynamic = "force-dynamic";

export async function GET(req: Request) {
  if (!fromHere(req)) return reply({ error: "This answers only on the PC it runs on." }, 403);
  const q = new URL(req.url).searchParams, store = q.get("store") ?? "", words = (q.get("words") ?? "").trim().slice(0, 200);
  if (!words) return reply({ error: "Say what to look for." }, 400);
  if (!(await allowed()).includes(store)) return reply({ store, outcome: "off", products: [] });
  const min = q.get("min"), max = q.get("max"), size = q.get("size")?.trim().slice(0, 20), who = q.get("for");
  const w: Want = makeWant({
    id: "site",
    words,
    minPrice: min && /^\d{1,7}$/.test(min) ? Number(min) : undefined,
    maxPrice: max && /^\d{1,7}$/.test(max) ? Number(max) : undefined,
    size: size || undefined,
    forWhom: who === "men" || who === "women" ? who : undefined,
    stores: [store],
  });
  return reply(await (await engine(servedBy(store))).searchStore(store, w));
}
