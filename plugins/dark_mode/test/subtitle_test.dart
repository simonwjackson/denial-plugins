import 'package:dark_mode/src/schedule_status.dart';
import 'package:dark_mode/src/subtitle.dart';
import 'package:flutter_test/flutter_test.dart';

const words = SubtitleWords(on: 'On', off: 'Off', time: _time);

String _time(DateTime value) =>
    '${value.hour}:${value.minute.toString().padLeft(2, '0')}';

ScheduleRunning running({
  String schedule = 'sun',
  DateTime? at,
  ChangeKind kind = ChangeKind.none,
}) => ScheduleRunning(schedule: schedule, nextChange: at, nextKind: kind);

String subtitle(
  ScheduleStatus status, {
  String schedule = 'sun',
  bool dark = true,
}) =>
    tileSubtitle(schedule: schedule, dark: dark, status: status, words: words);

void main() {
  final evening = DateTime(2026, 12, 19, 19, 12);

  test('sunset to sunrise names the sun event', () {
    expect(
      subtitle(running(at: evening, kind: ChangeKind.sunrise)),
      'Until sunrise',
    );
    expect(
      subtitle(running(at: evening, kind: ChangeKind.sunset), dark: false),
      'Until sunset',
    );
  });

  test('set times name the time', () {
    expect(
      subtitle(
        running(schedule: 'custom', at: evening, kind: ChangeKind.time),
        schedule: 'custom',
      ),
      'Until 19:12',
    );
  });

  test('with the schedule off the tile says On or Off', () {
    for (final status in [running(), const ScheduleLoading()]) {
      expect(subtitle(status, schedule: 'off'), 'On');
      expect(subtitle(status, schedule: 'off', dark: false), 'Off');
    }
    // Settings says off before the service has caught up.
    expect(
      subtitle(
        running(at: evening, kind: ChangeKind.sunrise),
        schedule: 'off',
      ),
      'On',
    );
    expect(subtitle(running(schedule: 'off'), dark: false), 'Off');
  });

  test('nothing ahead says On or Off', () {
    expect(subtitle(running()), 'On');
    expect(subtitle(running(schedule: 'unknown')), 'On');
  });

  test('a stopped service and bad times say so', () {
    expect(subtitle(ScheduleUnavailable(StateError('gone'))), 'No schedule');
    expect(
      subtitle(running(schedule: 'badTimes'), schedule: 'custom'),
      'Check the times',
    );
  });

  test('the service properties read into a status', () {
    final status = ScheduleRunning.of({});
    expect(status.schedule, '');
    expect(status.nextChange, isNull);
    expect(status.nextKind, ChangeKind.none);
  });
}
