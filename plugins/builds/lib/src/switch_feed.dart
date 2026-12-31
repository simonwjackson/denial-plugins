import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'build_switch.dart';
import 'launcher.dart';

/// The wait before the launcher is asked again; it doubles after each failed
/// try, up to [reconnectMax].
const reconnectFirst = Duration(seconds: 1);
const reconnectMax = Duration(seconds: 60);

/// This device's build switch for the tile, its panel and the Settings page:
/// one `switch watch` for all of them. The launcher prints a line at each
/// change, so nothing here polls and nothing is kept. The program ends when
/// nothing watches.
final switchFeedProvider =
    NotifierProvider.autoDispose<SwitchFeed, LauncherState>(SwitchFeed.new);

final class SwitchFeed extends Notifier<LauncherState> {
  late Launcher _launcher;
  Process? _process;
  StreamSubscription<String>? _lines;
  Timer? _retry;
  Duration _wait = reconnectFirst;
  bool _closed = false;

  @override
  LauncherState build() {
    _launcher = ref.watch(launcherProvider);
    _closed = false;
    ref.onDispose(_close);
    unawaited(_open());
    return const LauncherAsked();
  }

  /// Asks a launcher that is gone again now.
  void askAgain() {
    if (_retry == null) return;
    _retry!.cancel();
    _wait = reconnectFirst;
    unawaited(_open());
  }

  Future<void> _open() async {
    _retry = null;
    try {
      final process = await _launcher.watch();
      if (_closed) {
        process.kill();
        return;
      }
      _process = process;
      unawaited(process.stderr.drain<void>().catchError((Object _) {}));
      _lines = process.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(
            _heard,
            onError: (Object error) => _lost('$error'),
            onDone: () => _lost('it stopped'),
          );
    } on ProcessException catch (error) {
      _lost(error.message);
    }
  }

  void _heard(String line) {
    if (_closed || line.trim().isEmpty) return;
    try {
      final now = BuildSwitch.parse(jsonDecode(line) as Map<String, Object?>);
      _wait = reconnectFirst;
      state = LauncherKnown(now);
    } on Object catch (error) {
      // FormatException, or a field with another type.
      _lost('its line cannot be read: $error');
    }
  }

  void _lost(String why) {
    if (_closed || _retry != null) return;
    _end();
    debugPrint('Builds: the launcher: $why; again in ${_wait.inSeconds} s');
    state = const LauncherGone();
    _retry = Timer(_wait, () => unawaited(_open()));
    _wait = Duration(
      milliseconds: math.min(
        _wait.inMilliseconds * 2,
        reconnectMax.inMilliseconds,
      ),
    );
  }

  void _end() {
    unawaited(_lines?.cancel());
    _lines = null;
    _process?.kill();
    _process = null;
  }

  void _close() {
    _closed = true;
    _retry?.cancel();
    _retry = null;
    _end();
  }
}
