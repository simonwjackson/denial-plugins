# Checks that what flake.nix says about each plugin matches the plugin:
# its package name, its contribution library, the classes it names and the
# `provides` in its pubspec.yaml. Dart analysis and tests run in CI
# (tools/denial-sdk), not here: they need Denial's SDK and a test Flutter.
{
  pkgs,
  plugins,
}:
let
  inherit (pkgs) lib;
  contracts = import ./contracts.nix;
  expected =
    plugin:
    builtins.toJSON (lib.sort (a: b: a.contract < b.contract) plugin.provides);
  # The constructor calls of every contribution kind, e.g. CaffeineTile().
  calls = plugin: lib.concatLists (lib.attrValues (lib.intersectAttrs contracts plugin));
  checkPlugin = plugin: ''
    echo "${plugin.name}"
    pubspec=${plugin.src}/pubspec.yaml
    test "$(yq -r .name "$pubspec")" = ${plugin.name} ||
      fail "${plugin.name}: pubspec.yaml names another package"
    library=${plugin.src}/lib/${plugin.name}.dart
    test -f "$library" || fail "${plugin.name}: no lib/${plugin.name}.dart"
    grep -q '^@Plugin()' "$library" || fail "${plugin.name}: lib/${plugin.name}.dart is not a @Plugin() library"
    ${lib.concatMapStrings (call: ''
      grep -qE 'class ${lib.removeSuffix "()" call}( |$)' "$library" ||
        fail "${plugin.name}: ${call} is not a class in lib/${plugin.name}.dart"
    '') (calls plugin)}
    yq -o=json '[.denial_plugin.provides[] | {"contract": .contract, "count": (.count // null)}]' "$pubspec" |
      jq -c 'sort_by(.contract)' >declared.json
    echo ${lib.escapeShellArg (expected plugin)} | jq -c . >expected.json
    jq -e --slurpfile want expected.json '
      ($want[0] | map(.contract)) == map(.contract)
      and ([., $want[0]] | transpose | all(.[0].count == null or .[0].count == .[1].count))
    ' declared.json >/dev/null || {
      echo "pubspec.yaml provides: $(cat declared.json)"
      echo "nix/plugins.nix:       $(cat expected.json)"
      fail "${plugin.name}: pubspec.yaml and nix/plugins.nix disagree"
    }
  '';
in
{
  metadata =
    pkgs.runCommand "denial-plugins-metadata"
      {
        nativeBuildInputs = [
          pkgs.yq-go
          pkgs.jq
        ];
      }
      ''
        fail() { echo "$1" >&2; exit 1; }
        ${lib.concatMapStrings checkPlugin (lib.attrValues plugins)}
        touch "$out"
      '';
}
