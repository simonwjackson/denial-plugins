//! One city-level fix from GeoClue on the system bus, then stop: the service
//! never keeps a client running, so it never holds GPS on.
//!
//! GeoClue gives a desktop id a location only when its configuration allows
//! it (mountainous: services.geoclue2.appConfig."denial-dark-mode").

use std::thread::sleep;
use std::time::{Duration, Instant};

use zbus::blocking::{connection, Connection, Proxy};
use zbus::proxy::CacheProperties;
use zbus::zvariant::OwnedObjectPath;

use crate::sun::Place;

pub const DESKTOP_ID: &str = "denial-dark-mode";
const SERVICE: &str = "org.freedesktop.GeoClue2";
/// GClueAccuracyLevel: city (GEOCLUE_ACCURACY_LEVEL_CITY).
const ACCURACY_CITY: u32 = 4;

fn proxy<'a>(bus: &'a Connection, path: &'a str, interface: &'a str) -> zbus::Result<Proxy<'a>> {
    zbus::blocking::proxy::Builder::new(bus)
        .destination(SERVICE)?
        .path(path)?
        .interface(interface)?
        .cache_properties(CacheProperties::No)
        .build()
}

/// A fix, or why there is none, within `wait`.
pub fn locate(wait: Duration) -> Result<Place, String> {
    locate_on_bus(wait).map_err(|error| error.to_string())?
}

fn locate_on_bus(wait: Duration) -> zbus::Result<Result<Place, String>> {
    let bus = connection::Builder::system()?
        .method_timeout(Duration::from_secs(30))
        .build()?;
    let manager = proxy(
        &bus,
        "/org/freedesktop/GeoClue2/Manager",
        "org.freedesktop.GeoClue2.Manager",
    )?;
    let path: OwnedObjectPath = manager.call("GetClient", &())?;
    let client = proxy(&bus, path.as_str(), "org.freedesktop.GeoClue2.Client")?;
    client.set_property("DesktopId", DESKTOP_ID)?;
    client.set_property("RequestedAccuracyLevel", ACCURACY_CITY)?;
    client.call::<_, _, ()>("Start", &())?;
    let fix = wait_for_fix(&bus, &client, wait);
    if let Err(error) = client.call::<_, _, ()>("Stop", &()) {
        eprintln!("geoclue: Stop failed: {error}");
    }
    fix
}

fn wait_for_fix(
    bus: &Connection,
    client: &Proxy<'_>,
    wait: Duration,
) -> zbus::Result<Result<Place, String>> {
    let deadline = Instant::now() + wait;
    loop {
        let location: OwnedObjectPath = client.get_property("Location")?;
        if location.as_str() != "/" {
            let location = proxy(bus, location.as_str(), "org.freedesktop.GeoClue2.Location")?;
            return Ok(Ok(Place {
                latitude: location.get_property("Latitude")?,
                longitude: location.get_property("Longitude")?,
            }));
        }
        if Instant::now() >= deadline {
            return Ok(Err(format!("geoclue: no fix within {}s", wait.as_secs())));
        }
        sleep(Duration::from_secs(1));
    }
}
