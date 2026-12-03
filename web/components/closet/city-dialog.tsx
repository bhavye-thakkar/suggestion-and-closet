"use client";

// Where the weather is read: your location, or a city you search for.
import * as React from "react";
import { Dialog } from "@base-ui/react/dialog";
import { LocateFixed, MapPin, Search } from "lucide-react";
import { usePage } from "./back.ts";
import { BackArrow } from "./common";
import { place, searchCity, type Place } from "./weather.ts";

export function CityDialog({ open, onOpenChange, onPick }: { open: boolean; onOpenChange: (open: boolean) => void; onPick: (p: Place) => void }) {
  const [text, setText] = React.useState("");
  const [found, setFound] = React.useState<Place[]>([]);
  const [note, setNote] = React.useState("");
  const [busy, setBusy] = React.useState(false);
  const asked = React.useRef(0);
  const uid = React.useId();

  const pick = (p: Place) => { onPick(p); onOpenChange(false); };
  usePage(() => onOpenChange(false), open);

  const search = React.useCallback(async (q: string) => {
    if (q.length < 2) return;
    const ask = ++asked.current;
    setBusy(true);
    setNote("");
    let list: Place[] = [];
    let problem = "";
    try {
      list = await searchCity(q);
      if (!list.length) problem = `No city called “${q}”.`;
    } catch {
      problem = "Could not search. Check the connection and try again.";
    }
    if (ask !== asked.current) return;
    setFound(list);
    setNote(problem);
    setBusy(false);
  }, []);

  React.useEffect(() => {
    const timer = window.setTimeout(() => void search(text.trim()), 450);
    return () => window.clearTimeout(timer);
  }, [text, search]);

  const here = () => {
    if (!navigator.geolocation) { setNote("This browser can't give a location. Search for your city instead."); return; }
    setBusy(true);
    setNote("");
    navigator.geolocation.getCurrentPosition(
      (p) => { setBusy(false); pick(place("My location", p.coords.latitude, p.coords.longitude)); },
      (e) => {
        setBusy(false);
        setNote(e.code === e.PERMISSION_DENIED ? "Without the location permission, search for your city instead." : "Could not find your location. Search for your city instead.");
      },
      { maximumAge: 600_000, timeout: 15_000 },
    );
  };

  return (
    <Dialog.Root open={open} onOpenChange={onOpenChange}>
      <Dialog.Portal>
        <Dialog.Backdrop className="fixed inset-0 z-[70] bg-background/70 backdrop-blur-md transition-opacity data-[ending-style]:opacity-0 data-[starting-style]:opacity-0 motion-reduce:transition-none" />
        <Dialog.Popup className="fixed left-1/2 top-1/2 z-[70] flex max-h-[calc(100svh-32px)] w-[min(420px,calc(100vw-32px))] -translate-x-1/2 -translate-y-1/2 flex-col gap-3 overflow-y-auto rounded-2xl border border-border bg-card p-6 text-card-foreground shadow-xl outline-none transition-opacity data-[ending-style]:opacity-0 data-[starting-style]:opacity-0 motion-reduce:transition-none">
          <div className="-ml-4 -mt-3 flex items-center gap-1">
            <BackArrow />
            <div>
              <Dialog.Title className="text-lg font-medium tracking-tight">Your city</Dialog.Title>
              <Dialog.Description className="text-xs text-muted-foreground">Only for the weather. The service gets it to about a kilometre.</Dialog.Description>
            </div>
          </div>
          <button type="button" disabled={busy} onClick={here} className="flex min-h-12 cursor-pointer items-center justify-center gap-2 rounded-full border border-border px-4 text-sm font-medium outline-none hover:bg-muted focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50">
            <LocateFixed aria-hidden="true" className="size-4" /> Use my location
          </button>
          <form role="search" onSubmit={(e) => { e.preventDefault(); void search(text.trim()); }} className="relative">
            <label htmlFor={`${uid}-city`} className="sr-only">Search for a city</label>
            <Search aria-hidden="true" className="pointer-events-none absolute left-3.5 top-1/2 size-4 -translate-y-1/2 text-muted-foreground" />
            <input id={`${uid}-city`} value={text} onChange={(e) => setText(e.target.value)} placeholder="Search for a city" autoComplete="off" className="h-12 w-full rounded-xl border border-border bg-background pl-10 pr-3 text-base outline-none focus-visible:ring-2 focus-visible:ring-ring" />
          </form>
          <p role="status" className="min-h-5 text-sm text-muted-foreground">{busy ? "Looking…" : note}</p>
          {found.length > 0 && (
            <ul className="-mx-2 flex flex-col">
              {found.map((p) => (
                <li key={`${p.name}${p.lat}${p.lon}`}>
                  <button type="button" onClick={() => pick(p)} className="flex min-h-12 w-full cursor-pointer items-center gap-3 rounded-xl px-2 py-1.5 text-left outline-none hover:bg-muted focus-visible:ring-2 focus-visible:ring-ring">
                    <MapPin aria-hidden="true" className="size-4 shrink-0 text-muted-foreground" />
                    <span className="min-w-0">
                      <span className="block text-sm font-medium">{p.name.split(",")[0]}</span>
                      <span className="block text-xs text-muted-foreground">{p.name.split(",").slice(1).join(",").trim()}</span>
                    </span>
                  </button>
                </li>
              ))}
            </ul>
          )}
          <Dialog.Close className="self-end rounded-full px-4 py-2 text-sm text-muted-foreground outline-none hover:text-foreground focus-visible:ring-2 focus-visible:ring-ring">Close</Dialog.Close>
        </Dialog.Popup>
      </Dialog.Portal>
    </Dialog.Root>
  );
}
