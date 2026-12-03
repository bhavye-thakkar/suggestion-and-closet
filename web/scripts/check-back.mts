// One Back (components/closet/back.ts) against a stand-in for the browser's history, whose traversals come later, as real
// ones do: node --experimental-strip-types scripts/check-back.mts
import assert from "node:assert/strict";

type Entry = { state: Record<string, unknown> | null; hash: string };
// as Next leaves it on load, under another site's page
const entries: Entry[] = [{ state: null, hash: "other site" }, { state: { __NA: true }, hash: "#today" }];
let at = 1, left = 0;
const heard: Record<string, ((e: unknown) => void)[]> = { popstate: [], hashchange: [] };
const tell = (kind: string) => [...heard[kind]!].forEach((f) => f({ state: entries[at]!.state }));
const go = (n: number) => void setTimeout(() => {
  if (at + n < 1 || at + n >= entries.length) { if (at + n < 1) left++; return; } // off the site, or nowhere
  const was = entries[at]!.hash;
  at += n;
  tell("popstate");
  if (entries[at]!.hash !== was) tell("hashchange");
}, 2);
const put = (state: Entry["state"], hash?: string): Entry => ({ state: state && structuredClone(state), hash: hash ?? entries[at]!.hash });
Object.assign(globalThis, {
  window: { addEventListener: (k: string, f: (e: unknown) => void) => heard[k]!.push(f), removeEventListener: (k: string, f: (e: unknown) => void) => { heard[k] = heard[k]!.filter((x) => x !== f); } },
  location: { get hash() { return entries[at]!.hash; } },
  history: {
    get state() { return entries[at]!.state; },
    pushState: (s: Entry["state"], _: string, h?: string) => { entries.splice(at + 1, Infinity, put(s, h)); at++; },
    replaceState: (s: Entry["state"], _: string, h?: string) => { entries[at] = put(s, h); },
    back: () => go(-1),
    go,
  },
});
const { enter, goBack, startBack } = await import("../components/closet/back.ts");

const settle = () => new Promise((r) => setTimeout(r, 40));
const open: string[] = [];
/** A page as the site's are: Back closes it, and closing it any other way leaves it too. */
function page(name: string, hash?: string) {
  open.push(name);
  const leave = enter({ back: close, hash });
  function close() {
    const i = open.lastIndexOf(name);
    if (i >= 0) open.splice(i, 1);
    leave();
  }
  return close;
}
const here = () => ({ open: [...open], depth: at - 1, hash: entries[at]!.hash });
let typed = 0;
startBack("#wardrobe", () => { typed++; });

await settle();
assert.deepEqual(here(), { open: [], depth: 0, hash: "#wardrobe" }, "it always opens on the Wardrobe");
assert.equal(entries[at]!.state!.__NA, true, "Next's own state stays");

// the browser's Back and the arrow: one page at a time, the top one first, then off the site
page("today", "#today");
await settle();
page("settings");
await settle();
assert.deepEqual(here(), { open: ["today", "settings"], depth: 2, hash: "#today" });
history.back();
await settle();
assert.deepEqual(here(), { open: ["today"], depth: 1, hash: "#today" }, "the browser's Back closes the dialog");
goBack();
await settle();
assert.deepEqual(here(), { open: [], depth: 0, hash: "#wardrobe" }, "the arrow goes to the Wardrobe");
assert.equal(left, 0);
history.back();
await settle();
assert.equal(left, 1, "from the Wardrobe, Back leaves");

// a page closed by its own X takes its entry along, so the next Back isn't spent on it
const x = page("piece");
await settle();
x();
await settle();
assert.deepEqual(here(), { open: [], depth: 0, hash: "#wardrobe" });

// one page that closes as another opens (a photo's tips, then its review) is one entry; two that close at once are two
const tips = page("tips");
await settle();
const before = entries.length;
tips();
const review = page("review");
await settle();
assert.deepEqual([entries.length, here().depth], [before, 1]);
page("again");
await settle();
review();
open.splice(0);
goBack();
await settle();
assert.equal(here().depth, 0);

// a page that opens while a closed one's entry is still on its way out
const a = page("a");
await settle();
a();
await new Promise((r) => setTimeout(r, 1)); // its history.go is under way now
page("b");
await settle();
assert.deepEqual(here(), { open: ["b"], depth: 1, hash: "#wardrobe" });
goBack();
await settle();

// Forward has nothing to open again: it comes back
history.go(1);
await settle();
assert.deepEqual(here(), { open: [], depth: 0, hash: "#wardrobe" });

// a section typed into the address is a new entry as deep as what is open; Back from it goes to the Wardrobe
entries.splice(at + 1, Infinity, { state: null, hash: "#stylist" });
at++;
tell("popstate");
tell("hashchange");
assert.equal(typed, 1, "the page hears of it");
page("stylist", "#stylist");
await settle();
assert.deepEqual([open, entries[at]!.hash, entries[at]!.state!.depth], [["stylist"], "#stylist", 1]);
assert.equal(entries[at]!.state!.__NA, true, "so Next doesn't reload the site on the way back");
goBack();
await settle();
assert.deepEqual([open, entries[at]!.hash, entries[at]!.state!.depth], [[], "#wardrobe", 0]);

console.log("Back closes one page at a time, by the browser's button and by the arrow.");
