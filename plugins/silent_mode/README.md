# Silent mode

A tile in the phone's quick settings and a mark in its status bar for the
Nubia RedMagic 11 Pro's Silent mode. While Silent mode is on, the fan stays
at a level you hear only with an ear next to the phone, and the phone slows
its CPU and GPU 4 °C earlier to stay cool. Tap the tile to turn it on or off.
The game-mode slider flips the same mode, so the tile and the mark follow it.

## What it needs

- **The fan mode service**, `nx809j-fan-mode` from
  [nixos-nx809j](https://github.com/simonwjackson/nixos-nx809j), on the
  system bus as `org.nx809j.FanMode`. Without it the tile reads *Error*, and
  a tap asks again.
- **A Denial with `ShellStatusMark`** (`status_bar.dart`), for the mark.
  No Denial release has it yet; denialwm/denial's main has it since
  6e786221 (#474).

## How it works

The service owns the mode and keeps it across restarts. The plugin reads its
`Mode` property, follows `PropertiesChanged`, and calls `Toggle` on a tap;
polkit decides who may change it. When the service restarts, the plugin
reads the mode again. The plugin saves nothing.

| Contract | Class |
| --- | --- |
| `ShellQuickTile` | `SilentModeTile` |
| `ShellStatusMark` | `SilentModeMark` |

## Tests

`test/` runs against a private D-Bus bus with a fan mode service that keeps
the mode in memory and can refuse a caller:

```sh
tools/denial-sdk check ~/.cache/denial-sdk plugins/silent_mode
```
