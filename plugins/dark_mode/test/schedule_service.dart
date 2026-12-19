import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';

/// A D-Bus message bus of the test's own, on a socket in a temporary folder.
final class PrivateBus {
  PrivateBus._(this._server, this._folder, this.address);

  static Future<PrivateBus> start() async {
    final folder = await Directory.systemTemp.createTemp('dark-mode-bus-');
    final server = DBusServer();
    final address = await server.listenAddress(DBusAddress.unix(dir: folder));
    return PrivateBus._(server, folder, address);
  }

  final DBusServer _server;
  final Directory _folder;
  final DBusAddress address;

  DBusClient connect() => DBusClient(address);

  Future<void> close() async {
    await _server.close();
    await _folder.delete(recursive: true);
  }
}

/// `io.github.simonwjackson.DarkMode` as denial-dark-mode serves it: its
/// properties in memory, `PropertiesChanged` with each change.
final class InMemoryScheduleService extends DBusObject {
  InMemoryScheduleService(this.properties)
    : super(DBusObjectPath('/io/github/simonwjackson/DarkMode'));

  static const name = 'io.github.simonwjackson.DarkMode';
  static const interface = 'io.github.simonwjackson.DarkMode';

  final Map<String, DBusValue> properties;

  /// The service's properties for a change at [at], for [kind].
  static Map<String, DBusValue> next({
    String schedule = 'sun',
    DateTime? at,
    String kind = '',
  }) => {
    'Schedule': DBusString(schedule),
    'NextChange': DBusInt64(at == null ? 0 : at.millisecondsSinceEpoch ~/ 1000),
    'NextKind': DBusString(kind),
  };

  /// Serves this object under [name] on a connection of its own.
  Future<DBusClient> serve(PrivateBus bus) async {
    final client = bus.connect();
    await client.registerObject(this);
    await client.requestName(name);
    return client;
  }

  /// The service's state changes, as at a sunset.
  Future<void> change(Map<String, DBusValue> changed) async {
    properties.addAll(changed);
    await emitPropertiesChanged(interface, changedProperties: changed);
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String iface) async =>
      iface == interface
      ? DBusGetAllPropertiesResponse(properties)
      : DBusMethodErrorResponse.unknownInterface();

  @override
  Future<DBusMethodResponse> getProperty(String iface, String name) async {
    final value = iface == interface ? properties[name] : null;
    return value == null
        ? DBusMethodErrorResponse.unknownProperty()
        : DBusGetPropertyResponse(value);
  }
}
