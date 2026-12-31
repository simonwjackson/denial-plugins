import 'dart:async';
import 'dart:convert';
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
/// change, so nothing here polls and nothing is kept. The socket closes when
/// nothing watches.
final switchFeedProvider =
    NotifierProvider.autoDispose<SwitchFeed, LauncherState>(SwitchFeed.new);

final class SwitchFeed extends Notifier<LauncherState> {
  late Launcher _launcher;
  StreamSubscription<String>? _lines;
  Timer? _retry;
  Duration _wait = reconnectFirst;
  bool _closed = false;

  @override
  LauncherState build() {
    _launcher = ref.watch(launcherProvider);
    _closed = false;
    ref.onDispose(_close);
    _open();
    return const LauncherAsked();
  }

  /// Asks a launcher that is gone again now.
  void askAgain() {
    if (_retry == null) return;
    _retry!.cancel();
    _wait = reconnectFirst;
    _open();
  }

  void _open() {
    _retry = null;
    _lines = _launcher.watch().listen(
      _heard,
      onError: (Object error) => _lost('$error'),
      onDone: () => _lost('it stopped'),
    );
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
    _retry = Timer(_wait, _open);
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
  }

  void _close() {
    _closed = true;
    _retry?.cancel();
    _retry = null;
    _end();
  }
}
