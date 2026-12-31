import 'build_switch.dart';
import 'launcher.dart';

/// `1 build`, `2 builds`.
String builds(int count) => count == 1 ? '1 build' : '$count builds';

/// What an on switch waits for, after "On, ". The launcher's own words stand
/// in for a reason that has none here.
String waitsFor(BuildSwitch now) => switch (now.reason) {
  'on-battery' => 'waits for the charger',
  'loses-charge' => 'waits for a stronger charger',
  'battery-empty' => 'waits for the battery to charge',
  'battery-hot' => 'waits for the battery to cool',
  'in-use' => 'waits for a dark screen',
  'wifi-not-listed' => 'waits for listed Wi-Fi',
  'disk' || 'disk-limit' => 'waits for disk space',
  'frozen' => 'everything here is paused',
  _ => _own(now.text) ?? 'waits',
};

/// The state on one line, under the tile's name and at the top of the page.
String stateLine(BuildSwitch now) => switch (now) {
  BuildSwitch(tested: false) => 'Needs its dock test',
  BuildSwitch(on: false, running: > 0) =>
    now.options.atOff == AtOff.finish
        ? 'Off, finishes ${builds(now.running)}'
        : 'Off, ends ${builds(now.running)}',
  BuildSwitch(on: false, paused: > 0) => 'Off, ${builds(now.paused)} paused',
  BuildSwitch(on: false) => 'Off',
  BuildSwitch(running: 1) => 'Building',
  BuildSwitch(running: > 1) => 'Building ${now.running}',
  BuildSwitch(reason: 'battery-hot', paused: > 0) =>
    'Paused, the battery is too hot',
  BuildSwitch(accepts: true) => 'Ready',
  _ => 'On, ${waitsFor(now)}',
};

/// The panel's title: the state in a word or two.
String stateTitle(BuildSwitch now) => switch (now) {
  BuildSwitch(tested: false) => 'Needs its dock test',
  BuildSwitch(on: false) => 'Off',
  BuildSwitch(running: > 0) => 'Building',
  BuildSwitch(accepts: true) => 'Ready for builds',
  _ => 'On, but waiting',
};

/// The panel's lines under [stateTitle]: why, what runs here, and when the
/// switch goes off by itself, which [time] writes.
String stateBody(BuildSwitch now, String Function(DateTime at) time) => [
  _why(now),
  if (now.running > 0 && now.paused > 0)
    '${builds(now.running)} running here, ${now.paused} paused.'
  else if (now.running > 0)
    '${builds(now.running)} running here.'
  else if (now.paused > 0)
    '${builds(now.paused)} paused here.'
  else if (now.on && now.tested)
    'No build runs here now.',
  if (now.offAt case final at?) 'Switches off by itself at ${time(at)}.',
].join('\n');

String _why(BuildSwitch now) => switch (now) {
  BuildSwitch(tested: false) =>
    'No build starts here until this device has passed its test on the dock.',
  BuildSwitch(on: false) => 'No build starts here.',
  BuildSwitch(accepts: false) => switch (now.reason) {
    'on-battery' => 'Builds start once it is on the charger.',
    'loses-charge' =>
      'It loses charge on this charger. Builds start on a stronger one.',
    'battery-empty' => 'Builds start once the battery has charged a little.',
    'battery-hot' => 'The battery is too hot. Builds go on once it has cooled.',
    'in-use' => 'Builds start once the screen is dark or it is docked.',
    'wifi-not-listed' => switch (now.wifiNow) {
      final name? => '$name is not on the list of networks for builds.',
      null => 'Builds start on a listed Wi-Fi network or a cable.',
    },
    'disk' || 'disk-limit' => 'There is too little disk space for a build.',
    'frozen' => 'Everything here is paused from the Queue page.',
    _ => _sentence(_own(now.text) ?? 'something speaks against it'),
  },
  BuildSwitch(set: SwitchSet.on) =>
    'It was switched on in the Queue page, without the rules.',
  _ => 'It takes builds from the queue.',
};

/// Why a change did not happen.
String problemLine(LauncherAnswer problem) => switch (problem) {
  LauncherRefused(:final why) when why.isNotEmpty =>
    'The launcher refused: ${_sentence(why, capital: false)}',
  LauncherRefused() => 'The launcher refused it.',
  _ => 'The build launcher did not answer.',
};

/// The launcher's words without the machine's name before them.
String? _own(String? text) {
  if (text == null || text.trim().isEmpty) return null;
  const before = ' takes no builds now: ';
  final at = text.indexOf(before);
  return (at < 0 ? text : text.substring(at + before.length)).trim();
}

String _sentence(String words, {bool capital = true}) {
  final start = capital ? words[0].toUpperCase() + words.substring(1) : words;
  return start.endsWith('.') ? start : '$start.';
}
