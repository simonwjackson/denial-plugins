use super::*;
use jiff::civil::{date, time};

fn denver_zone() -> TimeZone {
    TimeZone::get("America/Denver").expect("tzdata has America/Denver (set TZDIR)")
}

fn local(text: &str) -> Timestamp {
    text.parse::<jiff::civil::DateTime>()
        .expect("a test date-time")
        .to_zoned(denver_zone())
        .expect("a Denver time")
        .timestamp()
}

const DENVER: Place = Place {
    latitude: 39.74,
    longitude: -104.99,
};

const CUSTOM: Schedule = Schedule::Custom {
    dark_at: time(19, 0, 0, 0),
    light_at: time(7, 0, 0, 0),
};

fn custom_events(now: Timestamp) -> Vec<Event> {
    events(CUSTOM, None, &denver_zone(), now)
}

#[test]
fn custom_times_fall_on_local_time_across_four_days() {
    let now = local("2026-12-19T12:00");
    let events = custom_events(now);
    let times: Vec<_> = events
        .iter()
        .map(|e| {
            (
                e.at.to_zoned(denver_zone()).datetime().to_string(),
                e.id.kind,
            )
        })
        .collect();
    assert_eq!(
        times,
        [
            ("2026-12-18T07:00:00".to_owned(), Kind::LightAt),
            ("2026-12-18T19:00:00".to_owned(), Kind::DarkAt),
            ("2026-12-19T07:00:00".to_owned(), Kind::LightAt),
            ("2026-12-19T19:00:00".to_owned(), Kind::DarkAt),
            ("2026-12-20T07:00:00".to_owned(), Kind::LightAt),
            ("2026-12-20T19:00:00".to_owned(), Kind::DarkAt),
            ("2026-12-21T07:00:00".to_owned(), Kind::LightAt),
            ("2026-12-21T19:00:00".to_owned(), Kind::DarkAt),
        ]
    );
}

#[test]
fn the_first_plan_sets_the_look_of_the_last_event() {
    let now = local("2026-12-19T12:00");
    let plan = plan(&custom_events(now), now, Scheme::Dark, None);
    assert_eq!(plan.set, Some(Scheme::Light));
    assert_eq!(
        plan.applied,
        Some(EventId {
            date: date(2026, 12, 19),
            kind: Kind::LightAt
        })
    );
    assert_eq!(plan.next_change.unwrap().at, local("2026-12-19T19:00"));
    assert!(!plan.held);
}

#[test]
fn a_manual_change_holds_until_the_next_event_then_the_schedule_resumes() {
    // Light since 07:00; at 12:00 the user picks dark.
    let noon = local("2026-12-19T12:00");
    let applied = plan(&custom_events(noon), noon, Scheme::Light, None).applied;
    let held = plan(&custom_events(noon), noon, Scheme::Dark, applied);
    assert_eq!(held.set, None, "the manual dark look stays");
    assert!(held.held);
    // The next change is tomorrow's 07:00: 19:00 would set dark, which is
    // already shown.
    assert_eq!(held.next_change.unwrap().at, local("2026-12-20T07:00"));

    // 19:00 passes: the schedule takes over again (dark, already shown).
    let evening = local("2026-12-19T19:00:01");
    let resumed = plan(&custom_events(evening), evening, Scheme::Dark, held.applied);
    assert_eq!(resumed.set, None);
    assert!(!resumed.held);
    assert_eq!(resumed.applied.unwrap().kind, Kind::DarkAt);

    // The user picks light in the evening; 07:00 the next day sets light
    // (already shown), then 19:00 sets dark against the old manual choice.
    let late = local("2026-12-19T21:00");
    let light = plan(&custom_events(late), late, Scheme::Light, resumed.applied);
    assert!(light.held);
    assert_eq!(light.next_change.unwrap().at, local("2026-12-20T19:00"));
    let next_evening = local("2026-12-20T19:00");
    let dark = plan(
        &custom_events(next_evening),
        next_evening,
        Scheme::Light,
        light.applied,
    );
    assert_eq!(dark.set, Some(Scheme::Dark));
}

#[test]
fn an_opposite_manual_change_is_undone_at_the_next_event() {
    let noon = local("2026-12-19T12:00");
    let applied = plan(&custom_events(noon), noon, Scheme::Light, None).applied;
    // Dark at noon by hand; 19:00 is dark too, so nothing changes then...
    let evening = local("2026-12-19T19:30");
    let at_seven = plan(&custom_events(evening), evening, Scheme::Dark, applied);
    assert_eq!(at_seven.set, None);
    // ...but the next morning's 07:00 sets light.
    let morning = local("2026-12-20T07:00");
    let next = plan(
        &custom_events(morning),
        morning,
        Scheme::Dark,
        at_seven.applied,
    );
    assert_eq!(next.set, Some(Scheme::Light));
}

#[test]
fn a_new_fix_that_moves_sunset_keeps_a_manual_change() {
    let zone = denver_zone();
    let evening = local("2026-12-19T18:00");
    let sun = events(Schedule::Sun, Some(DENVER), &zone, evening);
    let applied = plan(&sun, evening, Scheme::Light, None).applied;
    assert_eq!(applied.unwrap().kind, Kind::Sunset);
    // The user went back to light after sunset. A fix 20 km west moves
    // sunset by about a minute; the manual light look stays.
    let moved = Place {
        latitude: 39.74,
        longitude: -105.2,
    };
    let sun = events(Schedule::Sun, Some(moved), &zone, evening);
    let again = plan(&sun, evening, Scheme::Light, applied);
    assert_eq!(again.set, None);
    assert!(again.held);
    assert_eq!(again.next_change.unwrap().id.kind, Kind::Sunset);
}

#[test]
fn sunset_to_sunrise_in_denver() {
    let zone = denver_zone();
    let night = local("2026-12-19T23:00");
    let sun = events(Schedule::Sun, Some(DENVER), &zone, night);
    let plan = plan(&sun, night, Scheme::Light, None);
    assert_eq!(plan.set, Some(Scheme::Dark));
    let next = plan.next_change.unwrap();
    assert_eq!(
        next.id,
        EventId {
            date: date(2026, 12, 20),
            kind: Kind::Sunrise
        }
    );
}

#[test]
fn polar_night_is_dark_from_midnight() {
    let zone = TimeZone::get("Europe/Oslo").unwrap();
    let tromso = Place {
        latitude: 69.65,
        longitude: 18.96,
    };
    let now: Timestamp = "2026-12-21T12:00:00Z".parse().unwrap();
    let sun = events(Schedule::Sun, Some(tromso), &zone, now);
    let plan = plan(&sun, now, Scheme::Light, None);
    assert_eq!(plan.set, Some(Scheme::Dark));
    assert_eq!(plan.applied.unwrap().kind, Kind::PolarNight);
}

#[test]
fn off_and_sun_without_a_place_change_nothing() {
    let zone = denver_zone();
    let now = local("2026-12-19T12:00");
    for schedule in [Schedule::Off, Schedule::Sun] {
        let events = events(schedule, None, &zone, now);
        assert!(events.is_empty());
        let plan = plan(&events, now, Scheme::Dark, None);
        assert_eq!(plan.set, None);
        assert_eq!(plan.next_change, None);
    }
}

#[test]
fn a_dark_time_in_the_spring_forward_gap_still_happens() {
    // 02:30 does not exist in Denver on 2026-03-08; it falls at 03:30 MDT.
    let schedule = Schedule::Custom {
        dark_at: time(2, 30, 0, 0),
        light_at: time(7, 0, 0, 0),
    };
    let now = local("2026-03-08T01:00");
    let events = events(schedule, None, &denver_zone(), now);
    let dark = events
        .iter()
        .find(|e| {
            e.id == EventId {
                date: date(2026, 3, 8),
                kind: Kind::DarkAt,
            }
        })
        .unwrap();
    assert_eq!(dark.at, "2026-03-08T09:30:00Z".parse().unwrap());
}
