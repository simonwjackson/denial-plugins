import 'package:denial_flutter_sdk/plugin_settings.dart';

/// Settings > Plugins > Caffeine: whether Caffeine turns off with the
/// screen. On until the user turns it off, as in Android's Caffeine tiles:
/// a phone in a pocket should not stay awake.
const offWithScreen = SwitchOption('caffeine.offWithScreen', initial: true);
