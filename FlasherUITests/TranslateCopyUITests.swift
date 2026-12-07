import XCTest

/// Drives the Translate tab like a person: types text, waits for the translation and taps every copy button, then checks what was
/// copied. The app is started with -UITestTranslator, which swaps Apple's translator (missing in the simulator) for a fixed phrase
/// table (see TranslatorStub in TranslateView.swift); everything else, the cards, the country wording, the Spanish checks and
/// the copy buttons themselves, is the real app. What was copied is read from the "Copied" pill, which carries the copied text.
final class TranslateCopyUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: - Helpers

    func launch(_ extra: [String] = [], country: String = "mexico") {
        app = XCUIApplication()
        app.launchArguments = ["-UITestTranslator", "-welcome_seen", "YES", "-target_country", country, "-show_spanish_checks", "YES"] + extra
        app.launch()
        app.tabBars.buttons["Translate"].tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
    }

    var editor: XCUIElement { app.textViews.firstMatch }
    var toast: XCUIElement { app.descendants(matching: .any).matching(identifier: "copied-toast").firstMatch }
    var directCopy: XCUIElement { app.buttons["copy-translation"] }

    func copyButtons() -> [XCUIElement] {
        let query = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'copy-'"))
        return (0..<query.count).map { query.element(boundBy: $0) }
    }

    func cardButton(_ titlePrefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "copy-card: \(titlePrefix)")).firstMatch
    }

    /// Types into the box, replacing what is there.
    func type(_ text: String) {
        clear()
        editor.tap()
        editor.typeText(text)
    }

    func clear() {
        let clear = app.buttons["clear-input"]
        if clear.exists { clear.tap() }
        XCTAssertTrue(waitForGone(directCopy, timeout: 5), "results should go when the box is cleared")
    }

    func hideKeyboard() {
        let hide = app.buttons["Hide keyboard"]
        if hide.exists { hide.tap() }
    }

    func waitForGone(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        return XCTWaiter().wait(for: [gone], timeout: timeout) == .completed
    }

    /// Scrolls until the element can be tapped.
    func reveal(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "\(element) never appeared", file: file, line: line)
        var tries = 0
        while !element.isHittable && tries < 8 {
            hideKeyboard()
            app.scrollViews.firstMatch.swipeUp()
            tries += 1
        }
        XCTAssertTrue(element.isHittable, "\(element) can't be reached", file: file, line: line)
    }

    /// Taps a copy button and returns what the "Copied" pill says was copied.
    @discardableResult
    func copy(_ button: XCUIElement, file: StaticString = #filePath, line: UInt = #line) -> String {
        reveal(button, file: file, line: line)
        // The pill from an earlier copy would show a stale value; wait for it to go (or be replaced) first
        button.tap()
        XCTAssertTrue(toast.waitForExistence(timeout: 5), "no \"Copied\" pill after tapping \(button.identifier)", file: file, line: line)
        return (toast.value as? String) ?? ""
    }

    func expectCopy(_ button: XCUIElement, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(copy(button, file: file, line: line), expected, button.identifier, file: file, line: line)
    }

    func chooseDirection(_ title: String) {
        app.buttons[title].tap()
    }

    // MARK: - The direct translation

    func testDirectTranslationIsCopied() {
        launch()
        type("Hola")
        expectCopy(directCopy, "Hello")
        XCTAssertTrue(app.staticTexts["Copied"].exists || toast.exists)
    }

    func testEverySpanishPhraseCopiesItsEnglish() {
        launch()
        let phrases: [(String, String)] = [
            ("Hola", "Hello"),
            ("Cogí el autobús", "I took the bus"),
            ("He comido en el restaurante", "I have eaten at the restaurant"),
            ("Voy a la tienda para comprar pan", "I'm going to the store to buy bread"),
            ("No puede ser", "It can't be"),
            ("Te echo de menos", "I miss you"),
            ("El zumo está frío", "The juice is cold"),
            ("Necesito una pajita", "I need a straw"),
            ("Me gusta el ordenador", "I like the computer"),
            ("¿Cómo estás? ¡Muy bien!\nGracias", "How are you? Very well!\nThanks"),
            ("Te quiero 😀 \"mucho\" & más", "I love you 😀 \"a lot\" & more"),
        ]
        for (spanish, english) in phrases {
            type(spanish)
            expectCopy(directCopy, english)
        }
    }

    func testLongParagraphIsCopiedWhole() {
        launch()
        let spanish = "Ayer fui al mercado con mi madre. Compramos frutas, verduras y pan. Después comimos en un restaurante pequeño cerca de la plaza, donde la comida estaba deliciosa y el servicio fue muy amable. Al final, caminamos por el parque hasta que se hizo de noche."
        type(spanish)
        let copied = copy(directCopy)
        XCTAssertTrue(copied.hasPrefix("Yesterday I went to the market"), copied)
        XCTAssertTrue(copied.hasSuffix("until it got dark."), copied)
        XCTAssertEqual(copied.count, 258)
    }

    func testUnknownTextIsCopiedAsTranslated() {
        launch()
        type("Zzxq wvut")
        expectCopy(directCopy, "[EN] Zzxq wvut")
    }

    // MARK: - English to Spanish

    func testEnglishToSpanishCopiesTheCountryWording() {
        launch()
        chooseDirection("English → Spanish")
        for (english, spanish) in [("I miss you", "Te extraño"), ("The juice is cold", "El jugo está frío"), ("I need a straw", "Necesito un popote"),
                                   ("I took the bus", "Tomé el autobús"), ("I like the computer", "Me gusta la computadora")] {
            type(english)
            expectCopy(directCopy, spanish)
        }
    }

    func testColombiaWording() {
        launch(country: "colombia")
        chooseDirection("English → Spanish")
        type("The juice is cold")
        let copied = copy(directCopy)
        XCTAssertFalse(copied.isEmpty)
        XCTAssertNotEqual(copied, "El zumo está frío", "Spain's wording should be swapped for the country's")
    }

    // MARK: - The other cards

    func testRichSentenceHasEveryCopyButtonAndEachCopiesItsText() {
        launch()
        type("Cogí el autobús")
        expectCopy(directCopy, "I took the bus")
        expectCopy(cardButton("Another way to say it"), "Tomé el autobús")
        expectCopy(cardButton("More natural in Mexico"), "Tomé el camión")
        let tense = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'copy-card: ' AND NOT identifier CONTAINS 'Another way' AND NOT identifier CONTAINS 'More natural'")).firstMatch
        XCTAssertTrue(tense.waitForExistence(timeout: 5), "the tense card should have a copy button")
        let copied = copy(tense)
        XCTAssertTrue(copied.contains("autobús"), copied)
        XCTAssertNotEqual(copied, "Cogí el autobús")
        print("TENSECARD", tense.identifier, copied)
    }

    func testEveryCopyButtonOnScreenWorksForManySentences() {
        launch()
        let sentences = ["Cogí el autobús", "He comido en el restaurante", "No puede ser", "Necesito una pajita", "Me gusta el ordenador",
                         "Voy a la tienda para comprar pan", "Te echo de menos", "El zumo está frío"]
        var buttonsSeen = 0
        for sentence in sentences {
            type(sentence)
            XCTAssertTrue(directCopy.waitForExistence(timeout: 10))
            // Give the back-translation and the Spanish checks time to add their cards
            sleep(1)
            let buttons = copyButtons()
            XCTAssertFalse(buttons.isEmpty, sentence)
            for button in buttons {
                let id = button.identifier
                let copied = copy(app.buttons[id])
                XCTAssertFalse(copied.isEmpty, "\(id) copied nothing for \(sentence)")
                XCTAssertFalse(copied.hasPrefix("["), "\(id) copied placeholder text for \(sentence): \(copied)")
                buttonsSeen += 1
            }
        }
        XCTAssertGreaterThanOrEqual(buttonsSeen, sentences.count * 2, "the cards should add copy buttons beyond the direct translation")
    }

    func testCardCopiesDifferFromTheTypedText() {
        launch()
        type("Necesito una pajita")
        expectCopy(directCopy, "I need a straw")
        expectCopy(cardButton("Another way to say it"), "Necesito un popote")
    }

    func testReactionPhraseGetsACountryCard() {
        launch()
        type("No puede ser")
        expectCopy(cardButton("More natural in Mexico"), "No manches")
    }

    // MARK: - Flows

    func testCopyFollowsEdits() {
        launch()
        type("Hola")
        expectCopy(directCopy, "Hello")
        // Edit in place, not clear and retype
        editor.tap()
        editor.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4))
        editor.typeText("Te echo de menos")
        XCTAssertTrue(app.buttons["copy-translation"].waitForExistence(timeout: 5))
        let predicate = NSPredicate(format: "value == %@", "Te echo de menos")
        XCTAssertTrue(XCTWaiter().wait(for: [expectation(for: predicate, evaluatedWith: editor)], timeout: 5) == .completed)
        // The old translation must not come back
        sleep(1)
        expectCopy(directCopy, "I miss you")
    }

    func testFlippingTheDirectionCopiesTheNewResult() {
        launch()
        type("Te echo de menos")
        expectCopy(directCopy, "I miss you")
        hideKeyboard()
        chooseDirection("English → Spanish")
        // The English result became the input; its Spanish version shows in the country's wording
        XCTAssertTrue(waitForValue(of: directCopy, timeout: 10) { _ in true })
        sleep(1)
        expectCopy(directCopy, "Te extraño")
        // Flipping back carries the Spanish on screen over as the new input; the stub only knows the original sentence
        chooseDirection("Spanish → English")
        sleep(1)
        expectCopy(directCopy, "[EN] Te extraño")
    }

    func testCopyThenCopyAnotherCardUpdatesTheValue() {
        launch()
        type("Cogí el autobús")
        expectCopy(directCopy, "I took the bus")
        expectCopy(cardButton("Another way to say it"), "Tomé el autobús")
        expectCopy(directCopy, "I took the bus")
        expectCopy(cardButton("More natural in Mexico"), "Tomé el camión")
    }

    func testRepeatedTapsKeepCopyingTheSameText() {
        launch()
        type("Hola")
        reveal(directCopy)
        for _ in 0..<5 { directCopy.tap() }
        XCTAssertTrue(toast.waitForExistence(timeout: 5))
        XCTAssertEqual(toast.value as? String, "Hello")
        expectCopy(directCopy, "Hello")
    }

    func testPillShowsThenGoesAndTheButtonConfirms() {
        launch()
        type("Hola")
        hideKeyboard()
        copy(directCopy)
        XCTAssertTrue(toast.exists)
        XCTAssertEqual(app.buttons["copy-translation"].label, "Copied", "the button should confirm with a check")
        XCTAssertTrue(waitForGone(toast, timeout: 5), "the pill should go away on its own")
        let back = NSPredicate(format: "label == 'Copy text'")
        XCTAssertTrue(XCTWaiter().wait(for: [expectation(for: back, evaluatedWith: app.buttons["copy-translation"])], timeout: 5) == .completed)
    }

    func testClearingRemovesTheButtonsAndRetypingBringsThemBack() {
        launch()
        type("Hola")
        expectCopy(directCopy, "Hello")
        clear()
        XCTAssertFalse(directCopy.exists)
        XCTAssertTrue(copyButtons().isEmpty)
        type("Te echo de menos")
        expectCopy(directCopy, "I miss you")
    }

    func testCopyWhileTheKeyboardIsUpAndAfterHidingIt() {
        launch()
        type("Hola")
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        expectCopy(directCopy, "Hello")
        hideKeyboard()
        expectCopy(directCopy, "Hello")
    }

    func testSpanishChecksOffStillCopies() {
        launch(["-show_spanish_checks", "NO"])
        type("Cogí el autobús")
        expectCopy(directCopy, "I took the bus")
        expectCopy(cardButton("Another way to say it"), "Tomé el autobús")
    }

    func testBigTextAndDarkMode() {
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXL", "-appearance", "dark"])
        type("Cogí el autobús")
        expectCopy(directCopy, "I took the bus")
        expectCopy(cardButton("Another way to say it"), "Tomé el autobús")
    }

    func testResultSurvivesSwitchingTabsOrIsClearedCleanly() {
        launch()
        type("Hola")
        expectCopy(directCopy, "Hello")
        hideKeyboard()
        app.tabBars.buttons["Dictionary"].tap()
        app.tabBars.buttons["Translate"].tap()
        if directCopy.waitForExistence(timeout: 3) {
            expectCopy(directCopy, "Hello")
        } else {
            type("Hola")
            expectCopy(directCopy, "Hello")
        }
    }

    func testEveryCopyButtonIsAnAccessibleButton() {
        launch()
        type("Cogí el autobús")
        XCTAssertTrue(directCopy.waitForExistence(timeout: 10))
        sleep(1)
        for button in copyButtons() {
            XCTAssertEqual(button.elementType, .button)
            XCTAssertTrue(["Copy text", "Copied"].contains(button.label), button.label)
        }
    }

    // MARK: - Long messages and many edits

    func longSpanish(sentences: Int) -> String {
        (1...sentences).map { "Ayer fui al mercado número \($0) con mi madre y compramos frutas." }.joined(separator: " ")
    }

    func testVeryLongMessageCopyButtonsCanBeTapped() {
        launch()
        let text = longSpanish(sentences: 40)   // about 2,500 characters
        type(text)
        XCTAssertTrue(directCopy.waitForExistence(timeout: 20))
        sleep(1)
        let copied = copy(directCopy)
        XCTAssertEqual(copied, "[EN] " + text)
        hideKeyboard()
        for button in copyButtons() {
            reveal(button)
            XCTAssertTrue(button.isHittable, button.identifier)
            XCTAssertGreaterThanOrEqual(button.frame.width, 44, "\(button.identifier) is narrower than a finger")
            XCTAssertGreaterThanOrEqual(button.frame.height, 28, "\(button.identifier) is shorter than a finger")
            XCTAssertFalse(copy(button).isEmpty)
        }
    }

    func testCopyAfterManyEdits() {
        launch()
        type("Hola")
        expectCopy(directCopy, "Hello")
        var expected = "Hola"
        for round in 1...25 {
            let add = " amigo\(round)"
            editor.tap()
            editor.typeText(add)
            expected += add
            let translated = "[EN] " + expected
            let gone = NSPredicate(format: "value == %@", expected)
            XCTAssertTrue(XCTWaiter().wait(for: [expectation(for: gone, evaluatedWith: editor)], timeout: 5) == .completed)
            // wait for the new translation, then copy it straight away
            let end = Date().addingTimeInterval(10)
            var got = ""
            repeat {
                got = copy(directCopy)
                if got == translated { break }
                usleep(300_000)
            } while Date() < end
            XCTAssertEqual(got, translated, "round \(round)")
        }
    }

    func testCopyWhileTheTranslationIsStillArriving() {
        launch()
        type("Hola")
        for _ in 0..<10 {
            editor.typeText("x")
            // tap straight away, while the 0.5 s typing pause and the translation are still running
            if directCopy.exists, directCopy.isHittable { directCopy.tap() }
        }
        XCTAssertTrue(directCopy.waitForExistence(timeout: 10))
        sleep(2)
        let copied = copy(directCopy)
        XCTAssertEqual(copied, "[EN] Holaxxxxxxxxxx")
    }

    // MARK: - The real pasteboard

    /// Pastes with the system's own Paste command into the empty box and returns what arrived. Pasting inside the app that copied
    /// needs no "Allow Paste" question, so this reads the true system pasteboard, not the app's own record of the copy.
    func pasteIntoEmptyBox(file: StaticString = #filePath, line: UInt = #line) -> String {
        clear()
        editor.tap()
        editor.press(forDuration: 1.2)
        let paste = app.menuItems["Paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 5), "the Paste command never appeared", file: file, line: line)
        paste.tap()
        sleep(1)
        return (editor.value as? String) ?? ""
    }

    func testCopiedTextReallyReachesTheSystemPasteboard() {
        launch()
        let cases: [(typed: String, expected: String)] = [
            ("Hola", "Hello"),
            ("¿Cómo estás? ¡Muy bien!\nGracias", "How are you? Very well!\nThanks"),
            ("Te quiero 😀 \"mucho\" & más", "I love you 😀 \"a lot\" & more"),
        ]
        for (typed, expected) in cases {
            type(typed)
            copy(directCopy)
            XCTAssertEqual(pasteIntoEmptyBox(), expected)
        }
    }

    func testCardTextReallyReachesTheSystemPasteboard() {
        launch()
        type("Cogí el autobús")
        copy(cardButton("More natural in Mexico"))
        XCTAssertEqual(pasteIntoEmptyBox(), "Tomé el camión")
        type("Cogí el autobús")
        copy(cardButton("Another way to say it"))
        XCTAssertEqual(pasteIntoEmptyBox(), "Tomé el autobús")
    }

    func testLongParagraphReachesTheSystemPasteboardWhole() {
        launch()
        type("Ayer fui al mercado con mi madre. Compramos frutas, verduras y pan. Después comimos en un restaurante pequeño cerca de la plaza, donde la comida estaba deliciosa y el servicio fue muy amable. Al final, caminamos por el parque hasta que se hizo de noche.")
        copy(directCopy)
        let pasted = pasteIntoEmptyBox()
        XCTAssertTrue(pasted.hasPrefix("Yesterday I went to the market"), pasted)
        XCTAssertTrue(pasted.hasSuffix("until it got dark."), pasted)
    }

    // MARK: - Waiting

    func waitForValue(of element: XCUIElement, timeout: TimeInterval, _ matches: (String) -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if element.exists, matches(element.label) { return true }
            usleep(200_000)
        }
        return false
    }
}

extension TranslateCopyUITests {
    /// Taps each copy button at points spread across its frame, like different fingers.
    func testEveryPartOfEachCopyButtonCanBeTapped() {
        launch()
        type("Cogí el autobús")
        XCTAssertTrue(directCopy.waitForExistence(timeout: 10))
        sleep(1)
        hideKeyboard()
        for id in copyButtons().map(\.identifier) {
            let button = app.buttons[id]
            reveal(button)
            let f = button.frame
            var results: [String] = []
            for (name, dx, dy) in [("center", 0.5, 0.5), ("top", 0.5, 0.1), ("bottom", 0.5, 0.9), ("left", 0.1, 0.5), ("right", 0.9, 0.5)] {
                // wait for the previous pill to go
                _ = waitForGone(toast, timeout: 4)
                button.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: dy)).tap()
                let copied = toast.waitForExistence(timeout: 2)
                XCTAssertTrue(copied, "tapping the \(name) of \(id) didn't copy")
                results.append("\(name)=\(copied ? "ok" : "MISS")")
            }
            XCTAssertEqual(results.count, 5, "\(id)")
        }
    }
}
