import XCTest
@testable import Flasher

/// Every copy button goes through CopyFeedback.copy: what it is given must be exactly what lands on the pasteboard.
@MainActor
final class CopyFeedbackTests: XCTestCase {
    func testPasteboardGetsExactlyTheText() {
        let samples = [
            "Hello", "Tomé el autobús", "¿Cómo estás? ¡Muy bien!", "line one\nline two", "tab\tseparated", "emoji 😀👍🏽 and flags 🇲🇽",
            "quotes \"double\" 'single' “curly”", "a & b < c > d", "  leading and trailing  ", "ñandú, güero, pingüino", "日本語 العربية",
            String(repeating: "Ayer fui al mercado. ", count: 5000), "x",
        ]
        for text in samples {
            CopyFeedback.shared.copy(text)
            XCTAssertEqual(UIPasteboard.general.string, text)
            XCTAssertEqual(CopyFeedback.shared.lastText, text)
        }
    }

    func testEmptyTextClearsInsteadOfKeepingTheOldCopy() {
        CopyFeedback.shared.copy("something")
        CopyFeedback.shared.copy("")
        XCTAssertNotEqual(UIPasteboard.general.string, "something")
    }

    func testEachCopyCountsAndShowsThePill() {
        let before = CopyFeedback.shared.count
        CopyFeedback.shared.copy("one")
        CopyFeedback.shared.copy("two")
        XCTAssertEqual(CopyFeedback.shared.count, before + 2)
        XCTAssertTrue(CopyFeedback.shared.visible)
        XCTAssertEqual(UIPasteboard.general.string, "two")
    }

    func testPillHidesAfterAMoment() async {
        CopyFeedback.shared.copy("soon gone")
        XCTAssertTrue(CopyFeedback.shared.visible)
        try? await Task.sleep(for: .seconds(2.2))
        XCTAssertFalse(CopyFeedback.shared.visible)
    }

    func testANewCopyKeepsThePillUpPastTheOldTimer() async {
        CopyFeedback.shared.copy("first")
        try? await Task.sleep(for: .seconds(1.0))
        CopyFeedback.shared.copy("second")
        try? await Task.sleep(for: .seconds(1.0))
        XCTAssertTrue(CopyFeedback.shared.visible, "the first copy's timer must not hide the second copy's pill")
        XCTAssertEqual(UIPasteboard.general.string, "second")
    }
}
