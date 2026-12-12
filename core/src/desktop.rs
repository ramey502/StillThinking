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
    let answer = if msg["connector"] == "codex" && msg["token"] == token {
        db.codex(&msg["event"])
    } else {
        db.browser_request(&msg)
    };
    drop(db);
    let data = serde_json::to_vec(&answer.unwrap_or_else(|_| json!({"error":"rejected"})))?;
    stream.write_all(&(data.len() as u32).to_le_bytes())?;
    stream.write_all(&data)?;
    Ok(())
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
pub unsafe extern "C" fn zd_call(raw: *const c_char) -> *mut c_char {
    let reply = std::panic::catch_unwind(|| {
        run(CStr::from_ptr(raw).to_bytes()).unwrap_or_else(|_| json!({"error":true}))
    })
    .unwrap_or_else(|_| json!({"error":true}));
    CString::new(reply.to_string()).unwrap().into_raw()
}
#[no_mangle]
pub unsafe extern "C" fn zd_free(raw: *mut c_char) {
    drop(CString::from_raw(raw));
}
