// The copy on Vercel (NOTES.md, ADR-65): anyone may search there, and the searches go to the backend on Render. Two settings,
// typed in on Vercel by the owner and read only here, on its server: AMBARA_BACKEND (the backend's https address) and
// AMBARA_KEY (the one set on Render). One missing or too short: shopping stays closed. On the PC none of this runs.

export type Hosted = { at: string; key: string };

/** The settings, when this is the copy on Vercel and they are both there. */
export function hosted(): Hosted | null {
  const e = process.env, at = (e.AMBARA_BACKEND ?? "").trim(), key = (e.AMBARA_KEY ?? "").trim();
  // http only for a pretend backend on this PC, to try it out
  const ok = /^(https:\/\/[\w.-]+|http:\/\/127\.0\.0\.1:\d+)\/?$/.test(at) && key.length >= 32;
  return e.VERCEL && ok ? { at: at.replace(/\/$/, ""), key } : null;
}

/** `name`'s cookie in `req`. */
export const cookie = (req: Request, name: string) => (req.headers.get("cookie") ?? "").split(/;\s*/).find((c) => c.startsWith(`${name}=`))?.slice(name.length + 1);
export const setCookie = (name: string, value: string, seconds: number) => `${name}=${value}; Path=/; Max-Age=${Math.max(0, Math.round(seconds))}; HttpOnly; Secure; SameSite=Strict`;
