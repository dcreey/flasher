import XCTest
@testable import Flasher

/// Learning progress, queue, skips, placement, accessory tokens and reset. The store is the app's shared one, so every
/// test starts and ends from a clean slate.
final class ProgressStoreTests: XCTestCase {
    private var store: ProgressStore { .shared }

    override func setUp() {
        super.setUp()
        store.resetAll()
        SavedWords.shared.remove("casa")
    }

    override func tearDown() {
        store.resetAll()
        SavedWords.shared.remove("casa")
        super.tearDown()
    }

    func testAnUnseenWordHasBlankProgress() {
        let p = store.progressFor("casa")
        XCTAssertEqual(p.sessionCorrectCount, 0)
        XCTAssertFalse(p.effectivelyLearned)
        XCTAssertFalse(p.hasStruggled)
        XCTAssertEqual(p.lastCorrectSession, -99)
    }

    func testAWordIsLearnedAfterTheNeededNumberOfCorrectSessions() {
        store.beginSession()
        for n in 1..<SeedData.neededSessions {
            store.incrementSessionCorrect(wordID: "casa", sentenceIdx: n)
            XCTAssertFalse(store.isEffectivelyLearned("casa"), "learned too early after \(n)")
        }
        store.incrementSessionCorrect(wordID: "casa", sentenceIdx: 9)
        XCTAssertTrue(store.isEffectivelyLearned("casa"))
        XCTAssertEqual(store.progressFor("casa").lastSentenceIdx, 9)
    }

    func testCorrectCountNeverPassesTheLimit() {
        for _ in 0..<(SeedData.neededSessions + 4) { store.incrementSessionCorrect(wordID: "casa", sentenceIdx: 0) }
        XCTAssertEqual(store.progressFor("casa").sessionCorrectCount, SeedData.neededSessions)
    }

    func testAnswersRecordTheSessionTheyHappenedIn() {
        store.beginSession(); store.beginSession()
        store.incrementSessionCorrect(wordID: "casa", sentenceIdx: 0)
        XCTAssertEqual(store.progressFor("casa").lastCorrectSession, 2)
        XCTAssertEqual(store.currentSessionNumber, 2)
    }

    func testWrongAnswersAndRevealsCountAsStruggling() {
        store.recordWrong(wordID: "casa")
        store.recordWrong(wordID: "casa")
        XCTAssertEqual(store.progressFor("casa").totalWrongCount, 2)
        XCTAssertTrue(store.progressFor("casa").hasStruggled)
        store.recordLearnWord(wordID: "perro")
        XCTAssertTrue(store.progressFor("perro").hasStruggled)
    }

    func testMarkLearnedLearnsImmediately() {
        store.markLearned(wordID: "casa", sentenceIdx: 2)
        XCTAssertTrue(store.isEffectivelyLearned("casa"))
    }

    func testCountsOverAWordList() {
        let words = ["casa", "perro", "gato"].compactMap { Lexicon.shared.wordsByID[$0] }
        XCTAssertEqual(words.count, 3)
        store.markLearned(wordID: "casa", sentenceIdx: 0)
        store.incrementSessionCorrect(wordID: "perro", sentenceIdx: 0)
        store.permanentlySkip(wordID: "gato")
        XCTAssertEqual(store.learnedCount(in: words), 1)
        XCTAssertEqual(store.inProgressCount(in: words), 1)
        XCTAssertEqual(store.inProgressBreakdown(in: words), [1: 1])
        XCTAssertEqual(store.skippedCount(in: words), 1)
        XCTAssertTrue(store.isPermanentlySkipped("gato"))
    }

    func testRelearningResetsAWordButKeepsItsHistory() {
        store.markLearned(wordID: "casa", sentenceIdx: 0)
        store.recordWrong(wordID: "casa")
        store.flagForRelearning(wordID: "casa")
        let p = store.progressFor("casa")
        XCTAssertEqual(p.sessionCorrectCount, 0)
        XCTAssertFalse(p.effectivelyLearned)
        XCTAssertTrue(p.flaggedForRelearn)
        XCTAssertEqual(p.totalWrongCount, 1)
    }

    func testTheQueueListsNewestFirstAndAnswersClearIt() {
        store.moveToTopOfQueue(wordID: "casa")
        Thread.sleep(forTimeInterval: 0.01)
        store.moveToTopOfQueue(wordID: "perro")
        XCTAssertEqual(store.queuedWordIDs, ["perro", "casa"])
        XCTAssertEqual(Set(store.prioritizedWordIDs()), ["casa", "perro"])
        XCTAssertTrue(SavedWords.shared.contains("casa"), "queued words are kept in the saved list")
        store.incrementSessionCorrect(wordID: "perro", sentenceIdx: 0)
        XCTAssertEqual(store.queuedWordIDs, ["casa"])
        store.removeFromQueue(wordID: "casa")
        XCTAssertEqual(store.queuedWordIDs, [])
        SavedWords.shared.remove("perro")
    }

    func testPlacementMarksWordsAsLearned() {
        store.markPlacementPassed(wordIDs: ["casa", "perro"])
        XCTAssertTrue(store.placementCompleted)
        XCTAssertTrue(store.isEffectivelyLearned("casa"))
        XCTAssertTrue(store.isEffectivelyLearned("perro"))
        XCTAssertFalse(store.isEffectivelyLearned("gato"))
    }

    func testSkippingPlacementMarksItDoneWithoutLearningAnything() {
        store.skipPlacement()
        XCTAssertTrue(store.placementCompleted)
        XCTAssertEqual(store.trackedWordIDs(), [])
    }

    func testAccessoryTokensArriveEvery25CorrectAnswers() {
        XCTAssertEqual(store.correctsToNextToken, 25)
        for _ in 0..<24 { store.recordCorrectAnswer() }
        XCTAssertEqual(store.accessoryTokens, 0)
        XCTAssertEqual(store.correctsToNextToken, 1)
        store.recordCorrectAnswer()
        XCTAssertEqual(store.accessoryTokens, 1)
        XCTAssertEqual(store.correctsToNextToken, 25)
    }

    func testAnAccessoryCostsATokenAndNeedsUnlockingBeforeItIsWorn() {
        XCTAssertFalse(store.unlockAccessory(id: "hat"), "no token, no accessory")
        store.equipAccessory(id: "hat")
        XCTAssertFalse(store.equippedAccessoryIDs.contains("hat"), "cannot wear what is not unlocked")
        for _ in 0..<50 { store.recordCorrectAnswer() }
        XCTAssertEqual(store.accessoryTokens, 2)
        XCTAssertTrue(store.unlockAccessory(id: "hat"))
        XCTAssertFalse(store.unlockAccessory(id: "hat"), "unlocking twice must not charge twice")
        XCTAssertEqual(store.accessoryTokens, 1)
        store.equipAccessory(id: "hat")
        XCTAssertTrue(store.equippedAccessoryIDs.contains("hat"))
        store.unequipAccessory(id: "hat")
        XCTAssertFalse(store.equippedAccessoryIDs.contains("hat"))
        XCTAssertTrue(store.isAccessoryUnlocked(id: "hat"))
    }

    func testAnAchievementUnlocksOnlyOnce() {
        XCTAssertTrue(store.unlock("First steps"))
        XCTAssertFalse(store.unlock("First steps"))
        XCTAssertTrue(store.unlockedAchievements.contains("First steps"))
    }

    func testAMilestoneFiresOncePerCycle() {
        let trigger = AchievementTrigger.allCases.first!
        XCTAssertTrue(store.canFireMilestone(trigger, cycle: 1))
        store.recordMilestoneFired(trigger, cycle: 1)
        XCTAssertFalse(store.canFireMilestone(trigger, cycle: 1))
        XCTAssertTrue(store.canFireMilestone(trigger, cycle: 2))
    }

    func testProgressSurvivesARestart() throws {
        store.beginSession()
        store.markLearned(wordID: "casa", sentenceIdx: 3)
        store.recordWrong(wordID: "perro")
        // What the next launch reads is exactly what was saved
        let data = try XCTUnwrap(UserDefaults.standard.data(forKey: "word_progress_v3"))
        let saved = try JSONDecoder().decode([String: WordProgress].self, from: data)
        XCTAssertEqual(saved["casa"]?.sessionCorrectCount, SeedData.neededSessions)
        XCTAssertEqual(saved["perro"]?.totalWrongCount, 1)
        XCTAssertEqual(UserDefaults.standard.integer(forKey: "session_number_v1"), 1)
    }

    func testResetEraseseverything() {
        store.beginSession()
        store.markLearned(wordID: "casa", sentenceIdx: 0)
        for _ in 0..<25 { store.recordCorrectAnswer() }
        _ = store.unlock("x")
        store.markPlacementPassed(wordIDs: ["perro"])
        RecentWords.shared.record(Lexicon.shared.wordsByID["casa"]!)
        store.resetAll()
        XCTAssertEqual(store.trackedWordIDs(), [])
        XCTAssertEqual(store.currentSessionNumber, 0)
        XCTAssertEqual(store.accessoryTokens, 0)
        XCTAssertEqual(store.totalCorrectAnswers, 0)
        XCTAssertTrue(store.unlockedAchievements.isEmpty)
        XCTAssertFalse(store.placementCompleted)
        XCTAssertTrue(RecentWords.shared.ids.isEmpty)
        XCTAssertNil(UserDefaults.standard.data(forKey: "word_progress_v3"))
    }
}

final class WordProgressTests: XCTestCase {
    func testNewProgressStartsBlank() {
        let p = WordProgress(wordID: "x")
        XCTAssertEqual(p.wordID, "x")
        XCTAssertNil(p.priorityDate)
        XCTAssertFalse(p.permanentlySkipped)
        XCTAssertFalse(p.learned)
    }

    func testPlacementCountsAsLearnedButNotAsMastered() {
        var p = WordProgress(wordID: "x")
        p.placementPassed = true
        XCTAssertTrue(p.effectivelyLearned)
        XCTAssertFalse(p.learned)
    }

    /// Saves from older app versions lack the newer fields; they must still load.
    func testOldSavesWithoutNewerFieldsStillLoad() throws {
        let json = #"{"wordID":"casa","sessionCorrectCount":3,"placementPassed":false,"lastSentenceIdx":2,"lastCorrectSession":4}"#
        let p = try JSONDecoder().decode(WordProgress.self, from: Data(json.utf8))
        XCTAssertEqual(p.sessionCorrectCount, 3)
        XCTAssertFalse(p.permanentlySkipped)
        XCTAssertFalse(p.flaggedForRelearn)
        XCTAssertEqual(p.totalWrongCount, 0)
        XCTAssertNil(p.priorityDate)
    }

    func testProgressRoundTripsThroughJSON() throws {
        var p = WordProgress(wordID: "casa")
        p.sessionCorrectCount = 4; p.totalWrongCount = 2; p.priorityDate = Date(timeIntervalSince1970: 1000); p.flaggedForRelearn = true
        let back = try JSONDecoder().decode(WordProgress.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(back.sessionCorrectCount, 4)
        XCTAssertEqual(back.totalWrongCount, 2)
        XCTAssertEqual(back.priorityDate, Date(timeIntervalSince1970: 1000))
        XCTAssertTrue(back.flaggedForRelearn)
    }
}

final class RecentAndSavedWordsTests: XCTestCase {
    override func setUp() { super.setUp(); RecentWords.shared.clear() }
    override func tearDown() { RecentWords.shared.clear(); super.tearDown() }

    func testTheNewestWordIsFirstAndRepeatsMoveToTheFront() {
        let casa = Lexicon.shared.wordsByID["casa"]!, perro = Lexicon.shared.wordsByID["perro"]!
        RecentWords.shared.record(casa)
        RecentWords.shared.record(perro)
        XCTAssertEqual(RecentWords.shared.ids, ["perro", "casa"])
        RecentWords.shared.record(casa)
        XCTAssertEqual(RecentWords.shared.ids, ["casa", "perro"])
    }

    func testOnlyTheLatestTwentyAreKept() {
        for word in Lexicon.shared.allWords.prefix(30) { RecentWords.shared.record(word) }
        XCTAssertEqual(RecentWords.shared.ids.count, 20)
        XCTAssertEqual(RecentWords.shared.ids.first, Lexicon.shared.allWords[29].id)
    }

    func testRecentWordsAreSavedForTheNextLaunch() {
        RecentWords.shared.record(Lexicon.shared.wordsByID["casa"]!)
        XCTAssertEqual(UserDefaults.standard.stringArray(forKey: "recent_dictionary_words_v1"), ["casa"])
        RecentWords.shared.clear()
        XCTAssertEqual(UserDefaults.standard.stringArray(forKey: "recent_dictionary_words_v1"), [])
    }

    func testSavedWordsKeepNewestFirstWithoutDuplicates() {
        let saved = SavedWords.shared
        saved.add("casa"); saved.add("perro"); saved.add("casa")
        XCTAssertEqual(Array(saved.ids.prefix(2)), ["casa", "perro"])
        XCTAssertEqual(saved.ids.filter { $0 == "casa" }.count, 1)
        XCTAssertTrue(saved.contains("perro"))
        saved.remove("casa"); saved.remove("perro")
        XCTAssertFalse(saved.contains("casa"))
    }
}
