//! POST /store {store, url, body?}: sends ONE store request for the website (a browser page can't: CORS) and hands
//! the answer back unread: a search, a product's own page, or a Flipkart short link. POST /picture {store, url}: one
//! product picture, as bytes. The site's own engine (web/components/closet/shop.ts, link.ts) builds the request and
//! reads the answer, so the store readers stay in two languages, not three.
//!
//! What this side owns, because a page can't be trusted with it:
//! - which stores: only those in web/shop-stores.json (on Render: backend/shop-stores.json, the same list), only the exact hosts and paths below (tier C has no rule, so
//!   it can't be asked), nothing robots.txt keeps bots from;
//! - which headers: Ambara's own name and what the store needs, never a browser's;
//! - refusals: written to data/blocks.json before the answer goes back, kept until midnight across restarts;
//! - one request at a time per store, so a no is seen before anything more is asked.
//!
//! The rules are pinned to the app's and the site's by app/test/shop_cases.json, app/test/link_cases.json and the
//! store lists in app/lib (tests below).

use std::{
    collections::BTreeMap,
    ops::RangeBounds,
    path::{Path, PathBuf},
    sync::{Arc, Mutex},
    time::{Duration, SystemTime, UNIX_EPOCH},
};

use axum::{
    Json,
    extract::State,
    http::{StatusCode, header},
    response::{IntoResponse, Response},
};
use reqwest::{Client, RequestBuilder, Url, redirect::Policy};
use serde::{Deserialize, Serialize};

pub const AGENT: &str = "Ambara/1.0 (personal wardrobe app)";
const MAX_BYTES: usize = 8 * 1024 * 1024;

/// Every store Ambara reads (kReadStores in shop.dart); each has its own turn, so it is asked one request at a time.
const STORES: [&str; 23] = [
    "shopify:thehouseofrare.com",
    "shopify:vahro.in",
    "shopify:www.bonkerscorner.com",
    "shopify:thebearhouse.com",
    "shopify:nobero.com",
    "shopify:www.powerlook.in",
    "shopify:levi.in",
    "shopify:spykar.com",
    "shopify:shop.timexindia.com",
    "shopify:www.gonoise.com",
    "shopify:heelium.in",
    "shopify:socksxpress.com",
    "shopify:www.mintandoak.in",
    "shopify:soxytoes.com",
    "shopify:www.jockey.in",
    "shopify:xyxxcrew.com",
    "shopify:bummer.in",
    "shopify:freecultr.com",
    "myntra",
    "hm",
    "uniqlo",
    "zara",
    "flipkart",
];

/// The stores whose product pages are read (kPageStores in link.dart). The other Shopify shops are searched only: they
/// answered a product's page with 429.
const PAGE_STORES: [&str; 14] = [
    "shopify:thehouseofrare.com",
    "shopify:vahro.in",
    "shopify:nobero.com",
    "shopify:levi.in",
    "shopify:spykar.com",
    "shopify:heelium.in",
    "shopify:socksxpress.com",
    "shopify:soxytoes.com",
    "shopify:xyxxcrew.com",
    "shopify:bummer.in",
    "shopify:freecultr.com",
    "myntra",
    "uniqlo",
    "flipkart",
];

/// Flipkart's own short links: fktr.in → dl.flipkart.com → its product page.
const SHORT: [&str; 2] = ["fktr.in", "dl.flipkart.com"];

#[derive(Deserialize)]
pub struct Ask {
    store: String,
    url: String,
    body: Option<String>,
}

/// What a store said.
#[derive(Serialize, Debug, PartialEq)]
pub struct Answer {
    status: u16,
    body: String,
    /// Where a moved page went when it wasn't followed: for a short link, the product's page (asked for on its own).
    #[serde(skip_serializing_if = "Option::is_none")]
    location: Option<String>,
}

/// answered: what the store said, refusals included (the site's engine reads them by the same rule); blocked: it said
/// no earlier today and was not asked; off: not a store or a request this PC allows; failed: no answer.
#[derive(Serialize, Debug, PartialEq)]
#[serde(tag = "outcome", rename_all = "lowercase")]
pub enum Reply {
    Answered(Answer),
    Blocked,
    Off,
    Failed,
}

/// What a request is for, which decides what counts as a no.
#[derive(Clone, Copy, Debug, PartialEq)]
enum Kind {
    Search,
    /// A product's own page: 404 and 410 say it is gone, whatever words are on that page.
    Page,
    /// A short link: only its status is read.
    Short,
}

pub struct Stores {
    get: Client,
    post: Client,
    /// blocks.json: {store: seconds since 1970 until which it is left alone}
    blocks: PathBuf,
    /// web/shop-stores.json, read at every request so an edit counts at once
    switches: PathBuf,
    until: Mutex<BTreeMap<String, u64>>,
    turns: [tokio::sync::Mutex<()>; STORES.len()],
    now: fn() -> u64,
}

pub fn now() -> u64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs())
}

impl Stores {
    pub fn new(blocks: PathBuf, switches: PathBuf, now: fn() -> u64) -> Self {
        let client = |p: Policy| {
            // no Referer: a store isn't told where the request came from
            Client::builder().user_agent(AGENT).referer(false).redirect(p).timeout(Duration::from_secs(12)).build().expect("the TLS provider is installed")
        };
        // no file: nobody said no. One that can't be read: anyone may have, so none is asked today
        let until = match std::fs::read(&blocks) {
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => BTreeMap::new(),
            b => b.ok().and_then(|b| serde_json::from_slice(&b).ok()).unwrap_or_else(|| STORES.iter().map(|s| (s.to_string(), next_midnight(now()))).collect()),
        };
        let follow = Policy::custom(|a| match a.previous().last().filter(|_| a.previous().len() <= 5).map(|from| moved(from, a.url())) {
            Some(Next::Follow) => a.follow(),
            Some(Next::Enough) => a.stop(), // the 3xx itself is the answer
            _ => a.error("sent elsewhere"),
        });
        Self { get: client(follow), post: client(Policy::none()), blocks, switches, until: Mutex::new(until), turns: Default::default(), now }
    }

    /// The stores the owner allows on this PC (unreadable: none).
    fn on(&self, store: &str) -> bool {
        #[derive(Deserialize)]
        struct File {
            on: Vec<String>,
        }
        std::fs::read(&self.switches).ok().and_then(|b| serde_json::from_slice::<File>(&b).ok()).is_some_and(|f| f.on.iter().any(|s| s == store))
    }

    fn blocked(&self, store: &str) -> bool {
        self.until.lock().unwrap().get(store).is_some_and(|t| *t > (self.now)())
    }

    /// On disk before the answer goes back, so a restart keeps away too. Written whole, then put in place.
    fn refuse(&self, store: &str) {
        let mut until = self.until.lock().unwrap();
        until.insert(store.into(), next_midnight((self.now)()));
        let text = serde_json::to_vec(&*until).expect("a map of numbers");
        let tmp = self.blocks.with_extension("tmp");
        let saved = self.blocks.parent().map_or(Ok(()), std::fs::create_dir_all).and_then(|()| std::fs::write(&tmp, &text)).and_then(|()| std::fs::rename(&tmp, &self.blocks));
        // a virus scan can hold the file on Windows: write it directly instead
        if let Err(e) = saved.or_else(|_| std::fs::write(&self.blocks, &text)) {
            eprintln!("could not save that {store} said no: {e}");
        }
    }

    /// One request to `store`, after any still under way there, and none if it said no today. `no`: whether what came
    /// back is one; it is kept before anything else happens.
    async fn turn<T, F: Future<Output = Option<T>>>(&self, store: &str, no: impl FnOnce(&T) -> bool, send: impl FnOnce() -> F) -> Result<T, Reply> {
        let at = STORES.iter().position(|s| *s == store).filter(|_| self.on(store)).ok_or(Reply::Off)?;
        let _turn = self.turns[at].lock().await;
        if self.blocked(store) {
            return Err(Reply::Blocked);
        }
        let got = send().await.ok_or(Reply::Failed)?;
        if no(&got) {
            self.refuse(store);
        }
        Ok(got)
    }

    /// `send` is the network in the app and a recording in the tests.
    async fn ask<F: Future<Output = Option<Answer>>>(&self, ask: Ask, send: impl FnOnce(Url, Option<String>) -> F) -> Reply {
        let Ok(url) = Url::parse(&ask.url) else { return Reply::Off };
        let Some(kind) = allowed(&ask.store, &url, ask.body.as_deref()) else { return Reply::Off };
        self.turn(&ask.store, |a| says_no(&ask.store, kind, a), || send(url, ask.body)).await.map_or_else(|why| why, Reply::Answered)
    }

    async fn send(&self, store: &str, url: Url, body: Option<String>) -> Option<Answer> {
        let mut req = match body {
            Some(b) => self.post.post(url).header("Content-Type", "application/json").body(b),
            None => self.get.get(url),
        };
        req = req.header("Accept", if page(store).is_some() { "text/html" } else { "application/json" });
        if store == "uniqlo" {
            req = req.header("x-fr-clientid", "uq.in.web-spa"); // the web app's own public client id
        }
        let got = fetch(req).await?;
        Some(Answer { status: got.status, body: String::from_utf8_lossy(&got.bytes).into_owned(), location: got.location })
    }

    /// The picture itself (200, image/*), or 502 with {outcome}: blocked, off or failed. A no from the store's picture
    /// host is the store's no.
    async fn picture<F: Future<Output = Option<Got>>>(&self, ask: Ask, send: impl FnOnce(Url) -> F) -> Response {
        let why = match Url::parse(&ask.url) {
            Ok(url) if ask.body.is_none() && is_picture(&ask.store, &url) => match self.turn(&ask.store, |g: &Got| refusing(g.status), || send(url)).await {
                // never SVG: it can carry a script
                Ok(g) if g.status == 200 && g.kind.starts_with("image/") && !g.kind.contains("svg") => {
                    return ([(header::CONTENT_TYPE, g.kind.as_str()), (header::X_CONTENT_TYPE_OPTIONS, "nosniff")], g.bytes).into_response();
                }
                Ok(_) => Reply::Failed,
                Err(why) => why,
            },
            _ => Reply::Off,
        };
        (StatusCode::BAD_GATEWAY, Json(why)).into_response()
    }
}

/// An answer as it came.
struct Got {
    status: u16,
    location: Option<String>,
    /// its Content-Type
    kind: String,
    bytes: Vec<u8>,
}

/// Sends `req` and reads the answer, 8 MB at most.
async fn fetch(req: RequestBuilder) -> Option<Got> {
    let mut res = req.send().await.ok()?;
    let head = |name| res.headers().get(name).and_then(|v| v.to_str().ok()).unwrap_or("");
    // ponytail: nothing asks for compression, and no decompressor is linked; a store that sends it anyway reads as
    // "didn't answer". Add reqwest's gzip feature (it also asks for gzip) if one ever does.
    if !["", "identity"].contains(&head(header::CONTENT_ENCODING)) {
        eprintln!("{} answered compressed, which nobody asked for", res.url().host_str().unwrap_or("a store"));
        return None;
    }
    let location = match head(header::LOCATION) {
        to if !to.is_empty() && res.status().is_redirection() => res.url().join(to).ok().map(String::from),
        _ => None,
    };
    let mut got = Got { status: res.status().as_u16(), location, kind: head(header::CONTENT_TYPE).into(), bytes: vec![] };
    while let Some(chunk) = res.chunk().await.ok()? {
        got.bytes.extend_from_slice(&chunk);
        if got.bytes.len() > MAX_BYTES {
            return None;
        }
    }
    Some(got)
}

pub async fn route(State(s): State<Arc<Stores>>, Json(ask): Json<Ask>) -> Json<Reply> {
    let store = ask.store.clone();
    Json(s.ask(ask, |url, body| s.send(&store, url, body)).await)
}

pub async fn picture_route(State(s): State<Arc<Stores>>, Json(ask): Json<Ask>) -> Response {
    s.picture(ask, |url| fetch(s.get.get(url).header("Accept", "image/*"))).await
}

/// The exact requests Ambara makes. Everything else is off, whoever asks.
fn allowed(store: &str, url: &Url, body: Option<&str>) -> Option<Kind> {
    if !STORES.contains(&store) || !plain(url) {
        return None;
    }
    let (host, path) = (url.host_str()?, url.path());
    if store == "flipkart" && SHORT.contains(&host) {
        return (body.is_none() && url.query().is_none() && path != "/" && !flipkart_page(path)).then_some(Kind::Short);
    }
    let shop = store.strip_prefix("shopify:");
    let home = match store {
        "myntra" => "www.myntra.com",
        "hm" => "api.hm.com",
        "uniqlo" => "www.uniqlo.com",
        "zara" => "www.zara.com",
        "flipkart" => "www.flipkart.com",
        _ => shop?,
    };
    if host != home {
        return None;
    }
    if body.is_none() && PAGE_STORES.contains(&store) && is_page(store, url) {
        return Some(Kind::Page);
    }
    let only = |keys: &[&str]| url.query_pairs().all(|(k, _)| keys.contains(&k.as_ref()));
    let search = match store {
        _ if shop.is_some() => path == "/api/2026-10/graphql.json" && url.query().is_none() && body.is_some_and(is_search),
        _ if body.is_some() => false,
        // f: the brands asked for there (ADR-50: Nike and others), and no other filter
        "myntra" => {
            let brands = url.query_pairs().all(|(k, v)| k != "f" || v.starts_with("Brand:"));
            path.strip_prefix('/').is_some_and(slug) && path != "/gateway" && only(&["rawQuery", "f", "rf"]) && brands
        }
        "hm" => path == "/search-services/v1/en_in/search/resultpage" && only(&["touchPoint", "query", "page", "sort", "pageId", "page-size"]),
        // never priceRanges (robots.txt)
        "uniqlo" => path == "/in/api/commerce/v5/en/products" && only(&["q", "offset", "limit", "sort"]),
        // never the search API: a category's list, or the list of categories
        "zara" => {
            let category = path.strip_prefix("/in/en/category/").and_then(|p| p.strip_suffix("/products"));
            (path == "/in/en/categories" || category.is_some_and(|id| digits(id, 1..))) && url.query() == Some("ajax=true")
        }
        // never /search, paging, sorting or price facets
        "flipkart" => path.strip_prefix("/q/").is_some_and(slug) && url.query().is_none(),
        _ => false,
    };
    search.then_some(Kind::Search)
}

/// An https address with no port, name or password in it, and nothing robots.txt keeps bots from.
fn plain(url: &Url) -> bool {
    url.scheme() == "https" && url.port().is_none() && url.username().is_empty() && url.password().is_none() && url.as_str().len() <= 2000 && !kept_out(url)
}

/// One product's own page or its JSON, as linkTo in link.dart asks for it. The host is the store's already.
fn is_page(store: &str, url: &Url) -> bool {
    let (path, query) = (url.path(), url.query());
    match store {
        // …/{id}/buy, or just /{id}
        "myntra" => query.is_none() && path.strip_suffix("/buy").unwrap_or(path).rsplit('/').next().is_some_and(|id| digits(id, 5..)),
        // {E476857-000}/price-groups/{00}/details, and its stock
        "uniqlo" => {
            let id = |s: &str| s.strip_prefix('E').and_then(|s| s.split_once('-')).is_some_and(|(a, b)| digits(a, 6..=6) && digits(b, 3..=3));
            let parts: Vec<_> = path.strip_prefix("/in/api/commerce/v5/en/products/").unwrap_or("").split('/').collect();
            match parts[..] {
                [product, "price-groups", group, what] if id(product) && digits(group, 2..=2) => match what {
                    "details" => query == Some("includeModelSize=false&httpFailure=true"),
                    "l2s" => query == Some("withPrices=true&withStocks=true&httpFailure=true"),
                    _ => false,
                },
                _ => false,
            }
        }
        // only with its pid: without it Flipkart shows another seller's product
        "flipkart" => {
            let pid = query.and_then(|q| q.strip_prefix("pid=")).unwrap_or("");
            flipkart_page(path) && !path.starts_with("/dl/") && (8..=24).contains(&pid.len()) && pid.bytes().all(|b| b.is_ascii_uppercase() || b.is_ascii_digit())
        }
        // a Shopify shop
        _ => {
            let handle = path.strip_prefix("/products/").and_then(|p| p.strip_suffix(".js")).unwrap_or("");
            query.is_none() && handle.starts_with(|c: char| c.is_ascii_alphanumeric()) && handle.split('_').all(|p| p.is_empty() || slug(p))
        }
    }
}

/// /{name}/p/itm…, which dl.flipkart.com has behind /dl.
fn flipkart_page(path: &str) -> bool {
    let parts: Vec<_> = path.strip_prefix("/dl/").or(path.strip_prefix('/')).unwrap_or("").split('/').collect();
    matches!(parts[..], [name, "p", itm] if !name.is_empty() && itm.strip_prefix("itm").is_some_and(|i| !i.is_empty() && i.bytes().all(|b| b.is_ascii_alphanumeric())))
}

/// Where each store keeps its pictures (_pictureHosts in link.dart). On a shop's own host only under /cdn/, where
/// Shopify puts them: nothing else there is a picture.
fn is_picture(store: &str, url: &Url) -> bool {
    let host = url.host_str().unwrap_or("");
    let at = |home: &str| host.strip_suffix(home).is_some_and(|sub| sub.is_empty() || sub.ends_with('.'));
    let theirs = match store {
        "myntra" => at("myntassets.com"),
        "uniqlo" => at("image.uniqlo.com"),
        "flipkart" => at("flixcart.com"),
        _ => store.strip_prefix("shopify:").is_some_and(|shop| at("cdn.shopify.com") || (at(shop) && url.path().starts_with("/cdn/"))),
    };
    theirs && plain(url)
}

fn digits(s: &str, long: impl RangeBounds<usize>) -> bool {
    long.contains(&s.len()) && s.bytes().all(|b| b.is_ascii_digit())
}

fn slug(s: &str) -> bool {
    !s.is_empty() && s.bytes().all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-')
}

/// A Shopify product search and nothing that could change anything (a cart, a customer).
fn is_search(body: &str) -> bool {
    let Ok(j) = serde_json::from_str::<serde_json::Value>(body) else { return false };
    let query = j["query"].as_str().unwrap_or("");
    body.len() <= 4000 && j.as_object().is_some_and(|o| o.keys().all(|k| k == "query" || k == "variables")) && query.starts_with("query S($q: String!) @inContext(country: IN) { search(") && !query.contains("mutation")
}

#[derive(Debug, PartialEq)]
enum Next {
    Follow,
    /// Not asked for: its address is the answer.
    Enough,
    No,
}

/// A page that moved is followed on the same host only, by https, and never where robots.txt keeps bots from. A short
/// link is followed between Flipkart's own short hosts, until it names a page of the store itself.
fn moved(from: &Url, to: &Url) -> Next {
    let (was, host) = (from.host_str().unwrap_or(""), to.host_str().unwrap_or(""));
    let short = SHORT.contains(&was);
    if short && (host == "flipkart.com" || host.ends_with(".flipkart.com")) && (!SHORT.contains(&host) || flipkart_page(to.path())) {
        return Next::Enough;
    }
    if plain(to) && (host == was || short && SHORT.contains(&host)) { Next::Follow } else { Next::No }
}

/// Whether robots.txt keeps bots from `u`: keptOut in link.dart, without its regular expressions (read 1 Dec 2026).
fn kept_out(u: &Url) -> bool {
    let (host, path) = (u.host_str().unwrap_or(""), u.path().to_lowercase());
    let parts: Vec<_> = path.split('/').filter(|p| !p.is_empty()).collect();
    if parts.last() == Some(&"search") {
        return true;
    }
    let under = |firsts: &[&str]| firsts.iter().any(|f| path.strip_prefix('/').and_then(|p| p.strip_prefix(f)).is_some_and(|rest| rest.starts_with('/')));
    if host.ends_with("myntra.com") {
        return under(&["user", "shop", "proxy", "gateway"])
            || parts.iter().any(|p| MYNTRA_OUT.contains(p) || p.starts_with("filters") || p.ends_with(".com") || p.ends_with(".in"))
            || ["duplicat", "counterfeit", "counter-feit", "firstcry", "first-cry", "ssss", "bagsss", "captcha"].iter().any(|w| path.contains(w));
    }
    host.ends_with("flipkart.com")
        && (under(&["dynamic", "reviews", "sc", "ps", "amp", "alliances"])
            || parts.iter().any(|p| ["all", "pp", "product-reviews", "search", "filters"].contains(p))
            || u.query_pairs().any(|(k, _)| ["colorSelected", "sizeSelected", "layout", "primarySection", "sort", "page"].contains(&k.as_ref())))
}

/// The parts of a Myntra address that robots.txt forbids, as whole parts.
const MYNTRA_OUT: &[&str] = &[
    "name", "brand", "premium", "designer", "stylist", "mystylist", "redirect", "mailers", "size-chart", "public", "dist", "html", "cheap", "worst", "special-", "selected-", "zara", "ajio",
    "amazon", "meesho", "decathlon", "dunhill", "erke", "exclusivelane", "facit", "fnf", "footfun", "g-divas", "genesis", "gliders", "hidekraft", "homme", "inaya", "ipanema", "nalli", "nallis",
    "pernia", "pernia's", "pernia%27", "pernia%27s", "rmkv", "ufo", "ufo-clothing", "ufym", "vacation-shop", "virat-kohli", "anushka-sharma", "bobby-brown", "cobblerz", "dhwani",
    "dorall-collection",
];

/// The stores whose search is a web page carrying its results as JSON in a script.
fn page(store: &str) -> Option<&'static str> {
    match store {
        "myntra" => Some("window.__myx"),
        "flipkart" => Some("window.__INITIAL_STATE__"),
        _ => None,
    }
}

fn refusing(status: u16) -> bool {
    matches!(status, 403 | 429 | 430)
}

/// Whether the answer to a request of this kind is the store's no (_fetch and _readLink in the app).
fn says_no(store: &str, kind: Kind, a: &Answer) -> bool {
    match kind {
        Kind::Short => refusing(a.status),
        Kind::Page if matches!(a.status, 404 | 410) => false,
        _ => is_refusal(store, a.status, &a.body),
    }
}

/// A store that said no: the same rule as isRefusal in shop.ts and shop.dart.
fn is_refusal(store: &str, status: u16, body: &str) -> bool {
    if refusing(status) {
        return true;
    }
    let wrong = match page(store) {
        None => body.trim_start_matches(|c: char| c.is_whitespace() || c == '\u{feff}').starts_with('<'),
        Some(name) => !body.match_indices(name).any(|(i, _)| body[i + name.len()..].trim_start().starts_with('=')),
    };
    let challenge = || {
        let b = body.to_lowercase();
        ["just a moment", "captcha", "are you a human", "access denied", "verify you are human", "unusual traffic"].iter().any(|c| b.contains(c))
    };
    wrong && ((200..300).contains(&status) || challenge())
}

/// The next midnight in India, in seconds since 1970.
// ponytail: India's clock is written in (UTC+5:30, no summer time): the stores and the owner are there, and std has
// no time zones. Use the `time` crate's local offset if Ambara is ever used elsewhere.
fn next_midnight(t: u64) -> u64 {
    const IST: u64 = 5 * 3600 + 30 * 60;
    ((t + IST) / 86_400 + 1) * 86_400 - IST
}

/// Where the project's own files are, from where this crate was built.
pub fn project(path: &str) -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("..").join(path)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::Value;
    use std::sync::atomic::{AtomicU64, AtomicUsize, Ordering};

    const RARE_RABBIT: &str = "shopify:thehouseofrare.com";

    fn text(path: &str) -> String {
        std::fs::read_to_string(project(path)).unwrap_or_else(|e| panic!("{path}: {e}"))
    }

    fn cases(file: &str) -> Value {
        serde_json::from_str(&text(&format!("app/test/{file}.json"))).unwrap()
    }

    fn at(url: &str) -> Url {
        Url::parse(url).unwrap()
    }

    /// Its own folder, with the stores `on`.
    fn place(name: &str, on: &str) -> (PathBuf, PathBuf) {
        let dir = std::env::temp_dir().join(format!("ambara-{}-{name}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        std::fs::write(dir.join("stores.json"), format!(r#"{{"on": {on}}}"#)).unwrap();
        (dir.join("data/blocks.json"), dir.join("stores.json"))
    }

    fn stores(p: &(PathBuf, PathBuf), now: fn() -> u64) -> Stores {
        let _ = rustls::crypto::ring::default_provider().install_default();
        Stores::new(p.0.clone(), p.1.clone(), now)
    }

    fn ask(store: &str, url: &str, body: Option<&str>) -> Ask {
        Ask { store: store.into(), url: url.into(), body: body.map(Into::into) }
    }

    fn said(status: u16, body: &str) -> Answer {
        Answer { status, body: body.into(), location: None }
    }

    const HM: &str = "https://api.hm.com/search-services/v1/en_in/search/resultpage?query=shirt";

    /// The headers sent here are the recorded ones.
    fn same_headers(store: &str, a: &Value) {
        assert_eq!(a["headers"]["User-Agent"], AGENT);
        assert_eq!(a["headers"]["Accept"], if page(store).is_some() { "text/html" } else { "application/json" });
        assert_eq!(a["headers"].get("x-fr-clientid").is_some(), store == "uniqlo");
    }

    /// The stores are the app's, and the PC's list names no other.
    #[test]
    fn the_stores_are_the_apps() {
        let list = |file: &str, name: &str| {
            let t = text(file).replace("kRareRabbit,", "'shopify:thehouseofrare.com',");
            let (_, rest) = t.split_once(&format!("const {name} = ")).unwrap();
            rest.split_once(';').unwrap().0.split('\'').skip(1).step_by(2).map(String::from).collect::<Vec<_>>()
        };
        // a brand asked for at Myntra (ADR-50) is no store here: the site asks for Myntra
        let shop = text("app/lib/shop.dart");
        let brands = shop.split_once("const kAtMyntra = {").unwrap().1.split_once("};").unwrap().0;
        let app = list("app/lib/shop.dart", "kReadStores");
        assert!(app.len() > STORES.len() && app.starts_with(&STORES.map(String::from)));
        assert!(app[STORES.len()..].iter().all(|s| brands.contains(&format!("'{s}': ["))));
        assert_eq!(list("app/lib/link.dart", "kPageStores"), PAGE_STORES);
        let on: Value = serde_json::from_str(&text("web/shop-stores.json")).unwrap();
        assert!(on["on"].as_array().unwrap().iter().all(|s| STORES.contains(&s.as_str().unwrap())));
        let render: Value = serde_json::from_str(&text("backend/shop-stores.json")).unwrap();
        assert_eq!(render["on"], on["on"], "the copy for Render");
    }

    /// Every search the app and the site make passes, as recorded.
    #[test]
    fn allows_what_the_engines_ask() {
        let c = cases("shop_cases");
        let (mut n, mut shopify) = (0, String::new());
        for s in c["stores"].as_array().unwrap().iter().filter(|s| !s["ask"].is_null()) {
            let (store, a) = (s["store"].as_str().unwrap(), &s["ask"]);
            let body = a.get("body").map(|b| b.to_string());
            assert_eq!(allowed(store, &at(a["url"].as_str().unwrap()), body.as_deref()), Some(Kind::Search), "{a}");
            same_headers(store, a);
            shopify = body.unwrap_or(shopify);
            n += 1;
        }
        assert!(n >= 6, "the cases still hold the requests");
        // the brands asked for at Myntra (ADR-50), and no other filter
        let runs = c["runs"].as_array().unwrap().iter().flat_map(|r| r["expect"]["asked"].as_array().into_iter().flatten());
        let brands: Vec<_> = runs.filter_map(|a| a.as_str()?.strip_prefix("GET ").filter(|u| u.contains("&f=Brand%3A"))).collect();
        assert!(brands.len() >= 9, "the cases still hold the brands");
        for u in brands {
            assert_eq!(allowed("myntra", &at(u), None), Some(Kind::Search), "{u}");
        }
        assert_eq!(allowed("myntra", &at("https://www.myntra.com/shirt?rawQuery=shirt&f=Color%3ABlue"), None), None);
        assert_eq!(allowed("zara", &at("https://www.zara.com/in/en/categories?ajax=true"), None), Some(Kind::Search));
        // every shop by its own domain, and by no other shop's
        for store in STORES.iter().filter(|s| s.starts_with("shopify:")) {
            let url = at(&format!("https://{}/api/2026-10/graphql.json", &store[8..]));
            assert_eq!(allowed(store, &url, Some(&shopify)), Some(Kind::Search), "{store}");
            assert_eq!(STORES.iter().filter(|s| allowed(s, &url, Some(&shopify)).is_some()).count(), 1, "{store}");
        }
    }

    /// Every product page, short link and picture the app asks for passes, as recorded; the pages read as no refusal.
    #[test]
    fn allows_what_a_product_link_asks() {
        let c = cases("link_cases");
        let (mut pages, mut shorts) = (0, 0);
        for l in c["links"].as_array().unwrap().iter().filter(|l| !l["to"]["ask"].is_null()) {
            let (store, a) = (l["to"]["store"].as_str().unwrap(), &l["to"]["ask"]);
            let short = l["to"]["short"] == true;
            assert_eq!(allowed(store, &at(a["url"].as_str().unwrap()), None), Some(if short { Kind::Short } else { Kind::Page }), "{a}");
            same_headers(store, a);
            if short { shorts += 1 } else { pages += 1 }
        }
        assert!(pages >= 8 && shorts >= 2, "the cases still hold the requests: {pages}, {shorts}");
        assert_eq!(allowed("uniqlo", &at("https://www.uniqlo.com/in/api/commerce/v5/en/products/E476857-000/price-groups/00/l2s?withPrices=true&withStocks=true&httpFailure=true"), None), Some(Kind::Page));

        let mut pictures = 0;
        for p in ["pages", "bought"].iter().flat_map(|k| c[*k].as_array().unwrap()).filter(|p| !p["got"].is_null()) {
            for i in p["got"]["images"].as_array().unwrap() {
                assert!(is_picture(p["got"]["store"].as_str().unwrap(), &at(i.as_str().unwrap())), "{i}");
                pictures += 1;
            }
        }
        assert!(pictures >= 10, "the cases still hold the pictures");
        for p in c["pages"].as_array().unwrap().iter().filter(|p| !p["got"].is_null()) {
            let store = p["got"]["store"].as_str().unwrap();
            assert!(!says_no(store, Kind::Page, &said(200, &text(&format!("app/{}", p["page"].as_str().unwrap())))), "{store}");
        }
    }

    #[test]
    fn allows_nothing_else() {
        let q = r#"{"query": "query S($q: String!) @inContext(country: IN) { search(query: $q) { x } } mutation M { cartCreate { cart { id } } }"}"#;
        for (store, url, body) in [
            ("amazon", "https://www.amazon.in/s?k=shirt", None),
            ("myntra", "https://www.amazon.in/shirt", None),
            ("myntra", "http://www.myntra.com/shirt", None),
            ("myntra", "https://www.myntra.com:8443/shirt", None),
            ("myntra", "https://me@www.myntra.com/shirt", None),
            ("myntra", "https://www.myntra.com.evil.example/shirt", None),
            ("myntra", "https://www.myntra.com/gateway/v2/search", None),
            ("myntra", "https://www.myntra.com/gateway", None),
            ("myntra", "https://www.myntra.com/my/orders", None),
            ("myntra", "https://www.myntra.com/shirt", Some("{}")),
            ("flipkart", "https://www.flipkart.com/search?q=shirt", None),
            ("flipkart", "https://www.flipkart.com/q/shirt?page=2", None),
            ("uniqlo", "https://www.uniqlo.com/in/api/commerce/v5/en/products?q=x&priceRanges=1", None),
            ("zara", "https://www.zara.com/in/en/search?searchTerm=shirt", None),
            ("zara", "https://www.zara.com/in/en/category/1/../products?ajax=true", None),
            ("hm", "https://api.hm.com/search-services/v1/en_in/search/resultpage/../../x", None),
            (RARE_RABBIT, "https://thehouseofrare.com/api/2026-10/graphql.json", None),
            (RARE_RABBIT, "https://thehouseofrare.com/api/2026-10/graphql.json", Some(q)),
            (RARE_RABBIT, "https://thehouseofrare.com/cart/add.js", Some("{}")),
            // a shop that isn't one of them
            ("shopify:evil.example", "https://evil.example/api/2026-10/graphql.json", Some(r#"{"query": "query S($q: String!) @inContext(country: IN) { search("}"#)),
            // product pages: only the stores that are read, only a product
            ("shopify:www.bonkerscorner.com", "https://www.bonkerscorner.com/products/a-shirt.js", None),
            (RARE_RABBIT, "https://thehouseofrare.com/products/a-shirt", None),
            (RARE_RABBIT, "https://thehouseofrare.com/products/a-shirt.js?variant=1", None),
            (RARE_RABBIT, "https://thehouseofrare.com/products/a/b.js", None),
            (RARE_RABBIT, "https://thehouseofrare.com/products/.js", None),
            (RARE_RABBIT, "https://thehouseofrare.com/cart/change.js", None),
            (RARE_RABBIT, "https://thehouseofrare.com/products/a-shirt.js", Some("{}")),
            ("hm", "https://www2.hm.com/en_in/productpage.1234567001.html", None),
            ("zara", "https://www.zara.com/in/en/linen-shirt-p07545443.html", None),
            ("myntra", "https://www.myntra.com/shirts/zara/zara-men-shirt/32364224/buy", None),
            ("myntra", "https://www.myntra.com/gateway/v2/product/32364224", None),
            ("myntra", "https://www.myntra.com/shirts/a/b/32364224/buy?x=1", None),
            ("uniqlo", "https://www.uniqlo.com/in/api/commerce/v5/en/products/E476857-000/price-groups/00/reviews?httpFailure=true", None),
            ("uniqlo", "https://www.uniqlo.com/in/api/commerce/v5/en/products/E476857-000/price-groups/00/details", None),
            ("flipkart", "https://www.flipkart.com/a-shirt/p/itm6bdefb3e91ec8", None),
            ("flipkart", "https://www.flipkart.com/a-shirt/p/itm6bdefb3e91ec8?pid=SHTHRJQH4CFYEAJX&sort=x", None),
            ("flipkart", "https://www.flipkart.com/a-shirt/product-reviews/itm6bdefb3e91ec8?pid=SHTHRJQH4CFYEAJX", None),
            ("flipkart", "https://fktr.in/ab12CD?next=x", None),
            ("flipkart", "https://fktr.in/", None),
            ("flipkart", "https://dl.flipkart.com/dl/a-shirt/p/itm6bdefb3e91ec8", None),
            ("myntra", "https://fktr.in/ab12CD", None),
        ] {
            assert_eq!(allowed(store, &at(url), body), None, "{store} {url}");
        }
        for (store, url) in [
            ("myntra", "https://evilmyntassets.com/a.jpg"),
            ("myntra", "http://assets.myntassets.com/a.jpg"),
            ("myntra", "https://cdn.shopify.com/a.jpg"),
            ("uniqlo", "https://www.uniqlo.com/a.jpg"),
            ("hm", "https://image.hm.com/a.jpg"),
            (RARE_RABBIT, "https://thehouseofrare.com/cart/clear"),
            (RARE_RABBIT, "https://vahro.in/cdn/shop/a.jpg"),
            ("amazon", "https://m.media-amazon.com/a.jpg"),
        ] {
            assert!(!is_picture(store, &at(url)), "{store} {url}");
        }
        assert!(is_picture(RARE_RABBIT, &at("https://thehouseofrare.com/cdn/shop/files/a.jpg?v=1&height=1024")));
    }

    #[test]
    fn keeps_out_where_robots_do() {
        for url in [
            "https://www.myntra.com/zara",
            "https://www.myntra.com/filters-x/1",
            "https://www.myntra.com/user/x",
            "https://www.myntra.com/pernia%27s/1",
            "https://www.myntra.com/a/counter-feit-x",
            "https://www.myntra.com/www.x.com/1",
            "https://www.flipkart.com/amp/x",
            "https://www.flipkart.com/x/pp/y",
            "https://www.flipkart.com/x?sort=a",
            "https://vahro.in/search",
        ] {
            assert!(kept_out(&at(url)), "{url}");
        }
        for url in ["https://www.myntra.com/linen-shirt", "https://www.myntra.com/users", "https://www.myntra.com/zara-like", "https://www.flipkart.com/q/all-shirts", "https://vahro.in/products/search-me"] {
            assert!(!kept_out(&at(url)), "{url}");
        }
    }

    #[test]
    fn refuses_like_the_app() {
        let c = cases("shop_cases");
        for r in c["refusals"].as_array().unwrap() {
            let body = r["fixture"].as_str().map_or_else(|| r["body"].as_str().unwrap().to_string(), |f| text(&format!("app/test/{f}")));
            assert_eq!(is_refusal(r["store"].as_str().unwrap(), r["status"].as_u64().unwrap() as u16, &body), r["refused"].as_bool().unwrap(), "{}", r["name"]);
        }
        // a product that is gone is no such no, whatever its page says; a short link has nothing to read but its status
        for (kind, status, no) in [(Kind::Page, 404, false), (Kind::Page, 410, false), (Kind::Page, 200, true), (Kind::Page, 429, true), (Kind::Search, 404, true), (Kind::Short, 200, false), (Kind::Short, 403, true)] {
            assert_eq!(says_no("myntra", kind, &said(status, "<html>Are you a human lost here?</html>")), no, "{kind:?} {status}");
        }
    }

    #[test]
    fn moves_only_on_the_same_host() {
        let from = at("https://www.myntra.com/linen-shirt?rawQuery=linen");
        assert_eq!(moved(&from, &from.join("/linen-shirts").unwrap()), Next::Follow);
        for to in ["http://www.myntra.com/a", "https://m.myntra.com/a", "https://www.google.com/", "/search?q=linen", "https://www.myntra.com/in/search/", "/zara", "https://www.flipkart.com/a/p/itm1?pid=SHTHRJQH4CFYEAJX"] {
            assert_eq!(moved(&from, &from.join(to).unwrap()), Next::No, "{to}");
        }
    }

    /// Flipkart's short links: between its short hosts, until the product's page, which is not asked for here.
    #[test]
    fn a_short_link_stops_at_the_product() {
        let from = at("https://fktr.in/ab12CD");
        for (to, next) in [
            ("https://dl.flipkart.com/s/x", Next::Follow),
            ("https://www.flipkart.com/a-shirt/p/itm6bdefb3e91ec8?pid=SHTHRJQH4CFYEAJX&lid=LST1&cmpid=share", Next::Enough),
            ("https://dl.flipkart.com/dl/a-shirt/p/itm6bdefb3e91ec8?pid=SHTHRJQH4CFYEAJX", Next::Enough),
            ("https://www.flipkart.com/search?q=shirt", Next::Enough), // an address the site then doesn't ask for
            ("https://evil.example.com/x", Next::No),
            ("https://evilflipkart.com/x", Next::No),
            ("http://dl.flipkart.com/s/x", Next::No),
        ] {
            assert_eq!(moved(&from, &at(to)), next, "{to}");
        }
        assert_eq!(moved(&at("https://www.flipkart.com/a/p/itm1"), &at("https://dl.flipkart.com/s/x")), Next::No, "only from a short link");
    }

    /// What a stopped move looks like from reqwest: its 3xx, and the address it named.
    #[tokio::test]
    async fn a_stopped_move_says_where() {
        let _ = rustls::crypto::ring::default_provider().install_default();
        let l = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let url = format!("http://{}/ab", l.local_addr().unwrap());
        let app = axum::Router::new().route("/ab", axum::routing::get(async || (StatusCode::FOUND, [(header::LOCATION, "/p?pid=1")])));
        tokio::spawn(async { axum::serve(l, app).await });
        let stop = Client::builder().redirect(Policy::custom(|a| a.stop())).build().unwrap();
        let got = fetch(stop.get(&url)).await.unwrap();
        assert_eq!((got.status, got.location), (302, Some(url.replace("/ab", "/p?pid=1"))));
        let json = serde_json::to_value(Reply::Answered(Answer { status: 302, body: String::new(), location: Some("x".into()) })).unwrap();
        assert_eq!(json, serde_json::json!({"outcome": "answered", "status": 302, "body": "", "location": "x"}));
    }

    #[test]
    fn midnight_is_indias() {
        // 2 Dec 2026 13:08 IST → 3 Dec 00:00 IST = 2 Dec 18:30 UTC
        assert_eq!(next_midnight(1_796_197_080), 1_796_236_200);
        assert_eq!(next_midnight(1_796_236_200), 1_796_236_200 + 86_400, "midnight itself: the next one");
    }

    /// A no is on disk before the answer is back, and keeps the store away after a restart, until midnight.
    #[tokio::test]
    async fn a_no_is_kept_until_midnight() {
        static NOW: AtomicU64 = AtomicU64::new(1_796_197_080);
        let clock = || NOW.load(Ordering::SeqCst);
        let p = place("no", r#"["hm", "myntra"]"#);
        let asked = AtomicUsize::new(0);
        let no = async |_, _| {
            asked.fetch_add(1, Ordering::SeqCst);
            Some(said(403, ""))
        };
        assert_eq!(stores(&p, clock).ask(ask("hm", HM, None), no).await, Reply::Answered(said(403, "")));
        assert!(std::fs::read_to_string(&p.0).unwrap().contains("1796236200"));
        let again = stores(&p, clock); // a restart
        assert_eq!(again.ask(ask("hm", HM, None), no).await, Reply::Blocked);
        assert_eq!(asked.load(Ordering::SeqCst), 1, "not asked again that day");
        std::fs::write(&p.0, "{").unwrap(); // half written
        assert_eq!(stores(&p, clock).ask(ask("myntra", "https://www.myntra.com/shirt", None), no).await, Reply::Blocked, "unreadable: nobody is asked");
        NOW.store(1_796_236_200, Ordering::SeqCst);
        assert!(matches!(again.ask(ask("hm", HM, None), no).await, Reply::Answered(_)), "asked again after midnight");
    }

    /// A picture comes back as itself; anything else is no picture, and a refused one shuts the store for the day.
    #[tokio::test]
    async fn a_picture_or_nothing() {
        let s = stores(&place("picture", r#"["myntra"]"#), now);
        let pic = "https://assets.myntassets.com/a.jpg";
        let got = |status, kind: &str| Some(Got { status, location: None, kind: kind.into(), bytes: b"pixels".to_vec() });
        let full = async |r: Response| {
            let (head, body) = r.into_parts();
            (head.status.as_u16(), head.headers[header::CONTENT_TYPE].to_str().unwrap().to_string(), String::from_utf8(axum::body::to_bytes(body, 1000).await.unwrap().to_vec()).unwrap())
        };
        let none = |why: &str| (502, "application/json".to_string(), format!(r#"{{"outcome":"{why}"}}"#));
        assert_eq!(full(s.picture(ask("myntra", pic, None), async |_| got(200, "image/webp")).await).await, (200, "image/webp".into(), "pixels".into()));
        for (status, kind) in [(200, "image/svg+xml"), (200, "text/html"), (404, "image/jpeg")] {
            assert_eq!(full(s.picture(ask("myntra", pic, None), async |_| got(status, kind)).await).await, none("failed"), "{status} {kind}");
        }
        let never = async |_| panic!("nothing may be sent");
        for (store, url, body) in [("myntra", "https://evil.example/a.jpg", None), ("myntra", pic, Some("x")), ("uniqlo", "https://image.uniqlo.com/a.jpg", None)] {
            assert_eq!(full(s.picture(ask(store, url, body), never).await).await, none("off"), "{store} {url}");
        }
        assert_eq!(full(s.picture(ask("myntra", pic, None), async |_| got(403, "image/jpeg")).await).await, none("failed"));
        assert_eq!(full(s.picture(ask("myntra", pic, None), never).await).await, none("blocked"));
        assert_eq!(s.ask(ask("myntra", "https://www.myntra.com/shirt", None), async |_, _| panic!("nothing may be sent")).await, Reply::Blocked, "its search too");
    }

    /// Two searches at once: the second waits, sees the no, and asks nothing.
    #[tokio::test]
    async fn one_at_a_time_per_store() {
        let p = place("turn", r#"["hm"]"#);
        let (s, asked) = (stores(&p, now), AtomicUsize::new(0));
        let slow_no = async |_, _| {
            asked.fetch_add(1, Ordering::SeqCst);
            tokio::task::yield_now().await;
            Some(said(429, ""))
        };
        let (a, b) = tokio::join!(s.ask(ask("hm", HM, None), slow_no), s.ask(ask("hm", HM, None), slow_no));
        assert_eq!((a, b, asked.load(Ordering::SeqCst)), (Reply::Answered(said(429, "")), Reply::Blocked, 1));
    }

    /// A store switched off in web/shop-stores.json, an unknown one and an unreadable file: nothing is sent.
    #[tokio::test]
    async fn switched_off_is_never_asked() {
        let never = async |_, _| panic!("nothing may be sent");
        let p = place("off", r#"["myntra", "amazon"]"#);
        for (store, url) in [("hm", HM), ("amazon", "https://www.amazon.in/s?k=x"), ("myntra", "not a url")] {
            assert_eq!(stores(&p, now).ask(ask(store, url, None), never).await, Reply::Off, "{store}");
        }
        std::fs::write(&p.1, "not json").unwrap();
        assert_eq!(stores(&p, now).ask(ask("myntra", "https://www.myntra.com/shirt", None), never).await, Reply::Off);
    }

    /// No answer is no refusal: the store may be asked again.
    #[tokio::test]
    async fn no_answer_is_a_failure() {
        let s = stores(&place("fail", r#"["hm"]"#), now);
        assert_eq!(s.ask(ask("hm", HM, None), async |_, _| None).await, Reply::Failed);
        assert!(!s.blocked("hm"));
    }
}
