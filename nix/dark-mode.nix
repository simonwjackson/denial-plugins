# denial-dark-mode, the schedule service beside plugins/dark_mode. Its unit
# tests run in checkPhase; they read tzdata's zones and compare the
# service's option defaults with plugins/dark_mode/lib/src/options.dart.
{
  lib,
  rustPlatform,
  tzdata,
}:
let
  crate = ../services/denial-dark-mode;
in
rustPlatform.buildRustPackage {
  pname = "denial-dark-mode";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      (crate + "/Cargo.toml")
      (crate + "/Cargo.lock")
      (crate + "/src")
      ../plugins/dark_mode/lib/src/options.dart
    ];
  };
  cargoRoot = "services/denial-dark-mode";
  buildAndTestSubdir = "services/denial-dark-mode";
  cargoLock.lockFile = crate + "/Cargo.lock";
  preCheck = ''
    export TZDIR=${tzdata}/share/zoneinfo
  '';
  meta = {
    description = "Switches Denial between its dark and light look, sunset to sunrise or at two fixed times";
    license = lib.licenses.mit;
    mainProgram = "denial-dark-mode";
    platforms = lib.platforms.linux;
  };
}
