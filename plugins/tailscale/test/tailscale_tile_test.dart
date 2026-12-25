import 'dart:io';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/quick_tile_detail.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tailscale/src/local_api.dart';
import 'package:tailscale/src/tailscale_controller.dart';
import 'package:tailscale/tailscale.dart';

import 'fake_tailscaled.dart';

/// Hosts the tile as quick settings does and its panel as the shade's popup
/// does: a tap on the title calls activate, a tap on a row's title calls
/// activateDetailRow with its id.
final class Host extends ConsumerWidget {
  const Host({super.key});

  static const tile = TailscaleTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = tile.watch(context, ref);
    final detail = tile.watchDetail(context, ref);
    return ListView(
      children: [
        GestureDetector(
          onTap: state.enabled ? () => tile.activate(ref) : null,
          child: Text(state.title),
        ),
        Text('subtitle: ${state.subtitle}'),
        Text(state.active ? 'active' : 'inactive'),
        Text(state.busy ? 'busy' : 'idle'),
        if (detail.message case final message?)
          Text('message: ${message.title}'),
        for (final section in detail.sections)
          for (final QuickTileDetailRow row in section.rows)
            GestureDetector(
              onTap: row.enabled
                  ? () => tile.activateDetailRow(ref, row.id)
                  : null,
              child: Text(
                'row ${row.title}${row.selected ? ' (chosen)' : ''}'
                '${row.enabled ? '' : ' (disabled)'}',
              ),
            ),
      ],
    );
  }
}

void main() {
  late FakeTailscaled daemon;
  late ProviderContainer container;

  Future<void> start(WidgetTester tester, {String? socket}) async {
    // The test binding answers every HttpClient request with 400; the tile
    // talks to a real (fake) daemon on a Unix socket.
    HttpOverrides.global = null;
    daemon = (await tester.runAsync(FakeTailscaled.start))!;
    container = ProviderContainer(
      overrides: [
        localApiProvider.overrideWithValue(
          LocalApi(socket: socket ?? daemon.socket),
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Host(),
        ),
      ),
    );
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

  /// The tile reads [subtitle] and no change is on its way.
  /// The stream can show a change before the change itself finishes, so
  /// this also waits until no change is on its way.
  bool ready(String subtitle) =>
      shows('subtitle: $subtitle') &&
      shows('idle') &&
      container.read(tailscaleChangesProvider).pending == null;

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.runAsync(daemon.stop);
  }

  testWidgets('a tap disconnects and connects, as down and up do', (
    tester,
  ) async {
    await start(tester);
    await settle(tester, () => ready('Connected'));
    expect(find.text('active'), findsOneWidget);
    expect(daemon.hosts, {'local-tailscaled.sock'});

    await tester.tap(find.text('Tailscale'));
    await settle(tester, () => ready('Off'));
    expect(find.text('inactive'), findsOneWidget);
    expect(daemon.prefs['WantRunning'], false);
    expect(find.text('message: Tailscale is off'), findsOneWidget);
    expect(find.textContaining('row '), findsNothing);

    await tester.tap(find.text('Tailscale'));
    await settle(tester, () => ready('Connected'));
    expect(daemon.edits, [
      {'WantRunningSet': true, 'WantRunning': false},
      {'WantRunningSet': true, 'WantRunning': true},
    ]);
    await stop(tester);
  });

  testWidgets('the panel picks the exit node, None first', (tester) async {
    await start(tester);
    await settle(tester, () => ready('Connected'));
    final rows = find
        .textContaining('row ')
        .evaluate()
        .map((element) => (element.widget as Text).data)
        .toList();
    expect(rows, [
      'row None (chosen)',
      'row aka',
      'row rakku (disabled)',
      'row Allow LAN access (disabled)',
    ]);

    await tester.tap(find.text('row aka'));
    await settle(tester, () => ready('via aka'));
    expect(daemon.prefs['ExitNodeID'], 'nAKA');
    expect(find.text('row aka (chosen)'), findsOneWidget);
    expect(find.text('row None'), findsOneWidget);

    await tester.tap(find.text('row Allow LAN access'));
    await settle(
      tester,
      () =>
          shows('row Allow LAN access (chosen)') &&
          container.read(tailscaleChangesProvider).pending == null,
    );
    expect(daemon.prefs['ExitNodeAllowLANAccess'], true);

    await tester.tap(find.text('row None'));
    await settle(tester, () => ready('Connected'));
    expect(daemon.prefs['ExitNodeID'], '');
    expect(daemon.edits.last, {
      'ExitNodeIDSet': true,
      'ExitNodeID': '',
      'ExitNodeIPSet': true,
      'ExitNodeIP': '',
      'AutoExitNodeSet': true,
      'AutoExitNode': '',
    });
    await stop(tester);
  });

  testWidgets('a refused change says how to allow it', (tester) async {
    await start(tester);
    await settle(tester, () => ready('Connected'));
    daemon.refuse = true;

    await tester.tap(find.text('row aka'));
    await settle(tester, () => ready('Not allowed'));
    expect(find.text('message: Not allowed'), findsOneWidget);
    expect(daemon.prefs['ExitNodeID'], '');

    await tester.tap(find.text('Tailscale'));
    await settle(tester, () => daemon.edits.length == 2);
    await settle(tester, () => ready('Not allowed'));
    expect(find.text('active'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('without tailscaled the tile says so and a tap asks again', (
    tester,
  ) async {
    await start(tester, socket: '/nonexistent/tailscaled.sock');
    await settle(tester, () => ready('Unavailable'));
    expect(find.text('message: Tailscale is not running'), findsOneWidget);
    await tester.tap(find.text('Tailscale'));
    await settle(tester, () => ready('Unavailable'));
    expect(daemon.edits, isEmpty);
    await stop(tester);
  });
}
