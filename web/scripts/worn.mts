// The built-in socks, shoes and watches as they are worn, for the outfit figure (into public/worn and app/assets/worn):
// node --experimental-strip-types scripts/worn.mts
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import sharp from "sharp";
import { buildSpin, drawSpin, type Pixels } from "../components/closet/spin.ts";

const WEB = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const OUT = [path.join(WEB, "public", "worn"), path.join(WEB, "..", "app", "assets", "worn")];
const art = (name: string) => path.join(WEB, "public", "art", `${name}.webp`);
const load = async (file: string): Promise<Pixels> => {
  const { data, info } = await sharp(file).ensureAlpha().raw().toBuffer({ resolveWithObject: true });
  return { w: info.width, h: info.height, data: new Uint8Array(data) };
};
const raw = (data: Uint8Array | Buffer, width: number, height: number) => sharp(Buffer.from(data), { raw: { width, height, channels: 4 } });
async function save(name: string, png: Buffer) {
  const webp = await sharp(png).webp({ quality: 90, alphaQuality: 100, effort: 5 }).toBuffer();
  for (const d of OUT) fs.writeFileSync(path.join(d, `${name}.webp`), webp);
  console.log(name, webp.length);
}
const blank = (width: number, height: number) => sharp({ create: { width, height, channels: 4, background: "#00000000" } });

// Where the legs stand on the figure's 645-wide canvas (components/closet/outfit.tsx).
const LEGS = [232, 413], CW = 645;

// ---- shoes: both feet from the front, each a little outwards, 645 x 240
for (const id of ["shoe-white-sneaker", "shoe-runner", "shoe-chelsea", "shoe-loafer"]) {
  const s = buildSpin({ front: await load(art(`${id}-front`)), back: await load(art(`${id}-back`)), right: await load(art(`${id}-side`)), left: await load(art(`${id}-side2`)), round: 3.2 }, 600);
  const buf = new Uint32Array(s.w * s.h), k = 0.43, w = Math.round(s.w * k), h = Math.round(s.h * k);
  drawSpin(s, 296, buf);
  const right = await raw(new Uint8Array(buf.buffer), s.w, s.h).resize(w, h).png().toBuffer();
  const left = await sharp(right).flop().png().toBuffer();
  const ankle = 40, top = 230 - Math.round(560 * k); // its sole stands at y 230; the ankle, not the shoe's middle, is under the leg
  const shadow = Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" width="${CW}" height="240"><filter id="b"><feGaussianBlur stdDeviation="5"/></filter>${[LEGS[0]! - ankle, LEGS[1]! + ankle].map((x) => `<ellipse cx="${x}" cy="230" rx="96" ry="6" fill="#000" opacity=".3" filter="url(#b)"/>`).join("")}</svg>`);
  const crop = (png: Buffer) => sharp(png).extract({ left: 0, top: -top, width: w, height: Math.min(h + top, 240) }).png().toBuffer();
  await save(`${id}-feet`, await blank(CW, 240).composite([
    { input: shadow },
    { input: await crop(left), left: Math.round(LEGS[0]! - ankle - w / 2), top: 0 },
    { input: await crop(right), left: Math.round(LEGS[1]! + ankle - w / 2), top: 0 },
  ]).png().toBuffer());
}

// ---- socks: the two shafts, 645 x 400 (the shoes cover where they end)
for (const id of ["socks-white", "socks-charcoal", "socks-stripe", "socks-oat"]) {
  const src = path.join(WEB, "public", "worn", `${id}.webp`);
  // the right-hand sock's shaft, from its cuff to the ankle
  const shaft = await load(src), { w: W, h: H, data } = shaft;
  const clear = (x: number, y: number) => data[(y * W + x) * 4 + 3]! < 100;
  let y0 = 0, x1 = Math.round(W * 0.6), wide = 0;
  while (y0 < H && clear(x1, y0)) y0++;
  while (x1 < W - 1 && !clear(x1 + 1, y0 + 4)) x1++;
  for (let x = 0; x < W; x++) if (!clear(x, 2)) wide++; // up here the left-hand sock stands alone: one shaft's width
  const x0 = x1 - wide + 3, to = Math.round(H * 0.7), w = 98, h = 400;
  const tube = await sharp(src).extract({ left: x0, top: y0, width: x1 - x0 + 1, height: to - y0 }).resize(w, h, { fit: "fill" }).ensureAlpha().raw().toBuffer();
  // round it: darker towards its sides, narrower at the ankle, a rounded cuff
  const out = new Uint8Array(w * h * 4);
  for (let y = 0; y < h; y++) {
    const t = y / h, half = (w / 2) * (t < 0.45 ? 1 - 0.02 * t : 0.991 - 0.16 * Math.min(1, (t - 0.45) / 0.45) ** 1.5);
    for (let x = 0; x < w; x++) {
      const u = (x + 0.5 - w / 2) / half;
      if (Math.abs(u) > 1) continue;
      if (y < 7 * u * u) continue;
      const i = (Math.floor(h * t) * w + Math.min(w - 1, Math.floor((u * 0.94 * 0.5 + 0.5) * w))) * 4, o = (y * w + x) * 4;
      const shade = 0.66 + 0.34 * Math.sqrt(1 - u * u * 0.96) - (u > 0 ? 0.06 * u : 0);
      for (let c = 0; c < 3; c++) out[o + c] = Math.min(255, tube[i + c]! * shade);
      out[o + 3] = Math.round(255 * Math.min(1, (1 - Math.abs(u)) * half));
    }
  }
  const one = await raw(out, w, h).png().toBuffer();
  await save(`${id}-legs`, await blank(CW, h).composite([
    { input: await sharp(one).flop().png().toBuffer(), left: LEGS[0]! - w / 2, top: 0 },
    { input: one, left: LEGS[1]! - w / 2, top: 0 },
  ]).png().toBuffer());
}

// ---- watches: the strap goes round a wrist, 230 x 300
for (const id of ["watch-diver", "watch-dress", "watch-field", "watch-smart", "watch-chrono"]) {
  const p = await load(art(`${id}-front`)), w = 230, h = 300, out = new Uint8Array(w * h * 4);
  const k = 210 / w, R = (h / 2) * k;
  for (let y = 0; y < h; y++) {
    const v = ((y + 0.5 - h / 2) * k) / R, turn = Math.asin(Math.max(-1, Math.min(1, v)));
    const sy = Math.floor(400 + turn * R), light = 0.5 + 0.5 * Math.cos(turn);
    for (let x = 0; x < w; x++) {
      const sx = Math.floor(95 + (x + 0.5) * k), i = (sy * p.w + sx) * 4, o = (y * w + x) * 4;
      for (let c = 0; c < 3; c++) out[o + c] = p.data[i + c]! * light;
      out[o + 3] = p.data[i + 3]!;
    }
  }
  await save(`${id}-wrist`, await raw(out, w, h).png().toBuffer());
}
