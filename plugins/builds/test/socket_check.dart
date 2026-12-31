import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:builds/src/launcher_socket.dart';

import 'launcher_here.dart';

void check(bool ok) {
  if (!ok) throw StateError('unexpected socket result');
}

Future<void> main(List<String> args) async {
  for (final file in Directory(
    'lib',
  ).listSync(recursive: true).whereType<File>()) {
    if (RegExp(r'\bProcess\s*\.\s*(start|run|runSync)\b')
        .hasMatch(file.readAsStringSync())) {
      throw StateError('Do not start children in Denial: ${file.path}');
    }
  }
  final here = args.isEmpty ? await LauncherHere.start() : null;
  final launcher = here?.launcher ?? Launcher.local();
  final stream = StreamIterator(launcher.watch());
  Future<dynamic> next() async {
    check(await stream.moveNext().timeout(const Duration(seconds: 3)));
    return jsonDecode(stream.current);
  }

  try {
    final initial = await next();
    check(initial['v'] == 1);
    if (here == null) return;
    for (final mode in ['off', 'auto']) {
      check(await launcher.run(['accept', mode]) is LauncherDid);
      check((await next())['set'] == mode);
    }
    const names = ['Café "ゲスト"'];
    check(
      await launcher.run(['switch', 'set', 'wifi', jsonEncode(names)])
          is LauncherDid,
    );
    check((await next())['options']['wifi'].single == names.single);
    final answer = await launcher.run(['switch', 'set', 'cores', '99']);
    check(answer is LauncherRefused && answer.why == 'use 1 to 8 cores');
    here.stop();
    check(!await stream.moveNext());
    here.startAgain();
    check(jsonDecode(await launcher.watch().first)['set'] == 'auto');
    here.uninstall();
    check(await launcher.run(['accept', 'off']) is LauncherSilent);
    here.install();
  } finally {
    await stream.cancel();
    await here?.remove();
  }
}
