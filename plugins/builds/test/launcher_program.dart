import 'dart:convert';
import 'dart:io';

// A build launcher for the tests, compiled to a program of its own. It
// speaks `forgerie-launch accept` and `forgerie-launch switch
// show|watch|set`, and keeps its state in the folder it is told of:
//
// state.json  the line it prints
// asked       every command it got, one JSON list a line
// refuse      while it exists, each change is refused with its text
// stopped     while it exists, the launcher does not run (code 69)

typedef Json = Map<String, Object?>;

late final String folder;

File at(String name) => File('$folder/$name');

String line() => at('state.json').readAsStringSync();

Never refuse(String why) {
  stderr.writeln(why);
  exit(64);
}

/// The rules the tests need: the switch, the dock test, then `reason`.
Json judged(Json state) {
  if (state['set'] == 'off') {
    return {...state, 'accepts': false, 'reason': 'switched-off'};
  }
  if (state['tested'] != true) {
    return {...state, 'accepts': false, 'reason': 'not-tested'};
  }
  return state['reason'] == 'switched-off'
      ? {...state, 'accepts': true, 'reason': ''}
      : state;
}

Object? checked(String key, String value, int coresMax) {
  switch (key) {
    case 'charger' || 'dark_or_docked' || 'wifi_only':
      if (value != 'on' && value != 'off') refuse('use on or off');
      return value == 'on';
    case 'wifi':
      return jsonDecode(value);
    case 'cores':
      final cores = int.tryParse(value) ?? 0;
      if (cores < 1 || cores > coresMax) refuse('use 1 to $coresMax cores');
      return cores;
    case 'off_after_min':
      return value == 'never' ? null : int.parse(value);
    case 'at_off':
      if (!const ['stop', 'pause', 'finish'].contains(value)) {
        refuse('use stop, pause or finish');
      }
      return value;
    default:
      refuse('unknown switch setting');
  }
}

Future<void> watch() async {
  String? last;
  while (!at('stopped').existsSync()) {
    final now = line();
    if (now != last) stdout.writeln(last = now);
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  await stdout.flush();
  exit(69);
}

Future<void> main(List<String> all) async {
  folder = all.first;
  final words = all.sublist(1);
  if (at('stopped').existsSync()) exit(69);
  if (words case ['switch', 'watch', '--json']) return watch();
  if (words case ['switch', 'show', '--json']) return stdout.writeln(line());
  at('asked')
      .writeAsStringSync('${jsonEncode(words)}\n', mode: FileMode.append);
  if (at('refuse').existsSync()) refuse(at('refuse').readAsStringSync());
  final state = jsonDecode(line()) as Json;
  final next = switch (words) {
    ['accept', final set && ('on' || 'off' || 'auto')] => {
      ...state,
      'set': set,
    },
    ['switch', 'set', final key, final value] => {
      ...state,
      'options': {
        ...state['options']! as Json,
        key: checked(key, value, state['cores_max']! as int),
      },
    },
    _ => refuse('see forgerie-launch help'),
  };
  at('state.new').writeAsStringSync(jsonEncode(judged(next)));
  at('state.new').renameSync(at('state.json').path);
}
