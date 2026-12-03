//! Sends exactly the given text, and nothing else, to the owner's own free router (E:\freellmapi) and hands the answer
//! back. The router's key is read from backend/router.key (gitignored) at each request, so adding it needs no restart;
//! it never leaves the PC and is never part of an answer or an error.

use std::{path::PathBuf, time::Duration};

use axum::{Json, http::StatusCode};
use serde_json::{Value, json};

/// The owner's own chain of stronger free models in the router (plain "auto" sometimes tries a safety classifier).
const MODEL: &str = "auto:strong";
/// Words only, in bytes: a full closet and 20 finds come to about 13,000.
pub const MAX_TEXT: usize = 20_000;

pub struct Ai {
    http: reqwest::Client,
    url: String,
    key: PathBuf,
}

pub struct Answer {
    pub text: String,
    /// Which free provider and model answered, so the owner can see where the words went.
    pub model: String,
}

pub type Failure = (StatusCode, Json<Value>);

pub fn fail(status: StatusCode, why: &str) -> Failure {
    (status, Json(json!({ "error": why })))
}

impl Ai {
    pub fn new(url: &str, key: PathBuf) -> Self {
        // free models can take half a minute on their first answer
        Self { http: reqwest::Client::builder().timeout(Duration::from_secs(90)).build().expect("the TLS provider is installed"), url: url.into(), key }
    }

    pub async fn ask(&self, text: &str) -> Result<Answer, Failure> {
        if text.trim().is_empty() || text.len() > MAX_TEXT {
            return Err(fail(StatusCode::BAD_REQUEST, "Nothing to ask, or too much at once."));
        }
        let key = std::fs::read_to_string(&self.key).unwrap_or_default();
        // PowerShell 5 may put a byte order mark in front
        let key = key.trim_start_matches('\u{feff}').trim();
        if key.is_empty() {
            return Err(fail(StatusCode::SERVICE_UNAVAILABLE, "The router's key isn't on this PC yet (backend/router.key)."));
        }
        let sent = self.http.post(format!("{}/v1/chat/completions", self.url)).bearer_auth(key).json(&json!({ "model": MODEL, "messages": [{ "role": "user", "content": text }] })).send().await;
        // the error's own text is not passed on: only what kind it was
        let res = sent.map_err(|e| if e.is_timeout() { fail(StatusCode::GATEWAY_TIMEOUT, "The AI took too long.") } else { fail(StatusCode::BAD_GATEWAY, "The router isn't running on this PC.") })?;
        let status = res.status().as_u16();
        if status != 200 {
            eprintln!("the router answered {status}");
            return Err(fail(StatusCode::BAD_GATEWAY, if status == 401 { "The router didn't accept its key." } else { "No free model could answer just now." }));
        }
        let via = res.headers().get("x-routed-via").and_then(|v| v.to_str().ok()).map(str::to_string);
        let j: Value = res.json().await.map_err(|_| fail(StatusCode::BAD_GATEWAY, "The AI's answer couldn't be read."))?;
        match j["choices"][0]["message"]["content"].as_str().map(str::trim).filter(|a| !a.is_empty()) {
            Some(a) => Ok(Answer { text: a.into(), model: via.or_else(|| j["model"].as_str().map(str::to_string)).unwrap_or_default() }),
            None => Err(fail(StatusCode::BAD_GATEWAY, "The AI gave an empty answer.")),
        }
    }
}

#[cfg(test)]
pub mod tests {
    use super::*;
    use axum::{Router, http::HeaderMap, routing::post};
    use std::sync::{Arc, atomic::{AtomicUsize, Ordering}};

    type Seen = Arc<tokio::sync::Mutex<Vec<(String, Value)>>>;

    /// A stand-in router on a free port, answering with `reply` and keeping what it was sent.
    pub async fn router(status: u16, reply: Value) -> (String, Seen) {
        let seen = Seen::default();
        let keep = seen.clone();
        let app = Router::new().route(
            "/v1/chat/completions",
            post(async move |h: HeaderMap, Json(b): Json<Value>| {
                keep.lock().await.push((h["authorization"].to_str().unwrap().to_string(), b));
                (StatusCode::from_u16(status).unwrap(), [("x-routed-via", "kilo/nemotron")], Json(reply))
            }),
        );
        let l = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let url = format!("http://{}", l.local_addr().unwrap());
        tokio::spawn(async move { axum::serve(l, app).await });
        (url, seen)
    }

    /// Deletes the test's key file when the test ends.
    pub struct KeyFile(PathBuf);
    impl Drop for KeyFile {
        fn drop(&mut self) {
            let _ = std::fs::remove_file(&self.0);
        }
    }

    pub fn with_key(url: &str, key: Option<&str>) -> (Ai, KeyFile) {
        static N: AtomicUsize = AtomicUsize::new(0);
        let _ = rustls::crypto::ring::default_provider().install_default();
        let file = std::env::temp_dir().join(format!("ambara-{}-{}.key", std::process::id(), N.fetch_add(1, Ordering::SeqCst)));
        let _ = std::fs::remove_file(&file);
        if let Some(k) = key {
            std::fs::write(&file, k).unwrap();
        }
        (Ai::new(url, file.clone()), KeyFile(file))
    }

    async fn ask(url: &str, key: Option<&str>, text: &str) -> Result<Answer, (u16, String)> {
        let (ai, _file) = with_key(url, key);
        ai.ask(text).await.map_err(|(s, j)| (s.as_u16(), j.0["error"].as_str().unwrap().to_string()))
    }

    #[tokio::test]
    async fn sends_the_text_and_nothing_else() {
        let (url, seen) = router(200, json!({ "model": "x", "choices": [{ "message": { "content": " PICK P3 \n" } }] })).await;
        let a = ask(&url, Some("\u{feff}secret-key\r\n"), "Which shirt?").await.unwrap_or_else(|e| panic!("{e:?}"));
        assert_eq!((a.text.as_str(), a.model.as_str()), ("PICK P3", "kilo/nemotron"));
        let seen = seen.lock().await;
        assert_eq!(seen.len(), 1);
        assert_eq!(seen[0].0, "Bearer secret-key");
        assert_eq!(seen[0].1, json!({ "model": MODEL, "messages": [{ "role": "user", "content": "Which shirt?" }] }));
    }

    #[tokio::test]
    async fn says_what_went_wrong_without_the_key() {
        let (url, seen) = router(200, json!({})).await;
        assert_eq!(ask(&url, None, "no key").await.err().unwrap().0, 503);
        assert_eq!(ask(&url, Some("k"), "  ").await.err().unwrap().0, 400);
        assert_eq!(ask(&url, Some("k"), &"x".repeat(MAX_TEXT + 1)).await.err().unwrap().0, 400);
        assert!(seen.lock().await.is_empty(), "nothing was sent for any of these");
        assert_eq!(ask(&url, Some("k"), "an empty answer").await.err().unwrap().0, 502);
        let (bad, _) = router(401, json!({ "error": "invalid key secret-key" })).await;
        let (status, why) = ask(&bad, Some("secret-key"), "a wrong key").await.err().unwrap();
        assert_eq!(status, 502);
        assert!(!why.contains("secret-key"), "{why}");
        assert_eq!(ask("http://127.0.0.1:9", Some("k"), "router is off").await.err().unwrap().0, 502);
    }
}
