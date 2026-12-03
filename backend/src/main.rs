//! Ambara's backend, on the owner's PC only: the website's store requests (store.rs), the AI's suggestion through the
//! owner's free router (suggest.rs, ai.rs), and the rail catalog (categories and pieces) as JSON.
//!
//! The catalog is not wired in: the app and the website still use their built-in lists. Image fields are file names of the photos bundled in
//! app/assets/garments/.
//! ponytail: catalog is compiled in from catalog.json; move it to a database when pieces
//! are added from an admin screen instead of by hand.

use std::sync::Arc;

mod ai;
mod store;
mod suggest;

use axum::{
    Json, Router,
    extract::{Path, Query, Request, State},
    http::{HeaderMap, StatusCode},
    middleware::{Next, from_fn},
    response::{IntoResponse, Response},
    routing::{get, post},
};
use serde::{Deserialize, Serialize};

#[derive(Serialize, Deserialize, Clone)]
pub struct Category {
    pub id: String,
    pub label: String,
}

#[derive(Serialize, Deserialize, Clone)]
#[serde(rename_all = "camelCase")]
pub struct Piece {
    pub id: String,
    pub category: String,
    pub name: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub description: Option<String>,
    /// Hang-tag text, e.g. a price.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub tag: Option<String>,
    #[serde(default)]
    pub details: Vec<String>,
    pub image: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub back_image: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub side_image: Option<String>,
}

#[derive(Serialize, Deserialize)]
pub struct Catalog {
    pub categories: Vec<Category>,
    pub pieces: Vec<Piece>,
}

pub fn load() -> Catalog {
    serde_json::from_str(include_str!("../catalog.json")).expect("catalog.json is valid")
}

type Shared = Arc<Catalog>;

#[derive(Deserialize)]
struct ItemsQuery {
    category: Option<String>,
}

pub fn app(catalog: Catalog, stores: store::Stores, ai: ai::Ai) -> Router {
    Router::new()
        .route("/health", get(|| async { "ok" }))
        .route("/categories", get(categories))
        .route("/items", get(items))
        .route("/items/{id}", get(item))
        .with_state(Arc::new(catalog))
        .merge(Router::new().route("/store", post(store::route)).route("/picture", post(store::picture_route)).with_state(Arc::new(stores)))
        .merge(Router::new().route("/suggest/draft", post(suggest::draft_route)).route("/suggest/ask", post(suggest::ask_route)).with_state(Arc::new(ai)))
        .layer(from_fn(only_here))
}

/// Only this PC, and only Ambara's own pages: not another site open in the same browser, not a renamed host. The site
/// passes requests on (next.config.ts rewrites), so the host the browser asked for is in X-Forwarded-Host. A phone on
/// the USB cable (`adb reverse tcp:8787 tcp:8787`) asks for 127.0.0.1 too.
async fn only_here(req: Request, next: Next) -> Response {
    if from_here(req.headers()) { next.run(req).await } else { (StatusCode::FORBIDDEN, "This answers only on the PC it runs on.").into_response() }
}

fn from_here(h: &HeaderMap) -> bool {
    let local = |v: &axum::http::HeaderValue| {
        let host = v.to_str().unwrap_or("");
        let (name, port) = host.rsplit_once(':').filter(|(n, _)| !n.ends_with(':') && (!n.starts_with('[') || n.ends_with(']'))).unwrap_or((host, "0"));
        ["localhost", "127.0.0.1", "[::1]"].contains(&name) && port.parse::<u16>().is_ok()
    };
    h.get("host").is_some_and(local) && h.get_all("x-forwarded-host").iter().all(local) && h.get_all("sec-fetch-site").iter().all(|v| v == "same-origin" || v == "none")
}

async fn categories(State(c): State<Shared>) -> Json<Vec<Category>> {
    Json(c.categories.clone())
}

/// `/items` lists every piece; `/items?category=socks` one category (empty if none yet,
/// 404 for a category that doesn't exist).
async fn items(State(c): State<Shared>, Query(q): Query<ItemsQuery>) -> Result<Json<Vec<Piece>>, StatusCode> {
    if let Some(cat) = &q.category
        && !c.categories.iter().any(|k| &k.id == cat)
    {
        return Err(StatusCode::NOT_FOUND);
    }
    let wanted = |p: &&Piece| q.category.as_deref().is_none_or(|cat| p.category == cat);
    Ok(Json(c.pieces.iter().filter(wanted).cloned().collect()))
}

async fn item(State(c): State<Shared>, Path(id): Path<String>) -> Result<Json<Piece>, StatusCode> {
    c.pieces.iter().find(|p| p.id == id).cloned().map(Json).ok_or(StatusCode::NOT_FOUND)
}

#[tokio::main]
async fn main() {
    // This PC only, with no setting to change it: only_here trusts headers, which anything on the Wi-Fi could fake.
    // Opening it to the phone over Wi-Fi is the owner's decision and needs a secret the phone and the PC share.
    let port: u16 = std::env::var("PORT").ok().and_then(|p| p.parse().ok()).unwrap_or(8787);
    let listener = tokio::net::TcpListener::bind(("127.0.0.1", port)).await.expect("port is free");
    println!("Ambara's backend on http://127.0.0.1:{port}");
    rustls::crypto::ring::default_provider().install_default().expect("set once");
    let stores = store::Stores::new(store::project("backend/data/blocks.json"), store::project("web/shop-stores.json"), store::now);
    let ai = ai::Ai::new("http://127.0.0.1:3001", store::project("backend/router.key"));
    axum::serve(listener, app(load(), stores, ai)).await.expect("server runs");
}

#[cfg(test)]
mod tests {
    use super::*;
    use axum::body::{Body, to_bytes};
    use axum::http::Request;
    use tower::ServiceExt;

    /// No store switched on and no router: nothing here can reach the network.
    fn closed() -> Router {
        let _ = rustls::crypto::ring::default_provider().install_default();
        let nowhere = std::env::temp_dir().join("ambara-nowhere");
        app(load(), store::Stores::new(nowhere.join("b.json"), nowhere.join("s.json"), store::now), ai::Ai::new("http://127.0.0.1:9", nowhere.join("k")))
    }

    async fn status(headers: &[(&str, &str)]) -> StatusCode {
        let req = headers.iter().fold(Request::post("/store"), |r, (k, v)| r.header(*k, *v));
        let body = Body::from(r#"{"store": "amazon", "url": "https://www.amazon.in/s?k=x"}"#);
        closed().oneshot(req.header("content-type", "application/json").body(body).unwrap()).await.unwrap().status()
    }

    #[tokio::test]
    async fn answers_only_this_pc_and_its_own_pages() {
        for host in ["localhost:8787", "127.0.0.1:8787", "[::1]:8787", "localhost"] {
            assert_eq!(status(&[("host", host), ("sec-fetch-site", "same-origin"), ("x-forwarded-host", "localhost:3017")]).await, StatusCode::OK, "{host}");
        }
        for host in ["192.168.1.5:8787", "evil.example", "localhost.evil.example", "localhost:3017@evil.example", "0.0.0.0:8787", "[::1", "::1", ""] {
            assert_eq!(status(&[("host", host)]).await, StatusCode::FORBIDDEN, "{host}");
        }
        assert_eq!(status(&[]).await, StatusCode::FORBIDDEN, "no host");
        for site in ["cross-site", "same-site"] {
            assert_eq!(status(&[("host", "localhost:8787"), ("sec-fetch-site", site)]).await, StatusCode::FORBIDDEN, "{site}");
        }
        assert_eq!(status(&[("host", "127.0.0.1:8787"), ("x-forwarded-host", "evil.example:3017")]).await, StatusCode::FORBIDDEN, "a renamed host through the site");
    }

    async fn get_json(uri: &str) -> (StatusCode, serde_json::Value) {
        let res = closed().oneshot(Request::get(uri).header("host", "localhost:8787").body(Body::empty()).unwrap()).await.unwrap();
        let status = res.status();
        let body = to_bytes(res.into_body(), usize::MAX).await.unwrap();
        (status, serde_json::from_slice(&body).unwrap_or(serde_json::Value::Null))
    }

    #[test]
    fn every_piece_is_in_a_known_category() {
        let c = load();
        for p in &c.pieces {
            assert!(c.categories.iter().any(|k| k.id == p.category), "{} has unknown category {}", p.id, p.category);
        }
    }

    #[tokio::test]
    async fn serves_the_catalog() {
        let (s, cats) = get_json("/categories").await;
        assert_eq!(s, StatusCode::OK);
        assert_eq!(cats.as_array().unwrap().len(), 5);

        let (_, tops) = get_json("/items?category=tees-shirts").await;
        assert_eq!(tops.as_array().unwrap().len(), 10);
        assert!(tops[0]["backImage"].is_string(), "camelCase field names, like the app uses");

        let (s, socks) = get_json("/items?category=socks").await;
        assert_eq!(s, StatusCode::OK);
        assert!(socks.as_array().unwrap().is_empty());

        assert_eq!(get_json("/items?category=hats").await.0, StatusCode::NOT_FOUND);

        let (s, piece) = get_json("/items/breton").await;
        assert_eq!(s, StatusCode::OK);
        assert_eq!(piece["category"], "tees-shirts");
        assert_eq!(get_json("/items/nope").await.0, StatusCode::NOT_FOUND);
    }
}
