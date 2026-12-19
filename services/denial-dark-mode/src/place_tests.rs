use super::*;

/// Lines from tzdata 2025b's zone1970.tab.
const TABLE: &str = "\
# tzdb timezone descriptions
#codes\tcoordinates\tTZ\tcomments
US\t+394421-1045903\tAmerica/Denver\tMountain (most areas)
GB,GG,IM,JE\t+513030-0000731\tEurope/London
AU\t-3352+15113\tAustralia/Sydney\tNew South Wales (most areas)
";

fn fix(zone: &str) -> Fix {
    Fix::new(
        Place {
            latitude: 40.0153,
            longitude: -105.2705,
        },
        "2026-12-19T12:00:00Z".parse().unwrap(),
        zone.to_owned(),
    )
}

fn close(got: Place, latitude: f64, longitude: f64) {
    assert!(
        (got.latitude - latitude).abs() < 1e-3 && (got.longitude - longitude).abs() < 1e-3,
        "got {got:?}, want {latitude} {longitude}"
    );
}

#[test]
fn zone_coordinates_read_degrees_minutes_and_seconds() {
    close(
        zone_coordinates(TABLE, "America/Denver").unwrap(),
        39.7392,
        -104.9842,
    );
    close(
        zone_coordinates(TABLE, "Europe/London").unwrap(),
        51.5083,
        -0.1253,
    );
    close(
        zone_coordinates(TABLE, "Australia/Sydney").unwrap(),
        -33.8667,
        151.2167,
    );
    assert_eq!(zone_coordinates(TABLE, "Mars/Olympus"), None);
}

#[test]
fn a_fix_in_this_zone_wins() {
    let fix = fix("America/Denver");
    let located = choose(Some(&fix), true, Some("America/Denver"), Some(TABLE)).unwrap();
    assert_eq!(located.source, Source::GeoClue);
    close(located.place, 40.02, -105.27);
    let cached = choose(Some(&fix), false, Some("America/Denver"), Some(TABLE)).unwrap();
    assert_eq!(cached.source, Source::Cached);
}

#[test]
fn without_a_fix_the_zone_table_answers() {
    let located = choose(None, false, Some("America/Denver"), Some(TABLE)).unwrap();
    assert_eq!(located.source, Source::TimeZone);
    close(located.place, 39.7392, -104.9842);
}

#[test]
fn a_fix_from_another_zone_is_not_used() {
    let fix = fix("America/Denver");
    let located = choose(Some(&fix), false, Some("Europe/London"), Some(TABLE)).unwrap();
    assert_eq!(located.source, Source::TimeZone);
    close(located.place, 51.5083, -0.1253);
}

#[test]
fn no_fix_and_an_unknown_zone_is_no_place() {
    assert_eq!(choose(None, false, Some("UTC"), Some(TABLE)), None);
    assert_eq!(choose(None, false, None, Some(TABLE)), None);
    assert_eq!(choose(None, false, Some("America/Denver"), None), None);
}

#[test]
fn fixes_are_kept_to_two_decimals() {
    let fix = fix("America/Denver");
    assert_eq!((fix.latitude, fix.longitude), (40.02, -105.27));
}

#[test]
fn the_zone_comes_from_the_localtime_link() {
    let dir = crate::test_support::TempDir::new();
    let link = dir.path().join("localtime");
    std::os::unix::fs::symlink("/etc/zoneinfo/America/Denver", &link).unwrap();
    assert_eq!(zone_name(&link).as_deref(), Some("America/Denver"));
    let plain = dir.path().join("plain");
    std::fs::write(&plain, b"TZif").unwrap();
    assert_eq!(zone_name(&plain), None);
}
