import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Names another launcher program than the one on PATH.
const launcherVariable = 'DENIAL_BUILDS_LAUNCHER';

/// How long the launcher may take to answer one command.
const commandLimit = Duration(seconds: 10);

final launcherProvider = Provider<Launcher>(
  (ref) => Launcher(Platform.environment[launcherVariable]),
);

/// How a command ended.
sealed class LauncherAnswer {
  const LauncherAnswer();
}

final class LauncherDid extends LauncherAnswer {
  const LauncherDid();
}

/// The launcher turned it down: [why] is its own line.
final class LauncherRefused extends LauncherAnswer {
  const LauncherRefused(this.why);

  final String why;
}

/// It is not there or did not answer, so nobody can say what happened.
final class LauncherSilent extends LauncherAnswer {
  const LauncherSilent();
}

/// The `forgerie-launch` program. It keeps the switch and its options.
final class Launcher {
  const Launcher([this._program]);

  final String? _program;

  String get _path => switch (_program) {
    null || '' => 'forgerie-launch',
    final program => program,
  };

  /// `switch watch --json`: a line at once and one at each change. The
  /// caller kills the process.
  Future<Process> watch() =>
      Process.start(_path, const ['switch', 'watch', '--json']);

  Future<LauncherAnswer> run(List<String> arguments) async {
    final Process process;
    try {
      process = await Process.start(_path, arguments);
    } on ProcessException {
      return const LauncherSilent();
    }
    final limit = Timer(commandLimit, () => process.kill());
    unawaited(process.stdin.close().catchError((Object _) {}));
    final (code, _, said) = await (
      process.exitCode,
      process.stdout.drain<void>(),
      process.stderr.transform(const Utf8Decoder(allowMalformed: true)).join(),
    ).wait;
    limit.cancel();
    return switch (code) {
      0 => const LauncherDid(),
      64 => LauncherRefused(said.trim()),
      _ => const LauncherSilent(),
    };
  }
}
