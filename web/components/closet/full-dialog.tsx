"use client";

// A page over the page: the whole screen on a phone, a tall card on a wide one. Base UI's dialog keeps the focus in,
// closes on Escape and stops the page behind from scrolling.
import * as React from "react";
import { Dialog } from "@base-ui/react/dialog";
import { usePage } from "./back.ts";
import { BackArrow } from "./common";

/** For a popup's onKeyDown: Escape in it closes it alone, not also the dialog it stands over (two that aren't nested both
 *  listen on the document). One pressed in a menu or a list opened from it is theirs. */
export const escapes = (close: () => void) => (e: React.KeyboardEvent) => {
  if (e.key !== "Escape" || e.nativeEvent.isComposing || !e.currentTarget.contains(e.target as Node)) return;
  e.stopPropagation();
  close();
};

export function FullDialog({ open = true, onClose, onBack = onClose, title, hideTitle = false, layer = "z-[75]", className = "", focusFirst = false, children }: {
  open?: boolean;
  /** Focus its first field (a search box), not the arrow before it; otherwise the page itself, so it opens at its top. */
  focusFirst?: boolean;
  onClose: () => void;
  /** What Back does here, the browser's and the arrow's (back.ts), when it isn't just closing. */
  onBack?: () => void;
  /** Named for screen readers; shown, with the back arrow at its left, unless `hideTitle`: such a page places its own BackArrow. */
  title: string;
  hideTitle?: boolean;
  /** Stacking: the review opens above a piece's page (z-50) and the add sheet (z-[70]). */
  layer?: string;
  className?: string;
  children: React.ReactNode;
}) {
  const popup = React.useRef<HTMLDivElement>(null);
  usePage(onBack, open);
  return (
    <Dialog.Root open={open} onOpenChange={(o) => { if (!o) onClose(); }}>
      <Dialog.Portal>
        <Dialog.Backdrop className={`fixed inset-0 ${layer} bg-background/80 backdrop-blur-md transition-opacity data-[ending-style]:opacity-0 data-[starting-style]:opacity-0 motion-reduce:transition-none`} />
        <Dialog.Popup
          ref={popup}
          onKeyDown={escapes(onClose)}
          initialFocus={focusFirst ? () => popup.current?.querySelector("input") ?? true : popup}
          className={`fixed inset-0 ${layer} flex flex-col overflow-y-auto overscroll-contain [scrollbar-color:color-mix(in_srgb,currentColor_30%,transparent)_transparent] [scrollbar-width:thin] bg-background text-foreground outline-none transition-[opacity,transform] duration-200 data-[ending-style]:translate-y-2 data-[ending-style]:opacity-0 data-[starting-style]:translate-y-2 data-[starting-style]:opacity-0 motion-reduce:transition-none sm:inset-auto sm:left-1/2 sm:top-1/2 sm:max-h-[calc(100svh-32px)] sm:w-[min(500px,calc(100vw-32px))] sm:-translate-x-1/2 sm:-translate-y-1/2 sm:rounded-3xl sm:border sm:border-border sm:shadow-2xl sm:data-[ending-style]:translate-y-[-48%] sm:data-[starting-style]:translate-y-[-48%] ${className}`}
          style={{ paddingTop: "env(safe-area-inset-top)", paddingBottom: "env(safe-area-inset-bottom)" }}
        >
          <Dialog.Title className={hideTitle ? "sr-only" : "px-14 pt-5 text-center text-2xl font-bold tracking-tight"}>{title}</Dialog.Title>
          {!hideTitle && <div className="absolute left-2 top-2 z-10" style={{ marginTop: "env(safe-area-inset-top)" }}><BackArrow /></div>}
          {children}
        </Dialog.Popup>
      </Dialog.Portal>
    </Dialog.Root>
  );
}

/** The solid pill every page ends with. */
export const SOLID = "inline-flex min-h-[52px] w-full cursor-pointer items-center justify-center gap-2 rounded-full bg-foreground px-5 text-[15px] font-semibold text-background outline-none transition-opacity hover:opacity-90 focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 disabled:cursor-default disabled:opacity-40";
/** An outlined pill. */
export const OUTLINE = "inline-flex min-h-12 w-full cursor-pointer items-center justify-center gap-2 rounded-full border border-foreground/25 px-5 text-[15px] font-semibold outline-none hover:bg-foreground/5 focus-visible:ring-2 focus-visible:ring-ring disabled:cursor-default disabled:opacity-40";
/** A quiet text button. */
export const QUIET = "inline-flex min-h-11 cursor-pointer items-center justify-center gap-2 rounded-full px-4 text-sm text-muted-foreground outline-none hover:text-foreground focus-visible:ring-2 focus-visible:ring-ring";
/** A small chip; `on` fills it. */
export const chip = (on: boolean) =>
  `inline-flex min-h-9 cursor-pointer items-center gap-1.5 rounded-full border px-3 text-[13.5px] font-medium outline-none transition-colors focus-visible:ring-2 focus-visible:ring-ring disabled:cursor-default disabled:opacity-40 ${on ? "border-foreground bg-foreground text-background" : "border-foreground/20 hover:bg-foreground/5"}`;
