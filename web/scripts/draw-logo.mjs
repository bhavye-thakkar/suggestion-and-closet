// Draws the Ambara mark (cloth draped over a hanger) into every icon the app and the site use.
// Run from web/:  node scripts/draw-logo.mjs
// The same mark lives in app/lib/logo.dart (DrapeMark), web/components/closet/logo.tsx and
// app/android/app/src/main/res/drawable/ic_launcher_foreground.xml: change all four together.
import sharp from 'sharp';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const INK = '#111111';

// On a 64-unit square; the mark spans x 13-51 and y 8-52, so +2 centres it.
export const MARK = 'M27 13a5 5 0 1 1 5 5v3M32 21L13 36H51ZM19 36Q17.5 43 15 50Q23.5 54 32 50Q40.5 46 49 50Q46.5 43 45 36';
const mark = (color, scale = 1) =>
  `<g transform="translate(${32 - 32 * scale} ${32 - 32 * scale}) scale(${scale}) translate(0 2)"><path d="${MARK}" fill="none" stroke="${color}" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/></g>`;

// Rounded tile (favicon, legacy launcher, "any" web icons) and full-bleed tile (maskable: the mark sits in the 80% safe zone).
const tile = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" rx="15" fill="${INK}"/>${mark('#ffffff')}</svg>`;
const bleed = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" fill="${INK}"/>${mark('#ffffff', 0.78)}</svg>`;

const png = async (svg, size, ...out) => {
  const buf = await sharp(Buffer.from(svg), { density: Math.max(72, (72 * size) / 64) }).resize(size, size).png().toBuffer();
  for (const o of out) {
    const file = path.join(ROOT, o);
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, buf);
  }
};

fs.writeFileSync(path.join(ROOT, 'web/app/icon.svg'), tile);
await png(tile, 180, 'web/app/apple-icon.png');
await png(tile, 192, 'web/public/icon-192.png', 'app/web/icons/Icon-192.png');
await png(tile, 512, 'web/public/icon-512.png', 'app/web/icons/Icon-512.png');
await png(bleed, 512, 'web/public/icon-maskable-512.png', 'app/web/icons/Icon-maskable-512.png');
await png(bleed, 192, 'app/web/icons/Icon-maskable-192.png');
await png(tile, 32, 'app/web/favicon.png');
// Legacy launcher icons (Android 7 and older; newer phones use the adaptive icon in mipmap-anydpi-v26).
for (const [dpi, size] of [['mdpi', 48], ['hdpi', 72], ['xhdpi', 96], ['xxhdpi', 144], ['xxxhdpi', 192]]) {
  await png(tile, size, `app/android/app/src/main/res/mipmap-${dpi}/ic_launcher.png`);
}
console.log('drew the Ambara mark into', 6 + 5 + 3, 'files');
