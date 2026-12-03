# Store answers for shop_test.dart and link_test.dart

Real answers recorded on 1 Dec 2026 during the shopping research (docs/shopping, Phase 0), with the honest
user agent, then trimmed by hand to a few products each so the tests stay small. Nothing personal is in them:
they are public search results. Pictures are only their https addresses; nothing was downloaded.

| File | What it is | Recorded as (research scratchpad, 1 Dec 2026) |
|---|---|---|
| `rarerabbit.json` | Shopify Storefront GraphQL `search` on thehouseofrare.com, "linen shirt", price up to 3000, no token | `stores/rr_gql.json` |
| `vahro.json`, `bearhouse.json`, `timex.json` | The same search at vahro.in, thebearhouse.com and shop.timexindia.com, recorded 2 Dec 2026, 3–4 of 20 products | `stores/got` |
| `rarerabbit_cart.json` | The search with everything read since 2 Dec 2026 (`publishedAt`, each variant's `id`), "linen shirt", ₹500–3,000, recorded that day: 3 products | `stores/got` |
| `shopify_none.json` | A Shopify search that found nothing (written by hand): what the other new shops answer in the tests | |
| `myntra.html` | Myntra's "linen shirt" search page; only the `window.__myx` script is kept, 8 of its 32 products | `shop/myntra_search.html` |
| `hm.json` | H&M's `api.hm.com` search result page 1, cheapest first | `hm_search3.json` |
| `uniqlo.json` | Uniqlo's commerce API v5 product search, sent with `x-fr-clientid: uq.in.web-spa` (it matches by meaning, hence the storage bag) | `uq_search3.json` |
| `zara_categories.json` | Zara India's category tree (`/in/en/categories?ajax=true`), cut to WOMAN > shirts and tees, MAN > jeans, tees and shirts | `zara_cats.json` |
| `zara_products.json` | One category's products, MAN > SHIRTS > LINEN (`/in/en/category/2431973/products?ajax=true`), 6 of 103 | `zara_prods.json` |
| `zara_refused.html` | Akamai's "Access Denied" page that Zara sent for its product-details path (unchanged, byte for byte) | `zara_det.json` |
| `flipkart.html` | Flipkart's `/q/linen-shirt` page; only the `window.__INITIAL_STATE__` script is kept, 6 products | `fkq.html` |
| `link_xyxx.json`, `link_levis.json` | The same of xyxxcrew.com and levi.in, recorded 2 Dec 2026, 3 pictures and at most 8 variants each | `stores/got` |
| `link_rarerabbit.json` | A product's own page: Shopify's `/products/{handle}.js`, its description cut short and its variants to the fields read | `resp/rr_js.json` |
| `link_myntra.html` | Product 32364224: only `pdpData` of `window.__myx`, the fields read | `resp/myntra_pdp.html` |
| `link_uniqlo.json`, `link_uniqlo_l2s.json` | E476857-000: its details, and its stock by colour and size (all sold out that day) | `resp/uq_det.json`, `resp/uq_l2s.json` |
| `link_flipkart.html` | A product page opened with its `pid=`: its JSON-LD, and an empty `window.__INITIAL_STATE__` in place of the real one | `resp/fk_pdp.html` |

The scratchpad was `C:\Users\bhavy\AppData\Local\Temp\claude\18d1e56478f19588\8d13b3ba-fd85-4b55-8f32-58fa51fd0b8b\scratchpad`
(subfolders `shop`, `stores`, `resp`, `fc`); it may be cleared, these copies are the ones that count.

When a store changes its answer: record one new answer the same way (one request, the Ambara user agent), trim it,
replace the file, run `UPDATE_CASES=1 flutter test test/shop_test.dart` (a product page: `test/link_test.dart`), and read the diff of
`shop_cases.json` (`link_cases.json`).
