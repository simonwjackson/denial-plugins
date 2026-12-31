<p align="center">
  <img src=".github/logo.svg" alt="" width="72">
</p>

<h1 align="center">denial-plugins</h1>

<p align="center">Simon's plugins for the Denial desktop.</p>

<p align="center">
  <a href="https://github.com/simonwjackson/denial-plugins/actions/workflows/check.yml"><img src="https://img.shields.io/github/actions/workflow/status/simonwjackson/denial-plugins/check.yml?branch=main&label=check" alt="check"></a>
  <img src="https://img.shields.io/badge/Denial-0.7.4-444" alt="Denial 0.7.4">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-444" alt="MIT"></a>
</p>

---

A collection of plugins for [Denial](https://github.com/denialwm/denial).
Each one is its own Dart package under `plugins/`, and you install each one
on its own: with Denial's Plugin Manager, or compiled into a Nix-built
Denial shell through this flake.

## Use

```sh
denial-plugins --path plugins/caffeine add https://github.com/simonwjackson/denial-plugins.git
denial-plugins apply
```

With Nix, for a shell that takes `localPlugins`:

```nix
inputs.denial-plugins.url = "github:simonwjackson/denial-plugins";
```

```nix
localPlugins = [ denial-plugins.lib.localPlugins.caffeine ];
```

## Plugins

| | |
| --- | --- |
| ✅ | [Caffeine](plugins/caffeine): a quick-settings tile that keeps the screen on |
| 🧪 | [Dark mode](plugins/dark_mode): a tile that switches the dark and light look, and a sunset-to-sunrise schedule; the schedule needs the `denial-dark-mode` service (flake module `nixosModules.dark-mode`) |
| 🧪 | [Extra dim](plugins/extra_dim): drag below the minimum backlight level to dim the picture. Requires `ShellBrightnessMapping` and `appearance.extraDim`. |
| 🧪 | [Power](plugins/power): five levels with CPU and GPU limits and a separate Silent switch on phones with fan control |
| 🧪 | [Tailscale](plugins/tailscale): a tile that connects and disconnects Tailscale, a hold panel that picks the exit node, and a read-only page in Settings; needs a Denial with `ShellQuickTileDetail` and `ShellLiveSettingsPage` |
| 🧪 | [Builds](plugins/builds): a tile that switches this device on or off as a build machine, a hold panel that says why nothing starts, and a page in Settings with its rules; needs the build launcher `forgerie-launch` and a Denial with `SettingsSwitch` |
| 🧪 | Caffeine turns off when the phone locks: tested, not yet tried on the phone |

## Docs

| | |
| --- | --- |
| [new plugin](docs/new-plugin.md) | A desktop widget with a Settings page, step by step |
| [install on Denial](docs/install-denial.md) | Plugins app or `denial-plugins` |
| [install on NixOS](docs/install-nixos.md) | The flake output and how a shell build takes it |

## Notes

- Tests run on Denial 0.7.4's Flutter framework (3.50.3) with the SDK named below. A new Denial needs new pins in `tools/denial-sdk`.
- `tools/denial-sdk` downloads the [official 0.7.4 kit](https://github.com/denialwm/denial/releases/tag/v0.7.4) and checks its SHA-256. It uses the SDK from [recompithecus/denial at e2eaad48](https://github.com/recompithecus/denial/commit/e2eaad48e67e1144672c5bad2bb119e058b01589) plus [the fleet SDK patch](tools/fleet-sdk.patch). This adds `ShellQuickTileRange` and `ShellQuickTilePanel` while keeping Detail and Tint. Setup checks the patched package against the Git tree from `04d6256d`.
- CI tests on public Flutter with Denial's framework put in. It does not build a shell.
- MIT. A shell built with these plugins also holds Denial, which is GPL-3.0.
