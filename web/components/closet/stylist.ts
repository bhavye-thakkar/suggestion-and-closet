// Picks a look from the closet for one day's weather. Plain rules, no network: the app has the same ones
// (app/lib/stylist.dart), and both are checked against app/test/stylist_cases.json (npm run check:stylist).
//
// ponytail: warmth, rain and colour are read from a piece's words ("Hoodie", "suede", "Olive").
// A piece whose words say nothing counts as middling; add fields to the Add form if that is too blunt.
import { NO_TASTE, STYLES, hasStyle, isEmptyTaste, pieceWords, tasteScore, type Taste } from "./taste.ts";
import { feels, isWet, skyOf, type DayWeather } from "./weather.ts";

/** The order a look is always shown in. */
export const SLOTS = ["tees-shirts", "bottom-wear", "watches", "socks", "shoes"] as const;
export type Slot = (typeof SLOTS)[number];
const [TOP, BOTTOM, WATCH, SOCKS, SHOES] = SLOTS;
export { TOP, BOTTOM, SOCKS, SHOES, WATCH };
export const SLOT_TITLES: Record<Slot, string> = { "tees-shirts": "Shirt", "bottom-wear": "Bottoms", watches: "Watch", socks: "Socks", shoes: "Shoes" };
export const SLOT_NAMES: Record<Slot, string> = { "tees-shirts": "top", "bottom-wear": "bottoms", socks: "socks", shoes: "shoes", watches: "watch" };

/** The part of a garment the rules read. */
export type Piece = { id: string; name: string; description?: string; details?: string[]; image?: string; color?: string; type?: string; colour?: string; pattern?: string; fit?: string; tags?: string[]; status?: string };
/** One piece per slot (a slot whose category is empty is missing). */
export type Look<P extends Piece = Piece> = Partial<Record<Slot, P>>;
type Closet<P extends Piece> = Record<string, P[]>;

// ---- what a piece's words say ------------------------------------------------------------------

// First match wins, so the more telling word stands first. Warmth: 0.5 = beachwear … 4.5 = winter coat.
const WARMTH: Partial<Record<Slot, [RegExp, number][]>> = {
  "tees-shirts": [
    [/\b(coat|parka|puffer)\b/, 4.5],
    [/\b(jacket|cardigan|sweater|jumper|wool|lambswool)\b/, 4],
    [/\b(hoodie|sweatshirt|sweat|fleece)\b/, 3.5],
    [/\b(tank|sleeveless|vest)\b/, 0.5],
    [/\b(linen|short sleeve)/, 0.8],
    [/\b(tee|t-shirt|tshirt|polo)\b/, 1],
    [/\b(henley|breton|long sleeve|shirt|oxford|flannel|knit)\b/, 2.1],
  ],
  "bottom-wear": [
    [/\b(shorts?|skirt)\b/, 1],
    [/\b(wool|corduroy|cord|thermal|fleece)\b/, 3.4],
    [/\b(linen)\b/, 1.3],
    [/\b(jeans?|denim)\b/, 2.5],
    [/\b(chinos?|trousers?|pants|joggers?)\b/, 2],
  ],
  socks: [
    [/\b(hiking|merino|wool|thermal)\b/, 3.2],
    [/\b(ankle|no-show|liner)\b/, 1],
  ],
  shoes: [
    [/\b(sandals?|slides?|flip)/, 0.6],
    [/\b(boots?|chelsea)\b/, 3],
    [/\b(runners?|running|loafers?)\b/, 1.7],
  ],
};

// How dressed-up a piece is, 0 … 2.
const FORMAL: [RegExp, number][] = [
  [/\b(hoodie|shorts|running|runners?|smartwatch|cargo|joggers?|sandals?)\b/, 0],
  [/\b(graphic|oversized|sweat|sweatshirt)\b/, 0.2],
  [/\b(oxford|blazer|dress|loafers?)\b/, 1.7],
  [/\b(chelsea|chinos?|cardigan)\b/, 1.3],
  [/\b(chronograph|polo)\b/, 1],
  [/\b(shirt|diver|breton|henley|jeans?|sneakers?)\b/, 0.8],
  [/\b(tee|t-shirt)\b/, 0.4],
];

const RAIN_BAD = /\b(suede|canvas|leather sole|silk|linen)\b/;
const RAIN_GOOD = /\b(water resistant|waterproof|diver|gore|rubber|ripstop|fleece)\b/;
const PALE = /\b(white|bone|cream|khaki|light wash|oatmeal|beige)\b/;

// Colour families; the first five are calm and go with anything.
const COLOUR: [string, RegExp][] = [
  ["black", /\b(black|charcoal)\b/],
  ["grey", /\b(gr[ea]y|heather|steel)\b/],
  ["light", /\b(white|bone|cream|oat|oatmeal|ivory)\b/],
  ["tan", /\b(khaki|tan|beige|sand|camel|brown)\b/],
  ["blue", /\b(navy|indigo|denim|midnight|light wash|blue)\b/],
  ["sky", /\b(sky)\b/],
  ["green", /\b(olive|forest|green|sage|teal|turquoise)\b/],
  ["purple", /\b(lilac|purple|lavender|plum)\b/],
  ["red", /\b(brick|red|burgundy|rust|maroon)\b/],
  ["yellow", /\b(ochre|yellow|mustard|volt|gold)\b/],
  ["pink", /\b(pink|rose|coral|orange)\b/],
];
const CALM = new Set(["black", "grey", "light", "tan", "blue"]);

const words = (g: Piece) => pieceWords(g);
/** In the wash, put away or on its way: not offered (a piece already chosen stays). */
export const offered = (g: Piece) => g.status !== "washing" && g.status !== "unavailable" && g.status !== "arriving";
const match = <T,>(rules: readonly (readonly [RegExp, T])[], text: string): T | undefined => rules.find(([re]) => re.test(text))?.[1];
/** The name speaks first; the description only when the name says nothing. Read once per piece and rule list. */
const READ = new WeakMap<Piece, Map<object, unknown>>();
const read = <T,>(g: Piece, rules: readonly (readonly [RegExp, T])[]): T | undefined => {
  let seen = READ.get(g);
  if (!seen) READ.set(g, (seen = new Map()));
  if (!seen.has(rules)) seen.set(rules, match(rules, g.name.toLowerCase()) ?? match(rules, words(g)));
  return seen.get(rules) as T | undefined;
};

const NO_RULES: readonly (readonly [RegExp, number])[] = []; // one list, so the read cache keys on it once
export const warmthOf = (slot: Slot, g: Piece) => read(g, WARMTH[slot] ?? NO_RULES) ?? 2;
export const formalOf = (g: Piece) => read(g, FORMAL) ?? 0.7;
const COLOUR_RULES = COLOUR.map(([name, re]) => [re, name] as const);
export const colourOf = (g: Piece) => read(g, COLOUR_RULES);

// ---- scores ------------------------------------------------------------------------------------

const between = (v: number, lo: number, hi: number) => Math.max(lo, Math.min(hi, v));
/** The warmth a top / a bottom should have when it feels like f °C. */
export const topWarmthFor = (f: number) => between(4.5 - (f - 2) * 0.1286, 0.8, 4.5);
export const bottomWarmthFor = (f: number) => between(3.3 - (f - 5) * 0.085, 0.9, 3.5);

/** A steady little nudge (0 … 0.35) from the day and the piece, so equal pieces take turns. */
function nudge(seed: string, id: string) {
  let h = 2166136261;
  const s = `${seed}|${id}`;
  for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619) >>> 0;
  return ((h % 1000) / 1000) * 0.35;
}

/** Why `g` isn't for `day`, in words; null when it is. Warmth and rain only: no taste, no turns (what the AI is told of the
 *  closet is checked with it, suggest.ts; suggestLook doesn't use it). */
export function weatherMiss(slot: Slot, g: Piece, day: DayWeather): string | null {
  const want = slot === TOP ? topWarmthFor(feels(day)) : slot === BOTTOM ? bottomWarmthFor(feels(day)) : null, off = want == null ? 0 : warmthOf(slot, g) - want;
  if (off >= 1.5) return `too warm for ${Math.round(day.hi)}°`;
  if (off <= -1.5) return `too thin for ${Math.round(day.lo)}°`;
  const text = words(g);
  return isWet(day) && (RAIN_BAD.test(text) || (slot === SHOES && /\bloafers?\b/.test(text)) || (slot === WATCH && /\bleather\b/.test(text))) ? "not for rain" : null;
}

/** Mild and dry: what we dress for when there is no forecast. */
const NO_WEATHER: DayWeather = { date: "", code: 2, hi: 26, lo: 20, feelsHi: 26, feelsLo: 20, rainChance: 0, wind: 0 };

function own(slot: Slot, g: Piece, day: DayWeather, seed: string, worn: Look[], taste: Taste) {
  let s = nudge(seed, g.id) + tasteScore(taste, g, colourOf(g), slot === TOP || slot === BOTTOM);
  if (g.status === "worn") s -= 1; // on the chair: worn lately
  const text = words(g), f = feels(day);
  if (slot === TOP) s -= Math.abs(warmthOf(slot, g) - topWarmthFor(f)) * 1.5;
  else if (slot === BOTTOM) s -= Math.abs(warmthOf(slot, g) - bottomWarmthFor(f)) * 1.2;
  else if (slot !== WATCH) s -= Math.abs(warmthOf(slot, g) - bottomWarmthFor(f)) * 0.6;
  if (isWet(day)) {
    if (RAIN_BAD.test(text)) s -= 2.5;
    if (slot === SHOES && /\bloafers?\b/.test(text)) s -= 1.5;
    if (slot === WATCH && /\bleather\b/.test(text)) s -= 2;
    if (slot !== WATCH && slot !== SOCKS && PALE.test(g.name.toLowerCase())) s -= 1;
    if (RAIN_GOOD.test(text)) s += 0.8;
  }
  if (slot === TOP && !isWet(day) && f >= 30 && colourOf(g) === "black") s -= 0.8; // black in hot sun
  // yesterday's clothes rest, and so (less) do the day before's
  const REST: Record<Slot, [number, number]> = { "tees-shirts": [3, 1.4], "bottom-wear": [1.1, 0.4], socks: [2, 0.5], shoes: [0.3, 0], watches: [0.3, 0] };
  worn.slice(0, 2).forEach((look, i) => {
    if (look[slot]?.id === g.id) s -= REST[slot][i] ?? 0;
  });
  return s;
}

/** How well two pieces sit together: how dressed-up each is, and their colour families (shop.ts reads it too). */
export function pairScore(a: Piece, b: Piece) {
  let s = -Math.abs(formalOf(a) - formalOf(b)) * 0.8;
  const ca = colourOf(a), cb = colourOf(b);
  if (!ca || !cb) return s;
  if (ca === cb) return s - 1.2;
  const loud = [ca, cb].filter((c) => !CALM.has(c)).length;
  if (loud === 2) return s - 1.2;
  if (loud === 1) s += 0.4;
  const pair = new Set([ca, cb]);
  if (pair.has("light") && (pair.has("black") || pair.has("blue"))) s += 0.4;
  return s;
}

function best<P>(from: P[], score: (p: P) => number): P | undefined {
  let out: P | undefined, top = -Infinity;
  for (const p of from) {
    const s = score(p);
    if (s > top) { top = s; out = p; }
  }
  return out;
}

export type SuggestOptions = { day?: DayWeather | null; seed: string; worn?: Look[]; shuffle?: number; fixed?: Partial<Record<string, string>>; taste?: Taste };

/** The look for a day. `fixed` pieces (slot → id) stay; `shuffle` 1, 2, 3… are other ideas, each with another top. `worn` are the last days' looks, the latest first. `taste` leans it the owner's way. Pieces in the wash or put away are left out, unless fixed. */
export function suggestLook<P extends Piece>(closet: Closet<P>, { day, seed, worn = [], shuffle = 0, fixed = {}, taste = NO_TASTE }: SuggestOptions): Look<P> {
  const w = day ?? NO_WEATHER;
  const of = (slot: Slot): P[] => {
    const all = closet[slot] ?? [];
    const keep = all.filter((g) => g.id === fixed[slot]);
    return keep.length ? keep : all.filter(offered);
  };
  const pool = Object.fromEntries(SLOTS.map((slot) => [slot, of(slot)])) as Record<Slot, P[]>;
  const score = new Map<string, number>();
  for (const slot of SLOTS) for (const g of pool[slot]) score.set(g.id, own(slot, g, w, seed, worn, taste));
  const base = (g: P) => score.get(g.id) ?? 0;
  /** What suits the day in a slot: within `margin` of its best piece, but never fewer than `least` pieces. */
  const suits = (slot: Slot, margin: number, least: number) => {
    const all = pool[slot], scores = all.map(base).sort((a, b) => b - a);
    if (all.length <= least) return all;
    const cut = Math.min(scores[0]! - margin, scores[least - 1]!);
    return all.filter((g) => base(g) >= cut);
  };
  const fit: Record<Slot, P[]> = { "tees-shirts": suits(TOP, 2, 3), "bottom-wear": suits(BOTTOM, 1, 2), watches: suits(WATCH, 1.2, 2), socks: suits(SOCKS, 0.5, 2), shoes: suits(SHOES, 0.4, 2) };

  // Each idea leans away from the bottoms, socks, shoes and watches the ideas before it used.
  const used = new Map<string, number>();
  const again = (g: P) => Math.min(used.get(g.id) ?? 0, 2) * 0.5;
  const bottomFor = (t: P | undefined) => best(fit[BOTTOM], (b) => base(b) + (t ? pairScore(t, b) : 0) - again(b));

  // the tops, the one with the best bottoms first
  const ranked = fit[TOP]
    .map((t) => {
      const b = bottomFor(t);
      return { t, s: base(t) + (b ? base(b) + pairScore(t, b) : 0) };
    })
    .sort((x, y) => y.s - x.s);

  const idea = (n: number): Look<P> => {
    const top = ranked.length ? ranked[n % ranked.length]!.t : undefined, bottom = bottomFor(top);
    const look: Look<P> = {};
    if (top) look[TOP] = top;
    if (bottom) look[BOTTOM] = bottom;
    for (const slot of [WATCH, SOCKS, SHOES]) {
      const g = best(fit[slot], (x) => {
        let s = base(x) - again(x);
        // socks and watches are small: only how dressed-up they are has to agree
        for (const o of [top, bottom]) if (o) s -= Math.abs(formalOf(x) - formalOf(o)) * (slot === SOCKS ? 0.2 : 0.7);
        return s;
      });
      if (g) look[slot] = g;
    }
    return look;
  };

  let look = idea(0);
  // ponytail: walks every idea before this one; they start over after 24 (or once per top)
  for (let n = 1; n <= shuffle % Math.max(24, ranked.length); n++) {
    for (const g of Object.values(look)) used.set(g.id, (used.get(g.id) ?? 0) + 1);
    look = idea(n);
  }
  return look;
}

/** The piece after the look's own in a slot, in the order it hangs in the closet, skipping what is in the wash or put away (undefined: nothing to change to). */
export function nextPiece<P extends Piece>(closet: Closet<P>, look: Look<P>, slot: Slot): P | undefined {
  const all = closet[slot] ?? [];
  const at = all.findIndex((g) => g.id === look[slot]?.id);
  for (let i = 1; i < all.length; i++) {
    const g = all[(at + i) % all.length]!;
    if (offered(g) && g.id !== look[slot]?.id) return g;
  }
  return undefined;
}

const short = (g: Piece) => (g.name.split("·")[0] ?? g.name).trim().toLowerCase();
const degrees = (n: number) => `${Math.round(n)}°`;

/** Why this look, in a few short lines. `before` is the day it follows (for the Stylist's tomorrow). */
export function whyLook(look: Look, { day, before, worn = [], taste = NO_TASTE }: { day?: DayWeather | null; before?: DayWeather | null; worn?: Look[]; taste?: Taste }): string[] {
  const out: string[] = [];
  const top = look[TOP], bottom = look[BOTTOM], shoes = look[SHOES];
  if (!day) out.push("No forecast yet, so this is for a mild, dry day.");
  else {
    const f = feels(day);
    out.push(f >= 32 ? "Hot: light and breathable." : f >= 26 ? "Warm: nothing heavy." : f >= 20 ? "Mild: one easy layer." : f >= 13 ? "Cool: a warmer layer." : "Cold: a thick, warm layer.");
    if (before && Math.abs(f - feels(before)) >= 3) out.push(`${degrees(Math.abs(f - feels(before)))} ${f > feels(before) ? "warmer" : "cooler"} than today.`);
    if (isWet(day)) {
      const wet = `${skyOf(day.code) === "snow" ? "Snow" : "Rain"} is likely (${day.rainChance}%)`;
      out.push(!shoes ? `${wet}.` : RAIN_BAD.test(words(shoes)) ? `${wet}, and your ${short(shoes)} won’t like it.` : `${wet}: your ${short(shoes)} can take it.`);
    }
    if (day.wind >= 38) out.push(`Windy, up to ${Math.round(day.wind)} km/h.`);
  }
  if (top && bottom) {
    const a = colourOf(top), b = colourOf(bottom);
    if (a && b && a !== b) out.push(CALM.has(a) && CALM.has(b) ? "Calm colours that sit well together." : "One colour, the rest calm.");
  }
  if (!isEmptyTaste(taste)) {
    const loved = SLOTS.map((s) => look[s]).find((g) => g && taste.loved.includes(g.id));
    const style = STYLES.find((st) => taste.liked.includes(st.id) && [top, bottom].some((g) => g && hasStyle(st, g, colourOf(g))));
    if (loved) out.push(`With your ${short(loved)}, one you love.`);
    else if (style) out.push(`Leans ${style.name}, as you like.`);
  }
  const rested = worn[0]?.[TOP];
  if (rested && top && rested.id !== top.id) out.push(`Your ${short(rested)} gets a rest.`);
  return out;
}

// ---- what the Stylist notices ------------------------------------------------------------------

/** A piece the owner added, not one the closet came with. */
export const isOwn = (g: Piece) => g.id.startsWith("mine-") || g.id.startsWith("own-");
const count = (n: number, one: string) => `${n} ${n === 1 ? one : `${one}s`}`;
const FAMILY_WORDS: Record<string, string> = { black: "black", grey: "grey", light: "white or cream", tan: "brown or beige", blue: "blue", sky: "sky blue", green: "green", purple: "purple", red: "red", yellow: "yellow", pink: "pink or orange" };

/** What the Stylist notices about the closet, at most four short lines, the most useful first. */
export function wardrobeNotes(closet: Closet<Piece>, taste: Taste = NO_TASTE): string[] {
  const all = SLOTS.flatMap((slot) => closet[slot] ?? []);
  const out: string[] = [];
  const mine = all.filter(isOwn).length;
  if (mine < 3) out.push(`Add ${count(3 - mine, "more piece")} of your own and I’ll notice more about your wardrobe.`);
  const wash = all.filter((g) => g.status === "washing").length, chair = all.filter((g) => g.status === "worn").length;
  if (wash > 0) out.push(`${count(wash, "piece")} in the wash.`);
  if (chair > 0) out.push(`${count(chair, "piece")} on the chair: wear ${chair === 1 ? "it" : "them"} again or wash ${chair === 1 ? "it" : "them"}.`);
  const tops = (closet[TOP] ?? []).filter(offered), bottoms = (closet[BOTTOM] ?? []).filter(offered);
  if (tops.length >= 2 * bottoms.length + 2) out.push(`${tops.length} tops but ${count(bottoms.length, "bottom")}: one more pair makes ${tops.length} more looks.`);
  const shoes = (closet[SHOES] ?? []).filter(offered);
  if (shoes.length && shoes.every((g) => RAIN_BAD.test(words(g)) || /\bloafers?\b/.test(words(g)))) out.push("None of your shoes like rain.");
  if (tops.length && tops.every((g) => warmthOf(TOP, g) < 3.5)) out.push("Nothing warm for a cold day: a sweater or a hoodie would do.");
  const families = new Map<string, number>();
  for (const g of tops) {
    const c = colourOf(g);
    if (c) families.set(c, (families.get(c) ?? 0) + 1);
  }
  for (const [name] of COLOUR) if (tops.length >= 4 && (families.get(name) ?? 0) * 10 >= tops.length * 6) out.push(`Most of your tops are ${FAMILY_WORDS[name]}.`);
  for (const st of STYLES) if (taste.liked.includes(st.id) && !all.some((g) => hasStyle(st, g, colourOf(g)))) out.push(`You like ${st.name}, but nothing here has it yet.`);
  return out.slice(0, 4);
}
