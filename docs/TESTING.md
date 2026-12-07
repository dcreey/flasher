# Testing

Two suites. No GitHub workflows: this repo is private, so you run them yourself with one command each.

| Suite | Command | When | Budget |
|---|---|---|---|
| **CI** (unit tests, `FlasherTests`) | `scripts/test-ci.sh` | Before every push to GitHub and every TestFlight upload | under 5 minutes |
| **Integration** (`FlasherTests` slow audits + `FlasherUITests` in the simulator) | `scripts/test-integration.sh` | Before releasing to Apple (App Store submission) | about 20 minutes |

Both scripts exit non-zero on any failure, print the failing test names and the elapsed time, and keep the full log in
`/tmp/flasher-ci.log`, `/tmp/flasher-audits.log` and `/tmp/flasher-integration.log`. Both run on the simulator
`iPhone 17 Pro` (OS 26.5); set `TEST_DESTINATION` to use another, e.g.
`TEST_DESTINATION='platform=iOS Simulator,name=iPhone 16,OS=18.0' scripts/test-ci.sh`.
Extra arguments go to `xcodebuild`, so one class or test can be run alone:

```bash
scripts/test-ci.sh -only-testing:FlasherTests/ProgressStoreTests
scripts/test-integration.sh -only-testing:FlasherUITests/AppFlowUITests/testAllFiveTabsOpen
```

(With extra arguments the integration script skips the slow audits and runs only what you named.)

## Release routine

1. `scripts/test-ci.sh` must pass, before pushing or uploading a TestFlight build.
2. `scripts/test-integration.sh` must pass before a build goes to Apple review.
3. Bump the build number, archive, upload.

## Suite 1: CI (unit tests)

Pure logic, no screens, no waiting. About 300 tests, roughly two minutes once built.

| Area | Where | What it protects |
|---|---|---|
| Spanish checker | `SpanishCheckerTests`, `MoodCheckerCoverageTests`, `MoodRulesAuditTests` | Every documented rule fires, correct Spanish is never flagged (see `docs/spanish-checker/README.md`) |
| Mood / subjunctive map | `MoodMapTests` | Lessons, briefings and reasons are sound sentences with the right answer |
| Por vs para | `PorParaCourseTests`, `PorParaEngineTests` | The rule engine picks por/para correctly; course steps are well formed |
| Drill | `DrillSubjectsTests` (many classes) | Cards exist for every tense, rounds are full size, hints, alternates, sentence variety |
| Dictionary search | `SearchRankingTests` | Ranking, typo tolerance, English-to-Spanish and Spanish-to-English |
| Data files | `VerbFormDataTests`, `SentenceDataTests`, `LexiconIntegrityTests` | Generated `verbforms.bin` and `sentences.tsv` match their sources; flashcard words are unique, ordered, clean |
| Conjugation | `ConjugatorTests` | Regular, irregular, stem-changing, spelling-change, reflexive verbs; every dictionary verb conjugates |
| Diminutives | `DiminutiveTests` | casita to casa; ordinary words are not diminutives |
| Progress | `ProgressStoreTests`, `WordProgressTests`, `RecentAndSavedWordsTests` | Learning thresholds, queue, skips, tokens, reset, saves from old versions still load |
| Study + placement | `StudyFlowTests`, `PlacementFlowTests` | A whole flashcard session and the placement quiz, driven through the view models |
| Copy | `CopyFeedbackTests` | The pasteboard receives exactly the text; the "Copied" pill timing |

The slow exhaustive audits (`DrillSentencesTests`, about 8 minutes, and `MoodCheckerCoverageTests.testReport`) are skipped
by the CI script and run in the Integration suite instead.

### Writing a unit test

- Add the file under `FlasherTests/` and, because the project is not folder-synced, add it to the `FlasherTests` target
  (in Xcode, or `ruby -e 'require "xcodeproj"; ...'` as in the git history).
- `ProgressStore.shared` and `RecentWords.shared` are the app's real singletons: call `ProgressStore.shared.resetAll()` in
  `setUp` and `tearDown`.
- A test that takes over a few seconds belongs in the Integration suite: add it to the `-skip-testing` list in
  `scripts/test-ci.sh` and to the audits list in `scripts/test-integration.sh`.

## Suite 2: Integration (end to end, in the simulator)

The real app is launched and driven like a person: tapping, typing, scrolling, reading the screen.

**Launch arguments** (Debug builds only) make runs repeatable:

| Argument | Effect |
|---|---|
| `-UITestFreshInstall` | Wipes saved progress, settings and recent words before launch |
| `-welcome_seen YES`, `-target_country mexico`, `-show_spanish_checks YES` | Set the app's own settings |
| `-UITestTranslator` | Replaces Apple's Translation framework (absent from the simulator) with a fixed phrase table (`TranslatorStub` in `TranslateView.swift`); everything else is the real app |

| Flow | Test class |
|---|---|
| Welcome walkthrough, all five tabs, backgrounding, tab switching | `AppFlowUITests` |
| Dictionary: Spanish and English search, typos, nonsense, word page, back, a verb's conjugations | `AppFlowUITests` |
| Flashcards: start a session, miss a word and type it to continue, reveal with Learn Word | `AppFlowUITests` |
| Drill: start practice | `AppFlowUITests` |
| Learn: Por vs para lesson, sentence checker | `AppFlowUITests` |
| Settings: change the target country | `AppFlowUITests` |
| Translate: every copy button, long text (about 2,500 characters), 25 successive edits, tapping during translation, tapping every part of each button, the real pasteboard | `TranslateCopyUITests` |

### Known gaps

- **Placement quiz is unreachable.** `HomeView.showPlacement` is never set to `true`, so no screen opens the quiz. Its logic is
  covered by `PlacementFlowTests`; there is no UI test until it is wired up again.
- **Apple's translator is not exercised.** The simulator lacks the Translation framework, so translation quality and timing
  are only checked on a real phone. Everything around it is tested with the stub.
- **Real-device behaviour** (finger size, keyboard, haptics, memory) is not covered by either suite. Before a release, tap
  through Translate, a study session and the dictionary on a phone.
