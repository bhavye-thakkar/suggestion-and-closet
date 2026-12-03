"use client";

// The first visit (app/lib/intro.dart): five short screens on how to photograph a piece and what happens to the photos,
// then "Add my first piece" or "Look around first". Shown once (use-taste.ts keeps that it was seen).
import * as React from "react";
import { ArrowRight, Cloud, Lock, Search, Sparkles } from "lucide-react";
import { TipGrid } from "@/components/add-flow";
import { BackStep } from "./back.ts";
import { startingCloset } from "./catalog";
import { BackArrow } from "./common";
import { FullDialog, QUIET, SOLID } from "./full-dialog";
import { AmbaraTile } from "./logo";
import { wornImage } from "./outfit";
import { TOP } from "./stylist.ts";

const TOPS = startingCloset()[TOP]!;
const picture = (i: number) => wornImage(TOPS[i]!.image!);

/** Three tops fanned out. */
function Fan() {
  return (
    <div aria-hidden="true" className="relative mx-auto aspect-[1.25] w-full max-w-[380px]">
      {[3, 0, 6].map((t, i) => (
        // eslint-disable-next-line @next/next/no-img-element
        <img key={t} src={picture(t)} alt="" draggable={false} className="absolute h-[86%] w-[42%] object-contain" style={{ left: `${6 + i * 27}%`, top: i === 1 ? "2%" : "10%", rotate: `${(i - 1) * 9}deg` }} />
      ))}
    </div>
  );
}

/** The busy photo, then the piece alone. */
function Before() {
  return (
    <div className="mx-auto flex w-full max-w-[380px] items-center gap-2">
      <div className="flex-1"><TipGrid only={[2]} /></div>
      <ArrowRight aria-hidden="true" className="size-6 shrink-0 text-muted-foreground" />
      <div className="relative aspect-[0.82] flex-1 self-start rounded-2xl bg-white">
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src={picture(0)} alt="The same piece, cut out" draggable={false} className="absolute inset-0 size-full object-contain p-3.5" />
      </div>
    </div>
  );
}

/** What stays in the browser, and the two things that leave it. */
function Private() {
  const card = (icon: React.ReactNode, title: string, line: string) => (
    <li className="flex items-center gap-3.5 rounded-[20px] bg-foreground/[.06] p-4">
      <span aria-hidden="true" className="flex size-11 shrink-0 items-center justify-center rounded-full bg-foreground text-background">{icon}</span>
      <span>
        <span className="block text-[15px] font-semibold">{title}</span>
        <span className="block text-[13px] leading-snug text-muted-foreground">{line}</span>
      </span>
    </li>
  );
  return (
    <ul className="mx-auto flex w-full max-w-[420px] flex-col gap-2.5">
      {card(<Lock className="size-[22px]" />, "Photos stay in your browser", "Cut-outs are made here, not on a server.")}
      {card(<Sparkles className="size-[22px]" />, "Your taste stays too", "The Stylist’s quiz and your looks are kept in this browser.")}
      {card(<Cloud className="size-[22px]" />, "Only the weather is asked for", "Your place, rounded to about a kilometre, goes to the weather service.")}
      {card(<Search className="size-[22px]" />, "Only when you ask", "Find something to buy sends your words and price to the stores you pick. ChatGPT gets only a message you read first.")}
    </ul>
  );
}

const PAGES = [
  { title: "Everything you own, on one rail.", line: "Add a piece once. Get dressed faster every morning.", art: <Fan />, brand: true },
  { title: "Flat or on you.", line: "Both work. Do whatever is easiest.", art: <TipGrid only={[0, 1]} /> },
  { title: "Show all of it.", line: "The whole piece, a plain wall, good light.", art: <TipGrid only={[1, 3]} /> },
  { title: "Busy background? It comes away.", line: "Arms, beds and rooms are cut out in one go.", art: <Before /> },
  { title: "Your photos stay yours.", line: "No account and no uploads: your closet lives in this browser.", art: <Private /> },
];

/** `onDone` gets true when they want to add a piece now. */
export function Intro({ onDone }: { onDone: (add: boolean) => void }) {
  const [at, setAt] = React.useState(0);
  const last = at === PAGES.length - 1, page = PAGES[at]!;
  return (
    <FullDialog title={page.title} hideTitle onClose={() => onDone(false)} layer="z-[90]">
      <div className="flex min-h-full flex-1 flex-col px-5 pb-3 pt-3 sm:min-h-[640px]">
        <div className="-ml-3 flex items-center gap-1.5">
          {/* Back shows the screen before; from the first it is "Look around first" */}
          {Array.from({ length: at }, (_, i) => <BackStep key={i} onBack={() => setAt(i)} />)}
          <BackArrow />
          {PAGES.map((p, i) => (
            <button key={p.title} type="button" aria-label={`Screen ${i + 1} of ${PAGES.length}`} aria-current={i === at ? "step" : undefined} onClick={() => setAt(i)} className="flex h-6 flex-1 cursor-pointer items-center outline-none focus-visible:ring-2 focus-visible:ring-ring">
              <span className={`h-[3px] w-full rounded-full transition-colors ${i <= at ? "bg-foreground/90" : "bg-foreground/15"}`} />
            </button>
          ))}
          {last ? <span className="w-16" /> : <button type="button" onClick={() => setAt(PAGES.length - 1)} className={QUIET}>Skip</button>}
        </div>
        <div key={at} className="flex flex-1 flex-col justify-between gap-5 pt-4 animate-in fade-in duration-300 motion-reduce:animate-none">
          <div className="flex flex-1 items-center justify-center">{page.art}</div>
          <div>
            {"brand" in page && (
              <p className="mb-3.5 flex items-center gap-2 text-[17px] font-bold tracking-tight"><AmbaraTile size={28} />Ambara</p>
            )}
            <p aria-hidden="true" className="text-[30px] font-bold leading-[1.1] tracking-tight">{page.title}</p>
            <p className="mt-2 text-[15px] leading-snug text-muted-foreground">{page.line}</p>
          </div>
        </div>
        <div className="mt-5 flex flex-col items-center">
          <button type="button" onClick={() => (last ? onDone(true) : setAt(at + 1))} className={SOLID}>{last ? "Add my first piece" : "Next"}</button>
          <div className="h-11">{last && <button type="button" onClick={() => onDone(false)} className={QUIET}>Look around first</button>}</div>
        </div>
      </div>
    </FullDialog>
  );
}
