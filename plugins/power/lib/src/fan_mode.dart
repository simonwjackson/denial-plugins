import 'dart:async';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bus_lifecycle.dart';

/// The fan mode service (nixos-nx809j's nx809j-fan-mode) on the system bus.
const fanModeName = 'org.nx809j.FanMode';
const fanModeInterface = 'org.nx809j.FanMode';
final fanModePath = DBusObjectPath('/org/nx809j/FanMode');
const _timeout = Duration(seconds: 4);

/// The phone's fan mode, as the service reports it.
sealed class FanMode {
  const FanMode();
}

/// Asking the service for the first time.
final class FanModeLoading extends FanMode {
  const FanModeLoading();
}

/// The kernel's own fan curve.
final class FanModeNormal extends FanMode {
  const FanModeNormal();
}

/// The fan is held at a quiet level and the phone throttles earlier.
final class FanModeSilent extends FanMode {
  const FanModeSilent();
}

/// A toggle is on its way; [from] is the mode before it.
final class FanModeSwitching extends FanMode {
  const FanModeSwitching(this.from);

  final FanMode from;
}

/// No service answers, or it answered something unknown.
final class FanModeUnavailable extends FanMode {
  const FanModeUnavailable(this.error);

  final Object error;
}

/// The mode a service value names.
FanMode fanModeOf(String value) => switch (value) {
  'normal' => const FanModeNormal(),
  'silent' => const FanModeSilent(),
  _ => FanModeUnavailable(StateError('unknown fan mode "$value"')),
};

/// Whether [mode] counts as silent for the switch and the status mark: a
/// toggle shows its old mode until the service answers.
bool isSilent(FanMode mode) => switch (mode) {
  FanModeSilent() => true,
  FanModeSwitching(:final from) => from is FanModeSilent,
  FanModeLoading() || FanModeNormal() || FanModeUnavailable() => false,
};

/// Opens the connection the mode is read on: the system bus in the shell, a
/// private bus in tests.
final fanModeBusProvider = Provider<DBusClient Function()>(
  (ref) => DBusClient.system,
);

/// The fan mode for the life of the shell. The service holds the state;
/// this follows it, so the switch, the status mark and the game slider agree.
final fanModeProvider = NotifierProvider<FanModeController, FanMode>(
  FanModeController.new,
);

final class FanModeController extends Notifier<FanMode> {
  late DBusRemoteObject _service;

  @override
  FanMode build() {
    final bus = ref.read(fanModeBusProvider)();
    _service = DBusRemoteObject(bus, name: fanModeName, path: fanModePath);
    StreamSubscription<Object?> follow(String name) =>
        DBusRemoteObject(
          bus,
          name: name,
          path: fanModePath,
        ).propertiesChanged.listen((signal) {
          if (signal.propertiesInterface != fanModeInterface) return;
          final mode = signal.changedProperties['Mode'];
          if (mode != null) state = fanModeOf(mode.asString());
        });
    ref.onDispose(
      followService(bus, fanModeName, follow, (available) {
        if (available) {
          unawaited(_read());
        } else {
          state = FanModeUnavailable(StateError('$fanModeName left the bus'));
        }
      }),
    );
    unawaited(_read());
    return const FanModeLoading();
  }

  Future<void> _read() async {
    try {
      final value = await _service
          .getProperty(fanModeInterface, 'Mode', signature: DBusSignature('s'))
          .timeout(_timeout);
      if (ref.mounted) state = fanModeOf(value.asString());
    } on Object catch (error) {
      debugPrint('Silent mode: reading the fan mode failed: $error');
      if (ref.mounted) state = FanModeUnavailable(error);
    }
  }

  /// Inverts the mode. A tap while one is on its way, or with no service,
  /// reads the service again instead.
  Future<void> toggle() async {
    final from = state;
    if (from is! FanModeNormal && from is! FanModeSilent) return _read();
    state = FanModeSwitching(from);
    try {
      final reply = await _service
          .callMethod(
            fanModeInterface,
            'Toggle',
            const [],
            replySignature: DBusSignature('s'),
          )
          .timeout(_timeout);
      if (ref.mounted) state = fanModeOf(reply.values.single.asString());
    } on Object catch (error) {
      debugPrint('Silent mode: Toggle failed: $error');
      // The service has the mode; the switch stays busy until it answers.
      await _read();
    }
  }
}
