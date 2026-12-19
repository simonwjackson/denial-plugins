//! The service's state between ticks: the settings document it follows, the
//! place, and what it keeps on disk. Each tick plans against the clock and
//! writes the look when an event has passed.

use std::path::PathBuf;
use std::sync::mpsc::Sender;
use std::time::Duration;

use jiff::tz::TimeZone;
use jiff::{SignedDuration, Timestamp};
use serde_json::Value;

use crate::bus::Status;
use crate::control::{Control, Snapshot};
use crate::document::{self, ScheduleSetting};
use crate::geoclue;
use crate::place::{self, Fix, Located};
use crate::schedule::{self, Plan, Schedule};
use crate::state::{self, Kept};
use crate::sun::{sun_day, Place, SunDay};

/// Something that happened outside the tick.
pub enum Input {
    Settings(Snapshot),
    SettingsLost(String),
    Located(Result<Place, String>),
}

/// A fix is asked for again after this long, and after a failure after
/// `RETRY`.
const FIX_AGE: SignedDuration = SignedDuration::from_hours(24);
const RETRY: SignedDuration = SignedDuration::from_hours(1);
const FIX_WAIT: Duration = Duration::from_secs(60);

pub struct Paths {
    pub state: PathBuf,
    pub localtime: PathBuf,
    /// tzdata's zone1970.tab, read once.
    pub zone_table: Option<String>,
}

pub struct Service {
    control: Control,
    paths: Paths,
    inputs: Sender<Input>,
    kept: Kept,
    document: Option<Value>,
    zone: Option<String>,
    fix_fresh: bool,
    locating: bool,
    next_locate: Timestamp,
    /// What the log last said, so it says each thing once.
    said_place: Option<String>,
    said_manual: bool,
    said_sun: (i64, i64),
}

impl Service {
    pub fn new(control: Control, paths: Paths, inputs: Sender<Input>) -> Self {
        let kept = state::load(&paths.state);
        let zone = place::zone_name(&paths.localtime);
        let next_locate = match &kept.fix {
            Some(fix) if Some(&fix.zone) == zone.as_ref() => fix.at + FIX_AGE,
            _ => Timestamp::UNIX_EPOCH,
        };
        Service {
            control,
            paths,
            inputs,
            kept,
            document: None,
            zone,
            fix_fresh: false,
            locating: false,
            next_locate,
            said_place: None,
            said_manual: false,
            said_sun: (0, 0),
        }
    }

    pub fn handle(&mut self, input: Input, now: Timestamp) {
        match input {
            Input::Settings(snapshot) => self.document = Some(snapshot.document),
            Input::SettingsLost(error) => {
                if self.document.take().is_some() {
                    eprintln!("lost Denial's settings ({error}); waiting for deniald");
                }
            }
            Input::Located(result) => {
                self.locating = false;
                match (result, self.zone.clone()) {
                    (Ok(place), Some(zone)) => {
                        self.kept.fix = Some(Fix::new(place, now, zone));
                        self.fix_fresh = true;
                        self.next_locate = now + FIX_AGE;
                        self.save();
                    }
                    (Ok(_), None) => {
                        eprintln!("geoclue: a fix, but no time zone to file it under");
                        self.next_locate = now + RETRY;
                    }
                    (Err(error), _) => {
                        eprintln!("{error}; asking again in an hour");
                        self.next_locate = now + RETRY;
                    }
                }
            }
        }
    }

    /// Plans at `now`, sets the look when an event has passed, and returns
    /// what the tile shows.
    pub fn tick(&mut self, now: Timestamp) -> Status {
        self.follow_zone(now);
        let Some(document) = self.document.clone() else {
            return Status {
                schedule: "unknown".to_owned(),
                place_source: "none".to_owned(),
                ..Status::default()
            };
        };
        let (schedule, schedule_name) = match document::schedule(&document) {
            ScheduleSetting::Valid(schedule) => (schedule, schedule_name(schedule)),
            ScheduleSetting::BadTimes => (Schedule::Off, "badTimes"),
        };
        self.follow_schedule(schedule);
        if schedule == Schedule::Sun {
            self.locate_when_due(now);
        }
        let zone = self.time_zone();
        let located = self.located();
        let events = schedule::events(schedule, located.as_ref().map(|l| l.place), &zone, now);
        let current = document::scheme(&document);
        let plan = schedule::plan(&events, now, current, self.kept.applied);
        self.carry_out(plan, current, &events);
        let (sunrise, sunset) = located
            .as_ref()
            .map(|l| today_sun(l.place, &zone, now))
            .unwrap_or((0, 0));
        if (sunrise, sunset) != self.said_sun {
            let local = |at: i64| match Timestamp::from_second(at) {
                Ok(at) if at != Timestamp::UNIX_EPOCH => {
                    at.to_zoned(zone.clone()).strftime("%H:%M").to_string()
                }
                _ => "none".to_owned(),
            };
            eprintln!(
                "today: sunrise {}, sunset {}",
                local(sunrise),
                local(sunset)
            );
            self.said_sun = (sunrise, sunset);
        }
        let next = plan.next_change;
        Status {
            schedule: schedule_name.to_owned(),
            next_change: next.map_or(0, |e| e.at.as_second()),
            next_scheme: next.map_or("", |e| e.scheme().name()).to_owned(),
            next_kind: next.map_or("", |e| e.id.kind.name()).to_owned(),
            held: plan.held,
            place_source: located.map_or("none", |l| l.source.name()).to_owned(),
            sunrise,
            sunset,
        }
    }

    fn follow_zone(&mut self, now: Timestamp) {
        let zone = place::zone_name(&self.paths.localtime);
        if zone != self.zone {
            eprintln!("time zone is now {}", zone.as_deref().unwrap_or("unknown"));
            self.zone = zone;
            self.fix_fresh = false;
            self.next_locate = now;
        }
    }

    /// A new schedule (or new custom times) acts at once.
    fn follow_schedule(&mut self, schedule: Schedule) {
        let key = format!("{schedule:?}");
        if key != self.kept.schedule {
            eprintln!("schedule: {key}");
            self.kept.schedule = key;
            self.kept.applied = None;
            self.save();
        }
    }

    fn locate_when_due(&mut self, now: Timestamp) {
        if self.locating || now < self.next_locate {
            return;
        }
        self.locating = true;
        let inputs = self.inputs.clone();
        std::thread::spawn(move || {
            let _ = inputs.send(Input::Located(geoclue::locate(FIX_WAIT)));
        });
    }

    fn time_zone(&self) -> TimeZone {
        self.zone
            .as_deref()
            .and_then(|name| TimeZone::get(name).ok())
            .unwrap_or(TimeZone::UTC)
    }

    fn located(&mut self) -> Option<Located> {
        let located = place::choose(
            self.kept.fix.as_ref(),
            self.fix_fresh,
            self.zone.as_deref(),
            self.paths.zone_table.as_deref(),
        );
        let said = match &located {
            Some(l) if l.source == place::Source::TimeZone => format!(
                "no location fix; using {}'s coordinates from zone1970.tab",
                self.zone.as_deref().unwrap_or("?")
            ),
            Some(l) => format!("location: {} fix", l.source.name()),
            None => "no location fix and no coordinates for this time zone; sunset is unknown"
                .to_owned(),
        };
        if self.said_place.as_ref() != Some(&said) {
            eprintln!("{said}");
            self.said_place = Some(said);
        }
        located
    }

    fn carry_out(&mut self, plan: Plan, current: schedule::Scheme, events: &[schedule::Event]) {
        // A look the service did not set is a manual change.
        let manual = plan.set.is_none() && self.kept.last_set.is_some_and(|set| set != current);
        if manual && !self.said_manual {
            let until = plan.next_change.map_or("no change ahead".to_owned(), |e| {
                format!("{} at {}", e.id.kind.name(), e.at)
            });
            eprintln!(
                "manual change to {}; it holds until {until}",
                current.name()
            );
        }
        self.said_manual = manual;
        let Some(scheme) = plan.set else {
            if plan.applied != self.kept.applied {
                self.kept.applied = plan.applied;
                self.save();
            }
            return;
        };
        let event = events.iter().rev().find(|e| Some(e.id) == plan.applied);
        match self.control.set_scheme(scheme) {
            Ok(_) => {
                eprintln!(
                    "{}: set {}",
                    event.map_or("schedule", |e| e.id.kind.name()),
                    scheme.name()
                );
                self.kept.applied = plan.applied;
                self.kept.last_set = Some(scheme);
                self.document = self
                    .document
                    .as_ref()
                    .and_then(|d| document::with_scheme(d, scheme));
                self.save();
            }
            // The next tick tries again.
            Err(error) => eprintln!("setting {} failed: {error}", scheme.name()),
        }
    }

    fn save(&self) {
        if let Err(error) = state::save(&self.paths.state, &self.kept) {
            eprintln!("could not save {}: {error}", self.paths.state.display());
        }
    }
}

fn schedule_name(schedule: Schedule) -> &'static str {
    match schedule {
        Schedule::Off => "off",
        Schedule::Sun => "sun",
        Schedule::Custom { .. } => "custom",
    }
}

/// Today's sunrise and sunset in Unix seconds, 0 when the sun does not
/// rise or set.
pub fn today_sun(place: Place, zone: &TimeZone, now: Timestamp) -> (i64, i64) {
    match sun_day(now.to_zoned(zone.clone()).date(), place) {
        SunDay::RisesAndSets { rise, set } => (rise.as_second(), set.as_second()),
        SunDay::AlwaysUp | SunDay::AlwaysDown => (0, 0),
    }
}
