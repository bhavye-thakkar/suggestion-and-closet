//! Sign in with ChatGPT, "use your ChatGPT plan", for the website on this PC (NOTES.md, ADR-59): the twin of
//! app/lib/chatgpt.dart, which explains each step. The owner signs in on OpenAI's own page, which comes back to 127.0.0.1
//! here; this then asks OpenAI itself and the owner's plan pays. No key and no server of ours. The sign-in stays in
//! backend/data/chatgpt.bin, sealed for this Windows user (DPAPI), never reaches a page and is never logged. Only words are
//! sent, after a tap. Follows developers.openai.com/siwc/token-sharing-open-source (read 2 Dec 2026).

use std::{
    collections::HashMap,
    future::Future,
    path::PathBuf,
    sync::{Arc, Mutex, RwLock},
    time::{Duration, SystemTime},
};

use axum::{
    Json, Router,
    extract::{Query, State},
    http::StatusCode,
    response::{Html, IntoResponse, Response},
    routing::get,
};
use base64::{Engine, engine::general_purpose::URL_SAFE_NO_PAD as B64};
use ring::{
    digest,
    rand::{SecureRandom, SystemRandom},
    signature::{RSA_PKCS1_2048_8192_SHA256, RsaPublicKeyComponents},
};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use tokio::{sync::oneshot, time::timeout};

const ISSUER: &str = "https://auth.openai.com";
const RESOURCE: &str = "https://api.openai.com/v1";
/// The permission that lets the plan pay; a sign-in without it is only a name.
const NEED: &str = "chatgpt.tokens.use.direct";
/// Words only, in bytes: a full closet and 20 finds come to about 13,000.
pub const MAX_TEXT: usize = 20_000;
const SHORT: Duration = Duration::from_secs(30);

pub type Failure = (StatusCode, Json<Value>);

pub fn fail(status: StatusCode, why: &str) -> Failure {
    (status, Json(json!({ "error": why })))
}

/// What went wrong, in words for the screen. `usage`: a limit, so "Manage usage" comes first.
#[derive(Clone, Debug, Serialize, PartialEq)]
pub struct Problem {
    pub words: String,
    pub usage: bool,
}

impl From<&str> for Problem {
    fn from(words: &str) -> Self {
        Problem { words: words.into(), usage: false }
    }
}

const OFFLINE: &str = "No connection to OpenAI. Try again.";
const UNFIT: &str = "OpenAI’s answer didn’t pass its checks. Nothing was kept.";
const NOT_ACCEPTED: &str = "ChatGPT didn’t accept the sign-in. Sign out, then continue with ChatGPT again.";
const AWAY: &str = "ChatGPT isn’t answering right now. Try again later.";

/// Cut off, no network, too slow: the error's own text is never shown or logged.
fn offline<E>(_: E) -> Problem {
    OFFLINE.into()
}

/// OpenAI's refusals in words, by its code, else by the HTTP status.
fn refusal(status: u16, code: Option<&str>) -> Problem {
    let named = code.map(|c| format!(" ({c})")).unwrap_or_default();
    match (code, status) {
        (Some("subscription_sharing_user_not_eligible"), _) => "This ChatGPT plan can’t be used in other apps. OpenAI names Go, Plus, Pro and Business.".into(),
        (Some("subscription_sharing_usage_limit_exceeded"), _) => Problem { words: "Usage limit reached. Review your plan or Ambara’s limit in ChatGPT’s settings.".into(), usage: true },
        (Some("subscription_sharing_usage_unavailable" | "subscription_sharing_user_unavailable"), _) => AWAY.into(),
        (Some("subscription_sharing_invalid_user"), _) | (_, 401) => NOT_ACCEPTED.into(),
        (_, 403) => format!("OpenAI doesn’t allow this here{named}.").as_str().into(),
        (_, 429) => "Too many questions just now. Try again later.".into(),
        (_, 500..) => AWAY.into(),
        _ => format!("ChatGPT couldn’t answer{named}.").as_str().into(),
    }
}

/// OpenAI's code for what went wrong: {error: "invalid_grant"} or {error: {code: …}}; never its free text.
fn code(j: &Value) -> Option<&str> {
    let e = &j["error"];
    let c = e.as_str().or_else(|| e["code"].as_str())?;
    (!c.is_empty() && c.len() <= 60 && c.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'_')).then_some(c)
}

/// The kept sign-in. After signing out only `host`, `client`, `sub` and `told` stay (not secret: this PC's id and the one
/// OpenAI gave Ambara), so the next sign-in isn't a new app.
#[derive(Serialize, Deserialize, Clone, Default)]
#[serde(default)]
struct Kept {
    host: Option<String>,
    client: Option<String>,
    sub: Option<String>,
    email: Option<String>,
    /// false: signed in before without letting the plan be used.
    plan: Option<bool>,
    access: Option<String>,
    refresh: Option<String>,
    until: u64,
    told: bool,
}

#[derive(Default)]
struct Work {
    /// On OpenAI's page, or finishing its answer.
    busy: bool,
    /// Stops that.
    stop: Option<oneshot::Sender<()>>,
    problem: Option<Problem>,
}

// ponytail: one ChatGPT account at a time, as on the phone
pub struct Gpt {
    http: reqwest::Client,
    auth: String,
    api: String,
    file: PathBuf,
    kept: RwLock<Kept>,
    work: Mutex<Work>,
    /// One renewal at a time: its key changes with each.
    renewing: tokio::sync::Mutex<()>,
    model: Mutex<Option<String>>,
}

fn now() -> u64 {
    SystemTime::UNIX_EPOCH.elapsed().map_or(0, |d| d.as_millis() as u64)
}

fn random<const N: usize>() -> [u8; N] {
    let mut b = [0; N];
    SystemRandom::new().fill(&mut b).expect("the PC's random numbers");
    b
}

fn uuid() -> String {
    let mut b = random::<16>();
    b[6] = b[6] & 0x0f | 0x40;
    b[8] = b[8] & 0x3f | 0x80;
    let h: String = b.iter().map(|x| format!("{x:02x}")).collect();
    format!("{}-{}-{}-{}-{}", &h[..8], &h[8..12], &h[12..16], &h[16..20], &h[20..])
}

/// Seals (or opens) `data` for this Windows user; None when Windows won't.
#[cfg(windows)]
fn sealed(data: &[u8], seal: bool) -> Option<Vec<u8>> {
    use std::ptr::{null, null_mut};
    use windows_sys::Win32::{
        Foundation::LocalFree,
        Security::Cryptography::{CRYPT_INTEGER_BLOB, CRYPTPROTECT_UI_FORBIDDEN, CryptProtectData, CryptUnprotectData},
    };
    let from = CRYPT_INTEGER_BLOB { cbData: u32::try_from(data.len()).ok()?, pbData: data.as_ptr().cast_mut() };
    let mut to = CRYPT_INTEGER_BLOB { cbData: 0, pbData: null_mut() };
    // SAFETY: `from` is `data`, only read; `to` is Windows' own memory, copied and then given back once
    unsafe {
        let ok = if seal {
            CryptProtectData(&from, null(), null(), null(), null(), CRYPTPROTECT_UI_FORBIDDEN, &mut to)
        } else {
            CryptUnprotectData(&from, null_mut(), null(), null(), null(), CRYPTPROTECT_UI_FORBIDDEN, &mut to)
        };
        if ok == 0 || to.pbData.is_null() {
            return None;
        }
        let out = std::slice::from_raw_parts(to.pbData, to.cbData as usize).to_vec();
        LocalFree(to.pbData.cast());
        Some(out)
    }
}

/// Nothing to lock it with: nothing is kept on the disk, least of all in plain text.
#[cfg(not(windows))]
fn sealed(_: &[u8], _: bool) -> Option<Vec<u8>> {
    None
}

impl Gpt {
    pub fn new(file: PathBuf) -> Self {
        Self::at(ISSUER, RESOURCE, file)
    }

    fn at(auth: &str, api: &str, file: PathBuf) -> Self {
        // unreadable: signed out
        let kept = std::fs::read(&file).ok().and_then(|b| sealed(&b, false)).and_then(|b| serde_json::from_slice(&b).ok()).unwrap_or_default();
        let http = reqwest::Client::builder().redirect(reqwest::redirect::Policy::none()).connect_timeout(SHORT).build().expect("the TLS provider is installed");
        Self { http, auth: auth.into(), api: api.into(), file, kept: RwLock::new(kept), work: Mutex::default(), renewing: Default::default(), model: Mutex::default() }
    }

    fn kept(&self) -> Kept {
        self.kept.read().unwrap().clone()
    }

    /// Changes the kept sign-in, in memory and then on the disk, whole; false when the disk didn't take it.
    fn keep(&self, change: impl FnOnce(&mut Kept)) -> bool {
        let mut k = self.kept.write().unwrap();
        change(&mut k);
        let saved = serde_json::to_vec(&*k).ok().and_then(|b| sealed(&b, true)).is_some_and(|b| {
            let tmp = self.file.with_extension("tmp");
            self.file.parent().is_none_or(|d| std::fs::create_dir_all(d).is_ok()) && std::fs::write(&tmp, &b).is_ok()
                // a virus scan can hold the file on Windows: write it directly instead
                && (std::fs::rename(&tmp, &self.file).is_ok() || std::fs::write(&self.file, &b).is_ok())
        });
        if !saved {
            eprintln!("the ChatGPT sign-in couldn't be saved: it ends with this program");
        }
        saved
    }

    /// What a page may know: never a token.
    pub fn status(&self) -> Value {
        let (k, w) = (self.kept.read().unwrap(), self.work.lock().unwrap());
        json!({ "on": k.access.is_some(), "email": k.email, "known": k.client.is_some(), "told": k.told, "busy": w.busy, "problem": w.problem })
    }

    /// OpenAI's page to open. Its answer is waited for here, 5 minutes; what came of it is in `status`.
    /// `another`: a different ChatGPT account, so Ambara registers afresh.
    pub async fn start(self: &Arc<Self>, another: bool) -> Result<String, Problem> {
        let (stop, stopped) = oneshot::channel();
        {
            let mut w = self.work.lock().unwrap();
            if w.busy {
                return Err("The sign-in page is open already. Finish there, or stop it first.".into());
            }
            *w = Work { busy: true, stop: Some(stop), problem: None };
        }
        // on a server OpenAI's page can't come back to 127.0.0.1, and one owner's plan would answer whoever reaches it
        let begun = if cfg!(windows) { self.begin(another).await } else { Err("Sign in with ChatGPT works only with Ambara running on your own PC.".into()) };
        match begun {
            Ok((url, waiting)) => {
                let me = self.clone();
                tokio::spawn(async move {
                    let done = tokio::select! {
                        r = me.finish(waiting) => r,
                        _ = stopped => Err("Sign-in stopped.".into()),
                    };
                    *me.work.lock().unwrap() = Work { problem: done.err(), ..Work::default() };
                });
                Ok(url)
            }
            Err(p) => {
                *self.work.lock().unwrap() = Work { problem: Some(p.clone()), ..Work::default() };
                Err(p)
            }
        }
    }

    /// Stops waiting for the browser.
    pub fn stop(&self) {
        if let Some(stop) = self.work.lock().unwrap().stop.take() {
            let _ = stop.send(());
        }
    }

    async fn begin(&self, another: bool) -> Result<(String, Waiting), Problem> {
        if another {
            self.keep(|k| *k = Kept { host: k.host.take(), ..Kept::default() });
        }
        if self.kept().host.is_none() {
            self.keep(|k| k.host = Some(format!("urn:uuid:{}", uuid())));
        }
        let k = self.kept();
        let (state, nonce, verifier) = (B64.encode(random::<24>()), B64.encode(random::<24>()), B64.encode(random::<48>()));
        let port = tokio::net::TcpListener::bind("127.0.0.1:0").await.map_err(|_| Problem::from("This PC gave no door to come back to. Try again."))?;
        let uri = format!("http://{}/auth/callback", port.local_addr().map_err(offline)?);
        let (tell, got) = oneshot::channel();
        let door = Arc::new(Door { state: state.clone(), tell: Mutex::new(Some(tell)) });
        let server = tokio::spawn(async move { axum::serve(port, Router::new().route("/auth/callback", get(came_back)).with_state(door)).await });
        let challenge = B64.encode(digest::digest(&digest::SHA256, verifier.as_bytes()));
        let scope = format!("openid profile email offline_access resource.invoke {NEED}");
        let mut ask = vec![
            ("client_id", k.client.as_deref().unwrap_or("dynamic_agent_client")),
            ("ext_agent_host_id", k.host.as_deref().unwrap_or_default()),
            ("response_type", "code"),
            ("redirect_uri", &uri),
            ("scope", &scope),
            ("resource", RESOURCE),
            ("state", &state),
            ("nonce", &nonce),
            ("code_challenge_method", "S256"),
            ("code_challenge", &challenge),
        ];
        if k.client.is_none() {
            ask.push(("agent_name_hint", "Ambara"));
        }
        if k.client.is_some() && k.plan == Some(false) {
            ask.push(("prompt", "consent"));
        }
        let url = reqwest::Url::parse_with_params(&format!("{}/api/accounts/authorize", self.auth), ask).map_err(offline)?;
        Ok((url.into(), Waiting { got, server: Closes(server.abort_handle()), saved: k.client, uri, nonce, verifier }))
    }

    async fn finish(&self, w: Waiting) -> Result<(), Problem> {
        let got = timeout(Duration::from_secs(300), w.got).await.map_err(|_| Problem::from("No answer from the browser in 5 minutes. Try again."))?.map_err(offline)?;
        // the browser still reads the page that says "Done"
        let door = w.server;
        tokio::spawn(async move {
            tokio::time::sleep(Duration::from_secs(2)).await;
            drop(door);
        });
        if let Some(e) = got.get("error") {
            if e == "access_denied" {
                return Err("ChatGPT wasn’t allowed, or this plan can’t be used in other apps.".into());
            }
            return Err(format!("OpenAI refused the sign-in ({}).", code(&json!({ "error": e })).unwrap_or("no reason")).as_str().into());
        }
        let given = got.get("client_id");
        let client = match (&w.saved, given) {
            (Some(s), g) if g.is_none_or(|g| g == s) => s.clone(),
            (None, Some(g)) if !g.is_empty() && g != "dynamic_agent_client" => g.clone(),
            _ => return Err("OpenAI’s answer didn’t fit this sign-in. Try again.".into()),
        };
        if w.saved.is_none() {
            self.keep(|k| k.client = Some(client.clone())); // before the exchange: a refused code is answered with this id, not a second app
        }
        let code_ = got.get("code").map_or("", String::as_str);
        let (status, t) = self
            .post("token", &[("grant_type", "authorization_code"), ("client_id", &client), ("code", code_), ("code_verifier", &w.verifier), ("redirect_uri", &w.uri), ("resource", RESOURCE)])
            .await?;
        // OpenAI's guide: discard the code and sign in afresh with the issued id, which only the owner's tap can open here
        if t["error"] == "invalid_grant" {
            return Err("OpenAI wants the sign-in once more. Tap “Continue with ChatGPT” again.".into());
        }
        let (Some(_), Some(jwt), 200) = (t["access_token"].as_str(), t["id_token"].as_str(), status) else {
            return Err(format!("OpenAI refused the sign-in ({}).", code(&t).map_or(status.to_string(), str::to_string)).as_str().into());
        };
        let who = self.who(jwt, &client, &w.nonce).await.and_then(|who| match &self.kept().sub {
            Some(s) if who["sub"] != **s => Err("That is another ChatGPT account. Tap “Use another ChatGPT account”.".into()),
            _ => Ok(who),
        });
        let allowed = t["scope"].as_str().unwrap_or("").split(' ').any(|s| s == NEED);
        if who.is_err() || !allowed {
            self.end(t["refresh_token"].as_str(), &client).await; // not ours to keep
        }
        let who = who?;
        let sub = who["sub"].as_str().map(str::to_string);
        if !allowed {
            self.keep(|k| *k = Kept { sub, plan: Some(false), ..k.clone() });
            return Err("You signed in, but using your ChatGPT plan wasn’t allowed. Continue again and allow it.".into());
        }
        self.keep(|k| {
            *k = Kept { sub, email: who["email"].as_str().map(str::to_string), plan: Some(true), ..k.clone() };
            k.take(&t);
        });
        Ok(())
    }

    /// What the ID token says of the person, after its checks: signature, issuer, audience, time and nonce.
    async fn who(&self, jwt: &str, client: &str, nonce: &str) -> Result<Value, Problem> {
        let keys: Value = self.http.get(format!("{}/.well-known/jwks.json", self.auth)).timeout(SHORT).send().await.map_err(offline)?.json().await.map_err(offline)?;
        let read = || {
            let p: [&str; 3] = jwt.split('.').collect::<Vec<_>>().try_into().ok()?;
            let part = |s: &str| B64.decode(s.trim_end_matches('=')).ok();
            let (head, body): (Value, Value) = (serde_json::from_slice(&part(p[0])?).ok()?, serde_json::from_slice(&part(p[1])?).ok()?);
            let key = keys["keys"].as_array()?.iter().find(|k| k["kid"].is_string() && k["kid"] == head["kid"])?;
            if head["alg"] != "RS256" || key["kty"] != "RSA" {
                return None;
            }
            let k = RsaPublicKeyComponents { n: part(key["n"].as_str()?)?, e: part(key["e"].as_str()?)? };
            k.verify(&RSA_PKCS1_2048_8192_SHA256, format!("{}.{}", p[0], p[1]).as_bytes(), &part(p[2])?).ok()?;
            let aud = &body["aud"];
            let ours = aud == client || aud.as_array().is_some_and(|a| a.iter().any(|x| x == client));
            // five minutes for a clock that is off
            let alive = body["exp"].as_f64().is_some_and(|e| e * 1000.0 >= now() as f64 - 300_000.0);
            (body["iss"] == ISSUER && ours && alive && body["nonce"] == nonce && body["sub"].is_string()).then_some(body)
        };
        read().ok_or_else(|| UNFIT.into())
    }

    /// A form to OpenAI's sign-in (`what`: token or revoke): its status and its answer, {} when unreadable.
    async fn post(&self, what: &str, form: &[(&str, &str)]) -> Result<(u16, Value), Problem> {
        let body = reqwest::Url::parse_with_params("http://x", form).map_err(offline)?.query().unwrap_or("").to_string();
        let ask = self.http.post(format!("{}/api/accounts/oauth/{what}", self.auth)).header("content-type", "application/x-www-form-urlencoded").body(body);
        let r = ask.timeout(SHORT).send().await.map_err(offline)?;
        Ok((r.status().as_u16(), r.json().await.unwrap_or_else(|_| json!({}))))
    }

    /// Ends the session at OpenAI; false when it didn't say so.
    async fn end(&self, refresh: Option<&str>, client: &str) -> bool {
        let Some(token) = refresh else { return true };
        self.post("revoke", &[("token", token), ("token_type_hint", "refresh_token"), ("client_id", client)]).await.is_ok_and(|r| r.0 == 200)
    }

    fn out(&self) {
        *self.model.lock().unwrap() = None;
        if !self.keep(|k| *k = Kept { host: k.host.take(), client: k.client.take(), sub: k.sub.take(), told: k.told, ..Kept::default() }) {
            let _ = std::fs::remove_file(&self.file); // else a restart would sign in again
        }
    }

    /// The tokens are gone from this PC whatever OpenAI answers; if it doesn't, the problem says where to disconnect.
    pub async fn sign_out(&self) {
        let k = self.kept();
        self.out();
        let ended = self.end(k.refresh.as_deref(), k.client.as_deref().unwrap_or("")).await;
        self.work.lock().unwrap().problem = (!ended).then(|| "Signed out on this PC. OpenAI didn’t confirm it: remove Ambara in ChatGPT’s settings too.".into());
    }

    /// A token that still works, renewed shortly before it ends. `old`: one OpenAI no longer takes.
    async fn access(self: &Arc<Self>, old: Option<&str>) -> Result<String, Problem> {
        let (me, old) = (self.clone(), old.map(str::to_string));
        // on its own: a renewal is finished and kept even when the page that asked is gone, as the old key is used up
        tokio::spawn(async move { me.renewed(old.as_deref()).await }).await.map_err(offline)?
    }

    async fn renewed(&self, old: Option<&str>) -> Result<String, Problem> {
        let good = || {
            let k = self.kept.read().unwrap();
            let t = k.access.clone().ok_or(Problem::from("Continue with ChatGPT first."))?;
            Ok::<_, Problem>((old != Some(&t) && now() + 120_000 < k.until).then_some(t))
        };
        if let Some(t) = good()? {
            return Ok(t);
        }
        let _turn = self.renewing.lock().await;
        if let Some(t) = good()? {
            return Ok(t); // renewed while this one waited
        }
        let k = self.kept();
        let (client, refresh) = (k.client.as_deref().unwrap_or(""), k.refresh.as_deref().unwrap_or(""));
        let (status, j) = self.post("token", &[("grant_type", "refresh_token"), ("client_id", client), ("refresh_token", refresh), ("resource", RESOURCE)]).await?;
        if let (200, Some(t)) = (status, j["access_token"].as_str()) {
            let mut on = false;
            self.keep(|now| {
                on = now.access == k.access;
                if on {
                    now.take(&j);
                }
            });
            if !on {
                self.end(j["refresh_token"].as_str(), client).await; // signed out meanwhile: this one ends too
                return Err("Continue with ChatGPT first.".into());
            }
            return Ok(t.into());
        }
        const ENDED: [&str; 6] = ["invalid_grant", "invalid_refresh_token", "token_expired", "refresh_token_expired", "refresh_token_invalidated", "refresh_token_reused"];
        if code(&j).is_some_and(|c| ENDED.contains(&c)) {
            self.out();
            return Err("Your ChatGPT sign-in has ended. Continue with ChatGPT again.".into());
        }
        Err(refusal(status, code(&j)))
    }

    /// The smallest model the plan lists (it uses the least of the allowance), else its first.
    async fn model(&self, token: &str) -> Result<String, Option<Problem>> {
        if let Some(m) = self.model.lock().unwrap().clone() {
            return Ok(m);
        }
        let r = self.http.get(format!("{}/models", self.api)).bearer_auth(token).timeout(SHORT).send().await.map_err(offline)?;
        let status = r.status().as_u16();
        let j: Value = r.json().await.unwrap_or_default();
        if status != 200 {
            return Err((status != 401).then(|| refusal(status, code(&j))));
        }
        let all: Vec<&str> = j["models"].as_array().into_iter().flatten().filter(|m| m["visibility"] == "list").filter_map(|m| m["slug"].as_str()).collect();
        let small = all.iter().find(|m| ["luna", "mini", "nano"].iter().any(|s| m.contains(s)));
        let m = small.or(all.first()).ok_or(Problem::from("Your ChatGPT plan lists no model Ambara can use."))?.to_string();
        *self.model.lock().unwrap() = Some(m.clone());
        Ok(m)
    }

    /// `text` to ChatGPT, as it is; its whole answer.
    pub async fn ask(self: &Arc<Self>, text: &str) -> Result<String, Problem> {
        if text.trim().is_empty() || text.len() > MAX_TEXT {
            return Err("Nothing to ask, or too much at once.".into());
        }
        let token = self.access(None).await?;
        match self.say(text, &token).await {
            Err(None) => {} // an old token: renewed once
            r => return r.map_err(|e| e.unwrap_or_else(|| NOT_ACCEPTED.into())),
        }
        let token = self.access(Some(&token)).await?;
        self.say(text, &token).await.map_err(|e| e.unwrap_or_else(|| NOT_ACCEPTED.into()))
    }

    /// Err(None): the token wasn't taken (401).
    async fn say(&self, text: &str, token: &str) -> Result<String, Option<Problem>> {
        let body = json!({ "model": self.model(token).await?, "store": false, "stream": true, "input": [{ "role": "user", "content": text }] });
        let sent = self.http.post(format!("{}/responses", self.api)).bearer_auth(token).json(&body).send();
        let mut r = soon(60, sent).await?;
        let status = r.status().as_u16();
        if status != 200 {
            let j: Value = soon(30, r.json()).await.unwrap_or_default();
            return Err((status != 401).then(|| refusal(status, code(&j))));
        }
        let (mut raw, mut said) = (Vec::new(), String::new());
        while let Some(part) = soon(90, r.chunk()).await? {
            raw.extend_from_slice(&part);
            if raw.len() > 1_000_000 {
                break; // no line is that long
            }
            while let Some(end) = raw.iter().position(|b| *b == b'\n') {
                let line: Vec<u8> = raw.drain(..=end).collect();
                let Some(e) = line.strip_prefix(b"data:").and_then(|d| serde_json::from_slice::<Value>(d).ok()) else { continue };
                match e["type"].as_str().unwrap_or("") {
                    "response.output_text.delta" => said.push_str(e["delta"].as_str().unwrap_or("")),
                    "response.completed" => return Ok(said),
                    "response.failed" | "response.incomplete" | "error" => {
                        let inner = if e["response"].is_object() { &e["response"] } else { &e };
                        let top = json!({ "error": e["code"] }); // the "error" event carries its code at the top
                        return Err(Some(refusal(0, code(inner).or_else(|| code(&top)))));
                    }
                    _ => {}
                }
                if said.len() > 60_000 {
                    return Err(Some("ChatGPT’s answer was too long. Ask again.".into()));
                }
            }
        }
        Err(Some("ChatGPT’s answer was cut off. Ask again.".into()))
    }
}

async fn soon<T>(seconds: u64, f: impl Future<Output = reqwest::Result<T>>) -> Result<T, Problem> {
    timeout(Duration::from_secs(seconds), f).await.map_err(offline)?.map_err(offline)
}

impl Kept {
    /// The tokens of OpenAI's answer.
    fn take(&mut self, t: &Value) {
        self.access = t["access_token"].as_str().map(str::to_string);
        if let Some(r) = t["refresh_token"].as_str() {
            self.refresh = Some(r.into());
        }
        self.until = now() + t["expires_in"].as_u64().unwrap_or(3600) * 1000;
    }
}

/// A sign-in under way: what came back must fit it.
struct Waiting {
    got: oneshot::Receiver<HashMap<String, String>>,
    server: Closes,
    saved: Option<String>,
    uri: String,
    nonce: String,
    verifier: String,
}

/// The door shuts when nobody waits at it any more.
struct Closes(tokio::task::AbortHandle);
impl Drop for Closes {
    fn drop(&mut self) {
        self.0.abort();
    }
}

struct Door {
    state: String,
    tell: Mutex<Option<oneshot::Sender<HashMap<String, String>>>>,
}

async fn came_back(State(d): State<Arc<Door>>, Query(q): Query<HashMap<String, String>>) -> Response {
    if q.get("state") != Some(&d.state) {
        return StatusCode::NOT_FOUND.into_response();
    }
    if let Some(tell) = d.tell.lock().unwrap().take() {
        let _ = tell.send(q);
    }
    ([("cache-control", "no-store"), ("referrer-policy", "no-referrer")], Html("<meta name=\"viewport\" content=\"width=device-width\"><title>Ambara</title><p style=\"font:18px sans-serif;margin:40px 24px\">Done here. Close this tab and go back to Ambara.</p>")).into_response()
}

#[derive(Deserialize)]
pub struct Do {
    #[serde(rename = "do")]
    what: String,
}

/// POST /chatgpt {do: status, start, another, stop, told or out}: what there is to show, and OpenAI's page to open (`url`).
pub async fn route(State(g): State<Arc<Gpt>>, Json(d): Json<Do>) -> Result<Json<Value>, Failure> {
    let mut url = None;
    match d.what.as_str() {
        "status" => {}
        "start" | "another" => url = g.start(d.what == "another").await.ok(), // why not: in the status
        "stop" => g.stop(),
        "told" => _ = g.keep(|k| k.told = true),
        "out" => g.sign_out().await,
        _ => return Err(fail(StatusCode::BAD_REQUEST, "Not something ChatGPT’s page asks.")),
    }
    let mut j = g.status();
    if let Some(u) = url {
        j["url"] = u.into();
    }
    Ok(Json(j))
}

#[cfg(test)]
pub mod tests {
    use super::*;
    use axum::{body::Bytes, http::HeaderMap, routing::post};
    use ring::{rsa::PublicKeyComponents, signature::{RSA_PKCS1_SHA256, RsaKeyPair}};
    use std::sync::atomic::{AtomicUsize, Ordering};

    type Form = HashMap<String, String>;

    /// A pretend OpenAI: what it was asked, and what it says next.
    pub struct Openai {
        key: RsaKeyPair,
        pub forms: Mutex<Vec<(&'static str, Form)>>,
        pub asked: Mutex<Vec<(String, Value)>>,
        /// The ID token's claims, {error: …} for a refusal, and the granted scope.
        claims: Mutex<Value>,
        scope: Mutex<String>,
        /// What /responses answers, in turn; the last one stays.
        pub says: Mutex<Vec<(u16, String)>>,
        tokens: AtomicUsize,
        /// How long a token takes, in ms.
        slow: AtomicUsize,
    }

    const FULL: &str = "openid chatgpt.tokens.use.direct";

    pub fn sse(text: &str) -> (u16, String) {
        let (a, b) = text.split_at(text.len() / 2);
        let line = |v: Value| format!("event: x\ndata: {v}\n\n");
        (200, line(json!({ "type": "response.output_text.delta", "delta": a })) + &line(json!({ "type": "response.output_text.delta", "delta": b })) + &line(json!({ "type": "response.completed" })))
    }

    fn read_form(b: &Bytes) -> Form {
        reqwest::Url::parse(&format!("http://x?{}", std::str::from_utf8(b).unwrap())).unwrap().query_pairs().into_owned().collect()
    }

    pub async fn openai() -> (String, Arc<Openai>) {
        let key = RsaKeyPair::from_pkcs8(include_bytes!("test-key.p8")).unwrap();
        let o = Arc::new(Openai { key, forms: Mutex::default(), asked: Mutex::default(), claims: Mutex::default(), scope: Mutex::new(FULL.into()), says: Mutex::new(vec![sse("hello")]), tokens: AtomicUsize::new(0), slow: AtomicUsize::new(0) });
        let app = Router::new()
            .route("/.well-known/jwks.json", get(async |State(o): State<Arc<Openai>>| {
                let k: PublicKeyComponents<Vec<u8>> = o.key.public().into();
                Json(json!({ "keys": [{ "kid": "k1", "kty": "RSA", "n": B64.encode(k.n), "e": B64.encode(k.e) }] }))
            }))
            .route("/api/accounts/oauth/revoke", post(async |State(o): State<Arc<Openai>>, b: Bytes| o.forms.lock().unwrap().push(("revoke", read_form(&b)))))
            .route("/api/accounts/oauth/token", post(async |State(o): State<Arc<Openai>>, b: Bytes| {
                o.forms.lock().unwrap().push(("token", read_form(&b)));
                let n = o.tokens.fetch_add(1, Ordering::SeqCst) + 1;
                tokio::time::sleep(Duration::from_millis(o.slow.load(Ordering::SeqCst) as u64)).await;
                let claims = o.claims.lock().unwrap().clone();
                if claims["error"].is_string() {
                    return (StatusCode::BAD_REQUEST, Json(claims));
                }
                let signed = format!("{}.{}", B64.encode(r#"{"alg":"RS256","kid":"k1"}"#), B64.encode(claims.to_string()));
                let mut sig = vec![0; o.key.public().modulus_len()];
                o.key.sign(&RSA_PKCS1_SHA256, &SystemRandom::new(), signed.as_bytes(), &mut sig).unwrap();
                (StatusCode::OK, Json(json!({ "access_token": format!("ACCESS-{n}"), "refresh_token": format!("REFRESH-{n}"), "expires_in": 3600, "scope": *o.scope.lock().unwrap(), "id_token": format!("{signed}.{}", B64.encode(sig)) })))
            }))
            .route("/v1/models", get(async || Json(json!({ "models": [{ "slug": "big", "visibility": "list" }, { "slug": "hidden-mini", "visibility": "hide" }, { "slug": "x-mini", "visibility": "list" }] }))))
            .route("/v1/responses", post(async |State(o): State<Arc<Openai>>, h: HeaderMap, Json(b): Json<Value>| {
                o.asked.lock().unwrap().push((h["authorization"].to_str().unwrap().into(), b));
                let mut says = o.says.lock().unwrap();
                let (status, body) = if says.len() > 1 { says.remove(0) } else { says[0].clone() };
                (StatusCode::from_u16(status).unwrap(), body)
            }))
            .with_state(o.clone());
        let l = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let url = format!("http://{}", l.local_addr().unwrap());
        tokio::spawn(async move { axum::serve(l, app).await });
        (url, o)
    }

    pub struct File(pub PathBuf);
    impl Drop for File {
        fn drop(&mut self) {
            let _ = std::fs::remove_file(&self.0);
        }
    }

    pub fn gpt(url: &str) -> (Arc<Gpt>, File) {
        static N: AtomicUsize = AtomicUsize::new(0);
        let _ = rustls::crypto::ring::default_provider().install_default();
        let file = std::env::temp_dir().join(format!("ambara-gpt-{}-{}.bin", std::process::id(), N.fetch_add(1, Ordering::SeqCst)));
        let _ = std::fs::remove_file(&file);
        (Arc::new(Gpt::at(url, &format!("{url}/v1"), file.clone())), File(file))
    }

    /// The owner's part: OpenAI's page, and its way back with `more`. Waits until the sign-in is done with.
    pub async fn sign_in(g: &Arc<Gpt>, o: &Openai, claims: Value, more: &[(&str, &str)]) -> Form {
        let url = g.start(false).await.unwrap();
        let asked: Form = reqwest::Url::parse(&url).unwrap().query_pairs().into_owned().collect();
        let mut c = json!({ "iss": ISSUER, "aud": "app-7", "nonce": asked["nonce"], "exp": now() / 1000 + 60, "sub": "u1", "email": "a@b.c" });
        for (k, v) in claims.as_object().into_iter().flatten() {
            c[k] = v.clone();
        }
        *o.claims.lock().unwrap() = c;
        let back = |state: &str| reqwest::Url::parse_with_params(&asked["redirect_uri"], more.iter().chain(&[("state", state), ("code", "C")])).unwrap();
        assert_eq!(reqwest::get(back("another-state")).await.unwrap().status(), 404);
        assert_eq!(reqwest::get(back(&asked["state"])).await.unwrap().status(), 200);
        for _ in 0..100 {
            if g.status()["busy"] == false {
                return asked;
            }
            tokio::time::sleep(Duration::from_millis(50)).await;
        }
        panic!("the sign-in never ended");
    }

    const NEW: [(&str, &str); 1] = [("client_id", "app-7")];

    #[tokio::test]
    async fn signs_in_asks_and_signs_out() {
        let (url, o) = openai().await;
        let (g, file) = gpt(&url);
        assert_eq!(g.ask("hi").await.unwrap_err().words, "Continue with ChatGPT first.");
        let asked = sign_in(&g, &o, json!({}), &NEW).await;
        for (k, v) in [("client_id", "dynamic_agent_client"), ("agent_name_hint", "Ambara"), ("response_type", "code"), ("resource", RESOURCE), ("code_challenge_method", "S256")] {
            assert_eq!(asked[k], v, "{k}");
        }
        assert!(asked["scope"].contains(NEED) && asked["ext_agent_host_id"].starts_with("urn:uuid:") && asked["redirect_uri"].starts_with("http://127.0.0.1:"));
        let form = o.forms.lock().unwrap()[0].1.clone();
        assert_eq!(B64.encode(digest::digest(&digest::SHA256, form["code_verifier"].as_bytes())), asked["code_challenge"]);
        assert_eq!((form["client_id"].as_str(), form["code"].as_str(), form["redirect_uri"].as_str()), ("app-7", "C", asked["redirect_uri"].as_str()));
        assert_eq!(g.status(), json!({ "on": true, "email": "a@b.c", "known": true, "told": false, "busy": false, "problem": null }));

        assert_eq!(g.ask("Which shirt?").await.unwrap(), "hello");
        assert_eq!(o.asked.lock().unwrap()[0], ("Bearer ACCESS-1".into(), json!({ "model": "x-mini", "store": false, "stream": true, "input": [{ "role": "user", "content": "Which shirt?" }] })));
        // kept, sealed, and read again
        let raw = std::fs::read(&file.0).unwrap();
        assert!(!raw.windows(6).any(|w| w == b"ACCESS" || w == b"REFRES"), "not readable on the disk");
        let again = Arc::new(Gpt::at(&url, &format!("{url}/v1"), file.0.clone()));
        assert_eq!(again.status()["on"], true);

        // a token OpenAI no longer takes is renewed once, with the newest refresh token
        *o.says.lock().unwrap() = vec![(401, "{}".into()), sse("after")];
        assert_eq!(g.ask("x").await.unwrap(), "after");
        assert_eq!(o.forms.lock().unwrap().last().unwrap().1["refresh_token"], "REFRESH-1");
        assert_eq!(o.asked.lock().unwrap().last().unwrap().0, "Bearer ACCESS-2");
        // shortly before its end: one renewal for two questions at once
        g.keep(|k| k.until = now() + 60_000);
        let n = o.forms.lock().unwrap().len();
        let (a, b) = tokio::join!(g.ask("x"), g.ask("y"));
        assert!(a.is_ok() && b.is_ok());
        assert_eq!(o.forms.lock().unwrap().len(), n + 1);

        g.sign_out().await;
        assert_eq!(o.forms.lock().unwrap().last().unwrap(), &("revoke", Form::from([("token".into(), "REFRESH-3".into()), ("token_type_hint".into(), "refresh_token".into()), ("client_id".into(), "app-7".into())])));
        assert_eq!(g.status(), json!({ "on": false, "email": null, "known": true, "told": false, "busy": false, "problem": null }));
        // the next one goes with the id OpenAI gave
        let asked = sign_in(&g, &o, json!({}), &[]).await;
        assert_eq!((asked["client_id"].as_str(), asked.contains_key("agent_name_hint"), g.status()["on"].clone()), ("app-7", false, json!(true)));
    }

    /// Each renewal uses up the key before it: the owner leaving the page or signing out meanwhile mustn't lose or keep the new one.
    #[tokio::test]
    async fn a_renewal_under_way() {
        let (url, o) = openai().await;
        let (g, file) = gpt(&url);
        let asked = sign_in(&g, &o, json!({}), &NEW).await;
        assert!(!asked.contains_key("id_token_hint"));
        o.slow.store(300, Ordering::SeqCst);
        g.keep(|k| k.until = 0);
        assert!(timeout(Duration::from_millis(100), g.ask("x")).await.is_err(), "the page is closed");
        tokio::time::sleep(Duration::from_millis(600)).await;
        let again = Gpt::at(&url, &format!("{url}/v1"), file.0.clone());
        assert_eq!((again.kept().refresh.as_deref(), o.asked.lock().unwrap().len()), (Some("REFRESH-2"), 0));

        g.keep(|k| k.until = 0);
        let (answer, ()) = tokio::join!(g.ask("x"), async {
            tokio::time::sleep(Duration::from_millis(100)).await;
            g.sign_out().await;
        });
        assert_eq!(answer.unwrap_err().words, "Continue with ChatGPT first.");
        assert_eq!((g.status()["on"].clone(), o.asked.lock().unwrap().len()), (json!(false), 0));
        let ended: Vec<String> = o.forms.lock().unwrap().iter().filter(|f| f.0 == "revoke").map(|f| f.1["token"].clone()).collect();
        assert_eq!(ended, ["REFRESH-2", "REFRESH-3"]);
    }

    /// Signed out stays signed out, also when the disk won't take it.
    #[tokio::test]
    async fn signed_out_for_good() {
        let (url, o) = openai().await;
        let (g, file) = gpt(&url);
        sign_in(&g, &o, json!({}), &NEW).await;
        std::fs::create_dir(file.0.with_extension("tmp")).unwrap(); // nothing can be written there now
        g.sign_out().await;
        std::fs::remove_dir(file.0.with_extension("tmp")).unwrap();
        assert_eq!(Gpt::at(&url, &format!("{url}/v1"), file.0.clone()).status()["on"], false);
    }

    #[tokio::test]
    async fn keeps_nothing_that_fails_its_checks() {
        for (claims, why) in [
            (json!({ "nonce": "another" }), UNFIT),
            (json!({ "aud": "another-app" }), UNFIT),
            (json!({ "iss": "https://evil.example" }), UNFIT),
            (json!({ "exp": now() / 1000 - 400 }), UNFIT),
        ] {
            let (url, o) = openai().await;
            let (g, _file) = gpt(&url);
            sign_in(&g, &o, claims.clone(), &NEW).await;
            assert_eq!((g.status()["on"].clone(), g.status()["problem"]["words"].clone()), (json!(false), json!(why)), "{claims}");
            assert_eq!(o.forms.lock().unwrap().last().unwrap().0, "revoke", "{claims}");
        }
        let (url, o) = openai().await;
        let (g, _file) = gpt(&url);
        let problem = |g: &Gpt| g.status()["problem"]["words"].as_str().unwrap_or("").to_string();
        *o.scope.lock().unwrap() = "openid email".into();
        sign_in(&g, &o, json!({}), &NEW).await;
        assert!(problem(&g).contains("wasn’t allowed") && g.status()["on"] == false);
        *o.scope.lock().unwrap() = FULL.into();
        assert_eq!(sign_in(&g, &o, json!({ "sub": "u2" }), &[]).await["prompt"], "consent");
        assert!(problem(&g).contains("another ChatGPT account"), "{}", problem(&g));
        sign_in(&g, &o, json!({}), &[("error", "access_denied")]).await;
        assert!(problem(&g).contains("wasn’t allowed"));
        sign_in(&g, &o, json!({}), &[("client_id", "app-8")]).await;
        assert!(problem(&g).contains("didn’t fit"));
        sign_in(&g, &o, json!({ "error": "invalid_grant" }), &[]).await;
        assert!(problem(&g).contains("once more") && g.status()["on"] == false);
        // stopped while the page is open
        g.start(false).await.unwrap();
        assert_eq!(g.status()["busy"], true);
        assert!(g.start(false).await.is_err(), "one at a time");
        g.stop();
        for _ in 0..40 {
            tokio::time::sleep(Duration::from_millis(25)).await;
            if problem(&g) == "Sign-in stopped." {
                return;
            }
        }
        panic!("{}", problem(&g));
    }

    #[tokio::test]
    async fn says_what_went_wrong() {
        let (url, o) = openai().await;
        let (g, _file) = gpt(&url);
        sign_in(&g, &o, json!({}), &NEW).await;
        for (status, body, words, usage) in [
            (429, r#"{"error":{"code":"subscription_sharing_usage_limit_exceeded","message":"secret ACCESS-1"}}"#, "Usage limit reached", true),
            (403, r#"{"error":{"code":"subscription_sharing_user_not_eligible"}}"#, "OpenAI names Go, Plus, Pro and Business", false),
            (503, "<html>", "isn’t answering", false),
            (400, r#"{"error":{"code":"bad thing <script>"}}"#, "ChatGPT couldn’t answer.", false),
            (200, "data: {\"type\":\"response.output_text.delta\",\"delta\":\"half\"}\n\n", "cut off", false),
            (200, "data: {\"type\":\"response.failed\",\"response\":{\"error\":{\"code\":\"server_error\"}}}\n\n", "(server_error)", false),
            (401, "{}", "didn’t accept the sign-in", false),
        ] {
            *o.says.lock().unwrap() = vec![(status, body.into())];
            let p = g.ask("x").await.unwrap_err();
            assert!(p.words.contains(words) && p.usage == usage && !p.words.contains("ACCESS"), "{status} {p:?}");
        }
        *o.claims.lock().unwrap() = json!({ "error": "refresh_token_reused" });
        g.keep(|k| k.until = 0);
        assert!(g.ask("x").await.unwrap_err().words.contains("has ended"));
        assert_eq!(g.status()["on"], false);
        let n = o.asked.lock().unwrap().len();
        assert!(g.ask(&"x".repeat(MAX_TEXT + 1)).await.is_err());
        assert_eq!(o.asked.lock().unwrap().len(), n, "nothing was sent");
    }
}
