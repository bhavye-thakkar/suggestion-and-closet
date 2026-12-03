"use client";

// The owner's own ChatGPT plan on this PC, the twin of the app's GptSignIn (chatgpt_sheet.dart): continue, stop, sign out
// and "Manage usage", for Settings and for "Ask ChatGPT which one to buy" (ai-pick.tsx). He signs in on OpenAI's own page;
// the backend waits for its answer and keeps the sign-in (backend/src/chatgpt.rs). Nothing of it is in this browser.
import * as React from "react";
import { OUTLINE, SOLID } from "./full-dialog";
import { onPc } from "./shop-settings";

export type GptProblem = { words: string; usage: boolean };
type Gpt = { on: boolean; email: string | null; known: boolean; told: boolean; busy: boolean; problem: GptProblem | null };
export const SMALL = "text-[13px] leading-relaxed text-muted-foreground";

/** Elsewhere than on the PC (ADR-65). */
export const NOT_HERE = "Sign in with ChatGPT works in the phone’s app and on the website on your PC. Here it can’t: OpenAI allows it only in an app that runs on your own device.";

/** What `path` on this site says to `body`; a refusal is thrown as a GptProblem. */
export async function post<T>(path: string, body: object, signal?: AbortSignal): Promise<T> {
  let res: Response, j: T & { error?: string; usage?: boolean };
  try {
    res = await fetch(path, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body), signal });
    j = (await res.json()) as typeof j;
  } catch {
    throw { words: "The website didn’t answer. Try again.", usage: false } satisfies GptProblem;
  }
  if (!res.ok) throw { words: j.error ?? "That didn’t work. Try again.", usage: j.usage === true } satisfies GptProblem;
  return j;
}

/** The sign-in as the backend has it: asked once, and every 2 seconds while OpenAI's page is open. */
export function useChatGpt() {
  const [gpt, setGpt] = React.useState<Gpt>();
  const [failed, setFailed] = React.useState<GptProblem | null>(null);
  const [page, setPage] = React.useState<string>();
  const tell = React.useCallback(async (what: string) => {
    try {
      const { url, ...now } = await post<Gpt & { url?: string }>("/api/chatgpt", { do: what });
      setGpt(now);
      setFailed(null);
      if (url || !now.busy) setPage(url);
      return url;
    } catch (e) {
      setFailed(e as GptProblem);
    }
  }, []);
  React.useEffect(() => { void tell("status"); }, [tell]);
  const busy = gpt?.busy === true;
  React.useEffect(() => {
    if (!busy) return;
    const t = window.setInterval(() => void tell("status"), 2000);
    return () => window.clearInterval(t);
  }, [busy, tell]);

  /** The tab opens at the tap itself, or the browser would block it; OpenAI's page gets no way back to this one. */
  const signIn = async (what: "start" | "another") => {
    const tab = window.open("", "_blank");
    if (tab) tab.opener = null;
    const url = await tell(what);
    if (!tab) return; // blocked: `page` is then a link to tap
    if (url) tab.location.href = url;
    else tab.close();
  };
  return { gpt, page, problem: failed ?? gpt?.problem ?? null, tell, signIn };
}
export type ChatGpt = ReturnType<typeof useChatGpt>;

export const ManageUsage = ({ className = "" }: { className?: string }) => (
  <a href="https://chatgpt.com/settings/usage" target="_blank" rel="noreferrer" className={className || "inline-flex min-h-11 items-center rounded-full px-3 text-[13px] font-medium underline underline-offset-4 outline-none focus-visible:ring-2 focus-visible:ring-ring"}>Manage usage</a>
);

/** What went wrong, and the one thing to do about a limit. */
export const Problem = ({ of }: { of: GptProblem }) => (
  <div role="alert" className="flex flex-col gap-2">
    <p className="text-[14px] font-semibold">{of.words}</p>
    {of.usage && <ManageUsage className={SOLID} />}
  </div>
);

/** Not signed in, on its way, or signed in: what there is to say and tap. */
export function GptSignIn({ chat }: { chat: ChatGpt }) {
  const { gpt, page, problem, tell, signIn } = chat;
  return (
    <div className="flex flex-col gap-2 text-left">
      {gpt?.busy ? (
        <>
          <p role="status" className="text-[15px]">Finish in the other tab</p>
          <p className={SMALL}>Sign in on OpenAI’s own page and allow Ambara. If it says your plan can’t continue, Ambara can’t change that: OpenAI names Go, Plus, Pro and Business.</p>
          {page && <a href={page} target="_blank" rel="noreferrer" className={SOLID}>Open OpenAI’s page again</a>}
          <button type="button" onClick={() => void tell("stop")} className={OUTLINE}>Stop</button>
        </>
      ) : gpt?.on ? (
        <>
          {!gpt.told && (
            <>
              <p className="text-[15px] font-semibold">You’re using your ChatGPT plan</p>
              <p className={SMALL}>What you ask in Ambara uses your ChatGPT plan. Manage usage in your ChatGPT settings.</p>
              <button type="button" onClick={() => void tell("told")} className={SOLID}>Got it</button>
            </>
          )}
          <p className="break-words text-[15px]">{gpt.email ?? "Signed in"}</p>
          <div className="-ml-3 flex flex-wrap gap-2">
            <ManageUsage />
            <button type="button" onClick={() => void tell("out")} className="min-h-11 cursor-pointer rounded-full px-3 text-[13px] font-medium underline underline-offset-4 outline-none focus-visible:ring-2 focus-visible:ring-ring">Sign out</button>
          </div>
        </>
      ) : gpt ? (
        <>
          <p className="text-[15px]">Use your ChatGPT plan</p>
          <p className={SMALL}>
            ChatGPT can pick from what the stores have. You sign in on OpenAI’s own page, and your plan pays, not Ambara. Only words go, after you read them: what you want, the finds, and your clothes’ names and colours. Never pictures or your place. ChatGPT may keep them and learn from them, unless you turn that off in its Data controls. For people over 18. The sign-in is kept locked on this PC.
          </p>
          <button type="button" onClick={() => void signIn("start")} className={SOLID}>Continue with ChatGPT</button>
          {gpt.known && <button type="button" onClick={() => void signIn("another")} className={OUTLINE}>Use another ChatGPT account</button>}
        </>
      ) : !problem && <p role="status" className={SMALL}>Looking for your sign-in…</p>}
      {problem && <Problem of={problem} />}
      {problem && !gpt && <button type="button" onClick={() => void tell("status")} className={OUTLINE}>Try again</button>}
    </div>
  );
}

function OnThisPc() {
  return <GptSignIn chat={useChatGpt()} />;
}

/** The ChatGPT part of Settings. Elsewhere than on the PC nothing is asked: OpenAI allows it only where the app runs on his own device (ADR-65). */
export function ChatGptSettings() {
  return (
    <section aria-labelledby="set-gpt" className="flex flex-col gap-1.5">
      <h3 id="set-gpt" className="text-xs font-medium text-muted-foreground">ChatGPT</h3>
      {onPc() ? <OnThisPc /> : <p className={SMALL}>{NOT_HERE}</p>}
    </section>
  );
}
