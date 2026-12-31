import 'challenge_service.dart';
import 'key_value_store.dart';
import 'progress_service.dart';
import 'vocabulary_service.dart';

/// The app's local services, constructed once at startup.
///
/// Building the whole graph in one place (see `main.dart`) guarantees a single
/// [VocabularyService] per session and lets every screen/widget receive shared
/// instances instead of `new`ing their own. The [KeyValueStore] and vocabulary
/// service are injectable so tests can drive the graph with in-memory fakes.
class AppServices {
  final VocabularyService vocabulary;
  final ProgressService progress;
  final ChallengeService challenge;

  AppServices._({
    required this.vocabulary,
    required this.progress,
    required this.challenge,
  });

  factory AppServices({
    KeyValueStore? store,
    VocabularyService? vocabularyService,
  }) {
    final vocabulary = vocabularyService ?? VocabularyService(store: store);
    final progress = ProgressService(
      store: store,
      vocabularyService: vocabulary,
    );
    final challenge = ChallengeService(
      progressService: progress,
      store: store,
    );
    return AppServices._(
      vocabulary: vocabulary,
      progress: progress,
      challenge: challenge,
    );
  }
}
