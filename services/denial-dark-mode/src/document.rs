//! What the service reads from and writes to Denial's settings document.
//!
//! The schedule is the dark_mode plugin's options, `plugins.<option id>` in
//! the document (Denial's control protocol, "Plugin settings pages"), which
//! Settings > Plugins > Dark mode edits. The look is
//! `appearance.colorSchemePreference`. The defaults here must match the
//! plugin's (plugins/dark_mode/lib/src/options.dart); a test compares them.

use jiff::civil::Time;
use serde_json::{Map, Value};

use crate::schedule::{Schedule, Scheme};

pub const SCHEDULE_OPTION: &str = "dark_mode.schedule";
pub const DARK_AT_OPTION: &str = "dark_mode.darkAt";
pub const LIGHT_AT_OPTION: &str = "dark_mode.lightAt";
pub const DEFAULT_SCHEDULE: &str = "sun";
pub const DEFAULT_DARK_AT: &str = "19:00";
pub const DEFAULT_LIGHT_AT: &str = "07:00";

/// The schedule the document asks for, or why it cannot be used.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ScheduleSetting {
    Valid(Schedule),
    /// Custom with a time that does not read as HH:MM, or two equal times.
    BadTimes,
}

pub fn schedule(document: &Value) -> ScheduleSetting {
    let option = |id: &str, default: &'static str| -> String {
        document
            .get("plugins")
            .and_then(|plugins| plugins.get(id))
            .and_then(Value::as_str)
            .unwrap_or(default)
            .to_owned()
    };
    match option(SCHEDULE_OPTION, DEFAULT_SCHEDULE).as_str() {
        "off" => ScheduleSetting::Valid(Schedule::Off),
        "custom" => {
            let dark_at = parse_time(&option(DARK_AT_OPTION, DEFAULT_DARK_AT));
            let light_at = parse_time(&option(LIGHT_AT_OPTION, DEFAULT_LIGHT_AT));
            match (dark_at, light_at) {
                (Some(dark_at), Some(light_at)) if dark_at != light_at => {
                    ScheduleSetting::Valid(Schedule::Custom { dark_at, light_at })
                }
                _ => ScheduleSetting::BadTimes,
            }
        }
        // "sun", and a value a newer plugin may add: the default.
        _ => ScheduleSetting::Valid(Schedule::Sun),
    }
}

/// `H:MM` or `HH:MM`, 24-hour, as the Settings page asks for it.
pub fn parse_time(text: &str) -> Option<Time> {
    let (hour, minute) = text.trim().split_once(':')?;
    if minute.len() != 2 || hour.is_empty() || hour.len() > 2 {
        return None;
    }
    let hour: i8 = hour.parse().ok()?;
    let minute: i8 = minute.parse().ok()?;
    Time::new(hour, minute, 0, 0).ok()
}

/// The look the document shows. `noPreference` and a missing value show
/// Denial's default, dark (denial_flutter_sdk `denialDefaultBrightness`).
pub fn scheme(document: &Value) -> Scheme {
    match document
        .get("appearance")
        .and_then(|appearance| appearance.get("colorSchemePreference"))
        .and_then(Value::as_str)
    {
        Some("preferLight") => Scheme::Light,
        _ => Scheme::Dark,
    }
}

/// `document` with the look set to `scheme`, the rest untouched.
pub fn with_scheme(document: &Value, scheme: Scheme) -> Option<Value> {
    let mut document = document.clone();
    let root = document.as_object_mut()?;
    let appearance = root
        .entry("appearance")
        .or_insert_with(|| Value::Object(Map::new()))
        .as_object_mut()?;
    let preference = match scheme {
        Scheme::Dark => "preferDark",
        Scheme::Light => "preferLight",
    };
    appearance.insert(
        "colorSchemePreference".to_owned(),
        Value::String(preference.to_owned()),
    );
    Some(document)
}

#[cfg(test)]
mod tests {
    use super::*;
    use jiff::civil::time;
    use serde_json::json;

    #[test]
    fn an_empty_document_means_sunset_to_sunrise_and_dark() {
        let document = json!({});
        assert_eq!(schedule(&document), ScheduleSetting::Valid(Schedule::Sun));
        assert_eq!(scheme(&document), Scheme::Dark);
    }

    #[test]
    fn custom_times_come_from_the_plugin_options() {
        let document = json!({"plugins": {
            "dark_mode.schedule": "custom",
            "dark_mode.darkAt": "21:30",
            "dark_mode.lightAt": "6:45",
        }});
        assert_eq!(
            schedule(&document),
            ScheduleSetting::Valid(Schedule::Custom {
                dark_at: time(21, 30, 0, 0),
                light_at: time(6, 45, 0, 0),
            })
        );
    }

    #[test]
    fn custom_times_that_do_not_read_stop_the_schedule() {
        for (dark, light) in [
            ("7pm", "07:00"),
            ("19:00", "19:00"),
            ("24:00", "07:00"),
            ("19:0", "07:00"),
        ] {
            let document = json!({"plugins": {
                "dark_mode.schedule": "custom",
                "dark_mode.darkAt": dark,
                "dark_mode.lightAt": light,
            }});
            assert_eq!(
                schedule(&document),
                ScheduleSetting::BadTimes,
                "{dark} {light}"
            );
        }
    }

    #[test]
    fn off_is_off() {
        let document = json!({"plugins": {"dark_mode.schedule": "off"}});
        assert_eq!(schedule(&document), ScheduleSetting::Valid(Schedule::Off));
    }

    #[test]
    fn the_look_reads_and_writes_color_scheme_preference() {
        let document = json!({"appearance": {"colorSchemePreference": "preferLight", "panelOpacity": 0.5}, "schema": 12});
        assert_eq!(scheme(&document), Scheme::Light);
        let dark = with_scheme(&document, Scheme::Dark).unwrap();
        assert_eq!(
            dark,
            json!({"appearance": {"colorSchemePreference": "preferDark", "panelOpacity": 0.5}, "schema": 12})
        );
        assert_eq!(
            scheme(&json!({"appearance": {"colorSchemePreference": "noPreference"}})),
            Scheme::Dark
        );
    }

    #[test]
    fn the_defaults_match_the_plugin() {
        let options = include_str!("../../../plugins/dark_mode/lib/src/options.dart");
        for (id, default) in [
            (SCHEDULE_OPTION, DEFAULT_SCHEDULE),
            (DARK_AT_OPTION, DEFAULT_DARK_AT),
            (LIGHT_AT_OPTION, DEFAULT_LIGHT_AT),
        ] {
            let start = options
                .find(&format!("'{id}'"))
                .unwrap_or_else(|| panic!("options.dart has no {id}"));
            let declaration = &options[start..start + options[start..].find(';').unwrap()];
            assert!(
                declaration.contains(&format!("initial: '{default}'")),
                "options.dart does not declare {id} with initial '{default}': {declaration}"
            );
        }
    }
}
