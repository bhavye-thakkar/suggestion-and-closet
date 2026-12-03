// GET /api/awake: the copy on Vercel asks this when it opens, and when no store answered. Render puts a free backend to sleep,
// and this starts waking it, so the first search waits less. `problem`: "settings" (one of the two is missing or too short,
// ../hosted.ts) or "key" (the backend is up and doesn't take it). On the PC: "settings", and nothing is asked.
import { hosted } from "../hosted.ts";
import { ownPage, reply } from "../stores.ts";

export const dynamic = "force-dynamic";

export async function GET(req: Request) {
  const h = hosted();
  if (!h) return reply({ ready: false, problem: "settings" });
  if (!ownPage(req)) return reply({ ready: true });
  // any address but /health: 403 without the right key, 404 with it (backend/src/main.rs, let_in)
  const said = await fetch(`${h.at}/awake`, { headers: { Authorization: `Bearer ${h.key}` }, cache: "no-store", signal: AbortSignal.timeout(1500) }).then((r) => r.status, () => 0);
  return reply(said === 403 ? { ready: false, problem: "key" } : { ready: true });
}
