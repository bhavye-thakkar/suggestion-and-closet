// A product link's page and its pictures, asked for from this PC (docs/shopping/TRD.md §11.2; the rules are at the top of
// ../shop/route.ts):
// - GET /api/link?url=…: one product page as a piece (components/closet/link.ts: readLink), only of a store whose pages
//   Ambara reads and web/shop-stores.json allows.
// - GET /api/link?store=…&picture=…: one picture of such a product, only from that store's own picture hosts, and only
//   when the answer is a JPEG, PNG or WebP. No other address can be asked for: it is no proxy.
// On Vercel both are asked from there, for who entered the owner's password (../hosted.ts).
// by its path, not "@/…": scripts/check-link.mts runs this file in plain node
import { findLink, linkTo, pictureAt, pictureOf, pictureType, readLink } from "../../../components/closet/link.ts";
import { allowed, closed, engine, mayShop, noted, reply } from "../stores.ts";

export const dynamic = "force-dynamic";

export async function GET(req: Request) {
  if (!mayShop(req)) return closed();
  const q = new URL(req.url).searchParams, on = await allowed(), store = q.get("store") ?? "", url = findLink(q.get("url"));
  if (url) {
    const to = linkTo(url);
    return noted(req, reply(to.ask && !on.includes(to.store!) ? { to, outcome: "off", got: null } : await readLink(await engine(req), url)));
  }
  const picture = on.includes(store) ? pictureAt(store, q.get("picture")) : null;
  if (!picture) return reply({ error: "Not a link Ambara reads." }, 400);
  const bytes = await pictureOf(await engine(req), store, picture), type = bytes && pictureType(bytes);
  if (!type) return noted(req, reply({ error: "No picture came." }, 502));
  return new Response(new Uint8Array(bytes), { headers: { "Content-Type": type, "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff" } });
}
