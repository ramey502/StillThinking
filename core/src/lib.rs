use aes_gcm::{aead::Aead, Aes256Gcm, KeyInit};
use base64::{engine::general_purpose::STANDARD as B64, Engine};
use p256::ecdsa::{
    signature::{Signer, Verifier},
    Signature, SigningKey, VerifyingKey,
};
use rand::{rngs::OsRng, RngCore};
use rusqlite::{params, Connection, OptionalExtension};
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::{
    collections::HashMap,
    path::Path,
    time::{Duration, Instant},
};

#[cfg(unix)]
mod desktop;

type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;
fn random<const N: usize>() -> [u8; N] {
    let mut b = [0; N];
    OsRng.fill_bytes(&mut b);
    b
}
fn field<'a>(v: &'a Value, key: &str) -> Result<&'a str> {
    v[key].as_str().ok_or_else(|| "invalid".into())
}
fn now() -> i64 {
    std::time::UNIX_EPOCH
        .elapsed()
        .unwrap_or_default()
        .as_secs() as i64
}
fn valid_id(id: &str) -> bool {
    (1..=128).contains(&id.len())
        && id
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b"-_.".contains(&b))
}
const WEB: [&str; 9] = [
    "deepseek", "doubao", "chatgpt", "claude", "zhipu", "kimi", "qianwen", "yuanbao", "zai",
];
fn browser(s: &str) -> bool {
    WEB.contains(&s)
}
const SUBMISSIONS: [&str; 3] = ["codex", "workbuddy", "deepseek-harness"];
fn native(id: &str) -> bool {
    id.strip_prefix("mac-").is_some_and(browser)
}
fn reflection(v: &Value) -> Result<Value> {
    let kind = field(v, "kind")?;
    let note = field(v, "note")?.trim();
    if !matches!(
        kind,
        "unmarked" | "proposed" | "checked" | "delegated" | "revisit"
    ) || note.chars().count() > 4000
    {
        return Err("invalid reflection".into());
    }
    Ok(json!({"kind":kind,"note":note}))
}
fn record(v: &Value) -> Result<Value> {
    let source = field(v, "source")?;
    let text = field(v, "text")?.trim();
    let id = field(v, "id")?;
    if (!browser(source)
        && !native(source)
        && !SUBMISSIONS.contains(&source)
        && source != "journal")
        || !valid_id(id)
        || text.is_empty()
        || text.chars().count() > 20000
        || v["role"] != "user"
    {
        return Err("invalid record".into());
    }
    let time = chrono::DateTime::parse_from_rfc3339(field(v, "time")?)?
        .to_utc()
        .to_rfc3339_opts(chrono::SecondsFormat::Millis, true);
    let mut result = json!({"source":source,"id":id,"text":text,"time":time,"role":"user"});
    if source == "codex" {
        if let Some(group) = v["conversation"].as_str().filter(|s| {
            s.len() == 64
                && s.bytes()
                    .all(|b| b.is_ascii_hexdigit() && !b.is_ascii_uppercase())
        }) {
            result["conversation"] = json!(group);
        }
    }
    if !v["reflection"].is_null() {
        result["reflection"] = reflection(&v["reflection"])?;
    }
    Ok(result)
}

struct Pending {
    details: Value,
    start: Instant,
}
pub struct Vault {
    db: Connection,
    signing: SigningKey,
    conversation_key: [u8; 32],
    pending: Option<Pending>,
    revision: u64,
    // One receipt per source, held in memory only. Its ID is for the native UI.
    receipts: HashMap<String, (String, i64)>,
    challenges: HashMap<String, Instant>,
}
impl Vault {
    pub fn open(path: &Path, key: &[u8; 32]) -> Result<Self> {
        let db = Connection::open(path)?;
        db.execute_batch(&format!("PRAGMA key=\"x'{}'\";", hex::encode(key)))?;
        let _: String = db.query_row("PRAGMA cipher_version", [], |r| r.get(0))?;
        db.execute_batch("PRAGMA temp_store=MEMORY; PRAGMA secure_delete=ON;
 CREATE TABLE IF NOT EXISTS config(name TEXT PRIMARY KEY, value TEXT NOT NULL);
 CREATE TABLE IF NOT EXISTS devices(pk TEXT PRIMARY KEY, grant_id TEXT NOT NULL, scope TEXT NOT NULL, last INTEGER);
 CREATE TABLE IF NOT EXISTS entries(source TEXT,id TEXT,body TEXT,PRIMARY KEY(source,id));
 INSERT OR IGNORE INTO config VALUES('paused','0'),('codex','0'),('workbuddy','0'),('deepseek-harness','0'),('identity',hex(randomblob(32))),('conversation_key',hex(randomblob(32)));")?;
        let seed: String =
            db.query_row("SELECT value FROM config WHERE name='identity'", [], |r| {
                r.get(0)
            })?;
        let local: String = db.query_row(
            "SELECT value FROM config WHERE name='conversation_key'",
            [],
            |row| row.get(0),
        )?;
        let conversation_key = hex::decode(local)?.try_into().map_err(|_| "invalid key")?;
        let signing = SigningKey::from_slice(&hex::decode(seed)?)?;
        Ok(Self {
            db,
            signing,
            conversation_key,
            pending: None,
            revision: 1,
            receipts: HashMap::new(),
            challenges: HashMap::new(),
        })
    }
    fn blocked(&self) -> Result<Vec<String>> {
        let mut q = self
            .db
            .prepare("SELECT name FROM config WHERE value='1' AND name LIKE 'off:%'")?;
        let mut ids = vec![];
        for name in q.query_map([], |row| row.get::<_, String>(0))? {
            ids.push(name?[4..].to_owned());
        }
        Ok(ids)
    }
    fn flag(&self, name: &str) -> Result<bool> {
        Ok(self
            .db
            .query_row("SELECT value='1' FROM config WHERE name=?", [name], |r| {
                r.get(0)
            })?)
    }
    fn insert(&mut self, values: &[Value]) -> Result<usize> {
        let tx = self.db.transaction()?;
        let mut n = 0;
        for value in values {
            let v = record(value)?;
            n += tx.execute(
                "INSERT OR IGNORE INTO entries VALUES(?,?,?)",
                params![field(&v, "source")?, field(&v, "id")?, v.to_string()],
            )?;
        }
        tx.commit()?;
        if n > 0 {
            self.revision += 1
        }
        Ok(n)
    }
    fn receive(&mut self, item: &Value) -> Result<()> {
        let source = field(item, "source")?;
        let id = field(item, "id")?;
        if self.insert(std::slice::from_ref(item))? == 1 {
            self.receipts
                .insert(source.to_owned(), (id.to_owned(), now()));
        }
        Ok(())
    }
    fn all(&self) -> Result<Vec<Value>> {
        let mut q = self
            .db
            .prepare("SELECT body FROM entries WHERE body IS NOT NULL ORDER BY rowid")?;
        let mut items = vec![];
        for row in q.query_map([], |row| row.get::<_, String>(0))? {
            items.push(serde_json::from_str(&row?)?)
        }
        Ok(items)
    }
    fn expire(&mut self) {
        if self
            .pending
            .as_ref()
            .is_some_and(|p| p.start.elapsed() > Duration::from_secs(90))
        {
            self.pending = None;
        }
        self.challenges
            .retain(|_, t| t.elapsed() < Duration::from_secs(20));
    }
    /// Trusted in-process UI only. Never dispatch IPC messages here.
    pub fn admin(&mut self, v: &Value) -> Result<Value> {
        self.expire();
        match field(v, "op")? {
            "tick" => {
                return Ok(
                    json!({"version":self.revision,"pending":self.pending.as_ref().map(|p|&p.details)}),
                )
            }
            "state" => {
                let mut q = self
                    .db
                    .prepare("SELECT pk,scope,last FROM devices ORDER BY last DESC")?;
                let mut devices = vec![];
                for d in q.query_map([], |r| {
                    Ok((
                        r.get::<_, String>(0)?,
                        r.get::<_, String>(1)?,
                        r.get::<_, i64>(2)?,
                    ))
                })? {
                    let (pk, scope, last) = d?;
                    devices.push(
                        json!({"pk":pk,"scope":serde_json::from_str::<Value>(&scope)?,"last":last}),
                    );
                }
                return Ok(
                    json!({"paused":self.flag("paused")?,"codex":self.flag("codex")?,"workbuddy":self.flag("workbuddy")?,"harness":self.flag("deepseek-harness")?,"entries":self.all()?,"receipts":self.receipts,"devices":devices,"blocked":self.blocked()?,"version":self.revision}),
                );
            }
            "answer" => {
                let p = &self.pending.as_ref().ok_or("expired")?.details;
                if field(p, "request")? != field(v, "request")? {
                    return Err("expired".into());
                }
                if v["allow"] == true {
                    self.db.execute(
                        "INSERT OR REPLACE INTO devices VALUES(?,?,?,?)",
                        params![
                            field(p, "pk")?,
                            field(p, "request")?,
                            p["scope"].to_string(),
                            now()
                        ],
                    )?;
                }
                self.pending = None;
            }
            "revoke" => {
                self.db
                    .execute("DELETE FROM devices WHERE pk=?", [field(v, "pk")?])?;
                if self
                    .pending
                    .as_ref()
                    .is_some_and(|p| p.details["pk"] == v["pk"])
                {
                    self.pending = None;
                }
            }
            "journal" => {
                let item = json!({"source":"journal","id":hex::encode(random::<16>()),"role":"user",
                    "time":field(v,"time")?,"text":field(v,"text")?,
                    "reflection":reflection(&v["reflection"])?});
                self.insert(&[item])?;
            }
            "reflect" => {
                let source = field(v, "source")?;
                let id = field(v, "id")?;
                let body: String = self.db.query_row(
                    "SELECT body FROM entries WHERE source=? AND id=? AND body IS NOT NULL",
                    params![source, id],
                    |r| r.get(0),
                )?;
                let mut item: Value = serde_json::from_str(&body)?;
                item["reflection"] = reflection(&v["reflection"])?;
                self.db.execute(
                    "UPDATE entries SET body=? WHERE source=? AND id=?",
                    params![item.to_string(), source, id],
                )?;
            }
            "native" => {
                let source = field(v, "source")?;
                if !native(source) || self.flag("paused")? || !self.flag(source)? {
                    return Err("disabled".into());
                }
                let time = chrono::DateTime::from_timestamp(now(), 0).ok_or("time")?;
                self.receive(&json!({"source":source,"id":hex::encode(random::<16>()),"role":"user","time":time.to_rfc3339(),"text":field(v,"text")?}))?;
            }
            "native-grant" => {
                let id = field(v, "source")?;
                if !native(id) {
                    return Err("source".into());
                }
                self.db.execute(
                    "INSERT OR REPLACE INTO config VALUES(?,?)",
                    params![id, if v["enabled"] == true { "1" } else { "0" }],
                )?;
            }
            "site" => {
                let id = field(v, "source")?;
                let enabled = v["enabled"].as_bool().ok_or("enabled")?;
                if !browser(id) {
                    return Err("source".into());
                }
                self.db.execute(
                    "INSERT OR REPLACE INTO config VALUES(?,?)",
                    params![format!("off:{id}"), if enabled { "0" } else { "1" }],
                )?;
            }
            "flag" => {
                let name = field(v, "name")?;
                if name != "paused" && !SUBMISSIONS.contains(&name) {
                    return Err("unknown".into());
                }
                self.db.execute(
                    "UPDATE config SET value=? WHERE name=?",
                    params![if v["on"] == true { "1" } else { "0" }, name],
                )?;
            }
            "delete" => {
                self.db.execute(
                    "UPDATE entries SET body=NULL WHERE source=? AND id=?",
                    params![field(v, "source")?, field(v, "id")?],
                )?;
                let source = field(v, "source")?;
                if self
                    .receipts
                    .get(source)
                    .is_some_and(|(id, _)| v["id"] == *id)
                {
                    self.receipts.remove(source);
                }
            }
            "import" => {
                let items: Vec<_> = v["entries"]
                    .as_array()
                    .ok_or("invalid")?
                    .iter()
                    .filter(|x| {
                        x["role"] == "user"
                            && x["source"]
                                .as_str()
                                .is_some_and(|s| browser(s) || s == "codex")
                    })
                    .cloned()
                    .map(|mut item| {
                        // A legacy plaintext import cannot declare its own Codex group.
                        if let Some(obj) = item.as_object_mut() {
                            obj.remove("conversation");
                        }
                        item
                    })
                    .collect();
                return Ok(json!({"count":self.insert(&items)?}));
            }
            "backup" => {
                let key = random::<32>();
                let nonce = random::<12>();
                let cipher = Aes256Gcm::new(&key.into());
                let data = cipher
                    .encrypt(
                        (&nonce).into(),
                        serde_json::to_vec(&self.all()?)?.as_slice(),
                    )
                    .map_err(|_| "encrypt")?;
                return Ok(
                    json!({"key":hex::encode(key),"archive":format!("StillThinking1.{}",B64.encode([nonce.as_slice(),&data].concat()))}),
                );
            }
            "restore" => {
                let archive = field(v, "archive")?;
                let raw = B64.decode(
                    archive
                        .strip_prefix("StillThinking1.")
                        .or_else(|| archive.strip_prefix("ZD1."))
                        .ok_or("format")?,
                )?;
                if raw.len() < 28 {
                    return Err("invalid".into());
                }
                let cipher = Aes256Gcm::new_from_slice(&hex::decode(field(v, "key")?)?)
                    .map_err(|_| "key")?;
                let decoded = cipher
                    .decrypt(raw[..12].into(), &raw[12..])
                    .map_err(|_| "decrypt")?;
                let items: Vec<Value> = serde_json::from_slice(&decoded)?;
                return Ok(json!({"count":self.insert(&items)?}));
            }
            _ => return Err("unknown".into()),
        }
        self.revision += 1;
        Ok(json!({"ok":true}))
    }
    pub fn submission(&mut self, source: &str, v: &Value) -> Result<Value> {
        if !SUBMISSIONS.contains(&source)
            || !self.flag(source)?
            || self.flag("paused")?
            || v["hook_event_name"] != "UserPromptSubmit"
            || !v["agent_id"].is_null()
            || !v["parent_agent_id"].is_null()
            || (!v["role"].is_null() && v["role"] != "user")
            || (source == "deepseek-harness"
                && (v["origin"] != "user"
                    || v["role"] != "user"
                    || field(v, "turn_id")?.is_empty()))
        {
            return Err("disabled".into());
        }
        let text = field(v, "prompt")?;
        let time = chrono::DateTime::from_timestamp(now(), 0).ok_or("time")?;
        let turn = v["turn_id"]
            .as_str()
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .unwrap_or_else(|| hex::encode(random::<16>()));
        let id = hex::encode(Sha256::digest(serde_json::to_vec(&json!([
            v["session_id"],
            turn,
            "user",
            text
        ]))?));
        let mut item =
            json!({"source":source,"text":text,"time":time.to_rfc3339(),"role":"user","id":id});
        if source == "codex" {
            if let Some(session) = v["session_id"].as_str().filter(|s| valid_id(s)) {
                // Original session IDs are never stored. Only an ongoing legacy thread
                // can be recognized when its next submission arrives.
                let old = self.session_tag(b"ownreason/codex/session/v1\0", session)?;
                let linked: bool = self.db.query_row(
                    "SELECT EXISTS(SELECT 1 FROM entries WHERE source='codex' AND body IS NOT NULL
                     AND json_extract(body,'$.conversation')=?1)",
                    [&old],
                    |r| r.get(0),
                )?;
                item["conversation"] = json!(if linked {
                    old
                } else {
                    self.session_tag(b"stillthinking/codex/session/v1\0", session)?
                });
            }
        }
        self.receive(&item)?;
        Ok(json!({"ok":true}))
    }
    fn session_tag(&self, domain: &[u8], session: &str) -> Result<String> {
        use hmac::{Hmac, Mac};
        let mut mac = <Hmac<Sha256> as Mac>::new_from_slice(&self.conversation_key)?;
        mac.update(domain);
        mac.update(session.as_bytes());
        Ok(hex::encode(mac.finalize().into_bytes()))
    }
    fn signed(&self, v: Value) -> Value {
        let msg = v.to_string();
        let sig: Signature = self.signing.sign(msg.as_bytes());
        json!({"body":msg,"signature":B64.encode(sig.to_bytes()),"server":B64.encode(self.signing.verifying_key().to_encoded_point(false))})
    }
    pub fn browser_request(&mut self, v: &Value) -> Result<Value> {
        self.expire();
        if v["op"] == "hello" {
            if self.challenges.len() >= 128 {
                return Err("busy".into());
            }
            let nonce = hex::encode(random::<24>());
            self.challenges.insert(nonce.clone(), Instant::now());
            return Ok(self.signed(json!({"nonce":nonce,"client":field(v,"client")?})));
        }
        let body = field(v, "body")?;
        let msg: Value = serde_json::from_str(body)?;
        let pk = field(&msg, "pk")?;
        let key = VerifyingKey::from_sec1_bytes(&B64.decode(pk)?)?;
        key.verify(
            body.as_bytes(),
            &Signature::from_slice(&B64.decode(field(v, "signature")?)?)?,
        )?;
        let nonce = field(&msg, "nonce")?;
        self.challenges.remove(nonce).ok_or("replay")?;
        let mut result = self.handle(pk, &msg)?;
        result["nonce"] = json!(nonce);
        Ok(self.signed(result))
    }
    fn handle(&mut self, pk: &str, msg: &Value) -> Result<Value> {
        let op = field(msg, "op")?;
        let grant = field(msg, "grant")?;
        if !valid_id(grant) {
            return Err("invalid".into());
        }
        if op == "pair" {
            if self.pending.is_some() {
                return Ok(json!({"status":"busy"}));
            }
            let scope: Vec<_> = WEB
                .into_iter()
                .filter(|s| msg["enabled"][*s] == true)
                .collect();
            if scope.is_empty() {
                return Err("scope".into());
            }
            let code = format!("{:06}", OsRng.next_u32() % 1000000);
            self.pending = Some(Pending {
                details: json!({"pk":pk,"scope":scope,"request":grant,"code":code}),
                start: Instant::now(),
            });
            return Ok(json!({"status":"pending","code":code}));
        }
        if self
            .pending
            .as_ref()
            .is_some_and(|p| p.details["pk"] == pk && p.details["request"] == grant)
        {
            return Ok(json!({"status":"pending"}));
        }
        let Some(scope) = self
            .db
            .query_row(
                "SELECT scope FROM devices WHERE pk=? AND grant_id=?",
                params![pk, grant],
                |r| r.get::<_, String>(0),
            )
            .optional()?
        else {
            return Ok(json!({"status":"revoked"}));
        };
        let sources: Vec<String> = serde_json::from_str(&scope)?;
        if op == "disconnect" {
            self.db.execute("DELETE FROM devices WHERE pk=?", [pk])?;
            self.revision += 1;
            return Ok(json!({"status":"revoked"}));
        }
        if self.flag("paused")? {
            return Ok(json!({"status":"paused"}));
        }
        let blocked = self.blocked()?;
        if op == "put" {
            let item = &msg["entry"];
            let source = field(item, "source")?;
            if !browser(source)
                || !item["reflection"].is_null()
                || blocked.iter().any(|s| s == source)
                || !sources.iter().any(|s| s == source)
            {
                return Ok(json!({"status":"denied"}));
            }
            if msg["delivery"] == "automatic" {
                self.receive(item)?;
            } else {
                // Explicit imports and older extensions have no delivery marker.
                self.insert(std::slice::from_ref(item))?;
            }
        } else if op != "status" {
            return Err("command".into());
        }
        self.db.execute(
            "UPDATE devices SET last=? WHERE pk=? AND last<?",
            params![now(), pk, now() - 60],
        )?;
        let enabled: serde_json::Map<String, Value> = WEB
            .into_iter()
            .map(|id| {
                (
                    id.to_owned(),
                    json!(sources.iter().any(|s| s == id) && !blocked.iter().any(|s| s == id)),
                )
            })
            .collect();
        Ok(json!({"status":"ready","enabled":enabled,"blocked":blocked}))
    }
}

#[cfg(test)]
mod tests;
