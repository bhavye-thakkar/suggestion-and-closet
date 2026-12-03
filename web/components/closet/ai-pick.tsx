"use client";

// "Ask ChatGPT which one to buy" on a want's results: signed in with the owner's own plan first (chatgpt.tsx), then the
// exact message, then a tap sends it, then the picks with Ambara's own names, prices and links (the website's twin of the
// phone's chatgpt_sheet.dart). The words go from the backend on this PC to OpenAI, and nowhere else (ADR-59).
import * as React from "react";
import type { RailGarment } from "@/components/ui/product-rail-gallery";
import { GptSignIn, ManageUsage, Problem, SMALL, post, useChatGpt, type GptProblem } from "./chatgpt";
import { FullDialog, OUTLINE, SOLID } from "./full-dialog";
import { WornPhoto } from "./outfit";
import type { Product } from "./shop.ts";
import type { Brief, Suggestion } from "./suggest.ts";

const ASK = "Ask ChatGPT which one to buy", SIGN_IN = "Sign in with ChatGPT";

/** The way to it on the results: until he is signed in, it says that. */
export function AskChatGpt({ onClick }: { onClick: () => void }) {
  const { gpt } = useChatGpt();
  return <button type="button" onClick={onClick} className={`${OUTLINE} my-2`}>{gpt?.on ? ASK : SIGN_IN}</button>;
}

/** `card`: one find, as the results draw it. `foot`: "Did you buy it?", which must not hide behind this page. */
export function AiPick({ brief, finds, closet, card, foot, onClose }: {
  brief: Brief; finds: Product[]; closet: Record<string, RailGarment[]>; card: (p: Product) => React.ReactNode; foot?: React.ReactNode; onClose: () => void;
}) {
  const chat = useChatGpt(), on = chat.gpt?.on === true, { tell } = chat;
  const [text, setText] = React.useState<string>();
  const [asking, setAsking] = React.useState(false);
  const [said, setSaid] = React.useState<Suggestion>();
  const [error, setError] = React.useState<GptProblem>();
  const [round, again] = React.useReducer((n: number) => n + 1, 0);
  // closing the page stops the question: nothing is asked for an answer nobody will see
  const stop = React.useRef<AbortController>(undefined);
  React.useEffect(() => () => stop.current?.abort(), []);

  React.useEffect(() => {
    if (!on) return;
    const c = new AbortController();
    post<{ text: string }>("/api/suggest", { brief }, c.signal).then((d) => setText(d.text), (e: GptProblem) => { if (!c.signal.aborted) setError(e); });
    return () => c.abort();
  }, [brief, on, round]);

  /** What was read is what goes: the backend sends `text` only if it is still its own draft of this brief. */
  const send = async () => {
    const c = (stop.current = new AbortController());
    setAsking(true);
    setError(undefined);
    try {
      setSaid(await post<Suggestion>("/api/suggest", { brief, text }, c.signal));
    } catch (e) {
      if (!c.signal.aborted) {
        setError(e as GptProblem);
        void tell("status"); // a sign-in OpenAI no longer takes is gone there
      }
    }
    if (!c.signal.aborted) setAsking(false);
  };

  const mine = new Map(Object.values(closet).flat().map((g) => [g.id, g]));
  return (
    <FullDialog title={said ? "ChatGPT’s pick" : on ? ASK : SIGN_IN} onClose={onClose} className="sm:min-h-[calc(100svh-32px)]">
      <div className="flex flex-col gap-3 px-4 pb-6 pt-3 text-center">
        {said ? (
          <>
            {said.picks.length === 0 && (
              <div role="status" className="py-4">
                <p className="text-[15px] font-semibold">ChatGPT wouldn’t buy any of these.</p>
                {said.none && <p className={SMALL}>{said.none}</p>}
              </div>
            )}
            <ul className="flex flex-col">
              {said.picks.map((p) => {
                const find = finds[p.find], wear = p.wear.map((id) => mine.get(id)).filter((g) => g !== undefined);
                return find && (
                  <React.Fragment key={p.find}>
                    {card(find)}
                    <li className="border-b border-foreground/10 pb-4 text-left text-[13.5px] leading-snug">
                      {p.why && <p>“{p.why}”</p>}
                      {wear.length > 0 && (
                        <p className="mt-2 flex items-center gap-2">
                          {wear.slice(0, 3).map((g) => <span key={g.id} className="relative h-9 w-8 shrink-0"><WornPhoto piece={g} /></span>)}
                          Wear with {wear.map((g) => g.name).join(", ")}
                        </p>
                      )}
                    </li>
                  </React.Fragment>
                );
              })}
            </ul>
            {said.ignored.length > 0 && <p className={SMALL}>Left out, as Ambara has no such thing: {said.ignored.slice(0, 5).join(", ")}</p>}
            <button type="button" onClick={() => setSaid(undefined)} className={OUTLINE}>Ask again</button>
          </>
        ) : asking ? (
          <div className="flex flex-col items-center gap-3 py-12">
            <span aria-hidden="true" className="size-6 animate-spin rounded-full border-2 border-foreground/20 border-t-foreground motion-reduce:animate-none" />
            <p role="status" className={SMALL}>ChatGPT is choosing. It can take a minute.</p>
          </div>
        ) : !on ? (
          <>
            {error && <Problem of={error} />}
            <GptSignIn chat={chat} />
          </>
        ) : (
          <>
            <p className={SMALL}>This is all that goes to ChatGPT. Words only, never pictures or your place.</p>
            {text != null && <pre tabIndex={0} aria-label="The message" className="max-h-80 overflow-y-auto whitespace-pre-wrap rounded-2xl border border-foreground/15 p-3.5 text-left font-sans text-[13px] leading-relaxed outline-none focus-visible:ring-2 focus-visible:ring-ring">{text}</pre>}
            {error && <Problem of={error} />}
            {text != null
              ? <button type="button" onClick={() => void send()} className={error?.usage ? OUTLINE : SOLID}>{error ? "Send again" : "Send to ChatGPT"}</button>
              : error ? <button type="button" onClick={() => { setError(undefined); again(); }} className={OUTLINE}>Try again</button> : <p role="status" className={SMALL}>Writing the message…</p>}
          </>
        )}
        {on && <p className={`${SMALL} flex flex-wrap items-center justify-center`}>Using ChatGPT plan<ManageUsage /></p>}
      </div>
      {foot}
    </FullDialog>
  );
}
