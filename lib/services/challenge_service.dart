import 'dart:async';
import 'dart:math';
import '../models/daily_challenge.dart';
import 'key_value_store.dart';
import 'progress_service.dart';

class ChallengeService {
  static const String _challengeKey = 'daily_challenge';

  /// Fan-out point for [watch]; every [saveChallenge] publishes the persisted
  /// value here so listeners can re-render without a restart (UX-2).
  final StreamController<DailyChallenge> _updates =
      StreamController<DailyChallenge>.broadcast();

  /// Optional ledger used to persist the reward once a challenge completes.
  /// When omitted (read-only callers) completion is still recorded, but no
  /// points are awarded.
  final ProgressService? _progressService;

  /// Persistence seam; defaulted to SharedPreferences for production callers
  /// and injectable for hermetic tests.
  final KeyValueStore _store;

  ChallengeService({ProgressService? progressService, KeyValueStore? store})
      : _progressService = progressService,
        _store = store ?? const SharedPreferencesStore();

  final List<DailyChallenge> _templates = [
    DailyChallenge(
      id: 'vocab_5',
      title: 'Word Hunter',
      description: 'Review 5 new vocabulary words',
      type: ChallengeType.vocabulary,
      targetValue: 5,
      rewardPoints: 50,
      date: DateTime.now(),
    ),
    DailyChallenge(
      id: 'flash_10',
      title: 'Flash Master',
      description: 'Complete 10 flashcards',
      type: ChallengeType.flashcards,
      targetValue: 10,
      rewardPoints: 100,
      date: DateTime.now(),
    ),
    DailyChallenge(
      id: 'practice_15',
      title: 'Dedicated Learner',
      description: 'Practice for 15 minutes',
      type: ChallengeType.practice,
      targetValue: 15,
      rewardPoints: 150,
      date: DateTime.now(),
    ),
    DailyChallenge(
      id: 'chat_3',
      title: 'Talkative',
      description: 'Exchange 3 messages with the AI',
      type: ChallengeType.conversation,
      targetValue: 3,
      rewardPoints: 75,
      date: DateTime.now(),
    ),
  ];

  Future<DailyChallenge> getDailyChallenge() async {
    final jsonString = await _store.getString(_challengeKey);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (jsonString != null) {
      final challenge = DailyChallenge.fromJsonString(jsonString);
      final challengeDate = DateTime(
          challenge.date.year, challenge.date.month, challenge.date.day);

      if (challengeDate == today) {
        return challenge;
      }
    }

    // Generate new challenge for today
    final random = Random();
    final template = _templates[random.nextInt(_templates.length)];
    final newChallenge = DailyChallenge(
      id: template.id,
      title: template.title,
      description: template.description,
      type: template.type,
      targetValue: template.targetValue,
      rewardPoints: template.rewardPoints,
      date: today,
    );

    await saveChallenge(newChallenge);
    return newChallenge;
  }

  /// Emits the current challenge immediately, then re-emits on every change.
  ///
  /// The first event comes from [getDailyChallenge] so a listener always has
  /// something to render; later events are pushed by [saveChallenge], which is
  /// how [updateProgress] publishes progress recorded on any screen (UX-2).
  Stream<DailyChallenge> watch() async* {
    yield await getDailyChallenge();
    yield* _updates.stream;
  }

  Future<void> saveChallenge(DailyChallenge challenge) async {
    await _store.setString(_challengeKey, challenge.toJsonString());
    if (!_updates.isClosed) {
      _updates.add(challenge);
    }
  }

  /// Releases the [watch] broadcast channel. The session-owned instance lives
  /// for the whole app run, so this is only called at teardown.
  void dispose() {
    _updates.close();
  }

  Future<void> updateProgress(ChallengeType type, int increment) async {
    final challenge = await getDailyChallenge();
    if (challenge.type == type && !challenge.isCompleted) {
      final newValue = challenge.currentValue + increment;
      final isNowCompleted = newValue >= challenge.targetValue;

      final updatedChallenge = challenge.copyWith(
        currentValue:
            newValue > challenge.targetValue ? challenge.targetValue : newValue,
        isCompleted: isNowCompleted,
      );

      await saveChallenge(updatedChallenge);

      // Award the reward exactly once, on the transition to completed.
      if (isNowCompleted) {
        await _progressService?.addPoints(challenge.rewardPoints);
      }
    }
  }
}
