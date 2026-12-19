import 'package:dbus/dbus.dart';
import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/status_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:silent_mode/silent_mode.dart';
import 'package:silent_mode/src/fan_mode.dart';

import 'fan_mode_service.dart';

/// Hosts the tile as the shade does and the mark as the status bar does.
final class Host extends ConsumerWidget {
  const Host({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tile = const SilentModeTile().watch(context, ref);
    final mark = const SilentModeIndicator().watch(context, ref);
    return Column(
      children: [
        GestureDetector(
          onTap: tile.enabled
              ? () => const SilentModeTile().activate(ref)
              : null,
          child: Text(tile.title),
        ),
        Text('subtitle: ${tile.subtitle}'),
        Text(tile.active ? 'active' : 'inactive'),
        Text(tile.enabled ? 'enabled' : 'disabled'),
        if (mark case final StatusIndicatorState mark) ...[
          Icon(mark.icon),
          Text(mark.label),
        ],
      ],
    );
  }
}

void main() {
  late PrivateBus bus;
  late InMemoryFanModeService service;
  late DBusClient serviceClient;
  late ProviderContainer container;

  Future<void> start(WidgetTester tester, {String mode = 'normal'}) async {
    bus = (await tester.runAsync(PrivateBus.start))!;
    service = InMemoryFanModeService(mode: mode);
    serviceClient = (await tester.runAsync(() => service.serve(bus)))!;
    container = ProviderContainer(
      overrides: [fanModeBusProvider.overrideWithValue(bus.connect)],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Center(child: Host()),
        ),
      ),
    );
  }

  /// Lets the bus answer in real time, then rebuilds.
  Future<void> settle(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 500 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(done(), isTrue);
  }

  bool shows(String text) => find.text(text).evaluate().isNotEmpty;

  /// The tile reads [subtitle] and takes taps: the first read is done.
  bool ready(String subtitle) =>
      shows('subtitle: $subtitle') && shows('enabled');

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      container.dispose();
      await serviceClient.close();
      await bus.close();
    });
  }

  testWidgets('the tile turns Silent mode on and off, with the mark', (
    tester,
  ) async {
    await start(tester);
    await settle(tester, () => ready('Off'));
    expect(find.text('inactive'), findsOneWidget);
    expect(find.byIcon(silentModeIcon), findsNothing);

    await tester.tap(find.text('Silent mode'));
    await settle(tester, () => ready('Quiet fan'));
    expect(find.text('active'), findsOneWidget);
    expect(find.byIcon(silentModeIcon), findsOneWidget);
    expect(find.text('Silent mode: the fan is held quiet'), findsOneWidget);
    expect(service.mode, 'silent');

    await tester.tap(find.text('Silent mode'));
    await settle(tester, () => ready('Off'));
    expect(find.byIcon(silentModeIcon), findsNothing);
    expect(service.calls, ['Toggle', 'Toggle']);
    await stop(tester);
  });

  testWidgets('a change from the slider reaches the tile and the mark', (
    tester,
  ) async {
    await start(tester, mode: 'silent');
    await settle(tester, () => ready('Quiet fan'));
    expect(find.byIcon(silentModeIcon), findsOneWidget);

    await tester.runAsync(() => service.setFromElsewhere('normal'));
    await settle(tester, () => ready('Off'));
    expect(find.byIcon(silentModeIcon), findsNothing);

    await tester.runAsync(() => service.setFromElsewhere('silent'));
    await settle(tester, () => ready('Quiet fan'));
    expect(service.calls, isEmpty);
    await stop(tester);
  });

  testWidgets('a refused toggle keeps the mode the service has', (
    tester,
  ) async {
    await start(tester);
    await settle(tester, () => ready('Off'));
    service.refuse = true;

    await tester.tap(find.text('Silent mode'));
    await settle(tester, () => service.calls.isNotEmpty);
    await settle(tester, () => ready('Off'));
    expect(find.text('inactive'), findsOneWidget);
    expect(service.mode, 'normal');
    await stop(tester);
  });

  testWidgets('without the service the tile says so and shows no mark', (
    tester,
  ) async {
    bus = (await tester.runAsync(PrivateBus.start))!;
    container = ProviderContainer(
      overrides: [fanModeBusProvider.overrideWithValue(bus.connect)],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Center(child: Host()),
        ),
      ),
    );
    await settle(tester, () => shows('subtitle: Error'));
    expect(find.byIcon(silentModeIcon), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      container.dispose();
      await bus.close();
    });
  });

  test('the tile and the mark have the ids the shell keeps', () {
    expect(const SilentModeTile().id, 'silent_mode.tile');
    expect(const SilentModeIndicator().id, 'silent_mode.indicator');
    expect(const SilentModeTile(), isA<ShellQuickTile>());
  });
}
