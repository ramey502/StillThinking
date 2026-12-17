//! Only the linked native UI can call the administrative API. Socket clients
//! have a separate, narrowly scoped entry point.
use super::*;
use std::{
    ffi::{c_char, CStr, CString},
    io::{Read, Write},
    os::unix::net::{UnixListener, UnixStream},
    sync::{Arc, Mutex, OnceLock},
};
static STORE: OnceLock<Arc<Mutex<Vault>>> = OnceLock::new();

// Local connector diagnostics never return prompts, profile IDs or keys.
fn connection_status(db: &Vault) -> Result<Value> {
    let mut q = db.db.prepare("SELECT scope FROM devices")?;
    let mut scopes = Vec::new();
    for row in q.query_map([], |r| r.get::<_, String>(0))? {
        scopes.push(serde_json::from_str::<Vec<String>>(&row?)?);
    }
    let mut sources = json!({});
    for name in SUBMISSIONS {
        sources[name] = json!(db.flag(name)?);
    }
    // These aggregates let the owner verify that the hook supplies a usable
    // session ID without revealing any text, tags, turn IDs or individual sizes.
    let (linked, multi_turn): (i64, i64) = db.db.query_row(
        "SELECT coalesce(sum(n),0),count(CASE WHEN n >= 2 THEN 1 END)
         FROM (SELECT count(*) n FROM entries
               WHERE source='codex' AND body IS NOT NULL
                 AND json_type(body,'$.conversation')='text'
               GROUP BY json_extract(body,'$.conversation'))",
        [],
        |row| Ok((row.get(0)?, row.get(1)?)),
    )?;
    let mut counts = json!({});
    let mut received = json!({});
    for (name, (_, at)) in &db.receipts {
        if browser(name) || SUBMISSIONS.contains(&name.as_str()) {
            received[name] = json!(at);
        }
    }
    let mut rows = db
        .db
        .prepare("SELECT source, count(*) FROM entries WHERE body IS NOT NULL GROUP BY source")?;
    for row in rows.query_map([], |r| Ok((r.get::<_, String>(0)?, r.get::<_, i64>(1)?)))? {
        let (name, count) = row?;
        if browser(&name) || SUBMISSIONS.contains(&name.as_str()) {
            counts[name] = json!(count);
        }
    }
    Ok(
        json!({"paused":db.flag("paused")?,"switches":sources,"pairedSites":scopes,"blocked":db.blocked()?,"recordCounts":counts,"lastReceivedAt":received,"codexGrouping":{"linked":linked,"multiTurn":multi_turn}}),
    )
}

fn serve(stream: &mut UnixStream, vault: &Mutex<Vault>, token: &str) -> Result<()> {
    stream.set_read_timeout(Some(Duration::from_secs(3)))?;
    stream.set_write_timeout(Some(Duration::from_secs(3)))?;
    let mut len = [0; 4];
    stream.read_exact(&mut len)?;
    let n = u32::from_le_bytes(len) as usize;
    if n > 512 * 1024 {
        return Err("size".into());
    }
    let mut bytes = vec![0; n];
    stream.read_exact(&mut bytes)?;
    let msg: Value = serde_json::from_slice(&bytes)?;
    let mut db = vault.lock().map_err(|_| "lock")?;
    let answer = if let Some(source) = msg["connector"].as_str() {
        if msg["token"] != token {
            return Err("invalid connector token".into());
        }
        if source == "connection-status" {
            connection_status(&db)
        } else {
            db.submission(source, &msg["event"])
        }
    } else {
        db.browser_request(&msg)
    };
    drop(db);
    let data = serde_json::to_vec(&answer.unwrap_or_else(|_| json!({"error":"rejected"})))?;
    stream.write_all(&(data.len() as u32).to_le_bytes())?;
    stream.write_all(&data)?;
    Ok(())
}
// Migration preflight is accessible only through the in-process API.
// Never create a missing journal or run schema upgrades before moving it.
fn check_library(value: &Value) -> Result<Value> {
    let dir = Path::new(field(value, "dir")?);
    match UnixStream::connect(dir.join("app.sock")) {
        Err(e)
            if matches!(
                e.kind(),
                std::io::ErrorKind::NotFound | std::io::ErrorKind::ConnectionRefused
            ) =>
        {
            ()
        }
        _ => return Err("running".into()),
    }
    let key: [u8; 32] = hex::decode(field(value, "key")?)?
        .try_into()
        .map_err(|_| "key")?;
    let db = Connection::open_with_flags(
        dir.join("journal.sqlite"),
        rusqlite::OpenFlags::SQLITE_OPEN_READ_ONLY,
    )?;
    db.execute_batch(&format!(
        "PRAGMA key=\"x'{}'\"; PRAGMA temp_store=MEMORY;",
        hex::encode(key)
    ))?;
    let _: String = db.query_row("PRAGMA cipher_version", [], |r| r.get(0))?;
    let check: String = db.query_row("PRAGMA integrity_check", [], |r| r.get(0))?;
    if check != "ok" {
        return Err("integrity".into());
    }
    let records: i64 = db.query_row("SELECT count(body) FROM entries", [], |r| r.get(0))?;
    Ok(json!({"records":records}))
}
fn start(value: &Value) -> Result<Value> {
    if STORE.get().is_some() {
        return Err("started".into());
    }
    let dir = Path::new(field(value, "dir")?);
    let socket = dir.join("app.sock");
    if UnixStream::connect(&socket).is_ok() {
        return Err("running".into());
    }
    if socket.exists() {
        std::fs::remove_file(&socket)?;
    }
    let server = UnixListener::bind(socket)?;
    let key: [u8; 32] = hex::decode(field(value, "key")?)?
        .try_into()
        .map_err(|_| "key")?;
    let db = Arc::new(Mutex::new(Vault::open(&dir.join("journal.sqlite"), &key)?));
    let token = hex::encode(random::<32>());
    std::fs::write(dir.join("codex.token"), &token)?;
    STORE.set(db.clone()).map_err(|_| "running")?;
    std::thread::spawn(move || {
        for mut stream in server.incoming().flatten() {
            let _ = serve(&mut stream, &db, &token);
        }
    });
    Ok(json!({"ok":true}))
}
fn run(data: &[u8]) -> Result<Value> {
    let v: Value = serde_json::from_slice(data)?;
    if v["op"] == "check-library" {
        return check_library(&v);
    }
    if v["op"] == "start" {
        return start(&v);
    }
    STORE
        .get()
        .ok_or("offline")?
        .lock()
        .map_err(|_| "lock")?
        .admin(&v)
}
#[no_mangle]
pub unsafe extern "C" fn stillthinking_call(raw: *const c_char) -> *mut c_char {
    let reply = std::panic::catch_unwind(|| {
        run(CStr::from_ptr(raw).to_bytes()).unwrap_or_else(|_| json!({"error":true}))
    })
    .unwrap_or_else(|_| json!({"error":true}));
    CString::new(reply.to_string()).unwrap().into_raw()
}
#[no_mangle]
pub unsafe extern "C" fn stillthinking_free(raw: *mut c_char) {
    drop(CString::from_raw(raw));
}
