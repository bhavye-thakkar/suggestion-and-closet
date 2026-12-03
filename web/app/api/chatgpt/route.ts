// POST /api/chatgpt {do: status|start|another|stop|told|out}: the owner's ChatGPT sign-in (components/closet/chatgpt.tsx),
// handed to the Rust backend on this PC, which alone holds it (backend/src/chatgpt.rs). No token ever comes here.
import { backend, fromHere, reply } from "../stores.ts";

export const dynamic = "force-dynamic";

export async function POST(req: Request) {
  if (!fromHere(req)) return reply({ error: "This answers only on the PC it runs on." }, 403);
  const raw = await req.text();
  let q: { do?: unknown } | null;
  try {
    q = JSON.parse(raw.slice(0, 200)) as typeof q;
  } catch {
    q = null;
  }
  if (typeof q?.do !== "string") return reply({ error: "Not something ChatGPT’s page asks." }, 400);
  try {
    const res = await backend("/chatgpt", { do: q.do }, AbortSignal.timeout(60_000));
    return reply(await res.json().catch(() => ({ error: "That couldn’t be read." })), res.status);
  } catch {
    return reply({ error: "The backend isn’t running on this PC (backend/README.md)." }, 502);
  }
}
