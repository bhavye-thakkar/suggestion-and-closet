# Ambara's backend (Rust, axum)

Runs on your PC only, at `http://127.0.0.1:8787`. Built 2 Dec 2026 for batch 4 of [PLAN.md](../PLAN.md). **The website's searches and its "Ask AI to pick" go through it since 3 Dec 2026** (NOTES.md, ADR-52 and ADR-55); the phone doesn't.

| Request | What it does | File |
|---|---|---|
| `POST /store` `{store, url, body?}` | Sends one store request (a search, a product's page, a Flipkart short link) and gives the answer back unread: `{outcome: "answered", status, body, location?}`, or `blocked`, `off`, `failed` | `src/store.rs` |
| `POST /picture` `{store, url}` | One product picture: 200 with the bytes and its `image/*` type, or 502 with `{outcome}` (`blocked`, `off`, `failed`) | `src/store.rs` |
| `POST /suggest/draft` (a brief) | The exact words the AI would get, to read first: `{text}` | `src/suggest.rs` |
| `POST /suggest/ask` `{brief, text}` | Sends `text` only if it is still that draft. Gives `{picks: [{find, wear, why}], none, ignored, model}`, or `{error}` | `src/suggest.rs`, `src/ai.rs` |
| `GET /categories`, `/items` | The old rail catalog, unused | `src/main.rs` |

A brief: `{want, maxPrice?, size?, day?, finds: [{name, brand?, store, price, colour?}], closet: [{id, slot, name, colour?, pattern?}]}`. At most 20 finds and 150 pieces. `find` in a pick is the place in `finds`, from 0; `wear` holds ids from `closet`.

## Run it

Build and test (PowerShell, works offline):

```powershell
Set-Location "E:\unispace\suggestion and closet\backend"; $env:CARGO_HOME='E:\cache\cargo'; cargo test --offline -j 2
```

Start it with the launch entry `closet-backend`, or run `target\debug\closet-backend.exe` after `cargo build --offline -j 2`.

The AI needs the router's key once. Open this, paste the key from the router's Keys page (http://localhost:3001/keys, **Copy**, never **Regenerate**) and save:

```powershell
notepad "E:\unispace\suggestion and closet\backend\router.key"
```

`router.key` and `data/` are gitignored. No restart needed.

## Connecting it (next)

1. **Website searches: done, 3 Dec 2026 (ADR-52).** `web/app/api/stores.ts` posts each search to `/store`, and starts `target/debug/closet-backend.exe` itself when nothing answers on 8787 (with its own `PORT`: Next passes on the site's). The site's engine reads the answers as before. It keeps running, so before a rebuild: `taskkill /f /im closet-backend.exe`.
2. **Product links** (`link.ts`): **not through here for now.** On 3 Dec 2026 Rare Rabbit, Vahro and Nobero answered its first `/products/….js` with 429; Nobero had just answered the site's own sender with 200. Nothing is disguised to get past that. How it would work: The same `/store` takes a product's page, only for `PAGE_STORES` (`kPageStores` in `link.dart`); Uniqlo's stock (`l2s`) is a second request. A short link (`fktr.in`, `dl.flipkart.com`) is followed here between those two hosts only and comes back as its 3xx with `location`, the page it stopped at: give that to the engine's `follow` once, then ask for the product on its own. A redirect anywhere else is `failed`. Pictures come from `/picture`.
3. **AI on the website and the app.** "Ask AI to pick" → draft → the owner reads it → ask → cards from our own data. Put only pieces that pass `offered()` (which must also leave out `arriving`) and the weather rule in `closet`, and check each piece again when the answer comes.
4. **The phone.** On the USB cable, `adb reverse tcp:8787 tcp:8787` is enough and opens nothing to the network. Over Wi-Fi it needs the owner's yes and a shared secret: today it listens on 127.0.0.1 only, with no setting to change that.

## Decision (for NOTES.md as an ADR when connected)

**The backend sends; it doesn't read. The AI's message and its check live here, once.** Proposed 2 Dec 2026.

| Option | For | Against |
|---|---|---|
| **Rust sends, the site's TypeScript reads (chosen)** | No third copy of six store readers; allow-list and refusals pinned to `shop_cases.json`, `link_cases.json` and the store lists in `app/lib` | The page gets a store's whole answer (up to 8 MB, on this PC only) |
| Rust reads the stores too | Small answers to the page | About 600 lines a third time, kept in step for ever |
| Stay in Next.js | Nothing to do | The owner asked for Rust |

For the AI, Dart and TypeScript twins were left out: without the backend there is no key and so no AI, so one copy here costs nothing.

Two rules here are stricter than the app's, on purpose: `kept_out` is checked before every request, so a search whose address robots.txt forbids (Myntra's `/zara`) is `off`; and on a shop's own host a picture must be under `/cdn/`.

A new shop goes in `STORES` (and `PAGE_STORES`) in `src/store.rs`: a test fails until the lists are the app's, in the same order.

Guards: localhost only, this site's own pages only (also against a renamed host through the site); each store's exact hosts, paths and fields, checked before anything is sent; only the stores in `web/shop-stores.json`; a refusal is saved before the answer goes back; the key never leaves in an answer, an error or a log.

Gone with it: `/ai`, a plain "ask anything" endpoint. Any page that reached it could have spent the owner's free quota.

## Known limits, by (impact + risk) x (6 - effort)

| Item | Score | Fix |
|---|---|---|
| Not yet tried with the real router and key: the `auto:strong` chain's answers may need a looser reader | (3+2)x5 = 25 | Add the key, ask three times, add the answers to the tests |
| 22 of the 23 stores, every product page, short link and picture not tried live through Rust (Rare Rabbit's search was, 2 Dec: 20 products) | (2+2)x5 = 20 | One of each on the website once connected; not on 2 Dec, when seven shops answered 429 |
| A store that sends a compressed answer unasked reads as "didn't answer" | (2+1)x5 = 15 | reqwest's `gzip` feature (a download) |
| Midnight is India's, written in | (1+1)x5 = 10 | The `time` crate, if Ambara is used elsewhere |
| Free providers may keep what they are sent | (1+3)x1 = 4 | Can't be fixed here; the website's preview says it |
