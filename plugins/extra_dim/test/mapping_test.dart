import 'package:denial_flutter_sdk/brightness.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:extra_dim/extra_dim.dart';
import 'package:extra_dim/src/range.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _output = DisplayOutput(
  monitorId: 3,
  name: 'panel',
  logicalRect: Rect.zero,
  pixelSize: Size.zero,
  scale: 1,
  refreshRate: 60,
);

class _Backlight extends DisplayBrightnessController {
  final writes = <(int, double, bool)>[];
  @override
  DisplayBrightnessState build() =>
      const DisplayBrightnessState(levels: {3: 1}, loading: {});
  @override
  void setLevel(DisplayOutput output, double value) {
    writes.add((output.monitorId, value, false));
    state = state.copyWith(levels: {output.monitorId: value});
  }

  @override
  void commitLevel(DisplayOutput output, double value) {
    writes.add((output.monitorId, value, true));
  }
}

class _Software extends DisplaySoftwareDimmingController {
  final writes = <(int, double, bool)>[];
  @override
  DisplayBrightnessState build() =>
      const DisplayBrightnessState(levels: {}, loading: {});
  void report(double value) => state = state.copyWith(levels: {3: value});
  @override
  void setLevel(DisplayOutput output, double value) {
    writes.add((output.monitorId, value, false));
    report(value);
  }

  @override
  void commitLevel(DisplayOutput output, double value) {
    writes.add((output.monitorId, value, true));
  }
}

void main() {
  test('backlight and dimming meet at 40% and round trip', () {
    expect(ExtraDimRange.levels(0), (backlight: 0.01, dimming: 0.25));
    expect(ExtraDimRange.levels(0.4), (backlight: 0.01, dimming: 1.0));
    expect(ExtraDimRange.levels(1), (backlight: 1.0, dimming: 1.0));
    for (var i = 0; i <= 100; i++) {
      final pair = ExtraDimRange.levels(i / 100);
      expect(
        ExtraDimRange.position(pair.backlight, pair.dimming),
        closeTo(i / 100, 1e-9),
      );
    }
    expect(ExtraDimRange.position(0.7, 0.25), 0);
  });

  test('a rounded echo belongs only to the output that sent it', () {
    const drag = LastDrag(3, 0.2);
    expect(drag.matches(3, 0.01, 0.63), isTrue);
    expect(drag.matches(4, 0.01, 0.63), isFalse);
    expect(drag.matches(3, 0.02, 0.63), isFalse);
  });

  for (final enabled in [false, true]) {
    testWidgets('drag and display dialog with extraDim=$enabled', (
      tester,
    ) async {
      final backlight = _Backlight();
      final software = _Software();
      var subscribed = false;
      BrightnessSliderState? bar;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            shellSettingsProvider.overrideWithBuild(
              (ref, notifier) => ShellSettings.fromJson({
                'appearance': {'extraDim': enabled},
              }),
            ),
            displayBrightnessProvider.overrideWith(() => backlight),
            displaySoftwareDimmingProvider.overrideWith(() {
              subscribed = true;
              return software;
            }),
          ],
          child: DenialLocalizationScope(
            locale: const Locale('en'),
            child: Consumer(
              builder: (context, ref, _) {
                final level = ref.watch(displayBrightnessProvider).levels[3]!;
                bar = const ExtraDimMapping().watch(
                  context,
                  ref,
                  output: _output,
                  brightness: level,
                );
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      expect(bar, isNull);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(Consumer)),
      );
      expect(subscribed, enabled);
      container.read(displaySoftwareDimmingProvider.notifier);
      software.report(1);
      await tester.pump();
      if (!enabled) {
        expect(bar, isNull);
        return;
      }
      expect(bar!.boundary!.at, 0.4);
      expect(bar!.valueText!(0.4), '1%');
      expect(bar!.valueText!(0.2), 'Extra dim 50%');
      expect(bar!.readout!(0.2), '50');
      bar!.onChanged(0.4);
      bar!.onChanged(0.2);
      bar!.onChangeEnd(0.2);
      expect(backlight.writes, [(3, 0.01, false), (3, 0.01, true)]);
      expect(software.writes, [
        (3, 1.0, false),
        (3, 0.625, false),
        (3, 0.625, true),
      ]);
      software.report(0.63);
      await tester.pump();
      expect(bar!.value, 0.2);
      software.report(0.25);
      await tester.pump();
      expect(bar!.value, 0);
      software.report(1);
      await tester.pump();
      expect(bar!.value, 0.4);
    });
  }
}
