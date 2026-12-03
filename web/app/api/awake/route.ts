// GET /api/awake: the copy on Vercel asks this when it opens, and when no store answered. Render puts a free backend to sleep,
// and this starts waking it, so the first search waits less. `problem`: "here" (not on Vercel, or it doesn't say so: ../hosted.ts)
// or "old" (the backend still runs the version that asked for a key).
import { hosted } from "../hosted.ts";
import { ownPage, reply } from "../stores.ts";

export const dynamic = "force-dynamic";

export async function GET(req: Request) {
  const at = hosted();
  if (!at) return reply({ ready: false, problem: "here" });
  if (!ownPage(req)) return reply({ ready: true });
  // a search is a POST, so this asks no store: 405, and 403 from the old one (backend/src/main.rs, let_in)
  const said = await fetch(`${at}/store`, { cache: "no-store", signal: AbortSignal.timeout(1500) }).then((r) => r.status, () => 0);
  return reply(said === 403 ? { ready: false, problem: "old" } : { ready: true });
}
