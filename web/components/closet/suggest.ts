// What "Ask AI to pick" tells the backend: the twin of briefFor and wearable in the app (chatgpt_sheet.dart, suggest.dart).
// Names and words: no pictures, no place. The message itself and the reading of the answer are the backend's
// (backend/src/suggest.rs), the one copy on this side.
import { readLook, soldAt, type Product, type Want } from "./shop.ts";
import { SLOTS, offered, weatherMiss, type Piece } from "./stylist.ts";
import type { DayWeather } from "./weather.ts";

export type Brief = {
  want: string; maxPrice?: number; size?: string; day?: string;
  finds: { name: string; brand?: string; store: string; price: number; colour?: string }[];
  closet: { id: string; slot: string; name: string; colour?: string; pattern?: string }[];
};
export type Pick = { find: number; wear: string[]; why: string };
export type Suggestion = { picks: Pick[]; none: string | null; ignored: string[]; model: string };

/** "34° / 26°, rain 10%"; °C, as the rules read it. */
export const dayWords = (d: DayWeather) => `${Math.round(d.hi)}° / ${Math.round(d.lo)}°, rain ${d.rainChance}%`;

/** The pieces that can be worn on `day`: not in the wash, away or on their way, and for its weather when it is known. */
export const wearable = (closet: Record<string, Piece[]>, day: DayWeather | null): Brief["closet"] =>
  SLOTS.flatMap((slot) => (closet[slot] ?? [])
    .filter((g) => offered(g) && (!day || !weatherMiss(slot, g, day)))
    .map((g) => ({ id: g.id, slot, name: g.name, colour: g.colour, pattern: g.pattern }))).slice(0, 150);

/** The first 20 of `finds` whose price is known, with what is said of them. */
export function briefFor(w: Want, finds: Product[], closet: Record<string, Piece[]>, day: DayWeather | null): { brief: Brief; finds: Product[] } {
  const some = finds.filter((p) => p.price > 0).slice(0, 20);
  return {
    finds: some,
    brief: {
      want: w.words, maxPrice: w.maxPrice, size: w.size, day: day ? dayWords(day) : undefined,
      finds: some.map((p) => ({ name: p.name, brand: p.brand, store: soldAt(p.store), price: p.price, colour: readLook(p).colour ?? p.colour })),
      closet: wearable(closet, day),
    },
  };
}
