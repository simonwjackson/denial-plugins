//! What the service keeps across restarts, in
//! `$XDG_STATE_HOME/denial-dark-mode/state.json`: the last location fix,
//! and the event it last acted on, so that a restart does not undo a manual
//! change. The schedule itself is in Denial's settings document only.

use std::io;
use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};

use crate::place::Fix;
use crate::schedule::{EventId, Scheme};

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Kept {
    #[serde(default)]
    pub fix: Option<Fix>,
    /// The last event the service acted on, under `schedule`.
    #[serde(default)]
    pub applied: Option<EventId>,
    /// The schedule `applied` belongs to (`Debug` of it); another schedule
    /// starts over.
    #[serde(default)]
    pub schedule: String,
    /// The look the service last set.
    #[serde(default)]
    pub last_set: Option<Scheme>,
}

pub fn default_path() -> Option<PathBuf> {
    let base = std::env::var_os("XDG_STATE_HOME")
        .map(PathBuf::from)
        .or_else(|| {
            std::env::var_os("HOME").map(|home| PathBuf::from(home).join(".local/state"))
        })?;
    Some(base.join("denial-dark-mode/state.json"))
}

/// The kept state; nothing kept when the file is missing or unreadable.
pub fn load(path: &Path) -> Kept {
    std::fs::read(path)
        .ok()
        .and_then(|bytes| serde_json::from_slice(&bytes).ok())
        .unwrap_or_default()
}

/// Writes a new file and renames it over the old one.
pub fn save(path: &Path, kept: &Kept) -> io::Result<()> {
    if let Some(parent) = path.parent() {
        std::fs::create_dir_all(parent)?;
    }
    let partial = path.with_extension("json.partial");
    let text = serde_json::to_vec_pretty(kept).map_err(io::Error::other)?;
    std::fs::write(&partial, text)?;
    std::fs::rename(&partial, path)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::schedule::Kind;
    use crate::sun::Place;
    use crate::test_support::TempDir;

    #[test]
    fn saved_state_loads_back() {
        let dir = TempDir::new();
        let path = dir.path().join("nested/state.json");
        assert_eq!(load(&path), Kept::default());
        let kept = Kept {
            fix: Some(Fix::new(
                Place {
                    latitude: 39.7,
                    longitude: -105.0,
                },
                "2026-12-19T12:00:00Z".parse().unwrap(),
                "America/Denver".to_owned(),
            )),
            applied: Some(EventId {
                date: jiff::civil::date(2026, 12, 19),
                kind: Kind::Sunset,
            }),
            schedule: "Sun".to_owned(),
            last_set: Some(Scheme::Dark),
        };
        save(&path, &kept).unwrap();
        assert_eq!(load(&path), kept);
    }

    #[test]
    fn a_broken_file_is_no_state() {
        let dir = TempDir::new();
        let path = dir.path().join("state.json");
        std::fs::write(&path, b"{not json").unwrap();
        assert_eq!(load(&path), Kept::default());
    }
}
