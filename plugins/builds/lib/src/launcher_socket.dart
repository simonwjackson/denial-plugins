import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// How long the launcher may take to answer one command.
const commandLimit = Duration(seconds: 10);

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

/// Speak the launcher's JSON lines directly. Starting a child in Denial
/// risks Dart collecting another component's child exit (including PAM).
final class Launcher {
  const Launcher(this.path);

  factory Launcher.local() {
    final env = Platform.environment;
    final dir = env['FORGERIE_LAUNCH_DIR'];
    final state = dir == null || dir.isEmpty
        ? '${env['HOME'] ?? ''}/.local/state/forgerie-launch'
        : dir;
    return Launcher('$state/socket');
  }

  final String path;

  Stream<String> watch() => _request({'do': 'switchview', 'watch': true});

  Stream<String> _request(Map<String, Object?> message) async* {
    final socket = await Socket.connect(
      InternetAddress(path, type: InternetAddressType.unix),
      0,
      timeout: commandLimit,
    );
    try {
      socket.done.ignore();
      socket.writeln(jsonEncode(message));
      await socket.flush().timeout(commandLimit);
      yield* socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter());
    } finally {
      socket.destroy();
    }
  }

  Future<LauncherAnswer> run(List<String> arguments) async {
    final message = switch (arguments) {
      ['accept', 'auto' || 'off'] => {
        'do': 'accept',
        'on': arguments.last == 'off' ? false : null,
        'text': null,
      },
      ['switch', 'set', final key, final value] => {
        'do': 'switchset',
        'key': key,
        'value': value,
      },
      _ => throw ArgumentError.value(arguments),
    };
    try {
      final line = await _request(message).timeout(commandLimit).first;
      return switch (jsonDecode(line)) {
        {'event': 'done', 'said': String()} => const LauncherDid(),
        {'event': 'refused', 'why': final String why} => LauncherRefused(
          why.replaceAll(RegExp(r'[\r\n]'), ' ').trim(),
        ),
        _ => const LauncherSilent(),
      };
    } on Object {
      return const LauncherSilent();
    }
  }
}
