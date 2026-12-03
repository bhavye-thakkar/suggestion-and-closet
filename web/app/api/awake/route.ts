// GET /api/awake: the copy on Vercel asks this when it opens. Render puts a free backend to sleep, and this starts waking it, so
// the first search waits less. `ready`: whether the two settings are there (../hosted.ts). On the PC: not ready, nothing asked.
import { hosted } from "../hosted.ts";
import { ownPage, reply } from "../stores.ts";

export const dynamic = "force-dynamic";

export async function GET(req: Request) {
  const h = hosted();
  if (h && ownPage(req)) await fetch(`${h.at}/health`, { cache: "no-store", signal: AbortSignal.timeout(1500) }).catch(() => {});
  return reply({ ready: !!h });
}
