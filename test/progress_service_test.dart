import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ethio_tutor/models/achievement.dart';
import 'package:ethio_tutor/services/progress_service.dart';
import 'package:ethio_tutor/services/vocabulary_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('completeLesson returns newly unlocked achievements', () async {
    final service = ProgressService();

    final unlocked = await service.completeLesson('am');

    expect(unlocked.map((a) => a.id), contains(Achievements.firstLesson.id));
  });

  test('an achievement is only reported the first time it unlocks', () async {
    final service = ProgressService();

    final first = await service.completeLesson('am');
    expect(first, isNotEmpty);

    final second = await service.completeLesson('am');
    expect(second, isEmpty);
  });

  test('updateAccuracy persists the accuracy value', () async {
    final service = ProgressService();

    await service.updateAccuracy(100);

    final progress = await service.getProgress();
    expect(progress.averageAccuracy, 100);
  });

  test('addPracticeTime accumulates practice minutes', () async {
    final service = ProgressService();

    await service.addPracticeTime(3);
    await service.addPracticeTime(2);

    final progress = await service.getProgress();
    expect(progress.totalPracticeMinutes, 5);
  });

  test('addPoints persists awards and ignores non-positive values', () async {
    final service = ProgressService();

    await service.addPoints(50);
    await service.addPoints(-10);

    expect((await service.getProgress()).totalPoints, 50);
  });

  test('unlocked and locked achievement lists partition the catalogue',
      () async {
    final service = ProgressService();

    await service.completeLesson('am');

    final unlocked = await service.getUnlockedAchievements();
    final locked = await service.getLockedAchievements();

    expect(unlocked.map((a) => a.id), contains(Achievements.firstLesson.id));
    expect(unlocked.length + locked.length, Achievements.all.length);
    expect(
      locked.any((l) => unlocked.any((u) => u.id == l.id)),
      isFalse,
    );
  });

  test('mastered vocabulary words feed the vocabulary achievement', () async {
    final vocabulary = VocabularyService();
    final words = await vocabulary.loadVocabulary('am');
    for (final word in words.take(5)) {
      word.masteryLevel = 5;
    }
    await vocabulary.saveProgress(words);

    final service = ProgressService(vocabularyService: vocabulary);
    final unlocked = await service.completeLesson('am');

    expect(unlocked.map((a) => a.id), contains(Achievements.hundredWords.id));
  });
}
