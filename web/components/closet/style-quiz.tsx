"use client";

// The Stylist learns the owner's taste (app/lib/style_quiz.dart): a short quiz (who it dresses, Western or Indian, a deck
// of looks to swipe, their build and height, the pieces they love), and a sheet that shows what it learnt and what it
// notices about the closet. Everything stays in this browser (use-taste.ts).
import * as React from "react";
import { ArrowRight, Heart, Lock, RefreshCw, Shirt, Sparkles, Undo2, User, Users, X } from "lucide-react";
import { BackStep } from "./back.ts";
import type { Closet } from "./catalog";
import { BackArrow } from "./common";
import { FullDialog, OUTLINE, QUIET, SOLID } from "./full-dialog";
import { WornPhoto } from "./outfit";
import { SLOTS, isOwn, wardrobeNotes } from "./stylist.ts";
import { STYLES, deckFor, isEmptyTaste, styleSummary, type Style, type Taste } from "./taste.ts";

const rgb = (hex: string) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));
const mixHex = (a: string, b: string, t: number) => `rgb(${rgb(a).map((v, i) => Math.round(v + (rgb(b)[i]! - v) * t)).join(",")})`;
/** Relative luminance (WCAG), so the card's words are dark on a light colour. */
const luminance = (hex: string) => {
  const [r, g, b] = rgb(hex).map((v) => { const c = v / 255; return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4; });
  return 0.2126 * r! + 0.7152 * g! + 0.0722 * b!;
};

/** A look's card: its colours as a pile of folded clothes, its name, its line and three kinds of piece. */
function StyleCard({ style, compact = false, stamp }: { style: Style; compact?: boolean; stamp?: "like" | "skip" }) {
  const [a, b] = style.swatches as [string, string, string, string];
  const light = luminance(a) > 0.45, ink = light ? "#111113" : "#fff";
  return (
    <div className={`relative size-full overflow-hidden ${compact ? "rounded-[14px]" : "rounded-[26px]"}`} style={{ background: `linear-gradient(to bottom, ${a}, ${mixHex(a, b, 0.45)})`, color: ink }}>
      {[3, 2, 1].map((i) => (
        <span key={i} aria-hidden="true" className="absolute rounded-[4%] shadow-[0_3px_8px_rgba(0,0,0,.2)]" style={{ left: `${16 + (3 - i) * 3}%`, right: `${16 + (3 - i) * 3}%`, top: `${10 + (3 - i) * 10}%`, height: "15%", background: style.swatches[i] }} />
      ))}
      <div className={`absolute inset-x-0 bottom-0 ${compact ? "px-2 pb-2 pt-1.5" : "px-[18px] pb-[18px] pt-[30px]"}`} style={{ background: `linear-gradient(to bottom, transparent, rgba(0,0,0,${light ? 0.05 : 0.35}))` }}>
        <p className={`truncate font-extrabold tracking-tight ${compact ? "text-xs" : "text-[26px]"}`}>{style.name}</p>
        {!compact && (
          <>
            <p className="text-sm opacity-85">{style.line}</p>
            <ul className="mt-2.5 flex flex-wrap gap-1.5">{style.pieces.map((p) => <li key={p} className="rounded-full px-2.5 py-1 text-xs" style={{ background: light ? "rgba(17,17,19,.12)" : "rgba(255,255,255,.14)" }}>{p}</li>)}</ul>
          </>
        )}
      </div>
      {stamp && (
        <span aria-hidden="true" className={`absolute top-[22px] rounded-lg border-[3px] bg-white/85 px-2.5 text-[22px] font-black ${stamp === "like" ? "left-[18px] -rotate-[14deg] border-[#2ea44f] text-[#2ea44f]" : "right-[18px] rotate-[14deg] border-[#e5484d] text-[#e5484d]"}`}>
          {stamp === "like" ? "LIKE" : "SKIP"}
        </span>
      )}
    </div>
  );
}

/** The Stylist's first page: what the quiz is for. `onDone` gets true for "Let's go". */
export function StylistIntro({ onDone }: { onDone: (go: boolean) => void }) {
  return (
    <FullDialog title="Your own stylist" hideTitle onClose={() => onDone(false)} layer="z-[90]">
      <div className="relative flex min-h-full flex-1 flex-col sm:min-h-[660px]">
        <div aria-hidden="true" className="absolute inset-x-2 top-2 grid grid-cols-3 gap-2 [mask-image:linear-gradient(to_bottom,black_25%,transparent_70%)]">
          {STYLES.slice(0, 12).map((s) => <div key={s.id} className="aspect-[0.72]"><StyleCard style={s} compact /></div>)}
        </div>
        {/* over the cards, so on a ground of its own */}
        <div className="absolute left-2 top-2 z-10 rounded-full bg-background"><BackArrow /></div>
        <div className="relative mt-auto flex flex-col bg-linear-to-t from-background from-65% to-transparent px-5 pb-3 pt-[40vh] sm:pt-[260px]">
          <p className="flex items-center gap-1.5 text-[13px] text-muted-foreground"><Sparkles aria-hidden="true" className="size-4" /> Your own stylist</p>
          <p className="mt-1.5 text-[40px] font-extrabold leading-[1.05] tracking-tight">Make it yours.</p>
          <p className="mt-2 text-[15px] leading-snug text-muted-foreground">Swipe a few looks and tap the pieces you love. The Stylist learns your taste and leans every outfit your way.</p>
          <button type="button" onClick={() => onDone(true)} className={`${SOLID} mt-5`}>Let’s go <ArrowRight aria-hidden="true" className="size-5" /></button>
          <p className="mt-1.5 flex items-center justify-center gap-1 text-xs text-muted-foreground"><Lock aria-hidden="true" className="size-3.5" /> About 30 seconds · stays in this browser</p>
          <button type="button" onClick={() => onDone(false)} className={`${QUIET} self-center`}>Not now</button>
        </div>
      </div>
    </FullDialog>
  );
}

/** A plain body: its build (lean … broad, or a height) changes the shoulders, waist and length. */
function Body({ shape, on }: { shape: string; on: boolean }) {
  const [shoulder, waist, tall] = ({ lean: [0.46, 0.3, 1], athletic: [0.62, 0.32, 1], regular: [0.54, 0.38, 1], broad: [0.68, 0.56, 1], shorter: [0.5, 0.36, 0.78], tall: [0.5, 0.34, 1] } as Record<string, number[]>)[shape] ?? [0.52, 0.36, 0.89];
  const w = 70, h = 150 * tall!, top = 150 - h, cx = w / 2, X = (f: number) => (cx + w * f).toFixed(1), Y = (f: number) => (top + h * f).toFixed(1);
  const d = `M${X(-shoulder! / 2)} ${Y(0.17)} Q${cx} ${Y(0.14)} ${X(shoulder! / 2)} ${Y(0.17)} L${X(shoulder! / 2 + 0.05)} ${Y(0.5)} L${(cx + w * waist! / 2 + 2).toFixed(1)} ${Y(0.52)} L${X(waist! / 2)} ${Y(0.58)} L${X(0.16)} ${Y(1)} L${X(0.03)} ${Y(1)} L${cx} ${Y(0.62)} L${X(-0.03)} ${Y(1)} L${X(-0.16)} ${Y(1)} L${X(-waist! / 2)} ${Y(0.58)} L${(cx - w * waist! / 2 - 2).toFixed(1)} ${Y(0.52)} L${X(-shoulder! / 2 - 0.05)} ${Y(0.5)} Z`;
  return (
    <svg aria-hidden="true" viewBox="0 0 70 150" className={`h-[150px] w-[70px] transition-opacity ${on ? "opacity-100" : "opacity-35"}`} fill="currentColor">
      <circle cx={cx} cy={top + h * 0.07} r={h * 0.065} />
      <path d={d} />
    </svg>
  );
}

const STEPS = 6;

/** The quiz from `from`; `onDone` gets the new taste, or null when it was closed. */
export function Quiz({ closet, from, onDone }: { closet: Closet; from: Taste; onDone: (taste: Taste | null) => void }) {
  const [step, setStep] = React.useState(0);
  const [t, setT] = React.useState<Taste>({ ...from, liked: [], skipped: [], shape: undefined, height: undefined });
  const deck = deckFor(t.wear);
  const [card, setCard] = React.useState(0);
  const [answers, setAnswers] = React.useState<[string, boolean][]>([]);
  const [drag, setDrag] = React.useState(0);
  const press = React.useRef<{ x: number; t: number } | null>(null);
  const refocus = React.useRef(false); // an arrow key answered: the next card takes the focus
  // the answered card flies off over the next one, which rises from behind (app twin: style_quiz.dart _x / _flying)
  const [flying, setFlying] = React.useState<{ id: string; dx: number; like: boolean; rise: number } | null>(null);
  const rise = Math.min(1, Math.abs(drag) / 90); // how far the card behind has come up
  const still = () => typeof window !== "undefined" && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  const [loved, setLoved] = React.useState(() => new Set(from.loved));
  const done = card >= deck.length;

  const answer = (like: boolean) => {
    if (done) return;
    navigator.vibrate?.(8);
    setAnswers((a) => [...a, [deck[card]!.id, like]]);
    setFlying(still() ? null : { id: deck[card]!.id, dx: drag, like, rise });
    setCard((c) => c + 1);
    setDrag(0);
    if (card + 1 >= deck.length) window.setTimeout(() => setStep((s) => (s === 2 ? 3 : s)), 260);
  };
  const finish = () => onDone({ ...t, liked: answers.filter(([, l]) => l).map(([id]) => id), skipped: answers.filter(([, l]) => !l).map(([id]) => id), loved: [...loved] });

  const title = (text: string) => <p className="px-5 pb-4 pt-5 text-center text-2xl font-bold tracking-tight">{text}</p>;
  const choice = (text: string, options: [NonNullable<Taste["who"]>, string, React.ReactNode][], now: string | undefined, pick: (v: NonNullable<Taste["who"]>) => void) => (
    <div className="flex flex-1 flex-col">
      {title(text)}
      <div className="my-auto grid grid-cols-3 gap-2.5 px-4 pb-16">
        {options.map(([id, label, icon]) => (
          <button key={id} type="button" aria-pressed={now === id} onClick={() => pick(id)} className={`flex h-[200px] cursor-pointer flex-col items-center justify-center gap-3 rounded-[20px] border-2 outline-none focus-visible:ring-2 focus-visible:ring-ring ${now === id ? "border-foreground bg-foreground/[.14]" : "border-transparent bg-foreground/[.06] hover:bg-foreground/10"}`}>
            {icon}<span className="text-base font-semibold">{label}</span>
          </button>
        ))}
      </div>
    </div>
  );
  const bodies = (text: string, options: [string, string, string][], now: string | undefined, pick: (v: string) => void, note?: string) => (
    <div className="flex flex-1 flex-col">
      {title(text)}
      <div className="my-auto flex flex-col items-center pb-12">
        <div className="flex w-full items-end px-3">
          {options.map(([id, label, line]) => (
            <button key={id} type="button" aria-pressed={now === id} aria-label={line ? `${label}: ${line}` : label} onClick={() => pick(id)} className="flex flex-1 cursor-pointer flex-col items-center rounded-2xl py-2.5 outline-none focus-visible:ring-2 focus-visible:ring-ring">
              <Body shape={id} on={now === id} />
              <span className="mt-2.5 text-sm font-semibold">{label}</span>
              {line && <span className="text-center text-[11.5px] text-muted-foreground">{line}</span>}
            </button>
          ))}
        </div>
        {note && <p className="mt-4 px-6 text-center text-xs text-muted-foreground">{note}</p>}
        <button type="button" onClick={() => setStep(step + 1)} className={QUIET}>Skip</button>
      </div>
    </div>
  );

  let body: React.ReactNode;
  if (step === 0) body = choice("Who are we styling?", [["women", "Women", <User key="w" aria-hidden="true" className="size-14 opacity-80" />], ["men", "Men", <User key="m" aria-hidden="true" className="size-14 opacity-80" strokeWidth={2.4} />], ["both", "Both", <Users key="b" aria-hidden="true" className="size-14 opacity-80" />]], t.who, (who) => { setT({ ...t, who }); setStep(1); });
  else if (step === 1) body = choice("What do you love to wear?", [["western", "Western", <Shirt key="we" aria-hidden="true" className="size-14 opacity-80" />], ["indian", "Indian", <Sparkles key="in" aria-hidden="true" className="size-14 opacity-80" />], ["both", "Both", <Heart key="bo" aria-hidden="true" className="size-14 opacity-80" />]] as [NonNullable<Taste["who"]>, string, React.ReactNode][], t.wear, (wear) => {
    setT({ ...t, wear: wear as Taste["wear"] });
    setCard(0);
    setAnswers([]);
    setFlying(null);
    setStep(2);
  });
  else if (step === 2) {
    const round = (like: boolean) => (
      <button type="button" aria-label={like ? "Like this look" : "Skip this look"} disabled={done} onClick={() => answer(like)} className={`flex size-[60px] cursor-pointer items-center justify-center rounded-full border-2 outline-none focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-40 ${like ? "border-[#2ea44f] bg-[#2ea44f] text-white" : "border-[#e5484d] text-[#e5484d]"}`}>
        {like ? <Heart aria-hidden="true" className="size-7 fill-current" /> : <X aria-hidden="true" className="size-7" />}
      </button>
    );
    body = (
      <div className="flex flex-1 flex-col">
        {title("Swipe the looks")}
        <div className="relative mx-7 flex-1" style={{ minHeight: 300 }}>
          {flying && deck.find((d) => d.id === flying.id) && (
            <div
              key={`flying-${flying.id}`}
              aria-hidden="true"
              className="pointer-events-none absolute inset-0 z-10"
              ref={(el) => {
                if (!el || el.dataset.flown) return;
                el.dataset.flown = "1";
                const to = flying.like ? 1 : -1;
                el.animate(
                  [{ transform: `translateX(${flying.dx}px) rotate(${(flying.dx / 400) * 20}deg)` }, { transform: `translateX(${to * 130}%) rotate(${to * 24}deg)` }],
                  { duration: 220, easing: flying.dx ? "ease-out" : "ease-in", fill: "forwards" },
                ).onfinish = () => setFlying((f) => (f?.id === flying.id ? null : f));
              }}
            >
              <StyleCard style={deck.find((d) => d.id === flying.id)!} stamp={flying.like ? "like" : "skip"} />
            </div>
          )}
          {done ? (
            <p className="absolute inset-0 flex items-center justify-center text-muted-foreground">That’s all of them.</p>
          ) : (
            <>
              {deck[card + 1] && (
                // a veil the colour of the page instead of opacity: the same look without a see-through layer
                <div aria-hidden="true" className="absolute inset-0" style={{ transform: `scale(${0.94 + 0.06 * rise})`, transition: press.current ? "none" : "transform 200ms ease-out" }}>
                  <StyleCard style={deck[card + 1]!} />
                  <div className="pointer-events-none absolute inset-0 rounded-[26px] bg-background" style={{ opacity: 0.4 * (1 - rise), transition: press.current ? "none" : "opacity 200ms ease-out" }} />
                </div>
              )}
              <div
                key={deck[card]!.id} // a new card starts at the centre, not at the last one's dragged offset
                ref={(el) => {
                  if (el && refocus.current) {
                    refocus.current = false;
                    el.focus({ preventScroll: true });
                  }
                  // the card that was behind finishes rising (it had come up only as far as the last card was dragged)
                  if (!el || el.dataset.risen || !flying || flying.rise >= 1) return;
                  el.dataset.risen = "1";
                  el.animate([{ scale: `${0.94 + 0.06 * flying.rise}` }, { scale: "1" }], { duration: 200, easing: "ease-out" });
                }}
                role="group"
                tabIndex={0}
                aria-label={`${deck[card]!.name}: ${deck[card]!.line}. Swipe right or press the right arrow to like, left to skip.`}
                className="absolute inset-0 touch-pan-y cursor-grab rounded-[26px] outline-none focus-visible:ring-2 focus-visible:ring-ring active:cursor-grabbing"
                style={{ transform: `translateX(${drag}px) rotate(${(drag / 400) * 20}deg)`, transition: press.current ? "none" : "transform 200ms ease-out" }}
                onKeyDown={(e) => {
                  if (e.key !== "ArrowRight" && e.key !== "ArrowLeft") return;
                  refocus.current = document.activeElement === e.currentTarget;
                  answer(e.key === "ArrowRight");
                }}
                onPointerDown={(e) => { e.currentTarget.setPointerCapture(e.pointerId); press.current = { x: e.clientX, t: performance.now() }; }}
                onPointerMove={(e) => { if (press.current) setDrag(e.clientX - press.current.x); }}
                onPointerUp={(e) => {
                  const p = press.current;
                  press.current = null;
                  if (!p) return;
                  const dx = e.clientX - p.x, v = dx / Math.max(1, performance.now() - p.t), w = e.currentTarget.offsetWidth;
                  if (dx > w * 0.3 || v > 0.7) answer(true);
                  else if (dx < -w * 0.3 || v < -0.7) answer(false);
                  else setDrag(0);
                }}
                onPointerCancel={() => { press.current = null; setDrag(0); }}
              >
                <StyleCard style={deck[card]!} stamp={drag > 30 ? "like" : drag < -30 ? "skip" : undefined} />
              </div>
            </>
          )}
        </div>
        <div className="flex items-center justify-center gap-[18px] px-6 pb-5 pt-4">
          {round(false)}
          <div className="flex w-24 flex-col items-center gap-1">
            <p className="text-xs text-muted-foreground">{Math.min(card + 1, deck.length)} / {deck.length}</p>
            {answers.length ? (
              <button type="button" onClick={() => { setAnswers((a) => a.slice(0, -1)); setCard((c) => c - 1); setFlying(null); }} className="inline-flex min-h-8 cursor-pointer items-center gap-1 rounded-full bg-foreground/[.07] px-3 text-xs font-medium outline-none focus-visible:ring-2 focus-visible:ring-ring"><Undo2 aria-hidden="true" className="size-3.5" />Undo</button>
            ) : (
              <p className="text-[11px] text-muted-foreground">← skip · like →</p>
            )}
          </div>
          {round(true)}
        </div>
        {done && <div className="px-5 pb-4"><button type="button" onClick={() => setStep(3)} className={SOLID}>Next</button></div>}
      </div>
    );
  } else if (step === 3) body = bodies("Which build is closest to yours?", [["lean", "Lean", "Slim all over"], ["athletic", "Athletic", "Wide shoulders"], ["regular", "Regular", "In between"], ["broad", "Broad", "Big and solid"]], t.shape, (shape) => { setT({ ...t, shape: shape as Taste["shape"] }); setStep(4); }, "Only used to pick cuts that suit you. It stays in this browser.");
  else if (step === 4) body = bodies("And your height?", [["shorter", "Shorter", ""], ["average", "Average", ""], ["tall", "Tall", ""]], t.height, (height) => { setT({ ...t, height: height as Taste["height"] }); setStep(5); });
  else {
    const all = SLOTS.flatMap((s) => closet[s] ?? []).sort((a, b) => Number(isOwn(b)) - Number(isOwn(a))); // the owner's own first
    body = (
      <div className="flex min-h-0 flex-1 flex-col">
        {title("Tap the pieces you love")}
        <ul className="grid flex-1 grid-cols-[repeat(auto-fill,minmax(96px,1fr))] content-start gap-2.5 overflow-y-auto px-4">
          {all.map((g) => {
            const on = loved.has(g.id);
            return (
              <li key={g.id}>
                <button type="button" aria-pressed={on} aria-label={g.name} onClick={() => setLoved((s) => { const x = new Set(s); if (on) x.delete(g.id); else x.add(g.id); return x; })} className={`relative block aspect-[0.8] w-full cursor-pointer rounded-2xl border-2 bg-foreground/5 p-2 outline-none focus-visible:ring-2 focus-visible:ring-ring ${on ? "border-foreground" : "border-transparent"}`}>
                  <span className="relative block size-full"><WornPhoto piece={g} /></span>
                  {on && <Heart aria-hidden="true" className="absolute right-1.5 top-1.5 size-5 fill-current" />}
                </button>
              </li>
            );
          })}
        </ul>
        <div className="px-5 pb-4 pt-3"><button type="button" onClick={finish} className={SOLID}>{loved.size ? `Done (${loved.size})` : "Skip"}</button></div>
      </div>
    );
  }

  return (
    <FullDialog title="Your style" hideTitle onClose={() => onDone(null)} layer="z-[90]">
      <div className="flex min-h-full flex-1 flex-col sm:h-[720px] sm:min-h-0">
        <div className="flex items-center gap-1 px-1 pt-1.5">
          {/* Back goes a step back, as in the app; from the first it closes the quiz */}
          {Array.from({ length: step }, (_, i) => <BackStep key={i} onBack={() => setStep(i)} />)}
          <BackArrow />
          {Array.from({ length: STEPS }, (_, i) => <span key={i} aria-hidden="true" className={`mx-[3px] h-[3px] flex-1 rounded-full ${i <= step ? "bg-foreground/90" : "bg-foreground/15"}`} />)}
          <button type="button" aria-label="Close" onClick={() => onDone(null)} className="flex size-12 cursor-pointer items-center justify-center rounded-full outline-none focus-visible:ring-2 focus-visible:ring-ring"><X aria-hidden="true" className="size-6" /></button>
        </div>
        <p className="sr-only" role="status">Step {step + 1} of {STEPS}</p>
        {body}
      </div>
    </FullDialog>
  );
}

/** What the Stylist learnt: the looks they like, fanned out, what that means, and the notes on the closet. */
export function StyleSheet({ taste, closet, onRetake, onClose }: { taste: Taste; closet: Closet; onRetake: () => void; onClose: () => void }) {
  const [title, line] = styleSummary(taste);
  const liked = STYLES.filter((s) => taste.liked.includes(s.id)).slice(0, 3), notes = wardrobeNotes(closet, taste);
  return (
    <FullDialog title="Your style" hideTitle onClose={onClose}>
      <div className="px-2 pt-2"><BackArrow /></div>
      <div className="flex flex-col gap-1 px-5 pb-6">
        {liked.length > 0 && (
          <div aria-hidden="true" className="relative mx-auto mb-3 h-[150px] w-full">
            {liked.map((s, i) => {
              const off = i - (liked.length - 1) / 2;
              return <div key={s.id} className="absolute left-1/2 top-1/2 h-[138px] w-[100px]" style={{ transform: `translate(calc(-50% + ${off * 70}px), calc(-50% + ${i === 1 ? -6 : 0}px)) rotate(${off * 8}deg)` }}><StyleCard style={s} compact /></div>;
            })}
          </div>
        )}
        <p className="text-center text-2xl font-bold tracking-tight">{title}</p>
        <p className="text-center text-sm text-muted-foreground">{line}</p>
        <p className="mt-4 text-sm font-bold">What I notice</p>
        {notes.length === 0 && <p className="text-[13.5px] text-muted-foreground">Nothing to say yet: your closet looks well balanced.</p>}
        <ul className="flex flex-col gap-1.5">
          {notes.map((n) => <li key={n} className="flex gap-2.5 text-[13.5px] leading-snug"><span aria-hidden="true" className="mt-[7px] size-1 shrink-0 rounded-full bg-muted-foreground" />{n}</li>)}
        </ul>
        <button type="button" onClick={() => { onClose(); onRetake(); }} className={`${OUTLINE} mt-4`}><RefreshCw aria-hidden="true" className="size-[18px]" /> {isEmptyTaste(taste) ? "Teach me your style" : "Take the quiz again"}</button>
      </div>
    </FullDialog>
  );
}
