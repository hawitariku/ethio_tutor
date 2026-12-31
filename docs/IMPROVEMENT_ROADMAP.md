# Ethio Tutor — Implementation Roadmap

Date: 2026-12-31 · Companion to [`IMPROVEMENT_ANALYSIS.md`](IMPROVEMENT_ANALYSIS.md) and
[`QUALITY_ASSURANCE_GUIDELINES.md`](QUALITY_ASSURANCE_GUIDELINES.md).

This roadmap turns the findings in `IMPROVEMENT_ANALYSIS.md` into an ordered set of milestones.
Item IDs (S·, F·, U·, A·, P·, M·) are stable and match the analysis document exactly.

---

## 1. Sequencing principle

The analysis doc sets the ordering rule verbatim:

> *"fix all P0 first, then P1 in a single milestone, with CI hardening (`analysis_options.yaml` + a
> single pipeline) landed alongside so later work is automatically policed."*

So the roadmap is:

| Order | Milestone | Priority band | Gate to exit |
|-------|-----------|---------------|--------------|
| 0 | **Baseline** | — | ✅ already green (see §2) |
| 1 | **Release-blockers & CI hardening** | P0 (+ M1/M2) | APK carries no secret; app store-signable; lint + single pipeline enforced |
| 2 | **High-value correctness & polish** | P1 | All P1 items closed; no unreachable goals; live challenge loop; AA contrast on flagged chips |
| 3 | **Hardening & consistency** | P2 | Deprecations cleared; offline/empty states; coverage threshold met |
| 4 | **Polish** | P3 | Low-severity items closed; store identity finalised |

Each milestone is independently shippable. Milestones 2–4 must not start until Milestone 1's lint and
CI gates exist, because those gates are what keep later work honest.

---

## 2. Milestone 0 — Baseline (complete)

| Item | Evidence |
|------|----------|
| Functional verification | [`FUNCTIONAL_VERIFICATION.md`](FUNCTIONAL_VERIFICATION.md) — 3 defects (D1–D3) found, fixed, tests flipped |
| Analyzer | `flutter analyze` → **0 errors / 0 warnings** · 40 deprecation infos |
| Tests | `flutter test` → **75 passing** |
| Toolchain | Flutter 3.50.4 · Dart 3.14.4 stable |

D1–D3 (whitespace base-URL wipe, accuracy `0.0` sentinel, silent `submitReview` no-op) are **closed**;
this roadmap does not reopen them.

---

## 3. Milestone 1 — Release-blockers & CI hardening

**Objective:** make the app safe to distribute and put automatic quality gates in place before any
feature work.

| ID | Item | Depends on | Exit evidence |
|----|------|-----------|---------------|
| S1 | Remove bundled `assets/.env`; inject key via `--dart-define` + `String.fromEnvironment`; git-ignore secret files | — | `unzip -p app.apk \| strings \| grep -i addis` → empty |
| S2 | Move API key to `flutter_secure_storage`; one-time migration from `SharedPreferences` | — | Key not plaintext in sandbox; migration test passes |
| M1 | Add `analysis_options.yaml` including `package:flutter_lints/flutter.yaml`; fail CI on warnings | — | CI red on any warning; deprecation infos visible |
| M2 | Consolidate 9 workflows → `ci.yml` (analyze + test + build) and `release.yml` | M1 | Only two workflow files remain; both green |

**Cross-cutting check for this milestone:** the four items are independent, so they can proceed in
parallel, but M1 must land before M2 finalises the CI gate.

**Testing requirements**

- S1: build a release APK in CI and run the secret-scan step above as a **failing gate** if the string
  is found.
- S2: unit test the migration path (legacy plaintext → secure store → read back) and assert the
  `SharedPreferences` value is cleared afterwards.
- M1: the new config must produce the same **0 error / 0 warning** baseline; introduce a deliberate
  warning to confirm the gate trips, then remove it.
- M2: confirm the surviving `ci.yml` runs `flutter analyze` + `flutter test` + a build job on a clean
  checkout.

---

## 4. Milestone 2 — High-value correctness & polish (all P1)

**Objective:** close every P1 item so the product matches its own promises and its audience. Grouped by
theme; groups are independent and can be parallelised.

### 4a. Release signing & permissions (security follow-on)

| ID | Item | Depends on | Exit evidence |
|----|------|-----------|---------------|
| S3 | Wire `key.properties` into a real `release` signingConfig; fail build if absent | — | `flutter build appbundle --release` uses the release key |
| S4 | Delete unused `BLUETOOTH` / `BLUETOOTH_ADMIN` permissions | — | Manifest lists only `RECORD_AUDIO` + `INTERNET`; STT/TTS still work |

### 4b. Feature integrity (functionality)

| ID | Item | Depends on | Exit evidence |
|----|------|-----------|---------------|
| F1 | Make `hundredWords` reachable (lower threshold or expand vocabulary) | — | Test: every achievement's `requiredValue` ≤ achievable max from bundled assets |
| F2 | Implement minimal XP ledger in `UserProgress` (or remove the reward text) | — | Completing a challenge raises a persisted `totalPoints`; Progress screen shows it |
| F3 | Relabel "Check My Pronunciation" → "Check My Phrase" (or implement real scoring) | — | Label matches behaviour; test covers score mapping if scored |
| F4 | Guard flashcard answer buttons with `_isSubmitting` to stop double-submit | — | Widget test: rapid double-tap → exactly one `submitReview` |

### 4c. Live UX & interaction

| ID | Item | Depends on | Exit evidence |
|----|------|-----------|---------------|
| U1 | Text labels + Skip on review buttons; add semantics nodes | — | Emoji meanings clear; screen-reader operable |
| U2 | Refresh `DailyChallengeWidget` via focus / `ValueListenable` trigger | F2 (points surfaced) | Challenge bar updates without restart |
| U3 | Debounce (~250 ms) vocabulary search; filter in-memory list locally | — | Typing shows no spinner flicker; frame budget stable |

### 4d. Accessibility

| ID | Item | Depends on | Exit evidence |
|----|------|-----------|---------------|
| A1 | `Semantics` / tooltips on every icon-only control | — | TalkBack announces all controls |
| A2 | Fix contrast: dark foreground on light chips; retune `AppColors.warning` | — | Flagged combinations pass WCAG AA (≥ 4.5:1 body, ≥ 3:1 large) |

### 4e. Performance

| ID | Item | Depends on | Exit evidence |
|----|------|-----------|---------------|
| P1 | Bundle fonts; `GoogleFonts.config.allowRuntimeFetching = false` | — | Cold start renders correct fonts with networking disabled |
| P2 | Debounce + local filter for search (pairs with U3) | U3 | Fewer rebuilds; stable frame budget under `--profile` |

**Testing requirements**

- F4 and U2/U3 are **stateful** → mandatory widget tests per
  [`QUALITY_ASSURANCE_GUIDELINES.md` §4](QUALITY_ASSURANCE_GUIDELINES.md).
- F1 is a **content invariant** → a test that walks the achievement list and the shipped `*.json` assets.
- A2 is verified with a contrast checker at the documented values; A1 with a manual TalkBack pass.
- P1 is verified by a networking-disabled cold start under `--profile`.

---

## 5. Milestone 3 — Hardening & consistency (P2)

| ID | Item | Depends on | Exit evidence |
|----|------|-----------|---------------|
| S5 | Friendly UI error messages; log details debug-only | S6/M8 | UI shows generic retry message for 5xx; bodies never rendered |
| S6 | Introduce no-op-in-release logger | — | `print(` absent from `lib/`; lint enforces |
| S7 | Reject non-`https` base URL outside `kDebugMode` | — | Non-https rejected in release; dev override debug-only |
| F5 | Explicit empty-list guard in flashcard screen | — | Widget test: empty list shows empty state, no exception |
| F6 | Offline banner; keep offline features usable | — | Airplane-mode test: offline features work; AI shows friendly message |
| F7 | Migrate `Radio.groupValue` → `RadioGroup`/tiles | M1 | Analyzer reports no `Radio.groupValue` info |
| U4 | Splash: min display time + readiness gate | — | Perceived start faster; no fixed 3 s wait |
| U5 | Actionable empty states with CTA | — | No stranded states; screenshot review |
| A3 | Pair emoji with text + semantics | U1 | Non-visual users understand options |
| A4 | Theme text styles; respect system text scale | — | No clipping at 200 % scale |
| A5 | Honour `MediaQuery.disableAnimations` | — | Confetti/mic/shimmer reduce-motion safe |
| P3 | Reuse a single `VocabularyService` instance | — | One asset parse per session (instrumented counter) |
| P4 | Progress feedback + optional cancel on 30 s AI calls | — | UI shows progress; cancel aborts within one frame |
| M3 | Move `lib/lesson_screen.dart` → `lib/screens/` | — | Structure matches peers; imports fixed |
| M4 | Extract shared achievement helper + single theme function | — | Duplication removed; grep shows one definition |
| M5 | `flutter_localizations` + `intl`; extract strings to ARB; add `am`/`om` | M1 | Locale-appropriate UI |
| M6 | Thin repository interfaces injected into services | — | Services unit-testable without static `SharedPreferences` |
| M7 | `coverage` reporting with an enforced threshold + widget-test suite | M1 | Coverage report published; threshold met |

---

## 6. Milestone 4 — Polish (P3)

| ID | Item | Exit evidence |
|----|------|---------------|
| S8 | Delete recording immediately after successful STT | File removed right after `speechToText` resolves (unit-testable helper) |
| S9 | `android:allowBackup="false"` (or backup rule excluding secrets) | Manifest sets `allowBackup=false` |
| F8 | SnackBar when `_openAddisAI` cannot launch | Widget test with failing launcher mock |
| U6 | Practice log as chat bubbles | Legible conversation; screenshot review |
| U7 | Centralise + persist selected language in one notifier | Consistent state across tabs |
| A6 | Tap-to-toggle mic alternative to long-press | Operable via switch access |
| A7 | Route hardcoded colours through theme tokens | Consistent contrast in both themes |
| M8 | Adopt logger (pairs with S6) | `print(` absent; clean output |
| M9 | Real reverse-DNS `applicationId` + human app label | Store-ready identity |

---

## 7. Dependency summary

- **M1 blocks M2** (lint config before CI consolidation) and gates Milestones 2–4.
- **U3 ↔ P2** are the same change; land them together.
- **S6 ↔ M8** are the same logger; land them together.
- **F2 → U2** (surface points before refreshing the challenge bar).
- **U1 → A3** (text labels before emoji semantics).
- **S5 → S6/M8** (needs the logger to keep details out of the UI).

All other items within a milestone are independent and parallelisable.

---

## 8. Milestone exit criteria (apply to every milestone)

A milestone is complete only when **all** of the following hold:

1. Every item in the milestone meets its per-item success criteria above.
2. `flutter analyze` → **0 errors / 0 warnings** (and 0 infos once M1 lands).
3. `flutter test` → all passing, including any new tests the item requires.
4. Coverage threshold from [`QUALITY_ASSURANCE_GUIDELINES.md` §3](QUALITY_ASSURANCE_GUIDELINES.md) is met.
5. The CI pipeline (`ci.yml`) is green on the merge commit.
6. New/changed user-visible strings, permissions, and manifest entries are reflected in the docs.

---

## 9. Deviation & change control

- Any item that cannot meet its stated success criteria must be re-scoped in this file **before**
  merging, with the reason recorded — do not silently drop a success criterion.
- New findings are appended to `IMPROVEMENT_ANALYSIS.md` first (with an ID and priority), then
  scheduled here; the analysis doc remains the single source of truth for findings.
