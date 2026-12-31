import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'build_switch.dart';
import 'launcher.dart';
import 'switch_feed.dart';

/// How long a change that the launcher took may need to show in its stream.
const showLimit = Duration(seconds: 2);

/// The tap on its way, and why the last one did not happen.
@immutable
final class SwitchTap {
  const SwitchTap({this.pending = false, this.problem, this.at});

  final bool pending;
  final LauncherAnswer? problem;

  /// What the launcher last said when [problem] came up.
  final LauncherState? at;

  /// [problem], until the launcher says something new.
  LauncherAnswer? problemAt(LauncherState now) =>
      identical(now, at) ? problem : null;
}

/// What the tile and the page ask of the launcher. Nothing is kept here: the
/// new value comes back on [switchFeedProvider], as one from the Queue page
/// does.
final switchChangesProvider = NotifierProvider<SwitchChanges, SwitchTap>(
  SwitchChanges.new,
);

final class SwitchChanges extends Notifier<SwitchTap> {
  @override
  SwitchTap build() => const SwitchTap();

  /// On by the rules, or off. With no launcher it asks for one again, and
  /// before the dock test has passed it does nothing.
  Future<void> toggle() async {
    if (state.pending) return;
    final BuildSwitch now;
    switch (ref.read(switchFeedProvider)) {
      case LauncherAsked():
        return;
      case LauncherGone():
        return ref.read(switchFeedProvider.notifier).askAgain();
      case LauncherKnown(now: BuildSwitch(tested: false)):
        return;
      case LauncherKnown(now: final known):
        now = known;
    }
    final wanted = now.on ? SwitchSet.off : SwitchSet.auto;
    state = const SwitchTap(pending: true);
    final answer = await _ask([
      'accept',
      wanted.name,
    ], (now) => now.set == wanted);
    if (!ref.mounted) return;
    state = answer is LauncherDid
        ? const SwitchTap()
        : SwitchTap(problem: answer, at: ref.read(switchFeedProvider));
  }

  Future<LauncherAnswer> setCharger(bool on) =>
      _set('charger', _flag(on), (options) => options.charger == on);

  Future<LauncherAnswer> setDarkOrDocked(bool on) => _set(
    'dark_or_docked',
    _flag(on),
    (options) => options.darkOrDocked == on,
  );

  Future<LauncherAnswer> setWifiOnly(bool on) =>
      _set('wifi_only', _flag(on), (options) => options.wifiOnly == on);

  Future<LauncherAnswer> setWifi(List<String> names) => _set(
    'wifi',
    jsonEncode(names),
    (options) => listEquals(options.wifi, names),
  );

  Future<LauncherAnswer> setCores(int cores) =>
      _set('cores', '$cores', (options) => options.cores == cores);

  /// Null: never.
  Future<LauncherAnswer> setOffAfter(int? minutes) => _set(
    'off_after_min',
    minutes == null ? 'never' : '$minutes',
    (options) => options.offAfterMinutes == minutes,
  );

  Future<LauncherAnswer> setAtOff(AtOff atOff) =>
      _set('at_off', atOff.name, (options) => options.atOff == atOff);

  static String _flag(bool on) => on ? 'on' : 'off';

  Future<LauncherAnswer> _set(
    String key,
    String value,
    bool Function(SwitchOptions options) shows,
  ) => _ask(['switch', 'set', key, value], (now) => shows(now.options));

  /// Runs one command, and returns once the stream shows what it did.
  Future<LauncherAnswer> _ask(
    List<String> arguments,
    bool Function(BuildSwitch now) shows,
  ) async {
    final shown = Completer<void>();
    final feed = ref.listen(switchFeedProvider, fireImmediately: true, (
      _,
      state,
    ) {
      if (state case LauncherKnown(:final now) when shows(now)) {
        if (!shown.isCompleted) shown.complete();
      }
    });
    try {
      final answer = await ref.read(launcherProvider).run(arguments);
      if (answer is LauncherDid) {
        await shown.future.timeout(showLimit, onTimeout: () {});
      }
      return answer;
    } finally {
      feed.close();
    }
  }
}
