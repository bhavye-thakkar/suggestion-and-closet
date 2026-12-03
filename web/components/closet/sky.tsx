"use client";

// The sky behind Today and Stylist: its colours for the weather, and the rain, snow, sun or stars in it
// (app/lib/sky.dart draws the same). Only falling weather moves; the rest is a still picture.
import * as React from "react";
import { Cloud, CloudFog, CloudLightning, CloudRain, CloudSun, Moon, Snowflake, Sun } from "lucide-react";
import { useReducedMotion } from "./common";
import { skyOf, type Sky } from "./weather.ts";

export type SkyLook = { colors: [string, string, string]; dark: boolean; ink: string };
export const inkOn = (dark: boolean) => (dark ? "#fafafa" : "#111113");

const DAY: Record<Sky, [string, string, string]> = {
  clear: ["#7db7ee", "#bbddf8", "#eaf4fc"],
  cloudy: ["#a6b7ca", "#d0dbe6", "#ecf0f4"],
  fog: ["#bdc5cc", "#dadfe3", "#edeff0"],
  rain: ["#8c9baf", "#c1cddb", "#e4e8ee"],
  snow: ["#b4c6da", "#dce7f1", "#f5f8fb"],
  storm: ["#262e3c", "#414c5e", "#5e6a7d"],
};
const NIGHT: Record<Sky, [string, string, string]> = {
  clear: ["#0a1130", "#18214d", "#333c69"],
  cloudy: ["#181e2a", "#29323f", "#414b5a"],
  fog: ["#23282e", "#363d44", "#4c545c"],
  rain: ["#121924", "#232d3b", "#394554"],
  snow: ["#1b2536", "#2f3c50", "#4a586d"],
  storm: ["#0e131c", "#1c2431", "#303a49"],
};

export function skyLook(sky: Sky, day: boolean): SkyLook {
  const dark = !day || sky === "storm";
  return { colors: (day ? DAY : NIGHT)[sky], dark, ink: inkOn(dark) };
}

/** A small seeded random, so every frame draws the same drops. */
function rng(seed: number) {
  let s = seed >>> 0;
  return () => ((s = (Math.imul(s, 1664525) + 1013904223) >>> 0) / 4294967296);
}

/** The sky's colours top to bottom, as CSS: the same gradient paintSky fills. */
const skyCss = ({ colors }: SkyLook) => `linear-gradient(to bottom, ${colors[0]}, ${colors[1]} 45%, ${colors[2]})`;

/** Draws the sky at `t` seconds; also used for the shared picture. `clear` leaves the colours out (the canvas's own CSS
 *  background shows them), so a moving sky doesn't refill the whole gradient every frame. */
export function paintSky(c: CanvasRenderingContext2D, w: number, h: number, sky: Sky, day: boolean, t: number, flash = false, clear = false) {
  const { colors, dark } = skyLook(sky, day), short = Math.min(w, h);
  if (clear) c.clearRect(0, 0, w, h);
  else {
    const bg = c.createLinearGradient(0, 0, 0, h);
    bg.addColorStop(0, colors[0]);
    bg.addColorStop(0.45, colors[1]);
    bg.addColorStop(1, colors[2]);
    c.fillStyle = bg;
    c.fillRect(0, 0, w, h);
  }

  if (sky === "clear" && day) {
    const x = w * 0.82, y = h * 0.1, r = short * 0.85, sun = c.createRadialGradient(x, y, 0, x, y, r);
    sun.addColorStop(0, "rgba(255,246,216,.9)");
    sun.addColorStop(0.22, "rgba(255,241,196,.4)");
    sun.addColorStop(1, "rgba(255,241,196,0)");
    c.fillStyle = sun;
    c.fillRect(0, 0, w, h);
  } else if (sky === "clear") {
    const r = rng(11);
    for (let i = 0; i < 70; i++) {
      c.fillStyle = `rgba(255,255,255,${0.25 + r() * 0.55})`;
      c.beginPath();
      c.arc(r() * w, r() * h * 0.75, 0.5 + r() * 0.9, 0, 7);
      c.fill();
    }
  } else if (sky === "cloudy" || sky === "fog") {
    const r = rng(5), fog = sky === "fog";
    c.save();
    for (let i = 0; i < (fog ? 7 : 5); i++) {
      const a = (day ? 0.42 : 0.2) * (0.5 + r() * 0.5), x = w * r(), y = h * (fog ? 0.12 + i * 0.13 : 0.04 + r() * 0.34);
      const rx = (w * (fog ? 1.3 : 0.5 + r() * 0.5)) / 2, ry = short * (fog ? 0.12 : 0.18);
      // a soft oval: a radial gradient squashed to its height
      c.save();
      c.translate(x, y);
      c.scale(1, ry / rx);
      const g = c.createRadialGradient(0, 0, 0, 0, 0, rx), rgb = day ? "255,255,255" : "0,0,0";
      g.addColorStop(0, `rgba(${rgb},${a})`);
      g.addColorStop(0.5, `rgba(${rgb},${a * 0.6})`);
      g.addColorStop(1, `rgba(${rgb},0)`);
      c.fillStyle = g;
      c.fillRect(-rx, -rx, rx * 2, rx * 2);
      c.restore();
    }
    c.restore();
  } else if (sky === "snow") {
    c.lineCap = "round";
    c.fillStyle = `rgba(255,255,255,${dark ? 0.75 : 0.95})`;
    for (const [n, size, speed, seed] of [[60, 2.2, 34, 2], [34, 3.8, 58, 9]] as const) {
      const r = rng(seed), H = h + 20;
      for (let i = 0; i < n; i++) {
        const x0 = r() * w, y0 = r() * H, sway = r() * 6.28, y = ((y0 + t * speed * (0.7 + r() * 0.6)) % H) - 10;
        c.beginPath();
        c.arc(x0 + Math.sin(y * 0.02 + sway) * 14, y, size / 2, 0, 7);
        c.fill();
      }
    }
  } else {
    // Two sheets of rain, the nearer one longer, faster and darker; each drop falls along its own slanted line.
    c.lineCap = "round";
    for (const [n, len, speed, width, alpha, seed] of [[46, 13, 420, 0.9, 0.3, 3], [30, 24, 640, 1.2, 0.45, 8]] as const) {
      const r = rng(seed), H = h + 80, slant = -0.18, count = Math.round(n * Math.max(1, w / 420));
      c.strokeStyle = `rgba(${dark ? "213,226,242" : "74,90,110"},${alpha})`;
      c.lineWidth = width;
      c.beginPath();
      for (let i = 0; i < count; i++) {
        const x0 = r() * (w + H * 0.2), y0 = r() * H, v = speed * (0.8 + r() * 0.4), y = ((y0 + t * v) % H) - 40, l = len * (0.7 + r() * 0.6), x = x0 + y * slant;
        c.moveTo(x, y);
        c.lineTo(x + l * slant, y + l);
      }
      c.stroke();
    }
    const f = t % 9; // a soft double flash every nine seconds
    if (sky === "storm" && flash && f < 0.5) {
      c.fillStyle = `rgba(255,255,255,${0.2 * Math.max(0, Math.sin(f * 4 * Math.PI)) * (1 - f * 2)})`;
      c.fillRect(0, 0, w, h);
    }
  }
}

export function SkyView({ sky, day }: { sky: Sky; day: boolean }) {
  const ref = React.useRef<HTMLCanvasElement>(null);
  const reduced = useReducedMotion();
  React.useEffect(() => {
    const canvas = ref.current, c = canvas?.getContext("2d");
    if (!canvas || !c) return;
    let raf = 0, w = 0, h = 0;
    const moving = !reduced && ["rain", "storm", "snow"].includes(sky);
    const draw = (t: number) => paintSky(c, w, h, sky, day, t, !reduced, moving);
    const size = () => {
      const dpr = Math.min(2, window.devicePixelRatio || 1);
      w = canvas.clientWidth;
      h = canvas.clientHeight;
      canvas.width = Math.round(w * dpr);
      canvas.height = Math.round(h * dpr);
      c.setTransform(dpr, 0, 0, dpr, 0, 0);
      draw(3);
    };
    const ro = new ResizeObserver(size);
    ro.observe(canvas);
    size();
    if (moving) {
      const start = performance.now();
      const frame = (now: number) => { draw(3 + (now - start) / 1000); raf = requestAnimationFrame(frame); };
      raf = requestAnimationFrame(frame);
    }
    return () => { cancelAnimationFrame(raf); ro.disconnect(); };
  }, [sky, day, reduced]);
  return <canvas ref={ref} aria-hidden="true" className="fixed inset-0 -z-10 size-full" style={{ background: skyCss(skyLook(sky, day)) }} />;
}

/** A small weather glyph for a line of text. */
export function SkyIcon({ code, day = true, className }: { code: number; day?: boolean; className?: string }) {
  const sky = skyOf(code);
  const I = sky === "clear" ? (day ? Sun : Moon) : sky === "cloudy" ? (code === 2 && day ? CloudSun : Cloud) : sky === "fog" ? CloudFog : sky === "rain" ? CloudRain : sky === "snow" ? Snowflake : CloudLightning;
  return <I aria-hidden="true" className={className} />;
}
