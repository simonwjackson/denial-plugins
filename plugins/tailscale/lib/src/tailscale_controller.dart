import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local_api.dart';
import 'tailnet.dart';

/// How often the tile reads tailscaled again while quick settings shows it.
const refreshEvery = Duration(seconds: 5);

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

/// The local API the tile talks to: tailscaled's socket in the shell, a
/// fake daemon's in tests.
final localApiProvider = Provider<LocalApi>((ref) => const LocalApi());

/// Tailscale while quick settings watches it: read now, then every
/// [refreshEvery], and again after each change.
final tailscaleProvider =
    NotifierProvider.autoDispose<TailscaleController, TailscaleState>(
      TailscaleController.new,
    );

final class TailscaleController extends Notifier<TailscaleState> {
  late LocalApi _api;

  @override
  TailscaleState build() {
    _api = ref.watch(localApiProvider);
    final timer = Timer.periodic(refreshEvery, (_) => unawaited(refresh()));
    ref.onDispose(timer.cancel);
    unawaited(refresh());
    return const TailscaleState();
  }

  /// Reads the status and prefs again.
  Future<void> refresh() async {
    try {
      final status = await _api.status();
      final prefs = await _api.prefs();
      if (!ref.mounted) return;
      state = state.copyWith(
        tailnet: Tailnet.parse(status, prefs),
        unreachable: false,
      );
      ref.read(tailscalePageProvider.notifier).take(state);
    } on Object catch (error) {
      debugPrint('Tailscale: reading the status failed: $error');
      if (!ref.mounted) return;
      state = TailscaleState(
        unreachable: true,
        pending: state.pending,
        problem: state.problem,
      );
    }
  }

  /// Connects or disconnects, as `tailscale up` and `tailscale down` do.
  /// With no tailscaled, reads again instead.
  Future<void> toggle() async {
    final tailnet = state.tailnet;
    if (state.unreachable || tailnet == null) return refresh();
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
    state = state.copyWith(pending: () => change, problem: () => null);
    Problem? problem;
    try {
      await _api.editPrefs(masked);
    } on LocalApiRefused catch (error) {
      debugPrint('Tailscale: $error');
      problem = Problem.refused;
    } on Object catch (error) {
      debugPrint('Tailscale: the change failed: $error');
      problem = Problem.failed;
    }
    await refresh();
    if (!ref.mounted) return;
    state = state.copyWith(pending: () => null, problem: () => problem);
  }
}

/// How often the Settings page reads tailscaled while quick settings does
/// not.
const pageRefreshEvery = Duration(seconds: 30);

/// Tailscale for the plugin's Settings page, for the life of the shell: the
/// shell watches it to give Settings the page. It reads tailscaled every
/// [pageRefreshEvery]; while quick settings shows the tile, the tile's
/// reads reach it too, so the page is current when More settings opens it.
final tailscalePageProvider =
    NotifierProvider<TailscalePageController, TailscaleState>(
      TailscalePageController.new,
    );

final class TailscalePageController extends Notifier<TailscaleState> {
  late LocalApi _api;

  @override
  TailscaleState build() {
    _api = ref.watch(localApiProvider);
    final timer = Timer.periodic(pageRefreshEvery, (_) => unawaited(refresh()));
    ref.onDispose(timer.cancel);
    unawaited(refresh());
    return const TailscaleState();
  }

  /// Takes what the tile read.
  void take(TailscaleState read) {
    if (read.tailnet != null || read.unreachable) {
      state = TailscaleState(
        tailnet: read.tailnet,
        unreachable: read.unreachable,
      );
    }
  }

  Future<void> refresh() async {
    try {
      final status = await _api.status();
      final prefs = await _api.prefs();
      if (!ref.mounted) return;
      state = TailscaleState(tailnet: Tailnet.parse(status, prefs));
    } on Object catch (error) {
      debugPrint('Tailscale: reading the status for Settings failed: $error');
      if (ref.mounted) state = const TailscaleState(unreachable: true);
    }
  }
}
