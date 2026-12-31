# Ethio Tutor — Technical Recommendations

Date: 2026-12-31 · Toolchain: **Flutter 3.50.4 / Dart 3.14.4 (stable)**
Companion to [`IMPROVEMENT_ANALYSIS.md`](IMPROVEMENT_ANALYSIS.md) (findings S·/F·/U·/A·/P·/M·),
[`IMPROVEMENT_ROADMAP.md`](IMPROVEMENT_ROADMAP.md) (sequencing) and
[`QUALITY_ASSURANCE_GUIDELINES.md`](QUALITY_ASSURANCE_GUIDELINES.md) (gates).

This document is **decision support**, not a findings list: where `IMPROVEMENT_ANALYSIS.md` says
*what is wrong*, this file says *which option to choose, why, and what it costs*. Each recommendation
carries a rationale, the alternatives weighed, trade-offs, implementation complexity, expected
benefit, and testable success criteria.

---

## 0. Context snapshot (verified against the current tree)

| Aspect | Current state |
|---|---|
| Framework | Flutter 3.50.4 / Dart 3.14.4 — recent, keep it |
| Scope | ~28 Dart files: 4 models, 7 services, 6 screens, 4 widgets, 2 theme, 1 util |
| Persistence | `SharedPreferences` only (`user_progress`, `vocabulary_data_<lang>`, `daily_challenge`, settings); per-language vocabulary keys + legacy migration |
| Networking | `http` package inside `AIService`; **30 s** timeout on AI calls, **10 s** on key validation; no retries/interceptors |
| AI backend | Addis AI HTTP API (`chat_generate`, `stt`, `audio`) + web `SpeechSynthesis` for free TTS |
| Secrets | `assets/.env` (placeholder) bundled as an asset; runtime key in plaintext `SharedPreferences` |
| State | `StatefulWidget` + `setState`; one `ValueNotifier` for theme and one for Progress-tab refresh; `IndexedStack` main nav |
| DI | None — services instantiated ad hoc (`VocabularyService()`, `ChallengeService()`), `ProgressService` shared via constructor, `BrowserTTSService` a singleton |
| Tests | 5 files, **75 passing**, unit-only (no widget/integration), no coverage reporting |
| CI | **9** overlapping workflows; `analysis_options.yaml` **now present** (with `flutter_lints`) — supersedes the M1 premise in the analysis doc |
| Platform | Android manifest still requests `BLUETOOTH`/`BLUETOOTH_ADMIN`; release build signs with the **debug** keystore; `applicationId com.example.ethio_tutor` |

Complexity scale used below: **S** ≤ ~1 day · **M** ~1–3 days · **L** ≥ ~1 week (relative effort, not a schedule).

---

## 1. Decision snapshot

| ID | Category | Recommendation (chosen option) | Reject | Cx | Priority |
|----|----------|-------------------------------|--------|----|----------|
| **ST-1** | Stack | Adopt **Riverpod** for shared state; keep `setState` for local UI | Provider / Bloc / GetX | L | P1 |
| **ST-2** | Stack | Keep `http`; wrap it in a small **typed API client** with retry+logging | Dio | M | P1 |
| **ST-3** | Stack | Keep **Navigator 1.0**; add a typed route helper only when deep links appear | go_router now | S | P2 |
| **ST-4** | Stack | Move secrets to **`--dart-define` + `String.fromEnvironment`**; stop bundling `.env` | Keep dotenv | M | **P0** |
| **ST-5** | Stack | Store the API key in **`flutter_secure_storage`** (migrate once) | Keep plaintext | M | **P0** |
| **ST-6** | Stack | Bundle **Noto Sans Ethiopic**, disable runtime font fetching | Keep `google_fonts` fetch | M | P1 |
| **ST-7** | Stack | Add **`flutter_localizations` + `intl`** (ARB), localise to `en/am/om` | English-only | L | P2 |
| **ST-8** | Stack | Introduce a tiny **`AppLogger`** (no-op in release) | `print` / `logger` pkg | S | P2 |
| **AR-1** | Architecture | Introduce **repository interfaces** between services and `SharedPreferences` | Direct static prefs | M | P1 |
| **AR-2** | Architecture | Deepen the **offline-first** contract (optimistic writes + AI as enhancement) | Online-only AI | M | P1 |
| **AR-3** | Architecture | Promote a single **SRS engine** (SM-2 corrected) shared by all study surfaces | Inline tweaks | M | P1 |
| **AR-4** | Architecture | Make achievement unlock a **pure rules function** over an aggregate | Side-effecting scans | S | P1 |
| **IM-1** | Implementation | Consolidate services into an injected **`AppServices`** graph (composition root) | Global singletons | M | P1 |
| **IM-2** | Implementation | Fix the **double-submit** on flashcards (`_isSubmitting` guard) | — | S | P1 |
| **IM-3** | Implementation | Make `hundredWords` reachable; add a **content-invariant** test | Silent dead goal | S | P1 |
| **IM-4** | Implementation | Implement a **points ledger** or remove the XP promise | Display-only XP | M | P1 |
| **PE-1** | Performance | **Debounce** vocabulary search; filter in memory | Re-query per keystroke | S | P1 |
| **PE-2** | Performance | Cache/garble-share `VocabularyService`; parse assets **once per session** | New instance per check | S | P2 |
| **PE-3** | Performance | Adopt **`ListView.builder`/`Sliver`** discipline + `const` in hot lists | — | S | P2 |
| **PE-4** | Performance | Defer startup work (temp cleanup, dotenv) off the first frame | — | S | P3 |
| **SE-1** | Security | **Release signing** via `key.properties`; fail build if absent | Debug keystore | M | P0 |
| **SE-2** | Security | Strip unused **BLUETOOTH** permissions; set `allowBackup="false"` | — | S | P0/P3 |
| **SE-3** | Security | Reject non-**https** base URL outside `kDebugMode` | Allow cleartext | S | P2 |
| **SE-4** | Security | **Delete recordings** immediately after STT; stop leaking bodies to UI | 30-min retention | S | P2 |
| **UX-1** | UX | Text labels + Skip + semantics on review controls | Emoji-only | S | P1 |
| **UX-2** | UX | **Live-refresh** the daily-challenge bar | Restart to update | S | P1 |
| **UX-3** | UX | Empty states with a CTA; chat-bubble log | Stranded states | M | P2 |
| **UX-4** | UX | Fix **WCAG AA contrast** on light chips; honour reduce-motion/text-scale | — | M | P1 |
| **TS-1** | Quality | Add **widget + golden** tests; enforce **coverage** threshold | Unit-only | M | P1 |
| **TS-2** | Quality | Collapse **9 workflows → 2** (`ci.yml`, `release.yml`); fail on warnings | Fragmented CI | M | P1 |

---

## 2. Evaluation framework

Recommendations were scored against six weighted criteria. Weights reflect the product's reality —
a consumer language app that must (a) ship to a store, (b) not leak a paid API key, and (c) be
maintainable by a small team.

| Criterion | Weight | Meaning |
|---|---|---|
| Security / privacy | 25% | Key handling, PII (voice), permissions, transport |
| Correctness / integrity | 20% | Learning logic, achievements, persisted state |
| Maintainability | 20% | Testability, structure, blast radius of change |
| User-perceived quality | 15% | Latency, clarity, accessibility |
| Delivery risk | 10% | Migration cost, regression surface |
| Store/release readiness | 10% | Signing, identity, policy compliance |

---

## 3. Category A — Technology stack choices

### ST-1 · State management: adopt **Riverpod** (keep `setState` locally)
- **Rationale.** `IndexedStack` tabs currently share nothing but a `ValueNotifier` and a manually
  threaded `refreshTrigger`; selected language is duplicated (dropdown vs chips, U7); the daily
  challenge bar can't see progress made elsewhere (U2). These are exactly shared/derived-state
  problems. Riverpod gives compile-safe, testable, disposal-aware providers with no `BuildContext`
  dependency, which also unblocks the repository work in AR-1.
- **Options weighed.**
  | Option | Fit | Why / why not |
  |---|---|---|
  | **Riverpod** | ★ best | Compile-time safety, testable without widgets, `AsyncValue` maps cleanly onto the existing `Future`-based services, no code-gen required to start |
  | Provider | good | Familiar, small; but weaker composition and no `AsyncValue`-style loading/error ergonomics |
  | Bloc | overkill | Event/state ceremony exceeds an app with this few flows |
  | GetX | avoid | Opinionated, poor long-term maintainability signal for a public repo |
- **Trade-offs.** + Testability, single source of truth, kills U2/U7 by construction. − A one-time
  migration of 6 screens; a new concept for contributors; risk of over-providerisation if applied to
  purely local state (mitigate: **only** shared/derived state goes in providers).
- **Complexity.** L (incremental — migrate the language selector and challenge bar first, then the rest).
- **Expected benefit.** Removes a whole class of "stale data" defects; makes services mock-injectable.
- **Success criteria.** Selected language persists and is identical across Practice/Vocabulary; the
  daily-challenge bar updates without restart; each migrated screen has a widget test driving the
  provider; `flutter analyze` stays 0/0.

### ST-2 · HTTP: keep `http`, wrap it in a typed client (reject Dio)
- **Rationale.** `AIService` already isolates transport, but key resolution, timeout, and error
  shaping are hand-rolled and duplicated with `ApiKeyService.validateApiKey` (which uses a raw static
  `http.post` and is therefore untestable hermetically). A thin typed client centralises URL/key
  precedence, retry/backoff for transient 5xx, and structured errors — without a new dependency.
- **Trade-offs.** + No new dependency; keeps the 30 s/10 s timeout contract; makes the network layer
  injectable (already partly done via `client`). − Hand-rolling retry/interceptors is code you own.
  Dio would give interceptors/cancellation for free but adds a dependency and a migration for a
  ~3-endpoint API.
- **Complexity.** M.
- **Expected benefit.** One place for auth/headers/retry; `validateApiKey` becomes unit-testable via
  `MockClient` (required by QA §4).
- **Success criteria.** All Addis calls flow through one client; `validateApiKey` success/401/429/
  timeout branches covered with `MockClient`; no behavioural change to happy paths.

### ST-3 · Navigation: keep Navigator 1.0 for now
- **Rationale.** The app has a flat, single-stack flow; deep links and nested routes are not
  requirements. `go_router` would be speculative complexity.
- **Trade-offs.** + Zero migration. − When deep links / web URLs are needed, a later migration cost.
  Adopt `go_router` **only** when a concrete need appears (e.g. shareable lesson links).
- **Complexity.** S (do nothing beyond a route-name constant file).
- **Success criteria.** No duplicated literal route strings; still 0/0 analyze.

### ST-4 · Secrets: `--dart-define` + `String.fromEnvironment` (drop bundled `.env`) — **P0**
- **Rationale.** `pubspec.yaml` declares `assets/` (which includes `assets/.env`), and `main.dart`
  loads it, so any real key placed there ships inside the APK and is trivially extractable (S1).
  Today it holds only a placeholder — this is the moment to change the mechanism before a real key
  is ever committed.
- **Options weighed.** (a) keep `flutter_dotenv` bundled — rejected, ships the secret; (b) build-time
  `--dart-define` — chosen; (c) remote per-user provisioning — a future product decision, not needed now.
- **Trade-offs.** + Key never enters the artifact; works with the existing runtime-override path
  (`apiKeyProvider`). − Contributors must pass `--dart-define` locally; requires CI secret wiring.
- **Complexity.** M (touch `main.dart`, `pubspec.yaml` assets, `.gitignore`, CI, `SETUP_GUIDE.md`).
- **Expected benefit.** Eliminates the highest-severity release risk.
- **Success criteria.** QA §6.1 secret scan on the built APK returns empty; CI passes the key via
  `--dart-define`; `.gitignore` covers `assets/.env` and `assets/.env.secret`.

### ST-5 · Key at rest: `flutter_secure_storage` with one-time migration — **P0**
- **Rationale.** The API key is plaintext in `SharedPreferences` (S2), readable on rooted devices and
  in backups. The OS keystore is the standard control.
- **Trade-offs.** + Encrypted at rest; small API. − New dependency; platform setup; requires a
  migration that reads any legacy value once and clears it. Non-secret settings stay in prefs.
- **Complexity.** M.
- **Expected benefit.** Key no longer extractable from the sandbox; aligns with store privacy review.
- **Success criteria.** Migration test (legacy plaintext → secure store → read-back, prefs cleared)
  passes; key file is not plaintext; `AIService` precedence unchanged.

### ST-6 · Fonts: bundle Noto Sans Ethiopic; disable runtime fetching (P1)
- **Rationale.** `google_fonts` fetches over the network at runtime, so first launch depends on
  connectivity and can render fallback glyphs offline (P1). Ethiopic correctness is core to a
  language app.
- **Trade-offs.** + Correct glyphs offline; faster cold start. − Larger binary (a few MB); must be
  declared and kept in sync with `pubspec.yaml` (the past build failure came from exactly this).
- **Complexity.** M (add `fonts:` section, set `GoogleFonts.config.allowRuntimeFetching = false`, verify).
- **Success criteria.** Cold start with networking disabled renders correct Ethiopic/Poppins; no
  network font requests in profile mode; `flutter analyze`/`test` green (asset declaration correct).

### ST-7 · Localisation: `flutter_localizations` + `intl` (ARB), `en/am/om` (P2)
- **Rationale.** The UI is English-only while the product teaches Amharic/Oromo (M5) — a mismatch for
  the target audience.
- **Trade-offs.** + Localised UI, RTL-safe, testable string extraction. − Meaningful refactor of
  inline strings; on-going translation maintenance.
- **Complexity.** L.
- **Success criteria.** UI strings come from ARB; switching locale changes UI language; no hardcoded
  user-facing literals in screens.

### ST-8 · Logging: tiny `AppLogger`, no-op in release (P2)
- **Rationale.** `print()` is used on error paths (S6/M8) and would log in production.
- **Trade-offs.** + Silent in release, structured in debug. − Trivial wrapper to maintain.
- **Complexity.** S.
- **Success criteria.** `print(` absent from `lib/` (lint `avoid_print` enforces); errors go through
  the logger.

---

## 4. Category B — Architecture patterns

### AR-1 · Repository interfaces between services and storage (P1)
- **Rationale.** Services call `SharedPreferences.getInstance()` statically, which is why
  `ApiKeyService.validateApiKey` and parts of the flow are hard to test hermetically (M6). A thin
  `KeyValueStore`/repository seam makes services unit-testable without the plugin.
- **Trade-offs.** + Real isolation, faster tests, swappable backend. − One more indirection layer;
  must resist building an ORM for a handful of keys.
- **Complexity.** M.
- **Success criteria.** Services depend on an injected store; a fake store drives service tests;
  coverage on `lib/services/` ≥ 85% (QA §3).

### AR-2 · Deepen offline-first: optimistic local writes, AI is an enhancement (P1)
- **Rationale.** Vocabulary/flashcards/progress are fully local, but the lesson flow hard-depends on
  AI and only shows a SnackBar offline (F6). Offline-first is already the stated architecture; the
  UX should reflect it (a clean offline banner, no dead ends).
- **Trade-offs.** + Reliability perception, keeps core study usable on poor networks. − Requires
  explicit offline states and possibly a small AI-retry/queue.
- **Complexity.** M.
- **Success criteria.** Airplane mode: flashcards/vocabulary/progress fully work; AI actions show a
  friendly offline message and never hang (timeouts already bound calls).

### AR-3 · One corrected SRS engine (SM-2 family) (P1)
- **Rationale.** `VocabularyWord.updateReview` interleaves ease, mastery, and interval logic with
  hardcoded day steps; the ease ceiling was already a bug once. Extracting a pure **SM-2-style**
  scheduler (ease, interval, due date as functions of `(quality, state)`) makes the learning algorithm
  correct, testable, and tunable in one place.
- **Trade-offs.** + Correct/consistent spacing, one test surface, easier future tuning. − Refactor of
  a core model; must preserve the persistence format (`.name` enum serialization is already safe).
- **Complexity.** M.
- **Success criteria.** Scheduler is a pure function with table-driven tests across all
  `ReviewQuality` values; intervals/ease monotonicity asserted; existing persistence round-trips
  unchanged.

### AR-4 · Achievements as a pure rules function (P1)
- **Rationale.** `ProgressService._checkAndUnlockAchievements` re-scans `Achievements.all` and queries
  vocabulary on every action (P3). Modelling it as `evaluate(aggregate) -> newlyUnlocked` is pure,
  cheap, and testable — and enables the F1 reachability test directly.
- **Trade-offs.** + Deterministic, no I/O in the hot path; testable. − Needs a small aggregate DTO.
- **Complexity.** S.
- **Success criteria.** A pure function yields identical unlocks vs. current behaviour for the test
  corpus; no `VocabularyService` construction inside the loop.

---

## 5. Category C — Implementation approaches (targeted fixes)

### IM-1 · Composition root: an injected `AppServices` graph (P1)
- **Rationale.** Services are created ad hoc per screen, and `ProgressService` internally
  `new`s a `VocabularyService()` (P3). A single constructed-at-startup graph (created in `main.dart`,
  exposed via Riverpod) fixes lifetimes and makes tests trivial.
- **Trade-offs.** + One place to construct; reusable instances; mockable. − Small upfront wiring.
- **Complexity.** M.
- **Success criteria.** One `VocabularyService` per session (instrumented counter); no service
  instantiated in a screen `initState`; tests inject fakes.

### IM-2 · Guard flashcard double-submit (P1, F4)
- **Rationale.** `_nextCard` is async and buttons aren't disabled, so a fast double-tap submits the
  same word twice and double-counts the challenge.
- **Trade-offs.** + Correct SRS and challenge state. − None meaningful.
- **Complexity.** S (`_isSubmitting` flag disabling answer buttons until the await completes).
- **Success criteria.** Widget test: rapid double-tap → exactly one `submitReview`.

### IM-3 · Make `hundredWords` reachable + content-invariant test (P1, F1)
- **Rationale.** The 100-mastered-words achievement is unattainable with ~5 words/language — a dead
  goal shown to users.
- **Options.** (a) lower the threshold now, (b) expand vocabulary to support it. Recommend **both**:
  set a reachable threshold immediately and grow content toward 100 later.
- **Trade-offs.** + No dead goals; content test prevents recurrence. − Threshold change affects any
  player mid-progress (acceptable; no points system exists yet).
- **Complexity.** S.
- **Success criteria.** A test asserts every achievement's `requiredValue` ≤ achievable maximum from
  bundled `*.json` assets.

### IM-4 · Points ledger or drop the XP promise (P1, F2)
- **Rationale.** Daily challenges advertise "+50 XP" but nothing persists or consumes points.
- **Options.** (a) add a minimal `totalPoints` in `UserProgress` (award on completion, surface on
  Progress), (b) remove the reward text. Recommend **(a)** if challenges are meant to motivate, else (b).
- **Trade-offs.** + Closes an honesty gap, adds a motivation loop. − A little model/persistence work.
- **Complexity.** M (a) / S (b).
- **Success criteria.** Completing a challenge raises a persisted `totalPoints` (test-covered) and the
  Progress screen shows it — or the reward text is gone.

---

## 6. Category D — Performance optimization

### PE-1 · Debounce search + local filtering (P1, U3/P2)
- **Rationale.** Vocab search re-runs the async query and flashes a spinner on **every keystroke**.
- **Complexity.** S. **Trade-offs.** + Snappy typing, fewer rebuilds. − ~250 ms debounce window.
- **Success criteria.** Typing shows no spinner flicker; filtering runs against the in-memory list;
  stable frame budget under `--profile`.

### PE-2 · One `VocabularyService` per session (P2, P3)
- **Rationale.** `_countMasteredWords` re-parses asset JSON on every achievement check.
- **Complexity.** S. **Success criteria.** Instrumented test proves one parse per session (pairs with IM-1).

### PE-3 · List/const discipline (P2)
- **Rationale.** Long vocabulary lists and hot widgets should stay cheap.
- **Complexity.** S. **Success criteria.** `ListView.builder` for rows; `const` where possible; lint enforces.

### PE-4 · Defer startup work (P3, P5)
- **Rationale.** Temp cleanup + dotenv run before the first frame.
- **Complexity.** S. **Success criteria.** Time-to-first-frame improves; non-blocking work runs post-`runApp`.

---

## 7. Category E — Security best practices

| ID | Recommendation | Trade-off | Cx | Success criteria |
|----|----------------|-----------|----|------------------|
| **SE-1** | Wire `key.properties` into a real `release` signingConfig; **fail the build** if absent (S3) | Needs a keystore + CI secrets | M | `flutter build appbundle --release` signed by the release key; debug keystore not referenced in `buildTypes.release` |
| **SE-2** | Delete unused `BLUETOOTH`/`BLUETOOTH_ADMIN`; set `android:allowBackup="false"` (S4/S9) | Loses cloud backup of prefs | S | Manifest lists only `RECORD_AUDIO`+`INTERNET`; STT/TTS still work; `allowBackup=false` |
| **SE-3** | Reject non-`https` base URL outside `kDebugMode` (S7) | Dev override limited to debug | S | Non-https rejected in release; allowed only in `kDebugMode` |
| **SE-4** | Delete the recording immediately after a successful `speechToText`; map raw errors/body to friendly UI text (S5/S8) | Slightly more error-mapping code | S | Voice file removed post-STT; no `response.body`/`Error: $e` rendered in UI |

**Cross-cutting note.** ST-4/ST-5 and SE-1/SE-2 are the **release-blocking** set and should land before
any feature work (matches the roadmap's Milestone 1 rule). SE-3/SE-4 are P2/P3.

---

## 8. Category F — User experience & accessibility

| ID | Recommendation | Trade-off | Cx | Success criteria |
|----|----------------|-----------|----|------------------|
| **UX-1** | Add text labels + a "Skip" action and `Semantics`/tooltips to every icon-only control (U1/A1/A3) | Slightly busier UI | S | Buttons self-describe; TalkBack/VoiceOver announces all controls; semantics tests where practical |
| **UX-2** | Live-refresh the daily-challenge bar via the shared state from ST-1 (U2) | Depends on ST-1 | S | Progress made in Practice reflects without restart |
| **UX-3** | Actionable empty states + chat-bubble practice log (U5/U6) | Some layout work | M | No stranded empty screens; conversation reads as bubbles |
| **UX-4** | Fix WCAG AA contrast (dark text on light chips; retune `AppColors.warning`) and honour `MediaQuery.disableAnimations` + system text scale (A2/A4/A5) | Colour tuning | M | Flagged combinations ≥ 4.5:1 (body) / 3:1 (large); no clipping at 200% scale; confetti/mic/shimmer degrade safely |
| **UX-5** | Relabel "Check My Pronunciation" → "Check My Phrase" unless real scoring is built (F3) | None | S | Label matches behaviour |

---

## 9. Category G — Testing & CI (enabling the above)

### TS-1 · Widget + golden tests, enforced coverage (P1, M7)
- **Rationale.** The suite is unit-only; interactive regressions (double-submit, stale challenge bar,
  search flicker) can't be caught today.
- **Complexity.** M. **Trade-offs.** + Regression safety for exactly the fixes above. − Golden tests
  need stable environments.
- **Success criteria.** Meet QA §3 thresholds (Models ≥90%, Services ≥85%, Widgets ≥60%, aggregate ≥70%);
  widget tests for F4/U2/U3/U4; coverage published and non-regressing. Adopt the **optional** Riverpod
  `ProviderContainer` test pattern once ST-1 lands.

### TS-2 · Collapse 9 workflows → 2 (P1, M2)
- **Rationale.** Nine overlapping workflows are expensive, slow, and unpredictable.
- **Complexity.** M. **Trade-offs.** + Predictable, fast, cheap CI; single gate. − One-time cleanup.
- **Success criteria.** Only `ci.yml` (analyze + test + build) and `release.yml` remain; warnings fail
  the build; both green on a clean checkout.

> **Doc-vs-repo note:** `analysis_options.yaml` **already includes** `flutter_lints` in the current
> tree, so the M1 premise ("no `analysis_options.yaml`") is superseded. Remaining M1 work is only to
> **fail CI on warnings** and clear the ~40 deprecation infos (routing `withOpacity`) as a follow-up.

---

## 10. Prioritisation matrix

| Band | Items | Gate to exit |
|------|-------|--------------|
| **M1 — Release-blockers & CI** | ST-4, ST-5, SE-1, SE-2, TS-2 | APK carries no secret; store-signable; warnings fail CI; one pipeline |
| **M2 — Correctness & polish** | ST-1, ST-2, ST-6, AR-1→AR-4, IM-1→IM-4, PE-1, UX-1, UX-2, UX-4, UX-5, TS-1 | All P1 closed; reachable goals; live challenge bar; AA contrast on flagged chips |
| **M3 — Hardening** | ST-3, ST-7, ST-8, PE-2→PE-4, SE-3, SE-4, UX-3 | Deprecations cleared; offline/empty states; coverage threshold enforced |
| **M4 — Polish** | Store identity (M9), `allowBackup` follow-ups, remaining a11y/WCAG items | Low-severity items closed; store identity final |

Sequencing rule (unchanged): **M1 gate exists before M2–M4**, because the lint/CI gates are what keep
later work honest. Within a milestone, items are independent and parallelisable except where noted
(ST-1 → UX-2; IM-3/IM-4 → content tests; ST-2 → SE-3).

---

## 11. Risks & decision log

| Risk | Mitigation |
|---|---|
| Riverpod migration sprawls (ST-1) | Migrate only **shared/derived** state; local UI keeps `setState`; land in reviewable slices |
| Bundled fonts re-break the build (ST-6) | Declare the exact files in `pubspec.yaml` and verify with a clean `flutter build` (the past failure was a declared-but-missing asset) |
| `--dart-define` friction for contributors (ST-4) | Keep the runtime Settings override as the local fallback; document both paths in `SETUP_GUIDE.md` |
| Secure-storage migration loses a key (ST-5) | One-time read of legacy prefs → write to secure store → clear; covered by a migration test |
| Points ledger changes achievement semantics (IM-4) | Treat points as additive and non-breaking; no retroactive awards |

**Decision log (open).** IM-4 wants a product choice: implement a points ledger **or** remove the XP
text. Everything else above is an engineering recommendation and does not require a product decision.

---

## 12. Summary of implications

1. **Ship-safety first.** ST-4/ST-5/SE-1/SE-2 close the only release-blocking gaps; they are
   independent and can proceed in parallel.
2. **Make shared state a first-class concern.** ST-1 + AR-1/IM-1 collapse the "stale data" and
   "untestable service" themes into one architectural move.
3. **Keep the dependency surface small.** The app is well-served by `http` + `setState` today; the
   only new runtime dependencies worth adding are `flutter_secure_storage`, bundled fonts, and
   `flutter_localizations`/`intl` — each justified by a concrete gate or user need (ST-2/ST-3 reject
   Dio and go_router as premature).
4. **Correctness of the learning core is testable.** AR-3/AR-4 + TS-1 turn the SRS and achievement
   logic into pure, covered functions, which is what lets F1/F4 be locked permanently.
5. **Accessibility and localisation are the largest quality deltas** versus a professional bar
   (UX-4, ST-7) — and are the items most aligned with the app's actual audience.
