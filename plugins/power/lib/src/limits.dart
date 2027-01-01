import 'dart:convert';
import 'dart:math';

const positions = [0, 25, 50, 75, 100];

typedef Bounds = ({int low, int high});

final class Limits {
  const Limits(this.level, this.cpu, this.gpu);
  final int level;
  final Bounds cpu;
  final Bounds gpu;

  int get step => (level / 25).round();
  List<int> get arguments => [level, cpu.low, cpu.high, gpu.low, gpu.high];

  Limits at(int step) => Limits(positions[step], cpu, gpu);

  Limits adjust({
    required bool graphics,
    required bool low,
    required int value,
  }) {
    final before = graphics ? gpu : cpu;
    final next = low
        ? (low: value, high: max(value, before.high))
        : (low: min(value, before.low), high: value);
    return Limits(level, graphics ? cpu : next, graphics ? next : gpu);
  }
}

final class Ceiling {
  Ceiling(Map<String, dynamic> json)
    : id = json['id'] as String,
      current = json['current'] as int,
      waiting = json['waiting'] == true,
      cpus = (json['cpus'] as List?)?.cast<int>() ?? const [],
      steps = (json['steps'] as List).cast<int>();
  final String id;
  final int current;

  /// The device is too warm for the chosen ceiling yet; Power sets it as soon
  /// as it can. Older services do not say.
  final bool waiting;
  final List<int> cpus;
  final List<int> steps;

  String get label {
    if (id == 'gpu') return 'GPU';
    if (cpus.isEmpty) return 'CPU $id';
    if (cpus.last - cpus.first + 1 != cpus.length) {
      return "CPU ${cpus.join(', ')}";
    }
    return cpus.length == 1
        ? 'CPU ${cpus.first}'
        : 'CPU ${cpus.first}–${cpus.last}';
  }

  String get frequency =>
      '${current % 1000 == 0 ? current ~/ 1000 : current / 1000} MHz';

  /// No step fits the range. A ceiling that waits is not the chosen one, so
  /// it says nothing about the range.
  bool outside(Limits limits) {
    if (waiting) return false;
    final bounds = id == 'gpu' ? limits.gpu : limits.cpu;
    final span = steps.last - steps.first;
    final offset = (current - steps.first) * 100;
    return offset < bounds.low * span || offset > bounds.high * span;
  }
}

final class Snapshot {
  const Snapshot(this.limits, this.domains);
  final Limits limits;
  final List<Ceiling> domains;
  factory Snapshot.parse(String message) {
    final data = jsonDecode(message) as Map<String, dynamic>;
    final limits = Limits(
      data['level'] as int,
      (low: data['cpuLow'] as int, high: data['cpuHigh'] as int),
      (low: data['gpuLow'] as int, high: data['gpuHigh'] as int),
    );
    if (limits.arguments.any((v) => v < 0 || v > 100) ||
        limits.cpu.low > limits.cpu.high ||
        limits.gpu.low > limits.gpu.high) {
      throw const FormatException('Invalid bounds');
    }
    final domains = (data['domains'] as List)
        .cast<Map<String, dynamic>>()
        .map(Ceiling.new)
        .toList();
    if (domains.any((d) => d.steps.isEmpty)) {
      throw const FormatException('No clock steps');
    }
    return Snapshot(limits, domains);
  }
}
