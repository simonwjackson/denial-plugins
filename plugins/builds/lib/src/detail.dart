import 'package:denial_flutter_sdk/quick_tile_detail.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'build_switch.dart';
import 'launcher.dart';
import 'settings_rows.dart';
import 'words.dart';

const buildsIcon = Icons.construction_rounded;

/// The panel: how this device stands, why, what runs here and when it
/// switches off. Its rules are on the page behind More settings. [time]
/// writes a moment for the user.
QuickTileDetail buildsDetail(
  LauncherState launcher,
  LauncherAnswer? problem,
  String Function(DateTime at) time,
) => QuickTileDetail(
  title: buildsName,
  settingsPageId: buildsSettingsPageId,
  loading: launcher is LauncherAsked,
  message: switch (launcher) {
    LauncherAsked() => null,
    LauncherGone() => const QuickTileDetailMessage(
      icon: Icons.cloud_off_rounded,
      title: 'The build launcher is not running',
      body: launcherGone,
    ),
    LauncherKnown(:final now) => QuickTileDetailMessage(
      icon: switch (now) {
        BuildSwitch(tested: false) => Icons.thermostat_rounded,
        BuildSwitch(on: false) => Icons.power_settings_new_rounded,
        BuildSwitch(running: > 0) => buildsIcon,
        BuildSwitch(accepts: true) => Icons.check_circle_outline_rounded,
        _ => Icons.hourglass_empty_rounded,
      },
      title: stateTitle(now),
      body: [
        if (problem != null) problemLine(problem),
        stateBody(now, time),
      ].join('\n'),
    ),
  },
);
