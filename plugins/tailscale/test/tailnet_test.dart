import 'package:flutter_test/flutter_test.dart';
import 'package:tailscale/src/tailnet.dart';

void main() {
  final status = <String, Object?>{
    'BackendState': 'Running',
    'Peer': {
      'nodekey:1': {
        'ID': 'nZURICH',
        'HostName': 'ch-zrh-wg-001',
        'DNSName': 'ch-zrh-wg-001.mullvad.ts.net.',
        'Online': true,
        'ExitNodeOption': true,
        'Location': {'Country': 'Switzerland', 'City': 'Zurich'},
        'TailscaleIPs': ['100.70.0.1'],
      },
      'nodekey:2': {
        'ID': 'nAKA',
        'HostName': 'aka-desktop',
        'DNSName': 'Aka.example.ts.net.',
        'Online': true,
        'ExitNodeOption': true,
        'TailscaleIPs': ['100.64.0.2', 'fd7a::2'],
      },
      'nodekey:3': {
        'ID': 'nPHONE',
        'HostName': 'phone',
        'DNSName': '',
        'Online': false,
        'ExitNodeOption': false,
      },
    },
  };

  test('lists the peers that offer an exit, by name', () {
    final tailnet = Tailnet.parse(status, const {});
    expect(tailnet.backend, Backend.running);
    expect(
      [for (final node in tailnet.exitNodes) node.name],
      ['Aka', 'ch-zrh-wg-001'],
    );
    expect(tailnet.exitNodes.last.location, 'Zurich, Switzerland');
    expect(tailnet.exitNodes.first.location, isNull);
    expect(tailnet.exitNode, isNull);
    expect(tailnet.allowLan, isFalse);
  });

  test('the exit node in use comes from prefs, by ID or by IP', () {
    expect(
      Tailnet.parse(status, const {
        'ExitNodeID': 'nZURICH',
        'ExitNodeAllowLANAccess': true,
      }).exitNode?.name,
      'ch-zrh-wg-001',
    );
    final byIp = Tailnet.parse(status, const {
      'ExitNodeID': '',
      'ExitNodeIP': '100.64.0.2',
    });
    expect(byIp.exitNodeId, 'nAKA');
    expect(byIp.allowLan, isFalse);
  });

  test('a stopped daemon has no peers and an unknown state stays unknown', () {
    final stopped = Tailnet.parse(const {
      'BackendState': 'Stopped',
      'Peer': null,
    }, const {});
    expect(stopped.running, isFalse);
    expect(stopped.exitNodes, isEmpty);
    expect(Tailnet.parse(const {}, const {}).backend, Backend.unknown);
  });
}
