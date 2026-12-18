/// Caffeine: a quick-settings tile that keeps the display awake.
@Plugin()
library;

import 'dart:async';

import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_sdk/composition.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'src/caffeine_controller.dart';
import 'src/options.dart';

/// While on, the tile holds an `org.freedesktop.ScreenSaver` inhibit, so the
/// display does not turn off, lock or suspend when idle.
@Provides(ShellQuickTile)
final class CaffeineTile implements ShellQuickTile {
  const CaffeineTile();

  @override
  String get id => 'caffeine.tile';

  @override
  QuickTileState watch(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final caffeine = ref.watch(caffeineProvider);
    return QuickTileState(
      icon: Icons.coffee_rounded,
      title: 'Caffeine',
      subtitle: switch (caffeine) {
        CaffeineOn() || CaffeineStopping() => l10n.commonOn,
        CaffeineOff() || CaffeineStarting() => l10n.commonOff,
        CaffeineFailed() => l10n.commonError,
      },
      active: caffeine is CaffeineOn || caffeine is CaffeineStopping,
      enabled: caffeine is! CaffeineStarting && caffeine is! CaffeineStopping,
      busy: caffeine is CaffeineStarting || caffeine is CaffeineStopping,
    );
  }

  @override
  void activate(WidgetRef ref) {
    unawaited(ref.read(caffeineProvider.notifier).toggle());
  }
}

/// Caffeine's page in Settings > Plugins.
@Provides(ShellSettingsPage)
final class CaffeineSettings implements ShellSettingsPage {
  const CaffeineSettings();

  @override
  String get id => 'caffeine.settings';

  @override
  String title(BuildContext context) => 'Caffeine';

  @override
  List<SettingsRow> rows(BuildContext context) => const [
    SettingsRow(
      offWithScreen,
      label: 'Turn off when the screen turns off',
      description:
          'Caffeine turns off when the phone locks. After the power key, '
          'that is when the screen-off lock delay ends.',
    ),
  ];
}
