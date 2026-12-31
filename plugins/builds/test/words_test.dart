import 'package:builds/src/build_switch.dart';
import 'package:builds/src/words.dart';
import 'package:flutter_test/flutter_test.dart';

import 'launcher_here.dart';

BuildSwitch now([Map<String, Object?> change = const {}]) =>
    BuildSwitch.parse({...LauncherHere.line, ...change});

void main() {
  test('the launcher can omit legacy flags and require Wi-Fi', () {
    final options =
        Map.of(LauncherHere.line['options']! as Map<String, Object?>)
          ..remove('charger')
          ..remove('dark_or_docked')
          ..remove('wifi_only');
    final waiting = now({
      'options': options,
      'wifi_now': null,
      'reason': 'wifi-not-listed',
      'accepts': false,
    });
    expect(
      stateBody(waiting, (_) => ''),
      startsWith('Connect to a listed Wi-Fi network.'),
    );
  });

  test('the line says the state', () {
    const off = {'set': 'off', 'accepts': false, 'reason': 'switched-off'};
    final finish = {
      ...LauncherHere.line['options']! as Map<String, Object?>,
      'at_off': 'finish',
    };
    for (final (change, line) in <(Map<String, Object?>, String)>[
      ({}, 'Ready'),
      ({'running': 1}, 'Building'),
      ({'running': 3}, 'Building 3'),
      (off, 'Off'),
      ({...off, 'paused': 2}, 'Off, 2 builds paused'),
      ({...off, 'running': 1}, 'Off, ends 1 build'),
      ({...off, 'running': 1, 'options': finish}, 'Off, finishes 1 build'),
      (
        {'accepts': false, 'reason': 'battery-hot', 'paused': 1},
        'Paused, the battery is too hot',
      ),
      (
        {'accepts': false, 'reason': 'battery-hot'},
        'On, waits for the battery to cool',
      ),
      ({'accepts': false, 'reason': 'in-use'}, 'On, waits for the launcher'),
      (
        {'accepts': false, 'reason': 'wifi-not-listed'},
        'On, waits for listed Wi-Fi',
      ),
      ({'accepts': false, 'reason': 'new'}, 'On, waits'),
      ({'accepts': false, 'reason': 'new', 'text': 'so'}, 'On, so'),
    ]) {
      expect(stateLine(now(change)), line);
    }
  });

  test('the panel says why, what runs and when it switches off', () {
    final at = DateTime(2026, 12, 30, 18, 30);
    expect(
      stateBody(
        now({
          'accepts': false,
          'reason': 'wifi-not-listed',
          'running': 1,
          'paused': 1,
          'off_at': at.millisecondsSinceEpoch ~/ 1000,
        }),
        (at) => '${at.hour}:${at.minute}',
      ),
      'Home is not on the list of networks for builds.\n'
      '1 build running here, 1 paused.\n'
      'Switches off by itself at 18:30.',
    );
  });

  test('another version of the line is not read', () {
    expect(() => now({'v': 2}), throwsFormatException);
  });
}
