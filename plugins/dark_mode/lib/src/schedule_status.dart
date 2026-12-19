import 'dart:async';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The schedule service (services/denial-dark-mode) on the session bus.
const scheduleName = 'io.github.simonwjackson.DarkMode';
const scheduleInterface = 'io.github.simonwjackson.DarkMode';
final schedulePath = DBusObjectPath('/io/github/simonwjackson/DarkMode');
const _timeout = Duration(seconds: 4);

/// What the service says about the schedule.
sealed class ScheduleStatus {
  const ScheduleStatus();
}

/// Asking the service for the first time.
final class ScheduleLoading extends ScheduleStatus {
  const ScheduleLoading();
}

/// No service answers.
final class ScheduleUnavailable extends ScheduleStatus {
  const ScheduleUnavailable(this.error);

  final Object error;
}

/// Why the look changes next.
enum ChangeKind { sunrise, sunset, time, none }

/// The service's state.
final class ScheduleRunning extends ScheduleStatus {
  const ScheduleRunning({
    required this.schedule,
    required this.nextChange,
    required this.nextKind,
  });

  /// `off`, `sun`, `custom`, `badTimes`, or `unknown` before the service
  /// has read Denial's settings.
  final String schedule;

  /// When the look next changes; null when nothing changes it.
  final DateTime? nextChange;
  final ChangeKind nextKind;

  /// The state the service's properties describe.
  factory ScheduleRunning.of(Map<String, DBusValue> properties) {
    String text(String name) => switch (properties[name]) {
      DBusString(:final value) => value,
      _ => '',
    };
    final seconds = switch (properties['NextChange']) {
      DBusInt64(:final value) => value,
      _ => 0,
    };
    return ScheduleRunning(
      schedule: text('Schedule'),
      nextChange: seconds == 0
          ? null
          : DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
      nextKind: switch (text('NextKind')) {
        'sunrise' => ChangeKind.sunrise,
        'sunset' => ChangeKind.sunset,
        '' => ChangeKind.none,
        // A fixed time, and the midnight of a polar day or night.
        _ => ChangeKind.time,
      },
    );
  }
}

/// Opens the connection the state is read on: the session bus in the shell,
/// a private bus in tests.
final scheduleBusProvider = Provider<DBusClient Function()>(
  (ref) => DBusClient.session,
);

/// The schedule's state for the life of the shell. The service computes it;
/// this follows it.
final scheduleStatusProvider =
    NotifierProvider<ScheduleStatusController, ScheduleStatus>(
      ScheduleStatusController.new,
    );

final class ScheduleStatusController extends Notifier<ScheduleStatus> {
  late DBusClient _bus;
  late DBusRemoteObject _service;
  Map<String, DBusValue> _properties = const {};

  @override
  ScheduleStatus build() {
    _bus = ref.read(scheduleBusProvider)();
    _service = DBusRemoteObject(_bus, name: scheduleName, path: schedulePath);
    final changes = _service.propertiesChanged.listen((signal) {
      if (signal.propertiesInterface != scheduleInterface) return;
      _properties = {..._properties, ...signal.changedProperties};
      state = ScheduleRunning.of(_properties);
    });
    // A service that starts (again) after the shell asks first.
    final owners =
        DBusSignalStream(
          _bus,
          sender: 'org.freedesktop.DBus',
          interface: 'org.freedesktop.DBus',
          name: 'NameOwnerChanged',
          signature: DBusSignature('sss'),
        ).listen((signal) {
          final [name, _, owner] = signal.values;
          if (name.asString() != scheduleName) return;
          if (owner.asString().isEmpty) {
            state = ScheduleUnavailable(
              StateError('$scheduleName left the bus'),
            );
          } else {
            unawaited(_read());
          }
        });
    ref.onDispose(() {
      unawaited(changes.cancel());
      unawaited(owners.cancel());
      unawaited(
        _bus.close().catchError((Object error) {
          debugPrint('Dark mode: leaving the bus failed: $error');
        }),
      );
    });
    unawaited(_read());
    return const ScheduleLoading();
  }

  Future<void> _read() async {
    try {
      _properties = await _service
          .getAllProperties(scheduleInterface)
          .timeout(_timeout);
      if (ref.mounted) state = ScheduleRunning.of(_properties);
    } on Object catch (error) {
      debugPrint('Dark mode: reading the schedule failed: $error');
      if (ref.mounted) state = ScheduleUnavailable(error);
    }
  }
}
