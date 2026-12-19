//! Denial's settings document through deniald's control socket, the path
//! Denial documents for a process outside the shell (docs/protocol/
//! control-v1.md, "Settings application state"; the Settings app uses it).
//! Every write names the revision it read, so it never overwrites a newer
//! edit; deniald pushes the committed document to the shell and the portal.

use std::io::{self, BufRead, BufReader, Write};
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::time::Duration;

use serde_json::{json, Value};

use crate::document;
use crate::schedule::Scheme;

const PROTOCOL_VERSION: u64 = 1;
/// A write whose revision went stale is read and tried again this often.
const WRITE_ATTEMPTS: usize = 3;
const TIMEOUT: Duration = Duration::from_secs(10);

#[derive(Clone, Debug, PartialEq)]
pub struct Snapshot {
    pub revision: u64,
    pub document: Value,
}

#[derive(Debug)]
pub enum ControlError {
    Io(io::Error),
    /// deniald answered with an error.
    Refused {
        code: String,
        message: String,
    },
    /// The answer is not what the protocol says.
    Malformed(String),
}

impl std::fmt::Display for ControlError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            ControlError::Io(error) => write!(f, "control socket: {error}"),
            ControlError::Refused { code, message } => {
                write!(f, "deniald refused: {code}: {message}")
            }
            ControlError::Malformed(what) => write!(f, "deniald answered oddly: {what}"),
        }
    }
}

impl From<io::Error> for ControlError {
    fn from(error: io::Error) -> Self {
        ControlError::Io(error)
    }
}

/// What a write did.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Written {
    /// The document now shows the look.
    Changed { revision: u64 },
    /// It showed the look already.
    Unchanged,
}

#[derive(Clone, Debug)]
pub struct Control {
    socket: PathBuf,
}

impl Control {
    pub fn new(socket: PathBuf) -> Self {
        Control { socket }
    }

    /// `DENIAL_SOCKET`, else `$XDG_RUNTIME_DIR/denial/control.sock`, as
    /// denialctl finds it.
    pub fn from_env() -> Option<Self> {
        if let Some(path) = std::env::var_os("DENIAL_SOCKET") {
            return Some(Control::new(path.into()));
        }
        let runtime = std::env::var_os("XDG_RUNTIME_DIR")?;
        Some(Control::new(
            PathBuf::from(runtime).join("denial/control.sock"),
        ))
    }

    fn connect(&self) -> Result<UnixStream, ControlError> {
        let stream = UnixStream::connect(&self.socket)?;
        stream.set_write_timeout(Some(TIMEOUT))?;
        Ok(stream)
    }

    fn send(stream: &mut UnixStream, method: &str, params: Value) -> Result<(), ControlError> {
        let mut line =
            json!({"version": PROTOCOL_VERSION, "id": 1, "method": method, "params": params})
                .to_string();
        line.push('\n');
        stream.write_all(line.as_bytes())?;
        Ok(())
    }

    fn request(&self, method: &str, params: Value) -> Result<Value, ControlError> {
        let mut stream = self.connect()?;
        stream.set_read_timeout(Some(TIMEOUT))?;
        Self::send(&mut stream, method, params)?;
        let mut line = String::new();
        BufReader::new(stream).read_line(&mut line)?;
        result_of(&line)
    }

    pub fn read(&self) -> Result<Snapshot, ControlError> {
        snapshot_of(self.request("settings.document.get", json!({}))?)
    }

    /// Sets the look, unless the document shows it already.
    pub fn set_scheme(&self, scheme: Scheme) -> Result<Written, ControlError> {
        let mut last = None;
        for _ in 0..WRITE_ATTEMPTS {
            let current = self.read()?;
            if document::scheme(&current.document) == scheme {
                return Ok(Written::Unchanged);
            }
            let changed = document::with_scheme(&current.document, scheme).ok_or_else(|| {
                ControlError::Malformed("the document is not an object".to_owned())
            })?;
            let params =
                json!({"expected_revision": current.revision, "document": changed.to_string()});
            match self.request("settings.document.apply", params) {
                Ok(result) => {
                    let revision = snapshot_of(result)?.revision;
                    return Ok(Written::Changed { revision });
                }
                Err(ControlError::Refused { code, message }) if code == "conflict" => {
                    last = Some(ControlError::Refused { code, message });
                }
                Err(error) => return Err(error),
            }
        }
        Err(last.expect("at least one attempt"))
    }

    /// Calls `on_snapshot` with the document now and after every committed
    /// change, until deniald closes the stream or `on_snapshot` says stop.
    pub fn subscribe(
        &self,
        mut on_snapshot: impl FnMut(Snapshot) -> bool,
    ) -> Result<(), ControlError> {
        let mut stream = self.connect()?;
        Self::send(&mut stream, "settings.document.subscribe", json!({}))?;
        for line in BufReader::new(stream).lines() {
            if !on_snapshot(snapshot_of(result_of(&line?)?)?) {
                return Ok(());
            }
        }
        Err(ControlError::Io(io::Error::new(
            io::ErrorKind::UnexpectedEof,
            "deniald closed the settings stream",
        )))
    }
}

fn result_of(line: &str) -> Result<Value, ControlError> {
    let mut response: Value = serde_json::from_str(line.trim())
        .map_err(|error| ControlError::Malformed(format!("{error}: {line:?}")))?;
    if response["ok"] == Value::Bool(true) {
        return Ok(response["result"].take());
    }
    let text = |key: &str| response["error"][key].as_str().unwrap_or("").to_owned();
    Err(ControlError::Refused {
        code: text("code"),
        message: text("message"),
    })
}

/// `{revision, document}`, where the document is a JSON string.
fn snapshot_of(result: Value) -> Result<Snapshot, ControlError> {
    let revision = result["revision"]
        .as_u64()
        .ok_or_else(|| ControlError::Malformed(format!("no revision in {result}")))?;
    let text = result["document"]
        .as_str()
        .ok_or_else(|| ControlError::Malformed(format!("no document in {result}")))?;
    let document =
        serde_json::from_str(text).map_err(|error| ControlError::Malformed(error.to_string()))?;
    Ok(Snapshot { revision, document })
}

#[cfg(test)]
#[path = "control_tests.rs"]
mod tests;
