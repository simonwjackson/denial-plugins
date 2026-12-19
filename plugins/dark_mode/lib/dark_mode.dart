/// Dark mode: a quick-settings tile for Denial's dark and light look, and a
/// Settings page for its schedule, which the denial-dark-mode service keeps.
@Plugin()
library;

import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'src/options.dart';
import 'src/schedule_status.dart';
import 'src/subtitle.dart';

/// Whether Denial shows its dark look now.
bool _dark(ShellSettings settings) =>
    settings.appearance.colorSchemePreference.effectiveBrightness ==
    Brightness.dark;

/// Switches the look at once. The schedule leaves a change by hand alone
/// until its next sunset, sunrise or set time.
@Provides(ShellQuickTile)
final class DarkModeTile implements ShellQuickTile {
  const DarkModeTile();

  @override
  String get id => 'dark_mode.tile';

  @override
  QuickTileState watch(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final dark = ref.watch(shellSettingsProvider.select(_dark));
    return QuickTileState(
      icon: Icons.dark_mode_rounded,
      title: 'Dark mode',
      subtitle: tileSubtitle(
        schedule: schedule.watch(ref),
        dark: dark,
        status: ref.watch(scheduleStatusProvider),
        words: SubtitleWords(
          on: l10n.commonOn,
          off: l10n.commonOff,
          time: (value) => localizedTime(context, value),
        ),
      ),
      active: dark,
    );
  }

  @override
  void activate(WidgetRef ref) {
    final dark = _dark(ref.read(shellSettingsProvider));
    ref
        .read(shellSettingsProvider.notifier)
        .setColorSchemePreference(
          dark
              ? DesktopColorSchemePreference.preferLight
              : DesktopColorSchemePreference.preferDark,
        );
  }
}

/// Dark mode's page in Settings > Plugins.
@Provides(ShellSettingsPage)
final class DarkModeSettings implements ShellSettingsPage {
  const DarkModeSettings();

  @override
  String get id => 'dark_mode.settings';

  @override
  String title(BuildContext context) => 'Dark mode';

  @override
  List<SettingsRow> rows(BuildContext context) => const [
    SettingsRow(
      schedule,
      label: 'Turn on automatically',
      description:
          'A change in quick settings holds until the next switch, then '
          'the schedule takes over again.',
      choices: {
        'off': 'Never',
        'sun': 'Sunset to sunrise',
        'custom': 'At set times',
      },
    ),
    SettingsRow(
      darkAt,
      label: 'Dark from',
      description: 'For set times. 24-hour, like 19:00.',
    ),
    SettingsRow(
      lightAt,
      label: 'Light from',
      description: 'For set times. 24-hour, like 07:00.',
    ),
  ];
}
