"use client";

// The owner's taste and which first-run screens were seen, kept in this browser (localStorage "closet-taste-v1").
// (app/lib/taste.dart, TasteModel)
import * as React from "react";
import { NO_TASTE, readTaste, type Taste } from "./taste.ts";

const KEY = "closet-taste-v1";
type Saved = { taste: Taste; seen: string[] };

export function useTaste() {
  /** null until it was read in the browser: first-run screens wait for it. */
  const [saved, setSaved] = React.useState<Saved | null>(null);
  React.useEffect(() => {
    const read = () => {
      let s: Saved = { taste: NO_TASTE, seen: [] };
      try {
        const j = JSON.parse(localStorage.getItem(KEY) ?? "null") as Record<string, unknown> | null;
        if (j) s = { taste: readTaste(j.taste), seen: Array.isArray(j.seen) ? j.seen.filter((v): v is string => typeof v === "string") : [] };
      } catch { /* unreadable: start as new */ }
      setSaved(s);
    };
    read();
    const other = (e: StorageEvent) => { if (e.key === KEY) read(); }; // another tab saved
    window.addEventListener("storage", other);
    return () => window.removeEventListener("storage", other);
  }, []);
  React.useEffect(() => {
    if (!saved) return;
    try { localStorage.setItem(KEY, JSON.stringify(saved)); } catch { /* full or blocked: keep it in memory */ }
  }, [saved]);
  return {
    loaded: saved !== null,
    taste: saved?.taste ?? NO_TASTE,
    seen: (screen: string) => saved?.seen.includes(screen) ?? false,
    set: (taste: Taste) => setSaved((s) => s && { ...s, taste }),
    see: (screen: string) => setSaved((s) => (s && !s.seen.includes(screen) ? { ...s, seen: [...s.seen, screen] } : s)),
  };
}
