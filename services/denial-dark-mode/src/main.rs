//! denial-dark-mode: switches Denial between its dark and light look on a
//! schedule, sunset to sunrise or two fixed times, which the dark_mode
//! plugin's Settings page picks.
//!
//!   denial-dark-mode            run as the user's service
//!   denial-dark-mode times      print today's sunrise and sunset, and where
//!                               they are computed for (not the coordinates)
//!
//! Environment: DENIAL_SOCKET (else $XDG_RUNTIME_DIR/denial/control.sock),
//! TZDIR (tzdata, for zone1970.tab and the zones), XDG_STATE_HOME.

mod bus;
mod control;
mod document;
mod geoclue;
mod place;
mod schedule;
mod service;
mod state;
mod sun;
#[cfg(test)]
mod test_support;

use std::path::{Path, PathBuf};
use std::process::ExitCode;
use std::sync::mpsc::{self, RecvTimeoutError};
use std::time::Duration;

use jiff::tz::TimeZone;
use jiff::Timestamp;

use control::Control;
use service::{Input, Paths, Service};

/// The longest the service sleeps: it also notices a new time zone, and
/// the clock after a suspend, within this.
const LONGEST_SLEEP: Duration = Duration::from_secs(30);

enum Failure {
    Usage(String),
    Stop(String),
}

fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(Failure::Usage(message)) => {
            eprintln!("{message}\nusage: denial-dark-mode [times]");
            ExitCode::from(2)
        }
        Err(Failure::Stop(message)) => {
            eprintln!("denial-dark-mode: {message}");
            ExitCode::FAILURE
        }
    }
}

fn run() -> Result<(), Failure> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let paths = paths()?;
    match args
        .iter()
        .map(String::as_str)
        .collect::<Vec<_>>()
        .as_slice()
    {
        [] => serve(paths),
        ["times"] => times(&paths),
        other => Err(Failure::Usage(format!(
            "unknown arguments: {}",
            other.join(" ")
        ))),
    }
}

fn paths() -> Result<Paths, Failure> {
    let state = state::default_path()
        .ok_or_else(|| Failure::Stop("neither XDG_STATE_HOME nor HOME is set".to_owned()))?;
    let zone_dirs = std::env::var_os("TZDIR")
        .map(PathBuf::from)
        .into_iter()
        .chain(["/etc/zoneinfo", "/usr/share/zoneinfo"].map(PathBuf::from));
    let zone_table = zone_dirs
        .map(|dir| dir.join("zone1970.tab"))
        .find_map(|path| std::fs::read_to_string(path).ok());
    if zone_table.is_none() {
        eprintln!("no zone1970.tab (set TZDIR); without a fix, sunset is unknown");
    }
    Ok(Paths {
        state,
        localtime: PathBuf::from("/etc/localtime"),
        zone_table,
    })
}

fn serve(paths: Paths) -> Result<(), Failure> {
    let control = Control::from_env()
        .ok_or_else(|| Failure::Stop("no DENIAL_SOCKET and no XDG_RUNTIME_DIR".to_owned()))?;
    let (inputs, received) = mpsc::channel();
    let follower = control.clone();
    let settings = inputs.clone();
    std::thread::spawn(move || loop {
        let outcome =
            follower.subscribe(|snapshot| settings.send(Input::Settings(snapshot)).is_ok());
        match outcome {
            Ok(()) => return,
            Err(error) => {
                if settings
                    .send(Input::SettingsLost(error.to_string()))
                    .is_err()
                {
                    return;
                }
                std::thread::sleep(Duration::from_secs(2));
            }
        }
    });
    let mut service = Service::new(control, paths, inputs);
    let mut published = None;
    loop {
        let now = Timestamp::now();
        let status = service.tick(now);
        // next_change is in whole seconds; the second after it is past it.
        let wake = Timestamp::from_second(status.next_change + 1).unwrap_or(now);
        let sleep = Duration::try_from(wake.duration_since(now))
            .ok()
            .filter(|wait| !wait.is_zero())
            .map_or(LONGEST_SLEEP, |wait| wait.min(LONGEST_SLEEP));
        publish(&mut published, status);
        match received.recv_timeout(sleep) {
            Ok(input) => service.handle(input, Timestamp::now()),
            Err(RecvTimeoutError::Timeout) => {}
            Err(RecvTimeoutError::Disconnected) => {
                return Err(Failure::Stop("the settings follower stopped".to_owned()))
            }
        }
    }
}

/// Shows `status` on the session bus; without a bus, the schedule still runs.
fn publish(published: &mut Option<bus::Published>, status: bus::Status) {
    let outcome = match published {
        Some(published) => published.show(status),
        None => bus::Published::start(status).map(|started| *published = Some(started)),
    };
    if let Err(error) = outcome {
        eprintln!("session bus: {error}");
    }
}

fn times(paths: &Paths) -> Result<(), Failure> {
    let kept = state::load(&paths.state);
    let zone_name = place::zone_name(Path::new(&paths.localtime));
    let zone = zone_name
        .as_deref()
        .and_then(|name| TimeZone::get(name).ok())
        .unwrap_or(TimeZone::UTC);
    let located = place::choose(
        kept.fix.as_ref(),
        false,
        zone_name.as_deref(),
        paths.zone_table.as_deref(),
    )
    .ok_or_else(|| {
        Failure::Stop("no location fix and no coordinates for this time zone".to_owned())
    })?;
    let now = Timestamp::now();
    let (sunrise, sunset) = service::today_sun(located.place, &zone, now);
    let local = |at: i64| match at {
        0 => "none".to_owned(),
        at => Timestamp::from_second(at)
            .map(|at| {
                at.to_zoned(zone.clone())
                    .strftime("%Y-%m-%d %H:%M:%S %Z")
                    .to_string()
            })
            .unwrap_or_default(),
    };
    println!("zone: {}", zone_name.as_deref().unwrap_or("unknown"));
    println!("place: {}", located.source.name());
    if let Some(fix) = kept
        .fix
        .as_ref()
        .filter(|_| located.source != place::Source::TimeZone)
    {
        println!("fix taken: {}", fix.at);
    }
    println!("sunrise: {}", local(sunrise));
    println!("sunset: {}", local(sunset));
    Ok(())
}
