"use client";

// Stylist: what to wear next. Tomorrow's weather, the look for it and why, ready to be planned. (app/lib/stylist_page.dart)
import * as React from "react";
import { ArrowLeft, CalendarCheck, CircleCheck, Plus, Sparkles } from "lucide-react";
import { BAR_SPACE } from "@/components/section-bar";
import { goBack } from "./back.ts";
import type { Closet } from "./catalog";
import { GlassButton, PRESS, Rim, glassStyle } from "./glass";
import { OutfitFigure, WornPhoto, monthOf, weekday } from "./outfit";
import { SkyView, skyLook } from "./sky";
import { SLOTS, SLOT_NAMES, SLOT_TITLES, TOP, WATCH } from "./stylist.ts";
import { DayMenu, HEADER_TITLE, WeatherLine, type LiveDay } from "./today";
import { skyOf, type Sky } from "./weather.ts";

/** The sky Stylist stands on: tomorrow's, by day. */
export function skyTomorrow(day: LiveDay) {
  const w = day.weatherOn(day.tomorrow), sky: Sky = w ? skyOf(w.code) : "cloudy";
  return { sky, tone: skyLook(sky, true) };
}

/** `onStyle` opens what the Stylist learnt of the owner's taste (and its quiz). */
export function StylistPage({ day, closet, onAdd, askCity, openSettings, onStyle }: { day: LiveDay; closet: Closet; onAdd: (category?: string) => void; askCity: () => void; openSettings: () => void; onStyle?: () => void }) {
  const { sky, tone } = skyTomorrow(day), { dark, ink } = tone;
  const when = day.tomorrow, look = day.lookFor(when), planned = day.chosen(when), empty = !SLOTS.some((s) => look[s]);

  const card = (children: React.ReactNode, className: string, label?: string) => (
    <section aria-label={label} className={`relative ${className}`} style={glassStyle(dark, { blur: false, radius: 24 })}>
      <Rim dark={dark} radius={24} />
      {children}
    </section>
  );
  const button = "flex min-h-12 flex-1 items-center justify-center gap-2 px-3 py-2.5 text-[15px] font-semibold";

  return (
    // fills the screen exactly; a short one (or large text) scrolls instead
    <main className="relative isolate flex min-h-svh flex-col px-4" style={{ color: ink, paddingBottom: BAR_SPACE, paddingTop: "calc(12px + env(safe-area-inset-top))" }}>
      <SkyView sky={sky} day />
      <header className="flex items-center gap-2">
        <GlassButton dark={dark} aria-label="Back" onClick={goBack} className="flex size-12 shrink-0 items-center justify-center"><ArrowLeft aria-hidden="true" className="size-6" /></GlassButton>
        <div className={HEADER_TITLE}>
          <h1 className="text-lg font-semibold leading-tight">Wear next</h1>
          <WeatherLine day={day} on={when} askCity={askCity} />
        </div>
        <DayMenu day={day} dark={dark} openSettings={openSettings} extra={onStyle ? [{ label: "Your style", icon: <Sparkles aria-hidden="true" className="size-5 shrink-0" />, onSelect: onStyle }] : []} />
      </header>

      <div className="mx-auto flex w-full max-w-[960px] flex-1 flex-col gap-3 pt-3 min-[840px]:grid min-[840px]:grid-cols-[minmax(0,1fr)_340px] min-[840px]:grid-rows-[auto_minmax(300px,1fr)] min-[840px]:gap-x-4">
        <h2 className="text-[22px] font-bold leading-tight tracking-tight min-[840px]:col-span-2">Tomorrow, {weekday(when)} {when.getDate()} {monthOf(when)}</h2>
        {empty ? (
          card(
            <div className="relative flex flex-col items-center gap-3 text-center">
              <p className="text-[15px]">Add a few pieces and the Stylist has something to work with.</p>
              <GlassButton dark={dark} onClick={() => onAdd()} className="flex min-h-12 items-center gap-2 px-5 text-[15px] font-semibold"><Plus aria-hidden="true" className="size-5" /> Add a piece</GlassButton>
            </div>,
            "p-4 min-[840px]:col-span-2 min-[840px]:self-start",
          )
        ) : (
          <>
            {card(
              <div className="relative flex min-h-0 flex-1 gap-3">
                <div className="relative w-[clamp(96px,38%,230px)] shrink-0">
                  <div className="absolute inset-0"><OutfitFigure look={look} onTap={planned ? undefined : (slot) => day.swap(when, slot)} /></div>
                </div>
                {/* always these five, in this order, whatever the idea */}
                <ul className="flex min-w-0 flex-1 flex-col justify-evenly">
                  {SLOTS.map((slot) => {
                    const g = look[slot];
                    return (
                      <li key={slot}>
                        <button type="button" disabled={planned && !!g} onClick={() => (g ? day.swap(when, slot) : onAdd(slot))} aria-label={!g ? `Add ${SLOT_NAMES[slot]}` : planned ? `${SLOT_TITLES[slot]}: ${g.name}` : `${g.name}. Change ${SLOT_NAMES[slot]}`} className={`flex min-h-[50px] w-full items-center gap-2.5 rounded-2xl text-left ${PRESS}`}>
                          <span className="flex h-11 w-10 shrink-0 items-center justify-center overflow-hidden">{g ? <WornPhoto piece={g} cover={slot === WATCH} /> : <Plus aria-hidden="true" className="size-5 opacity-60" />}</span>
                          <span className="min-w-0">
                            <span className="block text-[11px] font-semibold leading-tight opacity-60">{SLOT_TITLES[slot]}</span>
                            <span className="line-clamp-2 text-[13.5px] font-medium leading-tight">{g?.name ?? "None yet"}</span>
                          </span>
                        </button>
                      </li>
                    );
                  })}
                </ul>
              </div>,
              "flex min-h-[300px] flex-1 flex-col py-3 pl-4 pr-3",
              "Tomorrow’s look",
            )}
            <div className="flex flex-col gap-3">
              <div className="flex gap-2.5">
                {planned ? (
                  <GlassButton dark={dark} onClick={() => day.unchoose(when)} className={button}><CircleCheck aria-hidden="true" className="size-5 shrink-0" /> Planned for tomorrow. Change it</GlassButton>
                ) : (
                  <>
                    <GlassButton dark={dark} disabled={(closet[TOP]?.length ?? 0) < 2} onClick={() => day.another(when)} className={button}><Sparkles aria-hidden="true" className="size-[19px] shrink-0" /> Another idea</GlassButton>
                    <GlassButton dark={dark} tint={ink} onClick={() => { navigator.vibrate?.(12); day.choose(when); }} className={button} style={{ color: dark ? "#0a0a0a" : "#fff", backgroundImage: `linear-gradient(to bottom, rgba(255,255,255,.22), rgba(255,255,255,0) 60%), linear-gradient(${ink},${ink})` }}><CalendarCheck aria-hidden="true" className="size-[19px] shrink-0" /> Wear tomorrow</GlassButton>
                  </>
                )}
              </div>
              {/* one height for every idea, so nothing around it moves; a longer list scrolls inside */}
              {card(
                <div className="relative">
                  <h3 className="mb-1 text-sm font-bold">Why this</h3>
                  <ul className="flex flex-col gap-1">
                    {day.why(when).map((line) => (
                      <li key={line} className="flex gap-2.5 text-[13.5px] leading-snug opacity-90">
                        <span aria-hidden="true" className="mt-[7px] size-1 shrink-0 rounded-full bg-current opacity-60" />
                        {line}
                      </li>
                    ))}
                  </ul>
                </div>,
                "h-[150px] overflow-y-auto px-4 py-3 min-[840px]:h-auto min-[840px]:min-h-32 min-[840px]:flex-1",
              )}
            </div>
          </>
        )}
      </div>
    </main>
  );
}
