"use client";

// "Ask AI to pick" on a want's results: the exact message first, then a tap sends it, then the picks with Ambara's own
// names, prices and links (the website's twin of the phone's "Ask ChatGPT to pick", chatgpt_sheet.dart). The words go to
// the owner's own free router on this PC and from there to a free AI service.
import * as React from "react";
import type { RailGarment } from "@/components/ui/product-rail-gallery";
import { FullDialog, OUTLINE, SOLID } from "./full-dialog";
import { WornPhoto } from "./outfit";
import type { Product } from "./shop.ts";
import type { Brief, Suggestion } from "./suggest.ts";

async function post<T>(body: object, signal?: AbortSignal): Promise<T> {
  let res: Response, j: T & { error?: string };
  try {
    res = await fetch("/api/suggest", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body), signal });
    j = (await res.json()) as typeof j;
  } catch {
    throw new Error("The website didn’t answer. Try again.");
  }
  if (!res.ok) throw new Error(j.error ?? "That didn’t work. Try again.");
  return j;
}

const SMALL = "text-[13px] leading-relaxed text-muted-foreground";

/** `card`: one find, as the results draw it. `foot`: "Did you buy it?", which must not hide behind this page. */
export function AiPick({ brief, finds, closet, card, foot, onClose }: {
  brief: Brief; finds: Product[]; closet: Record<string, RailGarment[]>; card: (p: Product) => React.ReactNode; foot?: React.ReactNode; onClose: () => void;
}) {
  const [text, setText] = React.useState<string>();
  const [asking, setAsking] = React.useState(false);
  const [said, setSaid] = React.useState<Suggestion>();
  const [error, setError] = React.useState<string>();
  const [round, again] = React.useReducer((n: number) => n + 1, 0);
  // closing the page stops the question: nothing is asked for an answer nobody will see
  const stop = React.useRef<AbortController>(undefined);
  React.useEffect(() => () => stop.current?.abort(), []);

  React.useEffect(() => {
    const c = new AbortController();
    post<{ text: string }>({ brief }, c.signal).then((d) => setText(d.text), (e: Error) => { if (!c.signal.aborted) setError(e.message); });
    return () => c.abort();
  }, [brief, round]);

  /** What was read is what goes: the backend sends `text` only if it is still its own draft of this brief. */
  const send = async () => {
    const c = (stop.current = new AbortController());
    setAsking(true);
    setError(undefined);
    try {
      setSaid(await post<Suggestion>({ brief, text }, c.signal));
    } catch (e) {
      if (!c.signal.aborted) setError((e as Error).message);
    }
    if (!c.signal.aborted) setAsking(false);
  };

  const mine = new Map(Object.values(closet).flat().map((g) => [g.id, g]));
  return (
    <FullDialog title={said ? "The AI’s pick" : "Ask AI to pick"} onClose={onClose} className="sm:min-h-[calc(100svh-32px)]">
      <div className="flex flex-col gap-3 px-4 pb-6 pt-3 text-center">
        {said ? (
          <>
            {said.picks.length === 0 && (
              <div role="status" className="py-4">
                <p className="text-[15px] font-semibold">The AI wouldn’t buy any of these.</p>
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
            {said.model && <p className={SMALL}>Answered by {said.model}, a free AI.</p>}
          </>
        ) : asking ? (
          <div className="flex flex-col items-center gap-3 py-12">
            <span aria-hidden="true" className="size-6 animate-spin rounded-full border-2 border-foreground/20 border-t-foreground motion-reduce:animate-none" />
            <p role="status" className={SMALL}>The AI is choosing. A free one can take a minute.</p>
          </div>
        ) : (
          <>
            <p className={SMALL}>This is all that goes. Words only, never pictures or your place. Your own router passes it to a free AI service, which may keep it and learn from it.</p>
            {text != null && <pre tabIndex={0} aria-label="The message" className="max-h-80 overflow-y-auto whitespace-pre-wrap rounded-2xl border border-foreground/15 p-3.5 text-left font-sans text-[13px] leading-relaxed outline-none focus-visible:ring-2 focus-visible:ring-ring">{text}</pre>}
            {error && <p role="alert" className="text-[14px] font-semibold">{error}</p>}
            {text != null
              ? <button type="button" onClick={() => void send()} className={SOLID}>{error ? "Send again" : "Send to the AI"}</button>
              : error ? <button type="button" onClick={() => { setError(undefined); again(); }} className={OUTLINE}>Try again</button> : <p role="status" className={SMALL}>Writing the message…</p>}
          </>
        )}
      </div>
      {foot}
    </FullDialog>
  );
}
