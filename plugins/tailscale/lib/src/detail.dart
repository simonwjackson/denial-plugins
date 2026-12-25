import 'package:denial_flutter_sdk/quick_tile_detail.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'settings_rows.dart';
import 'tailnet.dart';
import 'tailscale_controller.dart';

/// The exit node panel for [state]: "None" first, then each node that
/// offers an exit, then whether the LAN stays reachable through one.
QuickTileDetail tailscaleDetail(TailscaleState state) {
  final tailnet = state.tailnet;
  final message = _message(state);
  if (tailnet == null || !tailnet.running) {
    return QuickTileDetail(
      title: 'Tailscale',
      settingsPageId: tailscaleSettingsPageId,
      loading: state.loading,
      message: message,
    );
  }
  final chosen = tailnet.exitNodeId;
  return QuickTileDetail(
    title: 'Tailscale',
    settingsPageId: tailscaleSettingsPageId,
    message:
        message ??
        (tailnet.exitNodes.isEmpty
            ? const QuickTileDetailMessage(
                icon: Icons.public_off_rounded,
                title: 'No exit nodes',
                body: 'No device on this tailnet offers to be one.',
              )
            : null),
    sections: [
      QuickTileDetailSection(
        title: 'Exit node',
        rows: [
          QuickTileDetailRow(
            id: noExitNode,
            icon: Icons.public_off_rounded,
            title: 'None',
            subtitle: 'This device\'s own connection',
            selected: chosen == null,
            busy: state.pending == noExitNode,
          ),
          for (final node in tailnet.exitNodes)
            QuickTileDetailRow(
              id: exitNodeChange(node.id),
              icon: Icons.public_rounded,
              title: node.name,
              subtitle: node.online ? node.location ?? 'Online' : 'Offline',
              selected: node.id == chosen,
              enabled: node.online || node.id == chosen,
              busy: state.pending == exitNodeChange(node.id),
            ),
        ],
      ),
      QuickTileDetailSection(
        rows: [
          QuickTileDetailRow(
            id: lanChange,
            icon: Icons.lan_rounded,
            title: 'Allow LAN access',
            subtitle: chosen == null
                ? 'With an exit node'
                : 'Devices on this network stay reachable',
            selected: tailnet.allowLan,
            enabled: chosen != null,
            busy: state.pending == lanChange,
          ),
        ],
      ),
    ],
  );
}

QuickTileDetailMessage? _message(TailscaleState state) {
  if (state.problem == Problem.refused) {
    return const QuickTileDetailMessage(
      icon: Icons.lock_rounded,
      title: 'Not allowed',
      body:
          'Tailscale takes changes only from root or its operator. '
          'Run once: sudo tailscale set --operator=\$USER',
    );
  }
  if (state.problem == Problem.failed) {
    return const QuickTileDetailMessage(
      icon: Icons.error_outline_rounded,
      title: 'The change failed',
      body: 'tailscaled did not take it. Try again.',
    );
  }
  if (state.unreachable) {
    return const QuickTileDetailMessage(
      icon: Icons.cloud_off_rounded,
      title: 'Tailscale is not running',
      body: 'Nothing answers on tailscaled\'s socket.',
    );
  }
  return switch (state.tailnet?.backend) {
    Backend.stopped => const QuickTileDetailMessage(
      icon: Icons.vpn_lock_rounded,
      title: 'Tailscale is off',
      body: 'Turn it on to choose an exit node.',
    ),
    Backend.needsLogin ||
    Backend.needsMachineAuth => const QuickTileDetailMessage(
      icon: Icons.login_rounded,
      title: 'Not logged in',
      body: 'Log this device in once with tailscale up.',
    ),
    Backend.starting || Backend.noState => const QuickTileDetailMessage(
      icon: Icons.sync_rounded,
      title: 'Connecting',
      body: 'The exit nodes show once Tailscale is up.',
    ),
    _ => null,
  };
}
