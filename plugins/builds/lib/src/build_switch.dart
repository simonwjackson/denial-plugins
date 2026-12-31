import 'package:flutter/foundation.dart';

/// What somebody set: `off`, `auto` (on, by the rules) or `on` (on without
/// the rules, which only the Queue page offers).
enum SwitchSet { off, auto, on }

/// What a running build does when the switch goes off.
enum AtOff { stop, pause, finish }

/// The rules the launcher keeps for this device.
@immutable
final class SwitchOptions {
  const SwitchOptions({
    required this.charger,
    required this.darkOrDocked,
    required this.wifiOnly,
    required this.wifi,
    required this.cores,
    required this.offAfterMinutes,
    required this.atOff,
  });

  factory SwitchOptions.parse(Map<String, Object?> json) => SwitchOptions(
    charger: json['charger']! as bool,
    darkOrDocked: json['dark_or_docked']! as bool,
    wifiOnly: json['wifi_only']! as bool,
    wifi: List.unmodifiable((json['wifi']! as List<Object?>).cast<String>()),
    cores: json['cores']! as int,
    offAfterMinutes: json['off_after_min'] as int?,
    atOff: AtOff.values.byName(json['at_off']! as String),
  );

  final bool charger;
  final bool darkOrDocked;
  final bool wifiOnly;
  final List<String> wifi;
  final int cores;

  /// Null: never.
  final int? offAfterMinutes;
  final AtOff atOff;
}

/// This device's build switch, as `forgerie-launch switch` prints it.
@immutable
final class BuildSwitch {
  const BuildSwitch({
    required this.set,
    required this.accepts,
    required this.reason,
    required this.text,
    required this.offAt,
    required this.running,
    required this.paused,
    required this.tested,
    required this.wifiNow,
    required this.coresMax,
    required this.options,
  });

  /// Throws when [json] is not version 1 of the launcher's line.
  factory BuildSwitch.parse(Map<String, Object?> json) {
    if (json['v'] != 1) {
      throw FormatException('version ${json['v']} of the switch is not known');
    }
    final offAt = json['off_at'] as int?;
    return BuildSwitch(
      set: SwitchSet.values.byName(json['set']! as String),
      accepts: json['accepts']! as bool,
      reason: json['reason'] as String? ?? '',
      text: json['text'] as String?,
      offAt: offAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(offAt * 1000),
      running: json['running']! as int,
      paused: json['paused']! as int,
      tested: json['tested']! as bool,
      wifiNow: json['wifi_now'] as String?,
      coresMax: json['cores_max']! as int,
      options: SwitchOptions.parse(json['options']! as Map<String, Object?>),
    );
  }

  final SwitchSet set;

  /// Whether a build may start here now.
  final bool accepts;

  /// The name of what speaks against it; the launcher can add new ones.
  final String reason;

  /// [reason] in the launcher's words.
  final String? text;

  /// When the switch goes off by itself.
  final DateTime? offAt;
  final int running;
  final int paused;

  /// The dock test has passed. Until then nothing starts here.
  final bool tested;
  final String? wifiNow;
  final int coresMax;
  final SwitchOptions options;

  bool get on => set != SwitchSet.off;
}

/// The launcher as this plugin knows it.
@immutable
sealed class LauncherState {
  const LauncherState();
}

/// It has not answered yet.
final class LauncherAsked extends LauncherState {
  const LauncherAsked();
}

/// It is not installed, does not run, or speaks another version.
final class LauncherGone extends LauncherState {
  const LauncherGone();
}

final class LauncherKnown extends LauncherState {
  const LauncherKnown(this.now);

  final BuildSwitch now;
}
