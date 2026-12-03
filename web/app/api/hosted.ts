// The copy on Vercel (NOTES.md, ADR-64): the owner's password opens shopping there, and its searches go to the backend on
// Render. Three settings, typed in on Vercel by the owner and read only here, on its server: AMBARA_BACKEND (the backend's
// https address), AMBARA_KEY (the one set on Render) and AMBARA_PASSWORD. One missing or too short: it stays closed.
// On the PC none of this runs.
import { createHmac, timingSafeEqual } from "node:crypto";

export type Hosted = { at: string; key: string; password: string };
const COOKIE = "__Host-ambara";
const DAYS = 30;

/** The settings, when this is the copy on Vercel and they are all there. */
export function hosted(): Hosted | null {
  const e = process.env, [at, key, password] = [e.AMBARA_BACKEND, e.AMBARA_KEY, e.AMBARA_PASSWORD].map((s) => (s ?? "").trim()) as [string, string, string];
  // http only for a pretend backend on this PC, to try it out
  const ok = /^(https:\/\/[\w.-]+|http:\/\/127\.0\.0\.1:\d+)\/?$/.test(at) && key.length >= 32 && password.length >= 16;
  return e.VERCEL && ok ? { at: at.replace(/\/$/, ""), key, password } : null;
}

const mac = (h: Hosted, what: string) => createHmac("sha256", `${h.key}\n${h.password}`).update(what).digest();
export const isPassword = (h: Hosted, given: string) => timingSafeEqual(mac(h, `password ${given.trim()}`), mac(h, `password ${h.password}`));

/** `name`'s cookie in `req`. */
export const cookie = (req: Request, name: string) => (req.headers.get("cookie") ?? "").split(/;\s*/).find((c) => c.startsWith(`${name}=`))?.slice(name.length + 1);
export const setCookie = (name: string, value: string, seconds: number) => `${name}=${value}; Path=/; Max-Age=${Math.max(0, Math.round(seconds))}; HttpOnly; Secure; SameSite=Strict`;

/** Signed in for 30 days from `now`; a new password or key ends it everywhere. */
export function enter(h: Hosted, now = Date.now()) {
  const until = now + DAYS * 86_400_000;
  return { until, cookie: setCookie(COOKIE, `${until}.${mac(h, `until ${until}`).toString("base64url")}`, DAYS * 86_400) };
}
export const leave = () => setCookie(COOKIE, "", 0);

/** Until when `req` is signed in (milliseconds); 0: it isn't. */
export function signedIn(h: Hosted, req: Request, now = Date.now()) {
  const [until = "", sign = ""] = (cookie(req, COOKIE) ?? "").split("."), given = Buffer.from(sign, "base64url"), ours = mac(h, `until ${until}`);
  return given.length === ours.length && timingSafeEqual(given, ours) && Number(until) > now ? Number(until) : 0;
}
