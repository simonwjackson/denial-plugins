# Caffeine

A tile in the phone's quick settings that keeps the screen on. Tap it and the
display does not turn off, lock or suspend when idle. Tap again and the idle
timeouts apply as before.

## How it works

While on, the tile holds an `org.freedesktop.ScreenSaver` inhibit on its own
session-bus connection. Since Denial 0.7.2, `denial-portal` owns that service.
Off calls `UnInhibit`. If that fails, or the shell goes away, Caffeine closes
the connection, and the portal drops every inhibit of a client that leaves
the bus. Caffeine saves no state: a new shell starts with it off.

| Contract | Class |
| --- | --- |
| `ShellQuickTile` | `CaffeineTile` |

## Tests

`test/` runs against a private D-Bus bus with a ScreenSaver that records each
call:

```sh
tools/denial-sdk check ~/.cache/denial-sdk plugins/caffeine
```

Caffeine came from
[mountainous](https://github.com/simonwjackson/mountainous) with its history.
