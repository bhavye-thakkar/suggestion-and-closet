"use client";

// Today: the look for today's weather on today's sky. Tap a piece to change it, the sparkles for another idea,
// "Wear this today" to settle it. (app/lib/today.dart)
import * as React from "react";
import { ArrowLeft, Circle, CircleCheck, Ellipsis, Plus, RefreshCw, Settings, Share, Shirt, Sparkles, Undo2, WashingMachine } from "lucide-react";
import { BAR_SPACE } from "@/components/section-bar";
import { goBack } from "./back.ts";
import type { Closet } from "./catalog";
import { GlassButton, GlassMenu, type GlassItem } from "./glass";
import { DayHeadline, OutfitFigure, lookInWords, lookPicture, weekday } from "./outfit";
import { SkyIcon, SkyView, skyLook, type SkyLook } from "./sky";
import { BOTTOM, TOP } from "./stylist.ts";
import type { Day } from "./use-day";
import { skyOf, skyWord, type Sky } from "./weather.ts";

export type LiveDay = NonNullable<Day>;

/** The sky over Today, and whether its text is light. */
export function skyNow(day: LiveDay): { sky: Sky; isDay: boolean; tone: SkyLook } {
  const f = day.forecast, hour = day.now.getHours();
  const sky = f ? skyOf(f.code) : "cloudy", isDay = f ? f.isDay : hour >= 6 && hour < 19;
  return { sky, isDay, tone: skyLook(sky, isDay) };
}

const LINK = "cursor-pointer rounded-full px-2 py-2 underline underline-offset-4 outline-none focus-visible:ring-2 focus-visible:ring-current";

/** The title over the weather in Today's and Stylist's headers: as tall as its tallest state (the title over a link,
 *  22.5 + 35.5 px), so the header, and the figure under it, keep one place whatever the weather line says. */
export const HEADER_TITLE = "flex min-h-[58px] min-w-0 flex-1 flex-col items-center";

/** One line of 13 px text that shrinks to its width instead of wrapping (the app's FittedBox, scaleDown). Everything in it
 *  is sized in em, so the whole line shrinks alike. */
function FitLine({ className, children }: { className: string; children: React.ReactNode }) {
  const ref = React.useRef<HTMLParagraphElement>(null);
  React.useLayoutEffect(() => {
    const el = ref.current;
    if (!el) return;
    const fit = () => {
      el.style.fontSize = "";
      // 13 px times the room over the width, less 1.5% for rounding
      if (el.scrollWidth > el.clientWidth) el.style.fontSize = `${Math.floor((128 * el.clientWidth) / el.scrollWidth) / 10}px`;
    };
    fit();
    const ro = new ResizeObserver(fit);
    ro.observe(el);
    return () => ro.disconnect();
  });
  return <p ref={ref} className={`w-full overflow-hidden whitespace-nowrap text-[13px] ${className}`}>{children}</p>;
}

/** "Rain · 24° · 27° / 19° · Ahmedabad", or the way to get one. `on` is the day described (default: now). */
export function WeatherLine({ day, on, askCity }: { day: LiveDay; on?: Date; askCity: () => void }) {
  const f = day.forecast, w = day.weatherOn(on ?? day.now);
  if (!day.place) return <button type="button" onClick={askCity} className={`text-[13px] font-medium ${LINK}`}>Set your city for the weather</button>;
  if (!f || day.moving) {
    // a new city: its weather is on its way (the last city's still dresses the page until then)
    return day.loading || day.moving
      ? <p className="text-[13px] font-medium opacity-80">Getting the weather…</p>
      : <button type="button" onClick={day.refresh} className={`text-[13px] font-medium ${LINK}`}>{day.error ?? "No weather yet"}. Try again</button>;
  }
  if (on && !w) return <p className="text-[13px] font-medium opacity-80">No forecast for that day yet</p>;
  const code = on && w ? w.code : f.code;
  const parts = [skyWord(code), ...(on ? [] : [day.deg(f.temp)]), ...(w ? [`${day.deg(w.hi)} / ${day.deg(w.lo)}`, ...(w.rainChance > 0 ? [`${w.rainChance}% rain`] : [])] : [])];
  const city = day.place.name.split(",")[0];
  return (
    <div className="w-full text-center">
      <FitLine className="font-medium leading-[18px] opacity-85">
        <SkyIcon code={code} day={!!on || f.isDay} className="mr-[0.3em] inline size-[1.15em] -translate-y-px" />
        {parts.join(" · ")}
      </FitLine>
      <p className="truncate text-xs opacity-65">{day.error ? `${city} · ${day.error}` : city}</p>
    </div>
  );
}

/** The round ⋯ button: the weather, the settings, and what the page adds. */
export function DayMenu({ day, dark, openSettings, extra = [] }: { day: LiveDay; dark: boolean; openSettings: () => void; extra?: GlassItem[] }) {
  const size = "size-5 shrink-0";
  return (
    <GlassMenu
      dark={dark}
      align="end"
      trigger={<GlassButton dark={dark} aria-label="More" className="flex size-12 shrink-0 items-center justify-center"><Ellipsis aria-hidden="true" className="size-6" /></GlassButton>}
      items={[
        ...extra,
        ...(day.place ? [{ label: "Refresh weather", icon: <RefreshCw aria-hidden="true" className={size} />, onSelect: day.refresh }] : []),
        { label: "Settings", icon: <Settings aria-hidden="true" className={size} />, onSelect: openSettings },
      ]}
    />
  );
}

/** The one reason the pill has room for: the rain when there is any, else how warm it is. Always one line, so another idea never changes the pill's height. */
const short = (why: string[]) => (why.find((l) => l.includes("is likely")) ?? why[0] ?? "").split(/(?<=%\))/)[0];

/** `onWash` shows what is in the wash (when that is why there is nothing to wear). */
export function TodayPage({ day, closet, onAdd, askCity, openSettings, onWash }: { day: LiveDay; closet: Closet; onAdd: (category?: string) => void; askCity: () => void; openSettings: () => void; onWash?: () => void }) {
  const { sky, isDay, tone } = skyNow(day), { dark, ink } = tone;
  const now = day.now, look = day.lookFor(now), chosen = day.chosen(now), empty = !look[TOP] && !look[BOTTOM];
  const [note, setNote] = React.useState("");
  const why = day.why(now);

  const share = async () => {
    const w = day.moving ? null : day.weatherOn(now); // a new city's weather isn't known yet: don't share the last one's
    const caption = `${weekday(now)}${w ? ` · ${skyWord(w.code)}, ${day.deg(w.hi)}` : ""}`;
    setNote("");
    try {
      const file = new File([await lookPicture({ look, day: now, sky, isDay, caption })], "todays-look.png", { type: "image/png" });
      const data = { files: [file], text: `${caption}: ${lookInWords(look)}` };
      if (navigator.canShare?.(data)) { await navigator.share(data); return; }
      const url = URL.createObjectURL(file), a = document.createElement("a");
      a.href = url;
      a.download = file.name;
      a.click();
      window.setTimeout(() => URL.revokeObjectURL(url), 10_000);
      setNote("Saved as a picture.");
    } catch (e) {
      if (!(e instanceof DOMException && e.name === "AbortError")) setNote("Could not share the look.");
    }
  };

  return (
    <main className="relative isolate flex min-h-svh flex-col items-center" style={{ color: ink, paddingBottom: BAR_SPACE, paddingTop: "env(safe-area-inset-top)" }}>
      <SkyView sky={sky} day={isDay} />
      <header className="flex w-full items-center gap-2 px-4 pt-3">
        <GlassButton dark={dark} aria-label="Back" onClick={goBack} className="flex size-12 shrink-0 items-center justify-center"><ArrowLeft aria-hidden="true" className="size-6" /></GlassButton>
        <div className={HEADER_TITLE}>
          <h1 className="text-lg font-semibold leading-tight">Today’s wear</h1>
          <WeatherLine day={day} askCity={askCity} />
        </div>
        <DayMenu day={day} dark={dark} openSettings={openSettings} extra={chosen ? [{ label: "Change today’s look", icon: <Undo2 aria-hidden="true" className="size-5 shrink-0" />, onSelect: () => day.unchoose(now) }] : []} />
      </header>

      <section aria-label="Today’s look" className="relative flex min-h-[220px] w-full max-w-[560px] flex-1 items-center justify-center">
        <DayHeadline day={now} ink={ink} words={empty ? ["YOUR", "FIRST", "LOOK"] : undefined} />
        {empty ? (
          // clothes but none clean: the wash; no clothes: the first piece (app/lib/today.dart _Empty)
          (closet[TOP]?.length || closet[BOTTOM]?.length) && onWash ? (
            <div className="relative flex flex-col items-center gap-1.5 px-7 text-center">
              <p className="mt-2.5 text-xl font-bold">Everything is in the wash.</p>
              <p className="text-sm leading-snug opacity-75">Mark something clean and a look comes together.</p>
              <GlassButton dark={dark} onClick={onWash} className="mt-2 flex items-center gap-2 px-5 py-3 text-[15px] font-semibold"><WashingMachine aria-hidden="true" className="size-5" /> See the wash</GlassButton>
            </div>
          ) : (
            <div className="relative flex flex-col items-center gap-1.5 px-7 text-center">
              <Shirt aria-hidden="true" className="size-[54px] opacity-85" strokeWidth={1.4} />
              <p className="mt-2.5 text-xl font-bold">Good outfits start here.</p>
              <p className="text-sm leading-snug opacity-75">Add a few pieces you wear, at least a top and a bottom, and a look comes together.</p>
              <GlassButton dark={dark} onClick={() => onAdd()} className="mt-2 flex items-center gap-2 px-5 py-3 text-[15px] font-semibold"><Plus aria-hidden="true" className="size-5" /> Add your first piece</GlassButton>
            </div>
          )
        ) : (
          // absolute, so the figure takes the height there is instead of asking for more
          <div className="absolute inset-x-4 inset-y-2"><OutfitFigure look={look} dark={dark} onTap={chosen ? undefined : (slot) => day.swap(now, slot)} onAdd={(slot) => onAdd(slot)} /></div>
        )}
      </section>

      <div className="flex w-full flex-col items-center gap-3 px-5">
        <GlassButton dark={dark} radius={34} disabled={empty || chosen} onClick={() => { navigator.vibrate?.(12); day.choose(now); }} className="flex min-h-[66px] max-w-full flex-col items-center justify-center px-6 py-2.5 text-center">
          <span className="flex items-center gap-2.5 text-[16.5px] font-semibold">
            {chosen ? <CircleCheck aria-hidden="true" className="size-5 shrink-0" /> : <Circle aria-hidden="true" className="size-5 shrink-0" />}
            {chosen ? "You selected this for today." : "Wear this today"}
          </span>
          <span className="text-[13px] opacity-75">{chosen ? "Come back tomorrow for a new suggestion." : short(why)}</span>
        </GlassButton>
        <div className="flex items-center gap-2.5">
          <GlassButton dark={dark} disabled={chosen || (closet[TOP]?.length ?? 0) < 2} onClick={() => day.another(now)} aria-label="Another idea" title="Another idea" className="flex size-12 shrink-0 items-center justify-center disabled:[&>svg]:opacity-35">
            <Sparkles aria-hidden="true" className="size-[22px]" />
          </GlassButton>
          <GlassButton dark={dark} disabled={empty} onClick={() => void share()} className="flex min-h-12 items-center gap-2.5 px-5 text-base font-semibold">
            <Share aria-hidden="true" className="size-5 shrink-0" /> Share today’s look
          </GlassButton>
        </div>
        <p role="status" className="sr-only">{chosen ? "You selected this for today." : ""}</p>
        {note && <p role="status" className="text-[13px] opacity-80">{note}</p>}
      </div>
    </main>
  );
}
