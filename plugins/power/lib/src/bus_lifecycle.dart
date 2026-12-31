import 'dart:async';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';

// Cancelling a D-Bus signal stream sends RemoveMatch over the same bus.
Future<void> closeBus(
  DBusClient bus,
  List<StreamSubscription<Object?>> listeners,
) async {
  try {
    await Future.wait(listeners.map((listener) => listener.cancel()));
  } on Object catch (error) {
    debugPrint('Power: removing signal listeners failed: $error');
  } finally {
    try {
      await bus.close();
    } on Object catch (error) {
      debugPrint('Power: leaving the bus failed: $error');
    }
  }
}

/// Follow the current sender even if it joins the bus after shell startup.
VoidCallback followService(
  DBusClient bus,
  String name,
  StreamSubscription<Object?> Function(String owner) subscribe,
  void Function(bool available) changed,
) {
  StreamSubscription<Object?>? changes = subscribe(name);
  final owners = bus.nameOwnerChanged.listen((event) {
    if (event.name != name) return;
    unawaited(changes?.cancel());
    final owner = event.newOwner;
    changes = owner == null ? null : subscribe(owner);
    changed(owner != null);
  });
  return () => unawaited(closeBus(bus, [?changes, owners]));
}
