use super::*;
fn fresh() -> Vault {
    Vault::open(Path::new(":memory:"), &[9; 32]).unwrap()
}
fn entry() -> Value {
    json!({"source":"deepseek","role":"user","id":"demo","time":"2026-12-12T12:03:24Z","text":"test-only-sensitive-note"})
}
#[test]
fn backup_and_delete() {
    let mut a = fresh();
    let mut b = fresh();
    let import = json!({"op":"import","entries":[entry(),entry(),{"source":"doubao-voice","role":"user"},{"source":"codex","role":"assistant"}]});
    assert_eq!(a.admin(&import).unwrap()["count"], 1);
    let saved = a.admin(&json!({"op":"backup"})).unwrap();
    assert!(!saved.to_string().contains("test-only"));
    let mut restore = json!({"op":"restore","key":"00".repeat(32),"archive":saved["archive"]});
    assert!(b.admin(&restore).is_err());
    restore["key"] = saved["key"].clone();
    assert_eq!(b.admin(&restore).unwrap()["count"], 1);
    assert_eq!(a.all().unwrap(), b.all().unwrap());
    b.admin(&json!({"op":"delete","source":"deepseek","id":"demo"}))
        .unwrap();
    assert_eq!(b.admin(&restore).unwrap()["count"], 0);
    assert!(b.all().unwrap().is_empty());
}
#[test]
fn encrypted_file() {
    let path = std::env::temp_dir().join(hex::encode(random::<16>()));
    let mut a = Vault::open(&path, &[8; 32]).unwrap();
    a.insert(&[entry()]).unwrap();
    drop(a);
    assert!(!String::from_utf8_lossy(&std::fs::read(&path).unwrap()).contains("test-only"));
    assert!(Vault::open(&path, &[0; 32]).is_err());
    assert_eq!(
        Vault::open(&path, &[8; 32]).unwrap().all().unwrap().len(),
        1
    );
    std::fs::remove_file(path).unwrap();
}
#[test]
fn signature_replay_and_scope() {
    let mut a = fresh();
    let key = SigningKey::random(&mut OsRng);
    let pk = B64.encode(key.verifying_key().to_encoded_point(false));
    let hello = a
        .browser_request(&json!({"op":"hello","client":"1"}))
        .unwrap();
    let challenge: Value = serde_json::from_str(hello["body"].as_str().unwrap()).unwrap();
    let body=json!({"op":"pair","grant":"test","pk":pk,"nonce":challenge["nonce"],"enabled":{"deepseek":true}}).to_string();
    let sig: Signature = key.sign(body.as_bytes());
    let request = json!({"body":body,"signature":B64.encode(sig.to_bytes())});
    assert!(a.browser_request(&request).is_ok());
    assert!(a.browser_request(&request).is_err());
    assert!(a.browser_request(&json!({"op":"state"})).is_err());
    let mut put = json!({"grant":"test","op":"put","entry":entry()});
    assert_eq!(a.handle(&pk, &put).unwrap()["status"], "pending");
    assert!(a
        .admin(&json!({"op":"answer","allow":true,"request":"other"}))
        .is_err());
    a.admin(&json!({"op":"answer","allow":true,"request":"test"}))
        .unwrap();
    assert_eq!(a.handle("other", &put).unwrap()["status"], "revoked");
    for _ in 0..100 {
        assert_eq!(a.handle(&pk, &put).unwrap()["status"], "ready");
    }
    put["entry"]["id"] = json!("second");
    a.handle(&pk, &put).unwrap();
    assert_eq!(a.all().unwrap().len(), 2);
    put["entry"]["source"] = json!("doubao");
    assert_eq!(a.handle(&pk, &put).unwrap()["status"], "denied");
    a.admin(&json!({"op":"flag","name":"paused","on":true}))
        .unwrap();
    assert_eq!(a.handle(&pk, &put).unwrap()["status"], "paused");
    a.admin(&json!({"op":"revoke","pk":pk})).unwrap();
    assert_eq!(a.handle(&pk, &put).unwrap()["status"], "revoked");
}
#[test]
fn codex_is_prompt_only() {
    let mut a = fresh();
    let event = json!({"hook_event_name":"UserPromptSubmit","turn_id":"t","session_id":"s","prompt":"check"});
    assert!(a.submission("codex", &event).is_err());
    a.admin(&json!({"op":"flag","name":"codex","on":true}))
        .unwrap();
    a.submission("codex", &event).unwrap();
    a.submission("codex", &event).unwrap();
    assert!(a
        .submission(
            "codex",
            &json!({"hook_event_name":"Stop","prompt":"ignore"})
        )
        .is_err());
    assert_eq!(a.all().unwrap().len(), 1);
}
#[test]
fn native_and_browser_permissions_are_independent() {
    let mut a = fresh();
    let message = json!({"op":"native","source":"mac-chatgpt","text":"hello"});
    assert!(a.admin(&message).is_err());
    assert!(a
        .admin(&json!({"op":"native-grant","source":"mac-anything","enabled":true}))
        .is_err());
    a.admin(&json!({"op":"native-grant","source":"mac-chatgpt","enabled":true}))
        .unwrap();
    a.admin(&message).unwrap();
    assert!(a
        .admin(&json!({"op":"native","source":"mac-claude","text":"not selected"}))
        .is_err());
    assert_eq!(a.all().unwrap().len(), 1);
    assert!(a.browser_request(&message).is_err());
    a.admin(&json!({"op":"flag","name":"paused","on":true}))
        .unwrap();
    assert!(a.admin(&message).is_err());
    a.admin(&json!({"op":"flag","name":"paused","on":false}))
        .unwrap();
    a.admin(&json!({"op":"native-grant","source":"mac-chatgpt","enabled":false}))
        .unwrap();
    assert!(a.admin(&message).is_err());
}

#[test]
fn personal_journal_works_without_connectors_and_keeps_original_words() {
    let mut db = fresh();
    db.admin(&json!({"op":"flag","name":"paused","on":true}))
        .unwrap();
    let event = json!({"op":"journal","text":"先确认范围","time":"2026-12-12T10:00:00+08:00","reflection":{"kind":"proposed","note":"预算有限"}});
    db.admin(&event).unwrap();
    let row = db.all().unwrap().pop().unwrap();
    assert_eq!(row["source"], "journal");
    assert_eq!(row["time"], "2026-12-12T02:00:00.000Z");
    let mut edit = json!({"op":"reflect","source":"journal","id":row["id"],"reflection":{"kind":"checked","note":"看过报价"}});
    db.admin(&edit).unwrap();
    edit["reflection"]["kind"] = json!("fake_score");
    assert!(db.admin(&edit).is_err());
    let after = db.all().unwrap().pop().unwrap();
    assert_eq!(after["text"], row["text"]);
    assert_eq!(after["reflection"]["note"], "看过报价");
    let mut restored = fresh();
    let mut backup = db.admin(&json!({"op":"backup"})).unwrap();
    backup["op"] = json!("restore");
    restored.admin(&backup).unwrap();
    assert_eq!(restored.all().unwrap(), db.all().unwrap());
    db.admin(&json!({"op":"delete","id":row["id"],"source":"journal"}))
        .unwrap();
    assert!(db.all().unwrap().is_empty());
    assert!(db.admin(&edit).is_err());
}

#[test]
fn desktop_submissions_are_isolated_and_restorable() {
    let mut a = fresh();
    let event = json!({"hook_event_name":"UserPromptSubmit","prompt":"hello","turn_id":"abc","origin":"user","role":"user"});
    for source in ["workbuddy", "deepseek-harness"] {
        assert!(a.submission(source, &event).is_err());
        assert!(a
            .admin(&json!({"op":"site","source":source,"enabled":true}))
            .is_err());
        a.admin(&json!({"op":"flag","name":source,"on":true}))
            .unwrap();
        for (k, v) in [
            ("hook_event_name", "Stop"),
            ("role", "assistant"),
            ("agent_id", "child"),
            ("parent_agent_id", "other"),
            ("prompt", " "),
        ] {
            let mut invalid = event.clone();
            invalid[k] = json!(v);
            assert!(a.submission(source, &invalid).is_err());
        }
        a.submission(source, &event).unwrap();
        a.submission(source, &event).unwrap();
        a.admin(&json!({"op":"flag","name":"paused","on":true}))
            .unwrap();
        assert!(a.submission(source, &event).is_err());
        a.admin(&json!({"op":"flag","name":"paused","on":false}))
            .unwrap();
    }
    assert!(a.submission("codex", &event).is_err());
    let mut injected = event.clone();
    injected["origin"] = json!("agent-message");
    assert!(a.submission("deepseek-harness", &injected).is_err());
    let mut b = fresh();
    let mut backup = a.admin(&json!({"op":"backup"})).unwrap();
    backup["op"] = json!("restore");
    assert_eq!(b.admin(&backup).unwrap()["count"], 2);
    assert_eq!(b.admin(&json!({"op":"state"})).unwrap()["workbuddy"], false);
    assert_eq!(b.admin(&json!({"op":"state"})).unwrap()["harness"], false);
    assert!(a.submission("deepseek", &event).is_err());
}

#[test]
fn receipt_only_after_new_automatic_insert() {
    let mut db = fresh();
    let mut msg = entry();
    db.admin(&json!({"op":"import","entries":[msg]})).unwrap();
    assert!(db.receipts.is_empty());
    db.receive(&msg).unwrap();
    assert!(db.receipts.is_empty());
    msg["id"] = json!("real");
    db.receive(&msg).unwrap();
    assert_eq!(db.receipts["deepseek"].0, "real");
    let at = db.receipts["deepseek"].1;
    assert!(at > 0);
    db.receipts.get_mut("deepseek").unwrap().1 = at - 30;
    db.receive(&msg).unwrap();
    assert_eq!(db.receipts["deepseek"].1, at - 30);
    let mut invalid = msg.clone();
    invalid["role"] = json!("assistant");
    assert!(db.receive(&invalid).is_err());
    assert_eq!(db.receipts["deepseek"].1, at - 30);
    let saved = db.admin(&json!({"op":"backup"})).unwrap();
    let mut restored = fresh();
    restored
        .admin(&json!({"op":"restore","archive":saved["archive"],"key":saved["key"]}))
        .unwrap();
    assert!(restored.receipts.is_empty());
    db.admin(&json!({"op":"delete","source":"deepseek","id":"demo"}))
        .unwrap();
    assert!(!db.receipts.is_empty());
    db.admin(&json!({"op":"delete","source":"deepseek","id":"real"}))
        .unwrap();
    db.receive(&msg).unwrap();
    assert!(db.receipts.is_empty());
}

#[test]
fn codex_conversation_is_local_and_only_for_verified_submissions() {
    let path = std::env::temp_dir().join(hex::encode(random::<16>()));
    let mut db = Vault::open(&path, &[7; 32]).unwrap();
    let make = |session: &str, turn: &str| {
        json!({"hook_event_name":"UserPromptSubmit",
        "session_id":session,"turn_id":turn,"prompt":"same input","assistant":"private output"})
    };
    let enable = json!({"op":"flag","name":"codex","on":true});
    db.admin(&enable).unwrap();
    let first = make("project-private-1", "first");
    db.submission("codex", &first).unwrap();
    db.submission("codex", &first).unwrap();
    drop(db);
    let mut db = Vault::open(&path, &[7; 32]).unwrap();
    db.submission("codex", &make("project-private-2", "second"))
        .unwrap();
    db.submission("codex", &make("project-private-1", "third"))
        .unwrap();
    db.submission("codex", &make("", "empty")).unwrap();
    db.submission("codex", &make("/not/an/id", "invalid"))
        .unwrap();
    let mut reply = make("project-private-1", "fourth");
    reply["role"] = json!("assistant");
    assert!(db.submission("codex", &reply).is_err());
    let rows = db.all().unwrap();
    assert_eq!(rows.len(), 5);
    let group = &rows[0]["conversation"];
    assert_eq!(group.as_str().unwrap().len(), 64);
    assert_eq!(*group, rows[2]["conversation"]);
    assert_ne!(*group, rows[1]["conversation"]);
    assert!(rows[3]["conversation"].is_null() && rows[4]["conversation"].is_null());
    for secret in ["project-private", "private output", "/not/an/id"] {
        assert!(!json!(rows).to_string().contains(secret));
    }
    let mut isolated = fresh();
    isolated.admin(&enable).unwrap();
    isolated.submission("codex", &first).unwrap();
    assert_ne!(*group, isolated.all().unwrap()[0]["conversation"]);
    let mut forged = rows[0].clone();
    forged["id"] = json!("legacy");
    db.admin(&json!({"op":"import","entries":[forged]}))
        .unwrap();
    assert!(db.all().unwrap().last().unwrap()["conversation"].is_null());
    let saved = db.admin(&json!({"op":"backup"})).unwrap();
    let mut restored = fresh();
    restored
        .admin(&json!({"op":"restore","archive":saved["archive"],"key":saved["key"]}))
        .unwrap();
    assert_eq!(db.all().unwrap(), restored.all().unwrap());
    drop(db);
    std::fs::remove_file(path).unwrap();
}

#[test]
fn upgrades_keep_legacy_groups_and_restore_old_archives() {
    let mut db = fresh();
    db.admin(&json!({"op":"flag","name":"codex","on":true}))
        .unwrap();
    let tag = db
        .session_tag(b"ownreason/codex/session/v1\0", "old-session")
        .unwrap();
    let mut old = entry();
    old["source"] = json!("codex");
    old["conversation"] = json!(tag);
    db.insert(&[old]).unwrap();
    for session in ["old-session", "new-session"] {
        db.submission(
            "codex",
            &json!({"hook_event_name":"UserPromptSubmit","prompt":"next","session_id":session}),
        )
        .unwrap();
    }
    let rows = db.all().unwrap();
    assert_eq!(rows[1]["conversation"], tag);
    assert_eq!(
        rows[2]["conversation"],
        db.session_tag(b"stillthinking/codex/session/v1\0", "new-session")
            .unwrap()
    );
    let mut backup = db.admin(&json!({"op":"backup"})).unwrap();
    backup["op"] = json!("restore");
    let archive = backup["archive"]
        .as_str()
        .unwrap()
        .strip_prefix("StillThinking1.")
        .unwrap();
    backup["archive"] = json!(format!("ZD1.{archive}"));
    let mut restored = fresh();
    restored.admin(&backup).unwrap();
    assert_eq!(restored.all().unwrap(), rows);
}
