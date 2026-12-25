import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local_api.dart';
import 'tailnet.dart';
import 'tailscale_bus.dart';

export 'tailscale_bus.dart' show localApiProvider, tailscaleBusProvider;


/// A change on its way, as the panel's rows name it.
const powerChange = 'power';
const lanChange = 'option:lan';
const exitNodePrefix = 'exit:';
const noExitNode = 'exit-none';
String exitNodeChange(String id) => '$exitNodePrefix$id';

/// Why the last change did not happen.
enum Problem {
  /// tailscaled turned it away: the user is not its operator.
  refused,

  /// tailscaled answered with an error or not at all.
  failed,
}

@immutable
final class TailscaleState {
  const TailscaleState({
    this.tailnet,
    this.unreachable = false,
    this.pending,
    this.problem,
  });

  /// The last read; null until the first one answers.
  final Tailnet? tailnet;

  /// The last read found no tailscaled.
  final bool unreachable;

  /// The change on its way ([powerChange], [lanChange], an exit node's).
  final String? pending;

  /// Why the last change failed; cleared by the next change.
  final Problem? problem;

  bool get loading => tailnet == null && !unreachable;

  TailscaleState copyWith({
    Tailnet? tailnet,
    bool? unreachable,
    String? Function()? pending,
    Problem? Function()? problem,
  }) => TailscaleState(
    tailnet: tailnet ?? this.tailnet,
    unreachable: unreachable ?? this.unreachable,
    pending: pending == null ? this.pending : pending(),
    problem: problem == null ? this.problem : problem(),
  );
}

/// A change the tile or the panel asked for: the one on its way and why the
/// last one failed.
typedef TailscaleChange = ({String? pending, Problem? problem});

/// Tailscale as the tile and the panel show it: what tailscaled reports
/// (the shared stream, [tailscaleBusProvider]) and the change on its way.
final tailscaleProvider = Provider.autoDispose<TailscaleState>((ref) {
  final read = ref.watch(tailscaleBusProvider);
  final change = ref.watch(tailscaleChangesProvider);
  return TailscaleState(
    tailnet: read.tailnet,
    unreachable: read.unreachable,
    pending: change.pending,
    problem: change.problem,
  );
});

/// The changes: connect, disconnect, the exit node and LAN access, each one
/// masked PATCH of tailscaled's prefs.
final tailscaleChangesProvider =
    NotifierProvider.autoDispose<TailscaleChanges, TailscaleChange>(
      TailscaleChanges.new,
    );

final class TailscaleChanges extends Notifier<TailscaleChange> {
  @override
  TailscaleChange build() => (pending: null, problem: null);

  TailscaleBus get _bus => ref.read(tailscaleBusProvider.notifier);

  /// Connects or disconnects, as `tailscale up` and `tailscale down` do.
  /// With no tailscaled, reads again instead.
  Future<void> toggle() async {
    final read = ref.read(tailscaleBusProvider);
    final tailnet = read.tailnet;
    if (read.unreachable || tailnet == null) return _bus.refresh();
    return _change(powerChange, {
      'WantRunningSet': true,
      'WantRunning': !tailnet.running,
    });
  }

  /// Routes through the exit node [id], or through none, as
  /// `tailscale set --exit-node=` does.
  Future<void> useExitNode(String? id) =>
      _change(id == null ? noExitNode : exitNodeChange(id), {
        'ExitNodeIDSet': true,
        'ExitNodeID': id ?? '',
        'ExitNodeIPSet': true,
        'ExitNodeIP': '',
        'AutoExitNodeSet': true,
        'AutoExitNode': '',
      });

  /// Keeps the LAN reachable while an exit node is in use, as
  /// `tailscale set --exit-node-allow-lan-access` does.
  Future<void> setAllowLan(bool allow) => _change(lanChange, {
    'ExitNodeAllowLANAccessSet': true,
    'ExitNodeAllowLANAccess': allow,
  });

  Future<void> _change(String change, Map<String, Object?> masked) async {
    if (state.pending != null) return;
    state = (pending: change, problem: null);
    // Holds the stream while the change is on its way.
    final bus = _bus;
    Problem? problem;
    try {
      await ref.read(localApiProvider).editPrefs(masked);
    } on LocalApiRefused catch (error) {
      debugPrint('Tailscale: $error');
      problem = Problem.refused;
    } on Object catch (error) {
      debugPrint('Tailscale: the change failed: $error');
      problem = Problem.failed;
    }
    // tailscaled also announces the change on the stream; this read makes
    // the tile show it before the pending mark goes.
    await bus.refresh();
    if (!ref.mounted) return;
    state = (pending: null, problem: problem);
  }
}
