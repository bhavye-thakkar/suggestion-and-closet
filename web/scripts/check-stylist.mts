// The website's outfit rules against the app's own answers: node --experimental-strip-types scripts/check-stylist.mts
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { SLOTS, suggestLook, wardrobeNotes, whyLook, type Look, type Piece } from "../components/closet/stylist.ts";
import { readTaste } from "../components/closet/taste.ts";
import { dayKey, addDays, isWet, parseForecast, place, skyOf, skyWord } from "../components/closet/weather.ts";
import { startingCloset } from "../components/closet/catalog.ts";

const closet = startingCloset() as Record<string, Piece[]>;
const all = Object.values(closet).flat();
const piece = (id: string) => all.find((g) => g.id === id)!;

type Case = { name: string; weather: null | { code: number; hi: number; lo: number; rain: number; wind: number }; seed: string; worn?: Record<string, string>[]; shuffle?: number; fixed?: Record<string, string>; status?: Record<string, string>; taste?: unknown; look: Record<string, string>; why: string[] };
const cases = JSON.parse(readFileSync(new URL("../../app/test/stylist_cases.json", import.meta.url), "utf8")) as Case[];
for (const c of cases) {
  const day = c.weather && { date: "", code: c.weather.code, hi: c.weather.hi, lo: c.weather.lo, feelsHi: c.weather.hi, feelsLo: c.weather.lo, rainChance: c.weather.rain, wind: c.weather.wind };
  const worn = (c.worn ?? []).map((m) => Object.fromEntries(Object.entries(m).map(([s, id]) => [s, piece(id)])) as Look);
  const status = c.status ?? {}, taste = readTaste(c.taste);
  const mine = Object.fromEntries(Object.entries(closet).map(([k, list]) => [k, list.map((g) => (status[g.id] ? { ...g, status: status[g.id] } : g))]));
  const look = suggestLook(mine, { day, seed: c.seed, worn, shuffle: c.shuffle, fixed: c.fixed, taste });
  assert.deepEqual(Object.fromEntries(SLOTS.filter((s) => look[s]).map((s) => [s, look[s]!.id])), c.look, c.name);
  assert.deepEqual(whyLook(look, { day, worn, taste }), c.why, c.name);
}
assert.deepEqual(suggestLook({}, { seed: "s" }), {});

// what the Stylist notices
type Notes = { name: string; status?: Record<string, string>; add?: (Piece & { slot: string })[]; remove?: string[]; taste?: unknown; notes: string[] };
const notes = JSON.parse(readFileSync(new URL("../../app/test/notes_cases.json", import.meta.url), "utf8")) as Notes[];
for (const c of notes) {
  const status = c.status ?? {}, gone = new Set(c.remove ?? []);
  const mine = Object.fromEntries(Object.entries(closet).map(([k, list]) => [k, [
    ...list.filter((g) => !gone.has(g.id)).map((g) => (status[g.id] ? { ...g, status: status[g.id] } : g)),
    ...(c.add ?? []).filter((a) => a.slot === k).map((a) => ({ ...a, image: `/photos/${a.id}.jpg` })),
  ]]));
  assert.deepEqual(wardrobeNotes(mine, readTaste(c.taste)), c.notes, c.name);
}

// weather
assert.deepEqual([0, 3, 48, 55, 81, 75, 99].map(skyOf), ["clear", "cloudy", "fog", "rain", "rain", "snow", "storm"]);
assert.equal(skyWord(81), "Showers");
assert.deepEqual(place("Here", 23.022512345, 72.571362), { name: "Here", lat: 23.02, lon: 72.57 });
assert.equal(dayKey(addDays(new Date(2026, 11, 31), 1)), "2027-01-01");
const one = { current: { temperature_2m: 23.6, weather_code: 61, is_day: 1 }, daily: { time: ["2026-11-24"], weather_code: [61], temperature_2m_max: [27], temperature_2m_min: [19], apparent_temperature_max: [28], apparent_temperature_min: [18], precipitation_probability_max: [null], wind_speed_10m_max: [14] } };
assert.equal(parseForecast(one).days[0]!.rainChance, 0);
assert.equal(isWet({ ...parseForecast(one).days[0]!, rainChance: 35 }), true);
for (const bad of [null, "x", {}, { current: {}, daily: { time: ["2026-11-24"] } }]) assert.throws(() => parseForecast(bad));
console.log(`${cases.length} looks, ${notes.length} sets of notes and the weather agree with the app.`);
