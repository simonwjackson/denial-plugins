//! When the look changes, and what a manual change does to that.
//!
//! The schedule makes events: sunset and sunrise, or two fixed times. At each
//! event the service sets the event's look. Between events the look is left
//! alone, so a manual change (the tile, Settings) holds until the next event,
//! as on Android and macOS. An event is known by its local date and kind,
//! not its exact time, so a new location fix that moves sunset by a minute
//! does not count as a new event and does not undo a manual change.

use jiff::civil::{Date, Time};
use jiff::tz::TimeZone;
use jiff::{Timestamp, ToSpan};
use serde::{Deserialize, Serialize};

use crate::sun::{sun_day, Place, SunDay};

/// The look Denial shows: `appearance.colorSchemePreference`.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Scheme {
    Dark,
    Light,
}

impl Scheme {
    pub fn name(self) -> &'static str {
        match self {
            Scheme::Dark => "dark",
            Scheme::Light => "light",
        }
    }
}

/// What the user picked on the plugin's Settings page.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Schedule {
    /// The look changes only by hand.
    Off,
    /// Dark from sunset to sunrise.
    Sun,
    /// Dark from `dark_at` to `light_at`, local time.
    Custom { dark_at: Time, light_at: Time },
}

/// What makes an event.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum Kind {
    Sunrise,
    Sunset,
    /// The custom light time.
    LightAt,
    /// The custom dark time.
    DarkAt,
    /// A day the sun does not set, from local midnight.
    PolarDay,
    /// A day the sun does not rise, from local midnight.
    PolarNight,
}

impl Kind {
    pub fn scheme(self) -> Scheme {
        match self {
            Kind::Sunrise | Kind::LightAt | Kind::PolarDay => Scheme::Light,
            Kind::Sunset | Kind::DarkAt | Kind::PolarNight => Scheme::Dark,
        }
    }

    /// The name the tile reads on the bus.
    pub fn name(self) -> &'static str {
        match self {
            Kind::Sunrise => "sunrise",
            Kind::Sunset => "sunset",
            Kind::LightAt | Kind::DarkAt => "time",
            Kind::PolarDay => "polarDay",
            Kind::PolarNight => "polarNight",
        }
    }
}

/// An event's identity: the same sunset stays the same event when a new fix
/// moves it by a minute.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct EventId {
    pub date: Date,
    pub kind: Kind,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Event {
    pub at: Timestamp,
    pub id: EventId,
}

impl Event {
    pub fn scheme(&self) -> Scheme {
        self.id.kind.scheme()
    }
}

/// The events from yesterday to the day after tomorrow, in order: enough to
/// know the last event before `now` and the next change after it, even
/// across a polar day. Sun needs a place; without one it has no events.
pub fn events(
    schedule: Schedule,
    place: Option<Place>,
    zone: &TimeZone,
    now: Timestamp,
) -> Vec<Event> {
    let today = now.to_zoned(zone.clone()).date();
    let mut events = Vec::new();
    for offset in -1..=2 {
        let Ok(date) = today.checked_add(offset.days()) else {
            continue;
        };
        events.extend(day_events(schedule, place, zone, date));
    }
    events.sort_by_key(|event| event.at);
    events
}

fn day_events(schedule: Schedule, place: Option<Place>, zone: &TimeZone, date: Date) -> Vec<Event> {
    let event = |at: Timestamp, kind| Event {
        at,
        id: EventId { date, kind },
    };
    let local = |time: Time| {
        date.to_datetime(time)
            .to_zoned(zone.clone())
            .ok()
            .map(|z| z.timestamp())
    };
    match (schedule, place) {
        (Schedule::Off, _) | (Schedule::Sun, None) => Vec::new(),
        (Schedule::Sun, Some(place)) => match sun_day(date, place) {
            SunDay::RisesAndSets { rise, set } => {
                vec![event(rise, Kind::Sunrise), event(set, Kind::Sunset)]
            }
            SunDay::AlwaysUp => local(Time::midnight())
                .map(|at| event(at, Kind::PolarDay))
                .into_iter()
                .collect(),
            SunDay::AlwaysDown => local(Time::midnight())
                .map(|at| event(at, Kind::PolarNight))
                .into_iter()
                .collect(),
        },
        (Schedule::Custom { dark_at, light_at }, _) => {
            [(dark_at, Kind::DarkAt), (light_at, Kind::LightAt)]
                .into_iter()
                .filter_map(|(time, kind)| local(time).map(|at| event(at, kind)))
                .collect()
        }
    }
}

/// What to do now.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Plan {
    /// The look to set now; None leaves it as it is.
    pub set: Option<Scheme>,
    /// The event the service has acted on, to keep for the next plan.
    pub applied: Option<EventId>,
    /// The next event that changes the look from what it is after `set`.
    pub next_change: Option<Event>,
    /// A manual change holds against the last event.
    pub held: bool,
}

/// The plan at `now`, with the look as it is (`current`) and the event the
/// service last acted on (`applied`). An event the service has not acted on
/// sets its look, whatever the user did before it; after that, until the next
/// event, the look is the user's. A schedule with no events changes nothing.
pub fn plan(events: &[Event], now: Timestamp, current: Scheme, applied: Option<EventId>) -> Plan {
    let Some(last) = events.iter().rev().find(|event| event.at <= now) else {
        return Plan {
            set: None,
            applied,
            next_change: next_change(events, now, current),
            held: false,
        };
    };
    let fresh = applied != Some(last.id);
    let set = (fresh && current != last.scheme()).then_some(last.scheme());
    let shown = set.unwrap_or(current);
    Plan {
        set,
        applied: Some(last.id),
        next_change: next_change(events, now, shown),
        held: !fresh && current != last.scheme(),
    }
}

fn next_change(events: &[Event], now: Timestamp, shown: Scheme) -> Option<Event> {
    events
        .iter()
        .find(|event| event.at > now && event.scheme() != shown)
        .copied()
}

#[cfg(test)]
#[path = "schedule_tests.rs"]
mod tests;
