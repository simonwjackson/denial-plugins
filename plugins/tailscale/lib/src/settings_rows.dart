import 'package:denial_flutter_sdk/plugin_settings.dart';

import 'tailnet.dart';
import 'tailscale_controller.dart';

/// The plugin's page in Settings, as `QuickTileDetail.settingsPageId` names
/// it.
const tailscaleSettingsPageId = 'tailscale.settings';

/// What Settings shows when a value is not known.
const unknown = '—';

/// One read-only line on the page. The SDK has no read-only row: a choice
/// with no choices shows its value, and a tap on it can pick nothing, so
/// nothing is saved in Denial's settings document.
SettingsRow _line(String id, String label, String value, {String note = ''}) =>
    SettingsRow(
      ChoiceOption('tailscale.info.$id', initial: value),
      label: label,
      description: note,
    );

/// The page's rows for [state]: the connection, the account and this
/// device, as tailscaled reports them.
List<SettingsRow> tailscaleSettingsRows(TailscaleState state) {
  final tailnet = state.tailnet;
  final device = tailnet?.device;
  final addresses = device?.addresses ?? const <String>[];
  return [
    _line('status', 'Status', _status(state)),
    _line('exitNode', 'Exit node', switch (tailnet) {
      final tailnet? when tailnet.running =>
        tailnet.exitNode?.name ??
            (tailnet.exitNodeId == null ? 'None' : unknown),
      _ => unknown,
    }),
    _line(
      'account',
      'Account',
      switch (device) {
        ThisDevice(:final login?) => login,
        ThisDevice(tags: [_, ...]) => 'Tagged device',
        _ => unknown,
      },
      note: device == null || device.tags.isEmpty ? '' : device.tags.join(', '),
    ),
    _line('tailnet', 'Tailnet', tailnet?.tailnetName ?? unknown),
    _line('device', 'Device name', device?.name ?? unknown),
    _line(
      'address',
      'Tailscale IP',
      addresses.isEmpty ? unknown : addresses.first,
      note: addresses.skip(1).join(', '),
    ),
  ];
}

String _status(TailscaleState state) {
  if (state.unreachable) return 'Not running';
  return switch (state.tailnet?.backend) {
    null => 'Loading…',
    Backend.running => 'Connected',
    Backend.stopped => 'Disconnected',
    Backend.needsLogin || Backend.needsMachineAuth => 'Needs login',
    Backend.starting || Backend.noState => 'Connecting…',
    Backend.unknown => unknown,
  };
}
