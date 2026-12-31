// Enforces the coverage thresholds from QUALITY_ASSURANCE_GUIDELINES.md §3
// (TS-1 / M7). Run after `flutter test --coverage`:
//
//   dart run tool/check_coverage.dart
//
// Exits non-zero if any scope falls below its threshold, so CI fails on a
// coverage regression. Generated files (*.g.dart) and the `main.dart`
// bootstrap entry point are excluded from the denominator.
import 'dart:io';

/// A line-coverage threshold for one scope of the tree.
class _Threshold {
  const _Threshold(this.name, this.minimum, this.matches);

  final String name;
  final double minimum;

  /// Returns true when a `lib/`-relative path belongs to this scope.
  final bool Function(String path) matches;
}

/// Files that never count toward coverage.
bool _isIgnored(String path) {
  if (path.endsWith('.g.dart')) return true;
  if (path.endsWith('main.dart')) return true;
  return false;
}

final _thresholds = <_Threshold>[
  _Threshold('models', 0.90, (p) => p.startsWith('lib/models/')),
  _Threshold('services', 0.85, (p) => p.startsWith('lib/services/')),
  _Threshold('widgets/screens', 0.60,
      (p) => p.startsWith('lib/widgets/') || p.startsWith('lib/screens/')),
];

void main(List<String> args) {
  final file = File(
    args.isNotEmpty ? args.first : 'coverage/lcov.info',
  );
  if (!file.existsSync()) {
    stderr.writeln(
      'Coverage file not found at ${file.path}.\n'
      'Run: flutter test --coverage',
    );
    exit(2);
  }

  final perFile = _parseLcov(file.readAsStringSync());

  var totalFound = 0;
  var totalHit = 0;
  final results = <String, (int found, int hit)>{};

  for (final entry in perFile.entries) {
    if (_isIgnored(entry.key)) continue;
    totalFound += entry.value.$1;
    totalHit += entry.value.$2;
    for (final threshold in _thresholds) {
      if (!threshold.matches(entry.key)) continue;
      final current = results[threshold.name] ?? (0, 0);
      results[threshold.name] = (
        current.$1 + entry.value.$1,
        current.$2 + entry.value.$2,
      );
    }
  }

  final failures = <String>[];
  stdout.writeln('Coverage by scope (lines hit / found):');
  for (final threshold in _thresholds) {
    final covered = results[threshold.name] ?? (0, 0);
    final ratio = covered.$1 == 0 ? 0.0 : covered.$2 / covered.$1;
    final ok = ratio >= threshold.minimum;
    if (!ok) failures.add(threshold.name);
    stdout.writeln(
      '  ${ok ? 'PASS' : 'FAIL'}  ${threshold.name.padRight(15)} '
      '${_percent(ratio)}  (min ${_percent(threshold.minimum)})  '
      '${covered.$2}/${covered.$1}',
    );
  }

  final aggregate = totalFound == 0 ? 0.0 : totalHit / totalFound;
  final aggregateOk = aggregate >= 0.70;
  if (!aggregateOk) failures.add('aggregate');
  stdout.writeln(
    '  ${aggregateOk ? 'PASS' : 'FAIL'}  ${'aggregate'.padRight(15)} '
    '${_percent(aggregate)}  (min ${_percent(0.70)})  $totalHit/$totalFound',
  );

  if (failures.isNotEmpty) {
    stderr.writeln('\nCoverage gate failed for: ${failures.join(', ')}');
    exit(1);
  }
  stdout.writeln('\nCoverage gate passed.');
}

String _percent(double value) => '${(value * 100).toStringAsFixed(1)}%';

/// Parses an lcov file into `<lib-relative path> -> (linesFound, linesHit)`.
Map<String, (int, int)> _parseLcov(String contents) {
  final result = <String, (int, int)>{};
  String? currentPath;
  var found = 0;
  var hit = 0;

  void flush() {
    if (currentPath != null) {
      result[currentPath] = (found, hit);
    }
  }

  for (final rawLine in contents.split('\n')) {
    final line = rawLine.trim();
    if (line.startsWith('SF:')) {
      flush();
      found = 0;
      hit = 0;
      final absolute = line.substring(3).replaceAll('\\', '/');
      currentPath = _toLibRelative(absolute);
    } else if (line.startsWith('LF:')) {
      found = int.tryParse(line.substring(3)) ?? 0;
    } else if (line.startsWith('LH:')) {
      hit = int.tryParse(line.substring(3)) ?? 0;
    }
  }
  flush();
  return result;
}

/// Trims an absolute path down to its `lib/...` suffix so the same lcov format
/// works on Windows and CI.
String _toLibRelative(String path) {
  final index = path.indexOf('lib/');
  return index == -1 ? path : path.substring(index);
}
