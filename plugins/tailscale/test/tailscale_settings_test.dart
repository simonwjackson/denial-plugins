import 'dart:io';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tailscale/src/local_api.dart';
import 'package:tailscale/src/settings_rows.dart';
import 'package:tailscale/src/tailscale_bus.dart';
import 'package:tailscale/src/tailscale_controller.dart';
import 'package:tailscale/tailscale.dart';

import 'fake_tailscaled.dart';

/// Shows the Settings page's rows as the shell gives them to Settings: each
/// row's label and the value Settings shows (a choice's initial).
final class PageHost extends ConsumerWidget {
  const PageHost({super.key});

  static const page = TailscaleSettings();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListView(
    children: [
      for (final row in page.watchRows(context, ref))
        Text('${row.label}: ${row.option.initial}'),
      Text(
        'panel page: ${const TailscaleTile().watchDetail(context, ref).settingsPageId}',
      ),
    ],
  );
}

void main() {
  late FakeTailscaled daemon;
  late ProviderContainer container;

  Future<void> start(WidgetTester tester) async {
    HttpOverrides.global = null;
    daemon = (await tester.runAsync(FakeTailscaled.start))!;
    container = ProviderContainer(
      overrides: [
        localApiProvider.overrideWithValue(LocalApi(socket: daemon.socket)),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: PageHost(),
        ),
      ),
    );
  }

  bool shows(String text) => find.text(text).evaluate().isNotEmpty;

  Future<void> settle(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 500 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(done(), isTrue);
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.runAsync(daemon.stop);
  }

  testWidgets('the page shows the connection, the account and this device', (
    tester,
  ) async {
    await start(tester);
    await settle(tester, () => shows('Status: Connected'));
    expect(shows('Exit node: None'), isTrue);
    expect(shows('Account: Tagged device'), isTrue);
    expect(shows('Tailnet: someone@example.com'), isTrue);
    expect(shows('Device name: phone'), isTrue);
    expect(shows('Tailscale IP: 100.64.0.7'), isTrue);
    expect(shows('panel page: $tailscaleSettingsPageId'), isTrue);

    // A change through the tile reaches the page at once.
    await tester.runAsync(
      () =>
          container.read(tailscaleChangesProvider.notifier).useExitNode('nAKA'),
    );
    await settle(tester, () => shows('Exit node: aka'));
    await tester.runAsync(
      () => container.read(tailscaleChangesProvider.notifier).toggle(),
    );
    await settle(tester, () => shows('Status: Disconnected'));
    expect(shows('Exit node: —'), isTrue);
    await stop(tester);
  });

  test(
    'every row is a choice with nothing to pick, so a tap saves nothing',
    () {
      for (final row in tailscaleSettingsRows(const TailscaleRead())) {
        expect(row.option, isA<ChoiceOption>());
        expect(row.choices, isEmpty);
        expect(row.option.id, startsWith('tailscale.info.'));
      }
      final ids = {
        for (final row in tailscaleSettingsRows(const TailscaleRead()))
          row.option.id,
      };
      expect(ids, hasLength(6));
    },
  );

  test('without tailscaled the page says it is not running', () {
    final rows = tailscaleSettingsRows(const TailscaleRead(unreachable: true));
    expect(rows.first.option.initial, 'Not running');
    expect(
      rows.skip(1).map((row) => row.option.initial),
      everyElement(unknown),
    );
  });
}
