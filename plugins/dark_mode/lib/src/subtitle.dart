import 'schedule_status.dart';

/// The words the subtitle uses that come from the shell's language.
final class SubtitleWords {
  const SubtitleWords({
    required this.on,
    required this.off,
    required this.time,
  });

  final String on;
  final String off;

  /// A clock time, as the shell writes it (12- or 24-hour).
  final String Function(DateTime) time;
}

/// The tile's subtitle: until when the look stays as it is, or On and Off
/// when nothing will change it.
String tileSubtitle({
  required String schedule,
  required bool dark,
  required ScheduleStatus status,
  required SubtitleWords words,
}) {
  final state = dark ? words.on : words.off;
  if (schedule == 'off') return state;
  return switch (status) {
    ScheduleLoading() => state,
    ScheduleUnavailable() => 'No schedule',
    ScheduleRunning(schedule: 'badTimes') => 'Check the times',
    ScheduleRunning(schedule: 'off' || 'unknown') => state,
    ScheduleRunning(nextChange: null) => state,
    ScheduleRunning(nextKind: ChangeKind.sunrise) => 'Until sunrise',
    ScheduleRunning(nextKind: ChangeKind.sunset) => 'Until sunset',
    ScheduleRunning(:final nextChange?) => 'Until ${words.time(nextChange)}',
  };
}
