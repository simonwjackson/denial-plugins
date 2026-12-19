# Dark mode

A tile in quick settings that switches Denial between its dark and light
look, and a schedule that switches it for you: from sunset to sunrise, or at
two times you set.

Tap the tile to switch at once. The schedule leaves your choice alone until
its next switch (the next sunset, sunrise or set time), then takes over
again, as Android and macOS do. Under the tile's name it says how long the
look stays: *Until sunrise*, *Until sunset*, *Until 7:00 AM*, or *On* and
*Off* when no schedule runs.

Pick the schedule in Settings > Plugins > Dark mode:

| Option | Values |
| --- | --- |
| Turn on automatically | Never, Sunset to sunrise (the default), At set times |
| Dark from | 24-hour time, like 19:00 (set times only) |
| Light from | 24-hour time, like 07:00 (set times only) |

## What it needs

The tile alone switches the look. The schedule needs the service
[`denial-dark-mode`](../../services/denial-dark-mode), a user service that
runs in the Denial session. On NixOS this flake's module runs it:

```nix
imports = [ denial-plugins.nixosModules.dark-mode ];
services.denial-dark-mode.enable = true;
```

Without the service the tile says *No schedule* and still switches the look.

## How it works

The look is Denial's own setting, `appearance.colorSchemePreference`: the
shell, apps (through the portal's `color-scheme`) and Settings all follow
it. The schedule is this plugin's options in Denial's settings document.

The service follows the settings document through deniald's control socket
(`settings.document.subscribe`) and writes the look the same way Settings
does (`settings.document.apply`, revision-checked). Each sunset, sunrise or
set time sets that event's look; between events it changes nothing, so a
change by hand holds. It keeps the event it last acted on in
`~/.local/state/denial-dark-mode/state.json`, so a restart does not undo
your change.

Sunset and sunrise are official ones (the sun's upper edge at the horizon),
the times weather apps print, by NOAA's solar calculator. The place is a
city-level GeoClue fix, asked for once a day and when the time zone
changes; GeoClue stops at once after it. Without a fix, the service uses
the last fix taken in the same time zone, then the time zone's own
coordinates from tzdata's `zone1970.tab`, and says so in its log
(`journalctl --user -u denial-dark-mode`). GeoClue answers only when the
host allows the desktop id `denial-dark-mode` (see
[the module](../../nix/dark-mode-module.nix)).

The tile reads the next switch from the service on the session bus,
`io.github.simonwjackson.DarkMode`. `denial-dark-mode times` prints today's
sunrise and sunset and where they are computed for.

| Contract | Class |
| --- | --- |
| `ShellQuickTile` | `DarkModeTile` |
| `ShellSettingsPage` | `DarkModeSettings` |

## Tests

```sh
tools/denial-sdk check ~/.cache/denial-sdk plugins/dark_mode
nix build .#checks.x86_64-linux.denial-dark-mode   # the service's tests
```

The service's tests compare sunrise and sunset with the US Naval
Observatory's tables (Denver, Greenwich, Sydney, Quito, Fairbanks, Tromsø:
within a minute), and cover the override rules, custom times across a DST
change, the location fallback and the control protocol against a socket
server.
