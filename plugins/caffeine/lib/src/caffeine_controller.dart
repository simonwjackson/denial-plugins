import 'dart:async';

import 'package:dbus/dbus.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'options.dart';
import 'screen_saver.dart';

/// Whether Caffeine keeps the screen on.
sealed class Caffeine {
  const Caffeine();
}

/// Idle timeouts apply as usual.
final class CaffeineOff extends Caffeine {
  const CaffeineOff();
}

/// Asking the screen saver service for an inhibit.
final class CaffeineStarting extends Caffeine {
  const CaffeineStarting();
}

/// The inhibit [cookie] is held: no screen-off, idle lock or idle suspend.
final class CaffeineOn extends Caffeine {
  const CaffeineOn(this.cookie);

  final int cookie;
}

/// Returning the inhibit.
final class CaffeineStopping extends Caffeine {
  const CaffeineStopping();
}

/// The last attempt to turn on failed; nothing is held. Another tap retries.
final class CaffeineFailed extends Caffeine {
  const CaffeineFailed(this.error);

  final Object error;
}

/// Opens the connection inhibits are held on: the session bus in the shell,
/// a private bus in tests.
final caffeineBusProvider = Provider<DBusClient Function()>(
  (ref) => DBusClient.session,
);

/// Whether the session is locked.
///
/// Denial gives plugins no event for the screen going dark, so Caffeine
/// takes the lock as its screen-off signal. On a phone the lock follows the
/// power key after the screen-off lock delay; it also comes from a lock the
/// user asks for with the screen on.
final caffeineLockedProvider = Provider<bool>(
  (ref) => ref.watch(shellControllerProvider.select((shell) => shell.locked)),
);

/// Caffeine's state for the life of the shell. It persists nothing: a new
/// shell starts [CaffeineOff], and disposing this one lets go of the inhibit.
final caffeineProvider = NotifierProvider<CaffeineController, Caffeine>(
  CaffeineController.new,
);

final class CaffeineController extends Notifier<Caffeine> {
  static const application = 'Caffeine';
  static const reason = 'Keep the screen on';

  /// Opened at the first turn-on and kept until the shell goes away or a
  /// call on it fails.
  ScreenSaver? _screenSaver;

  /// The session locked while the inhibit was being asked for.
  bool _offWhenStarted = false;

  @override
  Caffeine build() {
    ref.onDispose(_leaveBus);
    // On the container, not ref.listen: Riverpod pauses a provider's own
    // subscriptions while nothing listens to it, which is whenever the
    // quick-settings shade is closed.
    final lock = ref.container.listen(caffeineLockedProvider, (was, locked) {
      if (locked && was != true) _screenWentOff();
    });
    ref.onDispose(lock.close);
    return const CaffeineOff();
  }

  /// With [offWithScreen] on, turns Caffeine off. The option is read now, so
  /// a change in Settings counts from the next screen-off.
  void _screenWentOff() {
    if (!offWithScreen.read(ref.read(shellSettingsProvider))) return;
    switch (state) {
      case CaffeineOn(:final cookie):
        unawaited(_stop(cookie));
      case CaffeineStarting():
        _offWhenStarted = true;
      case CaffeineOff() || CaffeineStopping() || CaffeineFailed():
        break;
    }
  }

  /// Turns Caffeine on when off or failed, off when on. A tap while a
  /// change is under way does nothing.
  Future<void> toggle() => switch (state) {
    CaffeineOff() || CaffeineFailed() => _start(),
    CaffeineOn(:final cookie) => _stop(cookie),
    CaffeineStarting() || CaffeineStopping() => Future<void>.value(),
  };

  Future<void> _start() async {
    state = const CaffeineStarting();
    _offWhenStarted = false;
    try {
      final screenSaver = _screenSaver ??= ScreenSaver(
        ref.read(caffeineBusProvider)(),
      );
      final cookie = await screenSaver.inhibit(application, reason);
      // After a dispose the connection is closed, and the cookie with it.
      if (!ref.mounted) return;
      state = CaffeineOn(cookie);
      if (_offWhenStarted) {
        _offWhenStarted = false;
        await _stop(cookie);
      }
    } on Object catch (error) {
      debugPrint('Caffeine: Inhibit failed: $error');
      _leaveBus();
      if (ref.mounted) state = CaffeineFailed(error);
    }
  }

  Future<void> _stop(int cookie) async {
    state = const CaffeineStopping();
    try {
      await _screenSaver?.uninhibit(cookie);
    } on Object catch (error) {
      // Leaving the bus returns the cookie all the same.
      debugPrint('Caffeine: UnInhibit($cookie) failed: $error');
      _leaveBus();
    }
    if (ref.mounted) state = const CaffeineOff();
  }

  /// Closes the connection, which returns any cookie still held on it.
  void _leaveBus() {
    final screenSaver = _screenSaver;
    _screenSaver = null;
    if (screenSaver == null) return;
    unawaited(
      screenSaver.close().catchError((Object error) {
        debugPrint('Caffeine: leaving the bus failed: $error');
      }),
    );
  }
}
