// The password on the copy of this site on Vercel (../hosted.ts); on the PC there is none, and nothing here opens anything.
// GET: whether a password is set up there and until when this browser is in. POST {password}: in for 30 days. POST {out}: out.
import { enter, hosted, isPassword, leave, signedIn } from "../hosted.ts";
import { ownPage, reply } from "../stores.ts";

export const dynamic = "force-dynamic";

export async function GET(req: Request) {
  const h = hosted(), until = h && ownPage(req) ? signedIn(h, req) : 0;
  // Render puts a free backend to sleep: this starts waking it, so the first search waits less
  if (until) await fetch(`${h!.at}/health`, { cache: "no-store", signal: AbortSignal.timeout(1500) }).catch(() => {});
  return reply({ ready: !!h, until });
}

export async function POST(req: Request) {
  const h = hosted();
  if (!h || !ownPage(req)) return reply({ error: "There is no password to enter here." }, 403);
  let q: { password?: unknown; out?: unknown } | null;
  try {
    q = JSON.parse((await req.text()).slice(0, 1000)) as typeof q;
  } catch {
    q = null;
  }
  const say = (body: object, cookie: string) => {
    const res = reply(body);
    res.headers.append("Set-Cookie", cookie);
    return res;
  };
  if (q?.out === true) return say({ ready: true, until: 0 }, leave());
  if (typeof q?.password !== "string" || !isPassword(h, q.password)) {
    // ponytail: no count of wrong tries (Vercel's copies share no memory); 16 characters or more is what keeps it shut.
    // A rate limit on /api/enter in Vercel's Firewall, if it is ever tried
    await new Promise((r) => setTimeout(r, 1000));
    return reply({ error: "That isn’t the password." }, 403);
  }
  const { until, cookie } = enter(h);
  return say({ ready: true, until }, cookie);
}
