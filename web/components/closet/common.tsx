"use client";

import * as React from "react";
import { ArrowLeft } from "lucide-react";
import { goBack } from "./back.ts";

/** The arrow at the top left of every page but the Wardrobe: the browser's own Back (back.ts). */
export function BackArrow({ label = "Back" }: { label?: string }) {
  return (
    <button type="button" aria-label={label} onClick={goBack} className="inline-flex size-12 shrink-0 cursor-pointer items-center justify-center rounded-full outline-none hover:bg-foreground/5 focus-visible:ring-2 focus-visible:ring-ring">
      <ArrowLeft aria-hidden="true" className="size-6" />
    </button>
  );
}

function useMedia(query: string, initial: boolean) {
  const [v, setV] = React.useState(initial);
  React.useEffect(() => {
    const mq = window.matchMedia(query);
    setV(mq.matches);
    const on = () => setV(mq.matches);
    mq.addEventListener("change", on);
    return () => mq.removeEventListener("change", on);
  }, [query]);
  return v;
}
export const useDark = () => useMedia("(prefers-color-scheme: dark)", false);
export const useReducedMotion = () => useMedia("(prefers-reduced-motion: reduce)", false);
