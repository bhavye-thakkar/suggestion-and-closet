// What the owner likes, from the Stylist's quiz: who is dressed, Western or Indian, the looks they liked and
// skipped, their build and height, and the pieces they love. It only nudges the outfit rules (stylist.ts): the
// weather still decides. Kept in this browser, never sent anywhere. The app has the same (app/lib/taste.dart),
// pinned by app/test/stylist_cases.json.

/** The part of a garment the taste reads. */
export type TastePiece = { id: string; name: string; description?: string; details?: string[]; type?: string; colour?: string; pattern?: string; fit?: string; tags?: string[] };

export type Taste = {
  who?: "women" | "men" | "both";
  wear?: "western" | "indian" | "both";
  /** Style ids (see STYLES). */
  liked: string[];
  skipped: string[];
  shape?: "lean" | "athletic" | "regular" | "broad";
  height?: "shorter" | "average" | "tall";
  /** Piece ids. */
  loved: string[];
};
export const NO_TASTE: Taste = { liked: [], skipped: [], loved: [] };
export const isEmptyTaste = (t: Taste) => !t.liked.length && !t.skipped.length && !t.loved.length && !t.shape && !t.height;

/** A look in the quiz's deck: its name, a line about it, which wardrobe it belongs to, the words and colour families of a piece that has it, and four swatches and three kinds of piece for its card. */
export type Style = { id: string; name: string; line: string; wear: "western" | "indian" | "any"; words: RegExp | null; colours: string[]; plain?: boolean; swatches: string[]; pieces: string[] };

export const STYLES: Style[] = [
  { id: "minimal", name: "Minimal", line: "Clean lines, quiet colours", wear: "any", words: /\b(plain|basic|minimal)\b/, colours: ["light", "grey", "black", "tan"], plain: true, swatches: ["#f4f1ea", "#c9c4b8", "#8a8a86", "#1f1f1f"], pieces: ["Plain tees", "Chinos", "White sneakers"] },
  { id: "classic", name: "Classic", line: "Tailored and timeless", wear: "western", words: /\b(oxford|blazer|trousers?|loafers?|dress|tailored)\b/, colours: [], swatches: ["#1c2850", "#f7f7f5", "#8c8c8c", "#6e4b2d"], pieces: ["Oxford shirts", "Tailored trousers", "Loafers"] },
  { id: "smart", name: "Smart casual", line: "Neat but relaxed", wear: "western", words: /\b(polo|henley|chinos?|cardigan|knit)\b/, colours: [], swatches: ["#a0c3e6", "#c8b48a", "#1c2850", "#f7f7f5"], pieces: ["Polos", "Chinos", "Clean sneakers"] },
  { id: "street", name: "Streetwear", line: "Loose fits, sneakers", wear: "western", words: /\b(hoodie|graphic|oversized|cargo|sneakers?|sweatshirt)\b/, colours: [], swatches: ["#2b2b2b", "#6e6e32", "#e6e6e6", "#c0222e"], pieces: ["Hoodies", "Cargo pants", "Chunky sneakers"] },
  { id: "sporty", name: "Sporty", line: "Comfort first", wear: "western", words: /\b(running|runners?|joggers?|shorts|smartwatch|track|fleece|sport)\b/, colours: [], swatches: ["#1a1a1a", "#9e9e9e", "#d4ff3c", "#2d5ab4"], pieces: ["Track tops", "Joggers", "Runners"] },
  { id: "boho", name: "Bohemian", line: "Flowy and printed", wear: "western", words: /\b(linen|printed|print|paisley|floral|suede|fringe)\b/, colours: [], swatches: ["#b5562f", "#e3c9a0", "#6e6e32", "#7a4b8c"], pieces: ["Linen shirts", "Printed pieces", "Suede boots"] },
  { id: "bold", name: "Bold colour", line: "Bright and loud", wear: "any", words: null, colours: ["sky", "green", "purple", "red", "yellow", "pink"], swatches: ["#f0d23c", "#2d5ab4", "#e6781e", "#c0222e"], pieces: ["Bright shirts", "Colour blocks", "Statement shoes"] },
  { id: "night", name: "Night out", line: "Sleek and dark", wear: "western", words: /\b(silk|satin|velvet|chelsea)\b/, colours: ["black"], swatches: ["#111111", "#3f3f44", "#5a2346", "#b8b8b8"], pieces: ["Black shirts", "Dark denim", "Chelsea boots"] },
  { id: "edgy", name: "Edgy", line: "Leather, black, boots", wear: "western", words: /\b(leather jacket|biker|boots?|ripped|distressed|washed black)\b/, colours: [], swatches: ["#111111", "#5a5a5a", "#8a1c1c", "#cfcfcf"], pieces: ["Leather jacket", "Black jeans", "Boots"] },
  { id: "preppy", name: "Preppy", line: "Knits, collars, loafers", wear: "western", words: /\b(polo|oxford|cardigan|loafers?|breton|cable|button-down)\b/, colours: [], swatches: ["#1c2850", "#f7f7f5", "#2e8b46", "#c0222e"], pieces: ["Polos", "Cardigans", "Loafers"] },
  { id: "ethnic", name: "Everyday ethnic", line: "Simple kurtas, cotton", wear: "indian", words: /\b(kurtas?|kurti|pyjamas?|churidar|salwar|kolhapuris?)\b/, colours: [], swatches: ["#a0c3e6", "#f7f7f5", "#e8d9b5", "#9caf8c"], pieces: ["Cotton kurtas", "Pyjamas", "Kolhapuris"] },
  { id: "ethnic-office", name: "Ethnic office", line: "Neat kurtas for work", wear: "indian", words: /\b(kurtas?|kurti|nehru|bandi)\b/, colours: [], swatches: ["#efe6d2", "#8c8c8c", "#1c2850", "#b4a06e"], pieces: ["Straight kurtas", "Trousers", "Loafers"] },
  { id: "indo-western", name: "Indo-western", line: "Fusion of both", wear: "indian", words: /\b(nehru|bandi|indo|jodhpuri|mojaris?)\b/, colours: [], swatches: ["#1c2850", "#efe6d2", "#6e4b2d", "#8a8a86"], pieces: ["Nehru jackets", "Kurtas with jeans", "Mojaris"] },
  { id: "festive", name: "Festive", line: "Embroidery, silk, colour", wear: "indian", words: /\b(silk|embroider\w*|zari|brocade|juttis?|festive)\b/, colours: [], swatches: ["#c8a028", "#6e1923", "#f0e0b0", "#0f7878"], pieces: ["Embroidered kurtas", "Silk", "Juttis"] },
  { id: "wedding", name: "Wedding guest", line: "Silk sarees, bandhgalas", wear: "indian", words: /\b(sherwani|bandhgala|sarees?|saris?|lehenga|achkan)\b/, colours: [], swatches: ["#5a2346", "#c8a028", "#efe6d2", "#6e1923"], pieces: ["Bandhgalas", "Sherwanis", "Silk sarees"] },
];
export const styleById = (id: string) => STYLES.find((s) => s.id === id);

/** The quiz's deck for what they love to wear. */
export const deckFor = (wear?: Taste["wear"]) => STYLES.filter((s) => s.wear === "any" || !wear || wear === "both" || s.wear === wear);

/** Everything a piece's words say, its type, colour, pattern, fit and tags included. Kept per piece: a piece is
 *  never changed in place (an edit makes a new one), and the rules read these words many times a render. */
const WORDS = new WeakMap<TastePiece, string>();
export const pieceWords = (g: TastePiece) => WORDS.get(g) ?? WORDS.set(g, wordsOf(g)).get(g)!;
const wordsOf = (g: TastePiece) =>
  [g.name, g.description ?? "", ...(g.details ?? []), g.type ?? "", g.colour ?? "", g.pattern ?? "", g.fit ?? "", ...(g.tags ?? [])].join(" ").toLowerCase();

/** Whether `g` has the `s` look. `family` is its colour family (stylist.ts's colourOf). */
export function hasStyle(s: Style, g: TastePiece, family: string | undefined) {
  const words = pieceWords(g);
  if (s.words?.test(words)) return true;
  if (!family || !s.colours.includes(family)) return false;
  return !s.plain || !/\b(striped|stripes?|checked|checks?|printed|print|graphic|breton|plaid)\b/.test(words);
}

/** fitted | regular | relaxed | oversized, from the fit chosen or the words; undefined when they say nothing. */
export function cutOf(g: TastePiece): string | undefined {
  const f = g.fit?.toLowerCase();
  if (f) return f === "loose" ? "relaxed" : f;
  const w = pieceWords(g);
  if (/\b(oversized|boxy)\b/.test(w)) return "oversized";
  if (/\b(slim|skinny|fitted|muscle)\b/.test(w)) return "fitted";
  if (/\b(relaxed|loose|wide|baggy)\b/.test(w)) return "relaxed";
  if (/\b(regular|straight)\b/.test(w)) return "regular";
  return undefined;
}

/** How a cut suits a build and a height, −0.3 … 0.3. */
export function cutScore(cut: string | undefined, shape?: string, height?: string) {
  if (!cut) return 0;
  const byShape = shape === "lean" ? (cut === "fitted" ? 0.2 : cut === "oversized" ? -0.1 : 0)
    : shape === "athletic" ? (cut === "fitted" ? 0.15 : cut === "relaxed" ? -0.1 : 0)
    : shape === "regular" ? (cut === "regular" ? 0.1 : 0)
    : shape === "broad" ? (cut === "regular" || cut === "relaxed" ? 0.15 : cut === "fitted" ? -0.2 : 0)
    : 0;
  const byHeight = height === "shorter" ? (cut === "oversized" ? -0.2 : cut === "fitted" ? 0.1 : 0)
    : height === "tall" ? (cut === "oversized" || cut === "relaxed" ? 0.1 : 0)
    : 0;
  return byShape + byHeight;
}

/** The taste's nudge for `g` (−0.5 … 1.5): a piece they love, the looks they liked and skipped, and a cut that suits them (tops and bottoms only). `family` is its colour family. */
export function tasteScore(t: Taste, g: TastePiece, family: string | undefined, cut: boolean) {
  if (isEmptyTaste(t)) return 0;
  let s = t.loved.includes(g.id) ? 0.6 : 0;
  let like = 0, skip = 0;
  for (const st of STYLES) {
    const liked = t.liked.includes(st.id);
    if ((!liked && !t.skipped.includes(st.id)) || !hasStyle(st, g, family)) continue;
    if (liked) like++;
    else skip++;
  }
  s += Math.min(like, 2) * 0.3 - Math.min(skip, 2) * 0.15;
  if (cut) s += cutScore(cutOf(g), t.shape, t.height);
  return s;
}

/** "Minimal, Classic, Smart casual" and the line under it, for the style card. */
export function styleSummary(t: Taste): [string, string] {
  const names = STYLES.filter((s) => t.liked.includes(s.id)).map((s) => s.name);
  const wear = t.wear === "indian" ? "Indian looks" : t.wear === "western" ? "Western looks" : t.wear === "both" ? "Western and Indian looks" : "Looks";
  const who = t.who === "women" ? " in women’s clothes" : t.who === "men" ? " in men’s clothes" : t.who === "both" ? " in women’s and men’s clothes" : "";
  return [names.length ? names.slice(0, 3).join(", ") : "Still learning", names.length ? `${wear}${who}. Your outfits lean this way.` : "Like a few looks and the Stylist leans your way."];
}

/** Anything odd is left out. */
export function readTaste(j: unknown): Taste {
  if (!j || typeof j !== "object") return NO_TASTE;
  const o = j as Record<string, unknown>;
  const one = <T extends string>(key: string, allowed: readonly T[]) => (allowed.includes(o[key] as T) ? (o[key] as T) : undefined);
  const ids = (key: string) => (Array.isArray(o[key]) ? (o[key] as unknown[]).slice(0, 200) : []).filter((v): v is string => typeof v === "string" && v.length > 0 && v.length <= 80);
  const t: Taste = {
    liked: ids("liked").filter((s) => styleById(s)),
    skipped: ids("skipped").filter((s) => styleById(s)),
    loved: ids("loved"),
  };
  const who = one("who", ["women", "men", "both"] as const), wear = one("wear", ["western", "indian", "both"] as const);
  const shape = one("shape", ["lean", "athletic", "regular", "broad"] as const), height = one("height", ["shorter", "average", "tall"] as const);
  if (who) t.who = who;
  if (wear) t.wear = wear;
  if (shape) t.shape = shape;
  if (height) t.height = height;
  return t;
}
