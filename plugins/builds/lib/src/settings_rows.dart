import 'package:denial_flutter_sdk/live_settings_page.dart';
import 'package:denial_flutter_sdk/plugin_settings.dart';

import 'build_switch.dart';
import 'launcher.dart';
import 'switch_changes.dart';
import 'words.dart';

// The page's rows. The launcher keeps every value: each row shows what it
// last said, and a press asks it for another one (SettingsSwitch and
// SettingsChoice). Denial's settings document has none of them.

const buildsName = 'Builds';
const buildsSettingsPageId = 'builds.settings';

const launcherGone =
    'It keeps the switch and its rules. They show here again once it runs.';

const _never = 'never';
const _offAfter = [30, 60, 120, 240, 480];

abstract final class _Row {
  static const charger = 'charger';
  static const darkOrDocked = 'dark_or_docked';
  static const wifiOnly = 'wifi_only';
  static const cores = 'cores';
  static const offAfter = 'off_after_min';
  static const atOff = 'at_off';

  /// Before a network's name, encoded: a name can hold any character.
  static const network = 'wifi/';
}

const _add = 'add';
const _remove = 'remove';

/// The page for [launcher]. [time] writes a moment for the user.
List<SettingsEntry> buildsRows(
  LauncherState launcher,
  String Function(DateTime at) time,
) => switch (launcher) {
  LauncherAsked() => const [SettingsNotice('state', text: 'Loading…')],
  LauncherGone() => const [
    SettingsNotice(
      'state',
      text: 'The build launcher is not running. $launcherGone',
    ),
  ],
  LauncherKnown(:final now) => _rows(now, time),
};

List<SettingsEntry> _rows(BuildSwitch now, String Function(DateTime at) time) {
  final options = now.options;
  return [
    SettingsNotice(
      'state',
      text: now.tested
          ? '${stateLine(now)}.'
          : 'No build starts here until this device has passed its test on '
                'the dock. You can set the rules now.',
    ),
    const SettingsHeading('start', label: 'When a build may start'),
    SettingsSwitch(
      _Row.charger,
      label: 'Only on the charger',
      on: options.charger,
    ),
    SettingsSwitch(
      _Row.darkOrDocked,
      label: 'Only with a dark screen or docked',
      on: options.darkOrDocked,
    ),
    SettingsSwitch(
      _Row.wifiOnly,
      label: 'Only on listed Wi-Fi',
      description: options.wifiOnly && options.wifi.isEmpty
          ? 'The list is empty, so builds start on a network cable only.'
          : 'A network cable always counts.',
      on: options.wifiOnly,
    ),
    SettingsHeading(
      'networks',
      label: 'Listed Wi-Fi',
      trailing: switch (now.wifiNow) {
        final name? => 'Now on $name',
        null => 'Not on Wi-Fi now',
      },
    ),
    for (final name in options.wifi)
      SettingsAction(
        _networkRow(name),
        label: name,
        note: 'Remove',
        button: const SettingsButton(_remove, label: 'Remove'),
      ),
    if (now.wifiNow case final name? when !options.wifi.contains(name))
      SettingsAction(
        _networkRow(name),
        label: 'Add $name',
        note: 'Add',
        button: const SettingsButton(_add, label: 'Add'),
      )
    else if (options.wifi.isEmpty)
      const SettingsNotice(
        'networks/none',
        text: 'Connect to a network to add it here.',
      ),
    const SettingsHeading('building', label: 'Cores and switching off'),
    SettingsChoice(
      _Row.cores,
      label: 'Cores for builds',
      description: 'It has ${now.coresMax}. The others stay free for you.',
      picked: '${options.cores}',
      choices: {
        for (var cores = 1; cores <= now.coresMax; cores++) '$cores': '$cores',
      },
    ),
    SettingsChoice(
      _Row.offAfter,
      label: 'Switch off by itself',
      description: switch (now.offAt) {
        final at? => 'At ${time(at)}.',
        null => '',
      },
      picked: _minutes(options.offAfterMinutes),
      choices: {
        _never: 'Never',
        for (final minutes in {
          ..._offAfter,
          ?options.offAfterMinutes,
        }.toList()..sort())
          '$minutes': _span(minutes),
      },
    ),
    SettingsChoice(
      _Row.atOff,
      label: 'When switched off, a running build',
      description:
          'Stop: it starts from the beginning on another machine. '
          'Pause: it waits here and goes on when you switch on again. '
          'Finish: it ends here first.',
      picked: options.atOff.name,
      choices: {
        AtOff.stop.name: 'Stops',
        AtOff.pause.name: 'Pauses',
        AtOff.finish.name: 'Finishes',
      },
    ),
    const SettingsNotice(
      'heat',
      text: 'Builds always pause while the battery is too hot.',
    ),
  ];
}

String _networkRow(String name) =>
    '${_Row.network}${Uri.encodeComponent(name)}';

String _minutes(int? minutes) => minutes == null ? _never : '$minutes';

String _span(int minutes) => switch (minutes) {
  60 => 'After 1 hour',
  _ when minutes % 60 == 0 => 'After ${minutes ~/ 60} hours',
  1 => 'After 1 minute',
  _ => 'After $minutes minutes',
};

/// Gives [press] to the launcher and says what came of it. [launcher] is
/// what it last said.
Future<SettingsPressAnswer> pressBuilds(
  SwitchChanges changes,
  LauncherState launcher,
  SettingsPress press,
) async {
  if (launcher is! LauncherKnown) {
    return const SettingsPressAnswer.refused(
      'The build launcher is not running.',
    );
  }
  final asked = _ask(changes, launcher.now.options, press);
  if (asked == null) {
    return const SettingsPressAnswer.refused('This page has changed.');
  }
  final answer = await asked;
  return switch (answer) {
    LauncherDid() => const SettingsPressAnswer.done(),
    LauncherRefused() => SettingsPressAnswer.refused(problemLine(answer)),
    LauncherSilent() => SettingsPressAnswer.uncertain(problemLine(answer)),
  };
}

/// The change [press] asks for; null for one that the page does not have.
Future<LauncherAnswer>? _ask(
  SwitchChanges changes,
  SwitchOptions options,
  SettingsPress press,
) {
  final SettingsPress(:row, :action) = press;
  final on = switch (action) {
    SettingsSwitch.turnOn => true,
    SettingsSwitch.turnOff => false,
    _ => null,
  };
  final number = int.tryParse(action);
  if (row.startsWith(_Row.network)) {
    final name = Uri.decodeComponent(row.substring(_Row.network.length));
    final others = [
      for (final listed in options.wifi)
        if (listed != name) listed,
    ];
    return switch (action) {
      _add => changes.setWifi([...others, name]),
      _remove => changes.setWifi(others),
      _ => null,
    };
  }
  return switch (row) {
    _Row.charger when on != null => changes.setCharger(on),
    _Row.darkOrDocked when on != null => changes.setDarkOrDocked(on),
    _Row.wifiOnly when on != null => changes.setWifiOnly(on),
    _Row.cores when number != null => changes.setCores(number),
    _Row.offAfter when number != null || action == _never =>
      changes.setOffAfter(number),
    _Row.atOff => switch (AtOff.values.asNameMap()[action]) {
      final atOff? => changes.setAtOff(atOff),
      null => null,
    },
    _ => null,
  };
}
