import 'package:dark_mode/dark_mode.dart';
import 'package:dark_mode/src/options.dart';
import 'package:dark_mode/src/schedule_status.dart';
import 'package:dbus/dbus.dart';
import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'schedule_service.dart';

/// Denial's settings with only the look and plugin options, and no settings
/// document behind them.
final class InMemorySettings extends ShellSettingsController {
  InMemorySettings(this.initial);

  final ShellSettings initial;

  @override
  ShellSettings build() => initial;

  @override
  void setColorSchemePreference(DesktopColorSchemePreference preference) =>
      state = state.copyWith(
        appearance: state.appearance.copyWith(
          colorSchemePreference: preference,
        ),
      );

  @override
  void setPluginOption(String id, Object value) => state = state.copyWith(
    plugins: ShellPluginSettings(values: {...state.plugins.values, id: value}),
  );
}

/// Hosts the tile as the shade does.
final class Host extends ConsumerWidget {
  const Host({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tile = const DarkModeTile().watch(context, ref);
    return GestureDetector(
      onTap: () => const DarkModeTile().activate(ref),
      child: Column(
        children: [
          Icon(tile.icon),
          Text(tile.title),
          Text('subtitle: ${tile.subtitle}'),
          Text(tile.active ? 'active' : 'inactive'),
        ],
      ),
    );
  }
}

void main() {
  late PrivateBus bus;
  late ProviderContainer container;
  DBusClient? serviceClient;

  Future<void> start(
    WidgetTester tester, {
    InMemoryScheduleService? service,
    Map<String, Object> options = const {},
  }) async {
    bus = (await tester.runAsync(PrivateBus.start))!;
    if (service != null) {
      serviceClient = (await tester.runAsync(() => service.serve(bus)))!;
    }
    container = ProviderContainer(
      overrides: [
        scheduleBusProvider.overrideWithValue(bus.connect),
        shellSettingsProvider.overrideWith(
          () => InMemorySettings(
            ShellSettings(plugins: ShellPluginSettings(values: options)),
          ),
        ),
      ],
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
  Future<void> settle(WidgetTester tester, String subtitle) async {
    bool done() => find.text('subtitle: $subtitle').evaluate().isNotEmpty;
    for (var i = 0; i < 500 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(done(), isTrue, reason: 'subtitle "$subtitle"');
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      container.dispose();
      await serviceClient?.close();
      serviceClient = null;
      await bus.close();
    });
  }

  DesktopColorSchemePreference preference() =>
      container.read(shellSettingsProvider).appearance.colorSchemePreference;

  testWidgets('a tap switches the look at once, both ways', (tester) async {
    final service = InMemoryScheduleService(
      InMemoryScheduleService.next(
        at: DateTime(2026, 12, 20, 7, 18),
        kind: 'sunrise',
      ),
    );
    await start(tester, service: service);
    await settle(tester, 'Until sunrise');
    expect(find.byIcon(Icons.dark_mode_rounded), findsOneWidget);
    expect(find.text('Dark mode'), findsOneWidget);
    expect(find.text('active'), findsOneWidget);

    await tester.tap(find.text('Dark mode'));
    await tester.pump();
    expect(preference(), DesktopColorSchemePreference.preferLight);
    expect(find.text('inactive'), findsOneWidget);

    // The service sees the manual light look: it holds until sunset.
    await tester.runAsync(
      () => service.change(
        InMemoryScheduleService.next(
          at: DateTime(2026, 12, 20, 16, 39),
          kind: 'sunset',
        ),
      ),
    );
    await settle(tester, 'Until sunset');

    await tester.tap(find.text('Dark mode'));
    await tester.pump();
    expect(preference(), DesktopColorSchemePreference.preferDark);
    expect(find.text('active'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('set times show the time of the next change', (tester) async {
    final service = InMemoryScheduleService(
      InMemoryScheduleService.next(
        schedule: 'custom',
        at: DateTime(2026, 12, 19, 19, 12),
        kind: 'time',
      ),
    );
    await start(tester, service: service, options: {schedule.id: 'custom'});
    // The shell's clock is 24-hour unless Denial's scope says otherwise.
    await settle(tester, 'Until 19:12');
    await stop(tester);
  });

  testWidgets('with the schedule off the tile says On and Off', (tester) async {
    await start(tester, options: {schedule.id: 'off'});
    await settle(tester, 'On');
    await tester.tap(find.text('Dark mode'));
    await settle(tester, 'Off');
    // No service here: the read ends unanswered, and the tile does not mind.
    for (var i = 0; i < 500; i++) {
      if (container.read(scheduleStatusProvider) is! ScheduleLoading) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await tester.pump();
    expect(find.text('subtitle: Off'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('without the service a schedule says it is not running', (
    tester,
  ) async {
    await start(tester);
    await settle(tester, 'No schedule');
    // The tap still works: the look is Denial's setting.
    await tester.tap(find.text('Dark mode'));
    await tester.pump();
    expect(preference(), DesktopColorSchemePreference.preferLight);
    await stop(tester);
  });

  testWidgets('Settings lists the schedule and the two times', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      Builder(
        builder: (built) {
          context = built;
          return const SizedBox.shrink();
        },
      ),
    );
    const page = DarkModeSettings();
    expect(page.id, 'dark_mode.settings');
    expect(page.title(context), 'Dark mode');
    final [automatic, dark, light] = page.rows(context);
    expect(automatic.option, same(schedule));
    expect(automatic.choices.keys, ['off', 'sun', 'custom']);
    expect(dark.option, same(darkAt));
    expect(light.option, same(lightAt));
  });

  test('the tile has the id the shell keeps', () {
    expect(const DarkModeTile().id, 'dark_mode.tile');
    expect(const DarkModeTile(), isA<ShellQuickTile>());
    expect(const DarkModeSettings(), isA<ShellSettingsPage>());
  });
}
