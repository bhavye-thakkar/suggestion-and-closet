// One Back for the whole site. Everything over the Wardrobe's rail (Today or Stylist, the Wardrobe's other views, a
// dialog, a piece's page, a step of the quiz) is one entry in the browser's history. So the browser's Back, a phone's
// back swipe and the arrow at the top left of a page (goBack) are the same thing: `popped` closes the top page, and from
// the rail itself Back leaves the site (ADR-10, as the app's). A page closed any other way (X, Escape, Save) takes its
// entry out of the history again.
//
// Why real entries, not one entry put back after each Back: Chrome skips an entry that was added without the visitor
// having touched the page since, so a second Back in a row would leave the site.
import * as React from "react";

type Page = { back: () => void; hash?: string };
/** The pages open now, the top one last. */
const pages: Page[] = [];
/** The address with no section open. */
let home = "";
let timer: ReturnType<typeof setTimeout> | undefined;
/** Our own history.go is under way: its popstate closes nothing. */
let going: ReturnType<typeof setTimeout> | undefined;
/** The last state written, with what Next keeps in it. */
let known: object | null = null;

const depth = () => Number((history.state as { depth?: number } | null)?.depth) || 0;
/** The address with the first `n` pages open. */
const hashAt = (n: number) => pages.slice(0, n).findLast((p) => p.hash)?.hash ?? home;
/** Writes an entry that stands for the first `n` pages, with whatever Next keeps in its state. */
const put = (how: "pushState" | "replaceState", n: number) => history[how]({ ...((history.state as object | null) ?? known), depth: n }, "", hashAt(n));

/** Makes the history as deep as the pages open, and the address the section's. Run a moment after a change, so a page
 *  that closes as another opens (a photo's tips, then its review) changes nothing. */
function sync() {
  if (going !== undefined) return; // its popstate runs this again
  const at = depth(), n = pages.length;
  if (at > n) {
    // a browser that can't go back that far never answers: then this entry stands for what is open
    going = setTimeout(() => { going = undefined; put("replaceState", pages.length); }, 1000);
    history.go(n - at);
    return;
  }
  if ((history.state as { depth?: number } | null)?.depth === undefined || location.hash !== hashAt(at)) put("replaceState", at);
  for (let i = at + 1; i <= n; i++) put("pushState", i);
  known = history.state as object | null;
}
function soon() {
  clearTimeout(timer);
  timer = setTimeout(sync, 0);
}

function popped(e: PopStateEvent) {
  if (going !== undefined) {
    clearTimeout(going);
    going = undefined;
  } else if (e.state === null) {
    return; // an address typed by hand: `typed` sees to it
  } else {
    for (const p of pages.splice(depth()).reverse()) p.back();
  }
  soon(); // after a Forward there is nothing to open again, so it comes back
}

/** Watches the browser's Back; `onAddress` hears of a section typed into the address (#today). Gives the way to stop. */
export function startBack(homeHash: string, onAddress: () => void) {
  home = homeHash;
  const typed = () => {
    if (history.state !== null) return; // our own, or a Back
    history.replaceState({ ...known, depth: pages.length }, "");
    onAddress();
    soon();
  };
  window.addEventListener("popstate", popped);
  window.addEventListener("hashchange", typed);
  soon();
  return () => {
    window.removeEventListener("popstate", popped);
    window.removeEventListener("hashchange", typed);
  };
}

/** A page opened; gives the way to say it closed. */
export function enter(page: Page) {
  pages.push(page);
  soon();
  return () => {
    const i = pages.indexOf(page);
    if (i >= 0) pages.splice(i, 1);
    soon();
  };
}

/** What the arrow at the top left does: the browser's own Back. */
export function goBack() {
  if (depth() > 0) history.back();
  else pages.pop()?.back(); // the browser kept no entry for it (Safari stops at 100 in 30 s)
}

/** While `on`, the browser's Back runs `back` (which closes this page) instead of leaving. `hash`: its section's address. */
export function usePage(back: () => void, on = true, hash?: string) {
  const ref = React.useRef(back);
  ref.current = back;
  React.useEffect(() => (on ? enter({ back: () => ref.current(), hash }) : undefined), [on, hash]);
}

/** usePage as an element, for a page's own steps and for ClosetApp, whose sections must stand under the dialogs: effects
 *  run children first, so it comes first among the children. */
export function BackStep({ onBack, on = true, hash }: { onBack: () => void; on?: boolean; hash?: string }) {
  usePage(onBack, on, hash);
  return null;
}
