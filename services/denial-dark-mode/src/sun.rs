//! Sunrise and sunset, by NOAA's solar calculator
//! (gml.noaa.gov/grad/solcalc, after Meeus, "Astronomical Algorithms").
//!
//! The times are official sunrise and sunset: the sun's upper limb on the
//! horizon, with standard refraction, so the sun's centre is 0.833° below
//! it. Those are the times weather apps and almanacs print, so the switch
//! happens when the phone's own weather card says the sun sets. Civil
//! twilight (6° below) would keep the light look about half an hour into
//! dusk and start it half an hour before sunrise.

use jiff::civil::Date;
use jiff::{SignedDuration, Timestamp};

/// A place on Earth, in degrees: north and east are positive.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Place {
    pub latitude: f64,
    pub longitude: f64,
}

/// The sun on one UTC-anchored day at a place.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SunDay {
    /// The sun rises and sets.
    RisesAndSets { rise: Timestamp, set: Timestamp },
    /// The sun stays above the horizon all day (midnight sun).
    AlwaysUp,
    /// The sun stays below the horizon all day (polar night).
    AlwaysDown,
}

/// The centre of the sun at official sunrise and sunset, degrees from the
/// zenith.
const OFFICIAL_ZENITH: f64 = 90.833;

/// Sunrise and sunset on `date` at `place`. `date` is the local date: the
/// estimate starts from local solar noon, so the rise and set returned are
/// the ones around that noon, whatever UTC day they fall on.
pub fn sun_day(date: Date, place: Place) -> SunDay {
    let jd = julian_day(date);
    let (Some(rise), Some(set)) = (
        event_minutes(true, jd, place),
        event_minutes(false, jd, place),
    ) else {
        return polar(jd, place);
    };
    let midnight = utc_midnight(date);
    SunDay::RisesAndSets {
        rise: midnight + minutes(rise),
        set: midnight + minutes(set),
    }
}

fn polar(jd: f64, place: Place) -> SunDay {
    let noon = jd + 0.5 - place.longitude / 360.0;
    let declination = sun_declination(julian_century(noon));
    // Above the horizon at noon means always up when it never sets.
    if hour_angle_cosine(place.latitude, declination) < -1.0 {
        SunDay::AlwaysUp
    } else {
        SunDay::AlwaysDown
    }
}

fn minutes(value: f64) -> SignedDuration {
    SignedDuration::from_secs_f64(value * 60.0)
}

fn utc_midnight(date: Date) -> Timestamp {
    date.to_zoned(jiff::tz::TimeZone::UTC)
        .expect("a civil date has a UTC midnight")
        .timestamp()
}

/// The Julian day at 0h UTC on `date`.
fn julian_day(date: Date) -> f64 {
    let days = utc_midnight(date).as_second().div_euclid(86_400);
    days as f64 + 2_440_587.5
}

fn julian_century(jd: f64) -> f64 {
    (jd - 2_451_545.0) / 36_525.0
}

/// Minutes after 0h UTC on the day of `jd` when the sun rises (or sets),
/// refined once at the first estimate, as NOAA's calculator does. None when
/// it does not rise or set that day.
fn event_minutes(rise: bool, jd: f64, place: Place) -> Option<f64> {
    let first = event_minutes_at(rise, jd + 0.5 - place.longitude / 360.0, place)?;
    event_minutes_at(rise, jd + first / 1440.0, place)
}

/// The event's minutes after 0h UTC, with the sun's position taken at the
/// Julian day `at`.
fn event_minutes_at(rise: bool, at: f64, place: Place) -> Option<f64> {
    let t = julian_century(at);
    let equation_of_time = equation_of_time(t);
    let cosine = hour_angle_cosine(place.latitude, sun_declination(t));
    if !(-1.0..=1.0).contains(&cosine) {
        return None;
    }
    let hour_angle = cosine.acos().to_degrees();
    let hour_angle = if rise { hour_angle } else { -hour_angle };
    let delta = place.longitude + hour_angle;
    Some(720.0 - 4.0 * delta - equation_of_time)
}

fn hour_angle_cosine(latitude: f64, declination: f64) -> f64 {
    let latitude = latitude.to_radians();
    let declination = declination.to_radians();
    OFFICIAL_ZENITH.to_radians().cos() / (latitude.cos() * declination.cos())
        - latitude.tan() * declination.tan()
}

fn geometric_mean_longitude(t: f64) -> f64 {
    (280.46646 + t * (36000.76983 + t * 0.0003032)).rem_euclid(360.0)
}

fn geometric_mean_anomaly(t: f64) -> f64 {
    357.52911 + t * (35999.05029 - 0.0001537 * t)
}

fn eccentricity(t: f64) -> f64 {
    0.016_708_634 - t * (0.000_042_037 + 0.000_000_126_7 * t)
}

fn equation_of_center(t: f64) -> f64 {
    let m = geometric_mean_anomaly(t).to_radians();
    m.sin() * (1.914_602 - t * (0.004_817 + 0.000_014 * t))
        + (2.0 * m).sin() * (0.019_993 - 0.000_101 * t)
        + (3.0 * m).sin() * 0.000_289
}

fn apparent_longitude(t: f64) -> f64 {
    let true_longitude = geometric_mean_longitude(t) + equation_of_center(t);
    let omega = (125.04 - 1934.136 * t).to_radians();
    true_longitude - 0.00569 - 0.00478 * omega.sin()
}

fn obliquity(t: f64) -> f64 {
    let seconds = 21.448 - t * (46.815 + t * (0.00059 - t * 0.001813));
    let mean = 23.0 + (26.0 + seconds / 60.0) / 60.0;
    let omega = (125.04 - 1934.136 * t).to_radians();
    mean + 0.00256 * omega.cos()
}

fn sun_declination(t: f64) -> f64 {
    let e = obliquity(t).to_radians();
    let lambda = apparent_longitude(t).to_radians();
    (e.sin() * lambda.sin()).asin().to_degrees()
}

/// The equation of time, in minutes.
fn equation_of_time(t: f64) -> f64 {
    let epsilon = obliquity(t).to_radians();
    let l0 = geometric_mean_longitude(t).to_radians();
    let e = eccentricity(t);
    let m = geometric_mean_anomaly(t).to_radians();
    let y = (epsilon / 2.0).tan().powi(2);
    let value = y * (2.0 * l0).sin() - 2.0 * e * m.sin() + 4.0 * e * y * m.sin() * (2.0 * l0).cos()
        - 0.5 * y * y * (4.0 * l0).sin()
        - 1.25 * e * e * (2.0 * m).sin();
    value.to_degrees() * 4.0
}

#[cfg(test)]
#[path = "sun_tests.rs"]
mod tests;
