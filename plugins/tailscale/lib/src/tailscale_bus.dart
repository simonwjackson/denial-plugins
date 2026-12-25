import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local_api.dart';
import 'tailnet.dart';

/// The notifications the plugin asks tailscaled for (ipn.NotifyWatchOpt in
/// tailscale's ipn/backend.go): the current state, prefs and netmap first,
/// then their changes, with netmap changes at most every 3 seconds.
/// Engine statistics (bit 0) are left out: tailscaled would send them every
/// 2 seconds.
const ipnBusMask =
    1 <<
        1 // NotifyInitialState
        |
    1 <<
        2 // NotifyInitialPrefs
        |
    1 <<
        3 // NotifyInitialNetMap
        |
    1 << 8; // NotifyRateLimit

/// The wait before the first try to reach tailscaled again; it doubles
/// after each failed try, up to [reconnectMax].
const reconnectFirst = Duration(seconds: 1);
const reconnectMax = Duration(seconds: 60);

/// The local API: tailscaled's socket in the shell, a fake daemon's in
/// tests.
final localApiProvider = Provider<LocalApi>((ref) => const LocalApi());

/// Whether [notify] changes what the plugin shows: the backend state, the
/// prefs (exit node, LAN access, WantRunning), the netmap (peers, exit
/// nodes, this device) or a finished login. Fields tailscaled leaves
/// unchanged are null.
bool changesTailnet(Map<String, Object?> notify) =>
    notify['State'] != null ||
    notify['Prefs'] != null ||
    notify['NetMap'] != null ||
    notify['LoginFinished'] != null;

/// What tailscaled reports, from one status and one prefs read.
@immutable
final class TailscaleRead {
  const TailscaleRead({this.tailnet, this.unreachable = false});

  /// The last read; null until the first one answers.
  final Tailnet? tailnet;

  /// tailscaled does not answer.
  final bool unreachable;
}

/// Tailscale for the tile, its panel and the Settings page: one
/// `watch-ipn-bus` stream for all of them. It reads the status when the
/// stream opens and again only when a notification changes something.
/// With nothing changing it sets no timer and makes no request. When
/// tailscaled restarts or its socket goes, it tries again after
/// [reconnectFirst], doubling up to [reconnectMax]. The stream closes when
/// nothing watches.
final tailscaleBusProvider =
    NotifierProvider.autoDispose<TailscaleBus, TailscaleRead>(TailscaleBus.new);

final class TailscaleBus extends Notifier<TailscaleRead> {
  late LocalApi _api;
  IpnBus? _bus;
  StreamSubscription<Map<String, Object?>>? _notifications;
  Timer? _retry;
  Duration _wait = reconnectFirst;
  bool _closed = false;
  Future<void>? _reading;
  bool _readAgain = false;

  @override
  TailscaleRead build() {
    _api = ref.watch(localApiProvider);
    ref.onDispose(_close);
    unawaited(_open());
    return const TailscaleRead();
  }

  Future<void> _open() async {
    _retry = null;
    try {
      final bus = await _api.watchIpnBus(mask: ipnBusMask);
      if (_closed) return bus.close();
      _bus = bus;
      _notifications = bus.notifications.listen(
        _notified,
        onError: (Object error) => _lost('the stream failed: $error'),
        onDone: () => _lost('tailscaled closed the stream'),
        cancelOnError: true,
      );
    } on Object catch (error) {
      _lost('opening the stream failed: $error');
    }
  }

  void _notified(Map<String, Object?> notify) {
    // tailscaled answers on this stream: the next loss starts over.
    _wait = reconnectFirst;
    if (changesTailnet(notify)) unawaited(refresh());
  }

  void _lost(String why) {
    unawaited(_notifications?.cancel());
    _notifications = null;
    _bus?.close();
    _bus = null;
    if (_closed) return;
    debugPrint('Tailscale: $why; trying again in ${_wait.inSeconds} s');
    state = const TailscaleRead(unreachable: true);
    _retry = Timer(_wait, () => unawaited(_open()));
    _wait = Duration(
      milliseconds: math.min(
        _wait.inMilliseconds * 2,
        reconnectMax.inMilliseconds,
      ),
    );
  }

  /// Reads the status and prefs. A call while a read is on its way makes
  /// that read run once more, and returns when it has.
  Future<void> refresh() {
    if (_reading case final reading?) {
      _readAgain = true;
      return reading;
    }
    return _reading = _read().whenComplete(() => _reading = null);
  }

  Future<void> _read() async {
    do {
      _readAgain = false;
      try {
        final status = await _api.status();
        final prefs = await _api.prefs();
        if (!ref.mounted) return;
        state = TailscaleRead(tailnet: Tailnet.parse(status, prefs));
      } on Object catch (error) {
        debugPrint('Tailscale: reading the status failed: $error');
        if (!ref.mounted) return;
        state = const TailscaleRead(unreachable: true);
      }
    } while (_readAgain && ref.mounted);
  }

  void _close() {
    _closed = true;
    _retry?.cancel();
    unawaited(_notifications?.cancel());
    _bus?.close();
  }
}
