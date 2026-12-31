@Plugin()
library;

import 'package:denial_flutter_sdk/brightness.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'src/range.dart';

@Provides(ShellBrightnessMapping)
final class ExtraDimMapping implements ShellBrightnessMapping {
  const ExtraDimMapping();

  static final _last = Expando<LastDrag>();

  @override
  BrightnessSliderState? watch(
    BuildContext context,
    WidgetRef ref, {
    required DisplayOutput output,
    required double brightness,
  }) {
    final enabled = ref.watch(
      shellSettingsProvider.select((s) => s.appearance.extraDim),
    );
    final id = output.monitorId;
    final dimming = enabled
        ? ref.watch(displaySoftwareDimmingProvider.select((s) => s.levels[id]))
        : null;
    if (dimming == null) {
      _last[context] = null;
      return null;
    }

    final last = _last[context];
    if (last != null && !last.matches(id, brightness, dimming)) {
      _last[context] = null;
    }
    final label = context.l10n.quickSettingsExtraDim;
    final backlight = ref.read(displayBrightnessProvider.notifier);
    final software = ref.read(displaySoftwareDimmingProvider.notifier);
    void apply(double value, {required bool commit}) {
      _last[context] = LastDrag(id, value);
      final levels = ExtraDimRange.levels(value);
      if (commit) {
        software.commitLevel(output, levels.dimming);
        backlight.commitLevel(output, levels.backlight);
      } else {
        software.setLevel(output, levels.dimming);
        // Don't keep asking for minimum during a drag below the stop.
        if (ref.read(displayBrightnessProvider).levels[id] !=
            levels.backlight) {
          backlight.setLevel(output, levels.backlight);
        }
      }
    }

    return BrightnessSliderState(
      value:
          _last[context]?.position ??
          ExtraDimRange.position(brightness, dimming),
      boundary: const BrightnessBoundary(
        at: ExtraDimRange.stop,
        belowIcon: Icons.dark_mode_rounded,
      ),
      readout: ExtraDimRange.readout,
      valueText: (value) {
        final percent = '${ExtraDimRange.readout(value)}%';
        return value < ExtraDimRange.stop ? '$label $percent' : percent;
      },
      onChanged: (value) => apply(value, commit: false),
      onChangeEnd: (value) => apply(value, commit: true),
    );
  }
}
