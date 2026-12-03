"use client";

// Where you are, the weather there, and what you chose to wear on which day (app/lib/day.dart does the same).
// Saved in localStorage ("closet-day-v1").
import * as React from "react";
import type { RailGarment } from "@/components/ui/product-rail-gallery";
import type { DayState } from "./backup.ts";
import type { Closet } from "./catalog";
import { SLOTS, nextPiece, suggestLook, whyLook, type Look, type Slot } from "./stylist.ts";
import { NO_TASTE, type Taste } from "./taste.ts";
import { addDays, dayKey, fetchForecast, parseForecast, place as makePlace, type DayWeather, type Forecast, type Place } from "./weather.ts";

const KEY = "closet-day-v1";
const FRESH_MS = 30 * 60_000;

type Ids = Partial<Record<string, string>>;
type Saved = { fahrenheit: boolean; looks: Record<string, Ids>; place: Place | null; raw: unknown; fetched: number };
const EMPTY: Saved = { fahrenheit: false, looks: {}, place: null, raw: null, fetched: 0 };
const text = (v: unknown): v is string => typeof v === "string";

/** Reads what was saved; anything unreadable is left out. */
function load(): Saved {
  try {
    const j = JSON.parse(localStorage.getItem(KEY) ?? "null") as Record<string, unknown> | null;
    if (!j) return EMPTY;
    const p = j.place as Partial<Place> | null;
    const looks: Saved["looks"] = {};
    for (const [day, ids] of Object.entries((j.looks ?? {}) as Record<string, unknown>)) {
      if (ids && typeof ids === "object") looks[day] = Object.fromEntries(Object.entries(ids).filter((e): e is [string, string] => text(e[1])));
    }
    return {
      fahrenheit: j.fahrenheit === true,
      looks,
      place: p && text(p.name) && typeof p.lat === "number" && typeof p.lon === "number" ? makePlace(p.name, p.lat, p.lon) : null,
      raw: j.raw ?? null,
      fetched: typeof j.fetched === "number" ? j.fetched : 0,
    };
  } catch {
    return EMPTY;
  }
}

const read = (raw: unknown): Forecast | null => {
  try { return raw ? parseForecast(raw) : null; } catch { return null; }
};

export type DayLook = Look<RailGarment>;
export type Day = ReturnType<typeof useDay>;

/** `taste` leans the looks the owner's way. */
export function useDay(closet: Closet, taste: Taste = NO_TASTE) {
  /** null until the page runs in the browser (the server does not know your date). */
  const [now, setNow] = React.useState<Date | null>(null);
  const [saved, setSaved] = React.useState<Saved>(EMPTY);
  const [ideas, setIdeas] = React.useState<Record<string, { shuffle: number; fixed: Ids }>>({});
  /** Pieces a look was asked to be built round ("What goes with this?"): other ideas keep them. */
  const [pins, setPins] = React.useState<Record<string, Ids>>({});
  const [loading, setLoading] = React.useState(false);
  const [error, setError] = React.useState<string | null>(null);
  /** Counts the times you came back to the page: a failed weather request is tried again then. */
  const [visits, setVisits] = React.useState(0);
  const asked = React.useRef(0);

  React.useEffect(() => {
    setSaved(load());
    setNow(new Date());
    const tick = () => setNow(new Date()); // it may be another day by now
    const back = () => { tick(); if (!document.hidden) setVisits((n) => n + 1); };
    const timer = window.setInterval(tick, 60_000);
    document.addEventListener("visibilitychange", back);
    const other = (e: StorageEvent) => { if (e.key === KEY) setSaved(load()); }; // another tab saved
    window.addEventListener("storage", other);
    return () => { window.clearInterval(timer); document.removeEventListener("visibilitychange", back); window.removeEventListener("storage", other); };
  }, []);

  const oldest = now ? dayKey(addDays(now, -30)) : "";

  React.useEffect(() => {
    if (!oldest) return;
    const looks = Object.fromEntries(Object.entries(saved.looks).filter(([day]) => day >= oldest));
    try { localStorage.setItem(KEY, JSON.stringify({ ...saved, looks })); } catch { /* storage full or blocked: keep working in memory */ }
  }, [saved, oldest]); // not each minute: an old tab would write what it has over the others'

  const forecast = React.useMemo(() => read(saved.raw), [saved.raw]);
  const weatherOn = (d: Date): DayWeather | null => forecast?.days.find((w) => w.date === dayKey(d)) ?? null;

  const refresh = React.useCallback(async (p: Place) => {
    const ask = ++asked.current;
    setLoading(true);
    try {
      const raw = await fetchForecast(p);
      parseForecast(raw); // an answer we can't read counts as none
      if (ask !== asked.current) return; // another place was asked for meanwhile
      setSaved((s) => ({ ...s, raw, fetched: Date.now() }));
      setError(null);
    } catch {
      if (ask !== asked.current) return;
      setError("failed");
      setSaved((s) => (s.fetched || !s.raw ? s : { ...s, raw: null })); // still the last place's forecast (setPlace): not this place's weather
    }
    setLoading(false);
  }, []);

  // Gets the weather whenever what we have is older than half an hour, or does not reach today.
  // After a failure it waits until you come back to the page (or press "Try again"), not for the next render.
  const stale = !!now && !!saved.place && (!weatherOn(now) || now.getTime() - saved.fetched > FRESH_MS);
  const day = now ? dayKey(now) : "";
  React.useEffect(() => {
    if (stale && saved.place) void refresh(saved.place);
  }, [stale, day, saved.place, refresh, visits]);

  if (!now) return null;
  const tomorrow = addDays(now, 1);
  const made = new Map<string, DayLook>();

  const wornBefore = (d: Date): DayLook[] =>
    [1, 2].map((i) => {
      const b = addDays(d, -i), ids = saved.looks[dayKey(b)];
      if (ids) {
        const look: DayLook = {};
        for (const slot of SLOTS) { const g = closet[slot]?.find((x) => x.id === ids[slot]); if (g) look[slot] = g; }
        return look;
      }
      return dayKey(b) === dayKey(now) ? lookFor(b) : {}; // tomorrow follows today's idea until you choose
    });

  /** What to wear on a day: what you chose, else the current idea for it. Made once a render: Stylist asks for
   *  tomorrow's look five times (why, wornBefore), and each ask scores the whole closet. */
  function lookFor(d: Date): DayLook {
    const key = dayKey(d), idea = ideas[key];
    let look = made.get(key);
    if (!look) made.set(key, (look = suggestLook(closet, { day: weatherOn(d), seed: key, worn: wornBefore(d), shuffle: idea?.shuffle ?? 0, fixed: saved.looks[key] ?? idea?.fixed ?? {}, taste })));
    return look;
  }

  const ids = (look: DayLook): Ids => Object.fromEntries(Object.entries(look).map(([slot, g]) => [slot, g.id]));
  const chosen = (d: Date) => dayKey(d) in saved.looks;
  const deg = (c: number) => `${Math.round(saved.fahrenheit ? (c * 9) / 5 + 32 : c)}°`;

  return {
    now, tomorrow, forecast, weatherOn, loading, lookFor, chosen, deg,
    place: saved.place,
    fahrenheit: saved.fahrenheit,
    /** Why there is no (fresh) weather, in words for the screen. */
    error: error && (forecast ? "last known weather" : "No weather right now"),
    why: (d: Date) => whyLook(lookFor(d), { day: weatherOn(d), before: dayKey(d) === dayKey(now) ? null : weatherOn(now), worn: wornBefore(d), taste }),
    another: (d: Date) => !chosen(d) && setIdeas((x) => ({ ...x, [dayKey(d)]: { shuffle: (x[dayKey(d)]?.shuffle ?? 0) + 1, fixed: pins[dayKey(d)] ?? {} } })),
    /** "What goes with this?": the idea for a day is built round one piece. False when that day is already chosen. */
    pin: (d: Date, slot: string, id: string) => {
      const key = dayKey(d);
      if (chosen(d)) return false;
      setPins((x) => ({ ...x, [key]: { [slot]: id } }));
      setIdeas((x) => ({ ...x, [key]: { shuffle: 0, fixed: { [slot]: id } } }));
      return true;
    },
    /** Changes one piece of an unchosen look for the next one in the closet; the rest stays. */
    swap: (d: Date, slot: Slot) => {
      const look = lookFor(d), next = nextPiece(closet, look, slot);
      if (!next || chosen(d)) return;
      setIdeas((x) => ({ ...x, [dayKey(d)]: { shuffle: x[dayKey(d)]?.shuffle ?? 0, fixed: { ...ids(look), [slot]: next.id } } }));
    },
    choose: (d: Date) => { const look = ids(lookFor(d)); setSaved((s) => ({ ...s, looks: { ...s.looks, [dayKey(d)]: look } })); },
    unchoose: (d: Date) => {
      const key = dayKey(d), was = saved.looks[key];
      if (!was) return;
      setIdeas((x) => ({ ...x, [key]: { shuffle: x[key]?.shuffle ?? 0, fixed: was } })); // the same look, open to change again
      setSaved((s) => ({ ...s, looks: Object.fromEntries(Object.entries(s.looks).filter(([k]) => k !== key)) }));
    },
    /** What an export holds of the day (the forecast is fetched again). */
    data: { fahrenheit: saved.fahrenheit, looks: saved.looks, place: saved.place } satisfies DayState,
    restore: (d: DayState) => {
      setError(null);
      setIdeas({});
      setPins({});
      setSaved((s) => ({ ...s, ...d, ...(d.place?.lat === s.place?.lat && d.place?.lon === s.place?.lon ? {} : { raw: null, fetched: 0 }) }));
    },
    toggleUnits: () => setSaved((s) => ({ ...s, fahrenheit: !s.fahrenheit })),
    /** The last place's forecast stays (fetched 0 marks it) until the new one is in, so the look and the sky change once,
     *  not to "no weather" and back; it goes if the new one can't be had. */
    setPlace: (p: Place) => { setError(null); setSaved((s) => ({ ...s, place: p, fetched: 0 })); },
    /** The forecast is still the last place's: the new place's is on its way. */
    moving: !!saved.raw && !saved.fetched,
    refresh: () => { if (saved.place) void refresh(saved.place); },
  };
}
