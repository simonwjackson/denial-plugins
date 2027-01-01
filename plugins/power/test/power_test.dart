import 'dart:convert';

import 'package:dbus/dbus.dart';
import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:power/power.dart';
import 'package:power/src/fan_mode.dart';
import 'package:power/src/limits.dart';
import 'package:power/src/power_bus.dart';

import 'fan_mode_service.dart';

class _Power extends DBusObject {
  _Power() : super(powerPath);
  List<int> values = [75, 5, 95, 20, 80];
  bool refuse = false;
  bool waiting = false;
  String get message => jsonEncode({
    'level': values[0],
    'cpuLow': values[1],
    'cpuHigh': values[2],
    'gpuLow': values[3],
    'gpuHigh': values[4],
    'domains': [
      {
        'id': 'policy0',
        'current': 537600,
        if (waiting) 'waiting': true,
        'steps': [384000, 537600, 691200],
        'cpus': [0, 1, 2],
      },
      {
        'id': 'gpu',
        'current': 600000,
        'steps': [300000, 600000, 900000],
      },
    ],
  });
  Future<void> notify() =>
      emitSignal(powerName, 'Changed', [DBusString(message)]);
  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.name == 'Apply') {
      if (refuse) return DBusMethodErrorResponse.accessDenied('refused');
      values = call.values.map((v) => v.asUint32()).toList();
    } else if (call.name == 'Reset') {
      values = [100, 0, 100, 0, 100];
    } else if (call.name != 'GetState') {
      return DBusMethodErrorResponse.unknownMethod();
    }
    if (call.name != 'GetState') await notify();
    return DBusMethodSuccessResponse([DBusString(message)]);
  }
}

void main() {
  test('a ceiling that waits changes neither the step nor the note', () {
    final service = _Power()
      ..values = [25, 60, 100, 0, 100]
      ..waiting = true;
    final waits = Snapshot.parse(service.message);
    expect(waits.limits.step, 1);
    expect(waits.domains.first.waiting, isTrue);
    expect(waits.domains.last.waiting, isFalse);
    expect(waits.domains.any((d) => d.outside(waits.limits)), isFalse);
    service.waiting = false;
    final settled = Snapshot.parse(service.message);
    expect(settled.domains.first.outside(settled.limits), isTrue);
  });

  test('crossing a bound moves its partner but not the other domain', () {
    const limits = Limits(75, (low: 0, high: 60), (low: 20, high: 90));
    expect(limits.adjust(graphics: false, low: true, value: 73).arguments, [
      75,
      73,
      73,
      20,
      90,
    ]);
    expect(limits.adjust(graphics: true, low: false, value: 3).arguments, [
      75,
      0,
      60,
      3,
      3,
    ]);
  });

  testWidgets(
    'range, limits and reset follow the bus independently of Silent',
    (tester) async {
      final bus = (await tester.runAsync(PrivateBus.start))!;
      final service = _Power();
      late DBusClient server;
      final fan = InMemoryFanModeService();
      await tester.runAsync(() async {
        server = bus.connect();
        await server.registerObject(service);
        await server.requestName(powerName);
      });
      final container = ProviderContainer(
        overrides: [
          powerBusProvider.overrideWithValue(bus.connect),
          fanModeBusProvider.overrideWithValue(bus.connect),
        ],
      );
      await tester.runAsync(() async {
        container.read(powerProvider);
        container.read(fanModeProvider);
      });
      const tile = PowerTile();
      late WidgetRef host;
      IconData? icon;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Consumer(
                  builder: (context, ref, _) {
                    host = ref;
                    icon = tile.watch(context, ref).icon;
                    return Column(
                      children: [
                        Text('step ${tile.watchStep(ref)}'),
                        if (const SilentModeMark().watch(context, ref) != null)
                          const Text('mark'),
                        tile.buildPanel(context, close: () {}),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
      Future<void> settle(bool Function() ready) async {
        for (var i = 0; i < 200 && !ready(); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }
        expect(ready(), isTrue);
      }

      bool shows(String text) => find.text(text).evaluate().isNotEmpty;
      await settle(
        () =>
            shows('step 3') &&
            container.read(fanModeProvider) is FanModeUnavailable,
      );
      expect(find.byType(Switch), findsNothing);
      expect(find.byType(Slider), findsNWidgets(4));
      expect(
        shows('CPU 0–2') && shows('537.6 MHz') && shows('600 MHz'),
        isTrue,
      );
      // The name that a theme draws its gauge under.
      expect(ShellIconMeanings.of(icon!)?.meaning, 'power-performance');
      service.waiting = true;
      for (var i = 0; i < 5; i++) {
        tile.setStep(host, i);
        await settle(
          () =>
              service.values.first == i * 25 &&
              container.read(powerProvider).pending == null,
        );
        expect(container.read(powerProvider).limits?.step, i);
        expect(container.read(powerProvider).failed, isFalse);
      }
      service.waiting = false;
      final sliders = tester.widgetList<Slider>(find.byType(Slider)).toList();
      sliders.first.onChanged!(31);
      await tester.pump();
      tester.widgetList<Slider>(find.byType(Slider)).last.onChanged!(74);
      await settle(() => container.read(powerProvider).pending == null);
      expect(service.values, [100, 31, 95, 20, 74]);
      service.values[0] = 50;
      await tester.runAsync(service.notify);
      await settle(() => shows('step 2'));
      service.refuse = true;
      tile.setStep(host, 0);
      await settle(
        () => container.read(powerProvider).failed && shows('step 2'),
      );
      final client = (await tester.runAsync(() => fan.serve(bus)))!;
      await settle(() => shows('Silent'));
      await tester.tap(find.byType(Switch));
      await settle(() => shows('mark'));
      await tester.ensureVisible(find.text('Restore defaults'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restore defaults'));
      await settle(() => shows('step 4'));
      expect(service.values, [100, 0, 100, 0, 100]);
      expect(fan.mode, 'silent');
      await tester.runAsync(() => fan.setFromElsewhere('normal'));
      await settle(() => !shows('mark'));
      fan.refuse = true;
      await tester.ensureVisible(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await settle(
        () =>
            fan.calls.length == 2 &&
            container.read(fanModeProvider) is FanModeNormal,
      );
      expect(shows("mark"), isFalse);
      expect(fan.calls, ['Toggle', 'Toggle']);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        container.dispose();
        await client.close();
        await server.close();
        await bus.close();
      });
    },
  );
}
