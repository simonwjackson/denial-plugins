import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// A tailscaled that keeps its prefs in memory and answers the local API on
/// a Unix socket of its own: status, prefs, PATCH prefs, and the
/// watch-ipn-bus stream, which it holds open and writes a notification to
/// whenever its prefs change.
final class FakeTailscaled {
  FakeTailscaled._(this._dir, this._server);

  final Directory _dir;
  HttpServer? _server;

  /// The open watch-ipn-bus streams: a client that goes away leaves them.
  final List<Socket> _buses = [];

  int get openBuses => _buses.length;

  /// How many status reads it answered.
  int statusReads = 0;

  /// The mask of each watch-ipn-bus stream opened, in order.
  final List<String?> busMasks = [];

  /// The peers, by node key, as `status` lists them.
  final Map<String, Map<String, Object?>> peers = {
    'nodekey:aka': peer('nAKA', 'aka', online: true),
    'nodekey:rakku': peer('nRAKKU', 'rakku', online: false),
    'nodekey:tate': {
      'ID': 'nTATE',
      'HostName': 'tate',
      'DNSName': 'tate.example.ts.net.',
      'Online': true,
      'ExitNodeOption': false,
    },
  };

  final Map<String, Object?> prefs = {
    'WantRunning': true,
    'ExitNodeID': '',
    'ExitNodeIP': '',
    'ExitNodeAllowLANAccess': false,
  };

  /// Turns every change away, as tailscaled does for a user who is not its
  /// operator.
  bool refuse = false;

  /// The body of each PATCH, in order.
  final List<Map<String, Object?>> edits = [];

  /// Every request's Host header, to check the API's own host name.
  final Set<String?> hosts = {};

  String get socket => '${_dir.path}/tailscaled.sock';

  static Map<String, Object?> peer(String id, String name, {bool? online}) => {
    'ID': id,
    'HostName': name,
    'DNSName': '$name.example.ts.net.',
    'Online': online,
    'ExitNodeOption': true,
    'TailscaleIPs': ['100.64.0.${name.length}'],
  };

  static Future<FakeTailscaled> start() async {
    final dir = await Directory.systemTemp.createTemp('fake-tailscaled');
    final server = await HttpServer.bind(
      InternetAddress(
        '${dir.path}/tailscaled.sock',
        type: InternetAddressType.unix,
      ),
      0,
    );
    final daemon = FakeTailscaled._(dir, server);
    server.listen(daemon._answer);
    return daemon;
  }

  /// tailscaled stops: the streams end and the socket goes away.
  Future<void> goAway() async {
    await dropBuses();
    await _server?.close(force: true);
    _server = null;
    final file = File(socket);
    if (file.existsSync()) file.deleteSync();
  }

  /// tailscaled starts again on the same socket.
  Future<void> comeBack() async {
    final server = await HttpServer.bind(
      InternetAddress(socket, type: InternetAddressType.unix),
      0,
    );
    _server = server;
    server.listen(_answer);
  }

  /// Ends every open stream, as tailscaled does when it restarts.
  Future<void> dropBuses() async {
    final buses = [..._buses];
    _buses.clear();
    for (final bus in buses) {
      bus.destroy();
    }
  }

  int get _state => prefs['WantRunning'] == true ? 6 : 4;

  /// Writes [notify] to every open stream; the fields it leaves out are
  /// null, as tailscaled sends them.
  Future<void> notify(Map<String, Object?> notify) async {
    for (final bus in [..._buses]) {
      await _write(bus, notify);
    }
  }

  Future<void> _write(Socket bus, Map<String, Object?> notify) async {
    final line = jsonEncode({
      'Version': 'fake',
      'ErrMessage': null,
      'LoginFinished': null,
      'State': null,
      'Prefs': null,
      'NetMap': null,
      'Engine': null,
      ...notify,
    });
    try {
      bus.write('$line\n');
      await bus.flush();
    } on Object {
      // The client went away: the stream is gone.
      _buses.remove(bus);
    }
  }

  /// A change made elsewhere, as by the tailscale command.
  Future<void> setFromElsewhere(Map<String, Object?> change) async {
    prefs.addAll(change);
    await notify({'State': _state, 'Prefs': prefs});
  }

  Map<String, Object?> get _status {
    final running = prefs['WantRunning'] == true;
    final exit = prefs['ExitNodeID'];
    return {
      'BackendState': running ? 'Running' : 'Stopped',
      'Peer': running
          ? {
              for (final MapEntry(:key, :value) in peers.entries)
                key: {...value, 'ExitNode': value['ID'] == exit},
            }
          : null,
      'ExitNodeStatus': running && exit != '' ? {'ID': exit} : null,
      'Self': {
        'ID': 'nPHONE',
        'HostName': 'phone',
        'DNSName': 'phone.example.ts.net.',
        'UserID': 7,
        'Tags': ['tag:phones'],
        'TailscaleIPs': ['100.64.0.7', 'fd7a::7'],
      },
      'User': {
        '7': {'LoginName': 'phone.example.ts.net'},
      },
      'CurrentTailnet': {'Name': 'someone@example.com'},
    };
  }

  Future<void> _answer(HttpRequest request) async {
    hosts.add(request.headers.host);
    final response = request.response;
    final path = request.uri.path;
    if (request.method == 'GET' && path == '/localapi/v0/watch-ipn-bus') {
      busMasks.add(request.uri.queryParameters['mask']);
      // The body runs until the connection closes, as tailscaled's does; the
      // socket of its own shows when the client goes away.
      response.headers
        ..chunkedTransferEncoding = false
        ..persistentConnection = false;
      final bus = await response.detachSocket();
      _buses.add(bus);
      bus.listen(
        (_) {},
        onDone: () => _buses.remove(bus),
        onError: (Object _) => _buses.remove(bus),
        cancelOnError: true,
      );
      await _write(bus, {'State': _state, 'Prefs': prefs, 'NetMap': {}});
      return;
    }
    if (request.method == 'GET' && path == '/localapi/v0/status') {
      statusReads++;
      response.write(jsonEncode(_status));
    } else if (request.method == 'GET' && path == '/localapi/v0/prefs') {
      response.write(jsonEncode(prefs));
    } else if (request.method == 'PATCH' && path == '/localapi/v0/prefs') {
      final body = jsonDecode(
        await utf8.decoder.bind(request).join(),
      ) as Map<String, Object?>;
      edits.add(body);
      if (refuse) {
        response.statusCode = HttpStatus.forbidden;
        response.write('Access denied: prefs write access denied\n');
      } else {
        for (final MapEntry(:key, :value) in body.entries) {
          if (key.endsWith('Set') && value == true) {
            final name = key.substring(0, key.length - 3);
            if (name != 'AutoExitNode') prefs[name] = body[name];
          }
        }
        response.write(jsonEncode(prefs));
        await response.close();
        await notify({'State': _state, 'Prefs': prefs});
        return;
      }
    } else {
      response.statusCode = HttpStatus.notFound;
    }
    await response.close();
  }

  Future<void> stop() async {
    await dropBuses();
    await _server?.close(force: true);
    await _dir.delete(recursive: true);
  }
}
