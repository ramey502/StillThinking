use serde_json::{json, Value};
use std::{
    env,
    io::{Read, Write},
    os::unix::net::UnixStream,
    path::PathBuf,
    time::Duration,
};
type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;
fn frame(r: &mut impl Read) -> Result<Vec<u8>> {
    let mut len = [0; 4];
    r.read_exact(&mut len)?;
    let n = u32::from_le_bytes(len) as usize;
    if n > 524288 {
        return Err("size".into());
    }
    let mut data = vec![0; n];
    r.read_exact(&mut data)?;
    Ok(data)
}
fn write_frame(w: &mut impl Write, bytes: &[u8]) -> Result<()> {
    w.write_all(&(bytes.len() as u32).to_le_bytes())?;
    w.write_all(bytes)?;
    w.flush()?;
    Ok(())
}
fn request(dir: &std::path::Path, bytes: &[u8]) -> Result<Vec<u8>> {
    let mut s = UnixStream::connect(dir.join("app.sock"))?;
    s.set_read_timeout(Some(Duration::from_secs(2)))?;
    s.set_write_timeout(Some(Duration::from_secs(2)))?;
    write_frame(&mut s, bytes)?;
    frame(&mut s)
}
fn run(hook: Option<&str>) -> Result<()> {
    let dir = PathBuf::from(env::var_os("HOME").ok_or("home")?)
        .join("Library/Application Support/StillThinking");
    if env::args().nth(1).as_deref() == Some("--connection-status") {
        let token = std::fs::read_to_string(dir.join("codex.token"))?;
        let msg = json!({"connector":"connection-status","token":token});
        let answer: Value = serde_json::from_slice(&request(&dir, &serde_json::to_vec(&msg)?)?)?;
        println!("{}", answer);
        return Ok(());
    }
    if let Some(source) = hook {
        let mut event: Value = serde_json::from_reader(std::io::stdin().take(512 * 1024))?;
        if event["hook_event_name"] != "UserPromptSubmit" {
            return Ok(());
        }
        // Do not forward workspace paths, transcripts or other hook metadata.
        event.as_object_mut().ok_or("event")?.retain(|k, _| {
            matches!(
                k.as_str(),
                "hook_event_name"
                    | "agent_id"
                    | "parent_agent_id"
                    | "role"
                    | "session_id"
                    | "turn_id"
                    | "prompt"
                    | "origin"
            )
        });
        let token = std::fs::read_to_string(dir.join("codex.token"))?;
        request(
            &dir,
            &serde_json::to_vec(&json!({"connector":source,"token":token,"event":event}))?,
        )?;
        return Ok(());
    }
    let origin = env::args().nth(1).ok_or("origin")?;
    if origin != "chrome-extension://cdeeigkfegjiipbcgdccgemcfbhbejop/"
        && option_env!("STILLTHINKING_DEV_ORIGIN") != Some(&origin)
    {
        return Err("origin".into());
    }
    while let Ok(data) = frame(&mut std::io::stdin()) {
        let v: Value = serde_json::from_slice(&data)?;
        if !v["connector"].is_null() {
            return Err("scope".into());
        }
        let result = request(&dir, &data).unwrap_or_else(|_| br#"{"error":"offline"}"#.to_vec());
        write_frame(&mut std::io::stdout(), &result)?;
    }
    Ok(())
}
fn main() {
    let hook = match env::args().nth(1).as_deref() {
        Some("--codex") => Some("codex"),
        Some("--workbuddy") => Some("workbuddy"),
        Some("--deepseek-harness") => Some("deepseek-harness"),
        _ => None,
    };
    if run(hook).is_err() && env::args().nth(1).as_deref() == Some("--connection-status") {
        eprintln!("StillThinking is offline or the journal is locked.");
        std::process::exit(1);
    }
    if hook.is_some() {
        println!("{{}}");
    }
}
