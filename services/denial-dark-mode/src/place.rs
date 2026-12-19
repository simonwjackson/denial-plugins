//! Where the phone is, for sunset and sunrise: a GeoClue fix, else the last
//! fix taken in this time zone, else the time zone's own coordinates from
//! tzdata's zone1970.tab (its principal city). City level is plenty: 1° of
//! longitude moves sunset by 4 minutes.

use std::path::Path;

use jiff::Timestamp;
use serde::{Deserialize, Serialize};

use crate::sun::Place;

/// A GeoClue fix, as the service keeps it.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Fix {
    pub latitude: f64,
    pub longitude: f64,
    pub at: Timestamp,
    /// The time zone the phone was in when it took the fix.
    pub zone: String,
}

impl Fix {
    /// Rounded to 0.01° (about 1 km): finer than GeoClue's city level and
    /// than sunset needs, and no more precise than that on disk.
    pub fn new(place: Place, at: Timestamp, zone: String) -> Self {
        let round = |value: f64| (value * 100.0).round() / 100.0;
        Fix {
            latitude: round(place.latitude),
            longitude: round(place.longitude),
            at,
            zone,
        }
    }

    pub fn place(&self) -> Place {
        Place {
            latitude: self.latitude,
            longitude: self.longitude,
        }
    }
}

/// Where a place came from.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Source {
    GeoClue,
    /// The last fix taken in this time zone.
    Cached,
    /// The zone's coordinates in zone1970.tab.
    TimeZone,
}

impl Source {
    pub fn name(&self) -> &'static str {
        match self {
            Source::GeoClue => "geoclue",
            Source::Cached => "cached",
            Source::TimeZone => "timeZone",
        }
    }
}

#[derive(Clone, Debug, PartialEq)]
pub struct Located {
    pub place: Place,
    pub source: Source,
}

/// The best place for `zone`: the fix when it was taken in `zone` (fresh
/// when `fresh`), else the zone's coordinates in `zone_table`. A fix from
/// another zone is stale: the phone has travelled.
pub fn choose(
    fix: Option<&Fix>,
    fresh: bool,
    zone: Option<&str>,
    zone_table: Option<&str>,
) -> Option<Located> {
    if let Some(fix) = fix.filter(|fix| Some(fix.zone.as_str()) == zone) {
        let source = if fresh {
            Source::GeoClue
        } else {
            Source::Cached
        };
        return Some(Located {
            place: fix.place(),
            source,
        });
    }
    let place = zone_coordinates(zone_table?, zone?)?;
    Some(Located {
        place,
        source: Source::TimeZone,
    })
}

/// The coordinates zone1970.tab gives `zone`.
pub fn zone_coordinates(table: &str, zone: &str) -> Option<Place> {
    table
        .lines()
        .filter(|line| !line.starts_with('#'))
        .map(|line| line.split('\t').collect::<Vec<_>>())
        .find(|fields| fields.get(2) == Some(&zone))
        .and_then(|fields| parse_coordinates(fields.get(1)?))
}

/// ISO 6709 as zone1970.tab writes it: ±DDMM[SS]±DDDMM[SS].
fn parse_coordinates(text: &str) -> Option<Place> {
    let split = text[1..].find(['+', '-'])? + 1;
    let (latitude, longitude) = text.split_at(split);
    Some(Place {
        latitude: parse_angle(latitude, 2)?,
        longitude: parse_angle(longitude, 3)?,
    })
}

fn parse_angle(text: &str, degree_digits: usize) -> Option<f64> {
    let sign = match text.as_bytes().first()? {
        b'+' => 1.0,
        b'-' => -1.0,
        _ => return None,
    };
    let digits = &text[1..];
    if !matches!(digits.len() - degree_digits, 2 | 4) || !digits.bytes().all(|b| b.is_ascii_digit())
    {
        return None;
    }
    let part = |range: std::ops::Range<usize>| {
        digits
            .get(range)
            .map_or(0.0, |d| d.parse::<f64>().unwrap_or(0.0))
    };
    let degrees = part(0..degree_digits);
    let minutes = part(degree_digits..degree_digits + 2);
    let seconds = part(degree_digits + 2..degree_digits + 4);
    Some(sign * (degrees + minutes / 60.0 + seconds / 3600.0))
}

/// The zone `/etc/localtime` names: the part of its link after `zoneinfo/`,
/// which is how timedated (and automatic-timezoned through it) sets it.
pub fn zone_name(localtime: &Path) -> Option<String> {
    let target = std::fs::read_link(localtime).ok()?;
    let target = target.to_str()?;
    let (_, name) = target.rsplit_once("zoneinfo/")?;
    Some(name.to_owned())
}

#[cfg(test)]
#[path = "place_tests.rs"]
mod tests;
