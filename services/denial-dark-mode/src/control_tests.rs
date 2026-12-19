//! Against a settings server on a real Unix socket that speaks the control
//! protocol's three settings methods, with a configurable number of writes
//! it refuses as stale.

use super::*;
use crate::test_support::TempDir;
use std::os::unix::net::UnixListener;
use std::sync::{Arc, Mutex};
use std::thread;

#[derive(Default)]
struct Server {
    revision: u64,
    document: Value,
    /// Writes to refuse with `conflict` before one is accepted.
    conflicts: usize,
    applies: usize,
}

fn serve(state: Arc<Mutex<Server>>) -> (TempDir, Control) {
    let dir = TempDir::new();
    let path = dir.path().join("control.sock");
    let listener = UnixListener::bind(&path).unwrap();
    thread::spawn(move || {
        for stream in listener.incoming() {
            let Ok(stream) = stream else { return };
            let state = state.clone();
            thread::spawn(move || answer(stream, &state));
        }
    });
    (dir, Control::new(path))
}

fn answer(mut stream: UnixStream, state: &Mutex<Server>) {
    let mut line = String::new();
    BufReader::new(stream.try_clone().unwrap())
        .read_line(&mut line)
        .unwrap();
    let request: Value = serde_json::from_str(&line).unwrap();
    let snapshot = |s: &Server| json!({"revision": s.revision, "document": s.document.to_string()});
    let reply = |result: Value| json!({"version": 1, "id": 1, "ok": true, "result": result});
    let response = match request["method"].as_str().unwrap() {
        "settings.document.get" | "settings.document.subscribe" => {
            reply(snapshot(&state.lock().unwrap()))
        }
        "settings.document.apply" => {
            let mut s = state.lock().unwrap();
            s.applies += 1;
            if s.conflicts > 0 || request["params"]["expected_revision"] != s.revision {
                s.conflicts = s.conflicts.saturating_sub(1);
                // Someone else wrote in between.
                s.revision += 1;
                json!({"version": 1, "id": 1, "ok": false, "error": {"code": "conflict", "message": "stale"}})
            } else {
                s.document =
                    serde_json::from_str(request["params"]["document"].as_str().unwrap()).unwrap();
                s.revision += 1;
                reply(snapshot(&s))
            }
        }
        other => panic!("unexpected method {other}"),
    };
    writeln!(stream, "{response}").unwrap();
}

fn server(document: Value, conflicts: usize) -> Arc<Mutex<Server>> {
    Arc::new(Mutex::new(Server {
        revision: 3,
        document,
        conflicts,
        applies: 0,
    }))
}

#[test]
fn set_scheme_writes_the_preference_and_keeps_the_rest() {
    let state = server(
        json!({"appearance": {"colorSchemePreference": "preferDark"}, "plugins": {"dark_mode.schedule": "sun"}}),
        0,
    );
    let (_dir, control) = serve(state.clone());
    assert_eq!(
        control.set_scheme(Scheme::Light).unwrap(),
        Written::Changed { revision: 4 }
    );
    let s = state.lock().unwrap();
    assert_eq!(
        s.document,
        json!({"appearance": {"colorSchemePreference": "preferLight"}, "plugins": {"dark_mode.schedule": "sun"}})
    );
}

#[test]
fn set_scheme_leaves_a_document_that_shows_it_already() {
    let state = server(
        json!({"appearance": {"colorSchemePreference": "preferLight"}}),
        0,
    );
    let (_dir, control) = serve(state.clone());
    assert_eq!(
        control.set_scheme(Scheme::Light).unwrap(),
        Written::Unchanged
    );
    assert_eq!(state.lock().unwrap().applies, 0);
}

#[test]
fn a_stale_revision_is_read_again_and_retried() {
    let state = server(json!({}), 2);
    let (_dir, control) = serve(state.clone());
    assert!(matches!(
        control.set_scheme(Scheme::Light).unwrap(),
        Written::Changed { .. }
    ));
    assert_eq!(state.lock().unwrap().applies, 3);
}

#[test]
fn a_write_that_stays_stale_gives_up() {
    let state = server(json!({}), 10);
    let (_dir, control) = serve(state.clone());
    let error = control.set_scheme(Scheme::Light).unwrap_err();
    assert!(
        matches!(error, ControlError::Refused { ref code, .. } if code == "conflict"),
        "{error}"
    );
    assert_eq!(state.lock().unwrap().applies, WRITE_ATTEMPTS);
}

#[test]
fn subscribe_reads_snapshots_until_told_to_stop() {
    let state = server(
        json!({"appearance": {"colorSchemePreference": "preferLight"}}),
        0,
    );
    let (_dir, control) = serve(state);
    let mut seen = Vec::new();
    control
        .subscribe(|snapshot| {
            seen.push(snapshot.revision);
            false
        })
        .unwrap();
    assert_eq!(seen, [3]);
}

#[test]
fn no_deniald_is_an_io_error() {
    let control = Control::new("/nonexistent/denial/control.sock".into());
    assert!(matches!(control.read(), Err(ControlError::Io(_))));
}
