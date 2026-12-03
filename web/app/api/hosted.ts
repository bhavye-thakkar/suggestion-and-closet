// The copy on Vercel (NOTES.md, ADR-65, ADR-66): anyone may search there, and the searches go to the backend on Render. No
// setting and no key. On the PC none of this runs.

/** The backend on Render, when this is the copy on Vercel (it sets VERCEL itself). */
export const hosted = () => (process.env.VERCEL ? "https://suggestion-and-closet.onrender.com" : null);

/** `name`'s cookie in `req`. */
export const cookie = (req: Request, name: string) => (req.headers.get("cookie") ?? "").split(/;\s*/).find((c) => c.startsWith(`${name}=`))?.slice(name.length + 1);
export const setCookie = (name: string, value: string, seconds: number) => `${name}=${value}; Path=/; Max-Age=${Math.max(0, Math.round(seconds))}; HttpOnly; Secure; SameSite=Strict`;
