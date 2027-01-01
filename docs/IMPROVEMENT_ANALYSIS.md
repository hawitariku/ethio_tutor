# Ethio Tutor — Comprehensive Improvement Analysis

Date: 2026-12-31 · Toolchain: Flutter 3.50.4 / Dart 3.14.4 (stable)
Scope: full application — `lib/` (13 source areas), `test/`, `assets/`, `android/`, `.github/workflows/`, docs.
Baseline evidence: `flutter analyze` → 0 errors / 0 warnings / 40 deprecation infos; `flutter test` → 75 passing.

This document evaluates the app across six dimensions — **Security, Functionality, User Experience,
Accessibility, Performance, Maintainability** — and lists prioritised, actionable recommendations.
Each item carries implementation steps, expected impact, success criteria, and the tests required to
validate it.

Priority scale: **P0** release/critical · **P1** high · **P2** medium · **P3** low/polish.

---

## 1. Executive summary

The app is a well-scoped, offline-first Amharic/Oromo tutor that wraps the Addis AI API. Its core
logic layer (models + services) is now test-covered and correct. The remaining risk concentrates in
**four themes**:

1. **Secret handling (P0)** — the API key can be bundled into the APK via `assets/.env` and is stored
   unencrypted in `SharedPreferences`.
2. **Release readiness (P0/P1)** — the release build signs with the *debug* keystore and uses the
   placeholder `com.example.*` application id, so it cannot ship to Play Store.
3. **Feature integrity (P1)** — an unattainable achievement, a displayed-but-unused XP reward, and a
   mislabelled “pronunciation check” create user-visible inconsistencies.
4. **Polish gaps (P1)** — accessibility (labels, contrast, motion), localisation, and runtime font
   fetching are the largest quality deltas versus a professional bar.

Recommended sequencing: **fix all P0 first**, then P1 in a single milestone, with CI hardening
(`analysis_options.yaml` + a single pipeline) landed alongside so later work is automatically policed.

---

## 2. Security

| ID | P | Finding | Recommended action | Expected impact | Success criteria |
|----|---|---------|--------------------|-----------------|------------------|
| S1 | P0 | `assets/.env` is declared as an asset (`pubspec.yaml` → `assets/`) and loaded in [main.dart](file:///c:/Users/hawitariku/Desktop/b1/ethio_tutor/lib/main.dart#L18-L25). Any real key placed there ships inside the APK and is trivially extractable. Currently only a placeholder is committed. | 1) Remove `.env` from the bundled assets. 2) Read the key at build time via `--dart-define=ADDIS_AI_API_KEY=…` and `String.fromEnvironment`. 3) Add `assets/.env` and `assets/.env.secret` to `.gitignore`; keep only `.env.example`. 4) Document rotation in `SETUP_GUIDE.md`. | The key never leaves the build environment; leakage requires extractable, rotated secrets. | A built APK contains no `ADDIS_AI_API_KEY` string (`unzip -p app.apk | strings | grep -i addis` → empty); CI passes the key via `--dart-define`. |
| S2 | P0 | Stored API key is plaintext in `SharedPreferences` ([api_key_service.dart](file:///c:/Users/hawitariku/Desktop/b1/ethio_tutor/lib/services/api_key_service.dart#L31-L37)). Readable on rooted devices and via ADB/cloud backup. | Migrate key storage to `flutter_secure_storage` (Android Keystore). Keep non-secret settings in `SharedPreferences`. | Key is encrypted at rest by the OS keystore. | Key file in app sandbox is no longer plaintext; `flutter_secure_storage` read-back test passes; migration reads any legacy `SharedPreferences` key once and re-encrypts. |
| S3 | P1 | Release build signs with the **debug** keystore: [build.gradle.kts](file:///c:/Users/hawitariku/Desktop/b1/ethio_tutor/android/app/build.gradle.kts#L44-L77). | Wire `key.properties` (template already exists) into a real `release` signingConfig; fail the build if missing. | Enables Play Store upload; release artifacts are properly signed. | `flutter build appbundle --release` produces a bundle signed by the release key; debug keystore not referenced in `buildTypes.release`. |
| S4 | P1 | `AndroidManifest.xml` requests `BLUETOOTH` + `BLUETOOTH_ADMIN` that the app never uses ([AndroidManifest.xml](file:///c:/Users/hawitariku/Desktop/b1/ethio_tutor/android/app/src/main/AndroidManifest.xml#L7-L8)). | Delete both permissions. | Smaller permission surface → fewer store/privacy objections. | Manifest lists only `RECORD_AUDIO` + `INTERNET`; STT/TTS still work. |
| S5 | P2 | API/server bodies are surfaced to users (`Error: $e`, and `AIService` exceptions embed `response.body`). | Map technical errors to friendly messages in the UI; log details via a debug-only logger. | No internal detail/PII leaks into the UI. | UI shows a generic retry message for 5xx; body strings never rendered. |
| S6 | P2 | `print()` used for error paths ([home_screen.dart](file:///c:/Users/hawitariku/Desktop/b1/ethio_tutor/lib/screens/home_screen.dart#L271-L273), `browser_tts_service_web.dart`). | Introduce a small logger that is a no-op in release. | No noisy logs; no accidental data logging in production. | `print(` absent from `lib/`; analyzer/lint enforces it. |
| S7 | P2 | Base URL is user-editable and allows `http://`; arbitrary cleartext endpoints possible ([api_key_setup_screen.dart](file:///c:/Users/hawitariku/Desktop/b1/ethio_tutor/lib/screens/api_key_setup_screen.dart#L279-L288)). | Accept `https` only outside debug builds; hint that overrides are for advanced use. | Prevents MITM on cleartext endpoints. | Non-`https` input rejected in release; dev override allowed only in `kDebugMode`. |
| S8 | P3 | Recordings (`user_input_*.m4a`) persist in temp for up to 30 min after transcription (`cleanOldTempFiles`). | Delete the recording immediately after a successful STT call. | Reduced privacy exposure of user voice data. | File removed right after `speechToText` resolves (unit-testable helper). |
| S9 | P3 | `android:allowBackup` is unset (defaults to true). | Set `android:allowBackup="false"` (or a backup rule excluding secrets). | Secrets are not copied into cloud backups. | Manifest sets `allowBackup=false`. |

---

## 3. Functionality

| ID | P | Finding | Recommended action | Expected impact | Success criteria |
|----|---|---------|--------------------|-----------------|------------------|
| F1 | P1 | The `hundredWords` achievement (requires 100 mastered words) is **unattainable**: only ~5 words exist per language ([achievement.dart](file:///c:/Users/hawitariku/Desktop/b1/ethio_tutor/lib/models/achievement.dart#L84-L91), `*_basic.json`). | Either lower the threshold to match current content, or expand the vocabulary set; add a test asserting every achievement is reachable with shipped content. | No dead/unreachable goals shown to users. | A test proves each achievement's `requiredValue` ≤ achievable maximum from bundled assets. |
| F2 | P1 | Daily challenges display “+50 XP” but there is **no XP/points system** — `rewardPoints` is never persisted or consumed ([daily_challenge.dart](file:///c:/Users/hawitariku/Desktop/b1/ethio_tutor/lib/models/daily_challenge.dart#L17), `daily_challenge_widget.dart`). | Implement a minimal points ledger in `UserProgress` (award on completion, surface in Progress screen), or remove the reward text. | UI promise matches reality; adds a motivation loop. | Completing a challenge increases a persisted `totalPoints`; Progress screen shows it; unit test covers the delta. |
| F3 | P1 | LessonScreen’s “Check My Pronunciation” sends the typed text to the AI for *grammar correction*, not pronunciation scoring ([lesson_screen.dart](file:///c:/Users/hawitariku/Desktop/b1/ethio_tutor/lib/lesson_screen.dart#L251-L295)). | Relabel to “Check My Phrase”, or implement real scoring by feeding the recorded audio through STT + comparison. | Removes a misleading affordance. | Button label matches behaviour; if scored, a test verifies the score mapping. |
| F4 | P1 | Flashcard answer buttons are not disabled during the async `_nextCard`; a double-tap submits the **same word twice** and double-counts the challenge ([flashcard_screen.dart](file:///c:/Users/hawitariku/Desktop/b1/ethio_tutor/lib/screens/flashcard_screen.dart#L55-L82)). | Guard with an `_isSubmitting` flag that disables the buttons until the await completes. | Prevents duplicate reviews and corrupted SRS state. | Widget test: rapid double-tap yields exactly one `submitReview`. |
| F5 | P2 | Latent divide-by-zero in flashcard accuracy if `words` is empty (`_correctCount / widget.words.length`). Guarded upstream today. | Add an explicit guard/early-return in the screen. | Removes a crash-if-invariant-breaks path. | Widget test with empty list shows an empty state, no exception. |
| F6 | P2 | No offline handling beyond a SnackBar; AI calls have no queue or graceful degradation messaging. | Show a clear offline banner and let offline features (flashcards, vocabulary) remain fully usable. | Better perceived reliability. | Airplane-mode test: offline features work; AI actions show a friendly offline message. |
| F7 | P2 | `Radio.groupValue` is deprecated ([vocabulary_screen.dart](file:///c:/Users/hawitariku/Desktop/b1/ethio_tutor/lib/screens/vocabulary_screen.dart#L220-L243)). | Migrate to a `RadioGroup` wrapper (or a list of tappable tiles). | Removes a deprecation and future breakage. | Analyzer reports no `Radio.groupValue` info. |
| F8 | P3 | `_openAddisAI` silently no-ops if the URL cannot launch. | Show a SnackBar with the URL when launch fails. | No dead button. | Manual check + widget test with a failing launcher mock. |

---

## 4. User Experience

| ID | P | Finding | Recommended action | Expected impact |
|----|---|---------|--------------------|-----------------|
| U1 | P1 | Flashcard review buttons are emoji-only (❌😐✅⭐) with no undo/skip; meaning is unclear. | Add text labels (“Again/Hard/Good/Perfect”), a “Skip” action, and accessibility nodes. | Fewer errors, clearer flow. |
| U2 | P1 | `DailyChallengeWidget` loads once in `initState`; progress made from the Practice tab is **not reflected** until app restart ([daily_challenge_widget.dart](file:///c:/Users/hawitariku/Desktop/b1/ethio_tutor/lib/widgets/daily_challenge_widget.dart#L18-L29)). | Refresh on tab focus / via a `ValueListenable` trigger (same pattern as Progress tab). | Challenge bar updates live → motivation loop works. |
| U3 | P1 | Vocabulary search re-runs the async query and flashes a spinner on **every keystroke** ([vocabulary_screen.dart](file:///c:/Users/hawitariku/Desktop/b1/ethio_tutor/lib/screens/vocabulary_screen.dart#L85-L89)). | Debounce (~250 ms) and filter the already-loaded in-memory list locally. | Snappier typing, no flicker. |
| U4 | P2 | Splash always waits a fixed 3 s regardless of readiness. | Replace with “min display time + readiness gate”. | Faster perceived start. |
| U5 | P2 | Empty states (“No words found”, empty flashcard set) give no guidance/CTA. | Add explanatory empty states with an action (e.g., “Review all words”). | Users are never stranded. |
| U6 | P3 | Practice chat log is a single growing text blob, not chat bubbles. | Render a message list with user/tutor bubbles. | More legible conversation. |
| U7 | P3 | Language selection is duplicated (dropdown vs. chips) and not shared. | Centralise selected language in one notifier and persist it. | Consistent state across tabs. |

Success criteria (all UX items): verified via widget tests where stateful (U2/U3) and screenshot
review otherwise; staging walkthrough shows no stale/flicker states.

---

## 5. Accessibility

| ID | P | Finding | Recommended action | Expected impact |
|----|---|---------|--------------------|-----------------|
| A1 | P1 | Icon-only controls (mic, volume, filter, TTS) have no `Semantics`/tooltip ([animated_mic_button.dart](file:///c:/Users/hawitariku/Desktop/b1/ethio_tutor/lib/widgets/animated_mic_button.dart#L66-L68)). | Add `Semantics(label: …)` / `IconButton(tooltip: …)` to every icon control. | Screen-reader operable. |
| A2 | P1 | Contrast failures: white text on `AppColors.warning` (#FCDC04) and on `success` in the mastery chip ([vocabulary_screen.dart](file:///c:/Users/hawitariku/Desktop/b1/ethio_tutor/lib/screens/vocabulary_screen.dart#L179-L201)). | Use a dark foreground on light chips / retune `AppColors.warning`. | Passes WCAG AA (≥ 4.5:1 body, ≥ 3:1 large). |
| A3 | P2 | Emoji alone encodes review quality. | Pair every emoji with text + semantics. | Non-visual users understand options. |
| A4 | P2 | Fixed font sizes ignore system text scale (e.g., 48px flashcard word). | Use theme text styles and verify at 200 % scale. | No clipping at large scale. |
| A5 | P2 | Animations (confetti, mic pulse, shimmer) ignore reduce-motion. | Honour `MediaQuery.disableAnimations`. | Comfortable for motion-sensitive users. |
| A6 | P3 | Microphone is long-press-only. | Provide a tap-to-toggle alternative. | Operable via switch access. |
| A7 | P3 | Hardcoded colours (`Colors.grey[600]`, `Colors.orange`) bypass the theme → dark-mode contrast issues. | Route through `Theme.of(context)`/`AppColors` tokens. | Consistent contrast in both themes. |

Success criteria (A1–A7): `flutter test` golden/semantics checks where feasible; manual TalkBack/
VoiceOver pass; contrast verified with a checker (AA).

---

## 6. Performance

| ID | P | Finding | Recommended action | Expected impact | Success criteria |
|----|---|---------|--------------------|-----------------|------------------|
| P1 | P1 | `google_fonts` fetches Noto Sans Ethiopic/Poppins over the **network at runtime**, so first launch depends on connectivity ([app_theme.dart](file:///c:/Users/hawitariku/Desktop/b1/ethio_tutor/lib/theme/app_theme.dart#L27-L31), splash/home). | Bundle the fonts and set `GoogleFonts.config.allowRuntimeFetching = false`. | Eliminates first-run font latency and offline font failure. | Cold start renders correct fonts with networking disabled. |
| P2 | P1 | Vocabulary search churn (see U3). | Debounce + local filter. | Fewer rebuilds/async calls. | Frame budget stable while typing (`flutter run --profile`). |
| P3 | P2 | `_countMasteredWords` constructs a new `VocabularyService()` (re-parsing JSON) on **every** achievement check ([progress_service.dart](file:///c:/Users/hawitariku/Desktop/b1/ethio_tutor/lib/services/progress_service.dart#L116-L125)). | Inject/reuse a single `VocabularyService` instance. | Avoids repeated asset parsing per action. | One parse per session (instrumented counter in test). |
| P4 | P2 | 30 s AI calls with no user-visible progress/cancel. | Add progress feedback and an optional cancel. | No “frozen” feel on slow networks. | UI shows progress; cancel aborts within one frame. |
| P5 | P3 | Startup runs temp cleanup + dotenv before the first frame ([main.dart](file:///c:/Users/hawitariku/Desktop/b1/ethio_tutor/lib/main.dart#L17-L31)). | Defer non-blocking work until after `runApp`. | Slightly faster first frame. | Measured time-to-first-frame improves. |

Success criteria (all): before/after traces under `--profile`; documented in the roadmap’s exit checks.

---

## 7. Maintainability

| ID | P | Finding | Recommended action | Expected impact |
|----|---|---------|--------------------|-----------------|
| M1 | P1 | **No `analysis_options.yaml`** → `flutter_lints` (a dev dependency) is never activated; the 40 deprecation infos are unenforced. | Add `analysis_options.yaml` with `include: package:flutter_lints/flutter.yaml`; treat warnings as errors in CI. | Consistent, enforced code quality. |
| M2 | P1 | CI is fragmented across **9** overlapping workflows (`.github/workflows/`: android-build, build-apk, clean-build, docker-build, fix-and-build, flutter-ci, rebuild-android, simple-build, test-api-key). | Consolidate to `ci.yml` (analyze + test + build) and `release.yml`. Delete the rest. | Predictable, faster, cheaper CI. |
| M3 | P2 | `lib/lesson_screen.dart` sits outside `lib/screens/` while its peers are grouped. | Move it into `lib/screens/` and fix imports. | Consistent project structure. |
| M4 | P2 | Duplicated `_showUnlockedAchievements` (3 screens) and near-identical light/dark theme builders. | Extract a shared helper and a single parameterised theme function. | Less drift, fewer bugs. |
| M5 | P2 | UI is English-only while the product teaches Amharic/Oromo; strings are inline. | Add `flutter_localizations` + `intl`, extract strings to ARB, add `am`/`om` locales. | Locale-appropriate UI; meets the target audience. |
| M6 | P2 | Services call the static `SharedPreferences.getInstance()` directly, complicating isolation. | Introduce thin repository interfaces injected into services. | Easier unit/widget testing. |
| M7 | P2 | No test coverage measured; tests cover only pure logic (no widget tests). | Add `coverage` reporting with a threshold and a widget-test suite. | Regression safety net; visibility. |
| M8 | P3 | `print()` for logging (see S6). | Adopt a logger. | Cleaner output. |
| M9 | P3 | Placeholder `applicationId com.example.ethio_tutor` and app label `ethio_tutor`. | Set a real reverse-DNS id and a human label (“Ethio Tutor”). | Store-ready identity. |

Success criteria (M1–M9): CI green with the new lint config; coverage report published; structure/
grep checks in the PR checklist.

---

## 8. Cross-cutting theme

Four of the highest-value items (S1, S2, S3, M1) are **release-blocking** and independent of feature
work, so they belong in the first milestone. Everything else is sequenced in the roadmap
(`docs/IMPROVEMENT_ROADMAP.md`), and validated per the standards in
(`docs/QUALITY_ASSURANCE_GUIDELINES.md`).
