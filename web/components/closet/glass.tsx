"use client";

// Liquid glass, as in the app (app/lib/nav.dart): a see-through pane with a sheen and a thin bright rim,
// and the buttons and dropdowns made of it.
import * as React from "react";
import { Menu } from "@base-ui/react/menu";
import { Check } from "lucide-react";
import { inkOn } from "./sky";

/** The pane's look; `tint` is a fill under the sheen for glass that text has to be read on. */
export function glassStyle(dark: boolean, { blur = true, tint, radius }: { blur?: boolean; tint?: string; radius: number }): React.CSSProperties {
  const sheen = dark
    ? "linear-gradient(to bottom,rgba(255,255,255,.2) 0%,rgba(255,255,255,.08) 55%,rgba(255,255,255,.12) 100%)"
    : "linear-gradient(to bottom,rgba(255,255,255,.6) 0%,rgba(255,255,255,.35) 55%,rgba(255,255,255,.45) 100%)";
  return {
    borderRadius: radius,
    background: tint ? `${sheen}, ${tint}` : sheen,
    boxShadow: dark ? "0 9px 26px rgba(0,0,0,.5)" : "0 9px 26px rgba(11,11,30,.18)",
    ...(blur ? { backdropFilter: "blur(11px) saturate(1.6)", WebkitBackdropFilter: "blur(11px) saturate(1.6)" } : {}),
  };
}

/** The 1.2 px gradient rim; its parent must be positioned. */
export function Rim({ dark, radius }: { dark: boolean; radius: number }) {
  return (
    <span
      aria-hidden="true"
      style={{
        position: "absolute", inset: 0, borderRadius: radius, padding: 1.2, pointerEvents: "none",
        background: dark
          ? "linear-gradient(135deg,rgba(255,255,255,.5),rgba(255,255,255,.1) 50%,rgba(255,255,255,.25))"
          : "linear-gradient(135deg,#fff,rgba(255,255,255,.4) 50%,rgba(255,255,255,.8))",
        WebkitMask: "linear-gradient(#000 0 0) content-box, linear-gradient(#000 0 0)",
        WebkitMaskComposite: "xor",
        mask: "linear-gradient(#000 0 0) content-box exclude, linear-gradient(#000 0 0)",
      }}
    />
  );
}

export const PRESS = "outline-none transition-transform duration-150 ease-out focus-visible:ring-2 focus-visible:ring-current active:scale-[.94] disabled:active:scale-100 motion-reduce:transition-none cursor-pointer disabled:cursor-default";

type ButtonProps = React.ComponentProps<"button"> & { dark: boolean; radius?: number; blur?: boolean; tint?: string };

/** A pill or a circle of glass that can be pressed. */
export function GlassButton({ dark, radius = 24, blur = false, tint, className = "", style, children, ...rest }: ButtonProps) {
  return (
    <button type="button" {...rest} className={`relative ${PRESS} ${className}`} style={{ color: inkOn(dark), ...glassStyle(dark, { blur, tint, radius }), ...style }}>
      <Rim dark={dark} radius={radius} />
      {children}
    </button>
  );
}

export type GlassItem = { label: string; onSelect: () => void; icon?: React.ReactNode; note?: string; selected?: boolean };

/** A dropdown on liquid glass: arrow keys, Escape and a click outside work as in any menu. */
export function GlassMenu({ items, trigger, dark, open, onOpenChange, align = "center", layer = "z-[60]", grid = false }: {
  items: GlassItem[];
  /** The button that opens it. */
  trigger: React.ReactElement<Record<string, unknown>>;
  dark: boolean;
  open?: boolean;
  onOpenChange?: (open: boolean, event: Event) => void;
  align?: "start" | "center" | "end";
  /** Stacking: above a page (z-[75]) when it opens from one. */
  layer?: string;
  /** Many short choices (sizes): four to a row, the first across the whole row. */
  grid?: boolean;
}) {
  return (
    <Menu.Root open={open} onOpenChange={(o, details) => onOpenChange?.(o, details.event)} modal={false}>
      <Menu.Trigger render={trigger} />
      <Menu.Portal>
        <Menu.Positioner sideOffset={8} align={align} collisionPadding={16} className={layer}>
          <Menu.Popup
            className="relative w-[min(272px,calc(100vw-32px))] p-1.5 outline-none transition-[opacity,transform] duration-150 ease-out data-[ending-style]:scale-95 data-[ending-style]:opacity-0 data-[starting-style]:scale-95 data-[starting-style]:opacity-0 motion-reduce:transition-none"
            style={{ color: inkOn(dark), transformOrigin: "var(--transform-origin)", ...glassStyle(dark, { tint: dark ? "rgba(22,22,26,.85)" : "rgba(255,255,255,.85)", radius: 22 }) }}
          >
            <Rim dark={dark} radius={22} />
            {/* a long list scrolls inside the glass */}
            <div className={`relative max-h-[min(60svh,440px)] overflow-y-auto overscroll-contain rounded-2xl ${grid ? "grid grid-cols-4 gap-1" : ""}`}>
            {items.map((it, i) => (
              <Menu.Item
                key={it.label}
                onClick={it.onSelect}
                aria-current={it.selected || undefined}
                className={`relative flex min-h-12 cursor-pointer select-none items-center gap-3 rounded-2xl px-3 text-[15px] font-medium outline-none data-[highlighted]:bg-current/10 ${!grid ? "" : i ? "justify-center px-1! text-center text-[14px]!" : "col-span-4"}`}
                style={it.selected ? { background: `color-mix(in srgb, currentColor ${grid ? 20 : 8}%, transparent)` } : undefined}
              >
                {it.icon}
                <span className={`min-w-0 ${grid && i ? "" : "flex-1"}`}>{it.label}</span>
                {it.note && <span className="text-[13px] opacity-65">{it.note}</span>}
                {it.selected && !(grid && i) && <Check aria-hidden="true" className="size-4.5" />}
              </Menu.Item>
            ))}
            </div>
          </Menu.Popup>
        </Menu.Positioner>
      </Menu.Portal>
    </Menu.Root>
  );
}

export function PathIcon({ d, size = 20, width = 1.7 }: { d: string; size?: number; width?: number }) {
  return (
    <svg viewBox="0 0 24 24" width={size} height={size} aria-hidden="true" fill="none" stroke="currentColor" strokeWidth={width} strokeLinecap="round" strokeLinejoin="round" className="shrink-0">
      <path d={d} />
    </svg>
  );
}
