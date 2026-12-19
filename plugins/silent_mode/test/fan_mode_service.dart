import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';

/// A D-Bus message bus of the test's own, on a socket in a temporary folder.
final class PrivateBus {
  PrivateBus._(this._server, this._folder, this.address);

  static Future<PrivateBus> start() async {
    final folder = await Directory.systemTemp.createTemp('silent-mode-bus-');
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

/// `org.nx809j.FanMode` as nx809j-fan-mode serves it: the mode in memory,
/// `Toggle` and `SetMode`, `PropertiesChanged` on every change. With
/// [refuse], changes answer AccessDenied, as polkit does for a stranger.
final class InMemoryFanModeService extends DBusObject {
  InMemoryFanModeService({this.mode = 'normal'})
    : super(DBusObjectPath('/org/nx809j/FanMode'));

  static const name = 'org.nx809j.FanMode';
  static const interface = 'org.nx809j.FanMode';

  String mode;
  bool refuse = false;
  final List<String> calls = [];

  /// Serves this object under [name] on a connection of its own.
  Future<DBusClient> serve(PrivateBus bus) async {
    final client = bus.connect();
    await client.registerObject(this);
    await client.requestName(name);
    return client;
  }

  /// A change from elsewhere, as the game slider makes.
  Future<void> setFromElsewhere(String next) => _set(next);

  Future<void> _set(String next) async {
    mode = next;
    await emitPropertiesChanged(
      interface,
      changedProperties: {'Mode': DBusString(next)},
    );
  }

  @override
  Future<DBusMethodResponse> getProperty(String iface, String name) async {
    if (iface == interface && name == 'Mode') {
      return DBusGetPropertyResponse(DBusString(mode));
    }
    return DBusMethodErrorResponse.unknownProperty();
  }

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall methodCall) async {
    if (methodCall.interface != interface) {
      return DBusMethodErrorResponse.unknownInterface();
    }
    calls.add(methodCall.name);
    if (refuse) return DBusMethodErrorResponse.accessDenied('not authorized');
    switch (methodCall.name) {
      case 'Toggle':
        await _set(mode == 'silent' ? 'normal' : 'silent');
        return DBusMethodSuccessResponse([DBusString(mode)]);
      case 'SetMode':
        await _set(methodCall.values.single.asString());
        return DBusMethodSuccessResponse();
      default:
        return DBusMethodErrorResponse.unknownMethod();
    }
  }
}
