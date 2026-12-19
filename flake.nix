{
  description = "Simon's Denial plugins";

  # Only the check needs nixpkgs; lib.localPlugins is plain data.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      inherit (nixpkgs) lib;
      plugins = import ./nix/plugins.nix;
      contracts = import ./nix/contracts.nix;
      directories = lib.attrNames (
        lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./plugins)
      );

      # The plugin's own folder, without local build state. A change
      # elsewhere in this repository does not change its store path, so it
      # does not rebuild a shell that includes it.
      source =
        name:
        builtins.path {
          name = "denial-plugin-${name}";
          path = ./plugins + "/${name}";
          filter =
            path: _:
            !(builtins.elem (baseNameOf path) [
              ".dart_tool"
              ".flutter-plugins"
              ".flutter-plugins-dependencies"
              ".vscode"
              "build"
              "pubspec.lock"
              "pubspec_overrides.yaml"
            ]);
        };

      # { name; src; quickTiles; settingsPages; …; provides }, the shape
      # mountainous's shell.nix takes in localPlugins. provides lists the
      # contracts, as pubspec.yaml does.
      localPlugin =
        name: contributions:
        assert lib.assertMsg (lib.all (kind: contracts ? ${kind}) (lib.attrNames contributions))
          "nix/plugins.nix: ${name} names a contribution kind that nix/contracts.nix does not have";
        {
          inherit name;
          src = source name;
          provides = lib.mapAttrsToList (kind: calls: {
            contract = contracts.${kind};
            count = lib.length calls;
          }) (lib.filterAttrs (_: calls: calls != [ ]) contributions);
        }
        // contributions;

      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
    in
    assert lib.assertMsg (lib.attrNames plugins == directories)
      "nix/plugins.nix must list exactly the folders in plugins/ (${toString directories})";
    {
      lib.localPlugins = lib.mapAttrs localPlugin plugins;

      # The dark_mode plugin's schedule service, and the NixOS module that
      # runs it in Denial sessions (nix/dark-mode-module.nix).
      packages = lib.genAttrs systems (system: {
        denial-dark-mode = nixpkgs.legacyPackages.${system}.callPackage ./nix/dark-mode.nix { };
      });
      nixosModules.dark-mode = import ./nix/dark-mode-module.nix self;

      checks = lib.genAttrs systems (
        system:
        import ./nix/check.nix {
          pkgs = nixpkgs.legacyPackages.${system};
          plugins = self.lib.localPlugins;
        }
        # Its unit tests run in its checkPhase.
        // {
          inherit (self.packages.${system}) denial-dark-mode;
        }
      );
    };
}
