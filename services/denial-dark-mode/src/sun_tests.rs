//! Reference times from the US Naval Observatory's one-day table
//! (aa.usno.navy.mil/api/rstt/oneday), fetched 2026-12-19, converted from
//! the table's local time to UTC. The table rounds to the minute, so a time
//! within a minute of the true one can be up to 90 s from it; the bound
//! below is 60 s, which every case meets.

use super::*;
use jiff::civil::date;

fn at(text: &str) -> Timestamp {
    text.parse().expect("a test timestamp")
}

fn place(latitude: f64, longitude: f64) -> Place {
    Place {
        latitude,
        longitude,
    }
}

fn assert_near(what: &str, got: Timestamp, want: Timestamp) {
    let error = got.duration_since(want).abs();
    assert!(
        error <= SignedDuration::from_secs(60),
        "{what}: got {got}, want {want} (off by {error:?})"
    );
}

fn assert_day(day: Date, at_place: Place, rise: &str, set: &str) {
    match sun_day(day, at_place) {
        SunDay::RisesAndSets { rise: r, set: s } => {
            assert_near(&format!("{day} rise"), r, at(rise));
            assert_near(&format!("{day} set"), s, at(set));
        }
        other => panic!("{day}: expected a rise and a set, got {other:?}"),
    }
}

const DENVER: (f64, f64) = (39.7392, -104.9903);

#[test]
fn denver_through_the_year() {
    let denver = place(DENVER.0, DENVER.1);
    // 05:32 and 20:31 MDT.
    assert_day(
        date(2026, 6, 21),
        denver,
        "2026-06-21T11:32:00Z",
        "2026-06-22T02:31:00Z",
    );
    // 07:18 and 16:39 MST.
    assert_day(
        date(2026, 12, 21),
        denver,
        "2026-12-21T14:18:00Z",
        "2026-12-21T23:39:00Z",
    );
    // 07:03 and 19:12 MDT.
    assert_day(
        date(2026, 3, 20),
        denver,
        "2026-03-20T13:03:00Z",
        "2026-03-21T01:12:00Z",
    );
}

#[test]
fn greenwich_midsummer() {
    // 04:43 and 21:21 BST.
    assert_day(
        date(2026, 6, 21),
        place(51.4769, -0.0005),
        "2026-06-21T03:43:00Z",
        "2026-06-21T20:21:00Z",
    );
}

#[test]
fn sydney_rises_on_the_previous_utc_day() {
    // 04:41 and 19:05 at UTC+10.
    assert_day(
        date(2026, 12, 21),
        place(-33.8688, 151.2093),
        "2026-12-20T18:41:00Z",
        "2026-12-21T09:05:00Z",
    );
}

#[test]
fn quito_on_the_equator() {
    // 06:03 and 18:09 at UTC-5.
    assert_day(
        date(2026, 9, 23),
        place(-0.1807, -78.4678),
        "2026-09-23T11:03:00Z",
        "2026-09-23T23:09:00Z",
    );
}

#[test]
fn fairbanks_short_day() {
    // 08:46 and 16:22 AKST.
    assert_day(
        date(2026, 11, 3),
        place(64.8378, -147.7164),
        "2026-11-03T17:46:00Z",
        "2026-11-04T01:22:00Z",
    );
}

#[test]
fn tromso_midnight_sun_and_polar_night() {
    let tromso = place(69.6492, 18.9553);
    assert_eq!(sun_day(date(2026, 6, 21), tromso), SunDay::AlwaysUp);
    assert_eq!(sun_day(date(2026, 12, 21), tromso), SunDay::AlwaysDown);
}
