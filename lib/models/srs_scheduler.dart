import 'vocabulary_word.dart';

/// Immutable outcome of scheduling a single review.
class SrsSchedule {
  /// Mastery level after the review (0–5).
  final int masteryLevel;

  /// Ease factor after the review (clamped to [SrsScheduler.minEase]–[SrsScheduler.maxEase]).
  final double easeFactor;

  /// Time to wait before the word is due again.
  final Duration interval;

  const SrsSchedule({
    required this.masteryLevel,
    required this.easeFactor,
    required this.interval,
  });
}

/// A pure, SM-2-style spaced-repetition scheduler.
///
/// Given the current learning state ([masteryLevel], [easeFactor]) and the
/// [quality] of the latest review, it returns the next state plus the interval
/// until the word is due. It performs no I/O and reads no clock, so it is fully
/// unit-testable; the caller turns [SrsSchedule.interval] into a concrete date.
class SrsScheduler {
  const SrsScheduler._();

  static const double minEase = 1.3;
  static const double maxEase = 3.5;
  static const double defaultEase = 2.5;
  static const int maxMastery = 5;

  /// Ease change applied for each review quality.
  static const Map<ReviewQuality, double> _easeDelta = {
    ReviewQuality.again: -0.2,
    ReviewQuality.hard: -0.15,
    ReviewQuality.okay: 0.0,
    ReviewQuality.good: 0.0,
    ReviewQuality.perfect: 0.1,
  };

  /// Interval for each mastery level (list index == mastery level).
  static const List<Duration> _intervalsByMastery = [
    Duration.zero, // 0 — review immediately
    Duration(days: 1), // 1
    Duration(days: 3), // 2
    Duration(days: 7), // 3
    Duration(days: 14), // 4
    Duration(days: 30), // 5
  ];

  /// Compute the next review state. Pure: the same inputs always produce the
  /// same output.
  static SrsSchedule schedule({
    required ReviewQuality quality,
    required int masteryLevel,
    required double easeFactor,
  }) {
    // Mastery movement: perfect/good advance one step, hard retreats one step,
    // okay holds, and a failed recall ("again") resets to the beginning.
    final int masteryDelta;
    switch (quality) {
      case ReviewQuality.perfect:
      case ReviewQuality.good:
        masteryDelta = 1;
        break;
      case ReviewQuality.okay:
        masteryDelta = 0;
        break;
      case ReviewQuality.hard:
        masteryDelta = -1;
        break;
      case ReviewQuality.again:
        masteryDelta = -masteryLevel; // back to 0
        break;
    }

    final nextMastery = (masteryLevel + masteryDelta).clamp(0, maxMastery);
    final nextEase =
        (easeFactor + _easeDelta[quality]!).clamp(minEase, maxEase);

    return SrsSchedule(
      masteryLevel: nextMastery,
      easeFactor: nextEase,
      interval: intervalForMastery(nextMastery),
    );
  }

  /// Interval until the next review for [masteryLevel], clamped to the known
  /// range so an out-of-range level can never throw.
  static Duration intervalForMastery(int masteryLevel) =>
      _intervalsByMastery[masteryLevel.clamp(0, maxMastery)];
}
