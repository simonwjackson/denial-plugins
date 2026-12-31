import 'dart:async';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bus_lifecycle.dart';
import 'limits.dart';

const powerName = 'org.mountainous.Power1';
final powerPath = DBusObjectPath('/org/mountainous/Power1');
final powerBusProvider = Provider<DBusClient Function()>(
  (ref) => DBusClient.system,
);
final powerProvider = NotifierProvider<PowerController, PowerState>(
  PowerController.new,
);

class PowerState {
  const PowerState({
    this.actual,
    this.pending,
    this.failed = false,
    this.resetting = false,
  });
  final Snapshot? actual;
  final Limits? pending;
  final bool failed;
  final bool resetting;
  Limits? get limits => pending ?? actual?.limits;
}

class PowerController extends Notifier<PowerState> {
  late DBusRemoteObject _service;
  int _generation = 0;
  bool _writing = false;

  @override
  PowerState build() {
    final bus = ref.read(powerBusProvider)();
    _service = DBusRemoteObject(bus, name: powerName, path: powerPath);
    StreamSubscription<Object?> follow(String name) =>
        DBusRemoteObjectSignalStream(
          object: DBusRemoteObject(bus, name: name, path: powerPath),
          interface: powerName,
          name: 'Changed',
          signature: DBusSignature('s'),
        ).listen((signal) {
          if (!ref.mounted || _writing) return;
          try {
            state = PowerState(
              actual: Snapshot.parse(signal.values.single.asString()),
            );
          } on Object {
            unawaited(refresh());
          }
        });
    ref.onDispose(
      followService(bus, powerName, follow, (available) {
        _generation++;
        _writing = false;
        state = PowerState(failed: !available);
        if (available) unawaited(refresh());
      }),
    );
    unawaited(refresh());
    return const PowerState();
  }

  Future<Snapshot> _call(String method, [Limits? limits]) async {
    final reply = await _service
        .callMethod(
          powerName,
          method,
          limits?.arguments.map(DBusUint32.new).toList() ?? const [],
          replySignature: DBusSignature('s'),
        )
        .timeout(const Duration(seconds: 4));
    return Snapshot.parse(reply.values.single.asString());
  }

  Future<void> refresh({bool failed = false}) async {
    final generation = _generation;
    Snapshot? value;
    try {
      value = await _call('GetState');
    } on Object catch (error) {
      debugPrint('Power: $error');
    }
    if (ref.mounted && generation == _generation && !_writing) {
      state = PowerState(actual: value, failed: failed || value == null);
    }
  }

  void apply(Limits limits) {
    if (state.resetting || state.actual == null) return;
    state = PowerState(actual: state.actual, pending: limits);
    if (!_writing) unawaited(_flush());
  }

  void reset() {
    if (state.resetting) return;
    state = PowerState(actual: state.actual, resetting: true);
    if (!_writing) unawaited(_flush());
  }

  // One outstanding write. Drag events replace the waiting request, never
  // the acknowledged ceilings. Reset discards the waiting request.
  Future<void> _flush() async {
    _writing = true;
    final generation = ++_generation;
    while (true) {
      final sent = state.pending;
      Snapshot? answer;
      try {
        answer = await _call(sent == null ? 'Reset' : 'Apply', sent);
      } on Object catch (error) {
        debugPrint('Power: $error');
      }
      if (!ref.mounted || generation != _generation) return;
      if (sent == state.pending) {
        _writing = false;
        if (answer == null) {
          state = PowerState(actual: state.actual, failed: true);
          await refresh(failed: true);
        } else {
          state = PowerState(actual: answer);
        }
        return;
      }
      state = PowerState(
        actual: answer ?? state.actual,
        pending: state.pending,
        resetting: state.resetting,
      );
    }
  }
}
