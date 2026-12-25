/// Tailscale: a quick-settings tile that connects and disconnects the
/// tailnet, with a panel that picks the exit node.
@Plugin()
library;

import 'dart:async';

import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/quick_tile_detail.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'src/detail.dart';
import 'src/tailnet.dart';
import 'src/tailscale_controller.dart';

const tailscaleIcon = Icons.vpn_lock_rounded;

/// Tap: connect or disconnect. Hold: the exit node panel.
@Provides(ShellQuickTile)
final class TailscaleTile implements ShellQuickTile, ShellQuickTileDetail {
  const TailscaleTile();

  @override
  String get id => 'tailscale.tile';

  @override
  QuickTileState watch(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = ref.watch(tailscaleProvider);
    final tailnet = state.tailnet;
    final backend = tailnet?.backend;
    return QuickTileState(
      icon: tailscaleIcon,
      title: 'Tailscale',
      subtitle: switch (state) {
        TailscaleState(loading: true) => l10n.commonLoading,
        TailscaleState(unreachable: true) => l10n.commonUnavailable,
        TailscaleState(problem: Problem.refused) => 'Not allowed',
        TailscaleState(problem: Problem.failed) => l10n.commonError,
        _ => switch (backend) {
          Backend.running => switch (tailnet?.exitNode) {
            final node? => 'via ${node.name}',
            null => 'Connected',
          },
          Backend.stopped => l10n.commonOff,
          Backend.needsLogin || Backend.needsMachineAuth => 'Needs login',
          _ => l10n.commonConnecting,
        },
      },
      active: tailnet?.running ?? false,
      enabled: !state.loading && !_needsLogin(backend),
      busy: state.loading || state.pending == powerChange,
    );
  }

  @override
  void activate(WidgetRef ref) {
    unawaited(ref.read(tailscaleProvider.notifier).toggle());
  }

  @override
  QuickTileDetail watchDetail(BuildContext context, WidgetRef ref) =>
      tailscaleDetail(ref.watch(tailscaleProvider));

  @override
  void activateDetailRow(WidgetRef ref, String row) {
    final controller = ref.read(tailscaleProvider.notifier);
    final tailnet = ref.read(tailscaleProvider).tailnet;
    if (row == lanChange) {
      unawaited(controller.setAllowLan(!(tailnet?.allowLan ?? false)));
    } else if (row == noExitNode) {
      unawaited(controller.useExitNode(null));
    } else if (row.startsWith(exitNodePrefix)) {
      unawaited(controller.useExitNode(row.substring(exitNodePrefix.length)));
    }
  }

  static bool _needsLogin(Backend? backend) =>
      backend == Backend.needsLogin || backend == Backend.needsMachineAuth;
}
