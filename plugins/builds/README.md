# Builds

A tile in quick settings that switches this device on or off as a build
machine. The build launcher (`forgerie-launch`) runs the builds and keeps the
switch with its rules; the plugin shows them and asks for changes. The Queue
page shows the same switch.

Tap the tile to switch. On means on by the rules: a build comes here when
nothing speaks against it. The tile is lit while it is on, and its glyph has
the accent only while a build may start or runs. While it is on and no build
may start, the tile has a warning mark. Quick settings draws no words on a
tile; a screen reader hears the state, such as *On, waits for external power,
Takes no builds now*.

Hold the tile for the panel. It says how the device stands and why, how many
builds run here, and when it switches off by itself.

*More settings* opens the rules in Settings (Settings > Plugins > Builds):

| Row | Values |
| --- | --- |
| Listed Wi-Fi | the networks, each with Remove, and Add for the one it is on now |
| Cores for builds | 1 to the cores it has |
| Switch off by itself | Never, or after 30 minutes to 8 hours |
| When switched off, a running build | Stops (it starts from the beginning on another machine), pauses, or finishes |

Builds require external power and a listed Wi-Fi network, whether the screen
is on or off. A wired connection cannot replace Wi-Fi.

A battery that is too hot always pauses builds. That is no option.

| State | What you see |
| --- | --- |
| The heat test has not passed | *Needs its heat test*; a tap does nothing, and the rules can be set |
| No launcher | *Unavailable*; a tap asks for it again |
| The launcher refuses a change | The value stays as it was, with the launcher's reason |

## What it needs

- **A running `forgerie-launch` with switch support**. Builds connects to
  `$HOME/.local/state/forgerie-launch/socket`. Set `FORGERIE_LAUNCH_DIR`
  in both environments to use another directory.
- **A Denial from 0.7.15 with `SettingsChoice`** (live rows whose
  value the plugin keeps), `ShellLiveSettingsPage`, `ShellQuickTileDetail`
  and `QuickTileStatus`. No Denial release has them: they are branches of
  [recompithecus/denial](https://github.com/recompithecus/denial), the first
  two `local/live-option-rows`, the others `local/quick-tile-detail` and
  `local/quick-tile-status`.
- **A Settings that draws those rows**: `local/live-option-rows` of
  [recompithecus/nutus](https://github.com/recompithecus/nutus). An older one
  that knows plugin buttons shows each choice as a button that
  does the same.

## How it works

The launcher's values have one home, the launcher. The tile, the panel and the
page share one `switchview` subscription. The launcher sends a line at
once and one at each change, so nothing polls. A tap sends `accept` and a
row sends `switchset` over the same Unix socket, each on a new connection.
The new value then comes back on the stream, the same way as a change from
the Queue page.

Denial's ordinary settings rows would save each value in Denial's settings
document as well. The page has none of them: a press on a
`SettingsChoice` comes to the plugin, and nothing is saved in Denial.

When the launcher stops or is not there, the plugin tries again after
1 second and doubles the wait up to 60 seconds. As the shell keeps the page,
the stream stays open while the shell runs; it costs no wakeups while nothing
changes.

| Contract | Class |
| --- | --- |
| `ShellQuickTile`, with `ShellQuickTileDetail` | `BuildsTile` |
| `ShellSettingsPage`, with `ShellLiveSettingsPage` and `ShellSettingsPageActions` | `BuildsSettings` |

## Tests

`test/launcher_here.dart` serves a private Unix socket for each test.
The socket check also rejects child process calls in the plugin.

```sh
tools/denial-sdk check ~/.cache/denial-sdk plugins/builds
```
