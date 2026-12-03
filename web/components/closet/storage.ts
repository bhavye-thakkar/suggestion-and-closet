// A tiny key-value store in IndexedDB: room for photos, where localStorage stops at about 5 MB.

let db: Promise<IDBDatabase> | null = null;

function open(): Promise<IDBDatabase> {
  db ??= new Promise<IDBDatabase>((ok, no) => {
    const r = indexedDB.open("closet", 1);
    r.onupgradeneeded = () => r.result.createObjectStore("kv");
    r.onsuccess = () => ok(r.result);
    r.onerror = () => no(r.error ?? new Error("No storage"));
  }).catch((e) => {
    db = null; // try again next time
    throw e;
  });
  return db;
}

export async function readSaved<T>(key: string): Promise<T | undefined> {
  const d = await open();
  return new Promise((ok, no) => {
    const r = d.transaction("kv").objectStore("kv").get(key);
    r.onsuccess = () => ok(r.result as T | undefined);
    r.onerror = () => no(r.error);
  });
}

/** Resolves once it is really on disk. */
export async function writeSaved(key: string, value: unknown): Promise<void> {
  const d = await open();
  return new Promise((ok, no) => {
    const t = d.transaction("kv", "readwrite");
    t.objectStore("kv").put(value, key);
    t.oncomplete = () => ok();
    t.onerror = t.onabort = () => no(t.error ?? new Error("Not saved"));
  });
}

/** Changes what is saved at `key`, in one transaction: another tab, or this page reloading, can't write an older value
 *  over a newer one in between. Resolves once it is really on disk; when `edit` throws, nothing is written. */
export async function changeSaved(key: string, edit: (old: unknown) => unknown): Promise<void> {
  const d = await open();
  return new Promise((ok, no) => {
    const t = d.transaction("kv", "readwrite"), kv = t.objectStore("kv"), r = kv.get(key);
    let why: unknown;
    r.onsuccess = () => {
      try {
        kv.put(edit(r.result), key);
      } catch (e) {
        why = e;
        t.abort(); // nothing is written
      }
    };
    t.oncomplete = () => ok();
    t.onerror = t.onabort = () => no(why ?? t.error ?? new Error("Not saved"));
  });
}

/** Asks the browser not to throw the closet away when it runs short of space (it may say no). */
export function keepForGood() {
  navigator.storage?.persist?.().catch(() => {});
}
