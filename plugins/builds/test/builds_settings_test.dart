import 'package:denial_flutter_sdk/live_settings_page.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:flutter_test/flutter_test.dart';

import 'host.dart';

void main() {
  testWidgets('start requirements cannot be switched off', (tester) async {
    final scene = await Scene.open(tester);
    await scene.until(() => scene.shows('button Add Home'));
    expect(
      scene.shows(
        '! Builds require external power and a listed Wi-Fi network.',
      ),
      isTrue,
    );
    expect(find.textContaining('Only '), findsNothing);
    for (final row in ['charger', 'dark_or_docked', 'wifi_only']) {
      expect(
        (await scene.press(row, 'off')).outcome,
        SettingsPressOutcome.refused,
      );
    }
    expect(scene.here.asked, isEmpty);
    await scene.close();
  });

  testWidgets('each option asks the launcher and shows its answer', (
    tester,
  ) async {
    final scene = await Scene.open(tester);
    await scene.until(() => scene.shows('button Add Home'));
    for (final (row, action, shown, words) in [
      ('wifi/Home', 'add', 'button Home', ['wifi', '["Home"]']),
      ('cores', '6', 'Cores for builds: 6', ['cores', '6']),
      (
        'off_after_min',
        '120',
        'Switch off by itself: After 2 hours',
        ['off_after_min', '120'],
      ),
      (
        'off_after_min',
        'never',
        'Switch off by itself: Never',
        ['off_after_min', 'never'],
      ),
      (
        'at_off',
        'pause',
        'When switched off, a running build: Pauses',
        ['at_off', 'pause'],
      ),
      (
        'at_off',
        'finish',
        'When switched off, a running build: Finishes',
        ['at_off', 'finish'],
      ),
    ]) {
      final answer = await scene.press(row, action);
      expect(answer.outcome, SettingsPressOutcome.done, reason: row);
      expect(scene.here.asked.last, ['switch', 'set', ...words]);
      // The answer comes after the value: the page never shows the old one.
      await tester.pump();
      expect(scene.shows(shown), isTrue, reason: shown);
    }
    expect((await scene.press('wifi/Home', 'remove')).message, '');
    expect(scene.here.options['wifi'], isEmpty);
    // Denial's settings document has none of it.
    expect(
      scene.container
          .read(shellSettingsProvider)
          .plugins
          .values
          .keys
          .where((key) => key.startsWith('builds')),
      isEmpty,
    );
    await scene.close();
  });

  testWidgets('a refused value stays as it was, with the reason', (
    tester,
  ) async {
    final scene = await Scene.open(tester);
    await scene.until(() => scene.shows('Cores for builds: 4'));

    final answer = await scene.press('cores', '99');
    expect(answer.outcome, SettingsPressOutcome.refused);
    expect(answer.message, 'The launcher refused: use 1 to 8 cores.');
    expect(scene.shows('Cores for builds: 4'), isTrue);

    final gone = await scene.press('hologram', 'on');
    expect(gone.outcome, SettingsPressOutcome.refused);
    await scene.close();
  });

  testWidgets('a network of any name can be added and removed', (tester) async {
    const name = 'Café / 5G %2F 🛜';
    final scene = await Scene.open(tester, {'wifi_now': name});
    await scene.until(() => scene.shows('button Add $name'));
    final row = 'wifi/${Uri.encodeComponent(name)}';
    await scene.press(row, 'add');
    expect(scene.here.options['wifi'], [name]);
    await scene.press(row, 'remove');
    expect(scene.here.options['wifi'], isEmpty);
    await scene.close();
  });

  testWidgets('without Wi-Fi and with an empty list it says what to do', (
    tester,
  ) async {
    final scene = await Scene.open(tester, {'wifi_now': null});
    await scene.until(() => scene.shows('! Connect to Wi-Fi to add it here.'));
    expect(scene.shows('# Listed Wi-Fi | Not on Wi-Fi now'), isTrue);
    await scene.close();
  });
}
