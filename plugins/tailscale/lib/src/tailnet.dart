import 'package:flutter/foundation.dart';

/// tailscaled's backend state (`BackendState` in its status).
enum Backend {
  running,
  stopped,
  starting,
  needsLogin,
  needsMachineAuth,
  noState,
  unknown;

  static Backend of(Object? value) => switch (value) {
    'Running' => running,
    'Stopped' => stopped,
    'Starting' => starting,
    'NeedsLogin' => needsLogin,
    'NeedsMachineAuth' => needsMachineAuth,
    'NoState' => noState,
    _ => unknown,
  };
}

/// A peer that offers itself as an exit node.
@immutable
final class ExitNode {
  const ExitNode({
    required this.id,
    required this.name,
    required this.online,
    this.location,
    this.addresses = const [],
  });

  /// The node's stable ID, as prefs' `ExitNodeID` names it.
  final String id;

  /// Its MagicDNS name's first label, else its host name.
  final String name;
  final bool online;

  /// "City, Country" for a node that says where it is (Mullvad's do).
  final String? location;
  final List<String> addresses;
}

/// What Tailscale is doing, from one status and one prefs read.
@immutable
final class Tailnet {
  const Tailnet({
    required this.backend,
    this.exitNodes = const [],
    this.exitNodeId,
    this.allowLan = false,
  });

  /// Reads tailscaled's `status` and `prefs` answers.
  factory Tailnet.parse(
    Map<String, Object?> status,
    Map<String, Object?> prefs,
  ) {
    final nodes = <ExitNode>[
      if (status['Peer'] case final Map<String, Object?> peers)
        for (final peer in peers.values)
          if (peer case final Map<String, Object?> peer
              when peer['ExitNodeOption'] == true && peer['ID'] is String)
            ExitNode(
              id: peer['ID'] as String,
              name: _name(peer),
              online: peer['Online'] == true,
              location: _location(peer['Location']),
              addresses: [
                if (peer['TailscaleIPs'] case final List<Object?> ips)
                  for (final ip in ips) ?(ip is String ? ip : null),
              ],
            ),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    String? exitNodeId;
    if (prefs['ExitNodeID'] case final String id when id.isNotEmpty) {
      exitNodeId = id;
    } else if (prefs['ExitNodeIP'] case final String ip when ip.isNotEmpty) {
      exitNodeId = [
        for (final node in nodes)
          if (node.addresses.contains(ip)) node.id,
      ].firstOrNull;
    }
    return Tailnet(
      backend: Backend.of(status['BackendState']),
      exitNodes: nodes,
      exitNodeId: exitNodeId,
      allowLan: prefs['ExitNodeAllowLANAccess'] == true,
    );
  }

  final Backend backend;

  /// The peers that offer an exit, by name.
  final List<ExitNode> exitNodes;

  /// The exit node the user chose; null for none.
  final String? exitNodeId;

  /// The LAN stays reachable while an exit node is in use.
  final bool allowLan;

  bool get running => backend == Backend.running;

  ExitNode? get exitNode => [
    for (final node in exitNodes)
      if (node.id == exitNodeId) node,
  ].firstOrNull;

  static String _name(Map<String, Object?> peer) {
    if (peer['DNSName'] case final String dns when dns.isNotEmpty) {
      final label = dns.split('.').first;
      if (label.isNotEmpty) return label;
    }
    return switch (peer['HostName']) {
      final String host when host.isNotEmpty => host,
      _ => peer['ID'] as String,
    };
  }

  static String? _location(Object? location) {
    if (location is! Map<String, Object?>) return null;
    final parts = [
      for (final key in const ['City', 'Country'])
        if (location[key] case final String part when part.isNotEmpty) part,
    ];
    return parts.isEmpty ? null : parts.join(', ');
  }
}
