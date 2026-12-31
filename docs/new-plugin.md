# Add a plugin

Each plugin is its own Dart package in `plugins/<package_name>/`. This page
starts a desktop widget with its own page in Settings. This example uses Denial
0.7.4's API; Denial's
[plugin guide](https://github.com/denialwm/denial/blob/v0.7.4/docs/PLUGIN_DEVELOPMENT.md)
has the rest.

## 1. Make the package

```sh
mkdir -p plugins/desk_note/lib plugins/desk_note/test
cp plugins/caffeine/analysis_options.yaml plugins/desk_note/
```

`plugins/desk_note/pubspec.yaml`:

```yaml
name: desk_note
description: A line of text on the desktop.
publish_to: none
version: 0.0.0
environment:
  sdk: ^3.13.0
  flutter: 3.50.3
dependencies:
  denial_sdk: '0.0.0'
  denial_flutter_sdk: '0.0.0'
  flutter:
    sdk: flutter
  flutter_riverpod: ^3.3.2
dev_dependencies:
  flutter_lints: ^6.0.0
  flutter_test:
    sdk: flutter

denial_plugin:
  schema: 1
  name: Desk note
  provides:
    - contract: package:denial_flutter_sdk/surfaces.dart#ShellSurface
      count: 1
    - contract: package:denial_flutter_sdk/plugin_settings.dart#ShellSettingsPage
      count: 1
```

The two SDK versions are source metadata, not releases: Denial supplies the
SDK. Do not commit a copy of it or a `pubspec_overrides.yaml`. A plugin
compiled into a Nix-built shell can use only hosted packages that Denial's
`dart_shell/pubspec.lock` already holds, because that build runs Pub offline.

## 2. Write the contributions

`plugins/desk_note/lib/desk_note.dart` is the package's `@Plugin()` library.
Each `@Provides` class in it is one contribution.

```dart
@Plugin()
library;

import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _text = TextOption('desk_note.text', initial: 'Hello');
const _everyOutput = SwitchOption('desk_note.everyOutput');

@Provides(ShellSettingsPage)
final class DeskNoteSettings implements ShellSettingsPage {
  const DeskNoteSettings();

  @override
  String get id => 'desk_note.settings';

  @override
  String title(BuildContext context) => 'Desk note';

  @override
  List<SettingsRow> rows(BuildContext context) => const [
    SettingsRow(_text, label: 'Text'),
    SettingsRow(_everyOutput, label: 'Show on every screen'),
  ];
}

@Provides(ShellSurface)
final class DeskNote implements ShellSurface {
  const DeskNote();

  @override
  String get id => 'desk_note.desktop';

  @override
  ShellSurfaceLayer get layer => ShellSurfaceLayer.desktop;

  @override
  ShellSurfacePlacement? place(ShellSurfaceEnvironment environment) {
    final everyOutput = _everyOutput.read(environment.settings);
    if (!everyOutput && !environment.isMainOutput) return null;
    final area = environment.workArea.deflate(24);
    if (area.isEmpty) return null;
    return ShellSurfacePlacement(
      bounds: Rect.fromLTWH(area.left, area.bottom - 48, area.width, 48),
      visible: !environment.locked && !environment.wallpaperSelectorVisible,
    );
  }

  @override
  Widget build(BuildContext context, {required ShellSurfaceContext surface}) =>
      Consumer(
        builder: (context, ref, _) => Text(
          _text.watch(ref),
          style: ShellText.base.copyWith(
            color: ShellMediaColors.lightForeground,
            fontSize: 20,
          ),
        ),
      );
}
```

- `place` runs for each output and must be pure. It gets the output, the
  work area, the lock and the settings. Return null to leave an output out;
  return `visible: false` to hide the widget and keep its state.
- `build` runs inside Riverpod, so `watch` on an option rebuilds the widget
  when the user changes it in Settings.
- Settings shows the page under Plugins and saves the values in Denial's
  settings document. `SliderOption` and `ChoiceOption` work the same way.
- `layer` is `desktop` (behind windows), `desktopControls` (above the
  overview) or `aboveWindows`.

To replace Denial's own desktop clock with your widget, turn `denial_clock`
off: `denial-plugins remove denial_clock` with Plugin Manager. A Nix-built
shell names its surfaces in `dart_shell/lib/main.dart`; change that list in
the shell's build.

## 3. Tell Nix about it

Add the plugin to `nix/plugins.nix`, under the `ReferenceDesktop` argument
each class goes to (`nix/contracts.nix` lists them):

```nix
desk_note = {
  surfaces = [ "DeskNote()" ];
  settingsPages = [ "DeskNoteSettings()" ];
};
```

`nix flake check` fails when this list and `provides` in `pubspec.yaml`
disagree.

## 4. Check it

On an x86_64 Linux machine (on NixOS, set `DENIAL_SDK_WRAP=steam-run`):

```sh
tools/denial-sdk setup ~/.cache/denial-sdk
tools/denial-sdk check ~/.cache/denial-sdk plugins/desk_note
```

`setup` can start with an empty directory. It uses the official GitHub release
archive and the [fleet SDK patch](../tools/fleet-sdk.patch). Run it again if
the SDK pin or patch changes. CI includes both files in its cache key.

`check` writes a git-ignored `pubspec_overrides.yaml` that points at the SDK,
then formats, analyzes and runs `test/`. Keep logic in plain Dart classes
and Riverpod notifiers, so a test can drive it without a compositor:
`plugins/caffeine/test` overrides the bus, the lock and the settings.

## 5. List it

Add a row to the table in [README.md](../README.md) and a `README.md` in the
plugin's folder. Push; CI runs the same check.
