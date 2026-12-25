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

## What it needs

- **tailscaled**, on its usual socket `/var/run/tailscale/tailscaled.sock`.
  Without it the tile reads *Unavailable*, and a tap asks again.
- **The shell's user as tailscaled's operator.** tailscaled takes changes
  only from root or its operator; reading needs nothing. Once:
  `sudo tailscale set --operator=$USER`. On NixOS:
  `services.tailscale.extraSetFlags = [ "--operator=simon" ];`. Until then,
  a tap reads *Not allowed* and the panel says what to run.
- **A Denial with `ShellQuickTileDetail`** (`quick_tile_detail.dart`), for
  the panel. No Denial release has it yet: it is the branch
  `local/quick-tile-detail` of
  [recompithecus/denial](https://github.com/recompithecus/denial).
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

| Contract | Class |
| --- | --- |
| `ShellQuickTile`, with `ShellQuickTileDetail` | `TailscaleTile` |

## Tests

`test/` runs against a fake tailscaled that answers the local API on a Unix
socket of its own, keeps its prefs in memory, and can refuse a change:

```sh
tools/denial-sdk check ~/.cache/denial-sdk plugins/tailscale
```
