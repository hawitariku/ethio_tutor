import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ethio_tutor/models/vocabulary_word.dart';
import 'package:ethio_tutor/models/user_progress.dart';
import 'package:ethio_tutor/models/daily_challenge.dart';
import 'package:ethio_tutor/models/achievement.dart';
import 'package:ethio_tutor/models/srs_scheduler.dart';

void main() {
  group('VocabularyWord.updateReview', () {
    VocabularyWord newWord() => VocabularyWord(
          id: 'w1',
          word: 'ሰላም',
          translation: 'Hello',
          languageCode: 'am',
          category: VocabularyCategory.greetings,
        );

    test('perfect review can raise the ease factor above the default', () {
      final word = newWord();
      expect(word.easeFactor, 2.5);

      word.updateReview(ReviewQuality.perfect);

      // +0.1 must not be clamped back to the 2.5 starting value.
      expect(word.easeFactor, closeTo(2.6, 1e-9));
      expect(word.masteryLevel, 1);
      expect(word.reviewCount, 1);
    });

    test('again review resets mastery and lowers the ease factor', () {
      final word = newWord()..masteryLevel = 3;

      word.updateReview(ReviewQuality.again);

      expect(word.masteryLevel, 0);
      expect(word.easeFactor, closeTo(2.3, 1e-9));
    });

    test('mastery level is capped at 5', () {
      final word = newWord();
      for (var i = 0; i < 10; i++) {
        word.updateReview(ReviewQuality.good);
      }
      expect(word.masteryLevel, 5);
    });

    test('ease factor never drops below the 1.3 floor', () {
      final word = newWord();
      for (var i = 0; i < 20; i++) {
        word.updateReview(ReviewQuality.again);
      }
      expect(word.easeFactor, greaterThanOrEqualTo(1.3));
    });

    test('next review date is scheduled and not immediately due', () {
      final word = newWord();

      word.updateReview(ReviewQuality.good); // mastery 1 -> +1 day

      expect(word.nextReviewDate, isNotNull);
      expect(word.needsReview(), isFalse);
      expect(word.nextReviewDate!.isAfter(DateTime.now()), isTrue);
    });

    test('json round trip preserves spaced-repetition state', () {
      final word = newWord();
      word.updateReview(ReviewQuality.perfect);

      final restored = VocabularyWord.fromJson(word.toJson());

      expect(restored.easeFactor, word.easeFactor);
      expect(restored.masteryLevel, word.masteryLevel);
      expect(restored.reviewCount, word.reviewCount);
      expect(restored.languageCode, 'am');
      expect(restored.category, VocabularyCategory.greetings);
    });

    test('unknown category falls back to general on decode', () {
      final restored = VocabularyWord.fromJson({
        'id': 'x',
        'word': 'y',
        'translation': 'z',
        'languageCode': 'am',
        'category': 'not_a_real_category',
      });
      expect(restored.category, VocabularyCategory.general);
    });
  });

  group('UserProgress', () {
    test('completeLesson increments counters and starts a streak', () {
      final progress = UserProgress();

      progress.completeLesson('am');

      expect(progress.lessonsCompleted, 1);
      expect(progress.languageProgress['am'], 1);
      expect(progress.currentStreak, 1);
      expect(progress.bestStreak, 1);
    });

    test('accuracy uses a moving average after the first reading', () {
      final progress = UserProgress();

      progress.updateAccuracy(100);
      expect(progress.averageAccuracy, 100);

      progress.updateAccuracy(50);
      // 100 * 0.8 + 50 * 0.2 = 90
      expect(progress.averageAccuracy, closeTo(90, 1e-9));
    });

    test('unlocking the same achievement twice keeps a single entry', () {
      final progress = UserProgress();
      progress.unlockAchievement('first_lesson');
      progress.unlockAchievement('first_lesson');

      expect(progress.unlockedAchievements, ['first_lesson']);
      expect(progress.hasAchievement('first_lesson'), isTrue);
    });

    test('json round trip preserves progress', () {
      final progress = UserProgress()
        ..lessonsCompleted = 4
        ..currentStreak = 2
        ..unlockAchievement('first_lesson');

      final restored = UserProgress.fromJsonString(progress.toJsonString());

      expect(restored.lessonsCompleted, 4);
      expect(restored.currentStreak, 2);
      expect(restored.unlockedAchievements, contains('first_lesson'));
    });

    test('addPoints accumulates and ignores non-positive awards', () {
      final progress = UserProgress();

      progress.addPoints(50);
      progress.addPoints(25);
      progress.addPoints(0);
      progress.addPoints(-10);

      expect(progress.totalPoints, 75);
    });

    test('json round trip preserves totalPoints', () {
      final progress = UserProgress()..addPoints(120);

      final restored = UserProgress.fromJsonString(progress.toJsonString());

      expect(restored.totalPoints, 120);
    });

    test('a legacy payload without totalPoints decodes to zero', () {
      final restored = UserProgress.fromJson({'lessonsCompleted': 3});

      expect(restored.totalPoints, 0);
    });
  });

  group('UserProgress.updateStreak', () {
    test('first ever practice starts a streak of 1', () {
      final p = UserProgress();

      p.updateStreak();

      expect(p.currentStreak, 1);
      expect(p.bestStreak, 1);
      expect(p.lastPracticeDate, isNotNull);
    });

    test('practising again on the same day leaves the streak unchanged', () {
      final p = UserProgress()
        ..currentStreak = 4
        ..bestStreak = 4
        ..lastPracticeDate = DateTime.now();

      p.updateStreak();

      expect(p.currentStreak, 4);
    });

    test('a consecutive day increments current and best streak', () {
      final p = UserProgress()
        ..currentStreak = 1
        ..bestStreak = 1
        ..lastPracticeDate = DateTime.now().subtract(const Duration(days: 1));

      p.updateStreak();

      expect(p.currentStreak, 2);
      expect(p.bestStreak, 2);
    });

    test('a gap larger than one day resets the streak but keeps the best', () {
      final p = UserProgress()
        ..currentStreak = 5
        ..bestStreak = 5
        ..lastPracticeDate = DateTime.now().subtract(const Duration(days: 3));

      p.updateStreak();

      expect(p.currentStreak, 1);
      expect(p.bestStreak, 5);
    });
  });

  group('UserProgress.updateAccuracy', () {
    test('the first reading is stored verbatim', () {
      final p = UserProgress();
      p.updateAccuracy(0);
      expect(p.averageAccuracy, 0);
      expect(p.accuracySamples, 1);
    });

    test('a first reading of 0 is blended into the next reading', () {
      final p = UserProgress();

      p.updateAccuracy(0);
      p.updateAccuracy(100);

      // 0*0.8 + 100*0.2 = 20
      expect(p.averageAccuracy, closeTo(20, 1e-9));
      expect(p.accuracySamples, 2);
    });

    test('accuracySamples round-trips so blending survives a reload', () {
      final p = UserProgress();
      p.updateAccuracy(0);
      p.updateAccuracy(100);

      final restored = UserProgress.fromJsonString(p.toJsonString());
      expect(restored.accuracySamples, 2);

      restored.updateAccuracy(50);
      expect(restored.averageAccuracy, closeTo(20 * 0.8 + 50 * 0.2, 1e-9));
    });

    test('a legacy payload without accuracySamples is treated as one sample',
        () {
      final restored = UserProgress.fromJson({'averageAccuracy': 80.0});

      expect(restored.accuracySamples, 1);
      restored.updateAccuracy(100);
      expect(restored.averageAccuracy, closeTo(84, 1e-9));
    });
  });

  group('DailyChallenge', () {
    DailyChallenge sample({int currentValue = 0, bool isCompleted = false}) =>
        DailyChallenge(
          id: 'ch1',
          title: 'title',
          description: 'desc',
          type: ChallengeType.practice,
          targetValue: 10,
          currentValue: currentValue,
          rewardPoints: 5,
          isCompleted: isCompleted,
          date: DateTime(2026, 1, 2),
        );

    test('progress is 0 when the target is 0 (no divide-by-zero)', () {
      final c = DailyChallenge(
        id: 'x',
        title: 't',
        description: 'd',
        type: ChallengeType.practice,
        targetValue: 0,
        rewardPoints: 0,
        date: DateTime.now(),
      );
      expect(c.progress, 0);
    });

    test('progress is clamped to 1 when overshooting the target', () {
      final c = sample(currentValue: 25);
      expect(c.progress, 1.0);
    });

    test('copyWith updates only the supplied fields', () {
      final c = sample();
      final updated = c.copyWith(currentValue: 3, isCompleted: true);

      expect(updated.currentValue, 3);
      expect(updated.isCompleted, isTrue);
      expect(updated.targetValue, c.targetValue);
      expect(updated.id, c.id);
      expect(updated.rewardPoints, c.rewardPoints);
    });

    test('json round trip preserves every field', () {
      final c = sample(currentValue: 4, isCompleted: true);

      final restored = DailyChallenge.fromJsonString(c.toJsonString());

      expect(restored.id, 'ch1');
      expect(restored.type, ChallengeType.practice);
      expect(restored.currentValue, 4);
      expect(restored.isCompleted, isTrue);
      expect(restored.date, DateTime(2026, 1, 2));
    });

    test('legacy integer type index decodes to the matching enum value', () {
      final restored = DailyChallenge.fromJson({
        'id': 'x',
        'title': 't',
        'description': 'd',
        'type': 2,
        'targetValue': 1,
        'rewardPoints': 1,
        'date': '2026-01-02T00:00:00.000',
      });
      expect(restored.type, ChallengeType.values[2]);
    });

    test('unknown type string falls back to vocabulary', () {
      final restored = DailyChallenge.fromJson({
        'id': 'x',
        'title': 't',
        'description': 'd',
        'type': 'not_a_type',
        'targetValue': 1,
        'rewardPoints': 1,
        'date': '2026-01-02T00:00:00.000',
      });
      expect(restored.type, ChallengeType.vocabulary);
    });

    test('out-of-range integer type falls back to vocabulary', () {
      final restored = DailyChallenge.fromJson({
        'id': 'x',
        'title': 't',
        'description': 'd',
        'type': 99,
        'targetValue': 1,
        'rewardPoints': 1,
        'date': '2026-01-02T00:00:00.000',
      });
      expect(restored.type, ChallengeType.vocabulary);
    });
  });

  group('Achievements.getById', () {
    test('returns the matching achievement for a known id', () {
      expect(Achievements.getById('first_lesson'), Achievements.firstLesson);
    });

    test('returns null for an unknown id', () {
      expect(Achievements.getById('does_not_exist'), isNull);
    });

    test('all achievement ids are unique', () {
      final ids = Achievements.all.map((a) => a.id).toList();
      expect(ids.toSet().length, ids.length);
    });
  });

  group('SrsScheduler.schedule', () {
    test('table: mastery, ease and interval per quality from a fresh word', () {
      final cases =
          <ReviewQuality, ({int mastery, double ease, Duration interval})>{
        ReviewQuality.again: (
          mastery: 0,
          ease: 2.3,
          interval: Duration.zero,
        ),
        ReviewQuality.hard: (
          mastery: 0,
          ease: 2.35,
          interval: Duration.zero,
        ),
        ReviewQuality.okay: (
          mastery: 0,
          ease: 2.5,
          interval: Duration.zero,
        ),
        ReviewQuality.good: (
          mastery: 1,
          ease: 2.5,
          interval: const Duration(days: 1),
        ),
        ReviewQuality.perfect: (
          mastery: 1,
          ease: 2.6,
          interval: const Duration(days: 1),
        ),
      };

      cases.forEach((quality, expected) {
        final result = SrsScheduler.schedule(
          quality: quality,
          masteryLevel: 0,
          easeFactor: 2.5,
        );
        expect(result.masteryLevel, expected.mastery,
            reason: '$quality mastery');
        expect(result.easeFactor, closeTo(expected.ease, 1e-9),
            reason: '$quality ease');
        expect(result.interval, expected.interval, reason: '$quality interval');
      });
    });

    test('better recall never shortens the interval from the same state', () {
      SrsSchedule at(ReviewQuality q) => SrsScheduler.schedule(
            quality: q,
            masteryLevel: 4,
            easeFactor: 2.5,
          );

      expect(at(ReviewQuality.again).interval,
          lessThan(at(ReviewQuality.okay).interval));
      expect(at(ReviewQuality.okay).interval,
          lessThanOrEqualTo(at(ReviewQuality.good).interval));
    });

    test('interval is non-decreasing across mastery levels', () {
      var previous = Duration.zero;
      for (var level = 0; level <= SrsScheduler.maxMastery; level++) {
        final interval = SrsScheduler.intervalForMastery(level);
        expect(interval, greaterThanOrEqualTo(previous));
        previous = interval;
      }
    });

    test('ease is bounded under repeated perfect and failed reviews', () {
      var mastery = 0;
      var ease = 2.5;
      for (var i = 0; i < 50; i++) {
        final r = SrsScheduler.schedule(
          quality: ReviewQuality.perfect,
          masteryLevel: mastery,
          easeFactor: ease,
        );
        mastery = r.masteryLevel;
        ease = r.easeFactor;
      }
      expect(ease, lessThanOrEqualTo(SrsScheduler.maxEase));
      expect(mastery, SrsScheduler.maxMastery);

      mastery = 0;
      ease = 2.5;
      for (var i = 0; i < 50; i++) {
        final r = SrsScheduler.schedule(
          quality: ReviewQuality.again,
          masteryLevel: mastery,
          easeFactor: ease,
        );
        mastery = r.masteryLevel;
        ease = r.easeFactor;
      }
      expect(ease, greaterThanOrEqualTo(SrsScheduler.minEase));
      expect(mastery, 0);
    });

    test('out-of-range mastery clamps instead of throwing', () {
      expect(SrsScheduler.intervalForMastery(-3), Duration.zero);
      expect(SrsScheduler.intervalForMastery(99), const Duration(days: 30));
    });
  });

  group('evaluateAchievements', () {
    test('nothing unlocks at zero progress', () {
      expect(evaluateAchievements(const AchievementProgress(), {}), isEmpty);
    });

    test('reaching a threshold unlocks exactly that achievement', () {
      final unlocked = evaluateAchievements(
        const AchievementProgress(lessonsCompleted: 1),
        {},
      );
      final ids = unlocked.map((a) => a.id);
      expect(ids, contains(Achievements.firstLesson.id));
      expect(ids, isNot(contains(Achievements.tenLessons.id)));
    });

    test('already-unlocked achievements are not reported again', () {
      final unlocked = evaluateAchievements(
        const AchievementProgress(lessonsCompleted: 1),
        {Achievements.firstLesson.id},
      );
      expect(unlocked, isEmpty);
    });

    test('multiple thresholds can unlock in a single evaluation', () {
      final unlocked = evaluateAchievements(
        const AchievementProgress(lessonsCompleted: 50, currentStreak: 30),
        {},
      );
      final ids = unlocked.map((a) => a.id).toSet();
      expect(
          ids,
          containsAll([
            Achievements.firstLesson.id,
            Achievements.tenLessons.id,
            Achievements.fiftyLessons.id,
            Achievements.sevenDayStreak.id,
            Achievements.thirtyDayStreak.id,
          ]));
    });
  });

  group('Achievements are reachable from bundled content', () {
    test('every bounded threshold is achievable', () {
      // Count the words actually bundled with the app; a mastery achievement
      // can never exceed this, and accuracy can never exceed 100%.
      final assetDir = Directory('assets/vocabulary');
      final totalWords = assetDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .fold<int>(
            0,
            (sum, file) =>
                sum + (jsonDecode(file.readAsStringSync()) as List).length,
          );

      expect(totalWords, greaterThan(0));

      final ceiling = <AchievementCategory, int>{
        AchievementCategory.accuracy: 100,
        AchievementCategory.vocabulary: totalWords,
      };

      for (final achievement in Achievements.all) {
        final max = ceiling[achievement.category];
        if (max == null)
          continue; // Unbounded categories (lessons, streaks...).
        expect(
          achievement.requiredValue,
          lessThanOrEqualTo(max),
          reason: '"${achievement.id}" requires ${achievement.requiredValue} '
              'but only $max is achievable from bundled content',
        );
      }
    });
  });
}
