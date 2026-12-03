"use client";

// The floating bar (app/lib/nav.dart): Today, Wardrobe and Stylist on one pane of liquid glass, a dark droplet that
// slides to the chosen one and stretches on the way, and a round + beside it.
import * as React from "react";
import { ADD_ICON, SECTIONS } from "./closet/catalog";
import { useReducedMotion } from "./closet/common";
import { GlassButton, PRESS, PathIcon, Rim, glassStyle } from "./closet/glass";
import { inkOn } from "./closet/sky";

export const BAR_HEIGHT = 62;
/** Space a page leaves free for the bar at its bottom. */
export const BAR_SPACE = `calc(${BAR_HEIGHT + 18}px + max(14px, env(safe-area-inset-bottom)))`;

const PAD = 5, MOVE_MS = 340;

export function SectionBar({ selected, onSelect, onAdd, dark }: { selected: number; onSelect: (index: number) => void; onAdd: () => void; dark: boolean }) {
  const reduced = useReducedMotion();
  const drop = React.useRef<HTMLDivElement>(null);
  const at = React.useRef(selected); // where the droplet last came to rest
  const n = SECTIONS.length;

  // The droplet stands at the chosen slot (its style below) and glides there from the old one as a transform, which the
  // browser runs off the page's thread: a section mounting in the same moment can't make it skip. One slot is the
  // droplet's own width, so 100% is one slot. Halfway it is stretched most: 20% wider (about the 22 px it used to grow)
  // and 12% lower, over two or more slots; half that over one.
  React.useLayoutEffect(() => {
    const el = drop.current, from = at.current, to = selected;
    at.current = to;
    if (!el) return;
    el.getAnimations().forEach((a) => a.cancel());
    if (reduced || from === to) return;
    const k = Math.min(Math.abs(from - to), 2) / 2, x = (from - to) * 100;
    el.animate(
      [
        { transform: `translateX(${x}%) scale(1, 1)` },
        { offset: 0.5, transform: `translateX(${x / 2}%) scale(${1 + 0.2 * k}, ${1 - 0.12 * k})` },
        { transform: "translateX(0%) scale(1, 1)" },
      ],
      { duration: MOVE_MS, easing: "cubic-bezier(.65, 0, .35, 1)" }, // ease in and out, as the old easeInOutCubic
    );
  }, [selected, reduced]);

  const ink = inkOn(dark);
  return (
    <div className="pointer-events-none fixed inset-x-0 z-40 flex justify-center px-4" style={{ bottom: "max(14px, env(safe-area-inset-bottom))" }}>
      <div className="pointer-events-auto flex w-full max-w-[420px] items-center gap-2.5">
        <nav aria-label="Sections" className="relative min-w-0 flex-1" style={{ height: BAR_HEIGHT, padding: PAD, ...glassStyle(dark, { radius: BAR_HEIGHT / 2 }) }}>
          <Rim dark={dark} radius={BAR_HEIGHT / 2} />
          <div
            ref={drop}
            aria-hidden="true"
            className="absolute rounded-full"
            style={{
              left: `calc(${PAD}px + (100% - ${2 * PAD}px) * ${selected / n})`, top: PAD, width: `calc((100% - ${2 * PAD}px) / ${n})`, height: BAR_HEIGHT - 2 * PAD,
              background: `linear-gradient(to bottom,rgba(255,255,255,.28),rgba(255,255,255,0) 60%),${ink}`,
              boxShadow: "inset 0 0 0 1px rgba(255,255,255,.25)",
            }}
          />
          <div className="relative flex h-full">
            {SECTIONS.map((s, i) => (
              <button
                key={s.id}
                type="button"
                data-section={s.id}
                aria-current={i === selected ? "page" : undefined}
                onClick={() => { navigator.vibrate?.(8); onSelect(i); }}
                className={`flex min-w-0 flex-1 flex-col items-center justify-center gap-0.5 rounded-full ${PRESS}`}
                style={{ color: i === selected ? (dark ? "#0a0a0a" : "#fff") : ink, transition: "color 160ms ease-out, transform 150ms ease-out" }}
              >
                <PathIcon d={s.icon} size={22} width={i === selected ? 1.9 : 1.6} />
                <span className="text-[11px] font-semibold leading-tight">{s.label}</span>
              </button>
            ))}
          </div>
        </nav>
        <GlassButton dark={dark} blur radius={BAR_HEIGHT / 2} aria-label="Add a piece" onClick={onAdd} className="flex shrink-0 items-center justify-center" style={{ width: BAR_HEIGHT, height: BAR_HEIGHT }}>
          <PathIcon d={ADD_ICON} size={24} width={2} />
        </GlassButton>
      </div>
    </div>
  );
}
