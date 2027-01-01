import 'package:builds/builds.dart';
import 'package:builds/src/launcher.dart';
import 'package:builds/src/switch_changes.dart';
import 'package:denial_flutter_sdk/live_settings_page.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'launcher_here.dart';

/// Hosts the tile as quick settings does, its panel as the shade does, and
/// the page's rows as the shell gives them to Settings.
final class Host extends ConsumerWidget {
  const Host({super.key});

  static const tile = BuildsTile();
  static const page = BuildsSettings();

  static late WidgetRef pageRef;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    pageRef = ref;
    final state = tile.watch(context, ref);
    final detail = tile.watchDetail(context, ref);
    return SingleChildScrollView(
      child: Column(
        children: [
          GestureDetector(
            onTap: state.enabled ? () => tile.activate(ref) : null,
            child: Text('tile ${state.title}'),
          ),
          Text('line: ${state.subtitle}'),
          Text(state.active ? 'lit' : 'unlit'),
          Text(state.busy ? 'busy' : 'idle'),
          if (state.status case final status?)
            Text('${status.isWarning ? 'warning' : 'info'}: ${status.label}'),
          Text('panel: ${detail.message?.title}'),
          Text('why: ${detail.message?.body}'),
          for (final row in page.watchRows(context, ref)) Text(written(row)),
        ],
      ),
    );
  }

  static String written(SettingsEntry row) => switch (row) {
    SettingsSwitch() => '${row.label}: ${row.on ? 'on' : 'off'}',
    SettingsChoice() => '${row.label}: ${row.choices[row.picked]}',
    SettingsAction() => 'button ${row.label}',
    SettingsHeading() => '# ${row.label} | ${row.trailing}',
    SettingsNotice() => '! ${row.text}',
    _ => 'other ${row.label}',
  };
}

/// One test's plugin with the launcher it talks to.
final class Scene {
  Scene(this.tester, this.here, this.container);

  final WidgetTester tester;
  final LauncherHere here;
  final ProviderContainer container;

  static Future<Scene> open(
    WidgetTester tester, [
    Map<String, Object?> change = const {},
    bool installed = true,
  ]) async {
    final here = (await tester.runAsync(() => LauncherHere.start(change)))!;
    if (!installed) here.uninstall();
    final container = ProviderContainer(
      overrides: [launcherProvider.overrideWithValue(here.launcher)],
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
    return Scene(tester, here, container);
  }

  bool shows(String text) => find.text(text).evaluate().isNotEmpty;

  /// The tile's line, with nothing on its way.
  bool reads(String line) => shows('line: $line') && shows('idle');

  /// Lets the program answer in real time, and rebuilds, until [done].
  Future<void> until(bool Function() done, [String? what]) async {
    for (var i = 0; i < 1000 && !done(); i++) {
      await _pass();
    }
    final texts = find
        .byType(Text)
        .evaluate()
        .map((element) => (element.widget as Text).data)
        .join('\n');
    expect(done(), isTrue, reason: '${what ?? ''}\n$texts');
  }

  /// Real time for the program, and the same time for the plugin's timers.
  Future<void> _pass() async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 10));
  }

  Future<void> tap() => tester.tap(find.textContaining('tile '));

  /// Presses a row in Settings and returns the answer it gets.
  Future<SettingsPressAnswer> press(String row, String action) async {
    SettingsPressAnswer? answer;
    Host.page
        .act(
          Host.pageRef,
          SettingsPress(row: row, action: action, requestId: 'test'),
        )
        .then((given) => answer = given);
    await until(() => answer != null, '$row $action has no answer');
    return answer!;
  }

  bool get pending => container.read(switchChangesProvider).pending;

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    here.stop();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.runAsync(here.remove);
  }
}
