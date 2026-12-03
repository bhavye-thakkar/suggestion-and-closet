// The studio look of new tops and bottoms (components/closet/studio.ts) against app/test/studio_cases.json, which the app's
// test/studio_test.dart reads too: the same made-up photos and template give the same pixels on both.
// `node --experimental-strip-types scripts/check-studio.mts --write` writes the cases anew after a change to the rules.
import { readFileSync, writeFileSync } from "node:fs";
import { maskHash, type Classes, type Mask, type Pix } from "../components/closet/cutout.ts";
import { legsCut, shortSleeves, studio, studioCut, STUDIO_H, STUDIO_W, type StudioView } from "../components/closet/studio.ts";

const W = 225, H = 300, K = 2, file = new URL("../../app/test/studio_cases.json", import.meta.url);
type Cases = { cuts: [string, string, string, string | null, boolean][]; legs: [string, string, string, string | null][]; looks: [string, string, string, string][] };

/** A test photo (twice the mask's size), its piece, and what the clothes model would say. studio_test.dart draws the very same ones. */
function photo(kind: string): { p: Pix; m: Mask; cls: Classes | null } {
  const long = kind.startsWith("long"), worn = kind.endsWith("worn"), m = new Uint8Array(W * H), cls = new Uint8Array(W * H), rgba = new Uint8Array(W * K * H * K * 4);
  const tee = kind.startsWith("legs") ? (x: number, y: number) => y >= 30 && y < 280 && x >= 70 && x < 155 && (y < 110 || x < 108 || x >= 117)
    : (x: number, y: number) => y >= 60 && y < 250 && ((x >= 62 && x < 162) || (x >= 30 && x < 194 && y < (long ? 230 : 110)));
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    m[y * W + x] = tee(x, y) ? 1 : 0;
    if (tee(x, y)) cls[y * W + x] = 4;
    else if ((x >= 92 && x < 132 && y >= 15 && y < 60) || ((x >= 34 && x < 58) || (x >= 166 && x < 190)) && y >= 110 && y < 240) cls[y * W + x] = 2;
  }
  for (let y = 0; y < H * K; y++) for (let x = 0; x < W * K; x++) {
    let c = [205, 200, 190];
    if (tee(x >> 1, y >> 1)) {
      c = kind.includes("black") ? [12, 10, 14] : [40, 60, 110];
      if (kind.includes("print") && x >= 190 && x < 250 && y >= 190 && y < 240 && (x + y) % 23 < 14) c = [220, 40, 30];
      if (kind.includes("across") && y % 24 < 12) c = [235, 230, 225];
      if (kind.includes("down") && x % 24 < 12) c = [235, 230, 225];
      if (kind.includes("checks") && (Math.trunc(x / 14) + Math.trunc(y / 14)) % 2 === 0) c = [180, 40, 50];
      const shade = (x * 7 + y * 3) % 9;
      c = c.map((v) => v + shade);
    }
    const i = (y * W * K + x) * 4;
    rgba.set([...c, 255], i);
  }
  return { p: { w: W * K, h: H * K, rgba }, m, cls: worn ? cls : null };
}

/** A made-up template: a top's, or a bottom's (narrower, and a little taller). */
function template(w: number, h: number): Pix {
  const t: Pix = { w, h, rgba: new Uint8Array(w * h * 4) };
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const grey = 90 + ((x * 3 + y * 5) >> 4) % 60;
    t.rgba.set([grey, grey, grey, (x >= 100 && x < w - 100) || y < 330 ? (y === 0 ? 128 : 255) : 0], (y * w + x) * 4);
  }
  return t;
}
const top = template(STUDIO_W, STUDIO_H), bottom = template(308, 772);

const cuts = [["T-shirt", "", "plain"], ["T-shirt", "", "long"], ["T-shirt", "Full sleeve tee", "plain"], ["T-shirt", "", "plain worn"], ["Polo", "", "long"], ["Shirt", "", "plain"], ["Shirt", "Half-sleeve shirt", "long"], ["Shirt", "", "long worn"],
  ["Henley", "", "plain"], ["Henley", "", "long"], ["Hoodie", "", "plain"], ["Sweater", "", "long"], ["Sweatshirt", "", "plain"], ["Jacket", "", "long"], ["Kurta", "", "long"], ["T-shirt", "Sleeveless vest", "plain"], ["", "", "plain"]];
const looks = [["print", "tee", "front"], ["print", "tee", "back"], ["print", "tee", "side"], ["print", "shirt-short", "front"], ["across", "tee", "front"], ["down", "polo", "front"], ["checks", "shirt-short", "front"], ["checks", "tee", "side"], ["long print worn", "hoodie", "front"], ["long across", "sweatshirt", "back"],
  ["legs print", "cargo", "front"], ["legs print", "chinos", "back"], ["legs checks worn", "chinos", "front"], ["legs down", "jeans", "side"], ["legs black", "shorts", "front"]];
const legs = [["Jeans", "", ""], ["Jeans", "Slim fit jeans", "Relaxed"], ["Jeans", "", "Fitted"], ["Jeans", "", "Oversized"], ["Jeans", "Straight fit", "Relaxed"], ["Trousers", "Wide leg", ""], ["Chinos", "", "Regular"], ["Cargo pants", "Baggy Fit Mid Rise Cargos", ""], ["Joggers", "", ""], ["Pyjama", "", ""], ["Shorts", "Cargo shorts", ""], ["Shorts", "", ""], ["Skirt", "", ""], ["T-shirt", "", ""]];
const got: Cases = {
  cuts: cuts.map(([type, name, kind]) => { const { m, cls } = photo(kind!); return [type!, name!, kind!, studioCut(type, name!, m, W, H, cls), shortSleeves(m, W, H, cls)]; }),
  legs: legs.map(([type, name, fit]) => [type!, name!, fit!, legsCut(type, name!, fit)]),
  looks: looks.map(([kind, cut, view]) => {
    const { p, m, cls } = photo(kind!), s = studio(kind!.startsWith("legs") ? bottom : top, cut!, view as StudioView, p, m, W, H, { cls, exposure: kind === "down" ? 120 : 100 });
    return [kind!, cut!, view!, s ? maskHash(new Uint8Array(s.rgba.buffer)) : "none"];
  }),
};
if (process.argv.includes("--write")) writeFileSync(file, `{\n  "cuts": [\n${got.cuts.map((c) => `    ${JSON.stringify(c)}`).join(",\n")}\n  ],\n  "legs": [\n${got.legs.map((c) => `    ${JSON.stringify(c)}`).join(",\n")}\n  ],\n  "looks": [\n${got.looks.map((c) => `    ${JSON.stringify(c)}`).join(",\n")}\n  ]\n}\n`);
const want = JSON.parse(readFileSync(file, "utf8")) as Cases;
let bad = 0;
for (const part of ["cuts", "legs", "looks"] as const) got[part].forEach((g, i) => { if (JSON.stringify(g) !== JSON.stringify(want[part]?.[i])) { bad++; console.log("FAIL", part, JSON.stringify(g), "not", JSON.stringify(want[part]?.[i])); } });
if (bad || want.legs.length !== got.legs.length || want.cuts.length !== got.cuts.length || want.looks.length !== got.looks.length) process.exit(1);
console.log(`studio: ${got.cuts.length + got.legs.length} choices and ${got.looks.length} looks as the app's`);
