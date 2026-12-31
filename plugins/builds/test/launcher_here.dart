import 'dart:convert';
import 'dart:io';

import 'package:builds/src/launcher.dart';

/// `launcher_program.dart` with a folder of a test's own: what it was asked, and
/// changes from outside, as the Queue page makes them.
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
    File(here.program).writeAsStringSync(
      '#!/bin/sh\nexec "${await _compiled}" "${here._dir.path}" "\$@"\n',
    );
    await Process.run('chmod', ['+x', here.program]);
    here.change(change);
    return here;
  }

  /// The program, compiled once for each test file.
  static final Future<String> _compiled = _compile();

  static Future<String> _compile() async {
    final folder = await Directory.systemTemp.createTemp('builds-program');
    final root = Platform.environment['FLUTTER_ROOT'];
    final done = await Process.run(
      root == null ? 'dart' : '$root/bin/cache/dart-sdk/bin/dart',
      [
        'compile',
        'exe',
        '-o',
        '${folder.path}/launcher',
        'test/launcher_program.dart',
      ],
    );
    if (done.exitCode != 0) throw StateError('${done.stdout}${done.stderr}');
    return '${folder.path}/launcher';
  }

  String get program => '${_dir.path}/forgerie-launch';

  Launcher get launcher => Launcher(program);

  File _file(String name) => File('${_dir.path}/$name');

  Map<String, Object?> get state => switch (_file('state.json')) {
    final file when file.existsSync() =>
      jsonDecode(file.readAsStringSync()) as Map<String, Object?>,
    _ => line,
  };

  Map<String, Object?> get options => state['options']! as Map<String, Object?>;

  /// Something changes on the machine: its power, a build, its network.
  void change(Map<String, Object?> change) {
    _file('state.new').writeAsStringSync(jsonEncode({...state, ...change}));
    _file('state.new').renameSync(_file('state.json').path);
  }

  /// A change through the launcher that this plugin did not ask for.
  Future<void> fromQueuePage(List<String> words) async {
    final before = _file('asked').existsSync()
        ? _file('asked').readAsStringSync()
        : '';
    final done = await Process.run(program, words);
    if (done.exitCode != 0) throw StateError('${done.stderr}');
    _file('asked').writeAsStringSync(before);
  }

  /// Every command the plugin gave it.
  List<List<Object?>> get asked => [
    if (_file('asked').existsSync())
      for (final line in _file('asked').readAsLinesSync())
        jsonDecode(line) as List<Object?>,
  ];

  void refuse(String why) => _file('refuse').writeAsStringSync(why);

  void stop() => _file('stopped').writeAsStringSync('');

  void startAgain() => _file('stopped').deleteSync();

  void uninstall() => File(program).renameSync('$program.away');

  void install() => File('$program.away').renameSync(program);

  Future<void> remove() => _dir.delete(recursive: true);
}
