# Ethio Tutor — Quality Assurance Guidelines

Date: 2026-12-31 · Companion to [`IMPROVEMENT_ANALYSIS.md`](IMPROVEMENT_ANALYSIS.md) and
[`IMPROVEMENT_ROADMAP.md`](IMPROVEMENT_ROADMAP.md).

These guidelines define the professional standards every change must meet. The analysis doc states
that each improvement item is *"validated per the standards in `docs/QUALITY_ASSURANCE_GUIDELINES.md`"* —
this file is that standard. Roadmap milestone exit criteria reference the sections below by number.

Toolchain: **Flutter 3.50.4 / Dart 3.14.4 (stable)**.

---

## 1. Quality gates (non-negotiable)

Every change must pass all four gates before review. These are the same gates CI enforces.

| # | Gate | Command | Pass condition |
|---|------|---------|----------------|
| G1 | Dependencies resolve | `flutter pub get` | Exit 0 |
| G2 | Static analysis | `flutter analyze` | **0 errors, 0 warnings** (0 infos after M1 lands) |
| G3 | Tests | `flutter test` | All pass, including new tests |
| G4 | Coverage | `flutter test --coverage` | Line coverage ≥ threshold (§3) |

The current baseline is `flutter analyze` → 0 errors / 0 warnings / 40 deprecation infos and
`flutter test` → 75 passing. A change must never regress G2 or G3.

> Environment note: on the Windows sandbox, run Flutter with the redirected cache, e.g.
> `$env:LOCALAPPDATA='C:\src\appdata\local'; $env:PUB_CACHE='C:\src\pubcache';
> $env:Path='C:\src\flutter\bin;' + $env:Path; flutter <command>`.

---

## 2. Definition of Done

A task is **Done** only when:

1. G1–G4 pass locally and in CI.
2. The change meets the **success criteria** recorded for its item ID in `IMPROVEMENT_ANALYSIS.md`.
3. The change is **tested per §4–§6** and the tests are committed with it (no separate "tests later"
   follow-up for logic that can be unit-tested).
4. User-visible behaviour changes are noted in the relevant doc (`USER_GUIDE.md` / `TROUBLESHOOTING.md`).
5. No new `print(` in `lib/`, no new deprecation infos, no new hardcoded colours that bypass the theme.

---

## 3. Coverage standard

| Scope | Requirement |
|-------|-------------|
| **Models** (`lib/models/`) | ≥ 90 % line coverage — pure logic, cheap to test |
| **Services** (`lib/services/`) | ≥ 85 % line coverage |
| **Widgets / screens** | ≥ 60 % line coverage, plus behaviour tests for every interactive control |
| **Project aggregate** | **≥ 70 %** line coverage (initial threshold; raise as widget tests land — M7) |

- Coverage is measured with `flutter test --coverage` (writes `coverage/lcov.info`).
- Exclude generated files and `*.g.dart` from the denominator.
- A pull request must not **lower** aggregate coverage.
- Threshold enforcement is added in Milestone 3 (M7); until then it is a review requirement.

---

## 4. Test taxonomy & policy

Use the narrowest test that can prove the behaviour.

| Layer | Tool | Use when | Mandatory for |
|-------|------|----------|---------------|
| Unit | `package:flutter_test` | Pure logic (models, services, helpers) | Every public model/service/helper function |
| Widget | `WidgetTester` + `pumpWidget` | Interactive UI, state transitions | Any screen change that alters what the user sees or taps |
| HTTP mocked | `MockClient` (`package:http/testing.dart`) | `AIService` request/response handling | Every new network branch (success, 4xx/5xx, timeout, malformed body) |
| Storage mocked | `SharedPreferences.setMockInitialValues({})` | Persistence behaviour | Every read/write/migration path |
| Golden / semantics | `matchesGoldenFile` / `SemanticsTester` | Visual & a11y regression | Contrast-sensitive and icon-only widgets (§7) |

**Rules**

- New functionality ships with tests in the same PR.
- Bug fixes ship with a test that **fails before** the fix and passes after (regression lock).
- A fix that changes documented behaviour must flip the corresponding test to assert the corrected
  behaviour (as done for D1–D3 in `FUNCTIONAL_VERIFICATION.md`).
- Tests must be deterministic: no wall-clock timing, no real network, no reliance on test order.
- Name tests by behaviour, e.g. `'submitReview throws for a word not in the list'`.

**Existing suites to extend (not duplicate):** `test/models_test.dart`, `test/services_test.dart`,
`test/ai_service_test.dart`, `test/utils_test.dart`.

---

## 5. Per-dimension verification matrix

Every analysis item is verified by the dimension-specific check below, in addition to §4.

| Dimension | Item IDs | Verification method |
|-----------|----------|---------------------|
| **Security** | S1–S9 | §6 release & secret checks |
| **Functionality** | F1–F8 | Unit + widget tests per §4; F1 also needs a content-invariant test over bundled assets |
| **User Experience** | U1–U7 | Widget tests for stateful items (U2, U3, U4); screenshot review for the rest |
| **Accessibility** | A1–A7 | §7 |
| **Performance** | P1–P5 | §8 |
| **Maintainability** | M1–M9 | G2 (lint), structural grep checks, coverage report |

---

## 6. Security verification

Run these on every release candidate.

1. **Secret scan (S1)** — the built artifact must not contain the API key:
   ```powershell
   unzip -p build/app/outputs/flutter-apk/app-release.apk | Select-String -Pattern 'ADDIS_AI_API_KEY'
   ```
   Empty output is the pass condition. This is a **failing CI gate**.
2. **Secure storage (S2)** — assert the key is not stored plaintext: the sandbox value is written to
   `flutter_secure_storage`, and the legacy `SharedPreferences` entry is cleared after migration.
3. **Signing (S3)** — `flutter build appbundle --release` must be signed by the release key, and
   `buildTypes.release` must not reference the debug keystore.
4. **Permissions (S4, S9)** — the merged `AndroidManifest.xml` lists only `RECORD_AUDIO` + `INTERNET`,
   and sets `allowBackup="false"`.
5. **Error hygiene (S5, S6)** — no raw `Error: $e` / response bodies in the UI; no `print(` in `lib/`.
6. **Transport (S7)** — non-`https` base URLs are rejected in release builds.

---

## 7. Accessibility verification

Target: **WCAG 2.1 AA**.

1. **Contrast** — body text ≥ **4.5:1**, large text (≥ 18 pt / 14 pt bold) ≥ **3:1**. Specifically
   re-check white-on-`AppColors.warning` (#FCDC04) and the mastery `success` chip (A2). Verify with a
   contrast checker and record the ratio.
2. **Screen reader** — every icon-only control has a `Semantics` label or tooltip (A1). Manual pass on
   **TalkBack (Android)** and **VoiceOver (iOS)**.
3. **Text scaling** — no clipping/overflow at **200 %** system text scale (A4).
4. **Motion** — honour `MediaQuery.disableAnimations`; confetti/mic-pulse/shimmer must degrade safely (A5).
5. **Semantics tests** — use `SemanticsTester` for icon-only widgets where practical (A1, U1, A3).

---

## 8. Performance verification

1. Use **profile mode** (`flutter run --profile`) for all measurements — never judge performance in debug.
2. **Frame budget** — no sustained jank while typing in search (U3/P2); target smooth 60 fps (jank < 1 %).
3. **Cold start (P1, P5)** — with networking **disabled**, the app must launch and render correct
   Ethiopic/Poppins fonts; record time-to-first-frame before/after.
4. **Asset parsing (P3)** — instrument `VocabularyService` to prove **one** asset parse per session.
5. **Long AI calls (P4)** — a 30 s request must show progress and be cancellable within one frame.
6. Record before/after figures in the roadmap's milestone notes.

---

## 9. Release readiness checklist

Complete before any store submission or tagged release.

- [ ] G1–G4 pass on the release commit.
- [ ] Secret scan (§6.1) clean.
- [ ] Release build signed with the release key (S3); debug keystore not referenced.
- [ ] `applicationId` and app label are production values (M9), not `com.example.*` / `ethio_tutor`.
- [ ] Manifest permissions minimal; `allowBackup="false"` (S4, S9).
- [ ] Accessibility pass completed (§7); contrast ratios recorded.
- [ ] Profile-mode performance checks recorded (§8).
- [ ] `USER_GUIDE.md`, `TROUBLESHOOTING.md`, and (`if the API changed`) `API_INTEGRATION.md` updated.
- [ ] Version code / name bumped.

---

## 10. Pull-request review checklist

- [ ] Linked item ID(s) from `IMPROVEMENT_ANALYSIS.md` and milestone from `IMPROVEMENT_ROADMAP.md`.
- [ ] G1–G4 green in CI.
- [ ] New/changed logic has tests (§4); coverage not lowered (§3).
- [ ] No new `print(`, no new deprecation infos, no hardcoded colours bypassing the theme.
- [ ] Success criteria for the item are demonstrably satisfied.
- [ ] Docs updated for any user-visible change.

---

## 11. Documentation deliverables standard

Each milestone produces or updates:

| Artifact | Path | Owner |
|----------|------|-------|
| Findings & recommendations | `docs/IMPROVEMENT_ANALYSIS.md` | Analysis |
| Sequenced plan | `docs/IMPROVEMENT_ROADMAP.md` | Delivery |
| Quality standards | `docs/QUALITY_ASSURANCE_GUIDELINES.md` (this file) | QA |
| Verification record | `docs/FUNCTIONAL_VERIFICATION.md` | QA |

Findings are recorded in the analysis doc **first** (ID + priority + success criteria), then scheduled
in the roadmap. Success criteria are never silently dropped — a re-scope is recorded in the roadmap
(§9 there) before merge.
