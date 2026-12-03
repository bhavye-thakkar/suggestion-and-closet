"use client";

// The site: three sections (Today, Wardrobe, Stylist) under one floating bar, over one closet. The owner can add,
// remove (with undo) and reorder pieces, and export or import everything. The closet and the uploaded photos are
// kept in IndexedDB (closet/storage.ts).
import * as React from "react";
import { ArrowUpRight, ChevronDown, Search, Settings, Sparkles } from "lucide-react";
import { AddSheet, PieceReview } from "@/components/add-flow";
import { AddPieceDialog } from "@/components/add-piece-dialog";
import { BackStep, startBack } from "@/components/closet/back.ts";
import { isPhoto, undoImport, type Backup } from "@/components/closet/backup";
import { RAIL_CATEGORIES, SECTIONS, emptyCloset, startingCloset, type Closet } from "@/components/closet/catalog";
import { CityDialog } from "@/components/closet/city-dialog";
import { useDark, useReducedMotion } from "@/components/closet/common";
import { GlassButton, GlassMenu, PRESS, PathIcon, Rim, glassStyle } from "@/components/closet/glass";
import { Intro } from "@/components/closet/intro";
import { CleanupDialog, LaundryView, SearchDialog, placed, uncut, type Placed } from "@/components/closet/laundry";
import { LikeFlow, likePiece } from "@/components/closet/like-flow";
import { useLinkFlow, type FromLink } from "@/components/closet/link-flow";
import { SettingsDialog } from "@/components/closet/settings-dialog";
import type { Product, Want } from "@/components/closet/shop.ts";
import { OPEN_WANT } from "@/components/closet/shop-results";
import { PlusSheet, ShopFlow } from "@/components/closet/shop-sheet";
import { readSwitches, wake } from "@/components/closet/shop-settings";
import { inkOn } from "@/components/closet/sky";
import { keepForGood, readSaved, writeSaved } from "@/components/closet/storage";
import { Quiz, StyleSheet, StylistIntro } from "@/components/closet/style-quiz";
import { StylistPage, skyTomorrow } from "@/components/closet/stylist-page";
import { isEmptyTaste } from "@/components/closet/taste";
import { TodayPage, skyNow } from "@/components/closet/today";
import { useDay } from "@/components/closet/use-day";
import { useTaste } from "@/components/closet/use-taste";
import { WantsView, addWants, dropWants, loadWants, useRecheck, useWants } from "@/components/closet/wants-view";
import { BAR_SPACE, SectionBar } from "@/components/section-bar";
import { ClothingRailHero, PieceDialog, type PieceActions, type RailGarment } from "@/components/ui/product-rail-gallery";

const KEY = "closet-v1", PHOTOS = "photos-v1", MAX_PHOTOS = 80;
type Toast = { key: number; text: string; undo?: () => void };
/** The review page: a new photo (or one from a store's link), or a piece to edit (`done` hears how it ended). */
type Review = { category: string; photo?: string; pasted?: boolean; piece?: RailGarment; done?: (how: "moved" | void) => void } & Partial<Pick<FromLink, "draft" | "views" | "auto">>;
/** The owner's own photos among the pieces': a store's pictures (a piece with a link) aren't. */
const ownPhotos = (closet: Closet) => Object.values(closet).flat().flatMap((g) => (g.link ? [] : [g.image])).filter(isPhoto);

/** Nothing saved: a new closet, empty. A type an older closet doesn't have yet gets the built-in pieces. */
function readCloset(saved: unknown): Closet {
  const base = saved ? startingCloset() : emptyCloset();
  if (saved && typeof saved === "object") {
    for (const c of RAIL_CATEGORIES) {
      const list = (saved as Record<string, unknown>)[c.id];
      if (Array.isArray(list)) base[c.id] = list.filter((g): g is RailGarment => !!g && typeof g.id === "string" && typeof g.name === "string");
    }
  }
  return base;
}

/** The saved closet and photos; a closet an earlier version left in localStorage moves over. `kept`: that is how they are on the disk. */
async function load(): Promise<{ closet: Closet; photos: string[]; kept: { closet?: Closet; photos?: string[] } }> {
  const [saved, photos] = await Promise.all([readSaved<unknown>(KEY), readSaved<unknown>(PHOTOS)]);
  let old: unknown;
  if (saved === undefined) {
    try { old = JSON.parse(localStorage.getItem(KEY) ?? "null"); } catch { old = {}; /* unreadable, so not a new one: the built-in closet */ }
  }
  const closet = readCloset(saved ?? old);
  const all = [...new Set([...(Array.isArray(photos) ? photos.filter(isPhoto) : []), ...ownPhotos(closet)])];
  return { closet, photos: all, kept: { closet: saved === undefined ? undefined : closet, photos: Array.isArray(photos) && photos.length === all.length ? all : undefined } };
}
const notSaved = (what: string, e: unknown) => `Could not save the ${what}: ${(e as Error | null)?.name === "QuotaExceededError" ? "this browser's storage is full" : "this browser didn't take it"}.`;

/** The section in the address (#today). */
const HOME = SECTIONS.findIndex((s) => s.id === "wardrobe");
const sectionAt = () => {
  const i = SECTIONS.findIndex((s) => `#${s.id}` === window.location.hash);
  return i < 0 ? HOME : i;
};

export default function ClosetApp() {
  const dark = useDark();
  const reduced = useReducedMotion();
  const [section, setSection] = React.useState(HOME);
  const [selected, setSelected] = React.useState(0);
  const [closet, setCloset] = React.useState<Closet>(emptyCloset);
  const [photos, setPhotos] = React.useState<string[]>([]);
  const [loaded, setLoaded] = React.useState(false);
  /** The saved closet is in, or can't be read: only then do the Wardrobe and the bar paint, so their first paint is the one that stays. */
  const [ready, setReady] = React.useState(false);
  /** Why the saved closet isn't here. Until it is, nothing can be added: it would be lost. */
  const [trouble, setTrouble] = React.useState("");
  /** The category "Add a piece" opens on (its tips first); null = closed. */
  const [adding, setAdding] = React.useState<string | null>(null);
  /** The drawings form, from "No photo? Pick a drawing". */
  const [drawing, setDrawing] = React.useState<string | null>(null);
  const [review, setReview] = React.useState<Review | null>(null);
  /** What the Wardrobe shows: the rail, the chair (worn), the wash or the wants. */
  const [view, setView] = React.useState<"all" | "worn" | "washing" | "wants">("all");
  /** The round +'s small sheet; Find something to buy (true: its form; text: with those words) or a want's results. */
  const [plus, setPlus] = React.useState(false);
  const [shop, setShop] = React.useState<Want | string | true | null>(null);
  /** Find something like this: from a photo to choose (true), or a piece's own. */
  const [like, setLike] = React.useState<string | true | null>(null);
  const wants = useWants();
  useRecheck();
  // back from a shop's page in the same tab: the finds that were open, open again
  React.useEffect(() => {
    let id: string | null = null;
    try { id = sessionStorage.getItem(OPEN_WANT); } catch { /* none */ }
    if (id) void loadWants().then((all) => { const w = all.find((x) => x.id === id); if (w) setShop((s) => s ?? w); }).catch(() => {});
  }, []);
  /** "Paste a link": its pages, and the way to start one. */
  const [linkPage, readLink] = useLinkFlow();
  const [searching, setSearching] = React.useState(false);
  const [cleaning, setCleaning] = React.useState(false);
  /** A piece's page opened from the chair, the wash or a search. */
  const [showing, setShowing] = React.useState<Placed | null>(null);
  const [stylistIntro, setStylistIntro] = React.useState(false);
  const [quiz, setQuiz] = React.useState(false);
  const [styleSheet, setStyleSheet] = React.useState(false);
  const [asking, setAsking] = React.useState(false);
  const [settings, setSettings] = React.useState(false);
  const [types, setTypes] = React.useState(false);
  /** The piece just added: its rail turns it to the front. */
  const [fresh, setFresh] = React.useState<string | null>(null);
  const [toast, setToast] = React.useState<Toast | null>(null);
  const toastTimer = React.useRef(0);
  const closetRef = React.useRef(closet);
  closetRef.current = closet;
  const taste = useTaste();
  const day = useDay(closet, taste.taste);

  const say = React.useCallback((text: string, undo?: () => void) => {
    window.clearTimeout(toastTimer.current);
    setToast({ key: Date.now(), text, undo });
    toastTimer.current = window.setTimeout(() => setToast(null), undo ? 8000 : 6000);
  }, []);

  // follow the system theme (the Flutter app does too). layout.tsx sets it before the first paint; this reads the system
  // itself, because `dark` is still false on the first run and would take the dark theme away for a frame.
  React.useEffect(() => { document.documentElement.classList.toggle("dark", window.matchMedia("(prefers-color-scheme: dark)").matches); }, [dark]);
  React.useEffect(() => {
    let gone = false;
    // storage that never answers (an old Safari bug) still gets a Wardrobe: an empty one, swapped if the saved one comes
    const slow = window.setTimeout(() => { setReady(true); setTrouble("Still reading your closet…"); }, 1000);
    load().then(
      (s) => { if (!gone) { onDisk.current = s.kept; setCloset(s.closet); setPhotos(s.photos); setLoaded(true); setReady(true); setTrouble(""); } },
      () => { if (!gone) { setReady(true); setTrouble("Your closet can’t be read just now. What was saved is still there: reload the page. Some private windows can’t keep a closet at all."); } },
    ).finally(() => window.clearTimeout(slow));
    return () => { gone = true; window.clearTimeout(slow); };
  }, []);
  /** The closet and the photos as they are on the disk: loading them, or what another tab saved, is nothing to save. */
  const onDisk = React.useRef<{ closet?: Closet; photos?: string[] }>({});
  /** The other tabs, told after each save: they read it again, or an older one would be written over it there. */
  const tabs = React.useRef<BroadcastChannel | null>(null);
  React.useEffect(() => {
    const ch = (tabs.current = new BroadcastChannel("ambara-closet"));
    // ponytail: changed in both tabs within the same second, the last save stays
    ch.onmessage = () => void load().then((s) => {
      if (unsaved.current) return;
      onDisk.current = s.kept;
      setCloset(s.closet);
      setPhotos(s.photos);
    }).catch(() => {});
    return () => ch.close();
  }, []);
  // The closet is saved a moment after it last changed, not on every change: a hanger carried along the rail changes it on
  // every swap, and each save copies every photo in it. Hiding or leaving the page saves at once.
  const unsaved = React.useRef(false);
  const saveCloset = React.useCallback(() => {
    if (!unsaved.current) return;
    unsaved.current = false;
    onDisk.current.closet = closetRef.current;
    writeSaved(KEY, closetRef.current).then(
      () => { tabs.current?.postMessage(""); try { localStorage.removeItem(KEY); } catch { /* the old copy can stay */ } },
      // tried again with the next change, when a photo is forgotten and when the page is left
      (e) => { unsaved.current = true; onDisk.current.closet = undefined; say(notSaved("closet", e)); },
    );
  }, [say]);
  React.useEffect(() => {
    if (!loaded) return;
    unsaved.current = closet !== onDisk.current.closet;
    if (!unsaved.current) return;
    const t = window.setTimeout(saveCloset, 400);
    return () => window.clearTimeout(t);
  }, [closet, loaded, saveCloset]);
  React.useEffect(() => {
    const hidden = () => { if (document.visibilityState === "hidden") saveCloset(); };
    window.addEventListener("pagehide", saveCloset);
    document.addEventListener("visibilitychange", hidden);
    return () => { window.removeEventListener("pagehide", saveCloset); document.removeEventListener("visibilitychange", hidden); };
  }, [saveCloset]);
  React.useEffect(() => {
    if (!loaded || photos === onDisk.current.photos) return;
    onDisk.current.photos = photos;
    writeSaved(PHOTOS, photos).then(
      () => { tabs.current?.postMessage(""); saveCloset(); },
      (e) => { onDisk.current.photos = undefined; say(notSaved("photo", e)); },
    );
  }, [photos, loaded, say, saveCloset]);
  React.useEffect(() => () => window.clearTimeout(toastTimer.current), []);
  // it always opens on Wardrobe, whatever address it was left on; a section typed into the address works once it is open
  React.useEffect(() => { void wake(); }, []);
  React.useEffect(() => startBack(`#${SECTIONS[HOME]!.id}`, () => { setSection(sectionAt()); setFresh(null); }), []);

  const category = RAIL_CATEGORIES[selected] ?? RAIL_CATEGORIES[0];
  const id = category.id;
  const items = closet[id] ?? [];

  const show = (i: number) => {
    setSection(i); // the address follows (BackStep, below)
    setFresh(null);
    window.scrollTo(0, 0);
  };
  const go = (i: number) => {
    if (i === 1 && section === 1) { // Wardrobe again: the rail, then its list of types
      if (view !== "all") setView("all");
      else setTypes((t) => !t);
      return;
    }
    show(i);
    // the Stylist's first visit: what its quiz is for
    if (i === 2 && !taste.seen("stylist") && isEmptyTaste(taste.taste)) {
      taste.see("stylist");
      setStylistIntro(true);
    }
  };

  const move = (from: number, to: number) =>
    setCloset((c) => {
      const list = [...(c[id] ?? [])];
      list.splice(to, 0, ...list.splice(from, 1));
      return { ...c, [id]: list };
    });

  const removeAt = (cat: string, index: number) => {
    const piece = closetRef.current[cat]?.[index];
    if (!piece) return;
    setCloset((c) => ({ ...c, [cat]: (c[cat] ?? []).filter((_, i) => i !== index) }));
    say(`Removed ${piece.name}`, () => setCloset((c) => {
      const list = [...(c[cat] ?? [])];
      list.splice(Math.min(index, list.length), 0, piece);
      return { ...c, [cat]: list };
    }));
  };

  const add = (cat: string, piece: RailGarment) => {
    keepForGood();
    setCloset((c) => ({ ...c, [cat]: [...(c[cat] ?? []), piece] }));
    setAdding(null);
    setDrawing(null);
    setShop(null);
    setSelected(Math.max(0, RAIL_CATEGORIES.findIndex((c) => c.id === cat)));
    setView("all");
    if (section !== 1) show(1); // show it where it hangs
    setFresh(piece.id);
    say(piece.status === "arriving" ? "On its way, and on your rail. Tap “It’s here” on its page when it comes." : "Added to your wardrobe", () => setCloset((c) => ({ ...c, [cat]: (c[cat] ?? []).filter((g) => g.id !== piece.id) })));
  };
  /** A piece from a product's link, the clipboard's or a typed one, or from a find that was `bought`: that one is made
   *  and hung without another question. */
  const fromLink = async (cat: string, bought?: Product, size?: string, owned?: boolean) => {
    const got = await readLink({
      closet: closetRef.current, category: cat, bought, size, owned,
      onOpen: (g) => { setShop(null); setShowing({ category: categoryOf(g.id)!, piece: g }); },
    });
    if (got) setReview(got);
  };

  // ---- a piece's page: where it is, edit, what goes with it (app/lib/main.dart) ----
  const categoryOf = (pieceId: string) => RAIL_CATEGORIES.find((c) => closetRef.current[c.id]?.some((g) => g.id === pieceId))?.id;
  const replace = (cat: string, g: RailGarment) => setCloset((c) => ({ ...c, [cat]: (c[cat] ?? []).map((x) => (x.id === g.id ? g : x)) }));
  const actions: PieceActions = {
    setStatus: (g, status) => {
      const cat = categoryOf(g.id);
      if (!cat) return;
      const now: RailGarment = { ...g, status };
      if (status === "available") delete now.status;
      replace(cat, now);
      setShowing((p) => (p?.piece.id === g.id ? { ...p, piece: now } : p));
    },
    edit: (g) => new Promise((done) => {
      const cat = categoryOf(g.id);
      if (!cat) return done();
      setReview({ category: cat, piece: g, done });
    }),
    style: (g) => {
      const cat = categoryOf(g.id);
      if (!cat || !day) return;
      setShowing(null);
      const today = day.pin(day.now, cat, g.id);
      if (!today) day.pin(day.tomorrow, cat, g.id);
      show(today ? 0 : 2);
      say(`A look round your ${g.name}`);
    },
    // read when a piece's page is drawn: Shopping may have been switched since
    get like() {
      return !readSwitches().shopping ? undefined : (g: RailGarment) => {
        const l = likePiece(g);
        if ("photo" in l) setLike(l.photo);
        else setShop(l.words);
      };
    },
  };
  const saveReview = (cat: string, piece: RailGarment) => {
    const r = review;
    setReview(null);
    if (!r?.piece) {
      add(cat, piece);
      return;
    }
    if (cat === r.category) {
      replace(cat, piece);
      setShowing((p) => (p?.piece.id === piece.id ? { category: cat, piece } : p));
      r.done?.();
      return;
    }
    // another kind of piece now: it hangs on that rail, and its page closes
    setCloset((c) => ({ ...c, [r.category]: (c[r.category] ?? []).filter((x) => x.id !== piece.id), [cat]: [...(c[cat] ?? []), piece] }));
    setShowing(null);
    r.done?.("moved");
    say(`Moved to ${RAIL_CATEGORIES.find((c) => c.id === cat)?.label}`);
  };
  const cleaned = (changed: Record<string, RailGarment>) => {
    setCleaning(false);
    const n = Object.keys(changed).length;
    if (!n) return;
    const before = closetRef.current;
    setCloset((c) => Object.fromEntries(Object.entries(c).map(([k, list]) => [k, list.map((g) => changed[g.id] ?? g)])));
    say(`Cut out ${n} ${n === 1 ? "photo" : "photos"}`, () => setCloset(before));
  };

  const keepPhoto = (p: string) => {
    setPhotos((list) => [p, ...list.filter((x) => x !== p)].slice(0, MAX_PHOTOS));
  };
  const forgetPhoto = (p: string) => {
    const before = photos;
    setPhotos((list) => list.filter((x) => x !== p));
    say("Forgot a photo", () => setPhotos(before));
  };

  const data: Backup | null = day && loaded ? { closet, photos, day: day.data, taste: taste.taste, wants: wants ?? undefined } : null;
  const bring = (b: Backup, replaced: boolean) => {
    if (!day) return;
    keepForGood();
    const before = { closet, photos, day: day.data, taste: taste.taste }, brought = readCloset(b.closet);
    const came = addWants(b.wants ?? []).catch(() => null);
    const put = (x: Backup, now: (c: Closet) => Closet) => {
      setCloset(now);
      setPhotos([...new Set([...x.photos, ...ownPhotos(x.closet)])]);
      day.restore(x.day);
      if (x.taste) taste.set(x.taste);
    };
    put(b, () => brought);
    const undo = () => {
      put(before, (now) => undoImport(now, before.closet, brought, replaced));
      void came.then((ids) => (ids?.length ? dropWants(ids) : undefined)).catch(() => say("The imported wants couldn’t be taken out again"));
    };
    say("Imported your data", undo);
    void came.then((ids) => { if (!ids) say("Imported, but the wants couldn’t be saved", undo); });
  };

  const n = items.length;
  const openAdd = (category?: string) => (loaded ? setAdding(category ?? id) : say(trouble));
  const photosToCut = view === "all" ? uncut(closet).length : 0;
  const count = (s: string) => placed(closet, (g) => g.status === s).length;

  const askCity = () => setAsking(true);
  const openSettings = () => (loaded ? setSettings(true) : say(trouble));
  const barDark = !day || section === 1 ? dark : section === 0 ? skyNow(day).tone.dark : skyTomorrow(day).tone.dark;

  // All / Worn / Washing / Wants: the rail, the chair, the wash or what is looked for
  const views = (
    <div role="group" aria-label="What to show" className="relative mt-2.5 inline-flex shrink-0 gap-1 p-1 sm:mt-0" style={glassStyle(dark, { blur: false, radius: 99 })}>
      <Rim dark={dark} radius={99} />
      {(["all", "worn", "washing", "wants"] as const).map((v) => {
        const label = v === "all" ? "All" : v === "worn" ? "Worn" : v === "washing" ? "Washing" : "Wants", k = v === "all" ? 0 : v === "wants" ? wants?.length ?? 0 : count(v), on = view === v;
        return (
          <button key={v} type="button" aria-pressed={on} aria-label={v === "all" ? label : `${label}: ${k}`} onClick={() => { setView(v); setFresh(null); }}
            // one line with its counts down to 320 px wide; the press reaches 6 px above and below, 48 in all
            className={`relative min-h-9 min-w-12 whitespace-nowrap rounded-full px-2 text-[13px] font-semibold before:absolute before:-inset-y-1.5 before:inset-x-0 min-[390px]:min-w-16 min-[390px]:px-3.5 min-[390px]:text-[13.5px] ${PRESS}`} style={on ? { background: inkOn(dark), color: dark ? "#0a0a0a" : "#fff" } : { color: inkOn(dark), opacity: 0.7 }}>
            {k ? `${label} ${k}` : label}
          </button>
        );
      })}
    </div>
  );
  // the Wardrobe's top: search, the type, settings; All / Worn / Washing; photos still to cut out
  const wardrobeTop = (
    <div className="relative z-20 flex flex-col items-center px-4 pt-3">
      <div className="flex w-full items-center justify-center gap-2">
        <GlassButton dark={dark} aria-label="Search the wardrobe" onClick={() => setSearching(true)} className="flex size-12 shrink-0 items-center justify-center"><Search aria-hidden="true" className="size-[23px]" /></GlassButton>
        <div className="flex min-w-0 flex-1 items-center justify-center gap-3">
          <GlassMenu
            dark={dark}
            open={types}
            onOpenChange={(open, event) => {
              // a press on the bar's own Wardrobe button toggles the list itself (go, above)
              if (!open && event.target instanceof Element && event.target.closest('[data-section="wardrobe"]')) return;
              setTypes(open);
            }}
            trigger={
              <GlassButton dark={dark} aria-label={`Type: ${category.label}`} className="flex min-h-[46px] items-center gap-2.5 px-4 text-[15px] font-semibold">
                <PathIcon d={category.icon} width={1.8} /> {category.label} <ChevronDown aria-hidden="true" className="size-5" />
              </GlassButton>
            }
            items={RAIL_CATEGORIES.map((c, i) => ({ label: c.label, icon: <PathIcon d={c.icon} />, note: String(closet[c.id]?.length ?? 0), selected: i === selected, onSelect: () => { setSelected(i); setFresh(null); setView("all"); } }))}
          />
          {/* on a wide screen, beside the type: the rail keeps its room above the bar */}
          <div className="hidden sm:block">{views}</div>
        </div>
        <GlassButton dark={dark} aria-label="Settings" onClick={openSettings} className="flex size-12 shrink-0 items-center justify-center"><Settings aria-hidden="true" className="size-[22px]" /></GlassButton>
      </div>
      {/* on a phone, its own row under the type */}
      <div className="sm:hidden">{views}</div>
      {trouble && <p role="alert" className="mt-2.5 max-w-[520px] text-center text-sm">{trouble}</p>}
      {photosToCut > 0 && (
        <GlassButton dark={dark} radius={20} onClick={() => setCleaning(true)} className="mt-2.5 flex w-full max-w-[520px] items-center gap-3 py-2.5 pl-3 pr-3.5 text-left">
          <Sparkles aria-hidden="true" className="size-[22px] shrink-0" />
          <span className="min-w-0 flex-1">
            <span className="block text-[14.5px] font-semibold">Cut out your photos</span>
            <span className="block text-xs opacity-65">{photosToCut} still {photosToCut === 1 ? "has its" : "have their"} background · in your browser</span>
          </span>
          <ArrowUpRight aria-hidden="true" className="size-[18px] shrink-0" />
        </GlassButton>
      )}
    </div>
  );

  return (
    <div className="min-h-svh w-full bg-background text-foreground">
      {/* Back goes from Worn, Washing or Wants to All, and from Today or Stylist to the Wardrobe, before it leaves (as the
          app's). First here, so they stand under the dialogs (back.ts). */}
      <BackStep on={view !== "all"} onBack={() => { setView("all"); setFresh(null); }} />
      <BackStep on={section !== HOME} hash={`#${SECTIONS[section]!.id}`} onBack={() => show(HOME)} />
      {section === 1 && !ready ? (
        // the Wardrobe waits for the saved closet (as Today waits for the day): no built-in rail first, no banner pushing it down
        <main className="min-h-svh" aria-busy="true" />
      ) : section === 1 && view !== "all" ? (
        <main className="min-h-svh" style={{ paddingBottom: BAR_SPACE, paddingTop: "env(safe-area-inset-top)" }}>
          {/* the same top as the rail's, full width, so nothing moves when the view changes */}
          {wardrobeTop}
          <div className="mx-auto max-w-[900px]">
            {view === "wants" ? <WantsView onOpen={setShop} onFind={() => setShop(true)} /> : <LaundryView status={view} pieces={placed(closet, (g) => g.status === view)} onStatus={(p, s) => actions.setStatus(p.piece, s)} onOpen={setShowing} />}
          </div>
          <div aria-hidden="true" className="pointer-events-none fixed inset-x-0 bottom-0 z-30 h-28 bg-linear-to-t from-background from-30% to-transparent" />
        </main>
      ) : section === 1 ? (
        <>
          <ClothingRailHero
            key={id}
            brushKey={id}
            items={items}
            hanger="none"
            show={fresh}
            // the whole page is the rail's own lit background, down past the bar
            className="min-h-svh"
            style={{ paddingBottom: BAR_SPACE, paddingTop: "env(safe-area-inset-top)" }}
            top={wardrobeTop}
            heading="A clothing rail you can handle, right on the page."
            caption={n ? "Brush along the rail, slide a hanger, lift a piece to see it all round." : `No ${category.label.toLowerCase()} on the rail yet.`}
            onRemove={(index) => removeAt(id, index)}
            onMove={move}
            actions={actions}
            tops={id === "tees-shirts"}
            action={
              // on a phone the + in the bar is right there, and this button would lie under the bar
              <>
                <button type="button" onClick={() => openAdd()} className="hidden rounded-full bg-foreground px-5 py-2.5 text-sm font-medium text-background shadow-sm outline-none transition-opacity hover:opacity-90 focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 sm:inline-flex">
                  Add a piece
                </button>
                {/* the wants are in All too (the owner, 2 Dec 2026) */}
                <div className="w-full max-w-[640px] text-left"><WantsView brief onOpen={setShop} onFind={() => setShop(true)} /></div>
              </>
            }
          />
          {/* what scrolls under the bar fades out, so no words show between the bar and the + */}
          <div aria-hidden="true" className="pointer-events-none fixed inset-x-0 bottom-0 z-30 h-28 bg-linear-to-t from-background from-30% to-transparent" />
        </>
      ) : !day ? (
        <main className="min-h-svh" aria-busy="true" />
      ) : section === 0 ? (
        <TodayPage day={day} closet={closet} onAdd={openAdd} askCity={askCity} openSettings={openSettings} onWash={() => { setView("washing"); show(1); }} />
      ) : (
        <StylistPage day={day} closet={closet} onAdd={openAdd} askCity={askCity} openSettings={openSettings} onStyle={() => setStyleSheet(true)} />
      )}

      {/* with the page, so it never shows in the light theme over a dark page while the script loads */}
      {ready && <SectionBar selected={section} onSelect={go} onAdd={() => (loaded && readSwitches().shopping ? setPlus(true) : openAdd())} dark={barDark} />}

      {plus && <PlusSheet onAdd={() => { setPlus(false); openAdd(); }} onFind={() => { setPlus(false); setShop(true); }} onLike={() => { setPlus(false); setLike(true); }} onClose={() => setPlus(false)} />}
      {like && <LikeFlow photo={like === true ? undefined : like} onWords={(w) => { setLike(null); setShop(w); }} onClose={() => setLike(null)} />}
      {shop && <ShopFlow start={shop === true ? undefined : shop} closet={closet} weather={day && day.weatherOn(day.now)} who={taste.taste.who} onBought={(p, size, owned) => void fromLink(id, p, size, owned)} onClose={() => setShop(null)} />}
      {adding && <AddSheet onClose={() => setAdding(null)} onPhoto={(photo, pasted) => { setReview({ category: adding, photo, pasted }); setAdding(null); }} onDrawing={() => { setDrawing(adding); setAdding(null); }} onLink={readSwitches().shopping ? () => { setAdding(null); void fromLink(adding); } : undefined} />}
      {linkPage}
      {drawing && <AddPieceDialog category={drawing} closet={closet} photos={photos} onPhoto={keepPhoto} onForget={forgetPhoto} onAdd={add} onClose={() => setDrawing(null)} />}
      {review && <PieceReview key={review.piece?.id ?? review.photo?.slice(-40)} category={review.category} photo={review.photo} pasted={review.pasted} piece={review.piece} draft={review.draft} views={review.views} auto={review.auto} onSave={saveReview} onClose={() => { review.done?.(); setReview(null); }} />}
      {showing && (
        <PieceDialog
          key={showing.piece.id}
          item={closet[showing.category]?.find((g) => g.id === showing.piece.id) ?? showing.piece}
          onClose={() => setShowing(null)}
          onRemove={() => { const i = closet[showing.category]?.findIndex((g) => g.id === showing.piece.id) ?? -1; setShowing(null); if (i >= 0) removeAt(showing.category, i); }}
          actions={actions}
          tops={showing.category === "tees-shirts"}
        />
      )}
      {searching && <SearchDialog closet={closet} onOpen={setShowing} onClose={() => setSearching(false)} />}
      {cleaning && <CleanupDialog pieces={uncut(closet)} onDone={cleaned} onClose={() => setCleaning(false)} />}
      {taste.loaded && !taste.seen("intro") && <Intro onDone={(addNow) => { taste.see("intro"); if (addNow) openAdd(); }} />}
      {stylistIntro && <StylistIntro onDone={(goOn) => { setStylistIntro(false); if (goOn) setQuiz(true); }} />}
      {quiz && <Quiz closet={closet} from={taste.taste} onDone={(t) => { setQuiz(false); if (t) { taste.set(t); say("Your looks now lean your way"); } }} />}
      {styleSheet && <StyleSheet taste={taste.taste} closet={closet} onRetake={() => setQuiz(true)} onClose={() => setStyleSheet(false)} />}
      {day && <CityDialog open={asking} onOpenChange={setAsking} onPick={day.setPlace} />}
      {day && data && <SettingsDialog open={settings} onOpenChange={setSettings} day={day} data={data} onImport={bring} askCity={askCity} />}

      {toast && (
        <div className="pointer-events-none fixed inset-x-0 z-[80] flex justify-center px-4" style={{ bottom: "calc(96px + env(safe-area-inset-bottom))" }}>
          <div key={toast.key} role="status" className={`pointer-events-auto flex min-h-11 items-center gap-4 rounded-md bg-neutral-900 py-2 pl-4 pr-2 text-sm text-neutral-50 shadow-lg dark:bg-neutral-100 dark:text-neutral-900 ${reduced ? "" : "animate-in fade-in slide-in-from-bottom-2 duration-200"}`}>
            <span className="pr-2">{toast.text}</span>
            {toast.undo && (
              <button
                type="button"
                onClick={() => { toast.undo?.(); window.clearTimeout(toastTimer.current); setToast(null); }}
                className="cursor-pointer rounded px-3 py-1.5 text-sm font-medium uppercase tracking-wide text-sky-300 outline-none hover:bg-white/10 focus-visible:ring-2 focus-visible:ring-sky-300 dark:text-sky-700 dark:hover:bg-black/10"
              >
                Undo
              </button>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
