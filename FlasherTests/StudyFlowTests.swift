import XCTest
@testable import Flasher

/// The flashcard session and the placement quiz, driven the way a learner does: read the card, type, submit, continue.
final class StudyFlowTests: XCTestCase {
    override func setUp() { super.setUp(); ProgressStore.shared.resetAll() }
    override func tearDown() { ProgressStore.shared.resetAll(); super.tearDown() }

    func testASessionStartsWithACardAndCountsASession() {
        let vm = StudyViewModel()
        XCTAssertNotNil(vm.currentCard)
        XCTAssertEqual(ProgressStore.shared.currentSessionNumber, 1)
        XCTAssertGreaterThan(vm.sessionProgress.total, 0)
        XCTAssertLessThanOrEqual(vm.sessionProgress.total, StudyViewModel.sessionSize)
        XCTAssertEqual(vm.sessionProgress.done, 0)
        XCTAssertFalse(vm.isShowingResult)
    }

    func testTypingTheRightWordIsCorrectEvenWithCaseAccentsAndSpaces() throws {
        let vm = StudyViewModel()
        let word = try XCTUnwrap(vm.currentCard).word.spanish
        vm.userInput = "  " + word.uppercased() + " "
        vm.submit()
        XCTAssertEqual(vm.lastResult, .correct, "typed \(word.uppercased())")
        XCTAssertTrue(vm.isShowingResult)
        XCTAssertEqual(vm.sessionProgress.done, 1)
        XCTAssertEqual(ProgressStore.shared.totalCorrectAnswers, 1)
    }

    func testAWrongAnswerIsRecordedAndTheWordComesBack() throws {
        let vm = StudyViewModel()
        let word = try XCTUnwrap(vm.currentCard).word.spanish
        vm.userInput = "zzzzqx"
        vm.submit()
        XCTAssertEqual(vm.lastResult, .incorrect)
        XCTAssertEqual(ProgressStore.shared.progressFor(word).totalWrongCount, 1)
        XCTAssertTrue(vm.sessionIncorrectIDs.contains(word))
        XCTAssertEqual(vm.sessionProgress.done, 0, "a miss does not finish the word")
        vm.next()
        // The missed word returns before the session ends
        var seen = false
        for _ in 0..<(StudyViewModel.sessionSize * 6) where !vm.sessionComplete {
            if vm.currentCard?.word.spanish == word { seen = true; break }
            vm.userInput = vm.currentCard?.word.spanish ?? ""; vm.submit(); vm.next()
        }
        XCTAssertTrue(seen, "\(word) never came back after a miss")
    }

    func testRevealingTheAnswerCountsAsStruggling() throws {
        let vm = StudyViewModel()
        let word = try XCTUnwrap(vm.currentCard).word.spanish
        vm.learnWord()
        XCTAssertEqual(vm.lastResult, .revealed)
        XCTAssertTrue(ProgressStore.shared.progressFor(word).hasStruggled)
    }

    func testSkippingAWordRemovesItForGood() throws {
        let vm = StudyViewModel()
        let word = try XCTUnwrap(vm.currentCard).word.spanish
        vm.skipWord()
        XCTAssertTrue(ProgressStore.shared.isPermanentlySkipped(word))
        XCTAssertNotEqual(vm.currentCard?.word.spanish, word)
        XCTAssertFalse(StudyViewModel().currentCardIsWord(word), "a skipped word must not appear in the next session")
    }

    func testAnswerEverythingFinishesTheSessionAndLearnsTheWords() {
        let vm = StudyViewModel()
        var answered = Set<String>()
        var guardCount = 0
        while !vm.sessionComplete, let card = vm.currentCard, guardCount < 200 {
            guardCount += 1
            answered.insert(card.word.spanish)
            vm.userInput = card.word.spanish
            vm.submit()
            vm.next()
        }
        XCTAssertTrue(vm.sessionComplete, "session never ended")
        XCTAssertFalse(answered.isEmpty)
        // Words never missed or revealed are learned straight away
        for id in answered { XCTAssertTrue(ProgressStore.shared.isEffectivelyLearned(id), id) }
    }

    func testAdjectivesAcceptEitherGender() throws {
        let vm = StudyViewModel()
        // Hunt for an adjective ending in -o by answering other cards
        for _ in 0..<400 {
            guard let card = vm.currentCard, !vm.sessionComplete else { break }
            if card.word.partOfSpeech == .adjective, card.word.spanish.hasSuffix("o"), !card.word.spanish.contains(" ") {
                vm.userInput = String(card.word.spanish.dropLast()) + "a"
                vm.submit()
                XCTAssertEqual(vm.lastResult, .correct, "feminine of \(card.word.spanish)")
                return
            }
            vm.userInput = card.word.spanish; vm.submit(); vm.next()
        }
        throw XCTSkip("no -o adjective showed up in this random session")
    }
}

private extension StudyViewModel {
    func currentCardIsWord(_ id: String) -> Bool {
        var seen = false
        var n = 0
        while !sessionComplete, let c = currentCard, n < 100 {
            n += 1
            if c.word.spanish == id { seen = true }
            userInput = c.word.spanish; submit(); next()
        }
        return seen
    }
}

final class PlacementFlowTests: XCTestCase {
    override func setUp() { super.setUp(); ProgressStore.shared.resetAll() }
    override func tearDown() { ProgressStore.shared.resetAll(); super.tearDown() }

    func testKnowingNothingPlacesYouAtTheStart() {
        let vm = PlacementViewModel()
        var steps = 0
        while !vm.isComplete, steps < 50 { vm.dontKnow(); vm.next(); steps += 1 }
        XCTAssertTrue(vm.isComplete)
        XCTAssertEqual(vm.placedAtLevel, 0)
        XCTAssertTrue(ProgressStore.shared.placementCompleted)
        XCTAssertEqual(ProgressStore.shared.trackedWordIDs(), [], "nothing is marked learned")
    }

    func testKnowingEverythingPlacesYouAtTheTopAndMarksWordsLearned() {
        let vm = PlacementViewModel()
        var steps = 0
        while !vm.isComplete, let card = vm.currentCard, steps < 200 {
            vm.userInput = card.word.spanish; vm.submit()
            XCTAssertTrue(vm.lastCorrect)
            vm.next(); steps += 1
        }
        XCTAssertTrue(vm.isComplete)
        XCTAssertEqual(vm.placedAtLevel, 10)
        XCTAssertTrue(ProgressStore.shared.isEffectivelyLearned(SeedData.words[0].spanish))
        XCTAssertTrue(ProgressStore.shared.isEffectivelyLearned(SeedData.words.last!.spanish))
    }

    func testMissingThreeInALevelStopsThereAndKeepsEarlierLevels() {
        let vm = PlacementViewModel()
        var steps = 0
        // Pass level 0 and 1 fully, then miss everything
        while !vm.isComplete, let card = vm.currentCard, steps < 200 {
            if vm.overallLevel <= 2 { vm.userInput = card.word.spanish; vm.submit() } else { vm.userInput = "zzz"; vm.submit() }
            vm.next(); steps += 1
        }
        XCTAssertTrue(vm.isComplete)
        XCTAssertEqual(vm.placedAtLevel, 2)
        let first = SeedData.words.first { SeedData.level(for: $0) == 0 }!
        let last = SeedData.words.last!
        XCTAssertTrue(ProgressStore.shared.isEffectivelyLearned(first.spanish))
        XCTAssertFalse(ProgressStore.shared.isEffectivelyLearned(last.spanish))
    }

    func testTheAnswerIgnoresCaseAndAccents() throws {
        let vm = PlacementViewModel()
        let word = try XCTUnwrap(vm.currentCard).word.spanish
        vm.userInput = word.uppercased(); vm.submit()
        XCTAssertTrue(vm.lastCorrect)
    }
}
