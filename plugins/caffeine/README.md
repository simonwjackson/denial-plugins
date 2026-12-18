# Caffeine

A tile in the phone's quick settings that keeps the screen on. Tap it and the
display does not turn off, lock or suspend when idle. Tap again and the idle
timeouts apply as before.

## Off with the screen

Settings > Plugins > Caffeine > **Turn off when the screen turns off** is on
by default. Then Caffeine turns off when the phone locks, so a phone put away
with Caffeine on still sleeps.

Denial tells plugins when the session locks, not when the screen goes dark.
So after the power key, Caffeine turns off when the screen-off lock delay
ends (`power.screenOffLockDelaySeconds`, 30 s in the phone's defaults). A lock you
ask for with the screen on also turns it off. Unlocking does not turn it back
on.

## How it works

While on, the tile holds an `org.freedesktop.ScreenSaver` inhibit on its own
session-bus connection. Since Denial 0.7.2, `denial-portal` owns that service.
Off calls `UnInhibit`. If that fails, or the shell goes away, Caffeine closes
the connection, and the portal drops every inhibit of a client that leaves
the bus. Caffeine saves no state: a new shell starts with it off.

| Contract | Class |
| --- | --- |
| `ShellQuickTile` | `CaffeineTile` |
| `ShellSettingsPage` | `CaffeineSettings` |

## Tests

`test/` runs against a private D-Bus bus with a ScreenSaver that records each
call, and a fake lock and settings in place of the shell's:

```sh
tools/denial-sdk check ~/.cache/denial-sdk plugins/caffeine
```

Caffeine came from
[mountainous](https://github.com/simonwjackson/mountainous) with its history.
