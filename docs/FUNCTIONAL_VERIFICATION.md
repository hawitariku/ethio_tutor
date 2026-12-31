# Functional Verification Report — Ethio Tutor

Scope: every implemented function under `lib/` (models, services, helpers, AI wrapper).
Method: line-by-line static reading of all source files, a purpose-built automated test
suite driven with valid / edge / invalid inputs, then `flutter analyze`.

Toolchain: Flutter 3.50.4 / Dart 3.14.4 (stable).

## 1. Result summary

| Check | Result |
| --- | --- |
| `flutter test` | **73 passing, 0 failing** |
| `flutter analyze` | **0 errors, 0 warnings**, 40 deprecation infos |
| Defects found | 3 (all low severity, documented below) |

Test files (all under `test/`):

- `models_test.dart` — VocabularyWord, UserProgress, DailyChallenge, Achievements
- `services_test.dart` — ApiKeyService, ChallengeService, VocabularyService
- `progress_service_test.dart` — ProgressService + achievements
- `ai_service_test.dart` — AIService (HTTP, URL/key precedence, TTS extension, errors)
- `utils_test.dart` — temp-file cleanup

The 40 analyzer infos are pre-existing SDK deprecations (`withOpacity`, the
`package:flutter/material.dart` alias, `dart:html`, `Radio.groupValue`) and are unrelated
to the verification work.

## 2. Verified-correct behaviour (selected)

### Models

| Function | Inputs exercised | Observed |
| --- | --- | --- |
| `VocabularyWord.updateReview` | every `ReviewQuality` | ease factor rises on `perfect` (+0.1) and is no longer clamped back to 2.5; falls on `hard`/`again`; clamped to `[1.3, 3.5]`; mastery clamped `[0, 5]`; reviewCount increments |
| `VocabularyWord.needsReview` | null / past / future `nextReviewDate` | null and past ⇒ `true`, future ⇒ `false` |
| `VocabularyWord.fromJson` | unknown `category` | falls back to `VocabularyCategory.general` |
| `UserProgress.updateStreak` | first run, same day, +1 day, +3 days | 1 / unchanged / +1 (and best) / reset to 1 keeping best |
| `UserProgress.completeLesson` | valid language code | increments totals + per-language map + streak |
| `DailyChallenge.progress` | `target == 0`, overshoot, normal | 0 (no divide-by-zero) / clamped to 1 / correct ratio |
| `DailyChallenge._challengeTypeFrom` | name, legacy int index, unknown string, out-of-range int | correct enum / fallback to `vocabulary` |
| `Achievements.getById` | known / unknown id | achievement / `null` |

### Services / helpers

| Function | Inputs exercised | Observed |
| --- | --- | --- |
| `ApiKeyService.saveApiKey/getApiKey/hasApiKey/removeApiKey` | trims, override, clear | persisted correctly; empty base URL keeps the override |
| `ApiKeyService.validateApiKey` | empty, whitespace, < 20 chars | rejected **before** any network I/O |
| `ChallengeService.getDailyChallenge` | cold start, same-day repeat | dated today, zero progress; stable within a day |
| `ChallengeService.updateProgress` | matching / non-matching type, overshoot, post-completion | only matching type advances; value clamped at target; completed challenge frozen |
| `VocabularyService.loadVocabulary` | `am`/`om`/unknown | correct language, `[]` for unknown |
| `VocabularyService.searchWords` | word / translation / pronunciation, mixed case, empty, miss | case-insensitive hits; empty query returns all; miss returns `[]` |
| `VocabularyService.getWordsForReview` / `getMasteredWordsCount` | fresh words | all due, none mastered |
| `VocabularyService.submitReview` | known word | state updated and re-read by a fresh instance |
| `VocabularyService` persistence | both languages | per-language keys never clobber each other |
| `AIService.getAIResponse` | `{response}`, `{response:null}`, plain text, map w/o key, 500 | parses, defaults, returns raw body, stringifies, throws with status+body |
| `AIService` URL/key precedence | runtime vs env, trailing slashes, whitespace | runtime wins, slashes stripped, blank falls back to env |
| `AIService.textToSpeech` | wav / ogg / mpeg / non-200 | correct extension / throws |
| `AIService.speechToText` | missing file | throws "Audio file not found" |
| `cleanOldTempFiles` | missing dir, empty dir, old file, new file | no throw; deletes only files older than `maxAge` |

## 3. Findings (documented defects)

### D1 — `ApiKeyService.saveApiKey`: whitespace-only base URL erases the stored override
`lib/screens/api_key_setup_screen.dart` → `lib/services/api_key_service.dart:34`

```dart
if (baseUrl != null && baseUrl.isNotEmpty) {   // '   ' is not empty
  await prefs.setString(_baseUrlKey, baseUrl.trim());   // stores ''
}
```

A value of `"   "` passes the guard, is trimmed to `""`, and **overwrites** a previously
stored override. `getBaseUrl()` then returns `""` (not the default, because `?? ` only
catches `null`), producing broken request URLs like `/chat_generate`.

Root cause: the guard tests `isNotEmpty` instead of `trim().isNotEmpty`, so the
"is a value provided?" question is answered before whitespace is stripped.

Reachability: not reachable through the UI — `_validateAndSave` always passes an already
trimmed, non-empty URL. Latent only for direct service calls.
Severity: low. Fix: guard on `baseUrl.trim().isNotEmpty`.
Covered by test `ApiKeyService DEFECT: a whitespace-only base URL erases an existing override`.

### D2 — `UserProgress.updateAccuracy`: `0.0` doubles as an "unset" sentinel
`lib/models/user_progress.dart:77`

```dart
if (averageAccuracy == 0.0) {
  averageAccuracy = newAccuracy;          // first reading OR an actual 0 %
} else {
  averageAccuracy = (averageAccuracy * 0.8) + (newAccuracy * 0.2);
}
```

If a user's **first** session scores exactly 0 %, `averageAccuracy` stays `0.0`, so the
**next** reading overwrites it instead of being blended (`0*0.8 + 100*0.2 = 20` would be
expected). The 0 % is silently discarded.

Root cause: the field uses its value domain to encode "no data yet"; `0.0` is both a
valid score and the empty marker. A separate `accuracySampleCount`/`hasAccuracy` flag is
the standard remedy.
Severity: low (affects only a first-session score of exactly 0 %).
Covered by test `documented limitation: a first reading of exactly 0 ...`.

### D3 — `VocabularyService.submitReview`: silent no-op for an unknown word id
`lib/services/vocabulary_service.dart:209`

```dart
final index = allWords.indexWhere((w) => w.id == word.id);
if (index != -1) { ... }   // otherwise: nothing happens, no error, no persist
```

If the word is not in the loaded list (e.g. a caller passes a word built outside
`loadVocabulary`), the review is dropped without feedback and nothing is saved. Not
reachable from the flashcard flow (which only uses words returned by the service), but it
turns a caller bug into silent data loss.
Severity: low / design. Remedy: throw or log for unknown ids, or insert the word.
Covered by test `submitReview is a silent no-op for a word not in the list`.

## 4. Not unit-tested (with rationale)

Interactive/UI code was verified statically and via `flutter analyze`, not by headless
tests, because it depends on platform plugins (`record`, `just_audio`, `permission_handler`,
`url_launcher`) and a live `WidgetsBinding`:

- Screens: `splash`, `home`/`PracticeTab`, `lesson`, `flashcard`, `vocabulary`, `progress`,
  `settings`, `api_key_setup`.
- Widgets: `ProgressRing`, `DailyChallengeWidget`, `AchievementBadge`, `AnimatedMicButton`.
- `BrowserTTSService` (web-only; the stub is a correct no-op off-web).
- `ApiKeyService.validateApiKey` network branches (uses a static `http.post`, so the
  success/401/429/timeout paths need an injectable client to test hermetically).

One latent risk noted while reading `FlashcardScreen`: both `_nextCard` and
`_showCompletionDialog` compute `_correctCount / widget.words.length`, which would divide
by zero if `words` were empty. It is currently guarded upstream — `VocabularyScreen`
shows a snackbar and does **not** navigate when `getWordsForReview` is empty — so the
empty case cannot reach the screen.

## 5. Performance / robustness expectations (by inspection)

- `AIService` bounds every HTTP call with a 30 s timeout (`_requestTimeout`); `validateApiKey`
  uses 10 s. No call can hang the UI indefinitely.
- `textToSpeech` schedules temp-file cleanup fire-and-forget, so cleanup never delays audio.
- `ProgressService` and `VocabularyService` cache in memory to avoid repeated I/O; caches
  are per-instance and per-language.
- All persistence failures in `cleanOldTempFiles` are swallowed so startup never crashes.

## 6. Conclusion

All pure logic in `lib/` behaves as specified across valid, edge, and invalid inputs; the
suite passes 73/73 and the analyzer reports no errors or warnings. Three low-severity,
non-UI-reachable defects were identified (D1–D3) with root causes and suggested fixes.
No runtime errors or incorrect return values were found in the exercised paths.
