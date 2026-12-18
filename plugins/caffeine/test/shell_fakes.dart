import 'package:caffeine/src/caffeine_controller.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'private_bus.dart';

/// Whether the test's session is locked. Tests lock and unlock it by hand.
final class FakeLock extends Notifier<bool> {
  @override
  bool build() => false;

  void lock() => state = true;

  void unlock() => state = false;
}

final fakeLockProvider = NotifierProvider<FakeLock, bool>(FakeLock.new);

/// Denial's settings with only the plugin options the test sets, and no
/// settings document behind them.
final class FakeSettings extends ShellSettingsController {
  FakeSettings([this.initial = const {}]);

  final Map<String, Object> initial;

  @override
  ShellSettings build() =>
      ShellSettings(plugins: ShellPluginSettings(values: initial));

  @override
  void setPluginOption(String id, Object value) => state = ShellSettings(
    plugins: ShellPluginSettings(values: {...state.plugins.values, id: value}),
  );
}

/// What a shell gives Caffeine: a bus, the lock and Denial's settings.
List<Override> shellOverrides(
  PrivateBus bus, {
  Map<String, Object> options = const {},
}) => [
  caffeineBusProvider.overrideWithValue(bus.connect),
  caffeineLockedProvider.overrideWith((ref) => ref.watch(fakeLockProvider)),
  shellSettingsProvider.overrideWith(() => FakeSettings(options)),
];
