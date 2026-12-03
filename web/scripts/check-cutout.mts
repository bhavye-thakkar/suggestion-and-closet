// The website's cut-out against the app's own answers: node --experimental-strip-types scripts/check-cutout.mts
// The test pictures are drawn exactly as app/test/cutout_test.dart draws them.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { appleSafari } from "../components/closet/apple.ts";
import { CLOTHES, autoMask, colourName, cropOf, facesRight, maskArea, maskBox, maskHash, readPiece, tapMask, type Pix } from "../components/closet/cutout.ts";

const W = 96, H = 128;
const KINDS = ["flat", "wall", "stripes", "checks", "worn", "print", "pinstripe", "cut"];
/** The worn photo in other clothes, cut out with the clothes model (as cutout_test.dart's dressed). */
const DRESSED = ["set", "plaid"];

function picture(kind: string): [Pix, Uint8Array] {
  let seed = [...KINDS, ...DRESSED].indexOf(kind) + 1;
  const rand = () => (seed = (Math.imul(seed, 1103515245) + 12345) & 0x7fffffff);
  const rgba = new Uint8Array(W * H * 4), truth = new Uint8Array(W * H);
  const tee = (x: number, y: number) => (x >= 30 && x < 66 && y >= 36 && y < 116) || (x >= 14 && x < 82 && y >= 36 && y < 60);
  const disc = (x: number, y: number, cx: number, cy: number, r: number) => (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r;
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) {
      let [r, g, b, a, piece] = [0, 0, 0, 0, false];
      if (kind === "flat") {
        [r, g, b, a] = [205, 185, 150, 10];
        if (tee(x, y)) [r, g, b, a, piece] = [30, 40, 80, 6, true];
      } else if (kind === "wall") {
        const v = 215 - Math.trunc((50 * y) / H);
        [r, g, b, a] = [v, v, v + 3, 5];
        if (tee(x, y)) [r, g, b, a, piece] = [180, 30, 40, 8, true];
      } else if (kind === "stripes") {
        [r, g, b, a] = [128, 128, 130, 6];
        if (tee(x, y)) [r, g, b, a, piece] = Math.trunc(y / 6) % 2 === 0 ? [235, 235, 232, 5, true] : [30, 40, 80, 5, true];
      } else if (kind === "checks") {
        [r, g, b, a] = [70, 72, 68, 8];
        if (tee(x, y)) [r, g, b, a, piece] = (Math.trunc(x / 8) + Math.trunc(y / 8)) % 2 === 0 ? [190, 30, 40, 6, true] : [25, 25, 28, 6, true];
      } else if (kind === "worn" || DRESSED.includes(kind)) {
        [r, g, b, a] = Math.trunc(x / 10) % 2 === 0 ? [150, 100, 60, 8] : [120, 80, 45, 8];
        if (x < 24 && y >= 84) [r, g, b, a] = [220, 180, 40, 8];
        if (x >= 34 && x < 62 && y >= 88) [r, g, b, a] = kind === "set" ? [20, 27, 55, 4] : [200, 180, 135, 6];
        if (disc(x, y, 48, 22, 12) || disc(x, y, 28, 90, 4) || disc(x, y, 68, 90, 4)) [r, g, b, a] = [225, 180, 150, 6];
        if ((x >= 32 && x < 64 && y >= 36 && y < 88) || (((x >= 24 && x < 32) || (x >= 64 && x < 72)) && y >= 38 && y < 84)) {
          [r, g, b, a, piece] = [35, 45, 85, 6, true];
          if (kind === "plaid") [r, g, b] = ([[235, 233, 230], [135, 133, 135], [35, 33, 36]] as const)[(Math.trunc(x / 9) % 2) + (Math.trunc(y / 9) % 2)]!;
        }
      } else if (kind === "cut") { // a piece copied out of a photo: the tee on a see-through background
        if (tee(x, y)) [r, g, b, a, piece] = [30, 40, 80, 6, true];
      } else if (kind === "pinstripe") {
        [r, g, b, a] = [215, 215, 212, 5];
        if (tee(x, y)) [r, g, b, a, piece] = x % 5 === 0 ? [62, 62, 66, 4, true] : [30, 30, 34, 4, true];
      } else if (kind === "print") {
        [r, g, b, a] = [240, 240, 240, 4];
        if (tee(x, y)) {
          [r, g, b] = ([[230, 200, 60], [20, 120, 120], [230, 120, 170], [100, 60, 140]] as const)[Math.trunc((x * 7 + y * 13) / 9) % 4]!;
          [a, piece] = [5, true];
        }
      }
      const k = y * W + x;
      [r, g, b].forEach((v, i) => { rgba[k * 4 + i] = Math.min(255, Math.max(0, v + (rand() % (2 * a + 1)) - a)); });
      rgba[k * 4 + 3] = kind === "cut" && !piece ? 0 : 255;
      truth[k] = piece ? 1 : 0;
    }
  }
  return [{ w: W, h: H, rgba }, truth];
}

/** What the clothes model would say of the drawn worn photo (as cutout_test.dart's wornClasses). */
function wornClasses() {
  const c = new Uint8Array(W * H);
  const disc = (x: number, y: number, cx: number, cy: number, r: number) => (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r;
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) {
      let v = 0;
      if (x >= 34 && x < 62 && y >= 88) v = CLOTHES;
      if (disc(x, y, 48, 22, 12)) v = 3;
      if (disc(x, y, 28, 90, 4) || disc(x, y, 68, 90, 4)) v = 2;
      if ((x >= 32 && x < 64 && y >= 36 && y < 88) || (((x >= 24 && x < 32) || (x >= 64 && x < 72)) && y >= 38 && y < 84)) v = CLOTHES;
      c[y * W + x] = v;
    }
  }
  return c;
}

/** The worn photo's shirt and trousers as one object, as the object model sees a figure with no person (as cutout_test.dart's wornFigure). */
const wornFigure = (shirt: Uint8Array) => Uint8Array.from(shirt, (v, k) => v | (k % W >= 34 && k % W < 62 && Math.trunc(k / W) >= 88 ? 1 : 0));

const cases = JSON.parse(readFileSync(new URL("../../app/test/cutout_cases.json", import.meta.url), "utf8")) as Record<string, unknown>;
for (const kind of KINDS) {
  const [pix, truth] = picture(kind);
  const auto = autoMask(pix), read = readPiece(pix, auto.mask);
  assert.deepEqual({
    found: auto.found,
    area: maskArea(auto.mask),
    box: maskBox(auto.mask, pix.w, pix.h),
    hash: maskHash(auto.mask),
    tap: maskHash(tapMask(pix, 48, 60)),
    colour: read.colour,
    pattern: read.pattern,
    truth: readPiece(pix, truth).colour,
    ...(kind === "worn" ? { model: maskHash(autoMask(pix, wornClasses()).mask), modelTap: maskHash(tapMask(pix, 48, 110, wornClasses())) } : {}),
    object: maskHash(autoMask(pix, undefined, truth, 30).mask),
    ...(kind === "worn" ? { figureTop: maskHash(autoMask(pix, undefined, wornFigure(truth), 30).mask), figureBottom: maskHash(autoMask(pix, undefined, wornFigure(truth), 65).mask) } : {}),
  }, cases[kind], kind);
}
for (const kind of DRESSED) {
  const [pix] = picture(kind), cls = wornClasses();
  assert.deepEqual({
    top: maskHash(autoMask(pix, cls, undefined, 30).mask),
    bottom: maskHash(autoMask(pix, cls, undefined, 80).mask),
    tap: maskHash(tapMask(pix, 48, 60, cls)),
    modelTap: maskHash(tapMask(pix, 48, 110, cls)),
  }, cases[kind], kind);
}
assert.equal(colourName(30, 40, 80), "Navy");

// a long press (add-flow.tsx liftAt) points the object model at the pointer, then takes the tap's own path: on another thing
// than the one the photo's first look lifted, the piece there comes away, not the first one and not the colours' flood
{
  const [pix, truth] = picture("worn"), trousers = Uint8Array.from(truth, (_, k) => (k % W >= 34 && k % W < 62 && Math.trunc(k / W) >= 88 ? 1 : 0));
  const first = autoMask(pix, undefined, truth, 30).mask, held = tapMask(pix, 48, 110, undefined, trousers);
  const inside = held.reduce((n, v, k) => n + (v & trousers[k]!), 0), shared = held.reduce((n, v, k) => n + (v & first[k]!), 0);
  assert.ok(inside * 10 >= maskArea(trousers) * 9, `the trousers under the pointer: ${inside} of ${maskArea(trousers)}`);
  assert.ok(maskArea(held) * 10 <= maskArea(trousers) * 11, "and nothing much beside them");
  assert.ok(shared * 20 < maskArea(held), "not the shirt lifted first");
  const [cut, tee] = picture("cut");
  assert.equal(maskHash(tapMask(cut, 2, 2, undefined, trousers)), maskHash(autoMask(cut).mask), "a cut-out already stays as it is, wherever it is held");
  assert.equal(maskArea(tapMask(cut, 2, 2)), maskArea(tee));
}

// a side photo is turned so its front is to the left; every view of a piece is cropped by fractions of its photo
assert.equal(facesRight(Uint8Array.of(1, 0, 0, 3), 4), true);
assert.equal(facesRight(Uint8Array.of(3, 0, 0, 1), 4), false);
assert.equal(facesRight(Uint8Array.of(0, 0, 0, 3), 4), false, "no hair: not turned");
assert.equal(facesRight(undefined, 4), false);
assert.deepEqual(cropOf(Uint8Array.from({ length: 100 }, (_, k) => (k % 10 > 1 && k % 10 < 7 && k > 19 && k < 70 ? 1 : 0)), 10, 10), [0.18, 0.18, 0.72, 0.72]);
assert.deepEqual(cropOf(new Uint8Array(4).fill(1), 2, 2), [0, 0, 1, 1], "never past the photo's edge");

// Safari on an iPhone or iPad gets Apple's own lift, with our long press off; every other browser gets ours
for (const [apple, name, userAgent, platform, maxTouchPoints] of [
  [true, "iPhone Safari", "Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1", "iPhone", 5],
  [true, "iPad Safari, which calls itself a Mac", "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Safari/605.1.15", "MacIntel", 5],
  [false, "Mac Safari", "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Safari/605.1.15", "MacIntel", 0],
  [false, "iPhone Chrome", "Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) CriOS/138.0.7204.53 Mobile/15E148 Safari/604.1", "iPhone", 5],
  [false, "iPhone Firefox", "Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) FxiOS/140.0 Mobile/15E148 Safari/605.1.15", "iPhone", 5],
  [false, "a page inside an iPhone app", "Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148", "iPhone", 5],
  [false, "Android Chrome", "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/138.0.0.0 Mobile Safari/537.36", "Linux armv81", 5],
  [false, "Windows Chrome", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/138.0.0.0 Safari/537.36", "Win32", 10],
] as const) assert.equal(appleSafari({ userAgent, platform, maxTouchPoints }), apple, name);
console.log(`${KINDS.length + DRESSED.length} cut-outs agree with the app.`);
