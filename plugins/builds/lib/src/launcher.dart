import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'launcher_socket.dart';

export 'launcher_socket.dart';

final launcherProvider = Provider<Launcher>((ref) => Launcher.local());
