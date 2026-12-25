import 'dart:convert';
import 'dart:io';

/// A tailscaled that keeps its prefs in memory and answers the local API on
/// a Unix socket of its own: status, prefs, and PATCH prefs.
final class FakeTailscaled {
  FakeTailscaled._(this._dir, this._server);

  final Directory _dir;
  final HttpServer _server;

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
    if (request.method == 'GET' && path == '/localapi/v0/status') {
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
      }
    } else {
      response.statusCode = HttpStatus.notFound;
    }
    await response.close();
  }

  Future<void> stop() async {
    await _server.close(force: true);
    await _dir.delete(recursive: true);
  }
}
