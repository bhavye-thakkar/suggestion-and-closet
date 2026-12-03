// Export and import: one JSON file with the pieces, the photos (as data URLs), the chosen looks, the place and the wants.
// The app reads and writes the same file (app/lib/backup.dart), so a closet can move between the two.
// Built-in pictures are named by their path on this site ("/garments/…", "/art/…").
import type { RailGarment } from "@/components/ui/product-rail-gallery";
import { RAIL_CATEGORIES, STATUSES, httpsLink, type Closet } from "./catalog.ts";
import { makeWant, wantFromJson, wantToJson, type Want } from "./shop.ts";
import { isEmptyTaste, readTaste, type Taste } from "./taste.ts";
import { place as makePlace, type Place } from "./weather.ts";

export type DayState = { fahrenheit: boolean; looks: Record<string, Partial<Record<string, string>>>; place: Place | null };
/** `taste` and `wants` only when there are any. Of a want, what is asked for: never its finds, so it starts unsearched. */
export type Backup = { closet: Closet; photos: string[]; day: DayState; taste?: Taste; wants?: Want[] };

const KINDS = ["tee", "knit", "hoodie", "shirt", "jacket", "coat"] as const;
const BUILT_IN = /^\/(garments|art)\/[\w-]+\.webp$/;
const PHOTO = /^data:image\/(png|jpeg|webp);base64,[A-Za-z0-9+/]+={0,2}$/;
const COLOUR = /^#[0-9a-f]{6}$/i;
const DAY = /^\d{4}-\d\d-\d\d$/;

const text = (v: unknown, max: number): string | undefined => (typeof v === "string" && v.trim() ? v.slice(0, max) : undefined);
// Only our own pictures and embedded photos: a piece's picture ends up inside CSS, so nothing else may get in.
const picture = (v: unknown): string | undefined => (typeof v === "string" && (BUILT_IN.test(v) || PHOTO.test(v)) ? v : undefined);
export const isPhoto = (v: unknown): v is string => typeof v === "string" && PHOTO.test(v);

function piece(v: unknown): RailGarment | null {
  if (!v || typeof v !== "object") return null;
  const g = v as Record<string, unknown>;
  const id = text(g.id, 80), name = text(g.name, 120), image = picture(g.image), kind = KINDS.find((k) => k === g.kind);
  if (!id || !name || (!image && !kind)) return null;
  const out: RailGarment = { id, name };
  const description = text(g.description, 600), backImage = picture(g.backImage), sideImage = picture(g.sideImage);
  const details = Array.isArray(g.details) ? g.details.map((d) => text(d, 60)).filter((d) => d !== undefined).slice(0, 12) : [];
  if (image) out.image = image;
  if (image && backImage) out.backImage = backImage;
  if (image && sideImage) out.sideImage = sideImage;
  if (description) out.description = description;
  if (details.length) out.details = details;
  if (kind) out.kind = kind;
  if (typeof g.color === "string" && COLOUR.test(g.color)) out.color = g.color;
  if (typeof g.trim === "string" && COLOUR.test(g.trim)) out.trim = g.trim;
  // what the review says about it (app/lib/backup.dart reads the same)
  const type = text(g.type, 40), colour = text(g.colour, 30), pattern = text(g.pattern, 20), fit = text(g.fit, 20), original = picture(g.original);
  const tags = Array.isArray(g.tags) ? g.tags.slice(0, 12).map((t) => text(t, 30)).filter((t) => t !== undefined) : [];
  if (type) out.type = type;
  if (colour) out.colour = colour;
  if (pattern) out.pattern = pattern;
  if (fit) out.fit = fit;
  if (tags.length) out.tags = tags;
  if (STATUSES.some((st) => st === g.status && st !== "available")) out.status = g.status as string;
  if (g.cutout === true && image && PHOTO.test(image)) out.cutout = true;
  if (original) out.original = original;
  const link = httpsLink(g.link);
  if (link) out.link = link;
  return out;
}

const asked = (w: Want) => makeWant({ ...w, lastChecked: undefined, count: 0, shown: undefined, fresh: undefined });
function wantsIn(v: unknown): Want[] {
  const seen = new Set<string>();
  return (Array.isArray(v) ? v.slice(0, 200) : []).map(wantFromJson)
    .filter((w): w is Want => !!w && /^[\w-]{1,80}$/.test(w.id) && !!w.words.trim() && w.words.length <= 200 && !seen.has(w.id) && !!seen.add(w.id))
    .map(asked);
}

/** The file's text. */
export const makeBackup = (b: Backup, now = new Date()) =>
  JSON.stringify({ app: "closet", version: 1, exported: now.toISOString(), closet: b.closet, photos: b.photos, day: { fahrenheit: b.day.fahrenheit, looks: b.day.looks, place: b.day.place }, ...(b.taste && (!isEmptyTaste(b.taste) || b.taste.wear) ? { taste: b.taste } : {}), ...(b.wants?.length ? { wants: b.wants.map((w) => wantToJson(asked(w))) } : {}) });

/** Reads an exported file; throws with words for the screen when it isn't one. Anything odd inside it is left out. */
export function readBackup(source: string): Backup {
  let j: Record<string, unknown>;
  try {
    j = JSON.parse(source) as Record<string, unknown>;
  } catch {
    throw new Error("That file is not a closet export.");
  }
  if (!j || typeof j !== "object" || j.app !== "closet" || !j.closet || typeof j.closet !== "object") throw new Error("That file is not a closet export.");
  if (j.version !== 1) throw new Error("That export is from a newer version.");
  const raw = j.closet as Record<string, unknown>, closet: Closet = {};
  for (const c of RAIL_CATEGORIES) {
    const list = raw[c.id];
    if (!Array.isArray(list)) continue;
    const seen = new Set<string>();
    closet[c.id] = list.map(piece).filter((g): g is RailGarment => !!g && !seen.has(g.id) && !!seen.add(g.id));
  }
  const d = (j.day ?? {}) as Record<string, unknown>, p = d.place as Record<string, unknown> | null | undefined;
  const looks: DayState["looks"] = {};
  for (const [day, ids] of Object.entries((d.looks ?? {}) as Record<string, unknown>)) {
    if (!DAY.test(day) || !ids || typeof ids !== "object") continue;
    looks[day] = Object.fromEntries(Object.entries(ids).filter((e): e is [string, string] => typeof e[1] === "string"));
  }
  const name = p ? text(p.name, 120) : undefined, wants = wantsIn(j.wants);
  return {
    closet,
    photos: Array.isArray(j.photos) ? j.photos.filter(isPhoto) : [],
    day: { fahrenheit: d.fahrenheit === true, looks, place: name && typeof p?.lat === "number" && typeof p.lon === "number" ? makePlace(name, p.lat, p.lon) : null },
    ...(j.taste ? { taste: readTaste(j.taste) } : {}),
    ...(wants.length ? { wants } : {}),
  };
}

/** What is there plus what the file has; on a clash, what is there stays. Wants are the file's: they join those there are (wants-view.tsx). */
export function mergeBackup(mine: Backup, file: Backup): Backup {
  const closet: Closet = { ...mine.closet }, have = idsOf(mine.closet); // on any rail: the kind of a piece may have been changed since the export
  for (const [id, list] of Object.entries(file.closet)) {
    closet[id] = [...(mine.closet[id] ?? []), ...list.filter((g) => !have.has(g.id))];
  }
  const taste = mine.taste && !isEmptyTaste(mine.taste) ? mine.taste : file.taste ?? mine.taste;
  return {
    closet,
    photos: [...new Set([...mine.photos, ...file.photos])],
    day: { fahrenheit: mine.day.fahrenheit, looks: { ...file.day.looks, ...mine.day.looks }, place: mine.day.place ?? file.day.place },
    ...(taste ? { taste } : {}),
    ...(file.wants ? { wants: file.wants } : {}),
  };
}

const idsOf = (c: Closet) => new Set(Object.values(c).flat().map((g) => g.id));

/** `now` without an import: `before` it, and what it `put` there. What was added since stays; after "Add" so do other
 *  changes since. */
export function undoImport(now: Closet, before: Closet, put: Closet, replaced: boolean): Closet {
  const had = idsOf(before), came = idsOf(put);
  return Object.fromEntries(Object.entries(now).map(([id, list]) => [id, [...(replaced ? before[id] ?? [] : []), ...list.filter((g) => (had.has(g.id) ? !replaced : !came.has(g.id)))]]));
}

const many = (n: number, one: string) => `${n} ${one}${n === 1 ? "" : "s"}`;
export function countBackup(b: Backup) {
  const pieces = Object.values(b.closet).flat();
  const photos = new Set([...b.photos, ...pieces.map((g) => g.image).filter(isPhoto)]);
  return [many(pieces.length, "piece"), many(photos.size, "photo"), many(Object.keys(b.day.looks).length, "chosen look"), ...(b.wants?.length ? [many(b.wants.length, "want")] : [])].join(", ");
}
