import 'package:denial_flutter_sdk/plugin_settings.dart';

// Settings > Plugins > Dark mode. The service (services/denial-dark-mode)
// reads the same options from Denial's settings document, with the same
// defaults; its tests compare them with these.

/// `off`, `sun` (sunset to sunrise) or `custom` ([darkAt] to [lightAt]).
const schedule = ChoiceOption('dark_mode.schedule', initial: 'sun');

/// The custom dark time, 24-hour `HH:MM`.
const darkAt = TextOption('dark_mode.darkAt', initial: '19:00');

/// The custom light time, 24-hour `HH:MM`.
const lightAt = TextOption('dark_mode.lightAt', initial: '07:00');
