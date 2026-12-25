# Tailscale

A tile in the phone's quick settings for [Tailscale](https://tailscale.com).
Tap it to connect or disconnect, as `tailscale up` and `tailscale down` do.
While it is connected, the tile is lit and reads *Connected*, or *via aka*
while the traffic leaves through the exit node `aka`.

Hold the tile for the exit node panel. It lists *None* first, then each
device on the tailnet that offers to be an exit node, with the one in use
lit. Choose one to route through it, as `tailscale set --exit-node=` does;
an offline node cannot be chosen. *Allow LAN access* keeps the devices on
the local network reachable while an exit node is in use
(`--exit-node-allow-lan-access`).

*More settings* at the bottom of the panel opens the plugin's page in
Settings (Settings > Plugins > Tailscale). The page only shows what
Tailscale reports:

| Row | What it shows |
| --- | --- |
| Status | Connected, Disconnected, Needs login, or Not running |
| Exit node | The exit node in use, or None |
| Account | The login this device belongs to; *Tagged device*, with its tags, when it belongs to ACL tags |
| Tailnet | The tailnet's name |
| Device name | This device's name on the tailnet |
| Tailscale IP | Its IPv4 address, with the IPv6 one under it |

The SDK has no read-only row. Each line is a choice with nothing to pick: a
tap opens an empty list, and nothing is saved.

## What it needs

- **tailscaled**, on its usual socket `/var/run/tailscale/tailscaled.sock`.
  Without it the tile reads *Unavailable*, and a tap asks again.
- **The shell's user as tailscaled's operator.** tailscaled takes changes
  only from root or its operator; reading needs nothing. Once:
  `sudo tailscale set --operator=$USER`. On NixOS:
  `services.tailscale.extraSetFlags = [ "--operator=simon" ];`. Until then,
  a tap reads *Not allowed* and the panel says what to run.
- **A Denial with `ShellQuickTileDetail`** (`quick_tile_detail.dart`), for
  the panel and its More settings, and **`ShellLiveSettingsPage`**
  (`live_settings_page.dart`), so the page follows Tailscale. No Denial
  release has them yet: they are the branches `local/quick-tile-detail` and
  `local/live-settings-page` of
  [recompithecus/denial](https://github.com/recompithecus/denial).
- **A Settings that opens a plugin page by name** (`plugin:<page id>`), for
  More settings: the branch `local/plugin-page-route` of
  [recompithecus/nutus](https://github.com/recompithecus/nutus). Without it
  the page is still under Settings > Plugins.
- **A logged-in node.** The tile does not log in: run `tailscale up` once.
  Until then it reads *Needs login*.

## How it works

The plugin talks to tailscaled's local API on its socket, the same API the
`tailscale` command uses. It reads `status` and `prefs` while quick
settings is open: at once, every 5 seconds, and after each change. A change
is one `PATCH prefs` with masked prefs: `WantRunning` for the tap,
`ExitNodeID` (and an empty `ExitNodeIP` and `AutoExitNode`) for an exit
node, `ExitNodeAllowLANAccess` for LAN access. Tailscale keeps every
choice; the plugin saves nothing.

The Settings page reads the status again every 30 seconds, and takes each
read the tile makes while quick settings is open. The shell gives Settings
the page again when a value changes.

| Contract | Class |
| --- | --- |
| `ShellQuickTile`, with `ShellQuickTileDetail` | `TailscaleTile` |
| `ShellSettingsPage`, with `ShellLiveSettingsPage` | `TailscaleSettings` |

## Tests

`test/` runs against a fake tailscaled that answers the local API on a Unix
socket of its own, keeps its prefs in memory, and can refuse a change:

```sh
tools/denial-sdk check ~/.cache/denial-sdk plugins/tailscale
```
