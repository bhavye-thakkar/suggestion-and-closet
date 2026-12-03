"use client";

// Wants (docs/shopping/DESIGN.md §5, the twin of app/lib/wants_view.dart): what the owner is looking for, kept in this
// browser (IndexedDB "closet-wants-v1"), each with what was last found for it ("closet-finds-v1", never in the export).
// Tap one to see that and have the stores asked again; delete it when done.
import * as React from "react";
import { Plus, Trash2 } from "lucide-react";
import { OUTLINE, QUIET } from "./full-dialog";
import { aged, decodeShop, editWants, isFresh, priceLine, recheck, sameAsk, searchSite, wantToJson, type Finds, type StoreAnswer, type Want } from "./shop.ts";
import { mayShop, readSwitches } from "./shop-settings";
import { changeSaved, readSaved } from "./storage";

const KEY = "closet-wants-v1", FINDS = "closet-finds-v1", CHANGED = "closet-wants";

const wantsIn = (text: unknown) => decodeShop(text as string | undefined).wants;
export const loadWants = () => readSaved<unknown>(KEY).then(wantsIn);

// read and written in one transaction, each on top of the last, so two quick saves, another tab or a reload halfway
// can't undo each other; when editWants throws, nothing is written
async function change(edit: (wants: Want[]) => Want[], deleted = 0) {
  await changeSaved(KEY, (text) => editWants(text as string | undefined, edit, deleted));
  window.dispatchEvent(new Event(CHANGED));
}
/** Keeps `w` (replacing the want with its id), newest first. */
export const keepWant = (w: Want) => change((all) => [w, ...all.filter((x) => x.id !== w.id)]);
/** `w` as it is now, if it is still kept. */
export const updateWant = (w: Want) => change((all) => all.map((x) => (x.id === w.id ? w : x)));
export const dropWant = (id: string) => change((all) => all.filter((x) => x.id !== id), 1);

/** An import's wants join those there are, after them; the same one only once. Which came in, for `dropWants` to undo. */
export async function addWants(more: Want[]) {
  let came: Want[] = [];
  if (more.length) await change((all) => [...all, ...(came = more.filter((w) => !all.some((x) => x.id === w.id || sameAsk(x, w))))]);
  return came.map((w) => w.id);
}
export const dropWants = (ids: string[]) => change((all) => all.filter((x) => !ids.includes(x.id)), ids.length);

// ponytail: every want's finds in one record, written whole; a record each once there are dozens of wants
type AllFinds = Record<string, Finds> | undefined;
/** What was last found for the want `id`, store by store. */
export const readFinds = (id: string) => readSaved<AllFinds>(FINDS).then((all) => all?.[id] ?? {});
/** `answers` in place of what those stores had; a store that didn't answer keeps what it had. A full storage keeps none:
 *  they are asked again the next time. */
export function keepFinds(id: string, answers: StoreAnswer[]) {
  const at = new Date(), found: Finds = Object.fromEntries(answers.filter((a) => a.outcome === "found").map((a) => [a.store, { at, products: a.products }]));
  return changeSaved(FINDS, (all) => ({ ...(all as AllFinds), [id]: { ...(all as AllFinds)?.[id], ...found } })).catch(() => {});
}
/** When the site opens: the finds of deleted wants go, and the prices that may not be kept any longer (shop.ts: aged). */
const tidyFinds = async () => {
  const wants = await loadWants(), now = new Date();
  await changeSaved(FINDS, (all) => Object.fromEntries(Object.entries((all as AllFinds) ?? {}).filter(([id]) => wants.some((w) => w.id === id)).map(([id, finds]) =>
    [id, Object.fromEntries(Object.entries(finds).map(([s, f]) => [s, isFresh(f.at, now) ? f : { ...f, products: f.products.map((p) => aged(p, f.at)) }]))])));
};

/** The saved wants, read again whenever one is kept or dropped (null until read, undefined: they can't be read now). */
export function useWants() {
  const [wants, setWants] = React.useState<Want[] | null | undefined>(null);
  React.useEffect(() => {
    let gone = false;
    const again = () => void loadWants().catch(() => undefined).then((w) => { if (!gone) setWants(w); });
    again();
    window.addEventListener(CHANGED, again);
    return () => { gone = true; window.removeEventListener(CHANGED, again); };
  }, []);
  return wants;
}

const tried = new Map<string, Date>();
/** Searches the wants that are due again (shop.ts: recheck), one page at a time: a browser without locks never does. */
function recheckWants() {
  if (document.visibilityState !== "visible" || !readSwitches().shopping || !mayShop()) return;
  void navigator.locks?.request("closet-recheck", { ifAvailable: true }, async (mine) => {
    if (!mine) return;
    const as = (w: Want) => JSON.stringify(wantToJson(w));
    await recheck(await loadWants().catch(() => []), {
      tried,
      search: async (w) => {
        const answers = await searchSite(w, readSwitches().on, () => {});
        await keepFinds(w.id, answers);
        return answers;
      },
      // deleted meanwhile, or just opened: left as it is
      put: (w, was) => change((all) => all.map((x) => (x.id === w.id && as(x) === as(was) ? w : x))).catch(() => {}),
    });
  });
}
/** The wants' re-check when the site opens and whenever it comes back to the front. */
export function useRecheck() {
  React.useEffect(() => {
    void tidyFinds().catch(() => {});
    recheckWants();
    document.addEventListener("visibilitychange", recheckWants);
    return () => document.removeEventListener("visibilitychange", recheckWants);
  }, []);
}

/** "2 h ago", "yesterday"… */
function ago(t: Date, now = Date.now()) {
  const m = Math.max(0, Math.round((now - t.getTime()) / 60_000));
  if (m < 1) return "just now";
  if (m < 60) return `${m} min ago`;
  if (m < 60 * 24) return `${Math.round(m / 60)} h ago`;
  const d = Math.round(m / (60 * 24));
  return d === 1 ? "yesterday" : `${d} days ago`;
}

/** The Wardrobe's Wants: `onOpen` searches a want again (its results), `onFind` opens "Find something to buy".
 * `brief`: under the rail in All, where an empty list is only that button. */
export function WantsView({ onOpen, onFind, brief = false }: { onOpen: (w: Want) => void; onFind: () => void; brief?: boolean }) {
  const wants = useWants();
  const [gone, setGone] = React.useState<Want | null>(null); // the one just deleted, for Undo
  const [failed, setFailed] = React.useState("");
  const drop = (w: Want) => dropWant(w.id).then(() => { setGone(w); setFailed(""); }, () => setFailed(`“${w.words}” couldn’t be deleted. It is still here.`));
  const back = (w: Want) => keepWant(w).then(() => { setGone(null); setFailed(""); }, () => setFailed(`“${w.words}” couldn’t be put back. Try Undo again.`));
  if (wants === null) return brief ? null : <div className="min-h-40" aria-busy="true" />;
  if (!wants) return <p role="alert" className="px-6 pt-5 text-center text-sm">Your wants can’t be read just now. They are still saved: reload the page.</p>;
  const find = <button type="button" onClick={onFind} className={`${OUTLINE} mt-3 w-auto! self-center`}><Plus aria-hidden="true" className="size-5" /> Find something to buy</button>;
  const undo = (
    <>
      {gone && (
        <p role="status" className="flex min-h-11 items-center justify-center gap-1 text-sm text-muted-foreground">
          Deleted “{gone.words}”.
          <button type="button" onClick={() => void back(gone)} className={`${QUIET} text-foreground`}>Undo</button>
        </p>
      )}
      {failed && <p role="alert" className="text-center text-sm">{failed}</p>}
    </>
  );
  if (!wants.length && brief) return <div className="flex flex-col items-center">{undo}{find}</div>;
  if (!wants.length) {
    return (
      <div className="flex flex-col items-center px-6 pt-5 text-center">
        <p className="text-[11px] font-semibold tracking-[0.25em] text-muted-foreground">WANTS</p>
        <h2 className="mt-2 text-[26px] font-bold leading-tight tracking-tight">Nothing on your list</h2>
        <p className="mt-1.5 text-[13px] text-muted-foreground">Tap + to find something to buy. What you look for is kept here, with what was found.</p>
        {find}
        {undo}
      </div>
    );
  }
  return (
    <div className="flex flex-col px-4 pt-3.5">
      <p className="text-sm font-semibold">{wants.length} {wants.length === 1 ? "want" : "wants"}</p>
      <ul className="mt-1 flex flex-col">
        {wants.map((w) => (
          <li key={w.id} className="flex items-center gap-1 border-b border-foreground/10 last:border-b-0">
            <button type="button" onClick={() => onOpen(w)} className="flex min-h-16 min-w-0 flex-1 cursor-pointer flex-col justify-center rounded-2xl px-2 py-2 text-left outline-none hover:bg-foreground/5 focus-visible:ring-2 focus-visible:ring-ring">
              <span className="truncate text-[15px] font-medium">{[w.words, priceLine(w), w.size].filter(Boolean).join(" · ")}</span>
              <span className="truncate text-[13px] text-muted-foreground">
                {w.lastChecked ? [`${w.count} last time`, !!w.fresh?.length && `${w.fresh.length} new`, `checked ${ago(w.lastChecked)}`].filter(Boolean).join(" · ") : "Not searched yet"}
              </span>
            </button>
            <button type="button" aria-label={`Delete ${w.words}`} onClick={() => void drop(w)} className="inline-flex size-12 shrink-0 cursor-pointer items-center justify-center rounded-full text-muted-foreground outline-none hover:bg-foreground/5 hover:text-foreground focus-visible:ring-2 focus-visible:ring-ring">
              <Trash2 aria-hidden="true" className="size-5" />
            </button>
          </li>
        ))}
      </ul>
      {undo}
      {find}
    </div>
  );
}
