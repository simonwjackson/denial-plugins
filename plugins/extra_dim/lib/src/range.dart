/// The bottom 40% of the track spans the display dialog's dimming range.
/// Software dimming is a multiplier (1 means off), not a strength.
abstract final class ExtraDimRange {
  static const stop = 0.4;
  static const _minimum = 0.01;
  static const _darkest = 0.25;

  static ({double backlight, double dimming}) levels(double position) {
    final value = position.clamp(0.0, 1.0);
    if (value < stop) {
      final strength = (stop - value) / stop;
      return (backlight: _minimum, dimming: 1 - strength * (1 - _darkest));
    }
    final fraction = (value - stop) / (1 - stop);
    return (backlight: _minimum + fraction * (1 - _minimum), dimming: 1.0);
  }

  static String readout(double position) {
    final fraction = position < stop
        ? ((stop - position) / stop).clamp(0.0, 1.0)
        : levels(position).backlight;
    return '${(fraction * 100).round()}';
  }

  static double position(double backlight, double dimming) {
    // The dialog can dim the picture even with the backlight above minimum.
    if (dimming < 1) {
      return stop * ((dimming - _darkest) / (1 - _darkest)).clamp(0.0, 1.0);
    }
    final fraction = (backlight - _minimum) / (1 - _minimum);
    return stop + (1 - stop) * fraction.clamp(0.0, 1.0);
  }
}

/// Keep the exact drag position while deniald echoes rounded percentages.
/// A dialog change, wake reset or output switch invalidates that position.
final class LastDrag {
  const LastDrag(this.monitorId, this.position);
  final int monitorId;
  final double position;

  bool matches(int id, double backlight, double dimming) {
    final sent = ExtraDimRange.levels(position);
    int percent(double level) => (level * 100).round();
    return id == monitorId &&
        percent(backlight) == percent(sent.backlight) &&
        percent(dimming) == percent(sent.dimming);
  }
}
