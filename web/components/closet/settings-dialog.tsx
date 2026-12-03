"use client";

// Settings: the weather's city and units, and taking all your data out of this browser or putting it in.
import * as React from "react";
import { Dialog } from "@base-ui/react/dialog";
import { Download, Upload } from "lucide-react";
import { usePage } from "./back.ts";
import { countBackup, makeBackup, mergeBackup, readBackup, type Backup } from "./backup.ts";
import { ChatGptSettings } from "./chatgpt";
import { BackArrow } from "./common";
import { ShopSettings } from "./shop-settings";
import type { LiveDay } from "./today";

const MAX_BYTES = 400 * 1024 * 1024; // a browser's longest text is about 500 MB
const ROW = "flex min-h-12 items-center justify-between gap-3";
const PILL = "inline-flex min-h-11 cursor-pointer items-center justify-center gap-2 rounded-full border border-border px-4 text-sm font-medium outline-none hover:bg-muted focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50";
const SOLID = "inline-flex min-h-11 cursor-pointer items-center justify-center gap-2 rounded-full bg-foreground px-4 text-sm font-medium text-background outline-none hover:opacity-90 focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2";

export function SettingsDialog({ open, onOpenChange, day, data, onImport, askCity }: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  day: LiveDay;
  /** Everything there is now. */
  data: Backup;
  /** `replaced`: what was there goes. */
  onImport: (data: Backup, replaced: boolean) => void;
  askCity: () => void;
}) {
  const [file, setFile] = React.useState<Backup | null>(null);
  const [note, setNote] = React.useState("");
  const pick = React.useRef<HTMLInputElement>(null);

  // counted only while open (it looks at every picture), and kept for the closing fade
  const has = React.useRef("");
  if (open) has.current = countBackup(data);

  usePage(() => onOpenChange(false), open);
  React.useEffect(() => { if (!open) { setFile(null); setNote(""); } }, [open]);

  const save = () => {
    const url = URL.createObjectURL(new Blob([makeBackup(data)], { type: "application/json" })), a = document.createElement("a");
    a.href = url;
    a.download = `closet-${new Date().toISOString().slice(0, 10)}.json`;
    a.click();
    window.setTimeout(() => URL.revokeObjectURL(url), 10_000);
    setNote(`Exported ${countBackup(data)}.`);
  };

  const read = async (chosen?: File) => {
    if (!chosen) return;
    setNote("Reading…");
    setFile(null);
    try {
      if (chosen.size > MAX_BYTES) throw new Error("That file is too big to be a closet export.");
      setFile(readBackup(await chosen.text()));
      setNote("");
    } catch (e) {
      setNote(e instanceof Error ? e.message : "Could not read that file.");
    }
  };

  const bring = (next: Backup, replaced: boolean) => { onImport(next, replaced); onOpenChange(false); };

  return (
    <Dialog.Root open={open} onOpenChange={onOpenChange}>
      <Dialog.Portal>
        <Dialog.Backdrop className="fixed inset-0 z-[70] bg-background/70 backdrop-blur-md transition-opacity data-[ending-style]:opacity-0 data-[starting-style]:opacity-0 motion-reduce:transition-none" />
        <Dialog.Popup className="fixed left-1/2 top-1/2 z-[70] flex max-h-[calc(100svh-32px)] w-[min(440px,calc(100vw-32px))] -translate-x-1/2 -translate-y-1/2 flex-col gap-5 overflow-y-auto rounded-2xl border border-border bg-card p-6 text-card-foreground shadow-xl outline-none transition-opacity data-[ending-style]:opacity-0 data-[starting-style]:opacity-0 motion-reduce:transition-none">
          <div className="-mb-2 -ml-4 -mt-3 flex items-center gap-1">
            <BackArrow />
            <Dialog.Title className="text-lg font-medium tracking-tight">Settings</Dialog.Title>
          </div>

          <section aria-labelledby="set-weather" className="flex flex-col gap-1">
            <h3 id="set-weather" className="text-xs font-medium text-muted-foreground">Weather</h3>
            <div className={ROW}>
              <span className="min-w-0 truncate text-sm">{day.place ? day.place.name : "No city yet"}</span>
              <button type="button" className={PILL} onClick={() => { onOpenChange(false); askCity(); }}>{day.place ? "Change city" : "Set your city"}</button>
            </div>
            <div className={ROW}>
              <span className="text-sm">Temperature</span>
              <div role="group" aria-label="Temperature" className="inline-flex gap-1 rounded-full bg-muted p-1">
                {(["°C", "°F"] as const).map((u) => {
                  const on = day.fahrenheit === (u === "°F");
                  return <button key={u} type="button" aria-pressed={on} onClick={() => { if (!on) day.toggleUnits(); }} className={`min-h-9 min-w-12 cursor-pointer rounded-full px-3 text-sm font-medium outline-none focus-visible:ring-2 focus-visible:ring-ring ${on ? "bg-foreground text-background" : "text-muted-foreground hover:text-foreground"}`}>{u}</button>;
                })}
              </div>
            </div>
          </section>

          <section aria-labelledby="set-data" className="flex flex-col gap-3">
            <div>
              <h3 id="set-data" className="text-xs font-medium text-muted-foreground">Your data</h3>
              <p className="mt-1 text-sm">{has.current}.</p>
              <p className="mt-1 text-xs text-muted-foreground">Kept in this browser only. Export makes one file with everything, photos too. Import it here or in the app.</p>
            </div>
            {file ? (
              <div className="flex flex-col gap-3 rounded-xl border border-border p-4">
                <p className="text-sm">The file has {countBackup(file)}.</p>
                <div className="flex flex-wrap gap-2">
                  <button type="button" className={SOLID} onClick={() => bring(mergeBackup(data, file), false)}>Add to mine</button>
                  <button type="button" className={PILL} onClick={() => bring(file, true)}>Replace mine</button>
                  <button type="button" className={PILL} onClick={() => setFile(null)}>Cancel</button>
                </div>
                <p className="text-xs text-muted-foreground">Add keeps everything you have. Replace swaps it for the file, but your wants stay. You can undo either right after.</p>
              </div>
            ) : (
              <div className="flex flex-wrap gap-2">
                <button type="button" className={SOLID} onClick={save}><Download aria-hidden="true" className="size-4" /> Export data</button>
                <button type="button" className={PILL} onClick={() => pick.current?.click()}><Upload aria-hidden="true" className="size-4" /> Import data</button>
                <input ref={pick} type="file" accept=".json,application/json" aria-label="Closet export file" className="sr-only" tabIndex={-1} onChange={(e) => { void read(e.target.files?.[0]); e.target.value = ""; }} />
              </div>
            )}
            <p role="status" className="min-h-5 text-sm text-muted-foreground">{note}</p>
          </section>

          <ShopSettings />
          <ChatGptSettings />

          <Dialog.Close className="self-end rounded-full px-4 py-2 text-sm text-muted-foreground outline-none hover:text-foreground focus-visible:ring-2 focus-visible:ring-ring">Close</Dialog.Close>
        </Dialog.Popup>
      </Dialog.Portal>
    </Dialog.Root>
  );
}
