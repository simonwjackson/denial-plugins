# Extra dim

Turn on `appearance.extraDim` to continue down the shade's brightness bar
past the lowest backlight level. The stop sits 40% of the way up. Below
it, the bar controls the same software dimming level as the display dialog.
The standard bar stays in use on outputs without software dimming.

This package needs a Denial SDK with `ShellBrightnessMapping` and
`ShellAppearanceSettings.extraDim`. The pinned test SDK lacks both, so
`plugins.yaml` leaves this plugin out. For an explicit build, select
`plugins/extra_dim` in Plugin Manager or add
`denial-plugins.lib.localPlugins.extra_dim` to `localPlugins` in a shell
build that accepts the single `brightnessMapping` argument. The Nix list
holds one constructor. Pass `brightnessMapping: ExtraDimMapping()` to
`ReferenceDesktop`, not a list.

To check this package in a fresh checkout, set `DENIAL` to the absolute path
of the matching Denial source tree. Use Denial's test Flutter 3.50.3.

```sh
cd plugins/extra_dim
cat >pubspec_overrides.yaml <<EOF_SDK
dependency_overrides:
  denial_sdk:
    path: $DENIAL/packages/denial_sdk
  denial_flutter_sdk:
    path: $DENIAL/packages/denial_flutter_sdk
EOF_SDK
flutter pub get
dart format --output=none --set-exit-if-changed lib test
dart analyze --fatal-infos lib test
flutter test --no-pub
```
