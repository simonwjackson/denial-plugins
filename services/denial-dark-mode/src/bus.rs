//! The schedule's state on the session bus, for the quick tile's subtitle:
//! `io.github.simonwjackson.DarkMode` at `/io/github/simonwjackson/DarkMode`.
//! Read-only: the tile changes the look through Denial's settings, and the
//! schedule through its Settings page.

use zbus::blocking::{connection, Connection};
use zbus::interface;

pub const NAME: &str = "io.github.simonwjackson.DarkMode";
pub const PATH: &str = "/io/github/simonwjackson/DarkMode";

/// What the tile shows. Times are Unix seconds; 0 is none.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Status {
    /// `off`, `sun`, `custom`, or `badTimes` (custom times that do not read).
    pub schedule: String,
    /// When the look next changes, and to what, and why.
    pub next_change: i64,
    pub next_scheme: String,
    /// `sunrise`, `sunset`, `time`, `polarDay`, `polarNight`, or empty.
    pub next_kind: String,
    /// A manual change holds against the schedule.
    pub held: bool,
    /// `geoclue`, `cached`, `timeZone`, or `none`: where sunset is computed for.
    pub place_source: String,
    /// Today's sunrise and sunset there.
    pub sunrise: i64,
    pub sunset: i64,
}

struct Exported(Status);

#[interface(name = "io.github.simonwjackson.DarkMode")]
impl Exported {
    #[zbus(property)]
    fn schedule(&self) -> &str {
        &self.0.schedule
    }
    #[zbus(property)]
    fn next_change(&self) -> i64 {
        self.0.next_change
    }
    #[zbus(property)]
    fn next_scheme(&self) -> &str {
        &self.0.next_scheme
    }
    #[zbus(property)]
    fn next_kind(&self) -> &str {
        &self.0.next_kind
    }
    #[zbus(property)]
    fn held(&self) -> bool {
        self.0.held
    }
    #[zbus(property)]
    fn place_source(&self) -> &str {
        &self.0.place_source
    }
    #[zbus(property)]
    fn sunrise(&self) -> i64 {
        self.0.sunrise
    }
    #[zbus(property)]
    fn sunset(&self) -> i64 {
        self.0.sunset
    }
}

pub struct Published {
    bus: Connection,
    shown: Status,
}

impl Published {
    pub fn start(status: Status) -> zbus::Result<Self> {
        let bus = connection::Builder::session()?
            .name(NAME)?
            .serve_at(PATH, Exported(status.clone()))?
            .build()?;
        Ok(Published { bus, shown: status })
    }

    /// Shows `status`, and tells listeners which properties changed.
    pub fn show(&mut self, status: Status) -> zbus::Result<()> {
        if status == self.shown {
            return Ok(());
        }
        let exported = self.bus.object_server().interface::<_, Exported>(PATH)?;
        let old = std::mem::replace(&mut self.shown, status.clone());
        exported.get_mut().0 = status.clone();
        let iface = exported.get();
        let emitter = exported.signal_emitter();
        zbus::block_on(async {
            if old.schedule != status.schedule {
                iface.schedule_changed(emitter).await?;
            }
            if old.next_change != status.next_change {
                iface.next_change_changed(emitter).await?;
            }
            if old.next_scheme != status.next_scheme {
                iface.next_scheme_changed(emitter).await?;
            }
            if old.next_kind != status.next_kind {
                iface.next_kind_changed(emitter).await?;
            }
            if old.held != status.held {
                iface.held_changed(emitter).await?;
            }
            if old.place_source != status.place_source {
                iface.place_source_changed(emitter).await?;
            }
            if old.sunrise != status.sunrise {
                iface.sunrise_changed(emitter).await?;
            }
            if old.sunset != status.sunset {
                iface.sunset_changed(emitter).await?;
            }
            Ok(())
        })
    }
}
