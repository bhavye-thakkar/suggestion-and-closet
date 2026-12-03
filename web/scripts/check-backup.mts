// Export and import, against the file the app's tests read too.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { countBackup, makeBackup, mergeBackup, readBackup, undoImport } from "../components/closet/backup.ts";
import { startingCloset } from "../components/closet/catalog.ts";

const b = readBackup(readFileSync(new URL("../../app/test/backup_sample.json", import.meta.url), "utf8"));
assert.deepEqual(b.closet["tees-shirts"]!.map((g) => g.id), ["polo-forest", "own-1", "own-2"]); // no remote, unsafe, double or nameless ones
assert.deepEqual(Object.keys(b.closet), ["tees-shirts", "shoes"]);
assert.equal(b.closet["tees-shirts"]![2]!.color, "#336699");
assert.deepEqual([b.closet["tees-shirts"]![1]!.status, b.closet["tees-shirts"]![1]!.link], ["arriving", "https://thehouseofrare.com/products/paintt-mens-shirt-green"], "bought, with its store's page");
assert.deepEqual([b.closet["tees-shirts"]![2]!.status, b.closet["tees-shirts"]![2]!.link], [undefined, undefined], "an unknown status reads as available; only https links");
assert.equal(b.photos.length, 1);
assert.deepEqual(Object.keys(b.day.looks), ["2026-11-24"]);
assert.deepEqual(b.day.place, { name: "Ahmedabad, Gujarat, India", lat: 23.03, lon: 72.59 });
assert.equal(b.day.fahrenheit, true);
assert.equal(countBackup(b), "4 pieces, 1 photo, 1 chosen look, 1 want");
const w = b.wants![0]!;
assert.deepEqual([b.wants!.length, w.id, w.words, w.maxPrice, w.size, w.forWhom, w.stores.includes("hm")], [1, "w-1", "linen shirt", 1500, "M", "men", true]);
assert.deepEqual([w.lastChecked, w.count, w.shown, w.fresh], [undefined, 0, undefined, undefined], "asked for, not searched yet: its finds are in no export");

// out and in again is the same
assert.deepEqual(readBackup(makeBackup(b)), b);
const mine = { closet: startingCloset(), photos: ["data:image/png;base64,AAAA"], day: { fahrenheit: false, looks: { "2026-11-24": { shoes: "shoe-loafer" } }, place: null } };
assert.deepEqual(readBackup(makeBackup(mine)), mine);

// adding keeps what is there
const m = mergeBackup(mine, b);
assert.equal(m.closet["tees-shirts"]!.length, mine.closet["tees-shirts"]!.length + 2);
assert.equal(m.closet["tees-shirts"]!.find((g) => g.id === "polo-forest")!.sideImage !== undefined, true);
assert.deepEqual(m.day.looks["2026-11-24"], { shoes: "shoe-loafer" });
assert.equal(m.day.place!.name, "Ahmedabad, Gujarat, India");
assert.equal(m.photos.length, 2);
assert.deepEqual(m.wants, b.wants, "the file's wants, to join those there are");

// a piece whose kind was changed since the export comes in once, and Undo keeps what was added after the import
{
  const g = (id: string, name = "") => ({ id, name, image: `${id}.webp` }), ids = (c: Record<string, { id: string }[]>) => ["tops", "shoes"].map((k) => (c[k] ?? []).map((x) => x.id));
  const before = { tops: [g("a")], shoes: [g("b")] }, theirs = { tops: [g("b"), g("c")] };
  const put = mergeBackup({ ...mine, closet: before }, { ...b, closet: theirs }).closet;
  assert.deepEqual(ids(put), [["a", "c"], ["b"]]);
  const back = undoImport({ ...put, tops: [g("new"), ...put.tops!], shoes: [g("b", "renamed")] }, before, put, false);
  assert.deepEqual(ids(back), [["new", "a"], ["b"]]);
  assert.equal(back.shoes![0]!.name, "renamed");
  assert.deepEqual(ids(undoImport({ tops: [g("new"), g("b"), g("c")], shoes: [] }, before, { ...theirs, shoes: [] }, true)), [["a", "new"], ["b"]]);
}

// what the review says, and the taste, go out and come back
const told = { ...mine, closet: { ...mine.closet, "tees-shirts": [{ id: "own-9", name: "Navy shirt", image: "data:image/png;base64,AAAA", type: "Shirt", colour: "Navy", pattern: "Solid", fit: "Fitted", tags: ["Office"], status: "washing", cutout: true, original: "data:image/png;base64,BBBB" }] }, taste: { who: "men" as const, wear: "both" as const, liked: ["minimal"], skipped: [], loved: ["own-9"] } };
assert.deepEqual(readBackup(makeBackup(told)), told);
assert.equal(readBackup(makeBackup({ ...told, closet: { socks: [{ id: "x", name: "X", image: "/art/socks-white-front.webp", cutout: true, status: "lost" }] } })).closet.socks![0]!.cutout, undefined, "only a photo can be a cut-out");

for (const bad of ["", "{", "[]", "null", '{"app":"other"}', '{"app":"closet","version":1}', '{"app":"closet","version":2,"closet":{}}', '{"app":"closet","version":1,"closet":3}']) assert.throws(() => readBackup(bad), Error, bad);
assert.deepEqual(readBackup('{"app":"closet","version":1,"closet":{"socks":[null,3,{}]},"day":{"looks":[1],"place":{"name":3}},"photos":7}').closet, { socks: [] });
console.log("Export and import agree with the shared file.");
