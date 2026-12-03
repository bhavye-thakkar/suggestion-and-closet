# Ambara's backend (Rust, axum)

Runs on your PC, at `http://127.0.0.1:8787`, for that PC only; or on Render, behind a key (below). Built 2 Dec 2026 for batch 4 of [PLAN.md](../PLAN.md). **The website's searches and its "Ask ChatGPT which one to buy" go through it since 3 Dec 2026** (NOTES.md, ADR-52, ADR-55 and ADR-59); the phone doesn't.

| Request | What it does | File |
|---|---|---|
| `POST /store` `{store, url, body?}` | Sends one store request (a search, a product's page, a Flipkart short link) and gives the answer back unread: `{outcome: "answered", status, body, location?}`, or `blocked`, `off`, `failed` | `src/store.rs` |
| `POST /picture` `{store, url}` | One product picture: 200 with the bytes and its `image/*` type, or 502 with `{outcome}` (`blocked`, `off`, `failed`) | `src/store.rs` |
| `POST /suggest/draft` (a brief) | The exact words ChatGPT would get, to read first: `{text}` | `src/suggest.rs` |
| `POST /suggest/ask` `{brief, text}` | Sends `text` only if it is still that draft. Gives `{picks: [{find, wear, why}], none, ignored}`, or `{error}` | `src/suggest.rs`, `src/chatgpt.rs` |
| `POST /chatgpt` `{do}` | The owner's ChatGPT sign-in: its status, start, stop, sign out. Never a token. Windows only | `src/chatgpt.rs` |
| `GET /categories`, `/items` | The old rail catalog, unused | `src/main.rs` |

A brief: `{want, maxPrice?, size?, day?, finds: [{name, brand?, store, price, colour?}], closet: [{id, slot, name, colour?, pattern?}]}`. At most 20 finds and 150 pieces. `find` in a pick is the place in `finds`, from 0; `wear` holds ids from `closet`.

## Run it

Build and test (PowerShell, works offline):

```powershell
Set-Location "E:\unispace\suggestion and closet\backend"; $env:CARGO_HOME='E:\cache\cargo'; cargo test --offline -j 2
```

Start it with the launch entry `closet-backend`, or run `target\debug\closet-backend.exe` after `cargo build --offline -j 2`.

ChatGPT needs no key: the owner signs in on the website (Settings, ChatGPT). The sign-in is kept in `data/chatgpt.bin`, sealed for his Windows user. `data/` is gitignored. `src/test-key.p8` is for the tests alone and opens nothing.
The free router is gone since 3 Dec 2026 (ADR-59): an old `router.key` is not read any more.

## On Render

Root directory `backend`, build `cargo build --release`, start `./target/release/closet-backend` (`cargo run --release` works too). Render sets `RENDER` and `PORT` itself; with `RENDER` there it listens on 0.0.0.0, which Render needs to find the port.

Set one environment variable there, `AMBARA_KEY`: 32 characters or more, made up and used nowhere else. Each request then needs `Authorization: Bearer <that key>`; `/health` answers without it. Not set or shorter: only `/health` answers, and the log says so. Never put the key in the website's browser code: only the site's own server may hold it.

With root directory `backend`, Render has no `../web/shop-stores.json` (files outside the root directory aren't there, render.com/docs/monorepo-support), so it reads `backend/shop-stores.json`, the same list; `cargo test` fails when the two differ. Live since 3 Dec 2026: `/health` answers, the rest 403 without the key.

Not there: the owner's ChatGPT sign-in (it comes back to 127.0.0.1 and is sealed for the PC's Windows user), and `data/` (gitignored; Render's disk is empty again after each deploy, so refusals are forgotten too).

### The website on Vercel uses it (ADR-64, ADR-65)

`web/app/api/hosted.ts`. Anyone may shop there. The owner types two settings in on Vercel (Project, Settings, Environment Variables, for Production) and deploys again:

| Setting | Value |
|---|---|
| `AMBARA_BACKEND` | `https://suggestion-and-closet.onrender.com` |
| `AMBARA_KEY` | exactly the one on Render, 32 characters or more |

One missing or too short, or Vercel's "Automatically expose System Environment Variables" switched off (it sets `VERCEL`): shopping stays closed there (the site's `/api/awake` then says `"ready":false` and `"problem":"settings"`; `"problem":"key"` means Render doesn't take this key; the results page says the same in words). To close it again: take out `AMBARA_KEY` there, and deploy. `AMBARA_PASSWORD` does nothing any more and can be taken out.

There: searches through Render; product pages and their pictures straight from Vercel, as on the PC they go from the site's own server. Not Zara (its category list is kept for a week, and nothing is kept there), not ChatGPT. A store that says no is left alone until midnight in India by the browser (a cookie each), because Vercel and a free Render forget. Render's free service sleeps after 15 minutes without a visit and took about 75 seconds to wake on 3 Dec 2026: the site wakes it when it opens, and a search waits up to 45 seconds more, so the first one after a quiet time can fail. Search again a minute later. (A longer wait could pass the time Vercel's free plan gives one request.) Not seen yet: whether the stores answer a data centre at all.

## Connecting it (next)

1. **Website searches: done, 3 Dec 2026 (ADR-52).** `web/app/api/stores.ts` posts each search to `/store`, and starts `target/debug/closet-backend.exe` itself when nothing answers on 8787 (with its own `PORT`: Next passes on the site's). The site's engine reads the answers as before. It keeps running, so before a rebuild: `taskkill /f /im closet-backend.exe`.
2. **Product links** (`link.ts`): **not through here for now.** On 3 Dec 2026 Rare Rabbit, Vahro and Nobero answered its first `/products/….js` with 429; Nobero had just answered the site's own sender with 200. Nothing is disguised to get past that. How it would work: The same `/store` takes a product's page, only for `PAGE_STORES` (`kPageStores` in `link.dart`); Uniqlo's stock (`l2s`) is a second request. A short link (`fktr.in`, `dl.flipkart.com`) is followed here between those two hosts only and comes back as its 3xx with `location`, the page it stopped at: give that to the engine's `follow` once, then ask for the product on its own. A redirect anywhere else is `failed`. Pictures come from `/picture`.
3. **ChatGPT on the website: done, 3 Dec 2026 (ADR-59).** "Ask ChatGPT which one to buy" → draft → the owner reads it → ask → cards from our own data. Put only pieces that pass `offered()` (which must also leave out `arriving`) and the weather rule in `closet`, and check each piece again when the answer comes.
4. **The phone.** On the USB cable, `adb reverse tcp:8787 tcp:8787` is enough and opens nothing to the network. Over Wi-Fi it needs the owner's yes and a shared secret: on a PC it listens on 127.0.0.1 only, with no setting to change that.

## Decision (NOTES.md, ADR-52)

**The backend sends; it doesn't read. The AI's message and its check live here, once.** 2 Dec 2026.

| Option | For | Against |
|---|---|---|
| **Rust sends, the site's TypeScript reads (chosen)** | No third copy of six store readers; allow-list and refusals pinned to `shop_cases.json`, `link_cases.json` and the store lists in `app/lib` | The site's own server gets a store's whole answer (up to 8 MB, on this PC only) |
| Rust reads the stores too | Small answers to the page | About 600 lines a third time, kept in step for ever |
| Stay in Next.js | Nothing to do | The owner asked for Rust |

The message and the answer's reader are in Dart (the phone) and here, pinned by `suggest_cases.json`; TypeScript has neither.

Two rules here are stricter than the app's, on purpose: `kept_out` is checked before every request, so a search whose address robots.txt forbids (Myntra's `/zara`) is `off`; and on a shop's own host a picture must be under `/cdn/`.

A new shop goes in `STORES` (and `PAGE_STORES`) in `src/store.rs`: a test fails until the lists are the app's, in the same order.

Guards: on the PC localhost only, hosted only with the key; this site's own pages only (also against a renamed host through the site); each store's exact hosts, paths and fields, checked before anything is sent; only the stores in `web/shop-stores.json` (hosted: its copy here); a refusal is saved before the answer goes back; the ChatGPT sign-in never leaves in an answer, an error or a log.

Gone with it: `/ai`, a plain "ask anything" endpoint. Any page that reached it could have spent the owner's free quota.

## Known limits, by (impact + risk) x (6 - effort)

| Item | Score | Fix |
|---|---|---|
| Not yet tried with the real OpenAI: the owner's sign-in | (3+2)x5 = 25 | He signs in and asks once; then the answers he gets go into the tests |
| Every product page, short link and picture not tried live through Rust (searches tried: Rare Rabbit, Vahro, Nobero, and Levi's and Nike at Myntra, 2 and 3 Dec) | (2+2)x5 = 20 | One of each, once product links go through here |
| A store that sends a compressed answer unasked reads as "didn't answer" | (2+1)x5 = 15 | reqwest's `gzip` feature (a download) |
| Midnight is India's, written in | (1+1)x5 = 10 | The `time` crate, if Ambara is used elsewhere |
| ChatGPT may keep and learn from what it is sent, unless the owner turns that off in its Data controls | (1+2)x1 = 3 | Can't be fixed here; the website says it before the sign-in |
