# The ReferenceDesktop arguments a plugin in this collection can fill, each
# with the SDK contract its providers implement, as pubspec.yaml names it.
{
  surfaces = "package:denial_flutter_sdk/surfaces.dart#ShellSurface";
  workAreas = "package:denial_flutter_sdk/surfaces.dart#ShellWorkArea";
  actions = "package:denial_flutter_sdk/actions.dart#ShellAction";
  launcherSources = "package:denial_flutter_sdk/launcher.dart#ShellLauncherSource";
  dashboardCards = "package:denial_flutter_sdk/dashboard.dart#ShellDashboardCard";
  quickTiles = "package:denial_flutter_sdk/dashboard.dart#ShellQuickTile";
  brightnessMapping = "package:denial_flutter_sdk/brightness.dart#ShellBrightnessMapping";
  lockWidgets = "package:denial_flutter_sdk/lock_screen.dart#ShellLockWidget";
  # Not in a Denial release yet: denialwm/denial main since 6e786221 (#474).
  statusMarks = "package:denial_flutter_sdk/status_bar.dart#ShellStatusMark";
  settingsPages = "package:denial_flutter_sdk/plugin_settings.dart#ShellSettingsPage";
  windowRules = "package:denial_flutter_sdk/window_rules.dart#ShellWindowRules";
}
