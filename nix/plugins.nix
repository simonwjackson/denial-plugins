# What each plugin contributes, for a Denial shell built with Nix.
#
# Each attribute is a package under plugins/. Each list names the const
# constructor calls of its providers in package:<name>/<name>.dart, under
# the ReferenceDesktop argument that takes them (nix/contracts.nix). The
# check in flake.nix compares these lists with the `provides` in each
# pubspec.yaml, so the two cannot drift apart.
{
  # BuildsTile is also a ShellQuickTileDetail (its long-press panel), which
  # is no contribution kind: the shell asks each tile for it.
  builds = {
    quickTiles = [ "BuildsTile()" ];
    settingsPages = [ "BuildsSettings()" ];
  };
  caffeine = {
    quickTiles = [ "CaffeineTile()" ];
    settingsPages = [ "CaffeineSettings()" ];
  };
  dark_mode = {
    quickTiles = [ "DarkModeTile()" ];
    settingsPages = [ "DarkModeSettings()" ];
  };
  extra_dim = {
    brightnessMapping = [ "ExtraDimMapping()" ];
  };
  power = {
    quickTiles = [ "PowerTile()" ];
    statusMarks = [ "SilentModeMark()" ];
  };
  # TailscaleTile is also a ShellQuickTileDetail (its long-press panel),
  # which is no contribution kind: the shell asks each tile for it.
  tailscale = {
    quickTiles = [ "TailscaleTile()" ];
    settingsPages = [ "TailscaleSettings()" ];
  };
}
