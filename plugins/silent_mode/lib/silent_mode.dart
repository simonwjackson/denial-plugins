/// Silent mode: a quick-settings tile and a status-bar mark for the phone's
/// fan mode (the RedMagic 11 Pro's nx809j-fan-mode service).
@Plugin()
library;

import 'dart:async';

import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/status_bar.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'src/fan_mode.dart';

/// The fan held quiet, as one mark: the tile's icon and the status bar's.
const silentModeIcon = Icons.mode_fan_off_rounded;

/// Turns Silent mode on and off. The game slider flips the same state, so
/// the tile follows it.
@Provides(ShellQuickTile)
final class SilentModeTile implements ShellQuickTile {
  const SilentModeTile();

  @override
  String get id => 'silent_mode.tile';

  @override
  QuickTileState watch(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final mode = ref.watch(fanModeProvider);
    return QuickTileState(
      icon: silentModeIcon,
      title: 'Silent mode',
      subtitle: switch (mode) {
        FanModeUnavailable() => l10n.commonError,
        _ when isSilent(mode) => 'Quiet fan',
        _ => l10n.commonOff,
      },
      active: isSilent(mode),
      enabled: mode is! FanModeSwitching && mode is! FanModeLoading,
      busy: mode is FanModeSwitching || mode is FanModeLoading,
    );
  }

  @override
  void activate(WidgetRef ref) {
    unawaited(ref.read(fanModeProvider.notifier).toggle());
  }
}

/// The status bar's mark while Silent mode is on.
@Provides(ShellStatusIndicator)
final class SilentModeIndicator implements ShellStatusIndicator {
  const SilentModeIndicator();

  @override
  String get id => 'silent_mode.indicator';

  @override
  StatusIndicatorState? watch(BuildContext context, WidgetRef ref) =>
      isSilent(ref.watch(fanModeProvider))
      ? const StatusIndicatorState(
          icon: silentModeIcon,
          label: 'Silent mode: the fan is held quiet',
        )
      : null;
}
