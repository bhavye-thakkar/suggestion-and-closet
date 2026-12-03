// POST /api/suggest: "Ask ChatGPT which one to buy" (components/closet/ai-pick.tsx), handed to the Rust backend on this PC, which
// writes the message, reads the answer and alone holds the sign-in (backend/src/suggest.rs, chatgpt.rs).
// {brief}: the exact words that would go, to read first. {brief, text}: sends them, if they are still those words.
// Nothing here talks to ChatGPT itself.
import { backend, fromHere, reply } from "../stores.ts";

export const dynamic = "force-dynamic";

const MOST = 200_000; // a full closet and 20 finds come to about 40,000

export async function POST(req: Request) {
  if (!fromHere(req)) return reply({ error: "This answers only on the PC it runs on." }, 403);
  const raw = await req.text();
  if (raw.length > MOST) return reply({ error: "Too much at once." }, 413);
  let q: { brief?: unknown; text?: unknown } | null;
  try {
    q = JSON.parse(raw) as typeof q;
  } catch {
    q = null;
  }
  if (!q?.brief || typeof q.brief !== "object") return reply({ error: "Nothing to choose from." }, 400);
  const ask = typeof q.text === "string";
  try {
    // a little longer than ChatGPT mostly takes, so its own words on a slow one get here
    const signal = AbortSignal.any([req.signal, AbortSignal.timeout(100_000)]);
    const res = await backend(ask ? "/suggest/ask" : "/suggest/draft", ask ? { brief: q.brief, text: q.text } : q.brief, signal);
    return reply(await res.json().catch(() => ({ error: "That couldn’t be read." })), res.status);
  } catch (e) {
    if ((e as Error).name === "TimeoutError") return reply({ error: "ChatGPT took too long. Ask again." }, 504);
    return reply({ error: "The backend isn’t running on this PC (backend/README.md)." }, 502);
  }
}
