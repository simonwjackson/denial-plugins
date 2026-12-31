import 'dart:convert';
import 'dart:io';

import 'package:builds/src/launcher_socket.dart';

/// A private launcher socket for each test.
final class LauncherHere {
  LauncherHere._(this._dir);

  final Directory _dir;

  static const line = <String, Object?>{
    'v': 1,
    'set': 'auto',
    'accepts': true,
    'reason': '',
    'text': null,
    'since': 0,
    'off_at': null,
    'running': 0,
    'paused': 0,
    'tested': true,
    'wifi_now': 'Home',
    'cores_max': 8,
    'options': {
      'charger': true,
      'dark_or_docked': true,
      'wifi_only': false,
      'wifi': <String>[],
      'cores': 4,
      'off_after_min': null,
      'at_off': 'stop',
    },
  };

  static Future<LauncherHere> start([
    Map<String, Object?> change = const {},
  ]) async {
    final here = LauncherHere._(
      await Directory.systemTemp.createTemp('builds-launcher'),
    );
    here._server = await ServerSocket.bind(
      InternetAddress(here.path, type: InternetAddressType.unix),
      0,
    );
    here._server.listen(here._serve);
    here.change(change);
    return here;
  }

  late final ServerSocket _server;
  final _watchers = <Socket>{};
  bool _stopped = false;
  String? _refusal;
  String get path => '${_dir.path}/socket';
  Launcher get launcher => Launcher(path);
  Json state = line;
  Json get options => state['options']! as Json;
  final asked = <List<String>>[];

  void _serve(Socket socket) {
    socket.done.ignore();
    if (_stopped) return socket.destroy();
    socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) {
            final message = jsonDecode(line);
            if (message case {'do': 'switchview', 'watch': true}) {
              _watchers.add(socket);
              socket.writeln(jsonEncode(state));
              return;
            }
            final words = switch (message) {
              {'do': 'accept', 'on': null, 'text': null} => ['accept', 'auto'],
              {'do': 'accept', 'on': false, 'text': null} => ['accept', 'off'],
              {
                'do': 'switchset',
                'key': final String key,
                'value': final String value,
              } =>
                ['switch', 'set', key, value],
              _ => throw StateError('unexpected request: $message'),
            };
            asked.add(words);
            try {
              if (_refusal != null) refuseChange(_refusal!);
              _apply(words);
              socket.writeln(
                jsonEncode({'event': 'done', 'said': 'ok', 'id': null}),
              );
            } on FormatException catch (error) {
              socket.writeln(
                jsonEncode({'event': 'refused', 'why': error.message}),
              );
            }
          },
          onDone: () {
            _watchers.remove(socket);
            socket.destroy();
          },
        );
  }

  void change(Json change) {
    state = {...state, ...change};
    for (final socket in _watchers.toList()) {
      socket.writeln(jsonEncode(state));
    }
  }

  Future<void> fromQueuePage(List<String> words) async => _apply(words);

  void _apply(List<String> words) {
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
      _ => refuseChange('see forgerie-launch help'),
    };
    change(judged(next));
  }

  void refuse(String why) => _refusal = why;
  void stop() {
    _stopped = true;
    for (final socket in _watchers.toList()) {
      socket.destroy();
    }
    _watchers.clear();
  }

  void startAgain() => _stopped = false;
  void uninstall() => File(path).renameSync('$path.away');
  void install() => File('$path.away').renameSync(path);
  Future<void> remove() async {
    stop();
    await _server.close();
    await _dir.delete(recursive: true);
  }
}

typedef Json = Map<String, Object?>;
Never refuseChange(String why) => throw FormatException(why);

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
      if (value != 'on' && value != 'off') refuseChange('use on or off');
      return value == 'on';
    case 'wifi':
      return jsonDecode(value);
    case 'cores':
      final cores = int.tryParse(value) ?? 0;
      if (cores < 1 || cores > coresMax) {
        refuseChange('use 1 to $coresMax cores');
      }
      return cores;
    case 'off_after_min':
      return value == 'never' ? null : int.parse(value);
    case 'at_off':
      if (!const ['stop', 'pause', 'finish'].contains(value)) {
        refuseChange('use stop, pause or finish');
      }
      return value;
    default:
      refuseChange('unknown switch setting');
  }
}
