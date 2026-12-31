import '../models/user_progress.dart';
import '../models/achievement.dart';
import 'key_value_store.dart';
import 'vocabulary_service.dart';

/// Service for managing user progress and achievements
class ProgressService {
  static const String _progressKey = 'user_progress';

  /// Persistence seam; defaulted to SharedPreferences for production callers
  /// and injectable for hermetic tests.
  final KeyValueStore _store;

  /// Shared vocabulary service used to count mastered words. Injected from the
  /// `AppServices` graph so the whole session reuses one instance; when absent
  /// (e.g. a bare test instance) mastery is reported as zero.
  final VocabularyService? _vocabulary;

  ProgressService({KeyValueStore? store, VocabularyService? vocabularyService})
      : _store = store ?? const SharedPreferencesStore(),
        _vocabulary = vocabularyService;

  UserProgress? _cachedProgress;

  /// Get current user progress
  Future<UserProgress> getProgress() async {
    if (_cachedProgress != null) {
      return _cachedProgress!;
    }

    final jsonString = await _store.getString(_progressKey);

    if (jsonString != null) {
      _cachedProgress = UserProgress.fromJsonString(jsonString);
    } else {
      _cachedProgress = UserProgress();
    }

    return _cachedProgress!;
  }

  /// Save progress to local storage
  Future<void> saveProgress(UserProgress progress) async {
    await _store.setString(_progressKey, progress.toJsonString());
    _cachedProgress = progress;
  }

  /// Mark a lesson as completed.
  ///
  /// Returns any achievements that were newly unlocked by this action so the
  /// caller can surface them to the user.
  Future<List<Achievement>> completeLesson(String languageCode) async {
    final progress = await getProgress();
    progress.completeLesson(languageCode);
    await saveProgress(progress);
    return _checkAndUnlockAchievements(progress);
  }

  /// Add practice time.
  ///
  /// Returns any achievements that were newly unlocked by this action.
  Future<List<Achievement>> addPracticeTime(int minutes) async {
    final progress = await getProgress();
    progress.addPracticeTime(minutes);
    await saveProgress(progress);
    return _checkAndUnlockAchievements(progress);
  }

  /// Award points earned from a completed daily challenge and persist them.
  ///
  /// Returns any achievements newly unlocked by the award.
  Future<List<Achievement>> addPoints(int points) async {
    final progress = await getProgress();
    progress.addPoints(points);
    await saveProgress(progress);
    return _checkAndUnlockAchievements(progress);
  }

  /// Update accuracy score.
  ///
  /// Returns any achievements that were newly unlocked by this action.
  Future<List<Achievement>> updateAccuracy(double accuracy) async {
    final progress = await getProgress();
    progress.updateAccuracy(accuracy);
    await saveProgress(progress);
    return _checkAndUnlockAchievements(progress);
  }

  /// Check and unlock achievements based on current progress
  Future<List<Achievement>> _checkAndUnlockAchievements(
      UserProgress progress) async {
    // Vocabulary achievements depend on mastered-word counts from the
    // vocabulary service rather than the progress document itself. Gather the
    // aggregate once, then let the pure rules function decide what unlocks.
    final masteredWords = await _countMasteredWords();

    final newlyUnlocked = evaluateAchievements(
      AchievementProgress(
        lessonsCompleted: progress.lessonsCompleted,
        currentStreak: progress.currentStreak,
        averageAccuracy: progress.averageAccuracy,
        totalPracticeMinutes: progress.totalPracticeMinutes,
        masteredWords: masteredWords,
      ),
      progress.unlockedAchievements.toSet(),
    );

    if (newlyUnlocked.isNotEmpty) {
      for (final achievement in newlyUnlocked) {
        progress.unlockAchievement(achievement.id);
      }
      await saveProgress(progress);
    }

    return newlyUnlocked;
  }

  /// Total number of mastered words across all supported languages.
  Future<int> _countMasteredWords() async {
    final vocabulary = _vocabulary;
    if (vocabulary == null) return 0;
    try {
      final am = await vocabulary.getMasteredWordsCount('am');
      final om = await vocabulary.getMasteredWordsCount('om');
      return am + om;
    } catch (_) {
      return 0;
    }
  }

  /// Get all unlocked achievements
  Future<List<Achievement>> getUnlockedAchievements() async {
    final progress = await getProgress();
    return Achievements.all
        .where((a) => progress.hasAchievement(a.id))
        .toList();
  }

  /// Get all locked achievements
  Future<List<Achievement>> getLockedAchievements() async {
    final progress = await getProgress();
    return Achievements.all
        .where((a) => !progress.hasAchievement(a.id))
        .toList();
  }
}
