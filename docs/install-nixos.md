# Install on NixOS

On NixOS with Denial's own package, enable Plugin Manager and install as on
any other system ([install-denial.md](install-denial.md)):

```nix
programs.denial.plugins.enable = true;
```

A Denial whose shell is built with Nix (as mountainous builds the phone's)
compiles plugins into that shell instead. This flake gives each plugin in the
shape such a build takes.

## The flake output

```nix
inputs.denial-plugins.url = "github:simonwjackson/denial-plugins";
```

`denial-plugins.lib.localPlugins.<name>` is plain data; it needs no system:

```nix
{
  name = "caffeine";
  src = /nix/store/…-denial-plugin-caffeine;  # plugins/caffeine only
  quickTiles = [ "CaffeineTile()" ];
  settingsPages = [ "CaffeineSettings()" ];
  provides = [
    { contract = "package:denial_flutter_sdk/dashboard.dart#ShellQuickTile"; count = 1; }
    { contract = "package:denial_flutter_sdk/plugin_settings.dart#ShellSettingsPage"; count = 1; }
  ];
}
```

- `src` is the plugin's folder alone, without local build files. A change
  elsewhere in this repository does not change it, so it does not rebuild
  the shell.
- Each list under a `ReferenceDesktop` argument name (`quickTiles`,
  `settingsPages`, `surfaces`, … in [nix/contracts.nix](../nix/contracts.nix))
  holds const constructor calls from `package:<name>/<name>.dart`.
- `provides` repeats the contracts in the plugin's `pubspec.yaml`.

## In mountainous

mountainous's `lib/nx809j/system/denial/shell.nix` takes `localPlugins` in this
shape. Its `from-inputs.nix` becomes:

```nix
localPlugins = [ inputs.denial-plugins.lib.localPlugins.caffeine ];
```

That `shell.nix` passes only `quickTiles` to `ReferenceDesktop`. Caffeine's
tile works without more; its Settings page appears once `shell.nix` also
passes `settingsPages`. Until then the page's switch keeps its default (on).

The shell build runs Pub offline against Denial's `dart_shell/pubspec.lock`.
A plugin can use only hosted packages that lock holds.

## Services

Dark mode's schedule is a user service, `denial-dark-mode`, not part of the
shell. The flake packages it and gives a NixOS module that runs it in Denial
sessions:

```nix
imports = [ inputs.denial-plugins.nixosModules.dark-mode ];
services.denial-dark-mode = {
  enable = true;
  user = "simon"; # optional: only this user's session
};
```

For a GeoClue fix the host also allows the desktop id `denial-dark-mode` in
`services.geoclue2.appConfig` ([the module](../nix/dark-mode-module.nix)
says how); without it the service uses the time zone's coordinates.
