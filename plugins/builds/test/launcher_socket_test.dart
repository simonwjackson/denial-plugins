import 'package:flutter_test/flutter_test.dart';

import 'socket_check.dart' as socket;

void main() {
  test('Builds uses the launcher socket without starting children', () async {
    await socket.main(const []);
  });
}
