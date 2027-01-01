/// Builds: a quick-settings tile that switches this device on or off as a
/// build machine, with a panel that says how it stands and a page in
/// Settings with its rules. The build launcher (`forgerie-launch`) keeps the
/// switch and the rules; this plugin only shows and sets them.
@Plugin()
library;

import 'dart:async';

import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/live_settings_page.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/quick_tile_detail.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'src/build_switch.dart';
import 'src/detail.dart';
import 'src/settings_rows.dart';
import 'src/switch_changes.dart';
import 'src/switch_feed.dart';
import 'src/words.dart';

/// Tap: on, by the rules, or off. Hold: how this device stands.
@Provides(ShellQuickTile)
final class BuildsTile with ShellQuickTileDetail implements ShellQuickTile {
  const BuildsTile();

  @override
  String get id => 'builds.tile';

  @override
  QuickTileState watch(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final launcher = ref.watch(switchFeedProvider);
    final tap = ref.watch(switchChangesProvider);
    return QuickTileState(
      icon: buildsIcon,
      title: buildsName,
      subtitle: switch (launcher) {
        LauncherAsked() => l10n.commonLoading,
        LauncherGone() => l10n.commonUnavailable,
        LauncherKnown() when tap.problemAt(launcher) != null => 'Not changed',
        LauncherKnown(:final now) => stateLine(now),
      },
      // Lit is a promise that builds come here once nothing speaks against
      // it; before the heat test there is none.
      active: switch (launcher) {
        LauncherKnown(:final now) => now.on && now.tested,
        _ => false,
      },
      enabled: switch (launcher) {
        LauncherAsked() => false,
        // A tap asks for it again.
        LauncherGone() => true,
        LauncherKnown(:final now) => now.tested,
      },
      busy: launcher is LauncherAsked || tap.pending,
      // Quick settings draws no words on a tile: while it is on and nothing
      // may start, its glyph loses the accent.
      tint: switch (launcher) {
        LauncherKnown(:final now) when now.on && !now.accepts =>
          QuickTileTint.plain,
        _ => QuickTileTint.none,
      },
      status: switch (launcher) {
        LauncherKnown(:final now) when now.on && now.tested && !now.accepts =>
          const QuickTileStatus.warning(noBuildsNow),
        _ => null,
      },
    );
  }

  @override
  void activate(WidgetRef ref) =>
      unawaited(ref.read(switchChangesProvider.notifier).toggle());

  @override
  String panelTitle(BuildContext context) => buildsName;

  @override
  QuickTileDetail watchDetail(BuildContext context, WidgetRef ref) {
    final launcher = ref.watch(switchFeedProvider);
    return buildsDetail(
      launcher,
      ref.watch(switchChangesProvider).problemAt(launcher),
      (at) => localizedTime(context, at),
    );
  }

  /// The panel has no rows to choose from.
  @override
  void activateDetailRow(WidgetRef ref, String row) {}
}

/// The rules, in Settings > Plugins > Builds and behind the panel's More
/// settings.
@Provides(ShellSettingsPage)
final class BuildsSettings
    implements
        ShellSettingsPage,
        ShellLiveSettingsPage,
        ShellSettingsPageActions {
  const BuildsSettings();

  @override
  String get id => buildsSettingsPageId;

  @override
  String title(BuildContext context) => buildsName;

  /// For a shell that does not follow live pages.
  @override
  List<SettingsEntry> rows(BuildContext context) =>
      buildsRows(const LauncherAsked(), (at) => localizedTime(context, at));

  @override
  List<SettingsEntry> watchRows(BuildContext context, WidgetRef ref) =>
      buildsRows(
        ref.watch(switchFeedProvider),
        (at) => localizedTime(context, at),
      );

  @override
  Future<SettingsPressAnswer> act(WidgetRef ref, SettingsPress press) =>
      pressBuilds(
        ref.read(switchChangesProvider.notifier),
        ref.read(switchFeedProvider),
        press,
      );
}
