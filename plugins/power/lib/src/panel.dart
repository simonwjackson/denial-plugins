import 'dart:async';

import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'fan_mode.dart';
import 'limits.dart';
import 'panel_theme.dart';
import 'power_bus.dart';

class PowerPanel extends StatelessWidget {
  const PowerPanel({super.key});

  @override
  Widget build(BuildContext context) =>
      const ShellPanelTheme(child: _PowerControls());
}

class _PowerControls extends ConsumerWidget {
  const _PowerControls();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final power = ref.watch(powerProvider);
    final controller = ref.read(powerProvider.notifier);
    final fan = ref.watch(fanModeProvider);
    final actual = power.actual;
    final limits = power.limits;
    final space = context.shellTheme.space(ShellDensity.of(context));
    final small = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: space.gapGroup,
      children: [
        if (fan is FanModeSilent ||
            fan is FanModeNormal ||
            fan is FanModeSwitching)
          _Group([
            _line(
              'Silent',
              Switch(
                value: isSilent(fan),
                onChanged: fan is FanModeSwitching
                    ? null
                    : (_) => unawaited(
                        ref.read(fanModeProvider.notifier).toggle(),
                      ),
              ),
            ),
          ]),
        if (power.failed)
          Text(
            actual == null
                ? 'Power is unavailable.'
                : 'Power did not change. Check the ceilings below.',
          ),
        if (actual == null || limits == null) ...[
          if (power.failed)
            TextButton(
              onPressed: controller.refresh,
              child: const Text('Try again'),
            )
          else
            const Center(child: CircularProgressIndicator()),
        ] else ...[
          Text(
            'Set the low and high ends of the slider for each speed range.',
            style: small,
          ),
          for (final graphics in [false, true])
            _Bounds(
              graphics: graphics,
              limits: limits,
              onChanged: power.resetting ? null : controller.apply,
            ),
          _Group([
            _line('Power', Text('${limits.step + 1} of ${positions.length}')),
            LayoutBuilder(
              builder: (context, size) {
                final width =
                    (size.maxWidth - 6 * (positions.length - 1)) /
                    positions.length;
                final theme = context.shellTheme;
                final ink = theme.colors.panelText;
                final ground = theme.colors.panelBackground.withValues(
                  alpha: 1,
                );
                return Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i < positions.length; i++)
                      Semantics(
                        selected: i == limits.step,
                        child: SizedBox(
                          width: width.clamp(48, double.infinity),
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              padding: EdgeInsets.zero,
                              backgroundColor: i == limits.step
                                  ? ink
                                  : theme.surface(ShellSurfaceTier.tier2),
                              foregroundColor: i == limits.step
                                  ? theme.inkOn(ground, [ink])
                                  : ink,
                            ),
                            onPressed: power.resetting
                                ? null
                                : () => controller.apply(limits.at(i)),
                            child: Text('${i + 1}'),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            Text('Ceilings at this level', style: small),
            for (final domain in actual.domains)
              _line(
                domain.label,
                Text(
                  '${domain.frequency}${domain.outside(actual.limits) ? ' *' : ''}',
                ),
              ),
            if (actual.domains.any((d) => d.outside(actual.limits)))
              Text('* No step fits. Showing the nearest one.', style: small),
          ]),
          FilledButton.tonal(
            onPressed: power.resetting ? null : controller.reset,
            child: const Text('Restore defaults'),
          ),
        ],
      ],
    );
  }
}

Widget _line(String label, Widget value) => Wrap(
  alignment: WrapAlignment.spaceBetween,
  crossAxisAlignment: WrapCrossAlignment.center,
  spacing: 8,
  children: [Text(label), value],
);

class _Group extends StatelessWidget {
  const _Group(this.children);
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final space = theme.space(ShellDensity.of(context));
    return Material(
      color: theme.surface(ShellSurfaceTier.tier1),
      // The card radius that Denial rounds the panel around.
      borderRadius: theme.borderRadius(20),
      child: Padding(
        padding: EdgeInsets.all(space.sm),
        child: Column(
          spacing: space.s,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

class _Bounds extends StatelessWidget {
  const _Bounds({
    required this.graphics,
    required this.limits,
    required this.onChanged,
  });
  final bool graphics;
  final Limits limits;
  final ValueChanged<Limits>? onChanged;

  @override
  Widget build(BuildContext context) {
    final name = graphics ? 'GPU' : 'CPU';
    final range = graphics ? limits.gpu : limits.cpu;
    Widget bound(bool low) {
      final label = low ? 'Low' : 'High';
      final percent = low ? range.low : range.high;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _line(label, Text('$percent%')),
          Semantics(
            label: '$name $label',
            child: Slider(
              value: percent.toDouble(),
              max: 100,
              semanticFormatterCallback: (v) => '${v.round()}%',
              onChanged: onChanged == null
                  ? null
                  : (v) => onChanged!(
                      limits.adjust(
                        graphics: graphics,
                        low: low,
                        value: v.round(),
                      ),
                    ),
            ),
          ),
        ],
      );
    }

    return _Group([
      Text(name, style: Theme.of(context).textTheme.titleLarge),
      LayoutBuilder(
        builder: (context, size) {
          final pair =
              size.maxWidth >=
              2 * MediaQuery.textScalerOf(context).scale(112) + 16;
          return Wrap(
            spacing: 16,
            children: [
              for (final low in [true, false])
                SizedBox(
                  width: pair ? (size.maxWidth - 16) / 2 : size.maxWidth,
                  child: bound(low),
                ),
            ],
          );
        },
      ),
    ]);
  }
}
