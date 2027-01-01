@Plugin()
library;

import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/status_bar.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'src/fan_mode.dart';
import 'src/limits.dart';
import 'src/panel.dart';
import 'src/power_bus.dart';

const silentModeIcon = Icons.mode_fan_off_rounded;

@Provides(ShellQuickTile)
final class PowerTile
    implements ShellQuickTile, ShellQuickTileRange, ShellQuickTilePanel {
  const PowerTile();
  @override
  String get id => 'power.tile';
  @override
  int get stepCount => positions.length;
  @override
  int? watchStep(WidgetRef ref) => ref.watch(powerProvider).limits?.step;
  @override
  void setStep(WidgetRef ref, int step) {
    final limits = ref.read(powerProvider).limits;
    if (limits != null && step >= 0 && step < stepCount) {
      ref.read(powerProvider.notifier).apply(limits.at(step));
    }
  }

  @override
  QuickTileState watch(BuildContext context, WidgetRef ref) {
    final power = ref.watch(powerProvider);
    final step = power.limits?.step;
    return QuickTileState(
      icon: Icons.speed_rounded,
      title: 'Power',
      subtitle: step == null ? null : '${step + 1} of $stepCount',
      enabled: !power.resetting,
      busy: power.resetting || (step == null && !power.failed),
    );
  }

  @override
  void activate(WidgetRef ref) {}
  @override
  String panelTitle(BuildContext context) => 'Power';
  @override
  Widget buildPanel(BuildContext context, {required VoidCallback close}) =>
      const PowerPanel();
}

/// The status bar's mark while Silent mode is on.
@Provides(ShellStatusMark)
final class SilentModeMark implements ShellStatusMark {
  const SilentModeMark();

  @override
  String get id => 'silent_mode.mark';

  @override
  StatusMarkState? watch(BuildContext context, WidgetRef ref) =>
      isSilent(ref.watch(fanModeProvider))
      ? const StatusMarkState(
          icon: silentModeIcon,
          label: 'Silent mode: the fan is held quiet',
        )
      : null;
}
