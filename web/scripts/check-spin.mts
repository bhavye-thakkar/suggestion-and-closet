// The 360° body: node --experimental-strip-types scripts/check-spin.mts (app/test/spin_test.dart checks the same)
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { buildSpin, drawSpin, type Pixels } from "../components/closet/spin.ts";

const W = 60, H = 100;
/** A block from x0 to x1 and y 10 to 90; its left half one colour, its right half another. */
const block = (x0: number, x1: number, left: number[], right = left): Pixels => {
  const data = new Uint8Array(W * H * 4);
  for (let y = 10; y < 90; y++) for (let x = x0; x < x1; x++) data.set([...(x < W / 2 ? left : right), 255], (y * W + x) * 4);
  return { w: W, h: H, data };
};
const RED = [200, 30, 30], GREEN = [30, 200, 30], BLUE = [30, 30, 200], YELLOW = [200, 200, 30], PINK = [200, 30, 200];
const out = new Uint32Array(W * H);
/** Row 50 at an angle: where it starts and ends, and what a pixel of it is nearest to. */
const at = (s: ReturnType<typeof buildSpin>, deg: number) => {
  drawSpin(s, deg, out);
  const row = [...out.subarray(50 * W, 51 * W)], solid = row.map((c) => c >>> 24 === 255), colour = (x: number) => {
    const c = row[x]!, rgb = [c & 255, (c >> 8) & 255, (c >> 16) & 255];
    return [RED, GREEN, BLUE, YELLOW, PINK].map((k, i) => ({ i, d: Math.hypot(...k.map((v, n) => v - rgb[n]!)) })).sort((a, b) => a.d - b.d)[0]!.i;
  };
  return { from: solid.indexOf(true), to: solid.lastIndexOf(true) + 1, colour };
};
const near = (a: number, b: number, what: string) => assert.ok(Math.abs(a - b) <= 2, `${what}: ${a}, not ${b}`);

// 40 wide, 16 deep: red and green in front, blue behind, yellow on both sides
const shirt = buildSpin({ front: block(10, 50, RED, GREEN), back: block(10, 50, BLUE), right: block(22, 38, YELLOW) }, H);
let v = at(shirt, 0);
near(v.from, 10, "from the front, its left edge"); near(v.to, 50, "its right edge");
assert.deepEqual([v.colour(20), v.colour(40)], [0, 1], "from the front it is the front picture");
v = at(shirt, 180);
assert.equal(v.colour(30), 2, "from behind, the back picture");
near(v.to - v.from, 40, "as wide from behind");
for (const deg of [90, 270]) {
  v = at(shirt, deg);
  near(v.to - v.from, 16, `as deep as its side picture at ${deg}`);
  assert.equal(v.colour(30), 3, `and it is the side picture at ${deg}`);
}
v = at(shirt, 40);
assert.deepEqual([v.colour(v.from + 2), v.colour(v.to - 8)], [3, 1], "turned to the right, its left side comes into view");
assert.ok(v.to - v.from < 40 && v.to - v.from > 16, "narrower than from the front, wider than from the side");
assert.equal(at(shirt, 400).from, at(shirt, 40).from, "a full turn later it is the same");

// a shoe has two different ends
const shoe = buildSpin({ front: block(10, 50, RED), right: block(22, 38, YELLOW), left: block(20, 40, PINK), round: 3.2 }, H);
assert.equal(at(shoe, 270).colour(30), 3, "its toe");
assert.equal(at(shoe, 90).colour(30), 4, "its heel");

// one picture only: a thin board of it, the same from behind
const photo = buildSpin({ front: block(10, 50, RED), depth: 0.022, round: 8 }, H);
v = at(photo, 90);
assert.ok(v.to - v.from <= 5, "a photo turns like a card");
assert.equal(at(photo, 180).colour(30), 0, "with the photo on its back too");

assert.equal(buildSpin({ front: { w: W, h: H, data: new Uint8Array(W * H * 4) } }, H).x.length, 0, "an empty picture is no crash");

// the owner, 1 Dec 2026: no 360° button on the Wardrobe's rail; the only one is on a piece's page (app: spin_test, rail_test)
const [rail, detail] = readFileSync(new URL("../components/ui/product-rail-gallery.tsx", import.meta.url), "utf8").split("\nfunction Detail(");
const buttons = (code: string) => code.match(/<Rotate3d|\{labels\.spin\}/g)?.length ?? 0;
assert.equal(buttons(rail!), 0, "none on the rail");
assert.ok(buttons(detail!) > 0, "one on a piece's page");
console.log("The 360 turns as it should.");
