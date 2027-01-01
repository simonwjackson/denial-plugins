import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:power/src/fan_mode.dart';
import 'package:power/src/limits.dart';
import 'package:power/src/panel.dart';
import 'package:power/src/power_bus.dart';

final _power = PowerState(
  actual: Snapshot(const Limits(75, (low: 5, high: 95), (low: 20, high: 80)), [
    Ceiling({
      'id': 'gpu',
      'current': 600000,
      'steps': [300000, 600000, 900000],
    }),
  ]),
);

/// The panel as Denial opens it: the shell theme above it, and Flutter's own
/// light Material theme.
Widget _panel(ShellThemeData shell) => ProviderScope(
  overrides: [
    powerProvider.overrideWithBuild((_, _) => _power),
    fanModeProvider.overrideWithBuild((_, _) => const FanModeSilent()),
  ],
  child: MaterialApp(
    home: ShellTheme(
      data: shell,
      child: const SingleChildScrollView(child: PowerPanel()),
    ),
  ),
);

void main() {
  Color ink(WidgetTester tester, String text) => tester
      .widget<RichText>(
        find
            .descendant(
              of: find.text(text).first,
              matching: find.byType(RichText),
            )
            .first,
      )
      .text
      .style!
      .color!;
  Color fill(WidgetTester tester, String text) => tester
      .widget<Material>(
        find
            .ancestor(
              of: find.text(text).first,
              matching: find.byType(Material),
            )
            .first,
      )
      .color!;

  for (final (before, colors) in [
    (ShellColorScheme.light, ShellColorScheme.dark),
    (ShellColorScheme.dark, ShellColorScheme.light),
  ]) {
    final name = colors.brightness.name;
    testWidgets('a $name shell theme colours the panel, also an open one', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_panel(ShellThemeData(colors: before)));
      await tester.pumpAndSettle();
      final shell = ShellThemeData(
        colors: colors,
        accent: const Color(0xff2e7d32),
      );
      final card = shell.surface(ShellSurfaceTier.tier1);
      final control = shell.surface(ShellSurfaceTier.tier2);
      await tester.pumpWidget(_panel(shell));
      await tester.pumpAndSettle();

      for (final inCard in ['Silent', 'CPU', 'Low', 'GPU', 'Power']) {
        expect(fill(tester, inCard), card, reason: '$name card of $inCard');
        expect(ink(tester, inCard), colors.panelText, reason: '$name $inCard');
      }
      for (final small in [
        'Set the low and high ends of the slider for each speed range.',
        'Ceilings at this level',
      ]) {
        expect(
          ink(tester, small),
          colors.textSecondary,
          reason: '$name $small',
        );
        for (final ground in [colors.panelBackground, card]) {
          expect(
            shellContrast(colors.textSecondary, ground.withValues(alpha: 1)),
            greaterThan(4.5),
            reason: '$name $small',
          );
        }
      }

      expect(fill(tester, '4'), colors.panelText, reason: '$name chosen level');
      expect(
        ink(tester, '4'),
        colors.panelBackground.withValues(alpha: 1),
        reason: '$name chosen level',
      );
      expect(fill(tester, '1'), control, reason: '$name other level');
      expect(ink(tester, '1'), colors.panelText, reason: '$name other level');
      expect(fill(tester, 'Restore defaults'), card, reason: '$name button');
      expect(ink(tester, 'Restore defaults'), colors.panelText);

      expect(
        find.byType(Slider).first,
        paints
          ..rect(color: colors.brightnessTrack)
          ..rect(color: shell.level)
          ..rrect(color: colors.panelBackground.withValues(alpha: 1))
          ..rrect(color: colors.panelText),
        reason: '$name slider',
      );
      expect(
        find.byType(Switch),
        paints
          ..rrect(color: shell.onMark)
          ..rrect(color: Colors.transparent)
          ..rrect(color: shell.onMarkInk),
        reason: '$name switch',
      );
    });
  }
}
