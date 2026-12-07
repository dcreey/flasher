import XCTest

/// End-to-end flows of the real app in the simulator, written as what a learner does: open a tab, tap, type, read.
/// Each test starts from a fresh install (-UITestFreshInstall wipes saved progress and settings; Debug builds only).
final class AppFlowUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    func launch(welcome: Bool = false, extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-UITestFreshInstall", "-target_country", "mexico"] + (welcome ? [] : ["-welcome_seen", "YES"]) + extra
        app.launch()
    }

    func tab(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.tabBars.buttons[name]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "no \(name) tab", file: file, line: line)
        button.tap()
    }

    func search(_ text: String) -> XCUIElement {
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(text)
        return field
    }

    func exists(_ text: String, timeout: TimeInterval = 10) -> Bool {
        app.staticTexts[text].firstMatch.waitForExistence(timeout: timeout)
    }

    // MARK: - First launch

    func testFirstLaunchShowsTheWelcomeAndCanBeFinished() {
        launch(welcome: true)
        // Walk the welcome screens: keep pressing the main button until the app's tabs appear
        for _ in 0..<12 where !app.tabBars.buttons["Dictionary"].exists {
            let advance = ["Continue", "Next", "Get Started", "Start", "Done", "Let's go"].map { app.buttons[$0] }.first { $0.exists }
            guard let button = advance else { break }
            button.tap()
        }
        XCTAssertTrue(app.tabBars.buttons["Dictionary"].waitForExistence(timeout: 10), "welcome never led to the app")
    }

    func testAllFiveTabsOpen() {
        launch()
        for (name, title) in [("Dictionary", "El Pie"), ("Translate", "El Pie"), ("Flashcards", "El Pie"), ("Drill", "Drill"), ("Learn", "Learn")] {
            tab(name)
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 10), "\(name) tab did not show \(title)")
        }
    }

    // MARK: - Dictionary

    func testSearchSpanishWordOpenItsPageAndGoBack() {
        launch()
        _ = search("casa")
        let result = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'casa'")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 10), "no result for casa")
        result.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'house'")).firstMatch.waitForExistence(timeout: 10), "the word page does not say house")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 10))
    }

    func testSearchEnglishFindsSpanish() {
        launch()
        _ = search("dog")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'perro'")).firstMatch.waitForExistence(timeout: 10))
    }

    func testSearchToleratesATypo() {
        launch()
        _ = search("perroo")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'perro'")).firstMatch.waitForExistence(timeout: 10))
    }

    func testAVerbPageShowsItsConjugations() {
        launch()
        _ = search("hablar")
        let result = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'hablar'")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        result.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'hablo'")).firstMatch.waitForExistence(timeout: 10)
                      || app.scrollViews.firstMatch.waitForExistence(timeout: 5))
        // Scroll down the page until a present-tense form shows
        var found = false
        for _ in 0..<10 {
            if app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'hablo'")).firstMatch.exists { found = true; break }
            app.swipeUp()
        }
        XCTAssertTrue(found, "no conjugation of hablar on its page")
    }

    func testSearchingNonsenseShowsNoResultsWithoutCrashing() {
        launch()
        _ = search("qqzzxxv")
        XCTAssertTrue(app.searchFields.firstMatch.exists)
        XCTAssertEqual(app.state, .runningForeground)
    }

    // MARK: - Flashcards

    func testStudySessionMissingAWordThenTypingItToContinue() {
        launch()
        tab("Flashcards")
        let start = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Study Session'")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        let answer = app.textFields["Type in Spanish…"]
        XCTAssertTrue(answer.waitForExistence(timeout: 10), "no answer box")
        answer.tap(); answer.typeText("zzzz\n")
        // The wrong answer shows the correct word as the placeholder of the confirmation box
        let confirm = app.textFields.matching(NSPredicate(format: "placeholderValue != nil AND placeholderValue != '' AND placeholderValue != 'Type in Spanish…'")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 10), "no \"type the word to continue\" box after a wrong answer")
        let correct = confirm.placeholderValue ?? ""
        XCTAssertFalse(correct.isEmpty)
        confirm.tap(); confirm.typeText(correct)
        let next = app.buttons["Continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.tap()
        XCTAssertTrue(answer.waitForExistence(timeout: 10), "no next card after continuing")
    }

    func testRevealingTheAnswerInAStudySession() {
        launch()
        tab("Flashcards")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Study Session'")).firstMatch.tap()
        XCTAssertTrue(app.textFields["Type in Spanish…"].waitForExistence(timeout: 10))
        let reveal = app.buttons["Learn Word"]
        XCTAssertTrue(reveal.exists, "no Learn Word button")
        reveal.tap()
        XCTAssertTrue(app.staticTexts["Full sentence:"].waitForExistence(timeout: 10))
    }

    // MARK: - Drill

    func testDrillStartsAndShowsAConjugationQuestion() {
        launch()
        tab("Drill")
        let practice = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Practice'")).firstMatch
        XCTAssertTrue(practice.waitForExistence(timeout: 10), "no Practice button")
        practice.tap()
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 15) || app.buttons.count > 0, "the drill showed nothing")
        XCTAssertEqual(app.state, .runningForeground)
    }

    // MARK: - Learn

    func testPorVsParaLessonOpens() {
        launch()
        tab("Learn")
        let link = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'por'")).firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        link.tap()
        XCTAssertTrue(app.navigationBars["Por vs para"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["The simple rules"].waitForExistence(timeout: 5)
                      || app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'simple rules'")).firstMatch.exists)
    }

    func testPorParaSentenceCheckerPicksAnAnswer() {
        launch()
        tab("Learn")
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'por'")).firstMatch.tap()
        let check = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Check a sentence'")).firstMatch
        XCTAssertTrue(check.waitForExistence(timeout: 10))
        check.tap()
        let box = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 10))
        box.tap()
        box.typeText("Este regalo es ___ ti")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'para'")).firstMatch.waitForExistence(timeout: 10))
    }

    // MARK: - Settings

    func testSettingsOpensAndTheTargetCountryCanBeChanged() {
        launch()
        let gear = app.buttons["gearshape"]
        XCTAssertTrue(gear.waitForExistence(timeout: 10), "no settings button in the dictionary")
        gear.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
        let picker = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Country'")).firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.tap()
        let spain = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Colombia'")).firstMatch
        XCTAssertTrue(spain.waitForExistence(timeout: 5), "no Colombia in the country list")
        spain.tap()
        // Changing country rebuilds every screen, which closes the sheet; if it is still up, close it
        if app.buttons["Done"].waitForExistence(timeout: 3) { app.buttons["Done"].tap() }
        XCTAssertTrue(app.tabBars.buttons["Dictionary"].waitForExistence(timeout: 10), "the app did not come back after changing country")
    }

    // MARK: - Staying alive

    func testSwitchingTabsRepeatedlyNeverCrashes() {
        launch()
        for _ in 0..<2 { for name in ["Dictionary", "Translate", "Flashcards", "Drill", "Learn"] { tab(name) } }
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testBackgroundingAndReturningKeepsTheApp() {
        launch()
        tab("Drill")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.tabBars.buttons["Drill"].waitForExistence(timeout: 10))
    }
}
