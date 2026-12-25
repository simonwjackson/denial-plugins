import 'dart:io';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tailscale/src/local_api.dart';
import 'package:tailscale/src/tailscale_bus.dart';
import 'package:tailscale/tailscale.dart';

import 'fake_tailscaled.dart';

/// The tile and the Settings page at once, as the shell has them: both
/// follow the one stream.
final class Host extends ConsumerWidget {
  const Host({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tile = const TailscaleTile().watch(context, ref);
    final page = const TailscaleSettings().watchRows(context, ref);
    return ListView(
      children: [
        Text('tile: ${tile.subtitle}'),
        for (final row in page) Text('${row.label}: ${row.option.initial}'),
      ],
    );
  }
}

void main() {
  late FakeTailscaled daemon;
  late ProviderContainer container;

  /// The app around the test's content, with the provider scope that stays
  /// mounted, as the shell's does.
  Widget app(Widget home) => UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    ),
  );

  Future<void> start(WidgetTester tester) async {
    HttpOverrides.global = null;
    daemon = (await tester.runAsync(FakeTailscaled.start))!;
    container = ProviderContainer(
      overrides: [
        localApiProvider.overrideWithValue(LocalApi(socket: daemon.socket)),
      ],
    );
    await tester.pumpWidget(app(const Host()));
  }

  bool shows(String text) => find.text(text).evaluate().isNotEmpty;

  /// Lets the socket answer in real time, then rebuilds, until [done].
  Future<void> settle(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 500 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(done(), isTrue);
  }

  /// Gives the socket [ms] of real time, without waiting for anything.
  Future<void> idle(WidgetTester tester, {int ms = 200}) async {
    await tester.runAsync(
      () => Future<void>.delayed(Duration(milliseconds: ms)),
    );
    await tester.pump();
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.runAsync(daemon.stop);
  }

  testWidgets('one stream for the tile and the page, read once at start', (
    tester,
  ) async {
    await start(tester);
    await settle(tester, () => shows('tile: Connected'));
    await settle(tester, () => shows('Status: Connected'));
    expect(daemon.busMasks, ['$ipnBusMask']);
    expect(ipnBusMask, 270);
    expect(daemon.statusReads, 1);
    await stop(tester);
  });

  testWidgets('nothing changing: no timer fires and nothing is read', (
    tester,
  ) async {
    await start(tester);
    await settle(tester, () => shows('tile: Connected'));
    final reads = daemon.statusReads;

    // Five minutes on the test clock: a periodic timer would fire here.
    await tester.pump(const Duration(minutes: 5));
    await idle(tester);
    expect(daemon.statusReads, reads);

    // Engine statistics change nothing the plugin shows.
    await tester.runAsync(
      () => daemon.notify({
        'Engine': {'RBytes': 1, 'WBytes': 2},
      }),
    );
    await idle(tester);
    expect(daemon.statusReads, reads);
    expect(daemon.busMasks, hasLength(1));
    await stop(tester);
  });

  testWidgets('a change made elsewhere reaches the tile and the page', (
    tester,
  ) async {
    await start(tester);
    await settle(tester, () => shows('tile: Connected'));
    final reads = daemon.statusReads;

    await tester.runAsync(
      () => daemon.setFromElsewhere({'WantRunning': false}),
    );
    await settle(tester, () => shows('tile: Off'));
    expect(shows('Status: Disconnected'), isTrue);

    await tester.runAsync(
      () =>
          daemon.setFromElsewhere({'WantRunning': true, 'ExitNodeID': 'nAKA'}),
    );
    await settle(tester, () => shows('tile: via aka'));
    expect(shows('Exit node: aka'), isTrue);
    expect(daemon.statusReads, reads + 2);
    await stop(tester);
  });

  testWidgets('a restarted tailscaled is followed again after a second', (
    tester,
  ) async {
    await start(tester);
    await settle(tester, () => shows('tile: Connected'));

    await tester.runAsync(daemon.dropBuses);
    await settle(tester, () => shows('tile: Unavailable'));
    await idle(tester);
    expect(daemon.busMasks, hasLength(1));

    await tester.pump(reconnectFirst);
    await settle(tester, () => shows('tile: Connected'));
    expect(daemon.busMasks, hasLength(2));
    await stop(tester);
  });

  testWidgets('without the socket it tries again with longer waits', (
    tester,
  ) async {
    await start(tester);
    await settle(tester, () => shows('tile: Connected'));

    await tester.runAsync(daemon.goAway);
    await settle(tester, () => shows('tile: Unavailable'));
    // The first try, after one second, finds no socket.
    await tester.pump(reconnectFirst);
    await idle(tester);
    expect(shows('tile: Unavailable'), isTrue);

    await tester.runAsync(daemon.comeBack);
    // The next try waits two seconds: one is not enough.
    await tester.pump(reconnectFirst);
    await idle(tester);
    expect(daemon.busMasks, hasLength(1));
    await tester.pump(reconnectFirst);
    await settle(tester, () => shows('tile: Connected'));
    expect(daemon.busMasks, hasLength(2));
    await stop(tester);
  });

  testWidgets('the stream closes when nothing watches', (tester) async {
    await start(tester);
    await settle(tester, () => shows('tile: Connected'));
    expect(daemon.openBuses, 1);

    // Quick settings closes: the tile goes, the shell's scope stays.
    await tester.pumpWidget(app(const SizedBox.shrink()));
    // The fake notices a client that left when it next writes to it.
    for (var i = 0; i < 100 && daemon.openBuses > 0; i++) {
      // Riverpod disposes the stream's provider on a later frame.
      await tester.pump();
      await tester.runAsync(() async {
        await daemon.notify({'Engine': <String, Object?>{}});
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
    }
    expect(container.exists(tailscaleBusProvider), isFalse);
    expect(daemon.openBuses, 0);
    container.dispose();
    await tester.runAsync(daemon.stop);
  });
}
