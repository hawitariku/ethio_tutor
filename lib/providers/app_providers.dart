import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/daily_challenge.dart';
import '../services/app_services.dart';

/// The session-wide service graph (see `IM-1`).
///
/// A `ProviderScope` override in `main.dart` supplies the single [AppServices]
/// instance built at startup, so every provider that needs a service shares one
/// instance for the whole session.
final appServicesProvider = Provider<AppServices>(
  (ref) => throw UnimplementedError(
    'appServicesProvider must be overridden with a real AppServices instance',
  ),
);

/// The language the whole app is currently studying (`'am'` or `'om'`).
///
/// Shared by the Practice tab's dropdown and the Vocabulary tab's chips, so the
/// two selectors can never disagree (previously they held independent local
/// state — the U7 stale-data defect).
class SelectedLanguage extends Notifier<String> {
  @override
  String build() => 'am';

  /// Switch the active language for the entire app.
  void select(String languageCode) => state = languageCode;
}

final selectedLanguageProvider =
    NotifierProvider<SelectedLanguage, String>(SelectedLanguage.new);

/// The daily challenge, kept live.
///
/// [ChallengeService.watch] re-emits whenever progress is recorded anywhere in
/// the app, so the challenge bar reflects a flashcard review or a lesson
/// finished on another tab without a restart (UX-2).
final dailyChallengeProvider = StreamProvider<DailyChallenge>(
  (ref) => ref.watch(appServicesProvider).challenge.watch(),
);
